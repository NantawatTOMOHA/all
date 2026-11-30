require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/World/ALifeHeliOrbitDirector"
require "ProjectALife/World/ALifeHeliModels"

ProjectALife = ProjectALife or {}

local H = {
    adapters = {},
    script = "Base.ALifeHeli",
    kinds = { heli_orbit = "orbit", heli_pass = "passby", heli_drop = "drop", heli2_orbit = "orbit", heli2_pass = "passby", heli2_drop = "drop" },
    seatOrder = { 0, 1, 6, 7, 2, 3, 4, 5 },
    dropSeatOrder = { 0, 7, 6, 5, 4, 3, 2, 1 },
    crewLimit = { orbit = 4, passby = 4, drop = 6 },
    crewLimitPolish = 8,
    reaches = { orbit = { 44, 38, 50 }, passby = { 40, 34, 46 }, drop = { 46, 40, 52 } },
    bearings = 12,
    crewCount = 3,
    sweepMs = 10000,
    nextSweepMs = 0,
    crewLeft = {},
    crewKeepMs = 60000,
    despawnLogGapMs = 5000,
    despawnSeen = {},
    ambient = {},
    vanilla = {},
    metrics = { prepared = 0, started = 0, finished = 0, cancelled = 0, purged = 0, removed = 0, swept = 0 },
    skins = { ["Base.ALifeBlackHawk"] = { dark = 3, desert = 2 }, ["Base.BlackHawk"] = { dark = 12, desert = 13 } },
    summerMonths = { [5] = true, [6] = true, [7] = true, [8] = true },
    board = { holdMaxMs = 60000, timeoutMs = 120000, orphanAgeMs = 20000, recheckMs = 2000, recheckTries = 4, watchMs = 1000,
        watchAt = 0, stale = {}, pending = {}, metrics = { deferred = 0, abandoned = 0, timedOut = 0, rechecked = 0, graced = 0, kept = 0 } },
}
ProjectALife.HeliArrival = H

function H.limitFor(kind)
    local lab = ProjectALife.Experiments
    if kind == "drop" and lab ~= nil and lab.enabled("helipolish_rappel_more") == true then return H.crewLimitPolish end
    return H.crewLimit[kind] or 4
end

function H.words(count)
    if count == 8 then return "eight" end
    if count == 6 then return "six" end
    return "four"
end

function H.reset()
    H.nextSweepMs = 0
    H.crewLeft = {}
    H.despawnSeen = {}
    H.ambient = {}
    H.vanilla = {}
    H.metrics = { prepared = 0, started = 0, finished = 0, cancelled = 0, purged = 0, removed = 0, swept = 0 }
    H.board.watchAt, H.board.stale, H.board.pending = 0, {}, {}
    H.board.metrics = { deferred = 0, abandoned = 0, timedOut = 0, rechecked = 0, graced = 0, kept = 0 }
end

function H.log(text)
    print("[ALIFE-HELI] " .. tostring(text))
end

function H.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(name) == true
end

function H.raiderPlan(plan)
    if type(plan) ~= "table" or not H.on("heli_raider_skin") then return false end
    if plan.hostile == true then return true end
    if plan.factionId == nil then return false end
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if catalog == nil or rules == nil or type(catalog.faction) ~= "function" or type(rules.outlaw) ~= "function" then return false end
    local faction = catalog.faction(plan.factionId)
    return faction ~= nil and rules.outlaw(faction) == true
end

function H.summer()
    if type(H.adapters.summer) == "function" then return H.adapters.summer() == true end
    local month
    pcall(function() month = getGameTime():getMonth() end)
    return H.summerMonths[tonumber(month)] == true
end

function H.raiderSkin(car, profile)
    local row = profile ~= nil and H.skins[profile.script] or nil
    if row == nil or car == nil or type(car.setSkinIndex) ~= "function" then return nil end
    local index = H.summer() and row.desert or row.dark
    car:setSkinIndex(index)
    if type(car.updateSkin) == "function" then car:updateSkin() end
    return index
end

function H.boardingHolds(flight, reason, now)
    if type(flight) ~= "table" or flight.hold ~= true or not H.on("heliboard_fix") then return false end
    if reason ~= "unloaded" and reason ~= "vehicle_lost" and reason ~= "out_of_reach" then return false end
    now = tonumber(now) or 0
    flight.boardFrom = flight.boardFrom or now
    if now - flight.boardFrom > H.board.holdMaxMs then return false end
    H.board.metrics.deferred = H.board.metrics.deferred + 1
    return true
end

function H.abandonPlan(flight)
    if type(flight) ~= "table" or flight.hold ~= true or not H.on("heliboard_fix") then return false end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil or type(arrivals.cancel) ~= "function" or type(arrivals.plans) ~= "table" then return false end
    local found
    for _, plan in pairs(arrivals.plans) do
        if plan.flightId == flight.id and plan.cancelled == nil then found = plan end
    end
    if found == nil then return false end
    arrivals.cancel(found, "The helicopter left before its crew was aboard.")
    H.board.metrics.abandoned = H.board.metrics.abandoned + 1
    return true
end

function H.planned(car)
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil or type(arrivals.plans) ~= "table" then return false end
    for _, plan in pairs(arrivals.plans) do
        for _, entry in ipairs(plan.cars or {}) do
            if entry.vehicle == car then return true end
        end
    end
    return false
end

function H.despawn(reason, id)
    reason = tostring(reason)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local last = H.despawnSeen[reason]
    if last ~= nil and now - last < H.despawnLogGapMs then return false end
    H.despawnSeen[reason] = now
    H.log("despawn reason=" .. reason .. " id=" .. tostring(id))
    return true
end

function H.kindFor(args)
    if type(args) ~= "table" then return nil end
    return H.kinds[tostring(args.encounterId or "")]
end

function H.profileFor(encounterId)
    local models = ProjectALife.HeliModels
    if models == nil then return nil end
    local profile = models.forEncounter(encounterId)
    if profile == nil or profile.id == models.default then return nil end
    return profile
end

function H.entry(kind, cx, cy, bearing, from)
    local x, y = cx + math.cos(bearing) * from, cy + math.sin(bearing) * from
    if kind == "passby" then
        local offset = ProjectALife.HeliOrbit.settings.passOffset
        x = x + math.cos(bearing + math.pi * 0.5) * offset
        y = y + math.sin(bearing + math.pi * 0.5) * offset
    end
    return x, y
end

function H.clear(scene, x, y)
    if type(H.adapters.clear) == "function" then return H.adapters.clear(scene, x, y) end
    local sites, route = ProjectALife.VehicleArrivalSites, ProjectALife.DrivingRoute
    local tile = route.square(scene, x, y)
    if tile.sq == nil or tile.reason ~= nil or not tile.sq:isOutside() then return false end
    return sites.space(scene, x, y, true)
end

function H.site(scene, target, kind, seed)
    local turn = math.pi * 2 / H.bearings
    for _, from in ipairs(H.reaches[kind] or H.reaches.orbit) do
        for step = 0, H.bearings - 1 do
            local bearing = (seed or 0) + step * turn
            local x, y = H.entry(kind, target.x, target.y, bearing, from)
            x, y = math.floor(x) + 0.5, math.floor(y) + 0.5
            if H.clear(scene, x, y) then
                return { x = x, y = y, z = 0, bearing = bearing, from = from, route = {} }
            end
        end
    end
    return nil, "No open ground for a helicopter around you"
end

function H.spawnVehicle(site, profile)
    if type(H.adapters.spawnVehicle) == "function" then return H.adapters.spawnVehicle(site, profile) end
    local square = getCell():getGridSquare(math.floor(site.x), math.floor(site.y), 0)
    if square == nil then return nil end
    local script = profile ~= nil and profile.script or H.script
    local models = ProjectALife.HeliModels
    if models ~= nil and type(models.spawnable) == "function" then
        local ok, why = models.spawnable(script)
        if not ok then
            models.fallback("spawn:" .. tostring(script), why, nil, script)
            return nil
        end
    end
    local car = addVehicleDebug(script, IsoDirections.N, -1, square)
    if models ~= nil and type(models.vet) == "function" then return models.vet(car, script) end
    return car
end

function H.seats(car, kind, profile)
    local seats, entry = {}, ProjectALife.DrivingEntry
    local most = car:getMaxPassengers()
    local order = profile ~= nil and ProjectALife.HeliModels.seatOrder(profile, kind) or nil
    for _, seat in ipairs(order or (kind == "drop" and H.dropSeatOrder or H.seatOrder)) do
        if seat < most and car:isSeatInstalled(seat) then
            local door = entry.point(car, seat)
            seats[#seats + 1] = { seat = seat, x = door and door.x, y = door and door.y }
        end
    end
    return seats
end

function H.prepare(plan, scene, target, count, requestId, kind)
    if not ProjectALife.Options.heliAllowed() then return nil, "helicopters_off" end
    local profile = H.profileFor(plan.encounterId)
    local raider = H.raiderPlan(plan)
    if raider and (profile == nil or profile.id ~= "blackhawk") then
        local models = ProjectALife.HeliModels
        local hawk = models.profiles.blackhawk
        local room = models.crewLimit(hawk, kind)
        if hawk ~= nil and room ~= nil and count <= room and models.usable(hawk) then profile = hawk end
    end
    if profile ~= nil then
        local refused = ProjectALife.HeliModels.refusal(profile)
        if refused ~= nil then return nil, refused end
    end
    local limit = (profile ~= nil and ProjectALife.HeliModels.crewLimit(profile, kind)) or H.limitFor(kind)
    if count > limit then return nil, "A helicopter crew is at most " .. H.words(limit) .. " people." end
    local seed = ProjectALife.HeliOrbit.seedOf(requestId) * math.pi * 2
    local site, why = H.site(scene, target, kind, seed)
    if site == nil then return nil, why end
    local car = H.spawnVehicle(site, profile)
    if car == nil then return nil, "Helicopter creation was refused." end
    if type(car.repair) == "function" then car:repair() end
    if ProjectALife.HeliBody ~= nil then ProjectALife.HeliBody.fresh(car) end
    local data = car:getModData()
    if raider then data.ProjectALifeRaiderSkin = H.raiderSkin(car, profile) end
    data.ProjectALifeVehicleArrival = requestId
    data.ProjectALifeAircraft = requestId
    local seats = H.seats(car, kind, profile)
    if #seats < count then
        car:permanentlyRemove()
        return nil, "The helicopter has " .. #seats .. " usable seats for a crew of " .. count .. "."
    end
    local entry = { vehicle = car, site = site, crew = {}, held = {} }
    plan.cars[#plan.cars + 1] = entry
    for index = 1, count do
        local seat = seats[index]
        plan.slots[index] = { x = seat.x or site.x, y = seat.y or site.y, z = 0 }
        plan.assignments[index] = { car = entry, seat = seat.seat }
    end
    local flightId = "heli:" .. tostring(requestId)
    local flight, refused = ProjectALife.HeliOrbitDirector.start(plan.player, {
        id = flightId, x = target.x, y = target.y,
        kind = (kind == "passby" or kind == "drop") and kind or nil,
        fromBearing = site.bearing, arriveFrom = site.from,
        vehicleId = car:getId(), hold = true,
        model = profile ~= nil and profile.script or nil, profile = profile ~= nil and profile.id or nil,
        gunner = profile ~= nil and profile.gunner ~= nil or nil,
        objectiveX = kind == "drop" and target.x or nil, objectiveY = kind == "drop" and target.y or nil,
    })
    if flight == nil then
        car:permanentlyRemove()
        return nil, "The helicopter flight was refused: " .. tostring(refused)
    end
    if ProjectALife.HeliCombat ~= nil then ProjectALife.HeliCombat.decide(flight, plan, kind, requestId, car) end
    plan.aircraft = kind
    plan.flightId = flightId
    H.metrics.prepared = H.metrics.prepared + 1
    H.log("prepared " .. kind .. " flight=" .. flightId .. " vehicle=" .. tostring(car:getId())
        .. " at " .. math.floor(site.x) .. "," .. math.floor(site.y) .. " crew=" .. count)
    return entry
end

function H.start(plan)
    local entry = plan.cars[1]
    local flight = ProjectALife.HeliOrbitDirector.flights[tostring(plan.flightId)]
    if entry == nil or flight == nil then return false, "The helicopter left before its crew was aboard." end
    table.sort(entry.crew, function(a, b) return a.seat < b.seat end)
    flight.crew = entry.crew
    flight.held = entry.held
    entry.held = {}
    flight.hold = nil
    H.metrics.started = H.metrics.started + 1
    H.log("crew aboard flight=" .. tostring(flight.id) .. " seated=" .. #flight.crew)
    return true
end

function H.releaseMember(member)
    local D, L = ProjectALife.DrivingDemo, ProjectALife.DrivingLifecycle
    if member == nil or member.npc == nil or member.vehicle == nil then return end
    if D ~= nil and type(D.release) == "function" then pcall(D.release, member) end
    if L ~= nil and type(L.forget) == "function" then L.forget(member) end
end

function H.purge(uid, reason)
    if type(H.adapters.purge) == "function" then return H.adapters.purge(uid, reason) end
    local service, registry = ProjectALife.DebugService, ProjectALife.ActorRegistry
    if service == nil or registry == nil or type(service.purgeActor) ~= "function" then return false end
    local actor = registry.read(uid)
    if actor == nil then return false end
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = binding ~= nil and binding.shell or nil
    local retired = service.purgeActor(actor, reason) == true
    if H.on("heli_crew_cleanup") then H.crewRemoved(uid, reason, shell, "retire") end
    return retired
end

function H.shellLeft(shell)
    local adapter = ProjectALife.ShellAdapter
    if shell == nil or adapter == nil then return false end
    local left = false
    pcall(function()
        if adapter.zombieListed(shell) == true then left = true; return end
        if type(shell.getCurrentSquare) == "function" and shell:getCurrentSquare() ~= nil then left = true end
    end)
    return left
end

function H.crewRemoved(uid, reason, shell, mode, firstAt)
    local adapter = ProjectALife.ShellAdapter
    local result = "no_body"
    if shell ~= nil and adapter ~= nil and type(adapter.cleanupShell) == "function" then
        if H.shellLeft(shell) then
            local ok, done = pcall(adapter.cleanupShell, shell)
            if ok and done == true then
                result = "removed"
            else
                result = "cleanup_failed"
                H.crewLeft[#H.crewLeft + 1] = { shell = shell, uid = uid,
                    at = firstAt or (type(getTimestampMs) == "function" and getTimestampMs() or 0) }
            end
        else
            result = "gone"
        end
    end
    H.log("crew body uid=" .. tostring(uid) .. " mode=" .. tostring(mode) .. " reason=" .. tostring(reason) .. " result=" .. result)
    return result
end

function H.crewSweep(now)
    if #H.crewLeft == 0 or not H.on("heli_crew_cleanup") then return 0 end
    local rows, removed = H.crewLeft, 0
    H.crewLeft = {}
    for _, row in ipairs(rows) do
        if H.shellLeft(row.shell) then
            local result = H.crewRemoved(row.uid, "sweep", row.shell, "sweep", row.at)
            if result == "removed" then removed = removed + 1 end
            if result == "cleanup_failed" and now - row.at >= H.crewKeepMs then H.crewLeft[#H.crewLeft] = nil end
        end
    end
    return removed
end

function H.removeVehicle(car, force)
    if type(H.adapters.removeVehicle) == "function" then return H.adapters.removeVehicle(car, force) end
    if car == nil then return false end
    local watch = H.on("heliboard_cleanup")
    local forced = force == true and H.on("heliboard_fix")
    if forced and not ProjectALife.HeliBody.alive(car) then return true end
    if not forced and ProjectALife.HeliBody.vehicle(car:getId()) ~= car then return true end
    for seat = 0, car:getMaxPassengers() - 1 do
        local rider = car:getCharacter(seat)
        if rider ~= nil then car:exitRSync(rider) end
    end
    car:permanentlyRemove()
    if watch then
        local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
        H.board.pending[car:getId()] = { car = car, at = now, tries = 1 }
    end
    return true
end

function H.recheck(now)
    for id, row in pairs(H.board.pending) do
        if now - row.at >= H.board.recheckMs then
            if ProjectALife.HeliBody.vehicle(id) ~= row.car or row.tries >= H.board.recheckTries then
                H.board.pending[id] = nil
            else
                row.tries = row.tries + 1
                row.at = now
                H.board.metrics.rechecked = H.board.metrics.rechecked + 1
                pcall(function() row.car:permanentlyRemove() end)
                H.log("helicopter " .. tostring(id) .. " was still in the world after removal, removed again (try " .. row.tries .. ")")
            end
        end
    end
end

function H.watch(now)
    if type(isClient) == "function" and isClient() then return end
    if now < H.board.watchAt then return end
    H.board.watchAt = now + H.board.watchMs
    if H.on("heliboard_cleanup") then H.recheck(now) end
    if not H.on("heliboard_fix") then return end
    local director = ProjectALife.HeliOrbitDirector
    if director == nil then return end
    local late = {}
    for id, flight in pairs(director.flights) do
        if flight.hold == true then
            flight.holdSeenAt = flight.holdSeenAt or now
            if now - flight.holdSeenAt > H.board.timeoutMs then late[#late + 1] = id end
        end
    end
    for _, id in ipairs(late) do
        H.board.metrics.timedOut = H.board.metrics.timedOut + 1
        H.log("flight " .. tostring(id) .. " never got its crew aboard, ending it")
        director.stop(id, "board_timeout")
    end
end

function H.clearCrew(held, crew, reason)
    local uids, purged = {}, 0
    for _, member in ipairs(held or {}) do
        H.releaseMember(member)
        if member.uid ~= nil then uids[member.uid] = true end
    end
    for _, spec in ipairs(crew or {}) do
        if spec.uid ~= nil then uids[spec.uid] = true end
    end
    for uid in pairs(uids) do
        if H.purge(uid, reason) then purged = purged + 1 end
    end
    H.metrics.purged = H.metrics.purged + purged
    return purged
end

function H.finish(flight, reason)
    if type(flight) ~= "table" or flight.finished then return false end
    flight.finished = true
    H.ambient[flight.id] = nil
    H.vanilla[flight.id] = nil
    local purged = H.clearCrew(flight.held, flight.crew, "heli_" .. tostring(reason or "gone"))
    flight.held, flight.crew = nil, nil
    local car = ProjectALife.HeliBody.vehicle(flight.vehicleId)
    if car ~= nil and H.removeVehicle(car) then H.metrics.removed = H.metrics.removed + 1 end
    ProjectALife.HeliBody.forget(flight.vehicleId)
    H.metrics.finished = H.metrics.finished + 1
    H.despawn(reason or "gone", flight.id)
    H.log("flight " .. tostring(flight.id) .. " over (" .. tostring(reason) .. "): crew removed=" .. purged)
    H.abandonPlan(flight)
    return true
end

function H.flyOnEmpty(plan, reason)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("raidheli_arrival_wait") ~= true or plan.flightId == nil then return false end
    local director = ProjectALife.HeliOrbitDirector
    local flight = director ~= nil and director.flights ~= nil and director.flights[tostring(plan.flightId)] or nil
    if flight == nil or flight.phase == "done" or flight.finished == true then return false end
    local entry = (plan.cars or {})[1]
    local car = entry ~= nil and entry.vehicle or nil
    if car == nil or ProjectALife.HeliBody.vehicle(flight.vehicleId) ~= car then return false end
    for _, row in ipairs(plan.cars or {}) do
        H.clearCrew(row.held, row.crew, "heli_cancelled")
        row.held, row.crew = {}, {}
    end
    flight.crew, flight.held, flight.hold = {}, {}, nil
    flight.kind, flight.dropLow, flight.objectiveX, flight.objectiveY = "passby", nil, nil, nil
    ProjectALife.HeliOrbit.leave(flight, "arrival_failed")
    H.metrics.flownEmpty = (H.metrics.flownEmpty or 0) + 1
    H.log("helicopter arrival failed (" .. tostring(reason) .. "): flight " .. tostring(flight.id) .. " flies on empty and leaves")
    return true
end

function H.cancel(plan, reason)
    if H.flyOnEmpty(plan, reason) then return end
    local director = ProjectALife.HeliOrbitDirector
    local flight = plan.flightId and director.drop(plan.flightId) or nil
    if plan.flightId ~= nil then H.ambient[plan.flightId] = nil end
    if plan.flightId ~= nil then H.vanilla[plan.flightId] = nil end
    for _, entry in ipairs(plan.cars or {}) do
        H.clearCrew(entry.held, entry.crew, "heli_cancelled")
        entry.held, entry.crew = {}, {}
        if H.removeVehicle(entry.vehicle, true) then H.metrics.removed = H.metrics.removed + 1 end
        if entry.vehicle ~= nil and type(entry.vehicle.getId) == "function" then
            ProjectALife.HeliBody.forget(entry.vehicle:getId())
        end
    end
    if flight ~= nil then flight.finished = true end
    H.metrics.cancelled = H.metrics.cancelled + 1
    H.despawn("cancelled:" .. tostring(reason), plan.flightId)
    H.log("helicopter arrival cancelled: " .. tostring(reason))
end

function H.launch(player, kind, variant, ambient, factionId)
    local vanilla = H.vanillaNext == true
    H.vanillaNext = nil
    if not ProjectALife.Options.heliAllowed() then return false, "helicopters_off" end
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "spawn_service_unavailable" end
    local second = variant == "blackhawk"
    local encounterId = kind == "passby" and "heli_pass" or "heli_orbit"
    if second then encounterId = kind == "passby" and "heli2_pass" or "heli2_orbit" end
    local profile = second and H.profileFor(encounterId) or nil
    if second then
        local refused = profile == nil and "unknown_helicopter" or ProjectALife.HeliModels.refusal(profile)
        if refused ~= nil then return false, refused end
    end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local calm, px, py = ProjectALife.HeliCalm, nil, nil
    if kind == "orbit" and ambient == true and calm ~= nil and calm.campOn() then
        pcall(function() px, py = player:getX(), player:getY() end)
        if calm.campHeld(player) then return false, "orbit_return_gap" end
    end
    if factionId == nil and ProjectALife.HeliCombat ~= nil then factionId = ProjectALife.HeliCombat.crewFaction(variant, ProjectALife.HeliOrbit.seedOf(now)) end
    if ambient == true then H.ambient["heli:heli:" .. encounterId .. ":" .. tostring(now)] = true end
    if vanilla and H.on("heli_vanilla_draw") then H.vanilla["heli:heli:" .. encounterId .. ":" .. tostring(now)] = true end
    local function request(factionId)
        return service.spawnEncounter(player, {
            requestId = "heli:" .. encounterId .. ":" .. tostring(now),
            encounterId = encounterId,
            count = profile ~= nil and profile.crewCount or H.crewCount,
            arrival = "ground",
            mode = "guard", profile = "patrol",
            factionId = factionId,
            adminPick = true,
        }, true)
    end
    local ok, reason = request(factionId)
    if ok ~= true and reason == "faction_has_no_members" and H.on("heli_spawn_retry_cap") then
        local tried = factionId
        local combat = ProjectALife.HeliCombat
        local list = combat ~= nil and type(combat.data) == "table" and type(combat.data.crewFactions) == "table"
            and combat.data.crewFactions[second and "blackhawk" or "uh1"] or {}
        local options = {}
        for _, entry in ipairs(list) do
            if entry.id ~= tried then options[#options + 1] = entry.id end
        end
        options[#options + 1] = false
        for _, option in ipairs(options) do
            ok, reason = request(option or nil)
            H.log("crew faction " .. tostring(tried) .. " has no members, tried " .. tostring(option or "any") .. ": "
                .. tostring(ok == true and "ok" or reason))
            if ok == true or reason ~= "faction_has_no_members" then break end
        end
    end
    if ok == true and px ~= nil then calm.campMark(px, py) end
    if ok ~= true and vanilla then H.vanilla["heli:heli:" .. encounterId .. ":" .. tostring(now)] = nil end
    return ok == true, reason
end

function H.live(id, tag)
    local flights = ProjectALife.HeliOrbitDirector.flights
    if tag ~= nil and (flights[tostring(tag)] ~= nil or flights["heli:" .. tostring(tag)] ~= nil) then return true end
    for _, flight in pairs(flights) do
        if flight.vehicleId == id then return true end
    end
    return false
end

function H.sweep(now)
    if type(isClient) == "function" and isClient() then return 0 end
    if now < H.nextSweepMs then return 0 end
    H.nextSweepMs = now + H.sweepMs
    H.crewSweep(now)
    if type(getCell) ~= "function" or getCell() == nil then return 0 end
    local stale = {}
    local care = H.on("heliboard_cleanup")
    local seen = {}
    local iterator = getCell():getVehicles():iterator()
    while iterator:hasNext() do
        local car = iterator:next()
        local data = car:getModData()
        if data.ProjectALifeAircraft ~= nil and data.ProjectALifeWreck ~= true and not H.live(car:getId(), data.ProjectALifeAircraft)
                and not (care and H.planned(car)) then
            if not care then
                stale[#stale + 1] = car
            else
                local id = car:getId()
                local first = H.board.stale[id] or now
                seen[id] = first
                if H.strangers(car) then
                    H.board.metrics.kept = H.board.metrics.kept + 1
                    seen[id] = now
                elseif now - first >= H.board.orphanAgeMs then
                    stale[#stale + 1] = car
                else
                    H.board.metrics.graced = H.board.metrics.graced + 1
                end
            end
        end
    end
    if care then H.board.stale = seen end
    for _, car in ipairs(stale) do
        local riders = {}
        for seat = 0, car:getMaxPassengers() - 1 do
            local rider = car:getCharacter(seat)
            local data = rider ~= nil and rider:getModData() or nil
            if data ~= nil and data.ProjectALifeUID ~= nil then riders[#riders + 1] = { uid = data.ProjectALifeUID } end
        end
        H.clearCrew(nil, riders, "heli_orphan")
        H.removeVehicle(car, true)
        H.metrics.swept = H.metrics.swept + 1
        H.despawn("orphan", car:getId())
        H.log("removed a leftover helicopter " .. tostring(car:getId()))
    end
    return #stale
end

function H.strangers(car)
    for seat = 0, car:getMaxPassengers() - 1 do
        local rider = car:getCharacter(seat)
        if rider ~= nil then
            local data = rider:getModData()
            if data == nil or data.ProjectALifeUID == nil then return true end
        end
    end
    return false
end

function H.tick()
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    H.sweep(now)
    H.watch(now)
end

if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliArrival", H.tick) else Events.OnTick.Add(H.tick) end end

return H
