require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFloorGuard"
require "ProjectALife/Ending/ALifeEndingSeatLock"
require "ProjectALife/Ending/ALifeEndingFive"

ProjectALife = ProjectALife or {}

local World = {
    KEY = "endingState",
    saved = nil,
    metrics = { padSquares = 0, padMissing = 0, vehicles = 0, locks = 0 },
}
ProjectALife.EndingWorld = World

function World.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function World.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function World.tod()
    local value = 0
    pcall(function() value = getGameTime():getTimeOfDay() end)
    return tonumber(value) or 0
end

function World.random()
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    return 0.5
end

function World.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function World.alive(player)
    local dead = true
    pcall(function() dead = player:isDead() == true end)
    return not dead
end

function World.survivedHours(player)
    local hours
    pcall(function() hours = player:getHoursSurvived() end)
    if tonumber(hours) == nil then hours = World.hours() end
    return tonumber(hours) or 0
end

function World.counts(player)
    local zombies, humans = 0, 0
    pcall(function() zombies = tonumber(player:getZombieKills()) or 0 end)
    pcall(function()
        local data = player:getModData()
        humans = math.floor(tonumber(data.palHumansKilled) or 0)
    end)
    return zombies, humans
end

function World.repFacts(player)
    local out = {}
    local zombies, humans = World.counts(player)
    out.zombieCombat, out.zombieLowerBound = math.max(0, zombies - humans), humans > 0
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.snapshotFor) ~= "function" then return out end
    local view = reputation.snapshotFor(player)
    local personal = type(view) == "table" and view.personal or nil
    if type(personal) == "table" then
        out.level, out.score = personal.level, tonumber(personal.score)
        local levels = ProjectALife.RepLevels
        local index = levels ~= nil and levels.indexOf(personal.level) or nil
        if out.score == nil and index ~= nil then
            local low, high = levels.rangeOf(index)
            out.score = math.floor((low + high) / 2)
        end
    end
    if type(view) == "table" and type(view.relations) == "table" then
        out.allies, out.enemies = 0, 0
        for _, relation in ipairs(view.relations) do
            if relation.status == "friendly" then out.allies = out.allies + 1 end
            if relation.status == "hostile" then out.enemies = out.enemies + 1 end
        end
    end
    local track = ProjectALife.PersonalRep
    local key = type(reputation.playerKey) == "function" and reputation.playerKey(player) or nil
    local row = key ~= nil and track ~= nil and type(track.rowFor) == "function" and track.rowFor(key, player, false) or nil
    if type(row) == "table" and tonumber(row.score) ~= nil then out.score = tonumber(row.score) end
    if type(row) == "table" and type(row.endingLedger) == "table" and row.endingLedger.version == 2 then
        local ledger = row.endingLedger
        for _, name in ipairs({ "runId", "civilian", "surrendered", "allied", "unknown", "hostile", "deeds", "helpPoints", "helpRecipients", "helpDays" }) do
            out[name] = ledger[name]
        end
        out.coverageComplete = ledger.coverageComplete == true and humans <= ledger.humans
        out.militaryKnowledge = type(track.endingKnowledge) == "function" and track.endingKnowledge(ledger) == true
    end
    return out
end

function World.position(player)
    local x, y, z
    pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    if x == nil then return nil end
    return { x = x, y = y, z = z }
end

function World.frequency()
    local channel = ProjectALife.RadioChannel
    if channel ~= nil and type(channel.frequency) == "function" then return channel.frequency() end
    return ProjectALife.RadioRules.defaults.fieldFrequency
end

function World.hearing(player)
    local radio = ProjectALife.RadioWorld
    local rules = ProjectALife.RadioRules
    if radio == nil or rules == nil then return { receive = false, transmit = false } end
    local ok, caps = pcall(function() return rules.best(radio.deviceFacts(player), World.frequency()) end)
    if not ok or type(caps) ~= "table" then return { receive = false, transmit = false } end
    return caps
end

World.answer = {
    reach = 3,
    items = { HamRadio1 = true, HamRadio2 = true, HamRadioMakeShift = true, ManPackRadio = true, WalkieTalkie5 = true },
    spriteBlocks = { 0, 8, 48, 56 },
    metrics = { asked = 0, ok = 0, refused = 0 },
}

function World.answerKind(Fx, device)
    local full = tostring(Fx.ask(device, "getFullType") or "")
    local short = string.match(full, "([^%.]+)$")
    if short ~= nil and World.answer.items[short] == true then return short end
    local name = tostring(Fx.ask(Fx.ask(device, "getSprite"), "getName") or "")
    local index = tonumber(string.match(name, "^appliances_com_01_(%d+)$"))
    if index == nil then return nil end
    for _, base in ipairs(World.answer.spriteBlocks) do
        if index >= base and index < base + 8 then return name end
    end
    return nil
end

function World.answerLive(Fx, data)
    if Fx.ask(data, "getIsTurnedOn") ~= true then return false end
    if Fx.ask(data, "getIsBatteryPowered") == true then return (tonumber(Fx.ask(data, "getPower")) or 0) > 0 end
    return Fx.ask(data, "canBePoweredHere") == true
end

function World.answerNear(Fx, found, seen, px, py, pz)
    local reach = World.answer.reach
    for _, device in ipairs(Fx.worldDevices() or {}) do
        if Fx.isKind(device, "IsoWaveSignal") then Fx.addCandidate(found, seen, device, "world", 3, px, py, pz, reach) end
    end
    if type(getCell) ~= "function" then return end
    local cell = getCell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return end
    for dx = -reach, reach do
        for dy = -reach, reach do
            local square = cell:getGridSquare(math.floor(px) + dx, math.floor(py) + dy, math.floor(pz))
            if square ~= nil then
                for _, object in ipairs(Fx.items(Fx.ask(square, "getObjects"), 24)) do
                    if Fx.isKind(object, "IsoWaveSignal") then Fx.addCandidate(found, seen, object, "world", 3, px, py, pz, reach) end
                end
            end
        end
    end
end

function World.answerRadio(player)
    local Fx = ProjectALife.SafehouseFx
    local m = World.answer.metrics
    m.asked = m.asked + 1
    if Fx == nil or player == nil or type(Fx.addCandidate) ~= "function" then return false end
    local px, py, pz = Fx.position(player)
    if px == nil then return false end
    local found, seen = {}, {}
    for _, getter in ipairs({ "getPrimaryHandItem", "getSecondaryHandItem", "getEquipedRadio" }) do
        local item = Fx.ask(player, getter)
        if Fx.isKind(item, "Radio") then Fx.addCandidate(found, seen, item, "held", 1, px, py, pz, 0) end
    end
    World.answerNear(Fx, found, seen, px, py, pz)
    for _, candidate in ipairs(found) do
        local level = candidate.kind ~= "world" or math.floor(tonumber(candidate.z) or 0) == math.floor(pz)
        if level and World.answerKind(Fx, candidate.device) ~= nil and World.answerLive(Fx, candidate.data) then
            m.ok = m.ok + 1
            return true
        end
    end
    m.refused = m.refused + 1
    return false
end

function World.air(lines)
    local channel = ProjectALife.RadioChannel
    if channel == nil or type(channel.air) ~= "function" then return false end
    local fake = { id = "ending", def = { cast = { { key = "mil" } } } }
    local ok, aired = pcall(channel.air, fake, lines)
    if channel.release ~= nil then pcall(channel.release, fake) end
    return ok and aired == true
end

function World.card(player, payload)
    local answers = ProjectALife.AnswerChannel
    if answers == nil or type(answers.send) ~= "function" then return false end
    return answers.send(player, "radioCard", payload) == true
end

function World.ask(player, payload)
    local answers = ProjectALife.AnswerChannel
    if answers == nil or type(answers.send) ~= "function" then return false end
    return answers.send(player, "standoffAsk", payload) == true
end

function World.closeAsk(player, id, reason)
    local answers = ProjectALife.AnswerChannel
    if answers == nil or type(answers.send) ~= "function" then return false end
    return answers.send(player, "standoffAskClose", { id = id, reason = reason }) == true
end

function World.command(command, payload)
    local client = ProjectALife.EndingClient
    if client ~= nil and type(client.onCommand) == "function" then
        local ok, err = pcall(client.onCommand, command, payload)
        if not ok then print("[ALIFE-ENDING] client command failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function World.missionSync(player)
    local missions = ProjectALife.MissionService
    if missions ~= nil and type(missions.sync) == "function" then pcall(missions.sync, player) end
end

function World.load()
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.getWorldValue) ~= "function" then return nil end
    return registry.getWorldValue(World.KEY)
end

function World.save(state)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.setWorldValue) ~= "function" then return false end
    return registry.setWorldValue(World.KEY, state) == true
end

function World.log(text) print(text) end

function World.square(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function World.groundOpen(x, y)
    local square = World.square(x, y, 0)
    if square == nil then return nil end
    local open = false
    pcall(function() open = square:isOutside() == true and square:TreatAsSolidFloor() == true end)
    if open then return square end
    return nil
end

function World.entrySquare(pad, tiles)
    local reaches = { tiles, tiles * 0.7, tiles * 0.45 }
    for _, reach in ipairs(reaches) do
        for step = 0, 11 do
            local bearing = step * math.pi / 6
            local x, y = pad.x + math.cos(bearing) * reach, pad.y + math.sin(bearing) * reach
            local square = World.groundOpen(x, y)
            if square ~= nil then return square, bearing, reach end
        end
    end
    return nil
end

function World.startFlight(spec)
    local director, models = ProjectALife.HeliOrbitDirector, ProjectALife.HeliModels
    if director == nil or models == nil or type(addVehicleDebug) ~= "function" then return nil end
    local profile = models.profiles.blackhawk
    if ProjectALife.EndingRules ~= nil and ProjectALife.EndingRules.on("ending2_model") then
        profile = models.profiles[ProjectALife.EndingData.n2.model] or models.profiles.uh1
    end
    if profile == nil or (type(models.refusal) == "function" and models.refusal(profile) ~= nil) then profile = models.profiles.uh1 end
    local square, bearing, reach = World.entrySquare(spec.pad, spec.approachTiles)
    if square == nil then return nil end
    local car
    local guarded = type(models.spawnable) == "function" and type(models.vet) == "function"
    if guarded then
        local spawnable, why = models.spawnable(profile.script)
        if not spawnable then models.fallback("spawn:" .. tostring(profile.script), why) return nil end
    end
    pcall(function() car = addVehicleDebug(profile.script, IsoDirections.N, -1, square) end)
    if guarded then car = models.vet(car, profile.script) end
    if car == nil then return nil end
    if ProjectALife.HeliBody ~= nil then ProjectALife.HeliBody.fresh(car) end
    World.metrics.vehicles = World.metrics.vehicles + 1
    local key
    local player = World.player()
    pcall(function() key = player:getUsername() end)
    pcall(function() car:getModData().ProjectALifeAircraft = spec.id end)
    local flight, why = director.start(nil, { id = spec.id, x = spec.pad.x, y = spec.pad.y, targetKey = key, model = profile.script,
        vehicleId = car:getId(), heightM = spec.approachHeightM, fromBearing = bearing, arriveFrom = reach, durationS = 3600 })
    if flight == nil then
        print("[ALIFE-ENDING] flight refused: " .. tostring(why))
        pcall(function() car:permanentlyRemove() end)
        return nil
    end
    return flight
end

function World.flightLive(id)
    local director = ProjectALife.HeliOrbitDirector
    return director ~= nil and director.flights[id] ~= nil
end

function World.stopFlight(id)
    local director = ProjectALife.HeliOrbitDirector
    if director == nil then return false end
    return director.stop(id, "ending") == true
end

function World.flyby(player)
    local arrival = ProjectALife.HeliArrival
    if arrival == nil or type(arrival.launch) ~= "function" then return false end
    local ok, started = pcall(arrival.launch, player, "passby", "blackhawk", true)
    return ok and started == true
end

function World.flybyLive()
    local director = ProjectALife.HeliOrbitDirector
    local count = 0
    if director == nil then return 0 end
    for _, flight in pairs(director.flights) do
        if flight.kind == "passby" then count = count + 1 end
    end
    return count
end

function World.buildPad(pad)
    local rules = ProjectALife.EndingRules
    local placed, missing = 0, 0
    if not ProjectALife.Experiments.enabled("crashfix_pad_build") then
        World.metrics.padOff = (World.metrics.padOff or 0) + 1
        return false
    end
    for _, spot in ipairs(rules.padSquares(pad)) do
        local square = World.square(spot.x, spot.y, spot.z)
        if square == nil and type(getCell) == "function" then
            pcall(function()
                local cell = getCell()
                if type(cell.createNewGridSquare) == "function" then square = cell:createNewGridSquare(spot.x, spot.y, spot.z, true) end
            end)
        end
        local ok, floor = false, nil
        if square ~= nil then ok, floor = pcall(ProjectALife.FloorGuard.add, square, pad.floor) end
        if ok and floor ~= nil then placed = placed + 1 else missing = missing + 1 end
    end
    World.metrics.padSquares, World.metrics.padMissing = placed, missing
    return placed >= (placed + missing) * 0.6
end

function World.topSquare(x, y, top)
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil then return nil end
    for z = top, 0, -1 do
        local square = cell:getGridSquare(x, y, z)
        if square ~= nil then
            local room = false
            pcall(function() room = square:getRoom() ~= nil end)
            if room then return cell:getGridSquare(x, y, z + 1) or square end
        end
    end
    return nil
end

function World.burn(square, kind, fx)
    if square == nil or type(IsoFireManager) ~= "table" then return false end
    if kind == "smoke" then
        return pcall(function() IsoFireManager.StartSmoke(getCell(), square, true, fx.smokeEnergy, fx.smokeLife) end)
    end
    local ok = pcall(function() IsoFireManager.StartFire(getCell(), square, true, fx.fireEnergy, fx.fireLife) end)
    World.metrics.burned = (World.metrics.burned or 0) + 1
    if ok and fx.lightRadius ~= nil and ProjectALife.EndingFive.glowNow(fx, World.metrics.burned) then World.glow(square, fx.lightRadius) end
    return ok
end

function World.walkTo(player, x, y, z)
    if player == nil or type(ISTimedActionQueue) ~= "table" or type(ISPathFindAction) ~= "table" then return false end
    return pcall(function()
        ISTimedActionQueue.clear(player)
        ISTimedActionQueue.add(ISPathFindAction:pathToLocationF(player, x, y, z))
    end)
end

function World.walkStop(player)
    if player == nil or type(ISTimedActionQueue) ~= "table" then return false end
    return pcall(function() ISTimedActionQueue.clear(player) end)
end

function World.missionTrack(player, id)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.trackExternal) ~= "function" then return false end
    local ok, done = pcall(missions.trackExternal, player, id)
    return ok and done == true
end

function World.glow(square, radius)
    if type(square.getFire) ~= "function" then return false end
    local fire = square:getFire()
    if fire == nil or type(fire.setLightRadius) ~= "function" then return false end
    fire:setLightRadius(radius)
    World.metrics.glow = (World.metrics.glow or 0) + 1
    return true
end

function World.fireCap(raise)
    local manager = IsoFireManager
    if type(manager) ~= "table" then return nil end
    local cap
    pcall(function() cap = tonumber(manager.maxFireObjects) end)
    if cap ~= nil and raise ~= nil and cap < raise then
        pcall(function() manager.maxFireObjects = raise end)
        pcall(function() cap = tonumber(manager.maxFireObjects) end)
    end
    return cap
end

function World.putOut(square)
    if square == nil or type(square.stopFire) ~= "function" then return false end
    square:stopFire()
    return true
end

function World.spawnGroup(spec)
    local service = ProjectALife.DebugService
    local player = World.player()
    if service == nil or type(service.spawnEncounter) ~= "function" or player == nil then return false end
    local ok, accepted = pcall(service.spawnEncounter, player, { requestId = spec.id, factionId = spec.factionId, count = spec.count,
        x = spec.x, y = spec.y, z = spec.z, arrival = "foot", mode = spec.mode, profile = spec.profile, adminPick = true }, true)
    World.metrics.groups = (World.metrics.groups or 0) + 1
    return ok and accepted == true
end

function World.retireGroup(id)
    local service, spawn = ProjectALife.DebugService, ProjectALife.SpawnService
    local group = service ~= nil and type(service.groups) == "table" and service.groups[id] or nil
    if group == nil or spawn == nil or type(spawn.retire) ~= "function" or type(group.allActorUids) ~= "table" then return 0 end
    local done = 0
    for key, value in pairs(group.allActorUids) do
        local uid = type(value) == "string" and value or key
        if pcall(spawn.retire, uid, "ending") then done = done + 1 end
    end
    return done
end

function World.heliCar(flight)
    local body = ProjectALife.HeliBody
    if flight == nil or body == nil or type(body.vehicle) ~= "function" then return nil end
    return body.vehicle(flight.vehicleId)
end

function World.seatOf(who, flight)
    local car = World.heliCar(flight)
    if car == nil and who ~= nil and type(who.getVehicle) == "function" then car = who:getVehicle() end
    if car == nil or who == nil or type(car.getSeat) ~= "function" then return -1 end
    return tonumber(car:getSeat(who)) or -1
end

function World.seatChecks(car, who, seat)
    if car == nil then return false, "no_vehicle" end
    if who == nil then return false, "no_character" end
    if type(car.enterRSync) ~= "function" or type(car.getCharacter) ~= "function" then return false, "no_api" end
    if type(car.isSeatInstalled) == "function" and not car:isSeatInstalled(seat) then return false, "seat_missing" end
    local sitting = car:getCharacter(seat)
    if sitting ~= nil and sitting ~= who then return false, "seat_taken" end
    if type(who.getVehicle) == "function" then
        local inside = who:getVehicle()
        if inside ~= nil and inside ~= car then return false, "in_other_vehicle" end
    end
    return true, sitting == who and "seated" or nil
end

function World.seatEnter(car, who, seat, attempt)
    local guard = ProjectALife.CrashGuard
    if guard ~= nil and type(guard.arm) == "function" then guard.arm("seat") end
    local ok, entered
    if (tonumber(attempt) or 1) % 2 == 1 or type(car.enter) ~= "function" then
        ok, entered = pcall(car.enterRSync, car, seat, who, car)
    else
        ok, entered = pcall(car.enter, car, seat, who)
    end
    if not ok then return false, "enter_failed" end
    if entered ~= true then return false, "enter_refused" end
    return true
end

function World.seatPose(car, who, seat)
    if type(car.setCharacterPosition) == "function" then car:setCharacterPosition(who, seat, "inside") end
    if type(car.playPassengerAnim) == "function" then car:playPassengerAnim(seat, "idle") end
    World.metrics.seated = (World.metrics.seated or 0) + 1
end

function World.seatPlayer(player, flight, seat, attempt)
    local car = World.heliCar(flight)
    local ok, note = World.seatChecks(car, player, seat)
    if not ok then return false, note end
    if note ~= "seated" then
        local entered, why = World.seatEnter(car, player, seat, attempt)
        if not entered then return false, why end
    end
    World.seatPose(car, player, seat)
    return true
end

function World.unseatPlayer(player, flight)
    if player == nil then return false end
    local car = World.heliCar(flight)
    local inside = type(player.getVehicle) == "function" and player:getVehicle() or nil
    if car == nil then car = inside end
    if car == nil then return false end
    if type(player.getVehicle) == "function" and inside ~= car then return false end
    if type(car.exit) == "function" then return pcall(car.exit, car, player) end
    if type(car.exitRSync) == "function" then return pcall(car.exitRSync, car, player) end
    return false
end

function World.showPlayer(player)
    if player == nil or type(player.setInvisible) ~= "function" then return false end
    player:setInvisible(false)
    return true
end

function World.playerPose(player)
    if player == nil or type(player.getX) ~= "function" then return nil end
    return { x = player:getX(), y = player:getY(), z = player:getZ() }
end

function World.lockSeats(flight, on)
    local lock = ProjectALife.EndingSeatLock
    if lock ~= nil then lock.set(on == true) end
    local car = World.heliCar(flight)
    local data = ProjectALife.EndingData
    World.doorsSaved = World.doorsSaved or {}
    if car ~= nil and type(car.getPartById) == "function" and data ~= nil then
        for _, name in ipairs(data.n3.lockParts) do
            local part = car:getPartById(name)
            local door = part ~= nil and type(part.getDoor) == "function" and part:getDoor() or nil
            if door ~= nil and type(door.setLocked) == "function" then
                if on == true then
                    if World.doorsSaved[name] == nil then World.doorsSaved[name] = door:isLocked() == true end
                    door:setLocked(true)
                elseif World.doorsSaved[name] ~= nil then
                    door:setLocked(World.doorsSaved[name])
                    World.doorsSaved[name] = nil
                end
            end
        end
    end
    if on ~= true then World.doorsSaved = {} end
    return lock ~= nil
end

function World.heliDoors(flight, open)
    local car = World.heliCar(flight)
    local data = ProjectALife.EndingData
    if car == nil or type(car.getPartById) ~= "function" or data == nil then return false end
    local simple = ProjectALife.EndingRules ~= nil and ProjectALife.EndingRules.on("helienter2_simple")
    local names = (open == true and not simple) and data.nh.openDoors or data.nh.allDoors
    local done = 0
    for _, name in ipairs(names) do
        local part = car:getPartById(name)
        local door = part ~= nil and type(part.getDoor) == "function" and part:getDoor() or nil
        if door ~= nil and type(door.setLocked) == "function" then
            if open == true and type(door.setLockBroken) == "function" then door:setLockBroken(false) end
            door:setLocked(open ~= true)
            if type(car.transmitPartDoor) == "function" and type(isServer) == "function" and isServer() then car:transmitPartDoor(part) end
            done = done + 1
        end
    end
    return done > 0
end

function World.playerVehicle(player)
    if player == nil or type(player.getVehicle) ~= "function" then return nil end
    return player:getVehicle()
end

function World.exitVehicle(player, car)
    if player == nil or car == nil then return false end
    if type(car.exit) == "function" then return pcall(car.exit, car, player) end
    return false
end

function World.crewSpawn(spec)
    local service, player = ProjectALife.DebugService, World.player()
    local rules, data = ProjectALife.EndingRules, ProjectALife.EndingData
    if service == nil or type(service.spawnEncounter) ~= "function" or player == nil then return nil, "no_service" end
    local pad = rules.pad()
    local id = "ending_pilot:" .. tostring(math.floor(tonumber(spec.now) or World.nowMs()))
    local sx, sy = World.crewDoor(spec, pad)
    local request = { requestId = id, factionId = data.n3.pilotFaction, count = 1,
        x = sx, y = sy, z = pad.z, arrival = "foot", mode = "guard", profile = "patrol", adminPick = true,
        invulnerable = true, stationary = true, persistent = false, hostileOverride = "friendly", playerStance = "friendly" }
    if rules.on("ending5_pilotfix") then request.playerKeepOut = data.n5.keepOutTiles end
    local ok, accepted = pcall(service.spawnEncounter, player, request, true)
    World.metrics.crew = (World.metrics.crew or 0) + 1
    if not ok or accepted ~= true then return nil, "spawn_refused" end
    return id
end

function World.crewDoor(spec, pad)
    local rules, entry = ProjectALife.EndingRules, ProjectALife.DrivingEntry
    if type(spec) ~= "table" or spec.seat == nil or not rules.on("helisq_crew_door") or entry == nil or type(entry.point) ~= "function" then
        return pad.x + 2, pad.y + 2
    end
    local car = World.heliCar(spec.flight)
    if car == nil or type(car.getPassengerPosition) ~= "function" then return pad.x + 2, pad.y + 2 end
    local door = entry.point(car, tonumber(spec.seat))
    if type(door) ~= "table" or tonumber(door.x) == nil or tonumber(door.y) == nil then return pad.x + 2, pad.y + 2 end
    World.metrics.crewDoor = (World.metrics.crewDoor or 0) + 1
    return door.x, door.y
end

function World.crewBody(id)
    local service, dog = ProjectALife.DebugService, ProjectALife.Watchdog
    local group = service ~= nil and type(service.groups) == "table" and service.groups[id] or nil
    if group == nil or type(group.allActorUids) ~= "table" or dog == nil or type(dog.bindings) ~= "table" then return nil end
    for key, value in pairs(group.allActorUids) do
        local uid = type(value) == "string" and value or key
        local binding = dog.bindings[uid]
        if binding ~= nil and binding.shell ~= nil then return binding.shell, uid end
    end
    return nil
end

function World.seatNpc(body, flight, seat)
    local car = World.heliCar(flight)
    local ok, note = World.seatChecks(car, body, seat)
    if not ok then return false, note end
    local movement = ProjectALife.Movement
    if movement ~= nil and type(movement.stop) == "function" then movement.stop(body) end
    if note ~= "seated" then
        local entered, why = World.seatEnter(car, body, seat, 1)
        if not entered then return false, why end
    end
    World.seatPose(car, body, seat)
    local entry = ProjectALife.DrivingEntry
    if entry ~= nil and type(entry.seated) == "function" then entry.seated(body) end
    if type(body.setCollidable) == "function" then body:setCollidable(false) end
    return true
end

function World.seatTaken(flight, seat)
    local car = World.heliCar(flight)
    if car == nil or type(car.getCharacter) ~= "function" then return false end
    return car:getCharacter(seat) ~= nil
end

function World.unseatNpc(body, flight)
    local car = World.heliCar(flight)
    if car == nil or body == nil or type(car.exitRSync) ~= "function" or type(car.getSeat) ~= "function" then return false end
    if car:getSeat(body) < 0 then return false end
    return pcall(car.exitRSync, car, body)
end

function World.crewRetire(id)
    return World.retireGroup(id)
end

function World.crewRetireUid(uid)
    local spawn = ProjectALife.SpawnService
    if uid == nil or spawn == nil or type(spawn.retire) ~= "function" then return false end
    return pcall(spawn.retire, uid, "ending")
end

function World.crewSay(id, text)
    local body = id ~= nil and World.crewBody(id) or nil
    if body == nil or type(body.Say) ~= "function" then return false end
    body:Say(text)
    return true
end

function World.propPlace(body, x, y, z, facing)
    if body == nil or type(body.setX) ~= "function" then return false end
    local square = World.square(x, y, z)
    if square == nil then return false end
    body:setX(x)
    body:setY(y)
    body:setZ(z)
    if type(body.setLastX) == "function" then body:setLastX(x) body:setLastY(y) end
    if type(body.setNextX) == "function" then body:setNextX(x) body:setNextY(y) end
    if type(body.setCurrent) == "function" then body:setCurrent(square) end
    if type(body.setVariable) == "function" then body:setVariable("ALifeDrivingSeated", true) end
    if type(body.setCollidable) == "function" then body:setCollidable(false) end
    World.metrics.props = (World.metrics.props or 0) + 1
    return true
end

function World.squareReady(x, y, z)
    return World.square(x, y, z or 0) ~= nil
end

function World.fps()
    if type(getAverageFPS) ~= "function" then return nil end
    return tonumber(getAverageFPS())
end

function World.snapCamera()
    if type(IsoCamera) ~= "table" or type(IsoCamera.getTOffX) ~= "function" or type(IsoCamera.setOffX) ~= "function" then return false end
    local ok = pcall(function()
        IsoCamera.setOffX(IsoCamera.getTOffX())
        IsoCamera.setOffY(IsoCamera.getTOffY())
    end)
    return ok
end

function World.placeRig(player, x, y, z)
    if player == nil or type(player.setX) ~= "function" then return false end
    player:setX(x)
    player:setY(y)
    player:setZ(z)
    if type(player.setLastX) == "function" then
        player:setLastX(x)
        player:setLastY(y)
    end
    World.metrics.rig = (World.metrics.rig or 0) + 1
    return true
end

function World.settleRig(player)
    if player ~= nil and type(player.ensureOnTile) == "function" then player:ensureOnTile() end
    return World.snapCamera()
end

function World.outfitStride(value)
    if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_outfit") == true then return math.floor(value) end
    return value
end

function World.fight(x, y, zombies, corpses, fx)
    local made, bodies = 0, 0
    if type(addZombiesInOutfit) == "function" then
        for index = 1, zombies do
            local sx, sy = math.floor(x) + index, math.floor(y)
            if World.groundOpen(sx, sy) ~= nil then
                local outfit = fx.outfits[(World.outfitStride(World.hours() * 7) + index) % #fx.outfits + 1]
                if pcall(addZombiesInOutfit, sx, sy, 0, 1, outfit, 50) then made = made + 1 end
            end
        end
    end
    if type(createRandomDeadBody) == "function" then
        for index = 1, corpses do
            local square = World.groundOpen(math.floor(x) - index, math.floor(y) + index)
            if square ~= nil and pcall(createRandomDeadBody, square, fx.bloodPerCorpse) then bodies = bodies + 1 end
            if square ~= nil and type(addBloodSplat) == "function" then pcall(addBloodSplat, square, fx.bloodPerCorpse) end
        end
    end
    return made, bodies
end

function World.placePlayer(player, x, y, z)
    if player == nil then return false end
    local px, py = math.floor(x) + 0.5, math.floor(y) + 0.5
    if type(player.teleportTo) == "function" and pcall(player.teleportTo, player, px, py, z) then return true end
    return pcall(function()
        player:setX(px)
        player:setY(py)
        player:setZ(z)
        player:setLastX(px)
        player:setLastY(py)
    end)
end

function World.flag(player, getter, setter, value)
    if type(player[setter]) ~= "function" then return end
    if value ~= nil then pcall(player[setter], player, value) end
end

World.lockFlags = {
    { key = "ghost", get = "isGhostMode", set = "setGhostMode" },
    { key = "god", get = "isGodMod", set = "setGodMod" },
    { key = "invisible", get = "isInvisible", set = "setInvisible" },
    { key = "noclip", get = "isNoClip", set = "setNoClip" },
}
World.stashKey = "palEndingLock"

function World.readFlag(player, getter)
    if type(player[getter]) ~= "function" then return false end
    local ok, value = pcall(player[getter], player)
    return ok and value == true
end

function World.modData(player)
    if type(player.getModData) ~= "function" then return nil end
    local ok, data = pcall(player.getModData, player)
    if ok and type(data) == "table" then return data end
    return nil
end

function World.stashFlags(player)
    local data = World.modData(player)
    local stash = World.saved or (data ~= nil and type(data[World.stashKey]) == "table" and data[World.stashKey] or nil)
    if stash == nil then
        stash = {}
        for _, spec in ipairs(World.lockFlags) do stash[spec.key] = World.readFlag(player, spec.get) end
    end
    World.saved = stash
    if data ~= nil then data[World.stashKey] = stash end
    World.clean = false
    return stash
end

function World.restoreFlags(player, onlyStashed)
    if player == nil then return false end
    local data = World.modData(player)
    local stash = World.saved or (data ~= nil and type(data[World.stashKey]) == "table" and data[World.stashKey] or nil)
    if stash == nil and (onlyStashed == true or World.clean == true) then return false end
    for _, spec in ipairs(World.lockFlags) do
        local want = stash ~= nil and stash[spec.key] == true
        if World.readFlag(player, spec.get) and not want then World.flag(player, spec.get, spec.set, false) end
    end
    World.flag(player, "getBlockMovement", "setBlockMovement", false)
    World.saved = nil
    if data ~= nil then data[World.stashKey] = nil end
    World.clean = true
    World.metrics.restores = (World.metrics.restores or 0) + 1
    return true
end

function World.forgetFlags(player)
    World.saved, World.clean = nil, true
    local data = player ~= nil and World.modData(player) or nil
    if data ~= nil then data[World.stashKey] = nil end
    return true
end

function World.hidePlayer(player, on)
    if player == nil then return false end
    if on ~= true then return World.restoreFlags(player) end
    World.stashFlags(player)
    World.flag(player, "isInvisible", "setInvisible", true)
    World.flag(player, "isGodMod", "setGodMod", true)
    return true
end

function World.lockPlayer(player, on)
    if player == nil then return false end
    World.metrics.locks = World.metrics.locks + 1
    if on ~= true then return World.restoreFlags(player) end
    World.stashFlags(player)
    World.flag(player, "isGhostMode", "setGhostMode", true)
    World.flag(player, "isGodMod", "setGodMod", true)
    World.flag(player, "isInvisible", "setInvisible", true)
    World.flag(player, "isNoClip", "setNoClip", true)
    World.flag(player, "getBlockMovement", "setBlockMovement", true)
    return true
end

function World.adapters()
    return {
        nowMs = World.nowMs, hours = World.hours, tod = World.tod, random = World.random, player = World.player,
        alive = World.alive, survivedHours = World.survivedHours, counts = World.counts, position = World.position,
        frequency = World.frequency, hearing = World.hearing, air = World.air, card = World.card, ask = World.ask,
        closeAsk = World.closeAsk, command = World.command, missionSync = World.missionSync, load = World.load,
        save = World.save, log = World.log, startFlight = World.startFlight, flightLive = World.flightLive,
        stopFlight = World.stopFlight, flyby = World.flyby, flybyLive = World.flybyLive, buildPad = World.buildPad,
        topSquare = World.topSquare, burn = World.burn, fight = World.fight, placePlayer = World.placePlayer,
        hidePlayer = World.hidePlayer, lockPlayer = World.lockPlayer, restoreFlags = World.restoreFlags, placeRig = World.placeRig, settleRig = World.settleRig,
        squareReady = World.squareReady, fps = World.fps, fireCap = World.fireCap, putOut = World.putOut,
        spawnGroup = World.spawnGroup, retireGroup = World.retireGroup, seatPlayer = World.seatPlayer, unseatPlayer = World.unseatPlayer,
        seatIndex = World.seatOf, showPlayer = World.showPlayer, playerPose = World.playerPose, lockSeats = World.lockSeats,
        crewSpawn = World.crewSpawn, crewBody = World.crewBody, seatNpc = World.seatNpc, unseatNpc = World.unseatNpc,
        crewRetire = World.crewRetire, crewRetireUid = World.crewRetireUid, crewSay = World.crewSay, propPlace = World.propPlace,
        repFacts = World.repFacts, walkTo = World.walkTo, walkStop = World.walkStop, missionTrack = World.missionTrack,
        heliDoors = World.heliDoors, playerVehicle = World.playerVehicle, exitVehicle = World.exitVehicle,
        answerRadio = World.answerRadio,
        seatTaken = World.seatTaken,
    }
end

return World
