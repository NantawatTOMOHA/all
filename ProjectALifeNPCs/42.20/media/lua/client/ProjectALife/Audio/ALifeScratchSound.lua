require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Scratch = {
    last = nil,
    nextMs = 0,
    gapMs = 250,
    cooldownMs = 900,
    lastPlayMs = -1000000,
    volume = 0.6,
    sound = "ZombieScratch",
    metrics = { plays = 0, checks = 0 },
}
ProjectALife.ScratchSound = Scratch

function Scratch.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("scratch_sound") == true
end

function Scratch.counts(player)
    local ok, scratched, bitten = pcall(function()
        local parts = player:getBodyDamage():getBodyParts()
        local s, b = 0, 0
        for index = 0, parts:size() - 1 do
            local part = parts:get(index)
            if part:scratched() then s = s + 1 end
            if part:bitten() then b = b + 1 end
        end
        return s, b
    end)
    if not ok then return nil, nil end
    return scratched, bitten
end

function Scratch.play(player)
    local emitter
    pcall(function() emitter = player:getEmitter() end)
    if emitter == nil then return false end
    local volume = ProjectALife.SoundVolume
    local handle
    if volume ~= nil and type(volume.playEmitter) == "function" then
        handle = volume.playEmitter("combat", emitter, Scratch.sound, Scratch.volume)
    else
        pcall(function() handle = emitter:playSound(Scratch.sound) end)
    end
    return handle ~= nil and handle ~= 0
end

function Scratch.tick(player, now)
    if player == nil or not Scratch.on() then return false end
    now = now or (type(getTimestampMs) == "function" and getTimestampMs()) or 0
    if now < Scratch.nextMs then return false end
    Scratch.nextMs = now + Scratch.gapMs
    Scratch.metrics.checks = Scratch.metrics.checks + 1
    local scratched, bitten = Scratch.counts(player)
    if scratched == nil then return false end
    local last = Scratch.last
    Scratch.last = { scratched = scratched, bitten = bitten }
    if last == nil then return false end
    if scratched > last.scratched and bitten <= last.bitten and now - Scratch.lastPlayMs >= Scratch.cooldownMs then
        Scratch.lastPlayMs = now
        if Scratch.play(player) then
            Scratch.metrics.plays = Scratch.metrics.plays + 1
            return true
        end
    end
    return false
end

function Scratch.onTick()
    if type(getSpecificPlayer) ~= "function" then return end
    for index = 0, 3 do
        local player = getSpecificPlayer(index)
        if player ~= nil and (type(player.isLocalPlayer) ~= "function" or player:isLocalPlayer()) then Scratch.tick(player) end
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    local handlers = ProjectALife.Handlers
    if handlers ~= nil and type(handlers.add) == "function" then
        handlers.add("OnTick", "ALifeScratchSound", Scratch.onTick)
    else
        Events.OnTick.Add(Scratch.onTick)
    end
end

return Scratch
