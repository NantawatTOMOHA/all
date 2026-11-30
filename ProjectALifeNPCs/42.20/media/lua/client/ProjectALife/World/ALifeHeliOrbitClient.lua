require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliBody"
require "ProjectALife/World/ALifeHeliRotors"
require "ProjectALife/World/ALifeHeliCrashAudio"
require "ProjectALife/World/ALifeHeliSoundMix"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Heli = {
    adapters = {},
    bodies = {},
    emitters = {},
    vehicles = {},
    offsets = {},
    roped = {},
    settings = {
        model = "Base.ALifeHeli",
        storey = 3,
        metresPerStorey = ProjectALife.HeliBody.metresPerFloor,
        glideMaxMs = 1000,
        snapTiles = 12,
        blendS = 0.35,
        blendMin = 0.02,
        rotorSound = "ALifeHeli_Rotor",
        turbineSound = "ALifeHeli_Turbine",
        ropeSound = "PALReinforcementRappel",
        soundRange = 180,
        spawnTries = 3,
        spawnBackoffMs = { 2000, 6000, 15000 },
    },
    spawnState = {},
    cueLogged = {},
    tails = {},
    metrics = { spawned = 0, placed = 0, removed = 0, spawnFaults = 0, soundFaults = 0, backend = "none", blended = 0, snapped = 0 },
}
ProjectALife.HeliOrbitClient = Heli

function Heli.reset()
    ProjectALife.HeliCrashAudio.reset()
    for id in pairs(Heli.emitters) do Heli.hush(id, true) end
    for id in pairs(Heli.tails) do Heli.endTail(id) end
    Heli.bodies = {}
    Heli.emitters = {}
    Heli.vehicles = {}
    Heli.offsets = {}
    Heli.roped = {}
    Heli.spawnState = {}
    Heli.nearFlights = {}
    Heli.cueLogged = {}
    Heli.metrics = { spawned = 0, placed = 0, removed = 0, spawnFaults = 0, soundFaults = 0, backend = "none", blended = 0, snapped = 0 }
end

function Heli.storeyFor(flight)
    local metres = Orbit.number(flight.heightM, Heli.settings.storey * Heli.settings.metresPerStorey, 0, 60)
    local storey = math.floor(metres / Heli.settings.metresPerStorey + 0.5)
    if storey < 1 then storey = 1 end
    if storey > 7 then storey = 7 end
    return storey
end

function Heli.squareAt(x, y, z)
    local square
    pcall(function()
        if type(getCell) ~= "function" then return end
        local cell = getCell()
        if cell == nil or type(cell.getGridSquare) ~= "function" then return end
        square = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    end)
    return square
end

function Heli.modelInstalled(model)
    if type(Heli.adapters.modelInstalled) == "function" then return Heli.adapters.modelInstalled(model) end
    local found = false
    pcall(function()
        if type(getScriptManager) ~= "function" then return end
        local manager = getScriptManager()
        if manager == nil or type(manager.getVehicle) ~= "function" then return end
        found = manager:getVehicle(model) ~= nil
    end)
    return found
end

function Heli.spawn(flight)
    if type(Heli.adapters.spawn) == "function" then return Heli.adapters.spawn(flight) end
    local model = tostring(flight.model or Heli.settings.model)
    if not Heli.modelInstalled(model) then
        if not Heli.missingLogged then
            Heli.missingLogged = true
            print("[ALIFE-HELI-ORBIT] vehicle script " .. model .. " is not installed: enable the helicopter mod "
                .. "(the orbit keeps running with sound only)")
        end
        return nil
    end
    local models = ProjectALife.HeliModels
    if models ~= nil and type(models.spawnable) == "function" then
        local ok, why = models.spawnable(model)
        if not ok then
            models.fallback("spawn:" .. model, why, flight.id, model)
            return nil
        end
    end
    local x, y = flight.x, flight.y
    if Heli.rowOn("heli_spawn_retry_cap") then
        x, y = Heli.spawnSpot(flight)
        if x == nil then return nil end
    end
    local body
    pcall(function()
        if type(addVehicle) ~= "function" then return end
        body = addVehicle(model, x, y, 0)
    end)
    if models ~= nil and type(models.vet) == "function" then return models.vet(body, model, flight.id) end
    return body
end

function Heli.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Heli.spotOk(x, y)
    if type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return false end
    local square = Heli.squareAt(x, y, 0)
    if square == nil then return false end
    local solid = false
    pcall(function() if type(square.isSolid) == "function" then solid = square:isSolid() == true end end)
    return not solid
end

function Heli.nearPlayer(flight)
    if not Heli.rowOn("heli151_spawn2") or flight.kind == "drop" or flight.kind == "ending" then return false end
    local px, py
    pcall(function()
        local player = type(getPlayer) == "function" and getPlayer() or nil
        if player ~= nil then px, py = player:getX(), player:getY() end
    end)
    if type(px) ~= "number" or type(py) ~= "number" or type(flight.x) ~= "number" or type(flight.y) ~= "number" then return false end
    local reach = 30
    return (flight.x - px) ^ 2 + (flight.y - py) ^ 2 < reach * reach
end

function Heli.spawnSpot(flight)
    if type(getCell) ~= "function" then return flight.x, flight.y end
    if Heli.spotOk(flight.x, flight.y) then return flight.x, flight.y end
    if Heli.rowOn("heli151_spawn") then Heli.spawnUnloaded = true return nil end
    if Heli.spotOk(flight.centreX, flight.centreY) then return flight.centreX, flight.centreY end
    local px, py
    pcall(function()
        local player = type(getPlayer) == "function" and getPlayer() or nil
        if player ~= nil then px, py = player:getX(), player:getY() end
    end)
    if Heli.spotOk(px, py) then return px, py end
    return nil
end

function Heli.spawnGate(id, now)
    if not Heli.rowOn("heli_spawn_retry_cap") then return true end
    local st = Heli.spawnState[id]
    if st == nil then return true end
    if st.gaveUp then return false end
    return now >= st.nextAt
end

function Heli.spawnFailed(flight, now)
    if not Heli.rowOn("heli_spawn_retry_cap") then return end
    local st = Heli.spawnState[flight.id] or { tries = 0, nextAt = 0 }
    Heli.spawnState[flight.id] = st
    st.tries = st.tries + 1
    local backoff = Heli.settings.spawnBackoffMs
    if st.tries >= Heli.settings.spawnTries then
        st.gaveUp = true
        print("[ALIFE-HELI-ORBIT] body spawn gave up id=" .. tostring(flight.id) .. " tries=" .. st.tries .. " (sound only)")
        return
    end
    st.nextAt = now + (backoff[st.tries] or backoff[#backoff])
    if st.tries == 1 then
        print("[ALIFE-HELI-ORBIT] body spawn failed id=" .. tostring(flight.id) .. " retry in " .. (st.nextAt - now) .. " ms")
    end
end

function Heli.ensureBody(flight)
    local body = Heli.bodies[flight.id]
    if body ~= nil then return body end
    local now = Heli.nowMs()
    if Heli.nearPlayer(flight) then
        Heli.nearFlights = Heli.nearFlights or {}
        Heli.nearFlights[flight.id] = true
    end
    if Heli.nearFlights ~= nil and Heli.nearFlights[flight.id] == true and Heli.rowOn("heli151_spawn2") then
        Heli.metrics.backend = "sound_only"
        return nil
    end
    if not Heli.spawnGate(flight.id, now) then return nil end
    Heli.spawnUnloaded = nil
    body = Heli.spawn(flight)
    if body == nil and Heli.spawnUnloaded == true and Heli.rowOn("heli151_spawn") then
        Heli.spawnUnloaded = nil
        local st = Heli.spawnState[flight.id] or { tries = 0, nextAt = 0 }
        Heli.spawnState[flight.id] = st
        st.nextAt = now + 1000
        Heli.metrics.backend = "sound_only"
        return nil
    end
    if body == nil then
        Heli.metrics.spawnFaults = Heli.metrics.spawnFaults + 1
        Heli.metrics.backend = "sound_only"
        Heli.spawnFailed(flight, now)
        return nil
    end
    Heli.spawnState[flight.id] = nil
    Heli.bodies[flight.id] = body
    if ProjectALife.HeliBody ~= nil then ProjectALife.HeliBody.fresh(body) end
    pcall(function() body:getModData().ProjectALifeAircraft = flight.id end)
    local guard = ProjectALife.RoadworthyGuard
    if guard ~= nil and guard.rowOn() then guard.audit(body) end
    Heli.metrics.spawned = Heli.metrics.spawned + 1
    Heli.metrics.backend = "vehicle"
    pcall(function()
        if type(body.setPhysicsActive) == "function" then body:setPhysicsActive(false) end
        if type(body.isEngineRunning) == "function" and body:isEngineRunning()
                and type(body.shutOff) == "function" then body:shutOff() end
    end)
    print("[ALIFE-HELI-ORBIT] body spawned for " .. tostring(flight.id))
    return body
end

function Heli.nowMs()
    if type(Heli.adapters.now) == "function" then return Heli.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Heli.place(flight)
    local body = Heli.bodies[flight.id]
    if body == nil then return false end
    local placed = ProjectALife.HeliBody.place(body, flight, Heli.nowMs())
    if placed then
        ProjectALife.HeliBody.spin(body, Heli.nowMs())
        Heli.metrics.placed = Heli.metrics.placed + 1
    end
    return placed
end

function Heli.blend(flight, px, py)
    local dx, dy = px - flight.x, py - flight.y
    local miss = math.sqrt(dx * dx + dy * dy)
    if miss < Heli.settings.blendMin then
        Heli.offsets[flight.id] = nil
    elseif miss > Heli.settings.snapTiles then
        Heli.offsets[flight.id] = nil
        Heli.metrics.snapped = Heli.metrics.snapped + 1
    else
        Heli.offsets[flight.id] = { x = dx, y = dy }
        Heli.metrics.blended = Heli.metrics.blended + 1
    end
    return miss
end

function Heli.settle(dt)
    Heli.tailTick()
    local keep = math.exp(-dt / Heli.settings.blendS)
    for id, offset in pairs(Heli.offsets) do
        offset.x, offset.y = offset.x * keep, offset.y * keep
        if offset.x * offset.x + offset.y * offset.y < Heli.settings.blendMin * Heli.settings.blendMin then Heli.offsets[id] = nil end
    end
end

function Heli.shown(flight)
    local offset = Heli.offsets[flight.id]
    if offset == nil then return flight end
    return setmetatable({ x = flight.x + offset.x, y = flight.y + offset.y }, { __index = flight })
end

function Heli.crewed(flight)
    local Body = ProjectALife.HeliBody
    Heli.vehicles[flight.id] = flight.vehicleId
    local car = Body.vehicle(flight.vehicleId)
    if car == nil then return false end
    if type(isClient) == "function" and isClient() then Body.place(car, Heli.shown(flight), Heli.nowMs()) end
    Body.spin(car, Heli.nowMs())
    Body.show(car, flight.fade)
    Body.rope(car, flight.rope == true, flight, flight.phase == "crashed")
    Body.crashStall(car, flight, Heli.nowMs())
    if ProjectALife.HeliRotors ~= nil then ProjectALife.HeliRotors.keep(car, flight, Heli.nowMs()) end
    return true
end

function Heli.down(flight)
    return flight.damage == 3 or flight.phase == "crashing" or flight.phase == "crashed"
end

function Heli.volumeCategory(entry)
    if entry.music ~= "playing" then return "heli" end
    return ProjectALife.SoundVolume.musicCategory(entry.cue)
end

function Heli.musicOff()
    local pref = ProjectALife.HeliMusicPref
    return pref ~= nil and type(pref.off) == "function" and pref.off() == true
end

function Heli.musicHeld(id)
    for other, entry in pairs(Heli.emitters) do
        if other ~= id and entry.music == "playing" then return true end
    end
    if Heli.rowOn("heli151_sound") then return false end
    for other in pairs(Heli.tails) do
        if other ~= id then return true end
    end
    return false
end

function Heli.ensureSound(flight)
    if Heli.down(flight) or Heli.muted == true then
        Heli.hush(flight.id)
        return nil
    end
    local entry = Heli.emitters[flight.id]
    if type(Heli.adapters.emitter) == "function" then
        entry = entry or Heli.adapters.emitter(flight)
        Heli.emitters[flight.id] = entry
        return entry
    end
    pcall(function()
        if entry == nil then
            if type(getWorld) ~= "function" then return end
            local world = getWorld()
            if world == nil or type(world.getFreeEmitter) ~= "function" then return end
            local emitter = world:getFreeEmitter(flight.x, flight.y, Heli.storeyFor(flight))
            if emitter == nil then return end
            entry = { emitter = emitter, handle = nil }
            Heli.emitters[flight.id] = entry
        end
        local playing = false
        if entry.handle ~= nil and type(entry.emitter.isPlaying) == "function" then
            playing = entry.emitter:isPlaying(entry.handle) == true
        end
        if entry.music == "playing" and not playing and Heli.nowMs() - entry.musicAt > 1500 then
            entry.music, entry.handle = "done", nil
        elseif entry.music == "playing" then
            playing = true
        end
        if entry.music == "playing" and Heli.musicOff() then
            if entry.handle ~= nil and type(entry.emitter.stopSound) == "function" then pcall(entry.emitter.stopSound, entry.emitter, entry.handle) end
            entry.music, entry.handle, playing = "done", nil, false
        end
        if entry.music == nil or entry.music == "queued" then
            local mix = ProjectALife.HeliSoundMix
            local music = mix ~= nil and mix.musicFor(flight) or nil
            if music ~= nil and Heli.musicOff() then music, entry.music = nil, "done" end
            local held = music ~= nil and Heli.musicHeld(flight.id)
            if held and Heli.rowOn("heli_music_queue") and not Heli.rowOn("heli151_music") then
                entry.music = "queued"
            elseif music ~= nil and not held and type(entry.emitter.playSoundImpl) == "function" then
                local rotor = entry.music == "queued" and entry.handle or nil
                local started = ProjectALife.SoundVolume.playImpl(ProjectALife.SoundVolume.musicCategory(music.sound), entry.emitter, music.sound, nil, true)
                if started ~= nil and started ~= 0 then
                    if rotor ~= nil and type(entry.emitter.stopSound) == "function" then pcall(entry.emitter.stopSound, entry.emitter, rotor) end
                    entry.handle, entry.music, entry.musicAt, playing = started, "playing", Heli.nowMs(), true
                    entry.cue = music.sound
                    if Heli.rowOn("heli151_sound") then
                        for tailId in pairs(Heli.tails) do Heli.endTail(tailId) end
                    end
                end
            end
            if entry.music ~= "queued" and entry.music == nil and music ~= nil then entry.music = "done" end
        end
        if not playing and entry.music ~= "playing" and type(entry.emitter.playSoundLoopedImpl) == "function" then
            entry.cue = flight.model == "Base.ALifeBlackHawk" and "ALifeBlackHawk_Rotor" or Heli.settings.rotorSound
            entry.handle = entry.emitter:playSoundLoopedImpl(entry.cue)
        end
        if type(entry.emitter.setPos) == "function" then
            entry.emitter:setPos(flight.x, flight.y, Heli.storeyFor(flight))
        end
        if entry.handle ~= nil and type(entry.emitter.setVolume) == "function" then
            entry.emitter:setVolume(entry.handle, ProjectALife.SoundVolume.scale(Heli.volumeCategory(entry),
                Orbit.number(flight.fade, 1, 0, 1) * ProjectALife.HeliBody.level(flight.vehicleId, Heli.nowMs())))
        end
    end)
    if entry == nil or entry.handle == nil then Heli.metrics.soundFaults = Heli.metrics.soundFaults + 1 end
    if entry ~= nil and entry.cue ~= nil and Heli.cueLogged[flight.id] == nil and Heli.rowOn("heli_pass_sound_fix") then
        Heli.cueLogged[flight.id] = true
        print("[ALIFE-HELI-ORBIT] cue flight=" .. tostring(flight.id) .. " kind=" .. tostring(flight.kind) .. " cue=" .. tostring(entry.cue))
    end
    return entry
end

function Heli.wind(flight, now)
    local entry = Heli.emitters[flight.id]
    if entry == nil then return false end
    local level = ProjectALife.HeliBody.level(flight.vehicleId, now)
    if level <= 0 then return Heli.hush(flight.id) end
    if entry.handle ~= nil and type(entry.emitter.setVolume) == "function" then
        entry.emitter:setVolume(entry.handle, ProjectALife.SoundVolume.scale(Heli.volumeCategory(entry),
            Orbit.number(flight.fade, 1, 0, 1) * level))
    end
    return true
end

function Heli.endTail(id)
    local tail = Heli.tails[id]
    Heli.tails[id] = nil
    if tail == nil then return false end
    pcall(function()
        local emitter = tail.entry.emitter
        if type(emitter.stopAll) == "function" then emitter:stopAll() end
        if type(emitter.tick) == "function" then emitter:tick() end
        if type(getWorld) == "function" then
            local world = getWorld()
            if world ~= nil and type(world.returnOwnershipOfEmitter) == "function" then world:returnOwnershipOfEmitter(emitter) end
        end
    end)
    return true
end

function Heli.tailTick()
    local any = false
    for _ in pairs(Heli.tails) do any = true break end
    if not any then return end
    local now = Heli.nowMs()
    for id, tail in pairs(Heli.tails) do
        local playing = false
        if now < tail.untilMs and tail.entry.handle ~= nil and type(tail.entry.emitter.isPlaying) == "function" then
            pcall(function() playing = tail.entry.emitter:isPlaying(tail.entry.handle) == true end)
        end
        if not playing then Heli.endTail(id) end
    end
end

function Heli.hush(id, force)
    local entry = Heli.emitters[id]
    if entry == nil then return false end
    if force ~= true and entry.music == "playing" and entry.handle ~= nil and Heli.rowOn("heli_music_tail") and not Heli.rowOn("heli151_music")
            and type(entry.emitter.isPlaying) == "function" then
        local playing = false
        pcall(function() playing = entry.emitter:isPlaying(entry.handle) == true end)
        if playing then
            Heli.tails[id] = { entry = entry, untilMs = Heli.nowMs() + 60000 }
            Heli.emitters[id] = nil
            return true
        end
    end
    pcall(function()
        local emitter = entry.emitter
        if type(emitter.stopAll) == "function" then emitter:stopAll() end
        if type(emitter.tick) == "function" then emitter:tick() end
        if type(getWorld) == "function" then
            local world = getWorld()
            if world ~= nil and type(world.returnOwnershipOfEmitter) == "function" then
                world:returnOwnershipOfEmitter(emitter)
            end
        end
    end)
    Heli.emitters[id] = nil
    return true
end

function Heli.hardReason(reason)
    if not Heli.rowOn("heli151_remove") then return false end
    return reason == "admin" or reason == "stopped" or reason == "helicopters_off" or reason == "admin_all"
end

function Heli.remove(id, reason)
    ProjectALife.HeliCrashAudio.stop(tostring(id))
    local body = Heli.bodies[id]
    if body ~= nil then
        pcall(function()
            if type(body.permanentlyRemove) == "function" then body:permanentlyRemove()
            elseif type(body.removeFromWorld) == "function" then body:removeFromWorld() end
        end)
        Heli.bodies[id] = nil
        Heli.metrics.removed = Heli.metrics.removed + 1
    end
    Heli.hush(id, Heli.hardReason(reason))
    if Heli.hardReason(reason) then Heli.endTail(id) end
    Heli.offsets[id] = nil
    Heli.roped[id] = nil
    Heli.spawnState[id] = nil
    if Heli.nearFlights ~= nil then Heli.nearFlights[id] = nil end
    Heli.cueLogged[id] = nil
    if Heli.vehicles[id] ~= nil then
        ProjectALife.HeliBody.forget(Heli.vehicles[id])
        Heli.vehicles[id] = nil
    end
    Orbit.flights[tostring(id)] = nil
    print("[ALIFE-HELI-ORBIT] removed " .. tostring(id) .. " (" .. tostring(reason or "end") .. ")")
    return true
end

function Heli.removeAll(reason)
    ProjectALife.HeliCrashAudio.reset()
    local removed = 0
    for id in pairs(Heli.bodies) do
        if Heli.remove(id, reason) then removed = removed + 1 end
    end
    local hard = Heli.hardReason(reason)
    for id in pairs(Heli.emitters) do Heli.hush(id, hard) end
    if hard then
        for id in pairs(Heli.tails) do Heli.endTail(id) end
        for id in pairs(Orbit.flights) do Orbit.flights[id] = nil end
    end
    return removed
end

function Heli.ropeSound(flight)
    if type(Heli.adapters.ropeSound) == "function" then return Heli.adapters.ropeSound(flight) end
    pcall(function()
        local x, y = math.floor(flight.x), math.floor(flight.y)
        if getCell():getGridSquare(x, y, 0) == nil then return end
        ProjectALife.SoundVolume.playWorld("heli", Heli.settings.ropeSound, x, y, 0, 20, 1)
    end)
    Heli.metrics.ropes = (Heli.metrics.ropes or 0) + 1
    return true
end

function Heli.onCommand(command, payload)
    if type(payload) ~= "table" then return false end
    if command == "alifeHeliOrbitEnd" then
        if payload.reason == "admin_all" and Heli.rowOn("heli151_remove") then
            Heli.removeAll("admin")
            return true
        end
        if payload.reason == "crashed" and type(payload.wreck) == "table" then
            local wreck = Orbit.apply(payload.wreck)
            if wreck then
                Heli.hush(wreck.id)
                if Heli.muted ~= true then ProjectALife.HeliCrashAudio.update(wreck, true) end
                Heli.offsets[wreck.id] = nil
                Heli.crewed(wreck)
                Heli.wind(wreck, Heli.nowMs())
                return true
            end
        end
        return Heli.remove(payload.id, payload.reason)
    end
    if command ~= "alifeHeliOrbitSync" then return false end
    local before = Orbit.flights[tostring(payload.id)]
    local px, py
    if before ~= nil and Orbit.finite(before.x) and Orbit.finite(before.y)
            and Heli.nowMs() - (before.syncAtMs or -1e9) <= Heli.settings.glideMaxMs + 500 then
        local seen = Heli.shown(before)
        px, py = seen.x, seen.y
    end
    local flight = Orbit.apply(payload)
    if flight == nil then return false end
    if flight.rope == true and flight.kind == "drop" and Heli.roped[flight.id] == nil then
        Heli.roped[flight.id] = true
        Heli.ropeSound(flight)
    end
    if px ~= nil and flight.vehicleId ~= nil then Heli.blend(flight, px, py) else Heli.offsets[flight.id] = nil end
    flight.syncAtMs = Heli.nowMs()
    if flight.phase == "done" then return Heli.remove(flight.id, "done") end
    if flight.vehicleId ~= nil then
        Heli.crewed(flight)
    else
        Heli.ensureBody(flight)
        Heli.place(flight)
    end
    if Heli.down(flight) then
        Heli.hush(flight.id)
        if Heli.muted ~= true then ProjectALife.HeliCrashAudio.update(flight, false) end
    else Heli.ensureSound(flight) end
    return true
end

function Heli.glide()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = Heli.glideBody()
    if mark ~= nil then probe.tickSpan("heli", "orbit_client", mark) end
    return result
end

function Heli.glideBody()
    if Heli.muted == true then ProjectALife.HeliCrashAudio.reset() else ProjectALife.HeliCrashAudio.tick() end
    if type(isClient) ~= "function" or not isClient() then return 0 end
    local now = Heli.nowMs()
    local dt = (now - (Heli.glideAt or now)) / 1000
    Heli.glideAt = now
    if dt <= 0 then return 0 end
    if dt > 0.25 then dt = 0.25 end
    local Body = ProjectALife.HeliBody
    local moved = 0
    Heli.settle(dt)
    for id in pairs(Heli.vehicles) do
        local flight = Orbit.flights[tostring(id)]
        if flight ~= nil and flight.phase ~= "done" and Orbit.finite(flight.x) and Orbit.finite(flight.heading)
                and (flight.phase == "crashed" or now - (flight.syncAtMs or 0) <= Heli.settings.glideMaxMs) then
            if flight.phase == "crashed" then
                flight.speed, flight.yawRate = 0, 0
                Heli.wind(flight, now)
            elseif flight.phase == "crashing" then
                Orbit.advanceCrash(flight, dt)
                if Heli.muted ~= true then ProjectALife.HeliCrashAudio.update(flight, false) end
                Heli.hush(flight.id)
            else
                local speed = Orbit.number(flight.speed, 0, 0, 80)
                local turn = Orbit.number(flight.yawRate, 0, -3, 3) * dt
                flight.heading = Orbit.wrap(flight.heading + turn)
                if Orbit.finite(flight.vx) and Orbit.finite(flight.vy) then
                    local ax, ay = Orbit.number(flight.ax, 0, -30, 30), Orbit.number(flight.ay, 0, -30, 30)
                    flight.x = flight.x + flight.vx * dt + 0.5 * ax * dt * dt
                    flight.y = flight.y + flight.vy * dt + 0.5 * ay * dt * dt
                    flight.vx, flight.vy = flight.vx + ax * dt, flight.vy + ay * dt
                else
                    flight.x = flight.x + math.cos(flight.heading) * speed * dt
                    flight.y = flight.y + math.sin(flight.heading) * speed * dt
                end
            end
            if flight.exiting == true and flight.phase ~= "crashing" and flight.phase ~= "crashed" then
                local rate = Orbit.number(flight.fadeRate, 0, 0, 5)
                if rate > 0 and tonumber(flight.fade) ~= nil then flight.fade = math.max(0, flight.fade - rate * dt) end
                local climb = Orbit.number(flight.climb, 0, -20, 20)
                if climb > 0 and tonumber(flight.heightM) ~= nil then flight.heightM = math.min(Orbit.settings.heightMax, flight.heightM + climb * dt) end
            end
            local car = Body.vehicle(flight.vehicleId)
            if car ~= nil and Body.place(car, Heli.shown(flight), now) then
                moved = moved + 1
                Body.show(car, flight.fade)
                if flight.exiting == true then Heli.wind(flight, now) end
            end
            if car ~= nil and flight.kind == "drop" then Body.rope(car, flight.rope == true, flight) end
            if car ~= nil and ProjectALife.HeliRotors ~= nil then ProjectALife.HeliRotors.keep(car, flight, now) end
        end
    end
    return moved
end

function Heli.onServerCommand(module, command, args)
    if module ~= "ProjectALife" then return end
    Heli.onCommand(command, args)
end

if Events ~= nil and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Heli.onServerCommand) end
if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliOrbitClient", Heli.glide) else Events.OnTick.Add(Heli.glide) end end

return Heli
