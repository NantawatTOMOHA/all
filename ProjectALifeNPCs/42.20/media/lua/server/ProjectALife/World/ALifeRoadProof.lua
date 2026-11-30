require "ProjectALife/World/ALifeEncounterDirector"
require "ProjectALife/World/ALifeWorldPressure"
require "ProjectALife/Core/ALifeActorRegistry"
require "ProjectALife/Core/ALifePlayerLocator"

ProjectALife = ProjectALife or {}

local Proof = {
    KEY = "roadProof",
    settings = { minTiles = 40, maxTiles = 70, retryHours = 10 / 60, maxTries = 6, delayMs = 15000,
        scanMs = 2000, busyMs = 120000, newSaveHours = 1, draws = 8, encounterId = "traveler" },
    seen = {},
    busy = nil,
    last = "waiting",
    metrics = { tries = 0, spawned = 0, refused = 0, lastRefusal = "none" },
}
ProjectALife.RoadProof = Proof

function Proof.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("roadspawn_proof") == true and Proof.devOk()
end

-- devmode_roadproof: the proof car is a debug-mode check
function Proof.devOk()
    local dev = ProjectALife.DevMode
    return type(dev) ~= "table" or type(dev.roadProofOn) ~= "function" or dev.roadProofOn() == true
end

function Proof.moreOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfm_roadproof_more") == true
end

function Proof.server()
    if type(isClient) == "function" and isClient() == true then return false end
    return true
end

function Proof.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Proof.roll(limit)
    if type(ZombRand) == "function" then return ZombRand(limit) end
    return 0
end

function Proof.hours()
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or ProjectALife.WorldPressure.hours(0)
end

function Proof.registry()
    return Proof.adapters ~= nil and Proof.adapters.actors or ProjectALife.ActorRegistry
end

function Proof.load()
    local actors = Proof.registry()
    if actors == nil or type(actors.getWorldValue) ~= "function" then return nil end
    local saved = actors.getWorldValue(Proof.KEY)
    if type(saved) ~= "table" then return {} end
    return saved
end

function Proof.save(state)
    local actors = Proof.registry()
    if actors == nil or type(actors.setWorldValue) ~= "function" then return false end
    return actors.setWorldValue(Proof.KEY, state) == true
end

function Proof.players()
    if Proof.adapters ~= nil and type(Proof.adapters.players) == "function" then return Proof.adapters.players() or {} end
    local result = {}
    pcall(function()
        local locator = ProjectALife.PlayerLocator
        if locator == nil then return end
        for _, player in ipairs(locator.list()) do
            local position = locator.position(player)
            if position ~= nil then
                position.player = player
                result[#result + 1] = position
            end
        end
    end)
    return result
end

function Proof.keyOf(player)
    local welcome = ProjectALife.TownWelcome
    if welcome ~= nil and type(welcome.keyOf) == "function" then
        local ok, key = pcall(welcome.keyOf, player)
        if ok and key ~= nil then return tostring(key) end
    end
    local name = "player"
    pcall(function() name = tostring(player:getUsername() or player:getDisplayName() or name) end)
    return name
end

function Proof.survived(player)
    if type(player.getHoursSurvived) ~= "function" then return nil end
    local hours = tonumber(player:getHoursSurvived())
    if hours == nil or hours ~= hours then return nil end
    return hours
end

function Proof.say(text)
    Proof.last = text
    print("[ALIFE-ROAD] " .. text)
end

function Proof.finish(state, why)
    state.done = true
    state.why = why
    Proof.save(state)
    Proof.busy = nil
    Proof.job = nil
    Proof.finished = true
end

function Proof.refuse(state, reason, hours)
    state.tries = (tonumber(state.tries) or 0) + 1
    state.lastReason = tostring(reason)
    Proof.metrics.refused = Proof.metrics.refused + 1
    Proof.metrics.lastRefusal = tostring(reason)
    Proof.busy = nil
    Proof.job = nil
    local left = Proof.settings.maxTries - state.tries
    if left <= 0 then
        Proof.say("proof car given up after " .. state.tries .. " tries, last refusal: " .. tostring(reason))
        Proof.finish(state, "gave_up:" .. tostring(reason))
        return false
    end
    state.nextHours = hours + Proof.settings.retryHours
    Proof.save(state)
    Proof.say("proof car refused: " .. tostring(reason) .. " (try " .. state.tries .. " of " .. Proof.settings.maxTries
        .. ", next in 10 game minutes)")
    return false
end

function Proof.pickPoint(player, px, py)
    local director = ProjectALife.EncounterDirector
    if director == nil or type(director.roadPointNear) ~= "function" then return nil, "no_director" end
    local pressure = ProjectALife.WorldPressure
    local first
    for _ = 1, Proof.settings.draws do
        local ok, point = pcall(director.roadPointNear, px, py, Proof.settings.minTiles, Proof.settings.maxTiles)
        if ok and point ~= nil then
            first = first or point
            local seen = false
            if pressure ~= nil and type(pressure.inSight) == "function" then
                local asked, answer = pcall(pressure.inSight, point.x, point.y, 0)
                seen = asked and answer == true
            end
            if not seen then return point end
        end
    end
    if first ~= nil then return first end
    return nil, "no_road_point"
end

function Proof.pickFaction(point, hours)
    local rules, catalog = ProjectALife.FactionSpawnRules, ProjectALife.Catalog and ProjectALife.Catalog.current
    if rules == nil or catalog == nil or type(rules.pick) ~= "function" then return nil end
    local day, hour = hours / 24, math.floor((hours + 7) % 24)
    local calm = function(candidate)
        if type(rules.hostile) == "function" and rules.hostile(candidate) == true then return false end
        return true
    end
    local faction = rules.pick(catalog, point, nil, Proof.roll(1000) / 1000, nil, day, hour, nil, calm)
    if faction == nil then
        faction = rules.pick(catalog, point, Proof.settings.encounterId, Proof.roll(1000) / 1000, true)
    end
    return faction
end

function Proof.attemptWhole(state, entry, now, hours)
    local player = entry.player
    local service = ProjectALife.DebugService
    local director = ProjectALife.EncounterDirector
    local encounters = ProjectALife.Encounters
    if service == nil or type(service.hostileProfileIds) ~= "function" or director == nil or encounters == nil then
        return Proof.refuse(state, "service_unavailable", hours)
    end
    local definition = encounters.get(Proof.settings.encounterId)
    if definition == nil then return Proof.refuse(state, "no_definition", hours) end
    Proof.metrics.tries = Proof.metrics.tries + 1
    local point, why = Proof.pickPoint(player, tonumber(entry.x) or player:getX(), tonumber(entry.y) or player:getY())
    if point == nil then return Proof.refuse(state, why or "no_road_point", hours) end
    local faction = Proof.pickFaction(point, hours)
    if faction == nil then return Proof.refuse(state, "no_faction", hours) end
    local wanted = 2
    if type(director.capacityLeft) == "function" then wanted = math.min(wanted, director.capacityLeft()) end
    if wanted <= 0 then return Proof.refuse(state, "no_capacity", hours) end
    local profiles = service.hostileProfileIds(wanted, math.floor(now), faction.id, true)
    if type(profiles) ~= "table" or #profiles == 0 then return Proof.refuse(state, "no_profiles", hours) end
    local requestId = "roadproof:" .. tostring(math.floor(now))
    local route, heading
    if type(director.routeFor) == "function" then
        local okRoute, value = pcall(director.routeFor, definition, point)
        if okRoute then route = value end
    end
    if type(director.headingFor) == "function" then
        local okHeading, value = pcall(director.headingFor, definition, point)
        if okHeading then heading = value end
    end
    return Proof.place(state, entry, now, hours, { definition = definition, point = point, faction = faction,
        profiles = profiles, requestId = requestId, route = route, heading = heading })
end

function Proof.spawnArgs(job)
    local definition, point, faction, profiles = job.definition, job.point, job.faction, job.profiles
    return {
        requestId = job.requestId,
        origin = "director",
        count = #profiles,
        profileIds = profiles,
        factionId = faction.id,
        x = point.x, y = point.y, z = 0,
        distance = 0, separation = 2, radius = 24,
        mode = definition.mode or "roam",
        profile = definition.profile,
        conducts = definition.conducts,
        animation = "normal",
        encounterId = definition.id,
        route = job.route,
        heading = job.heading,
        carSlice = Proof.carOn() or nil,
    }
end

function Proof.place(state, entry, now, hours, job)
    local player, service = entry.player, ProjectALife.DebugService
    local definition, point, faction, profiles = job.definition, job.point, job.faction, job.profiles
    local requestId, route, heading = job.requestId, job.route, job.heading
    local options = { bypass = true, census = false }
    local arrivals = ProjectALife.VehicleArrivals
    local landed
    -- #405: with perf16_arrival_queue the car's road search runs over the next ticks
    -- (no separate presolve stage); the proof stays busy and finishes in landed().
    if arrivals ~= nil and type(arrivals.aheadOn) == "function" and arrivals.aheadOn() then
        options.after = function(ok, reason, result)
            Proof.busy = nil
            landed(ok, reason, result)
        end
    end
    landed = function(ok, reason, result)
        if not ok then return Proof.refuse(state, reason or "spawn_refused", hours) end
        local function settled(active)
            if (tonumber(active) or 0) > 0 then
                Proof.metrics.spawned = Proof.metrics.spawned + 1
                Proof.say("proof car spawned: faction=" .. tostring(faction.id) .. " crew=" .. #profiles .. " near "
                    .. math.floor(point.x) .. "," .. math.floor(point.y) .. " after " .. ((tonumber(state.tries) or 0) + 1) .. " tries")
                Proof.finish(state, "spawned")
            else
                Proof.refuse(state, "crew_not_created", Proof.hours())
            end
        end
        if type(service.watchGroup) == "function" then
            Proof.busy, Proof.busyAt = requestId, now
            service.watchGroup(requestId, function(outcome)
                settled(type(outcome) == "table" and outcome.active or 0)
            end)
        else
            settled(type(result) == "table" and result.active or 1)
        end
        return true
    end
    local ok, reason, result = ProjectALife.WorldPressure.spawn(service, player, Proof.spawnArgs(job), hours, options)
    if arrivals ~= nil then arrivals.presolved = nil end
    if ok and type(result) == "table" and result.pending == true then
        Proof.busy, Proof.busyAt = requestId, now
        return true
    end
    if not ok and Proof.carHeld(job, reason) then return true end
    if job.held == true then Proof.carSettle(job) end
    return landed(ok, reason, result)
end

function Proof.sliced()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfa_roadproof") == true
end

function Proof.carOn()
    local lab = ProjectALife.Experiments
    return Proof.sliced() and lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf17_spawn_slice") == true
end

-- the crew waits for its car site search (VehicleArrivals.slicePump); the job stays on the place stage
function Proof.carHeld(job, reason)
    if reason ~= "car_site_pending" or not Proof.carOn() or type(job) ~= "table" or job.state == nil then return false end
    job.stage, job.held = "place", true
    Proof.job = job
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.more) == "function" then slice.more("road_proof") end
    return true
end

function Proof.carWait(job)
    if job.held ~= true then return false end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil or type(arrivals.sliceReady) ~= "function" or arrivals.sliceReady(job.requestId) then return false end
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.more) == "function" then slice.more("road_proof") end
    return true
end

function Proof.carSettle(job)
    job.held = nil
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.sliceDrop) == "function" then arrivals.sliceDrop(job.requestId) end
end

function Proof.carDrop(job, hours)
    if type(job) ~= "table" or job.held ~= true then return end
    job.held = nil
    local arrivals, pressure = ProjectALife.VehicleArrivals, ProjectALife.WorldPressure
    if arrivals ~= nil and type(arrivals.sliceDrop) == "function" then arrivals.sliceDrop(job.requestId) end
    if pressure ~= nil and type(pressure.dropHeld) == "function" then pressure.dropHeld(job.requestId, hours) end
end

function Proof.attempt(state, entry, now, hours)
    if not Proof.sliced() then return Proof.attemptWhole(state, entry, now, hours) end
    local service = ProjectALife.DebugService
    local director = ProjectALife.EncounterDirector
    local encounters = ProjectALife.Encounters
    if service == nil or type(service.hostileProfileIds) ~= "function" or director == nil or encounters == nil then
        return Proof.refuse(state, "service_unavailable", hours)
    end
    local definition = encounters.get(Proof.settings.encounterId)
    if definition == nil then return Proof.refuse(state, "no_definition", hours) end
    local wanted = 2
    if type(director.capacityLeft) == "function" then wanted = math.min(wanted, director.capacityLeft()) end
    if wanted <= 0 then return Proof.refuse(state, "no_capacity", hours) end
    Proof.metrics.tries = Proof.metrics.tries + 1
    local player = entry.player
    Proof.job = { stage = "point", state = state, entry = entry, now = now, definition = definition, wanted = wanted,
        px = tonumber(entry.x) or player:getX(), py = tonumber(entry.y) or player:getY(), draws = 0 }
    return true
end

function Proof.drawStep(job)
    local director, pressure = ProjectALife.EncounterDirector, ProjectALife.WorldPressure
    if director == nil or type(director.roadPointNear) ~= "function" then return false, nil, "no_director" end
    job.draws = job.draws + 1
    local ok, point = pcall(director.roadPointNear, job.px, job.py, Proof.settings.minTiles, Proof.settings.maxTiles)
    if ok and point ~= nil then
        job.first = job.first or point
        local seen = false
        if pressure ~= nil and type(pressure.inSight) == "function" then
            local asked, answer = pcall(pressure.inSight, point.x, point.y, 0)
            seen = asked and answer == true
        end
        if not seen then return true, point end
    end
    if job.draws >= Proof.settings.draws then
        if job.first ~= nil then return true, job.first end
        return true, nil, "no_road_point"
    end
    return false
end

function Proof.sliceOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf29_proof_slice") == true and Proof.sliced()
end

function Proof.more()
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.more) == "function" then slice.more("road_proof") end
end

function Proof.clock()
    local slice = ProjectALife.TickSlice
    if slice ~= nil and type(slice.clock) == "function" then return slice.clock end
    return Proof.nowMs
end

function Proof.drawNext(job)
    local director, pressure = ProjectALife.EncounterDirector, ProjectALife.WorldPressure
    if not Proof.sliceOn() or director == nil or type(director.roadJob) ~= "function" or type(director.roadStep) ~= "function"
            or type(director.roadFinish) ~= "function" or type(director.roadPointNear) ~= "function" then
        return Proof.drawStep(job)
    end
    if job.road == nil then
        job.draws = job.draws + 1
        job.road = director.roadJob(job.px, job.py, Proof.settings.minTiles, Proof.settings.maxTiles)
    end
    local clock = Proof.clock()
    if director.roadStep(job.road, 2, clock) ~= true then
        Proof.metrics.slices = (Proof.metrics.slices or 0) + 1
        Proof.more()
        return false
    end
    local point = director.roadFinish(job.road)
    job.road = nil
    if point ~= nil then
        job.first = job.first or point
        local seen = false
        if pressure ~= nil and type(pressure.inSight) == "function" then
            local asked, answer = pcall(pressure.inSight, point.x, point.y, 0)
            seen = asked and answer == true
        end
        if not seen then return true, point end
    end
    if job.draws >= Proof.settings.draws then
        if job.first ~= nil then return true, job.first end
        return true, nil, "no_road_point"
    end
    return false
end

function Proof.factionNext(job, hours)
    local rules, catalog = ProjectALife.FactionSpawnRules, ProjectALife.Catalog and ProjectALife.Catalog.current
    if not Proof.sliceOn() or rules == nil or catalog == nil or type(rules.listBegin) ~= "function"
            or rules.pick ~= rules.pickStock or rules.pickList ~= rules.pickListStock then
        return Proof.pickFaction(job.point, hours), false
    end
    local f = job.factionJob
    if f == nil then
        local day, hour = hours / 24, math.floor((hours + 7) % 24)
        local calm = function(candidate)
            if type(rules.hostile) == "function" and rules.hostile(candidate) == true then return false end
            return true
        end
        f = { unit = Proof.roll(1000) / 1000 }
        f.list = rules.listBegin(catalog, nil, nil, day, hour, nil, calm)
        job.factionJob = f
    end
    local clock = Proof.clock()
    if not rules.listStep(f.list, clock() + 2, clock) then
        Proof.metrics.slices = (Proof.metrics.slices or 0) + 1
        Proof.more()
        return nil, true
    end
    local faction = rules.pickAt(f.list.rows, job.point, f.unit)
    if faction == nil and f.second ~= true then
        f.second = true
        f.unit = Proof.roll(1000) / 1000
        f.list = rules.listBegin(catalog, Proof.settings.encounterId, true, nil, nil, nil, nil)
        Proof.more()
        return nil, true
    end
    job.factionJob = nil
    return faction, false
end

function Proof.step(now, hours)
    local job = Proof.job
    local state, entry = job.state, job.entry
    local player = entry.player
    if player == nil or type(player.getX) ~= "function" or not Proof.on() or not Proof.sliced() then
        Proof.job = nil
        Proof.carDrop(job, hours)
        if ProjectALife.VehicleArrivals ~= nil then ProjectALife.VehicleArrivals.presolved = nil end
        return 0
    end
    local service, director = ProjectALife.DebugService, ProjectALife.EncounterDirector
    if service == nil or director == nil then Proof.refuse(state, "service_unavailable", hours) return 1 end
    local stage = job.stage
    if stage == "point" then
        local done, point, why = Proof.drawNext(job)
        if done then
            if point == nil then Proof.refuse(state, why or "no_road_point", hours) return 1 end
            job.point, job.stage = point, "faction"
        end
    elseif stage == "faction" then
        local faction, more = Proof.factionNext(job, hours)
        if more then return 1 end
        job.faction = faction
        if job.faction == nil then Proof.refuse(state, "no_faction", hours) return 1 end
        job.stage = "crew"
    elseif stage == "crew" then
        local profiles = service.hostileProfileIds(job.wanted, math.floor(job.now), job.faction.id, true)
        if type(profiles) ~= "table" or #profiles == 0 then Proof.refuse(state, "no_profiles", hours) return 1 end
        job.profiles, job.requestId, job.stage = profiles, "roadproof:" .. tostring(math.floor(job.now)), "route"
    elseif stage == "route" then
        if type(director.routeFor) == "function" then
            local okRoute, value = pcall(director.routeFor, job.definition, job.point)
            if okRoute then job.route = value end
        end
        if type(director.headingFor) == "function" then
            local okHeading, value = pcall(director.headingFor, job.definition, job.point)
            if okHeading then job.heading = value end
        end
        job.stage = "place"
        local arrivals = ProjectALife.VehicleArrivals
        if job.definition.requiresCar == true and not Proof.carOn() and arrivals ~= nil and type(arrivals.presolveBegin) == "function"
                and not (type(arrivals.aheadOn) == "function" and arrivals.aheadOn())
                and arrivals.presolveBegin(player, Proof.spawnArgs(job), job.requestId) ~= nil then
            job.stage = "search"
        end
    elseif stage == "search" then
        local arrivals = ProjectALife.VehicleArrivals
        local slice = ProjectALife.TickSlice
        local clock = slice ~= nil and slice.clock or Proof.nowMs
        local budget = slice ~= nil and slice.budgetMs() or 8
        local pre = arrivals ~= nil and arrivals.presolved or nil
        if pre == nil or pre.requestId ~= job.requestId or arrivals.presolveStep(pre, clock() + budget, clock) then
            job.stage = "place"
        elseif slice ~= nil and Proof.moreOn() then
            slice.more("road_proof")
        end
    elseif Proof.carWait(job) then
        return 1
    else
        Proof.job = nil
        Proof.place(state, entry, job.now, hours, job)
    end
    return 1
end

function Proof.consider(entry, now, hours, state)
    local player = entry.player
    if player == nil or type(player.getX) ~= "function" then return false end
    local key = Proof.keyOf(player)
    if state.owner ~= nil and state.owner ~= key then return false end
    local survived = Proof.survived(player)
    if survived == nil then return false end
    if state.owner == nil then
        if survived > Proof.settings.newSaveHours then
            Proof.say("proof car skipped: not a new save (survived " .. string.format("%.1f", survived) .. " h)")
            Proof.finish(state, "old_save")
            return false
        end
        Proof.seen[key] = Proof.seen[key] or now
        if now - Proof.seen[key] < Proof.settings.delayMs then return false end
        state.owner = key
        Proof.save(state)
    end
    if hours < (tonumber(state.nextHours) or 0) then return false end
    return Proof.attempt(state, entry, now, hours)
end

function Proof.timedStep(now, hours)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perfh_proof_detail") ~= true then
        return Proof.step(now, hours)
    end
    local stage = tostring(Proof.job.stage)
    local began = Proof.nowMs()
    local result = Proof.step(now, hours)
    local spent = Proof.nowMs() - began
    local runtime = ProjectALife.Runtime
    if spent > 16 and runtime ~= nil and type(runtime.noteDetail) == "function" then
        runtime.noteDetail("road_proof:" .. stage, spent)
    end
    return result
end

-- vehoff_master_gate: no proof car while NPC cars or NPC car traffic are off; the proof waits and goes on once they are back
function Proof.carsOff()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("vehoff_master_gate") ~= true then return false end
    local options = ProjectALife.Options
    if options == nil then return false end
    if type(options.carTrafficOff) == "function" and options.carTrafficOff() == true then return true end
    return type(options.carsEnabled) == "function" and options.carsEnabled() == false
end

function Proof.tick(now, hours)
    if Proof.finished == true then return 0 end
    if not Proof.server() or not Proof.on() then return 0 end
    if Proof.carsOff() then return 0 end
    now = tonumber(now) or Proof.nowMs()
    if Proof.job ~= nil then return Proof.timedStep(now, tonumber(hours) or Proof.hours()) end
    if Proof.busy ~= nil then
        if now - (Proof.busyAt or now) <= Proof.settings.busyMs then return 0 end
        local stuck = Proof.load()
        if stuck ~= nil then Proof.refuse(stuck, "spawn_timeout", tonumber(hours) or Proof.hours()) end
        Proof.busy = nil
        return 0
    end
    if now < (Proof.nextAtMs or 0) then return 0 end
    Proof.nextAtMs = now + Proof.settings.scanMs
    hours = tonumber(hours) or Proof.hours()
    local state = Proof.load()
    if state == nil then return 0 end
    if state.done == true then
        Proof.finished = true
        return 0
    end
    for _, entry in ipairs(Proof.players()) do
        if Proof.consider(entry, now, hours, state) then return 1 end
        if state.done == true then break end
    end
    return 0
end

function Proof.reset()
    Proof.seen, Proof.busy, Proof.finished, Proof.nextAtMs, Proof.job = {}, nil, nil, 0, nil
    Proof.last = "waiting"
    Proof.metrics = { tries = 0, spawned = 0, refused = 0, lastRefusal = "none" }
end

function Proof.qaLine()
    local m = Proof.metrics
    return "RoadProof: row=" .. (Proof.on() and "on" or "off") .. " done=" .. tostring(Proof.finished == true)
        .. " tries=" .. m.tries .. " spawned=" .. m.spawned .. " refused=" .. m.refused
        .. " lastRefusal=" .. m.lastRefusal .. " last=" .. tostring(Proof.last)
end

return Proof
