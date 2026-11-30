require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"

ProjectALife = ProjectALife or {}

if ProjectALife.DialogueNames ~= nil then return ProjectALife.DialogueNames end

local Names = { option = "dialogue_state_lines", radius = 15, cooldownMs = 12000, lastAt = {}, metrics = { deaths = 0, called = 0, silent = 0 } }
ProjectALife.DialogueNames = Names

function Names.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(Names.option) == true
end

function Names.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Names.onDeath(shell)
    if shell == nil or not Names.on() then return false end
    if type(isClient) == "function" and isClient() then return false end
    local speech = ProjectALife.Speech
    local uid = speech.variable(shell, "ALifeUID")
    if uid == nil then return false end
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and type(registry.peek) == "function" and registry.peek(tostring(uid)) or nil
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or memory.groupId == nil then return false end
    Names.metrics.deaths = Names.metrics.deaths + 1
    local now = Names.nowMs()
    if now < (Names.lastAt[memory.groupId] or 0) then return false end
    local voice = ProjectALife.Voice
    local talk = ProjectALife.Talk
    if voice == nil or type(voice.play) ~= "function" or talk == nil then return false end
    local name = speech.nameOf(shell, record)
    local vars = name ~= nil and { name = name } or nil
    for _, member in ipairs(talk.groupMembers(record, Names.radius, shell)) do
        local ok, played = pcall(voice.play, member.shell, "ALLY_DOWN", { vars = vars })
        if ok and played == true then
            Names.lastAt[memory.groupId] = now + Names.cooldownMs
            Names.metrics.called = Names.metrics.called + 1
            return true
        end
    end
    Names.metrics.silent = Names.metrics.silent + 1
    return false
end

if type(Events) == "table" and Events.OnZombieDead ~= nil and type(Events.OnZombieDead.Add) == "function" then
    Events.OnZombieDead.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnZombieDead:Names.onDeath", Names.onDeath) or Names.onDeath)
end

return Names
