require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCarsStart"

ProjectALife = ProjectALife or {}
if ProjectALife.VirtualTraffic then return ProjectALife.VirtualTraffic end

local VT = {
    settings = { cap = 20, tickMs = 2000, kmh = 50, speedMul = 1, maxStepHours = 6, spawnPerTick = 1, spawnMinTiles = 300,
        promoteTiles = 120, promotePerTick = 1, realPerPlayer = 2, realRadius = 200, maxPromoted = 8, ledgerReserve = 4,
        demoteTiles = 260, demoteHoldMs = 30000, demotePerTick = 1, policeShare = 0.25, otherWeight = 0.1,
        minTripTiles = 400, maxTripTiles = 6000, minProgress = 0.05, maxProgress = 0.95, tripsPerTick = 1, tries = 6,
        snapTiles = 48, storeKey = "ProjectALife.VirtualTraffic.v1", tag = "vtraffic",
        seedTarget = 4, seedPerTick = 2, spreadTries = 8, mapMax = 24, mapRoutePoints = 24, trailMaxTiles = 500,
        lureMs = 240000, lureTiles = 1500, lureNearTiles = 240, lureMinTiles = 24 },
    slow = { carIntervalMult = 8, carSpeedKmh = 60 },
    world = {},
    state = { nextTickMs = 0, farSince = {} },
    metrics = { ticks = 0, spawned = 0, spawnRefused = 0, advanced = 0, trips = 0, promoted = 0, promoteRefused = 0, held = 0,
        demoted = 0, demoteRefused = 0, lastRefusal = "none" },
}
ProjectALife.VirtualTraffic = VT

function VT.on()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("cars3_virtual_traffic") ~= true then return false end
    local CO, CS = ProjectALife.CarOffline, ProjectALife.CarsStart
    return CO ~= nil and CO.enabled() and CS ~= nil and CS.travelOn()
end

function VT.mapOn()
    local lab = ProjectALife.Experiments
    return VT.on() and lab.enabled("cars3_virtual_map") == true
end

function VT.slowMult()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("offline_tick_slow") ~= true then return 1 end
    return math.max(1, math.floor(VT.num(VT.slow.carIntervalMult, 1)))
end

function VT.kmhOf(trip)
    local kmh = VT.num(trip.speedKmh, VT.settings.kmh)
    if VT.slowMult() > 1 then kmh = math.max(kmh, VT.num(VT.slow.carSpeedKmh, kmh)) end
    return kmh
end

function VT.use(name, ...)
    local w = VT.world
    if type(w[name]) == "function" then return w[name](...) end
    return nil
end

function VT.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function VT.roll()
    local value = VT.use("roll")
    return VT.num(value, 0.5)
end

function VT.count(name, why)
    VT.metrics[name] = (VT.metrics[name] or 0) + 1
    if why ~= nil then VT.metrics.lastRefusal = tostring(why) end
end

function VT.store()
    local store = VT.use("store")
    if type(store) ~= "table" then return nil end
    if type(store.cars) ~= "table" then store.cars = {} end
    store.next = VT.num(store.next, 0)
    return store
end

function VT.records(store)
    local list = {}
    for id, rec in pairs(store.cars) do
        if type(rec) == "table" then
            rec.id = id
            list[#list + 1] = rec
        end
    end
    table.sort(list, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return list
end

function VT.nearest(players, x, y)
    local best = math.huge
    for _, p in ipairs(players) do
        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
        if d < best then best = d end
    end
    return best
end

function VT.distance()
    local options = ProjectALife.Options
    if options == nil or type(options.carSpawnDistance) ~= "function" then return 0 end
    return options.carSpawnDistance()
end

function VT.promoteAt()
    return math.max(VT.settings.promoteTiles, VT.distance())
end

function VT.demoteAt()
    return math.max(VT.settings.demoteTiles, VT.promoteAt() + 140)
end

function VT.spawnAt()
    return math.max(VT.settings.spawnMinTiles, VT.distance())
end

function VT.slim(trip)
    local points = {}
    for index, p in ipairs(trip.points or {}) do points[index] = { x = VT.num(p.x, 0), y = VT.num(p.y, 0) } end
    local nodes = {}
    for index, id in ipairs(trip.nodes or {}) do nodes[index] = id end
    return { points = points, total = VT.num(trip.total, 0), travelled = VT.num(trip.travelled, 0), speedKmh = VT.num(trip.speedKmh, VT.settings.kmh),
        speedMul = VT.num(trip.speedMul, VT.settings.speedMul), nodes = nodes, destX = VT.num(trip.destX, 0), destY = VT.num(trip.destY, 0),
        command = "park", heading = VT.num(trip.heading, 0), done = trip.done == true }
end

function VT.plan(sx, sy, dx, dy)
    local CO = ProjectALife.CarOffline
    local s = VT.settings
    local trip, why = CO.plan(sx, sy, dx, dy, s.kmh, "park", s.maxTripTiles)
    if trip == nil then return nil, why end
    if trip.total < s.minTripTiles then return nil, "too_short" end
    trip.speedMul = s.speedMul
    return VT.slim(trip)
end

function VT.place(rec)
    local CO = ProjectALife.CarOffline
    local x, y, heading = CO.atRoad(rec.trip, VT.num(rec.trip.travelled, 0))
    rec.x, rec.y, rec.h = x, y, heading
    rec.trip.heading = heading
end

function VT.pickDest(graph, x, y)
    local towns = graph.towns or {}
    local s = VT.settings
    for _ = 1, s.tries do
        if #towns == 0 then return nil end
        local id = towns[1 + math.floor(VT.roll() * #towns) % #towns]
        local node = graph.nodes[id]
        if node ~= nil then
            local d = math.sqrt((node.x - x) ^ 2 + (node.y - y) ^ 2)
            if d >= s.minTripTiles * 0.5 and d <= s.maxTripTiles then return node end
        end
    end
    return nil
end

function VT.newTrip(rec, graph)
    local dest = VT.pickDest(graph, rec.x, rec.y)
    if dest == nil then return false, "no_dest" end
    local trip, why = VT.plan(rec.x, rec.y, dest.x, dest.y)
    if trip == nil then return false, why end
    rec.trip = trip
    VT.place(rec)
    VT.count("trips")
    return true
end

function VT.advance(rec, hours, players)
    local CO = ProjectALife.CarOffline
    local s = VT.settings
    local trip = rec.trip
    local elapsed = math.max(0, math.min(s.maxStepHours, hours - VT.num(rec.hours, hours)))
    rec.hours = hours
    if type(trip) ~= "table" or trip.done == true then return "trip" end
    local gain = elapsed * CO.tilesPerHour(VT.kmhOf(trip)) * VT.num(trip.speedMul, s.speedMul)
    if gain <= 0 then return "still" end
    local from = VT.num(trip.travelled, 0)
    local near = VT.nearest(players, rec.x or 0, rec.y or 0)
    local reach = VT.promoteAt()
    if #players > 0 and near > reach and near <= reach + gain then
        local entry = CO.sweepEntry(trip, from, gain, players, reach - 1)
        if entry ~= nil then gain = entry end
    end
    trip.travelled = from + gain
    VT.count("advanced")
    if trip.travelled >= VT.num(trip.total, 0) then
        trip.travelled = VT.num(trip.total, 0)
        trip.done = true
        VT.place(rec)
        return "trip"
    end
    VT.place(rec)
    return "moved"
end

function VT.promotedSquads()
    local ledger = VT.use("ledger")
    local out = {}
    if ledger == nil then return out, nil end
    for _, id in ipairs(ledger.ids()) do
        local q = ledger.peek(id)
        if q ~= nil and type(q.cs) == "table" and q.cs.tag == VT.settings.tag and q.state ~= "wiped" then out[#out + 1] = q end
    end
    return out, ledger
end

function VT.promoteRefusal(rec, players, squads, ledger)
    local s = VT.settings
    local perPlayer = VT.scaled(s.realPerPlayer)
    if #squads >= math.min(VT.ceiling("real", VT.scaled(s.maxPromoted)), perPlayer * math.max(1, #players)) then return "promoted_cap" end
    if ledger ~= nil and type(ledger.count) == "function" and type(ledger.settings) == "table"
            and ledger.count() >= VT.num(ledger.settings.maximum, 1e9) - s.ledgerReserve
            and not (type(ledger.carRoomOpen) == "function" and ledger.carRoomOpen() == true) then
        return "ledger_full"
    end
    for _, p in ipairs(players) do
        if math.sqrt((p.x - rec.x) ^ 2 + (p.y - rec.y) ^ 2) <= VT.promoteAt() then
            local near = 0
            for _, q in ipairs(squads) do
                if math.sqrt((p.x - VT.num(q.x, 1e9)) ^ 2 + (p.y - VT.num(q.y, 1e9)) ^ 2) <= s.realRadius then near = near + 1 end
            end
            if near >= perPlayer then return "player_cap" end
        end
    end
    return nil
end

function VT.promote(rec, hours)
    local graph = ProjectALife.RoadGraph
    local snapped = graph ~= nil and type(graph.snapToRoad) == "function" and graph.snapToRoad(rec.x, rec.y, VT.settings.snapTiles) or nil
    if snapped == nil then return nil, "no_road" end
    if type(rec.trip) ~= "table" then return nil, "no_trip" end
    local trip = VT.slim(rec.trip)
    trip.heading = VT.num(rec.h, 0)
    local nodes = trip.nodes
    local plan = { trip = trip, x = snapped.x, y = snapped.y, heading = trip.heading, startId = nodes[1], destId = nodes[#nodes] }
    return VT.use("found", rec, plan, hours)
end

VT.promoteSliceMs = 2

function VT.promoteSliced()
    return VT.rowOn("vt_promote_slice")
end

function VT.promoteHeld()
    return VT.rowOn("vehoff_cleanup_all") and VT.trafficOff()
end

function VT.promoteSite(rec)
    local graph = ProjectALife.RoadGraph
    local snapped = graph ~= nil and type(graph.snapToRoad) == "function" and graph.snapToRoad(rec.x, rec.y, VT.settings.snapTiles) or nil
    if snapped == nil then return nil, "no_road" end
    if type(rec.trip) ~= "table" then return nil, "no_trip" end
    local trip = VT.slim(rec.trip)
    trip.heading = VT.num(rec.h, 0)
    local nodes = trip.nodes
    return { trip = trip, x = snapped.x, y = snapped.y, heading = trip.heading, startId = nodes[1], destId = nodes[#nodes] }
end

function VT.promoteQueue(rec, hours, squads, ledger)
    local job = VT.state.promoteJob
    if job == nil then
        job = { ids = {}, at = 1, hours = hours, squads = squads, ledger = ledger, resumeMs = VT.num(VT.state.nextTickMs, 0),
            bornMs = VT.clock() }
        VT.state.promoteJob = job
        VT.state.nextTickMs = 0
    end
    job.ids[#job.ids + 1] = rec.id
    return "queued"
end

function VT.promoteDrop()
    local job = VT.state.promoteJob
    if job == nil then return 0 end
    VT.state.promoteJob = nil
    if VT.num(VT.state.nextTickMs, 0) < job.resumeMs then VT.state.nextTickMs = job.resumeMs end
    return 0
end

function VT.promoteStep(job, store, players)
    local rec = store.cars[job.ids[job.at]]
    if rec == nil then
        job.at, job.plan = job.at + 1, nil
        return 0
    end
    if job.plan == nil then
        local why = VT.promoteRefusal(rec, players, job.squads, job.ledger)
        if why ~= nil then
            VT.count("held", why)
            job.at = job.at + 1
            return 0
        end
        local plan, failure = VT.promoteSite(rec)
        if plan == nil then
            VT.count("promoteRefused", failure)
            job.at = job.at + 1
            return 0
        end
        job.plan = plan
        return 0
    end
    local plan = job.plan
    job.plan, job.at = nil, job.at + 1
    local q, failure = VT.use("found", rec, plan, job.hours)
    if q == nil then
        VT.count("promoteRefused", failure)
        return 0
    end
    store.cars[rec.id] = nil
    job.squads[#job.squads + 1] = q
    VT.count("promoted")
    return 1
end

function VT.promoteRun(job)
    local began = VT.clock()
    local store = VT.store()
    local players = VT.use("players") or {}
    if store == nil or #players == 0 or VT.promoteHeld() then return VT.promoteDrop() end
    if began - VT.num(job.bornMs, began) > VT.settings.tickMs * 2 then
        VT.count("promoteStale")
        return VT.promoteDrop()
    end
    local work = 0
    while job.at <= #job.ids do
        work = work + VT.promoteStep(job, store, players)
        if job.at <= #job.ids and VT.clock() - began >= VT.promoteSliceMs then
            VT.count("promoteYields")
            return work
        end
    end
    VT.promoteDrop()
    return work
end

function VT.foldable(q, players, now)
    local s = VT.settings
    local CO = ProjectALife.CarOffline
    local far = VT.state.farSince
    if CO.lock(q).state ~= "offline" or q.stage ~= nil or VT.nearest(players, VT.num(q.x, 0), VT.num(q.y, 0)) <= VT.demoteAt() then
        far[q.id] = nil
        return false
    end
    far[q.id] = far[q.id] or now
    return now - far[q.id] >= s.demoteHoldMs
end

function VT.recordOf(q, hours)
    local trip = type(q.carTrip) == "table" and VT.slim(q.carTrip) or nil
    local rec = { faction = q.factionId, x = VT.num(q.x, 0), y = VT.num(q.y, 0), h = trip ~= nil and trip.heading or 0, vehicle = q.vehicle,
        police = type(q.cs) == "table" and q.cs.police == true, hours = hours, trip = trip }
    if trip ~= nil then
        trip.speedKmh, trip.speedMul = VT.settings.kmh, VT.settings.speedMul
        if trip.done == true or VT.num(trip.total, 0) <= 0 then rec.trip = nil end
    end
    return rec
end

function VT.add(store, rec)
    store.next = store.next + 1
    local id = "vt" .. tostring(store.next)
    rec.id = id
    store.cars[id] = rec
    return id
end

function VT.gapTo(store, x, y)
    local best = math.huge
    for _, rec in pairs(store.cars) do
        if type(rec) == "table" and tonumber(rec.x) ~= nil then
            local d = (rec.x - x) ^ 2 + (rec.y - y) ^ 2
            if d < best then best = d end
        end
    end
    return math.sqrt(best)
end

function VT.spreadOne(store, players, hours)
    local graph = ProjectALife.RoadGraph
    local s = VT.settings
    if graph == nil or graph.built ~= true or type(graph.towns) ~= "table" or #graph.towns < 2 then return false, "no_graph" end
    local best, bestGap
    for _ = 1, s.spreadTries do
        local startId = graph.towns[1 + math.floor(VT.roll() * #graph.towns) % #graph.towns]
        local start = graph.nodes[startId]
        local dest = start ~= nil and VT.pickDest(graph, start.x, start.y) or nil
        local trip = dest ~= nil and VT.plan(start.x, start.y, dest.x, dest.y) or nil
        if trip ~= nil then
            trip.travelled = trip.total * (s.minProgress + (s.maxProgress - s.minProgress) * VT.roll())
            local rec = { trip = trip, hours = hours }
            VT.place(rec)
            if #players == 0 or VT.nearest(players, rec.x, rec.y) >= VT.spawnAt() then
                local gap = VT.gapTo(store, rec.x, rec.y)
                if bestGap == nil or gap > bestGap then best, bestGap = rec, gap end
            end
        end
    end
    if best == nil then return false, "no_spot" end
    return VT.finishSpawn(store, best)
end

function VT.finishSpawn(store, rec)
    rec.police = VT.roll() < VT.settings.policeShare
    local faction = VT.use("pickFaction", rec.police, rec.x, rec.y)
    if faction == nil and rec.police then
        rec.police = false
        faction = VT.use("pickFaction", false, rec.x, rec.y)
    end
    if faction == nil then return false, "no_faction" end
    rec.faction = faction
    rec.vehicle = VT.use("vehicle", faction)
    VT.add(store, rec)
    return true
end

function VT.spawnOne(store, players, hours)
    if VT.mapOn() then return VT.spreadOne(store, players, hours) end
    local graph = ProjectALife.RoadGraph
    local s = VT.settings
    if graph == nil or graph.built ~= true or type(graph.towns) ~= "table" or #graph.towns < 2 then return false, "no_graph" end
    for _ = 1, s.tries do
        local startId = graph.towns[1 + math.floor(VT.roll() * #graph.towns) % #graph.towns]
        local start = graph.nodes[startId]
        local dest = start ~= nil and VT.pickDest(graph, start.x, start.y) or nil
        local trip = dest ~= nil and VT.plan(start.x, start.y, dest.x, dest.y) or nil
        if trip ~= nil then
            trip.travelled = trip.total * (s.minProgress + (s.maxProgress - s.minProgress) * VT.roll())
            local rec = { trip = trip, hours = hours }
            VT.place(rec)
            if #players == 0 or VT.nearest(players, rec.x, rec.y) >= VT.spawnAt() then
                rec.police = VT.roll() < s.policeShare
                local faction = VT.use("pickFaction", rec.police, rec.x, rec.y)
                if faction == nil and rec.police then
                    rec.police = false
                    faction = VT.use("pickFaction", false, rec.x, rec.y)
                end
                if faction == nil then return false, "no_faction" end
                rec.faction = faction
                rec.vehicle = VT.use("vehicle", faction)
                VT.add(store, rec)
                return true
            end
        end
    end
    return false, "no_spot"
end

function VT.scaled(value)
    local options = ProjectALife.Options
    if options == nil or type(options.carTrafficCount) ~= "function" then return value end
    return options.carTrafficCount(value)
end

function VT.trafficOff()
    local options = ProjectALife.Options
    return options ~= nil and type(options.carTrafficOff) == "function" and options.carTrafficOff() == true
end

function VT.ceiling(kind, value)
    local options = ProjectALife.Options
    if options == nil or type(options.carCap) ~= "function" then return value end
    return options.carCap(kind, value)
end

function VT.stretch(ms)
    local options = ProjectALife.Options
    if options == nil or type(options.carTrafficInterval) ~= "function" then return ms end
    return options.carTrafficInterval(ms)
end

VT.planSliceMs = 4

function VT.sliceOn()
    return VT.rowOn("perf18_vt_plan_slice")
end

function VT.clock()
    return VT.num(VT.use("nowMs"), 0)
end

function VT.spawnBegin()
    return { map = VT.mapOn(), try = 0 }
end

function VT.spawnTry(job, store, players, hours)
    local s = VT.settings
    if job.try == 0 then
        local graph = ProjectALife.RoadGraph
        if graph == nil or graph.built ~= true or type(graph.towns) ~= "table" or #graph.towns < 2 then return true, false, "no_graph" end
        job.graph = graph
        job.tries = job.map and s.spreadTries or s.tries
        if job.tries < 1 then return true, false, "no_spot" end
    end
    local graph = job.graph
    job.try = job.try + 1
    local startId = graph.towns[1 + math.floor(VT.roll() * #graph.towns) % #graph.towns]
    local start = graph.nodes[startId]
    local dest = start ~= nil and VT.pickDest(graph, start.x, start.y) or nil
    local trip = dest ~= nil and VT.plan(start.x, start.y, dest.x, dest.y) or nil
    if trip ~= nil then
        trip.travelled = trip.total * (s.minProgress + (s.maxProgress - s.minProgress) * VT.roll())
        local rec = { trip = trip, hours = hours }
        VT.place(rec)
        if #players == 0 or VT.nearest(players, rec.x, rec.y) >= VT.spawnAt() then
            if job.map then
                local gap = VT.gapTo(store, rec.x, rec.y)
                if job.bestGap == nil or gap > job.bestGap then job.best, job.bestGap = rec, gap end
            else
                rec.police = VT.roll() < s.policeShare
                local faction = VT.use("pickFaction", rec.police, rec.x, rec.y)
                if faction == nil and rec.police then
                    rec.police = false
                    faction = VT.use("pickFaction", false, rec.x, rec.y)
                end
                if faction == nil then return true, false, "no_faction" end
                rec.faction = faction
                rec.vehicle = VT.use("vehicle", faction)
                VT.add(store, rec)
                return true, true
            end
        end
    end
    if job.try < job.tries then return false end
    if not job.map then return true, false, "no_spot" end
    if job.best == nil then return true, false, "no_spot" end
    return true, VT.finishSpawn(store, job.best)
end

function VT.burstRun(job)
    VT.state.burst = nil
    local sliced = VT.sliceOn()
    local began = VT.clock()
    local work = 0
    while job.left > 0 do
        if job.spawn == nil then
            if job.total >= job.cap then break end
            job.spawn = VT.spawnBegin()
        end
        local done, ok, why = VT.spawnTry(job.spawn, job.store, job.players, job.hours)
        if done then
            job.spawn = nil
            job.left = job.left - 1
            if not ok then
                VT.count("spawnRefused", why)
                break
            end
            job.total = job.total + 1
            VT.count("spawned")
            work = work + 1
        end
        if sliced and job.left > 0 and VT.clock() - began >= VT.planSliceMs then
            VT.state.burst = job
            VT.count("burstYields")
            break
        end
    end
    return work
end

function VT.tick(now)
    if not VT.on() then return VT.promoteDrop() end
    now = VT.num(now, VT.num(VT.use("nowMs"), 0))
    if VT.state.burst ~= nil then return VT.burstRun(VT.state.burst) end
    if VT.state.promoteJob ~= nil then return VT.promoteRun(VT.state.promoteJob) end
    if now < VT.state.nextTickMs then return 0 end
    local mult = VT.slowMult()
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 then mult = mult * perf.shed("traffic") end
    VT.state.nextTickMs = now + VT.settings.tickMs * mult
    local store = VT.store()
    if store == nil then return 0 end
    VT.count("ticks")
    local s = VT.settings
    local tripCap, promoteCap, demoteCap = s.tripsPerTick * math.min(mult, 4), s.promotePerTick * mult, s.demotePerTick * mult
    local hours = VT.num(VT.use("hours"), 0)
    local players = VT.use("players") or {}
    local graph = ProjectALife.RoadGraph
    local squads, ledger = VT.promotedSquads()
    local work, trips, promotes, demotes, folded = 0, 0, 0, 0, 0
    local trails = VT.promoteOn() and VT.trails(players) or nil
    local minGap = math.huge
    for _, rec in ipairs(VT.records(store)) do
        local sx, sy = tonumber(rec.x), tonumber(rec.y)
        local moved = VT.advance(rec, hours, players)
        if moved == "trip" and trips < tripCap and graph ~= nil and graph.built == true then
            trips = trips + 1
            VT.newTrip(rec, graph)
        end
        local gap = #players > 0 and VT.nearest(players, rec.x, rec.y) or math.huge
        if gap < minGap then minGap = gap end
        local close = gap <= VT.promoteAt()
        if not close and trails ~= nil and sx ~= nil and sy ~= nil and VT.inRange(rec, sx, sy, trails) then
            close = true
            VT.count("swept")
        end
        if #players > 0 and promotes < promoteCap and close and not VT.promoteHeld() then
            local why = VT.promoteRefusal(rec, players, squads, ledger)
            if why == nil then
                promotes = promotes + 1
                local q, failure
                if VT.promoteSliced() then failure = VT.promoteQueue(rec, hours, squads, ledger) else q, failure = VT.promote(rec, hours) end
                if failure == "queued" then
                    VT.count("promoteQueued")
                elseif q ~= nil then
                    store.cars[rec.id] = nil
                    squads[#squads + 1] = q
                    VT.count("promoted")
                    work = work + 1
                else
                    VT.count("promoteRefused", failure)
                end
            else
                VT.count("held", why)
            end
        end
    end
    VT.metrics.seen, VT.metrics.gap = #players, minGap
    if VT.lure(store, players, hours, now) then work = work + 1 end
    for _, q in ipairs(squads) do
        if demotes < demoteCap and VT.foldable(q, players, now) then
            demotes = demotes + 1
            local rec = VT.recordOf(q, hours)
            local ok, why = VT.use("fold", q)
            if ok == true then
                VT.add(store, rec)
                folded = folded + 1
                VT.state.farSince[q.id] = nil
                VT.count("demoted")
                work = work + 1
            else
                VT.count("demoteRefused", why)
            end
        end
    end
    local total = #VT.records(store) + #squads - folded
    local burst = s.spawnPerTick * math.min(mult, 2)
    local capNow, seedNow = VT.ceiling("virtual", VT.scaled(s.cap)), VT.scaled(s.seedTarget)
    if VT.trafficOff() then burst = 0 end
    if VT.mapOn() and total < seedNow and burst > 0 then burst = math.max(burst, math.min(s.seedPerTick, seedNow - total)) end
    if VT.sliceOn() then
        return work + VT.burstRun({ store = store, players = players, hours = hours, total = total, cap = capNow,
            left = burst >= 1 and math.floor(burst) or 0 })
    end
    for _ = 1, burst do
        if total >= capNow then break end
        local ok, why = VT.spawnOne(store, players, hours)
        if not ok then
            VT.count("spawnRefused", why)
            break
        end
        total = total + 1
        VT.count("spawned")
        work = work + 1
    end
    return work
end

function VT.mapRoute(rec)
    local trip = rec.trip
    if type(trip) ~= "table" or trip.done == true or type(trip.points) ~= "table" then return nil end
    local CO = ProjectALife.CarOffline
    local _, _, _, index = CO.at(trip, VT.num(trip.travelled, 0))
    local flat = { math.floor(rec.x), math.floor(rec.y) }
    local last = math.min(#trip.points, index + VT.settings.mapRoutePoints)
    for i = index, last do
        flat[#flat + 1] = math.floor(trip.points[i].x)
        flat[#flat + 1] = math.floor(trip.points[i].y)
    end
    if #flat < 4 then return nil end
    return flat
end

function VT.mapRows(limit, labelOf)
    local out = {}
    local store = VT.mapOn() and VT.store() or nil
    if store == nil then return out end
    for _, rec in ipairs(VT.records(store)) do
        if #out >= limit then break end
        if tonumber(rec.x) ~= nil and tonumber(rec.y) ~= nil and VT.markerOk(rec.x, rec.y) then
            local name = type(labelOf) == "function" and labelOf(rec.faction) or nil
            local row = { x = math.floor(rec.x), y = math.floor(rec.y), members = 2, active = false, offline = true, persistent = true,
                groupId = "vt:" .. tostring(rec.id), factionId = rec.faction, vtraffic = true, police = rec.police == true,
                label = tostring(name or rec.faction or "car") .. (rec.police == true and " patrol car" or " car"),
                task = rec.police == true and "patrol" or "driving", veh = "car", activity = "driving" }
            local flat = VT.mapRoute(rec)
            if flat ~= nil then
                row.route, row.dx, row.dy, row.moving = flat, flat[#flat - 1], flat[#flat], true
            else
                row.veh, row.vx, row.vy = "parked", row.x, row.y
            end
            out[#out + 1] = row
        end
    end
    return out
end

function VT.appendMap(rows, labelOf)
    if type(rows) ~= "table" then return rows end
    for _, row in ipairs(VT.mapRows(VT.settings.mapMax, labelOf)) do rows[#rows + 1] = row end
    return rows
end

function VT.policeRows()
    local out = {}
    local store = VT.store()
    if store == nil then return out end
    for _, rec in ipairs(VT.records(store)) do
        if rec.police == true then out[#out + 1] = { id = rec.id, x = rec.x, y = rec.y, faction = rec.faction } end
    end
    return out
end

function VT.qaLine()
    local m = VT.metrics
    local store = VT.store()
    local virtual, police = 0, 0
    if store ~= nil then
        for _, rec in ipairs(VT.records(store)) do
            virtual = virtual + 1
            if rec.police == true then police = police + 1 end
        end
    end
    local squads = VT.promotedSquads()
    return "[ALIFE-QA] VirtualTraffic: row=" .. tostring(VT.on()) .. " virtual=" .. virtual .. " police=" .. police .. " promoted=" .. #squads
        .. "/" .. VT.settings.cap .. " spawned=" .. m.spawned .. " promotedTotal=" .. m.promoted .. " demoted=" .. m.demoted .. " held=" .. m.held
        .. " trips=" .. m.trips .. " refused=" .. (m.spawnRefused + m.promoteRefused + m.demoteRefused) .. " last=" .. m.lastRefusal
        .. (VT.promoteOn() and (" seen=" .. tostring(m.seen or 0) .. " gap=" .. (m.gap ~= nil and m.gap < math.huge and math.floor(m.gap) or -1)
        .. " swept=" .. tostring(m.swept or 0) .. " promoteRefused=" .. m.promoteRefused .. " spawnRefused=" .. m.spawnRefused) or "")
        .. " evicted=" .. tostring(m.evicted or 0) .. " lured=" .. tostring(m.lured or 0) .. " adopted=" .. tostring(m.adopted or 0)
        .. " mapHooked=" .. tostring(VT.state.mapHooked == true)
end

function VT.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function VT.evictFar(store, px, py)
    if not VT.rowOn("cars7_vt_evict") then return false end
    local players = VT.use("players") or {}
    if #players == 0 and tonumber(px) ~= nil and tonumber(py) ~= nil then players = { { x = px, y = py } } end
    if #players == 0 then return false end
    local worst, worstGap
    for _, rec in ipairs(VT.records(store)) do
        if tonumber(rec.x) ~= nil and tonumber(rec.y) ~= nil then
            local gap = VT.nearest(players, rec.x, rec.y)
            if worstGap == nil or gap > worstGap then worst, worstGap = rec, gap end
        end
    end
    if worst == nil or worstGap < VT.spawnAt() then return false end
    store.cars[worst.id] = nil
    VT.count("evicted")
    return true
end

VT.destSnapTiles = 120
VT.markerSnapTiles = 40

function VT.roadDest(x, y)
    if not VT.rowOn("cars8_dest_road") then return x, y end
    local graph = ProjectALife.RoadGraph
    if graph == nil or type(graph.snapToRoad) ~= "function" then return x, y end
    local sx, sy = ProjectALife.CarOffline.snap(x, y, VT.destSnapTiles)
    if sx == nil then return nil end
    return sx, sy
end

function VT.markerOk(x, y)
    if not VT.rowOn("cars8_dest_road") then return true end
    local graph = ProjectALife.RoadGraph
    if graph == nil or type(graph.snapToRoad) ~= "function" then return true end
    return ProjectALife.CarOffline.snap(x, y, VT.markerSnapTiles) ~= nil
end

function VT.lure(store, players, hours, now)
    if not VT.rowOn("cars7_vt_lure") or #players == 0 or VT.trafficOff() then return false end
    local s = VT.settings
    if now < VT.num(VT.state.nextLureMs, 0) then return false end
    VT.state.nextLureMs = now + 20000
    local best, bestGap
    for _, rec in ipairs(VT.records(store)) do
        if tonumber(rec.x) ~= nil and tonumber(rec.y) ~= nil then
            local gap = VT.nearest(players, rec.x, rec.y)
            if gap <= s.lureNearTiles then return false end
            if gap <= s.lureTiles and (bestGap == nil or gap < bestGap) then best, bestGap = rec, gap end
        end
    end
    if best == nil then return false end
    local target = players[1 + math.floor(VT.roll() * #players) % #players]
    local dx, dy = VT.roadDest(2 * target.x - best.x, 2 * target.y - best.y)
    if dx == nil then dx, dy = VT.roadDest(target.x, target.y) end
    if dx == nil then return false end
    local planned = ProjectALife.CarOffline.plan(best.x, best.y, dx, dy, s.kmh, "park", s.maxTripTiles)
    if planned == nil or VT.num(planned.total, 0) < s.lureMinTiles then return false end
    planned.speedMul = s.speedMul
    best.trip, best.hours = VT.slim(planned), hours
    VT.place(best)
    VT.state.nextLureMs = now + VT.stretch(s.lureMs) * VT.slowMult()
    VT.count("lured")
    return true
end

function VT.adopt(x, y, factionId, police, hours, px, py)
    if not VT.on() then return false, "off" end
    local store = VT.store()
    if store == nil then return false, "no_store" end
    if VT.trafficOff() then return false, "traffic_off" end
    if #VT.records(store) >= VT.ceiling("virtual", VT.scaled(VT.settings.cap)) and not VT.evictFar(store, px, py) then return false, "cap" end
    local CO = ProjectALife.CarOffline
    local s = VT.settings
    local trip
    if tonumber(px) ~= nil and tonumber(py) ~= nil then
        local dx, dy = VT.roadDest(2 * px - x, 2 * py - y)
        if dx == nil then dx, dy = VT.roadDest(px, py) end
        local planned = dx ~= nil and CO.plan(x, y, dx, dy, s.kmh, "park", s.maxTripTiles) or nil
        if planned ~= nil then
            planned.speedMul = s.speedMul
            trip = VT.slim(planned)
        end
    end
    if trip == nil then
        local graph = ProjectALife.RoadGraph
        local dest = graph ~= nil and graph.built == true and VT.pickDest(graph, x, y) or nil
        if dest == nil then return false, "no_dest" end
        trip = VT.plan(x, y, dest.x, dest.y)
        if trip == nil then return false, "no_trip" end
    end
    local rec = { trip = trip, hours = VT.num(hours, 0), faction = factionId, police = police == true }
    VT.place(rec)
    rec.vehicle = VT.use("vehicle", factionId)
    VT.add(store, rec)
    VT.count("adopted")
    return true
end

function VT.promoteOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mpcars_vt_promote") == true
end

function VT.playerKey(p, index)
    local who = p.player
    local kind = type(who)
    if (kind == "userdata" or kind == "table") and type(who.getUsername) == "function" then
        local name = who:getUsername()
        if name ~= nil then return tostring(name) end
    end
    return "p" .. tostring(index)
end

function VT.trails(players)
    local last = VT.state.lastSeen or {}
    local seen, out = {}, {}
    for index, p in ipairs(players) do
        local key = VT.playerKey(p, index)
        local prev = last[key]
        if prev ~= nil and (prev.x - p.x) ^ 2 + (prev.y - p.y) ^ 2 > VT.settings.trailMaxTiles ^ 2 then prev = nil end
        seen[key] = { x = p.x, y = p.y }
        out[index] = { x = p.x, y = p.y, ox = prev ~= nil and prev.x or p.x, oy = prev ~= nil and prev.y or p.y }
    end
    VT.state.lastSeen = seen
    return out
end

function VT.approach(ax, ay, bx, by, t)
    local rx, ry = ax - t.ox, ay - t.oy
    local vx, vy = (bx - ax) - (t.x - t.ox), (by - ay) - (t.y - t.oy)
    local vv = vx * vx + vy * vy
    local u = 0
    if vv > 0 then u = math.max(0, math.min(1, -(rx * vx + ry * vy) / vv)) end
    return math.sqrt((rx + vx * u) ^ 2 + (ry + vy * u) ^ 2)
end

function VT.inRange(rec, sx, sy, trails)
    local x, y = tonumber(rec.x), tonumber(rec.y)
    if x == nil or y == nil then return false end
    for _, t in ipairs(trails) do
        if VT.approach(sx, sy, x, y, t) <= VT.promoteAt() then return true end
    end
    return false
end

return VT
