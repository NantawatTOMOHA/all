require "ProjectALife/World/ALifeEncounterDirector"
require "ProjectALife/World/ALifeWorldPressure"
require "ProjectALife/Core/ALifePlayerLocator"
require "ProjectALife/Driving/ALifeCarCrewMatch"

ProjectALife = ProjectALife or {}
if ProjectALife.TrafficSeed then return ProjectALife.TrafficSeed end

local T = {
    settings = { minTiles = 150, maxTiles = 400, minCars = 2, maxCars = 4, delayMs = 15000, scanMs = 3000, gapMs = 4000, maxTries = 12,
        crew = 2, busyMs = 120000, draws = 8, encounterId = "traveler", retryMs = 120000, maxRetries = 10, snapTiles = 48, backoffMaxMs = 120000, backoffGiveUp = 4 },
    state = nil,
    seen = nil,
    busy = nil,
    last = "waiting",
    adapters = nil,
    metrics = { tries = 0, spawned = 0, refused = 0, police = 0, skipped = 0, lastRefusal = "none" },
}
ProjectALife.TrafficSeed = T

function T.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars2_traffic_seed") == true
end

function T.server()
    return not (type(isClient) == "function" and isClient() == true)
end

function T.roll(limit)
    if type(ZombRand) == "function" then return ZombRand(limit) end
    return 0
end

function T.hours()
    local hours = 0
    if type(getGameTime) == "function" then hours = getGameTime():getWorldAgeHours() end
    return tonumber(hours) or 0
end

function T.use(name, ...)
    local a = T.adapters
    if a ~= nil and type(a[name]) == "function" then return a[name](...) end
    return T[name .. "Live"](...)
end

function T.playersLive()
    local out = {}
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" then return out end
    for _, player in ipairs(locator.list()) do
        local position = locator.position(player)
        if position ~= nil then
            position.player = player
            out[#out + 1] = position
        end
    end
    return out
end

function T.trafficLive(px, py)
    local server = ProjectALife.Cars6Server
    if server == nil or type(server.use) ~= "function" then return 0, 0 end
    local active, near = server.use("travelerCount", px, py)
    return tonumber(active) or 0, tonumber(near) or 0
end

function T.capsLive()
    local c6 = ProjectALife.Cars6
    if c6 == nil then return { maxActive = 6, maxNear = 2, nearTiles = 250 } end
    if type(c6.trafficCaps) == "function" then return c6.trafficCaps() end
    return c6.data.traffic
end

function T.roadPointLive(px, py, minimum, maximum)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.roadPointNear) ~= "function" then return nil end
    return director.roadPointNear(px, py, minimum, maximum)
end

function T.inSightLive(x, y)
    local pressure = ProjectALife.WorldPressure
    if pressure == nil or type(pressure.inSight) ~= "function" then return false end
    return pressure.inSight(x, y, 0) == true
end

function T.want(f)
    local c = T.settings
    if type(f) ~= "table" then return 0, "no_facts" end
    if f.players ~= true then return 0, "no_players" end
    local options = ProjectALife.Options
    if options ~= nil and type(options.carTrafficOff) == "function" and options.carTrafficOff() then return 0, "traffic_off" end
    if (tonumber(f.near) or 0) > 0 then return 0, "traffic_present" end
    local room = (tonumber(f.maxActive) or 0) - (tonumber(f.active) or 0)
    if room <= 0 then return 0, "active_cap" end
    local wanted = c.minCars + math.max(0, math.floor(tonumber(f.unit) or 0))
    wanted = math.max(c.minCars, math.min(c.maxCars, wanted))
    if options ~= nil and type(options.carTrafficCount) == "function" then wanted = options.carTrafficCount(wanted) end
    return math.min(wanted, room), "seed"
end

function T.nearOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars_day_fix") == true
end

function T.ring(near)
    local c = T.settings
    local guard = ProjectALife.CarBaseGuard
    local wanted = guard ~= nil and type(guard.spawnDistance) == "function" and guard.spawnDistance() or 0
    if near == true and T.nearOn() then
        local first = math.max(70, wanted)
        return first, first + 80
    end
    local low = math.max(c.minTiles, wanted)
    return low, math.max(c.maxTiles, low + 250)
end

function T.pickPoint(px, py, near)
    local c = T.settings
    local low, high = T.ring(near)
    for _ = 1, c.draws do
        local point = T.use("roadPoint", px, py, low, high)
        if point ~= nil then
            local gap = math.sqrt((point.x - px) ^ 2 + (point.y - py) ^ 2)
            if gap >= low and gap <= high and not T.use("inSight", point.x, point.y) then return point end
        end
    end
    if T.graphOn() then return T.graphPoint(px, py, near) end
    return nil
end

function T.graphOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mpcars_seed_graph") == true
end

function T.graphPoint(px, py, near)
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.snapToRoad) ~= "function" then return nil end
    local c = T.settings
    local low, high = T.ring(near)
    for _ = 1, c.draws do
        local angle = T.roll(3600) / 3600 * 2 * math.pi
        local reach = low + (high - low) * T.roll(1000) / 1000
        local point = graph.snapToRoad(px + math.cos(angle) * reach, py + math.sin(angle) * reach, c.snapTiles)
        if point ~= nil then
            local gap = math.sqrt((point.x - px) ^ 2 + (point.y - py) ^ 2)
            if gap >= low and gap <= high and not T.use("inSight", point.x, point.y) then
                T.metrics.graphPoints = (T.metrics.graphPoints or 0) + 1
                return { x = point.x, y = point.y, z = 0, graph = true }
            end
        end
    end
    return nil
end

function T.sliceOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfd_seed_slice") == true
end

function T.graphReady()
    local graph = ProjectALife.RoadGraph
    return graph ~= nil and graph.built == true and type(graph.snapToRoad) == "function"
end

function T.pickStepped(state)
    local c = T.settings
    local p = state.pick
    if p == nil then
        p = { near = state.spawned == 0 and state.nearTried ~= true, i = 0, graph = false, second = false }
        state.pick = p
    end
    local px, py = state.x, state.y
    local low, high = T.ring(p.near)
    local point
    if not p.graph then
        local found
        if T.stepOn() then
            local done
            done, found = T.roadDraw(p, px, py, low, high)
            if not done then return nil, true end
            p.i = p.i + 1
        else
            p.i = p.i + 1
            found = T.use("roadPoint", px, py, low, high)
        end
        if found ~= nil then
            local gap = math.sqrt((found.x - px) ^ 2 + (found.y - py) ^ 2)
            if gap >= low and gap <= high and not T.use("inSight", found.x, found.y) then point = found end
        end
        if point == nil and p.i >= c.draws then
            if T.graphOn() and T.graphReady() then
                p.graph, p.i = true, 0
                return nil, true
            end
            p.i = c.draws + 1
        end
    else
        p.i = p.i + 1
        local angle = T.roll(3600) / 3600 * 2 * math.pi
        local reach = low + (high - low) * T.roll(1000) / 1000
        local snapped = ProjectALife.RoadGraph.snapToRoad(px + math.cos(angle) * reach, py + math.sin(angle) * reach, c.snapTiles)
        if snapped ~= nil then
            local gap = math.sqrt((snapped.x - px) ^ 2 + (snapped.y - py) ^ 2)
            if gap >= low and gap <= high and not T.use("inSight", snapped.x, snapped.y) then
                T.metrics.graphPoints = (T.metrics.graphPoints or 0) + 1
                point = { x = snapped.x, y = snapped.y, z = 0, graph = true }
            end
        end
    end
    if point ~= nil then
        state.pick = nil
        return point, false
    end
    if p.i < c.draws then return nil, true end
    if not p.second and p.near and T.nearOn() then
        state.pick = { near = false, i = 0, graph = false, second = true }
        return nil, true
    end
    state.pick = nil
    return nil, false
end

T.slice = { budgetMs = 2, clockStepMs = 1 }
T.phase = {}
T.phaseNames = { "begin", "draw", "zones", "faction", "place" }

function T.stepOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf25_traffic_seed_slice") == true and T.sliceOn()
end

function T.clock()
    local a = T.adapters
    if a ~= nil and type(a.clock) == "function" then return tonumber(a.clock()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function T.yielded()
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.more) == "function" then slice.more("traffic_seed") end
end

function T.notePhase(name, spent)
    local row = T.phase[name]
    if row == nil then
        row = { n = 0, maxMs = 0 }
        T.phase[name] = row
    end
    row.n = row.n + 1
    if spent > row.maxMs then row.maxMs = spent end
end

function T.phaseText()
    if not T.stepOn() then return "" end
    local parts = {}
    for index = 1, #T.phaseNames do
        local row = T.phase[T.phaseNames[index]]
        if row ~= nil then parts[#parts + 1] = T.phaseNames[index] .. ":" .. row.n .. "/" .. row.maxMs end
    end
    if #parts == 0 then return " phaseMaxMs=none" end
    return " phaseMaxMs=" .. table.concat(parts, ",")
end

function T.phaseOf(state)
    if state.point == nil and state.faction == nil then return "draw" end
    if state.faction == nil then return "faction" end
    return "place"
end

function T.timed(state, entry, now, hours)
    local phase = T.phaseOf(state)
    local at = T.clock()
    local done = T.attempt(state, entry, now, hours)
    T.notePhase(phase, math.max(0, T.clock() - at))
    return done and 1 or 0
end

function T.opened(state, now, began)
    state.nextAt = now + T.settings.gapMs
    state.opened = true
    T.yielded()
    T.notePhase("begin", math.max(0, T.clock() - began))
    return 1
end

function T.roadDraw(p, px, py, low, high)
    if p.road == nil then
        local a = T.adapters
        if a ~= nil and type(a.roadPoint) == "function" and type(a.roadJob) ~= "function" then
            p.road = false
        else
            p.road = T.use("roadJob", px, py, low, high) or false
        end
    end
    local job = p.road
    if job == false then
        p.road = nil
        return true, T.use("roadPoint", px, py, low, high)
    end
    if T.use("roadStep", job) ~= true then
        T.yielded()
        return false, nil
    end
    p.road = nil
    return true, T.use("roadResult", job)
end

function T.roadJobLive(px, py, low, high)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.roadJob) ~= "function" or type(director.roadStep) ~= "function" then return nil end
    return director.roadJob(px, py, low, high)
end

function T.roadStepLive(job)
    return ProjectALife.EncounterDirector.roadStep(job, math.max(1, T.slice.budgetMs - T.slice.clockStepMs), T.clock) == true
end

function T.roadResultLive(job)
    if job.zonesMs ~= nil then T.notePhase("zones", job.zonesMs) end
    return ProjectALife.EncounterDirector.roadFinish(job)
end

function T.loadedLive(x, y)
    if type(getCell) ~= "function" then return false end
    local cell = getCell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return false end
    return cell:getGridSquare(math.floor(x), math.floor(y), 0) ~= nil
end

function T.virtualLive(point, faction, police, hours, px, py)
    local vt = ProjectALife.VirtualTraffic
    if vt == nil or type(vt.adopt) ~= "function" then return false, "no_virtual" end
    return vt.adopt(point.x, point.y, faction.id, police, hours, px, py)
end

function T.calm(faction)
    local rules = ProjectALife.FactionSpawnRules
    return not (rules ~= nil and type(rules.hostile) == "function" and rules.hostile(faction) == true)
end

function T.pickFactionLive(point, wantPolice, hours)
    local rules = ProjectALife.FactionSpawnRules
    local catalog = ProjectALife.Catalog and ProjectALife.Catalog.current
    if rules == nil or catalog == nil or type(rules.pickList) ~= "function" or type(rules.pickAt) ~= "function" then return nil end
    local day, hour = hours / 24, math.floor((hours + 7) % 24)
    local match = ProjectALife.CarCrewMatch
    local unit = T.roll(1000) / 1000
    if wantPolice and match ~= nil then
        local law = rules.pickList(catalog, nil, nil, day, hour, nil, function(faction)
            return T.calm(faction) and match.blocOfFaction(faction.id) == "law"
        end)
        local picked = rules.pickAt(law, point, unit)
        if picked ~= nil then return picked end
    end
    local rows = rules.pickList(catalog, nil, nil, day, hour, nil, T.calm)
    if match ~= nil then rows = match.areaRows(rows, point) end
    return rules.pickAt(rows, point, unit)
end

function T.factionOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf29_traffic_faction_slice") == true and T.sliceOn()
end

function T.factionBegin(point, wantPolice, hours)
    local rules = ProjectALife.FactionSpawnRules
    local catalog = ProjectALife.Catalog and ProjectALife.Catalog.current
    if rules == nil or catalog == nil or type(rules.pickList) ~= "function" or type(rules.pickAt) ~= "function"
            or type(rules.listBegin) ~= "function" or rules.pickList ~= rules.pickListStock then return nil end
    local day, hour = hours / 24, math.floor((hours + 7) % 24)
    local match = ProjectALife.CarCrewMatch
    local job = { rules = rules, catalog = catalog, day = day, hour = hour, match = match, point = point,
        unit = T.roll(1000) / 1000 }
    if wantPolice and match ~= nil then
        job.stage = "law"
        job.list = rules.listBegin(catalog, nil, nil, day, hour, nil, function(faction)
            return T.calm(faction) and match.blocOfFaction(faction.id) == "law"
        end)
    else
        job.stage = "calm"
        job.list = rules.listBegin(catalog, nil, nil, day, hour, nil, T.calm)
    end
    return job
end

function T.factionStep(job)
    local rules = job.rules
    local clock = T.clock
    local budget = T.slice.budgetMs - T.slice.clockStepMs
    if budget < 1 then budget = 1 end
    if not rules.listStep(job.list, clock() + budget, clock) then return false end
    if job.stage == "law" then
        local picked = rules.pickAt(job.list.rows, job.point, job.unit)
        if picked ~= nil then
            job.result = picked
            return true
        end
        job.stage = "calm"
        job.list = rules.listBegin(job.catalog, nil, nil, job.day, job.hour, nil, T.calm)
        return false
    end
    local rows = job.list.rows
    if job.match ~= nil then rows = job.match.areaRows(rows, job.point) end
    job.result = rules.pickAt(rows, job.point, job.unit)
    return true
end

function T.factionDraw(state, point, wantPolice, hours)
    local a = T.adapters
    if not T.factionOn() or (a ~= nil and type(a.pickFaction) == "function") then
        return T.use("pickFaction", point, wantPolice, hours), false
    end
    local job = state.factionJob
    if job ~= nil and job.point ~= point then job = nil end
    if job == nil then
        job = T.factionBegin(point, wantPolice, hours)
        if job == nil then return T.use("pickFaction", point, wantPolice, hours), false end
        state.factionJob = job
    end
    if not T.factionStep(job) then
        T.metrics.factionSlices = (T.metrics.factionSlices or 0) + 1
        T.yielded()
        return nil, true
    end
    state.factionJob = nil
    return job.result, false
end

function T.carOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf17_spawn_slice") == true
end

function T.requestIdFor(now)
    return "trafficseed:" .. tostring(math.floor(now))
end

function T.carKeep(state, point, faction)
    state.point, state.faction = point, faction
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.more) == "function" then slice.more("traffic_seed") end
    return true
end

-- held for the car site search: same pick and request time, ask again on the next tick
function T.carWait(state, point, faction)
    if state.carNow == nil or not T.carOn() then return false end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil or type(arrivals.sliceReady) ~= "function" or arrivals.sliceReady(T.requestIdFor(state.carNow)) then return false end
    return T.carKeep(state, point, faction)
end

function T.carHeld(state, reason, point, faction, now)
    if reason ~= "car_site_pending" or not T.carOn() then return false end
    state.carNow = state.carNow or now
    return T.carKeep(state, point, faction)
end

-- the resumed spawn went through or was refused: an untaken search is dropped
function T.carDone(state)
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.sliceDrop) == "function" then arrivals.sliceDrop(T.requestIdFor(state.carNow)) end
    state.carNow = nil
end

function T.farOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("veh_seed_far") == true
end

-- virtual traffic cannot take a car at all: the old live spawn runs
T.farFallback = { off = true, no_store = true, no_dest = true, no_trip = true, no_virtual = true }

-- veh_seed_far: the seeded car stays at its picked road point as a virtual car, 150 to 400 tiles out
function T.farHanded(state, point, faction)
    state.spawned = state.spawned + 1
    state.fails = nil
    T.metrics.virtual = (T.metrics.virtual or 0) + 1
    T.metrics.far = (T.metrics.far or 0) + 1
    T.say("car " .. state.spawned .. " of " .. state.want .. " far: faction=" .. tostring(faction.id) .. " at "
        .. math.floor(point.x) .. "," .. math.floor(point.y))
    if state.spawned >= state.want then T.finish(state, "seeded") end
    return true
end

function T.spawnLive(entry, point, faction, now, hours, after)
    local service = ProjectALife.DebugService
    local director = ProjectALife.EncounterDirector
    local encounters = ProjectALife.Encounters
    if service == nil or type(service.hostileProfileIds) ~= "function" or director == nil or encounters == nil then return false, "service_unavailable" end
    local guard = ProjectALife.CarBaseGuard
    if guard ~= nil and type(point) == "table" and guard.refuses(point.x, point.y) then return false, "near_base" end
    if guard ~= nil and type(point) == "table" and type(guard.ambientRefusal) == "function" then
        local close = guard.ambientRefusal(point.x, point.y)
        if close ~= nil then return false, close end
    end
    local definition = encounters.get(T.settings.encounterId)
    if definition == nil then return false, "no_definition" end
    local wanted = T.settings.crew
    if type(director.capacityLeft) == "function" then wanted = math.min(wanted, director.capacityLeft()) end
    if wanted <= 0 then return false, "no_capacity" end
    local profiles = service.hostileProfileIds(wanted, math.floor(now), faction.id, true)
    if type(profiles) ~= "table" or #profiles == 0 then return false, "no_profiles" end
    local requestId = T.requestIdFor(now)
    local route, heading
    if type(director.routeFor) == "function" then
        local ok, value = pcall(director.routeFor, definition, point)
        if ok then route = value end
    end
    if type(director.headingFor) == "function" then
        local ok, value = pcall(director.headingFor, definition, point)
        if ok then heading = value end
    end
    local options = { transit = true }
    if type(after) == "function" then
        options.after = function(landed, why) after(landed == true, why or (landed ~= true and "spawn_refused" or nil), requestId) end
    end
    local ok, reason, result = ProjectALife.WorldPressure.spawn(service, entry.player, {
        requestId = requestId, origin = "director", count = #profiles, profileIds = profiles, factionId = faction.id,
        x = point.x, y = point.y, z = 0, distance = 0, separation = 2, radius = 24, mode = definition.mode or "roam",
        profile = definition.profile, conducts = definition.conducts, animation = "normal", encounterId = definition.id,
        route = route, heading = heading, carSlice = T.carOn() or nil,
    }, hours, options)
    if ok and type(result) == "table" and result.pending == true then return "pending", nil, requestId end
    if not ok then return false, reason or "spawn_refused" end
    return true, nil, requestId
end

function T.watchLive(requestId, done)
    local service = ProjectALife.DebugService
    if service == nil or type(service.watchGroup) ~= "function" then return false end
    service.watchGroup(requestId, function(outcome) done(type(outcome) == "table" and tonumber(outcome.active) or 0) end)
    return true
end

function T.say(text)
    T.last = text
    print("[ALIFE-ROAD] traffic seed: " .. text)
end

function T.finish(state, why)
    state.done, state.why = true, why
    T.busy = nil
    T.say("done (" .. tostring(why) .. "), cars " .. tostring(state.spawned or 0) .. " of " .. tostring(state.want or 0))
end

function T.backoffOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfd_seed_backoff") == true
end

function T.refuse(state, reason, spawnSide)
    state.tries = (state.tries or 0) + 1
    if spawnSide == true and T.backoffOn() then
        state.fails = (state.fails or 0) + 1
        local wait = math.min(T.settings.backoffMaxMs, T.settings.gapMs * 2 ^ (state.fails - 1))
        local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
        state.nextAt = now + wait
        if state.fails >= T.settings.backoffGiveUp then
            state.tries = math.max(state.tries, T.settings.maxTries)
        end
    end
    T.metrics.refused = T.metrics.refused + 1
    T.metrics.lastRefusal = tostring(reason)
    T.busy = nil
    if state.tries >= T.settings.maxTries then T.finish(state, "gave_up:" .. tostring(reason)) end
    return false
end

function T.begin(entry, now)
    local px, py = tonumber(entry.x) or entry.player:getX(), tonumber(entry.y) or entry.player:getY()
    local caps = T.use("caps")
    local active, near = T.use("traffic", px, py)
    local want, why = T.want({ players = true, active = active, near = near, maxActive = caps.maxActive,
        unit = T.roll(T.settings.maxCars - T.settings.minCars + 1) })
    T.state = { want = want, spawned = 0, tries = 0, police = false, nextAt = now, x = px, y = py }
    if want <= 0 then
        T.metrics.skipped = T.metrics.skipped + 1
        T.finish(T.state, why)
    else
        T.say("seeding " .. want .. " cars, " .. T.settings.minTiles .. " to " .. T.settings.maxTiles .. " tiles out")
    end
    return T.state
end

function T.attempt(state, entry, now, hours)
    local point = state.point
    state.point = nil
    if point == nil and state.pick == nil then
        local caps = T.use("caps")
        local active, near = T.use("traffic", state.x, state.y)
        if active >= (tonumber(caps.maxActive) or 0) then return T.finish(state, "active_cap") end
        if near >= (tonumber(caps.maxNear) or 0) then return T.finish(state, "near_cap") end
        T.metrics.tries = T.metrics.tries + 1
    end
    if point == nil then
        if T.sliceOn() then
            local more
            point, more = T.pickStepped(state)
            if point ~= nil then
                state.point = point
                return true
            end
            if more then return true end
        else
            point = T.pickPoint(state.x, state.y, state.spawned == 0 and state.nearTried ~= true)
            if point == nil and state.spawned == 0 and state.nearTried ~= true and T.nearOn() then
                point = T.pickPoint(state.x, state.y)
            end
        end
        if point == nil then return T.refuse(state, "no_unseen_road") end
    end
    local match = ProjectALife.CarCrewMatch
    local faction = state.faction
    state.faction = nil
    if faction == nil then
        local town = match ~= nil and type(match.areaAt) == "function" and match.areaAt(point.x, point.y) == "town"
        local more
        faction, more = T.factionDraw(state, point, town and not state.police, hours)
        if more then
            state.point = point
            return true
        end
        if faction == nil then return T.refuse(state, "no_faction") end
        if T.sliceOn() then
            state.point, state.faction = point, faction
            return true
        end
    end
    local police = match ~= nil and match.blocOfFaction(faction.id) == "law"
    -- a held car crew keeps the spawn picked when it was held, even if the point unloaded meanwhile
    if point.graph == true and state.carNow == nil and not T.use("loaded", point.x, point.y) then
        local handed, why = T.use("virtual", point, faction, police, hours, state.x, state.y)
        if not handed then return T.refuse(state, "virtual_" .. tostring(why), true) end
        state.spawned = state.spawned + 1
        state.fails = nil
        T.metrics.virtual = (T.metrics.virtual or 0) + 1
        T.say("car " .. state.spawned .. " of " .. state.want .. " virtual: faction=" .. tostring(faction.id) .. " at "
            .. math.floor(point.x) .. "," .. math.floor(point.y))
        if state.spawned >= state.want then T.finish(state, "seeded") end
        return true
    end
    if state.carNow == nil and T.farOn() then
        local handed, why = T.use("virtual", point, faction, police, hours, state.x, state.y)
        if handed then return T.farHanded(state, point, faction) end
        if not T.farFallback[tostring(why)] then return T.refuse(state, "virtual_" .. tostring(why), true) end
        T.metrics.farFallback = (T.metrics.farFallback or 0) + 1
    end
    if T.carWait(state, point, faction) then return true end
    local function landed(ok, reason, requestId)
        if not ok then return T.refuse(state, reason, true) end
        local function settled(count)
            T.busy = nil
            if (tonumber(count) or 0) <= 0 then
                T.refuse(state, "crew_not_created", true)
                return
            end
            state.spawned = state.spawned + 1
            state.fails = nil
            T.metrics.spawned = T.metrics.spawned + 1
            if police then
                state.police = true
                T.metrics.police = T.metrics.police + 1
            end
            T.say("car " .. state.spawned .. " of " .. state.want .. ": faction=" .. tostring(faction.id) .. " at " .. math.floor(point.x)
                .. "," .. math.floor(point.y))
            if state.spawned >= state.want then T.finish(state, "seeded") end
        end
        T.busy, T.busyAt = requestId or true, now
        if not T.use("watch", requestId, settled) then settled(1) end
        return true
    end
    -- #405: with perf16_arrival_queue the car's road search runs over the next ticks;
    -- the seed stays busy meanwhile and carries on in landed() when the spawn ran.
    local after = nil
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.aheadOn) == "function" and arrivals.aheadOn() then
        after = function(ok, reason, requestId)
            T.busy = nil
            landed(ok, reason, requestId)
        end
    end
    local ok, reason, requestId = T.use("spawn", entry, point, faction, state.carNow or now, hours, after)
    if ok == "pending" then
        T.busy, T.busyAt = requestId or true, now
        return true
    end
    if not ok and T.carHeld(state, reason, point, faction, now) then return true end
    if state.carNow ~= nil then T.carDone(state) end
    return landed(ok, reason, requestId)
end

function T.tick(now, hours)
    if not T.server() or not T.on() then return 0 end
    local state = T.state
    now = tonumber(now) or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if state ~= nil and state.done == true then
        if not T.retryDue(state, now) then return 0 end
        state = nil
    end
    if T.busy ~= nil then
        if now - (T.busyAt or now) <= T.settings.busyMs then return 0 end
        if state ~= nil then T.refuse(state, "spawn_timeout") end
        T.busy = nil
        return 0
    end
    local resume = state ~= nil and ((state.pick ~= nil or state.point ~= nil or state.faction ~= nil) and T.sliceOn() or state.carNow ~= nil)
    if state ~= nil and state.opened == true then
        state.opened = nil
        resume = true
    end
    if not resume then
        if now < (T.nextScanMs or 0) then return 0 end
        T.nextScanMs = now + T.settings.scanMs
    end
    local players = T.use("players")
    local entry = players[1]
    if entry == nil or entry.player == nil then return 0 end
    if state == nil then
        T.seen = T.seen or now
        if now - T.seen < T.settings.delayMs then return 0 end
        local began
        if T.stepOn() then began = T.clock() end
        state = T.begin(entry, now)
        if state.done == true then return 0 end
        if began ~= nil then return T.opened(state, now, began) end
    end
    if not resume then
        if now < state.nextAt then return 0 end
        state.nextAt = now + T.settings.gapMs
    end
    hours = tonumber(hours) or T.hours()
    if T.stepOn() then return T.timed(state, entry, now, hours) end
    return T.attempt(state, entry, now, hours) and 1 or 0
end

function T.retryDue(state, now)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("mpcars_seed_server") ~= true then return false end
    if string.sub(tostring(state.why), 1, 8) ~= "gave_up:" or (state.spawned or 0) >= (state.want or 0) then return false end
    if (T.metrics.retries or 0) >= T.settings.maxRetries then return false end
    if state.retryAt == nil then state.retryAt = now + T.settings.retryMs end
    if now < state.retryAt then return false end
    T.metrics.retries = (T.metrics.retries or 0) + 1
    T.state, T.seen, T.busy = nil, now - T.settings.delayMs, nil
    return true
end

function T.reset()
    T.state, T.seen, T.busy, T.nextScanMs = nil, nil, nil, 0
    T.last = "waiting"
    T.phase = {}
    T.metrics = { tries = 0, spawned = 0, refused = 0, police = 0, skipped = 0, lastRefusal = "none" }
end

function T.qaLine()
    local m, s = T.metrics, T.state or {}
    return "[ALIFE-QA] TrafficSeed: row=" .. tostring(T.on()) .. " want=" .. tostring(s.want or 0) .. " spawned=" .. m.spawned
        .. " police=" .. m.police .. " tries=" .. m.tries .. " refused=" .. m.refused .. " lastRefusal=" .. m.lastRefusal
        .. " done=" .. tostring(s.done == true) .. " last=" .. tostring(T.last)
        .. (T.graphOn() and (" graphPoints=" .. tostring(m.graphPoints or 0) .. " virtual=" .. tostring(m.virtual or 0)) or "")
        .. T.phaseText()
end

return T
