require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeVehicleProfiles"

ProjectALife = ProjectALife or {}
if ProjectALife.CarsStart then return ProjectALife.CarsStart end

local CS = {
    data = {
        speed = { footMultiplier = 4, carKmh = 60, carMultiplier = 4, maxMultiplier = 12 },
        seed = { count = 4, cap = 6, minPlayerTiles = 400, meetShare = 0.5, meetTiles = 700, tries = 16, minProgress = 0.1,
            maxProgress = 0.9, minTripTiles = 800, maxTripTiles = 9000, giveUpTries = 60, tickMs = 1000, crewMin = 2, crewMax = 3 },
        share = { default = 0.15, ongoingCap = 6, gapHours = 6, foundPlayerTiles = 140, ledgerReserve = 2,
            perFaction = {
                alife_valley_caravan_league = 0.4, alife_truckstop = 0.35, alife_riverside_ferry_union = 0.25, alife_foundry_works = 0.25,
                alife_tollmen = 0.25, alife_scrapyard_reavers = 0.25, alife_undertakers_mc = 0.25, alife_vice_lords = 0.15,
                alife_dixie_road = 0.2, alife_prison_predators = 0.15, alife_the_tithe = 0.15, alife_police = 0.2, alife_county_law_remnants = 0.25,
                alife_vault_police = 0.2, alife_guard = 0.2, alife_guard_remnants = 0.2, alife_sf_detachment = 0.3,
                alife_commonwealth_knox = 0.25, alife_ridge_militia_league = 0.25,
            } },
        rest = { minHours = 0.5, maxHours = 2 },
        hydrate = { snapRadius = 48, laneOffset = 1.5, laneTolerance = 0.75, minPlayerTiles = 40, retryMs = 6000 },
        fuel = { min = 1, max = 1 },
        vehicles = {
            { script = "Base.CarNormal", weight = 5 }, { script = "Base.CarStationWagon", weight = 3 },
            { script = "Base.PickUpTruck", weight = 3 }, { script = "Base.Van", weight = 2 },
        },
    },
    world = {},
    state = { retryAt = {}, seedTries = 0, nextTickMs = 0, lastTopHours = nil },
    metrics = { seeded = 0, seedRefused = 0, seedMeet = 0, seedMeetMiss = 0, topUps = 0, legs = 0, arrivals = 0, hydrated = 0, dehydrated = 0,
        deferred = 0, deferredBy = {}, forced = 0 },
}
ProjectALife.CarsStart = CS

function CS.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function CS.carsAllowed()
    local options = ProjectALife.Options
    if options ~= nil and type(options.carsEnabled) == "function" then return options.carsEnabled() == true end
    return true
end

function CS.travelOn()
    return CS.on("cars_offline_travel") and CS.carsAllowed()
end

function CS.seedOn()
    return CS.travelOn() and CS.on("cars_offline_seed")
end

function CS.footMultiplier()
    if not CS.on("cars_offline_speed") then return 1 end
    local s = CS.data.speed
    return math.max(1, math.min(s.maxMultiplier, tonumber(s.footMultiplier) or 1))
end

function CS.carMultiplier()
    if not CS.on("cars_offline_speed") then return 1 end
    local s = CS.data.speed
    return math.max(1, math.min(s.maxMultiplier, tonumber(s.carMultiplier) or 1))
end

function CS.count(name, amount)
    CS.metrics[name] = (CS.metrics[name] or 0) + (amount or 1)
end

function CS.say(kind, text, force)
    local offline = ProjectALife.CarOffline
    if offline ~= nil and type(offline.log) == "function" then offline.log(kind, "seed", text, force) end
end

function CS.defer(why)
    CS.metrics.deferred = CS.metrics.deferred + 1
    CS.metrics.deferredBy[why] = (CS.metrics.deferredBy[why] or 0) + 1
end

function CS.footHours(tiles, baseTilesPerHour)
    return (tonumber(tiles) or 0) / math.max(1, (tonumber(baseTilesPerHour) or 150) * CS.footMultiplier())
end

function CS.carHours(tiles)
    local CO = ProjectALife.CarOffline
    return (tonumber(tiles) or 0) / math.max(1, CO.tilesPerHour(CS.data.speed.carKmh) * CS.carMultiplier())
end

function CS.share(factionId)
    local share = CS.data.share
    local own = share.perFaction[factionId]
    if own == nil then return 0 end
    return math.max(0, math.min(1, own))
end

function CS.eligible(factionId)
    return CS.share(factionId) > 0
end

function CS.pickWeighted(list, roll)
    local total = 0
    for _, row in ipairs(list) do total = total + (tonumber(row.weight) or 0) end
    if total <= 0 then return list[1] end
    local needle = roll() * total
    for _, row in ipairs(list) do
        needle = needle - (tonumber(row.weight) or 0)
        if needle < 0 then return row end
    end
    return list[#list]
end

function CS.pickVehicle(roll, factionId)
    local fuel = CS.data.fuel
    local profiles = ProjectALife.VehicleProfiles
    if profiles ~= nil and profiles.poolsOn() then
        local picked, _, paint = profiles.forFaction(factionId, math.floor(roll() * 2147483646),
            { minSeats = math.max(2, tonumber(CS.data.seed.crewMax) or 3), maxLength = profiles.limits.sceneLength })
        if picked ~= nil then
            local car = { script = picked, parts = {}, fuel = fuel.min + (fuel.max - fuel.min) * roll(), engine = false, newCar = true }
            if type(paint) == "table" then car.hue, car.sat, car.val = paint.h, paint.s, paint.v end
            return car
        end
    end
    local row = CS.pickWeighted(CS.data.vehicles, roll)
    return { script = row.script, parts = {}, fuel = fuel.min + (fuel.max - fuel.min) * roll(), engine = false, newCar = true }
end

function CS.pickFaction(rosters, roll, taken)
    local list = {}
    local keys = {}
    for factionId, roster in pairs(rosters or {}) do
        if type(roster) == "table" and #roster > 0 and CS.eligible(factionId) then keys[#keys + 1] = factionId end
    end
    table.sort(keys)
    for _, factionId in ipairs(keys) do
        list[#list + 1] = { id = factionId, weight = CS.share(factionId) / (1 + (taken[factionId] or 0)) }
    end
    if #list == 0 then return nil end
    return CS.pickWeighted(list, roll).id
end

function CS.segmentDistance(ax, ay, bx, by, px, py)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and ((px - ax) * dx + (py - ay) * dy) / len2 or 0
    t = math.max(0, math.min(1, t))
    local cx, cy = ax + dx * t, ay + dy * t
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

function CS.passesNear(trip, players, radius)
    local points = trip.points
    for index = 2, #points do
        local a, b = points[index - 1], points[index]
        for _, p in ipairs(players) do
            if CS.segmentDistance(a.x, a.y, b.x, b.y, p.x, p.y) <= radius then return true end
        end
    end
    return false
end

function CS.nearestPlayer(x, y, players)
    local best = math.huge
    for _, p in ipairs(players) do
        local d = math.sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2)
        if d < best then best = d end
    end
    return best
end

function CS.planTrip(sx, sy, dx, dy)
    local CO = ProjectALife.CarOffline
    local trip, why = CO.plan(sx, sy, dx, dy, CS.data.speed.carKmh, "park", CS.data.seed.maxTripTiles)
    if trip == nil then return nil, why end
    trip.speedMul = CS.carMultiplier()
    trip.auto = true
    return trip
end

function CS.restHours(roll)
    local rest = CS.data.rest
    return rest.minHours + (rest.maxHours - rest.minHours) * roll()
end

function CS.vehicleSquads()
    local w = CS.world
    local ledger = type(w.ledger) == "function" and w.ledger() or nil
    local out = {}
    if ledger == nil then return out, nil end
    for _, id in ipairs(ledger.ids()) do
        local q = ledger.peek(id)
        if q ~= nil and q.cs ~= nil and q.state ~= "wiped" and q.cs.tag ~= "vtraffic" then out[#out + 1] = q end
    end
    return out, ledger
end

function CS.squadCount()
    local list = CS.vehicleSquads()
    return #list
end

function CS.pickRoute(startId, roll)
    local graph = ProjectALife.RoadGraph
    local seed = CS.data.seed
    local node = graph.nodes[startId]
    if node == nil then return nil end
    local tree = type(graph.treeFrom) == "function" and graph.treeFrom(startId) or graph.routesFrom(startId)
    if tree == nil or type(tree.distances) ~= "table" then return nil end
    local options = {}
    for _, id in ipairs(graph.towns) do
        local len = tree.distances[id]
        local target = graph.nodes[id]
        if id ~= startId and target ~= nil and target.seeded ~= true and len ~= nil and len < math.huge
                and len >= seed.minTripTiles and len <= seed.maxTripTiles then
            options[#options + 1] = id
        end
    end
    if #options == 0 then return nil end
    table.sort(options)
    local pick = options[1 + math.floor(roll() * #options) % #options]
    return graph.nodes[pick], pick
end

function CS.lockedAt(x, y)
    local locks = ProjectALife.RegionLocks
    return locks ~= nil and type(locks.locked) == "function" and locks.locked(x, y) == true
end

function CS.plan(slot, players, roll, midRoute)
    local graph = ProjectALife.RoadGraph
    local seed = CS.data.seed
    local CO = ProjectALife.CarOffline
    local towns = graph.towns
    if graph.built ~= true or #towns < 2 then return nil, "no_graph" end
    local needMeet = midRoute and slot ~= nil and slot.meet == true
    local fallback
    for _ = 1, seed.tries do
        local startId = towns[1 + math.floor(roll() * #towns) % #towns]
        local start = graph.nodes[startId]
        local dest, destId = CS.pickRoute(startId, roll)
        if start ~= nil and dest ~= nil and not CS.lockedAt(start.x, start.y) then
            local trip = CS.planTrip(start.x, start.y, dest.x, dest.y)
            if trip ~= nil then
                local progress = 0
                if midRoute then progress = seed.minProgress + (seed.maxProgress - seed.minProgress) * roll() end
                trip.travelled = trip.total * progress
                local x, y, heading = CO.at(trip, trip.travelled)
                local snapped = graph.snapToRoad(x, y, CS.data.hydrate.snapRadius)
                if snapped ~= nil and not CS.lockedAt(snapped.x, snapped.y) then
                    local away = CS.nearestPlayer(snapped.x, snapped.y, players)
                    local free = away >= (midRoute and seed.minPlayerTiles or CS.data.share.foundPlayerTiles)
                    if free then
                        trip.heading = heading
                        local found = { trip = trip, x = snapped.x, y = snapped.y, heading = heading, startId = startId, destId = destId,
                            meets = CS.passesNear(trip, players, seed.meetTiles) }
                        if not needMeet or found.meets then return found end
                        fallback = fallback or found
                    end
                end
            end
        end
    end
    if fallback ~= nil then
        CS.count("seedMeetMiss")
        return fallback
    end
    return nil, "no_route"
end

function CS.found(factionId, plan, hours, tag)
    local w = CS.world
    local ledger = w.ledger()
    if ledger == nil then return nil, "ledger" end
    local vehicle = CS.pickVehicle(w.roll, factionId)
    local created, createError = ledger.create({ name = w.label(factionId) .. " Convoy", factionId = factionId, x = plan.x, y = plan.y,
        members = {}, foundedHours = hours, nodeId = nil,
        task = { kind = "car_trip", label = "driving", dest = plan.destId } })
    if created == nil then return nil, createError end
    local size = CS.data.seed.crewMin + math.floor(w.roll() * (CS.data.seed.crewMax - CS.data.seed.crewMin + 1))
    local specs, crewError = w.makeCrew(created.id, factionId, size, plan.x, plan.y, hours)
    if specs == nil or #specs == 0 then
        local fresh = ledger.read(created.id)
        if fresh ~= nil then ledger.remove(fresh.id, fresh.revision, "cars_start_failed") end
        return nil, crewError or "crew"
    end
    local updated = ledger.update(created.id, created.revision, function(q)
        q.vehicle, q.crew, q.carTrip = vehicle, specs, plan.trip
        q.lock = { state = "offline", gen = 1, since = w.nowMs() }
        q.lastSimulatedHours = hours
        q.decisionDueHours = hours + 1000000
        q.cs = { auto = true, tag = tag, born = hours, legs = 0, from = plan.startId, to = plan.destId }
    end)
    if updated == nil then
        local fresh = ledger.read(created.id)
        if fresh ~= nil then ledger.remove(fresh.id, fresh.revision, "cars_start_failed") end
        return nil, "ledger"
    end
    return updated
end

function CS.seedStore()
    local w = CS.world
    local store = type(w.store) == "function" and w.store() or nil
    if type(store) ~= "table" then return nil end
    return store
end

function CS.wanted()
    local seed = CS.data.seed
    return math.max(0, math.min(seed.cap, math.floor(tonumber(seed.count) or 0)))
end

function CS.takenBy()
    local taken = {}
    for _, q in ipairs((CS.vehicleSquads())) do taken[q.factionId] = (taken[q.factionId] or 0) + 1 end
    return taken
end

function CS.seedStep(force)
    if not CS.seedOn() then return 0, "off" end
    local w = CS.world
    local store = CS.seedStore()
    if store == nil then return 0, "store" end
    local wanted = CS.wanted()
    local placed = tonumber(store.placed) or 0
    if force ~= true then
        if store.seeded == true then return 0, "done" end
        if placed >= wanted then
            store.seeded = true
            return 0, "done"
        end
    end
    if CS.squadCount() >= CS.data.seed.cap then return 0, "cap" end
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true then
        CS.say("seed_refused", "reason=graph road graph is not built (graph=" .. tostring(graph ~= nil) .. "): NPC car seeding waits")
        return 0, "graph"
    end
    local players = w.players()
    if #players == 0 then return 0, "no_player" end
    local hours = w.hours()
    local slot = { meet = placed < math.ceil(wanted * CS.data.seed.meetShare) }
    local plan, why = CS.plan(slot, players, w.roll, true)
    local made, failure
    if plan ~= nil then
        local factionId = CS.pickFaction(w.rosters(), w.roll, CS.takenBy())
        if factionId ~= nil then made, failure = CS.found(factionId, plan, hours, "seed") else failure = "no_faction" end
    else
        failure = why
    end
    if made ~= nil then
        CS.count("seeded")
        if plan.meets then CS.count("seedMeet") end
        if force == true then
            CS.count("forced")
        else
            store.placed = placed + 1
            if store.placed >= wanted then store.seeded = true end
        end
        return 1
    end
    CS.count("seedRefused")
    CS.metrics.lastRefusal = tostring(failure)
    if force ~= true then
        CS.state.seedTries = CS.state.seedTries + 1
        local gaveUp = CS.state.seedTries >= CS.data.seed.giveUpTries
        if gaveUp then store.seeded = true end
        CS.say(gaveUp and "seed_gave_up" or "seed_refused", "reason=" .. tostring(failure) .. " tries=" .. CS.state.seedTries
            .. " towns=" .. (type(graph.towns) == "table" and #graph.towns or -1) .. (gaveUp and ": NPC car seeding stops for this save" or ""), gaveUp)
    end
    return 0, failure
end

function CS.forceSeed()
    if not CS.seedOn() then return 0, "off" end
    local room = math.max(0, CS.data.seed.cap - CS.squadCount())
    local made = 0
    for _ = 1, math.min(CS.wanted(), room) do
        local gained = CS.seedStep(true)
        if gained == 0 then break end
        made = made + gained
    end
    return made, room == 0 and "cap" or nil
end

function CS.topTarget(total, ours)
    local share = CS.data.share
    local cap, rate = share.ongoingCap, share.default
    local life = ProjectALife.WorldLife
    if life ~= nil then
        cap = math.max(cap, tonumber(life.carCap()) or 0)
        rate = math.max(rate, tonumber(life.carShare()) or 0)
    end
    return math.min(cap, math.max(1, math.floor((total - ours) * rate + 0.5)))
end

function CS.topUp(hours)
    if not CS.travelOn() then return 0, "off" end
    local w = CS.world
    local ledger = w.ledger()
    if ledger == nil then return 0, "ledger" end
    local share = CS.data.share
    local store = CS.seedStore()
    if store == nil or (CS.seedOn() and store.seeded ~= true) then return 0, "waiting" end
    local last = tonumber(store.lastTopHours)
    if last ~= nil and hours - last < share.gapHours then return 0, "gap" end
    local total, ours = ledger.count(), CS.squadCount()
    if ours >= CS.topTarget(total, ours) then return 0, "enough" end
    if total >= ledger.settings.maximum - share.ledgerReserve
            and not (type(ledger.carRoomOpen) == "function" and ledger.carRoomOpen() == true) then return 0, "ledger_full" end
    local players = w.players()
    if #players == 0 then return 0, "no_player" end
    local plan, why = CS.plan(nil, players, w.roll, false)
    if plan == nil then return 0, why end
    local factionId = CS.pickFaction(w.rosters(), w.roll, CS.takenBy())
    if factionId == nil then return 0, "no_faction" end
    store.lastTopHours = hours
    local made = CS.found(factionId, plan, hours, "top")
    if made == nil then return 0, "found" end
    CS.count("topUps")
    return 1
end

function CS.tripStep(q, hours, result)
    local cs = q.cs
    local trip = q.carTrip
    if type(cs) ~= "table" or type(trip) ~= "table" then return false end
    local w = CS.world
    if trip.done ~= true or trip.paused == true or q.crewFailure ~= nil then return false end
    if cs.restUntil == nil then
        cs.restUntil = hours + CS.restHours(w.roll)
        cs.legs = (tonumber(cs.legs) or 0) + 1
        CS.count("arrivals")
        local life = ProjectALife.WorldLife
        if life ~= nil then life.carStop(q, hours) end
        return "rest"
    end
    local CO = ProjectALife.CarOffline
    if hours < cs.restUntil or CO.lock(q).state ~= "offline" or not CS.travelOn() then return false end
    local graph = ProjectALife.RoadGraph
    local here = graph.nearest(q.x, q.y)
    local dest
    local life = ProjectALife.WorldLife
    if life ~= nil and here ~= nil then
        local homeId = life.carNext(q, here, hours)
        dest = homeId ~= nil and graph.nodes[homeId] or nil
    end
    if dest == nil then dest = here ~= nil and CS.pickRoute(here, w.roll) or nil end
    local nextTrip = dest ~= nil and CS.planTrip(q.x, q.y, dest.x, dest.y) or nil
    if nextTrip == nil then
        cs.restUntil = hours + CS.restHours(w.roll)
        return "rest"
    end
    q.carTrip = nextTrip
    q.task = { kind = "car_trip", label = "driving", dest = nextTrip.nodes[#nextTrip.nodes] }
    cs.restUntil = nil
    cs.to = nextTrip.nodes[#nextTrip.nodes]
    CS.count("legs")
    return "leg"
end

function CS.laneSpot(x, y, heading)
    local graph = ProjectALife.RoadGraph
    local h = CS.data.hydrate
    local rx, ry = -math.sin(heading or 0), math.cos(heading or 0)
    local cx, cy = x + rx * h.laneOffset, y + ry * h.laneOffset
    local point = graph.snapToRoad(cx, cy, 1)
    if point ~= nil and math.sqrt((point.x - cx) ^ 2 + (point.y - cy) ^ 2) <= h.laneTolerance then return cx, cy, true end
    return x, y, false
end

function CS.stageGate(q, players, now)
    if type(q.cs) ~= "table" then return true, q.x, q.y end
    local w = CS.world
    local graph = ProjectALife.RoadGraph
    local h = CS.data.hydrate
    local until_ = CS.state.retryAt[q.id]
    if until_ ~= nil and now < until_ then return false end
    local function refuse(why)
        CS.state.retryAt[q.id] = now + h.retryMs
        CS.defer(why)
        return false
    end
    if not CS.travelOn() then return refuse("off") end
    if graph == nil or graph.built ~= true then return refuse("graph") end
    local snapped = graph.snapToRoad(q.x, q.y, h.snapRadius)
    if snapped == nil then return refuse("no_road") end
    if CS.lockedAt(snapped.x, snapped.y) then return refuse("locked") end
    local near = CS.nearestPlayer(snapped.x, snapped.y, players)
    local lab = ProjectALife.Experiments
    local guard = ProjectALife.CarBaseGuard
    if lab ~= nil and lab.enabled("cars_day_fix") and guard ~= nil and type(guard.spawnDistance) == "function"
            and near >= h.minPlayerTiles and near < guard.spawnDistance() then
        CS.state.nearFails = CS.state.nearFails or {}
        CS.state.relaxed = CS.state.relaxed or {}
        local n = (CS.state.nearFails[q.id] or 0) + 1
        CS.state.nearFails[q.id] = n
        if n < 3 then return refuse("too_close") end
        CS.state.relaxed[q.id] = true
    elseif near < h.minPlayerTiles then
        return refuse("too_close")
    elseif CS.state.relaxed ~= nil then
        CS.state.relaxed[q.id], CS.state.nearFails[q.id] = nil, nil
    end
    local x, y = CS.laneSpot(snapped.x, snapped.y, q.carTrip and q.carTrip.heading or 0)
    if type(w.spotAllowed) == "function" and w.spotAllowed(x, y, players) ~= true then return refuse("view") end
    CS.state.retryAt[q.id] = nil
    return true, x, y
end

function CS.onStaged(q)
    if type(q.cs) == "table" then CS.count("hydrated") end
end

function CS.onReleased(q)
    if type(q.cs) == "table" then CS.count("dehydrated") end
end

function CS.tick(now)
    local w = CS.world
    if type(w.ledger) ~= "function" then return 0 end
    if now < CS.state.nextTickMs then return 0 end
    CS.state.nextTickMs = now + CS.data.seed.tickMs
    if not CS.travelOn() then return 0 end
    local work = CS.seedStep(false)
    if work == 0 then work = CS.topUp(w.hours()) end
    return work
end

function CS.qaLine()
    local m = CS.metrics
    local ours, parked, driving, live = 0, 0, 0, 0
    for _, q in ipairs((CS.vehicleSquads())) do
        ours = ours + 1
        local trip = q.carTrip
        if type(q.lock) == "table" and q.lock.state == "live" then live = live + 1 end
        if type(trip) == "table" and trip.done == true then parked = parked + 1 else driving = driving + 1 end
    end
    local by = {}
    for key, value in pairs(m.deferredBy) do by[#by + 1] = key .. "=" .. value end
    table.sort(by)
    local store = CS.seedStore()
    return "carsstart qa: vehicleSquads=" .. ours .. " driving=" .. driving .. " resting=" .. parked .. " live=" .. live
        .. " seeded=" .. m.seeded .. "/" .. CS.wanted() .. " seedFlag=" .. tostring(store ~= nil and store.seeded == true)
        .. " meet=" .. m.seedMeet .. " meetMiss=" .. m.seedMeetMiss .. " refused=" .. m.seedRefused .. " topUps=" .. m.topUps
        .. " legs=" .. m.legs .. " arrivals=" .. m.arrivals .. " hydrated=" .. m.hydrated .. " dehydrated=" .. m.dehydrated
        .. " deferred=" .. m.deferred .. (#by > 0 and (" by " .. table.concat(by, ",")) or "")
        .. " footX=" .. CS.footMultiplier() .. " carX=" .. CS.carMultiplier()
end

return CS
