require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Night/ALifeNightLight"
require "ProjectALife/Talk/Data/ALifeDialogueIndex"

ProjectALife = ProjectALife or {}

local NL = ProjectALife.NightLight
if NL.barksReady == true then return NL end
NL.barksReady = true

NL.barkEvents = { "NIGHT_CANT_SEE", "NIGHT_LIGHT_SPOTTED" }

local index = ProjectALife.DialogueDataIndex
if type(index) == "table" and type(index.barks) == "table" then
    for _, event in ipairs(NL.barkEvents) do
        if index.barks[event] == nil then index.barks[event] = "nightlight_1" end
    end
end

function NL.groupOf(actor)
    local memory = type(actor) == "table" and actor.memory or nil
    if type(memory) == "table" and memory.groupId ~= nil then return tostring(memory.groupId) end
    return "solo:" .. tostring(type(actor) == "table" and actor.uid or "")
end

function NL.say(actor, shell, event, nowMs)
    if not NL.on("nightlight_barks") or type(actor) ~= "table" or shell == nil then return nil end
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.bark) ~= "function" then return nil end
    if type(speech.authoritative) == "function" and not speech.authoritative() then return nil end
    if type(speech.alive) == "function" and not speech.alive(shell) then return nil end
    local group = NL.groupOf(actor)
    if not NL.barkAllowed(shell, group, event, nowMs) then return nil end
    local text = speech.bark(actor, shell, event, { scope = "ambient", context = { activity = "night" } })
    if text == nil then return nil end
    NL.barkTaken(shell, group, event, nowMs)
    return text
end

function NL.recentHeat(shell, actor, nowMs)
    local b = NL.numbers.barks
    local alertness = ProjectALife.Alertness
    if alertness ~= nil and type(alertness.holdsHeard) == "function" and type(actor.uid) == "string"
            and alertness.holdsHeard(actor.uid, nowMs) then return true end
    if type(shell.hasModData) ~= "function" or shell:hasModData() ~= true then return false end
    local data = shell:getModData()
    if type(data) ~= "table" then return false end
    local hit = tonumber(data.ProjectALifeLastHitAtMs)
    if hit ~= nil and nowMs >= hit and nowMs - hit < b.hitMs then return true end
    local shot = tonumber(data.ProjectALifeLastShotAtMs)
    return shot ~= nil and nowMs >= shot and nowMs - shot < b.hitMs
end

function NL.afterSight(actor, shell, refusal)
    if type(refusal) ~= "table" or not NL.on("nightlight_barks") then return end
    local reason = refusal.reason
    if reason ~= "night_awareness" and reason ~= "not_noticed" then return end
    local nowMs = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if NL.factorNow(nowMs) < 0.6 then return end
    if not NL.recentHeat(shell, actor, nowMs) then return end
    NL.say(actor, shell, "NIGHT_CANT_SEE", nowMs)
end

function NL.litSpotted(actor, shell, carrying, nowMs)
    if carrying == nil or not NL.on("nightlight_barks") then return end
    nowMs = tonumber(nowMs) or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if NL.factorNow(nowMs) < 0.6 then return end
    if type(actor) == "table" then NL.noteLitSeen(actor.uid, nowMs) end
    NL.say(actor, shell, "NIGHT_LIGHT_SPOTTED", nowMs)
end

return NL
