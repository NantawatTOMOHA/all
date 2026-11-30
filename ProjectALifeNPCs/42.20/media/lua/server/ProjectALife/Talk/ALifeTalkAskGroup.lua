require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeDialogueGuard"
require "ProjectALife/Talk/ALifeTalkQuestions"

ProjectALife = ProjectALife or {}

local AskGroup = {
    option = "dialogue_ask_group",
    cooldownMs = 240000,
    cap = 64,
    asked = {},
    count = 0,
    metrics = { allowed = 0, blocked = 0, contact = 0, cooldown = 0 },
}
ProjectALife.TalkAskGroup = AskGroup

function AskGroup.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(AskGroup.option) == true
end

function AskGroup.reset()
    AskGroup.asked, AskGroup.count = {}, 0
    AskGroup.metrics = { allowed = 0, blocked = 0, contact = 0, cooldown = 0 }
end

function AskGroup.groupOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory ~= nil and memory.groupId ~= nil then return "g:" .. tostring(memory.groupId) end
    local governor = ProjectALife.AskGovernor
    if governor ~= nil and type(governor.groupKey) == "function" and type(record) == "table" and record.uid ~= nil then
        local key = governor.groupKey(record.uid)
        if key ~= nil then return "k:" .. tostring(key) end
    end
    return "u:" .. tostring(type(record) == "table" and record.uid or "?")
end

function AskGroup.keyFor(record, player)
    local playerKey = ProjectALife.Speech.playerKey(player)
    return AskGroup.groupOf(record) .. "|" .. tostring(playerKey)
end

function AskGroup.contact(record, shell, now)
    local guard = ProjectALife.DialogueGuard
    if guard.hotGroup(record) then return true end
    local data = guard.dataOf(shell)
    return guard.hotData(data, now)
end

function AskGroup.allow(record, shell, player, state, now)
    if not AskGroup.on() then return true end
    if AskGroup.contact(record, shell, now) then
        AskGroup.metrics.contact = AskGroup.metrics.contact + 1
        AskGroup.metrics.blocked = AskGroup.metrics.blocked + 1
        return false
    end
    local entry = AskGroup.asked[AskGroup.keyFor(record, player)]
    if entry == nil or now - entry.at >= AskGroup.cooldownMs then return true end
    local session = type(state) == "table" and state.npcQuestionSession or nil
    if entry.uid == record.uid and entry.session == session and entry.n < 2 then return true end
    AskGroup.metrics.cooldown = AskGroup.metrics.cooldown + 1
    AskGroup.metrics.blocked = AskGroup.metrics.blocked + 1
    return false
end

function AskGroup.note(record, player, state, now)
    local key = AskGroup.keyFor(record, player)
    local session = type(state) == "table" and state.npcQuestionSession or nil
    local entry = AskGroup.asked[key]
    if entry == nil or now - entry.at >= AskGroup.cooldownMs or entry.uid ~= record.uid or entry.session ~= session then
        if entry == nil then AskGroup.count = AskGroup.count + 1 end
        entry = { at = now, uid = record.uid, session = session, n = 0 }
        AskGroup.asked[key] = entry
    end
    entry.n = entry.n + 1
    if AskGroup.count > AskGroup.cap then
        local fresh, kept = {}, 0
        for name, value in pairs(AskGroup.asked) do
            if now - value.at < AskGroup.cooldownMs then fresh[name] = value; kept = kept + 1 end
        end
        AskGroup.asked, AskGroup.count = fresh, kept
        while AskGroup.count > AskGroup.cap do
            local oldest, oldestAt = nil, nil
            for name, value in pairs(AskGroup.asked) do
                if oldestAt == nil or value.at < oldestAt then oldest, oldestAt = name, value.at end
            end
            if oldest == nil then break end
            AskGroup.asked[oldest] = nil
            AskGroup.count = AskGroup.count - 1
        end
    end
    AskGroup.metrics.allowed = AskGroup.metrics.allowed + 1
end

local Questions = ProjectALife.TalkQuestions
if Questions ~= nil and type(Questions.start) == "function" and Questions.askGroupWrapped ~= true then
    local previousStart = Questions.start
    Questions.askGroupWrapped = true
    function Questions.start(record, shell, player, state, context, now)
        if not AskGroup.allow(record, shell, player, state, now) then return nil end
        local said = previousStart(record, shell, player, state, context, now)
        if said ~= nil and AskGroup.on() then AskGroup.note(record, player, state, now) end
        return said
    end
end

return AskGroup
