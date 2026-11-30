require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeMetaEvents"

ProjectALife = ProjectALife or {}

local Meme = {
    name = "PALWorldTrainer",
    metrics = { rolled = 0, played = 0, forced = 0, refused = {} },
    lastHours = nil,
}
ProjectALife.MetaMeme = Meme

function Meme.hours()
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function Meme.refuse(reason)
    local refused = Meme.metrics.refused
    refused[reason] = (refused[reason] or 0) + 1
    return false, reason
end

function Meme.memory()
    local client = ProjectALife.MetaClient
    if client ~= nil and type(client.airRaidMemory) == "function" then return client.airRaidMemory() end
    return nil
end

function Meme.nextHours()
    local memory = Meme.memory()
    local stored = memory ~= nil and tonumber(memory.memeNextHours) or nil
    local local_ = Meme.lastHours ~= nil and Meme.lastHours + (tonumber(ProjectALife.MetaEvents.meme.cooldownHours) or 6) or nil
    return math.max(stored or -1e9, local_ or -1e9)
end

function Meme.isNight()
    local hour
    pcall(function() hour = getGameTime():getHour() end)
    hour = tonumber(hour)
    if hour == nil then return false end
    local data = ProjectALife.MetaEvents.meme
    return hour >= data.nightFrom or hour < data.nightTo
end

function Meme.busy(player)
    local stats = type(player.getStats) == "function" and player:getStats() or nil
    if stats ~= nil then
        if type(stats.getNumChasingZombies) == "function" and (tonumber(stats:getNumChasingZombies()) or 0) > 0 then return true end
        if type(stats.getNumVisibleZombies) == "function" and (tonumber(stats:getNumVisibleZombies()) or 0) > 0 then return true end
    end
    return false
end

function Meme.allowed(forced)
    if not ProjectALife.Experiments.enabled("metasnd_meme") then return Meme.refuse("off") end
    if not ProjectALife.MetaEvents.soundAllowed(Meme.name) then return Meme.refuse("not_whitelisted") end
    if forced == true then return true end
    local player
    pcall(function() player = getSpecificPlayer(0) end)
    if player == nil then return Meme.refuse("no_player") end
    if type(player.isDead) == "function" and player:isDead() then return Meme.refuse("dead") end
    if type(player.isAsleep) == "function" and player:isAsleep() then return Meme.refuse("asleep") end
    if type(player.isOutside) == "function" and not player:isOutside() then return Meme.refuse("indoors") end
    if Meme.busy(player) then return Meme.refuse("combat") end
    local menu = ProjectALife.TalkMenu
    if menu ~= nil and menu.instance ~= nil then return Meme.refuse("dialogue") end
    local ending = ProjectALife.EndingClient
    if ending ~= nil and (ending.show ~= nil or ending.screen ~= nil) then return Meme.refuse("ending") end
    if ProjectALife.Experiments.enabled("metasnd_meme_night_only") and not Meme.isNight() then
        return Meme.refuse("daylight")
    end
    local hours = Meme.hours()
    if hours < Meme.nextHours() then return Meme.refuse("cooldown") end
    return true
end

function Meme.commit(hours)
    hours = tonumber(hours) or Meme.hours()
    Meme.lastHours = hours
    local memory = Meme.memory()
    if memory ~= nil then memory.memeNextHours = hours + (tonumber(ProjectALife.MetaEvents.meme.cooldownHours) or 6) end
    Meme.metrics.played = Meme.metrics.played + 1
end

function Meme.apply(event, day, random)
    local meta = ProjectALife.MetaEvents
    if event.followUps ~= nil then
        local kept = {}
        for _, step in ipairs(event.followUps) do
            if step.name ~= Meme.name then kept[#kept + 1] = step end
        end
        event.followUps = kept
    end
    if event.oneShot ~= Meme.name then return event end
    Meme.metrics.rolled = Meme.metrics.rolled + 1
    if Meme.allowed(false) then
        event.oneShotVolume = tonumber(meta.meme.volume) or 1
        Meme.commit(Meme.hours())
        return event
    end
    event.oneShot = nil
    for _ = 1, 3 do
        local pick = meta.ambienceForRoll(random(), day)
        if pick ~= nil and pick ~= Meme.name then
            event.oneShot = pick
            break
        end
    end
    event.oneShot = event.oneShot or "PALWorldCarAlarm"
    return event
end

function Meme.planForced(event)
    if not Meme.allowed(true) then
        event.oneShot = nil
        return nil
    end
    event.oneShot = Meme.name
    event.oneShotVolume = tonumber(ProjectALife.MetaEvents.meme.volume) or 1
    event.durationMs = 45000
    Meme.metrics.forced = Meme.metrics.forced + 1
    return event
end

if type(ALifeDebugSpawnerWindow) == "table" and type(ALifeDebugSpawnerWindow.clientQANames) == "table" then
    table.insert(ALifeDebugSpawnerWindow.clientQANames, "MetaMeme")
end

return Meme
