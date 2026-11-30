require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Fiesta/ALifeFiestaData"
require "ProjectALife/Fiesta/ALifeFiestaRules"

ProjectALife = ProjectALife or {}

local World = { metrics = { spawned = 0, refused = 0, tagged = 0, retired = 0, places = 0, flights = 0, sounds = 0, noises = 0, burned = 0 } }
ProjectALife.FiestaWorld = World

function World.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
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

function World.position(player)
    local x, y, z
    pcall(function() x, y, z = player:getX(), player:getY(), player:getZ() end)
    if x == nil then return nil end
    return { x = x, y = y, z = z }
end

function World.username(player)
    local name
    pcall(function() name = player:getUsername() end)
    return name
end

function World.log(text) print("[ALIFE-FIESTA] " .. text) end

function World.load()
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.getWorldValue) ~= "function" then return nil end
    return registry.getWorldValue(ProjectALife.FiestaData.stateKey)
end

function World.save(state)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.setWorldValue) ~= "function" then return false end
    return registry.setWorldValue(ProjectALife.FiestaData.stateKey, state) == true
end

function World.ending()
    local ending = ProjectALife.EndingWorld
    if ending == nil or type(ending.load) ~= "function" then return nil end
    return ending.load()
end

function World.square(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function World.loaded(x, y, z)
    return World.square(x, y, z) ~= nil
end

function World.free(square)
    local free = false
    pcall(function()
        free = square:isOutside() == true and square:TreatAsSolidFloor() == true and square:isFree(false) == true
            and square:getVehicleContainer() == nil
    end)
    return free
end

function World.groundNear(x, y, reach)
    for radius = 0, reach, 2 do
        local steps = radius == 0 and 1 or 8
        for step = 0, steps - 1 do
            local angle = step * math.pi * 2 / steps
            local square = World.square(x + math.cos(angle) * radius, y + math.sin(angle) * radius, 0)
            if square ~= nil and World.free(square) then return square end
        end
    end
    return nil
end

function World.streetFloor(square)
    local name = ""
    pcall(function() name = square:getFloor():getSprite():getName() or "" end)
    return string.sub(name, 1, 13) == "blends_street" or string.sub(name, 1, 22) == "floors_exterior_street"
end

function World.street(x, y, reach)
    for radius = 0, reach, 2 do
        local steps = radius == 0 and 1 or 8
        for step = 0, steps - 1 do
            local angle = step * math.pi * 2 / steps
            local square = World.square(x + math.cos(angle) * radius, y + math.sin(angle) * radius, 0)
            if square ~= nil and World.streetFloor(square) and World.free(square) then
                local sx, sy = x, y
                pcall(function() sx, sy = square:getX(), square:getY() end)
                return { x = sx + 0.5, y = sy + 0.5 }
            end
        end
    end
    return nil
end

function World.safehouse(square)
    local inside = false
    pcall(function()
        if SafeHouse ~= nil and SafeHouse.isSafeHouse ~= nil and SafeHouse.isSafeHouse(square, nil, true) then inside = true end
    end)
    return inside
end

function World.queueRoom()
    local service = ProjectALife.DebugService
    if service == nil or type(service.queue) ~= "table" then return 0 end
    return (tonumber(service.maximumQueued) or 32) - #service.queue
end

function World.tag(uids, tag)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(uids) ~= "table" then return 0 end
    local done = 0
    for _, uid in ipairs(uids) do
        local record = registry.read(uid)
        if record ~= nil then
            local ok = pcall(registry.update, uid, record.revision, function(row)
                row.memory = type(row.memory) == "table" and row.memory or {}
                row.memory.fiesta = tag
            end)
            if ok then done = done + 1 end
        end
    end
    World.metrics.tagged = World.metrics.tagged + done
    return done
end

function World.spawn(player, request)
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "no_service" end
    local args = request.args
    local ok, reason = service.spawnEncounter(player, args, true)
    if not ok then
        World.metrics.refused = World.metrics.refused + 1
        return false, reason or "spawn_refused"
    end
    World.metrics.spawned = World.metrics.spawned + (tonumber(args.count) or 0)
    if type(service.watchGroup) == "function" then
        service.watchGroup(args.requestId, function(outcome)
            local uids = type(outcome) == "table" and outcome.actorUids or nil
            if type(uids) == "table" then World.tag(uids, request.tag) end
        end)
    end
    return true
end

function World.sweepZombies(job, cx, cy, radius, slice, cap)
    local tower = ProjectALife.TowerWarWorld
    if tower == nil or type(tower.sweepZombies) ~= "function" then return { scanned = 0, removed = 0, done = true } end
    return tower.sweepZombies(job, cx, cy, radius, slice, cap)
end

function World.tagged()
    local registry = ProjectALife.ActorRegistry
    local list = {}
    if registry == nil or type(registry.each) ~= "function" then return list end
    registry.each(function(record)
        local memory = type(record.memory) == "table" and record.memory or {}
        if memory.fiesta ~= nil and record.lifecycle ~= "dead" then list[#list + 1] = record.uid end
        return false
    end)
    return list
end

function World.retire(uid, reason)
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.read(uid) or nil
    if record == nil then return true end
    local service = ProjectALife.DebugService
    if service ~= nil and type(service.purgeActor) == "function" then
        local ok, done = pcall(service.purgeActor, record, reason or "fiesta")
        if ok and done == true then
            World.metrics.retired = World.metrics.retired + 1
            return true
        end
    end
    return false
end

function World.place(player, item)
    local place = ProjectALife.GmPlace
    if place == nil or type(place.start) ~= "function" then return false, "no_gm_place" end
    place.force = true
    local ok, started, why, summary = pcall(place.start, player, ProjectALife.FiestaRules.placeArgs(item))
    if not ok then return false, "place_error" end
    if started == true then
        World.metrics.places = World.metrics.places + 1
        return true, nil, summary ~= nil and summary.key or nil
    end
    return false, why
end

function World.placeState(key)
    local gm = ProjectALife.GmOrders
    if gm == nil or type(gm.state) ~= "function" then return nil end
    local record = gm.state().places[key]
    if record == nil then return nil end
    return record.state
end

function World.placeDrive(on)
    local place = ProjectALife.GmPlace
    if place == nil then return false end
    place.force = on == true or nil
    return true
end

function World.placeRemove(key)
    local place = ProjectALife.GmPlace
    if place == nil or type(place.remove) ~= "function" then return false end
    local ok, done = pcall(place.remove, key)
    return ok and done == true
end

function World.orbit()
    return ProjectALife.HeliOrbit
end

function World.flight(id)
    local director = ProjectALife.HeliOrbitDirector
    if director == nil then return nil end
    return director.flights[id]
end

function World.fleetStart(spec)
    local director, models, body = ProjectALife.HeliOrbitDirector, ProjectALife.HeliModels, ProjectALife.HeliBody
    if director == nil or models == nil or type(addVehicleDebug) ~= "function" then return nil, "no_heli" end
    local options, lab = ProjectALife.Options, ProjectALife.Experiments
    if lab ~= nil and lab.enabled("helipolish_fiesta") == true and options ~= nil and type(options.heliAllowed) == "function"
            and not options.heliAllowed() then
        return nil, "helicopters_off"
    end
    local profile = models.profiles[spec.profile]
    if profile == nil or (type(models.refusal) == "function" and models.refusal(profile) ~= nil) then profile = models.profiles.uh1 end
    if profile == nil then return nil, "no_profile" end
    local ex, ey = ProjectALife.FiestaRules.entryPoint(spec.centreX, spec.centreY, spec.bearing, spec.from, spec.offset)
    local square = World.groundNear(ex, ey, ProjectALife.FiestaData.fleet.spawnSearch)
    if square == nil then return nil, "no_ground" end
    local car
    local guarded = type(models.spawnable) == "function" and type(models.vet) == "function"
    if guarded then
        local spawnable, why = models.spawnable(profile.script)
        if not spawnable then models.fallback("spawn:" .. tostring(profile.script), why) return nil, "no_vehicle" end
    end
    pcall(function() car = addVehicleDebug(profile.script, IsoDirections.N, -1, square) end)
    if guarded then car = models.vet(car, profile.script) end
    if car == nil then return nil, "no_vehicle" end
    if body ~= nil then body.fresh(car) end
    pcall(function() car:getModData().ProjectALifeAircraft = spec.id end)
    local flight, why = director.start(nil, { id = spec.id, x = spec.centreX, y = spec.centreY, targetKey = spec.targetKey,
        kind = "passby", fromBearing = spec.bearing, arriveFrom = spec.from, offset = spec.offset, heightM = spec.heightM,
        speedMs = spec.speedMs, startSpeed = spec.speedMs, model = profile.script, vehicleId = car:getId(), durationS = 240,
        soundGroup = spec.soundGroup })
    if flight == nil then
        pcall(function() car:permanentlyRemove() end)
        return nil, why or "refused"
    end
    flight.hp = nil
    flight.scenery = true
    World.metrics.flights = World.metrics.flights + 1
    return flight
end

function World.crash(flight)
    local orbit = ProjectALife.HeliOrbit
    if orbit == nil then return false end
    return orbit.crash(flight, "fiesta") == "crashing"
end

function World.stopFlight(id)
    local director = ProjectALife.HeliOrbitDirector
    if director == nil then return false end
    return director.stop(id, "fiesta") == true
end

function World.fireCap()
    local cap
    pcall(function() cap = tonumber(IsoFireManager.maxFireObjects) end)
    return cap
end

function World.burn(square, kind, f)
    if square == nil or type(IsoFireManager) ~= "table" then return false end
    local ok
    if kind == "smoke" then
        ok = pcall(function() IsoFireManager.StartSmoke(getCell(), square, true, f.smokeEnergy, f.smokeLife) end)
    else
        ok = pcall(function() IsoFireManager.StartFire(getCell(), square, true, f.energy, f.life) end)
    end
    if ok then World.metrics.burned = World.metrics.burned + 1 end
    return ok
end

function World.putOut(square)
    if square == nil or type(square.stopFire) ~= "function" then return false end
    return pcall(function() square:stopFire() end)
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

function World.sound(name, x, y, z)
    local square = World.square(x, y, z or 0) or World.square(x, y, 0)
    if square == nil then return false end
    local ok = ProjectALife.SoundVolume.playSquareSound("ambient", square, name) ~= nil
    if ok then World.metrics.sounds = World.metrics.sounds + 1 end
    return ok
end

function World.noise(x, y, z, radius, volume)
    local ok = pcall(function() addSound(nil, math.floor(x), math.floor(y), math.floor(z or 0), radius, volume) end)
    if ok then World.metrics.noises = World.metrics.noises + 1 end
    return ok
end

function World.placePlayer(player, x, y, z)
    local ending = ProjectALife.EndingWorld
    if ending ~= nil and type(ending.placePlayer) == "function" then return ending.placePlayer(player, x, y, z) end
    return false
end

return World
