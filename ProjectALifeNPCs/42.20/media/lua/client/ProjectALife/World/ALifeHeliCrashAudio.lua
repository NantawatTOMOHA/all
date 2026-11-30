require "ProjectALife/Audio/ALifeSoundVolume"
ProjectALife = ProjectALife or {}
local Audio = { entries = {}, seen = {}, order = {}, nextTick = 0 }
ProjectALife.HeliCrashAudio = Audio

function Audio.now()
    return type(getTimestampMs) == "function" and getTimestampMs() or 0
end

function Audio.stop(id)
    local entry = Audio.entries[id]
    if entry == nil then return end
    Audio.entries[id] = nil
    if entry.emitter == nil then return end
    pcall(function()
        entry.emitter:stopAll()
        entry.emitter:tick()
        local world = getWorld()
        if world and type(world.returnOwnershipOfEmitter) == "function" then world:returnOwnershipOfEmitter(entry.emitter) end
    end)
end

function Audio.reset()
    for id in pairs(Audio.entries) do Audio.stop(id) end
    Audio.seen, Audio.order, Audio.nextTick = {}, {}, 0
end

function Audio.remember(id)
    if Audio.seen[id] then return false end
    Audio.seen[id] = true
    Audio.order[#Audio.order + 1] = id
    if #Audio.order > 64 then Audio.seen[table.remove(Audio.order, 1)] = nil end
    return true
end

function Audio.silent()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heli_crash_silent") == true
end

function Audio.play(entry)
    if Audio.silent() then return end
    if entry.emitter ~= nil or entry.wreck then return end
    local now = Audio.now()
    if now < (entry.retryAt or 0) then return end
    entry.retryAt = now + 1000
    pcall(function()
        local world = type(getWorld) == "function" and getWorld() or nil
        if world == nil then return end
        local emitter = world:getFreeEmitter(entry.x, entry.y, entry.z)
        if emitter == nil then return end
        entry.emitter = emitter
        if not entry.wreck then
            entry.descent = emitter:playSoundLoopedImpl(Audio.fallCue())
            emitter:setVolume(entry.descent, ProjectALife.SoundVolume.scale("heli", 0.8))
            ProjectALife.SoundVolume.track("heli", emitter, entry.descent, 0.8)
            entry.alarm = emitter:playSoundLoopedImpl("ALifeCrash_Alarm")
            emitter:setVolume(entry.alarm, ProjectALife.SoundVolume.scale("heli", 0.48))
            ProjectALife.SoundVolume.track("heli", emitter, entry.alarm, 0.48)
        end
    end)
end

function Audio.update(flight, impact)
    if Audio.silent() then return end
    if type(flight) ~= "table" or flight.id == nil then return end
    local id, now = tostring(flight.id), Audio.now()
    if impact then
        if not Audio.remember(id) then return end
        Audio.stop(id)
        Audio.boom(flight)
    elseif flight.phase ~= "crashing" or Audio.seen[id] then
        return
    end
    local entry = Audio.entries[id]
    if entry == nil then
        local count, oldest, oldestAt = 0, nil, math.huge
        for key, value in pairs(Audio.entries) do
            count = count + 1
            if value.started < oldestAt then oldest, oldestAt = key, value.started end
        end
        if count >= 8 then Audio.stop(oldest) end
        entry = { started = now, untilMs = now + (impact and 30000 or 12000), wreck = impact == true }
        Audio.entries[id] = entry
    end
    entry.x, entry.y = tonumber(flight.x) or 0, tonumber(flight.y) or 0
    entry.z = impact and 0 or math.max(0, (tonumber(flight.heightM) or 0) / 2.44949)
    Audio.play(entry)
    if entry.emitter then pcall(function() entry.emitter:setPos(entry.x, entry.y, entry.z) end) end
end

function Audio.tick()
    local now = Audio.now()
    if now < Audio.nextTick then return end
    Audio.nextTick = now + 50
    for id, entry in pairs(Audio.entries) do
        if now >= entry.untilMs then Audio.stop(id) else
            Audio.play(entry)
            Audio.follow(id, entry)
        end
    end
end

function Audio.follow(id, entry)
    if entry.wreck or not Audio.followOn() then return false end
    local orbit = ProjectALife.HeliOrbit
    local flight = orbit ~= nil and orbit.flights[id] or nil
    if flight == nil or flight.phase ~= "crashing" then return false end
    entry.x, entry.y = tonumber(flight.x) or entry.x, tonumber(flight.y) or entry.y
    entry.z = math.max(0, (tonumber(flight.heightM) or 0) / 2.44949)
    if entry.emitter then pcall(function() entry.emitter:setPos(entry.x, entry.y, entry.z) end) end
    return true
end

function Audio.followOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heli_fall_sound") == true
end

function Audio.combatAudio()
    local combat = ProjectALife.HeliCombat
    return combat ~= nil and combat.on() and combat.row("audio")
end

function Audio.fallCue()
    if Audio.combatAudio() then return ProjectALife.HeliCombat.data.fallCue end
    return "ALifeCrash_Descent"
end

function Audio.boom(flight)
    if true then return false end
    if not Audio.combatAudio() or type(isClient) ~= "function" or not isClient() then return false end
    return pcall(function()
        local emitter = getWorld():getFreeEmitter(tonumber(flight.x) or 0, tonumber(flight.y) or 0, 0)
        ProjectALife.SoundVolume.playEmitter("heli", emitter, ProjectALife.HeliCombat.data.boomCue)
    end) == true
end

return Audio
