require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkLines"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeTalk6Lines"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local FT = ProjectALife.FactionTalk
local Lines = ProjectALife.FactionTalkLines

local T6 = { metrics = { picked = 0, rows = 0, followed = 0, remembered = 0, filtered = 0 } }
ProjectALife.Talk6 = T6

T6.numbers = {
    openChance = 55,
    usedMax = 96,
    followWindowMs = 240000,
    followCooldownHours = 6,
    askCooldownHours = 6,
    townNearTiles = 900,
    seenPerNpc = 14,
    seenPlayers = 4,
    poolMinLines = 3,
    doneMax = 96,
    askRepLevel = 0,
}

T6.order = { "party", "repLow", "hurt", "gun", "kills", "night", "repHigh", "melee", "indoors" }

T6.rows = {
    { id = "T6_JOB", text = "What do you do around here?", impact = "They tell you what keeps them busy", priority = 50, parent = true },
    { id = "T6_TRADE", text = "Got anything to trade?", impact = "They say what they have or want", priority = 51, parent = true },
    { id = "T6_AROUND", text = "Who else is around here?", impact = "They tell you who lives nearby", priority = 52, parent = true },
    { id = "T6_FU_HOME_WAY", text = "How do I find the place?", impact = "They describe the way there", priority = 6, after = "ASK_HOME", data = "home" },
    { id = "T6_FU_HOME_VISIT", text = "Mind if I stop by sometime?", impact = "They say if you are welcome", risk = "Needs their trust",
        priority = 7, after = "ASK_HOME", need = { kind = "rep", min = 2 } },
    { id = "T6_FU_DANGER_WHERE", text = "Where exactly?", impact = "Marks a real crew den on your map", risk = "They only tell people they know",
        priority = 6, after = "ASK_DANGER", need = { kind = "rep", min = 1 } },
    { id = "T6_FU_DANGER_WHO", text = "Who's behind it?", impact = "They name a real crew if one is moving", risk = "Needs their trust",
        priority = 7, after = "ASK_DANGER", need = { kind = "rep", min = 2 } },
    { id = "T6_FU_JOB_HELP", text = "Anything I can help with?", impact = "They say what they need", priority = 6, after = "T6_JOB" },
    { id = "T6_FU_JOB_WHY", text = "How did you end up here?", impact = "Small talk, they relax a little", priority = 7, after = "T6_JOB" },
    { id = "T6_FU_TRADE_NEED", text = "What do you need most?", impact = "They say what they would swap for", priority = 6, after = "T6_TRADE" },
    { id = "T6_FU_TRADE_WHO", text = "Who else trades around here?", impact = "They point you to other traders", priority = 7, after = "T6_TRADE" },
    { id = "T6_FU_AROUND_FRIEND", text = "Anyone friendly I can trust?", impact = "They tell you who to look for", priority = 6, after = "T6_AROUND" },
    { id = "T6_FU_AROUND_AVOID", text = "Anyone I should avoid?", impact = "They warn you about the wrong kind of company", priority = 7, after = "T6_AROUND" },
}

T6.done = {}
T6.doneCount = 0
T6.adapters = {}

function T6.nowMs()
    if type(T6.adapters.nowMs) == "function" then return T6.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function T6.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    if experiments.enabled("talk6") ~= true then return false end
    return name == nil or experiments.enabled(name) == true
end

function T6.keyOf(playerKey, uid)
    return tostring(playerKey) .. "|" .. tostring(uid)
end

function T6.mark(playerKey, uid, id, nowMs)
    if playerKey == nil or uid == nil or id == nil then return false end
    if T6.doneCount >= T6.numbers.doneMax then T6.done, T6.doneCount = {}, 0 end
    local key = T6.keyOf(playerKey, uid)
    local row = T6.done[key]
    if row == nil then
        row = {}
        T6.done[key] = row
        T6.doneCount = T6.doneCount + 1
    end
    row[id] = nowMs
    return true
end

function T6.recent(playerKey, uid, id, nowMs)
    local row = T6.done[T6.keyOf(playerKey, uid)]
    local at = row ~= nil and row[id] or nil
    if at == nil then return false end
    return nowMs - at <= T6.numbers.followWindowMs
end

function T6.pickFact(facts, used)
    if type(facts) ~= "table" then return nil end
    used = used or {}
    for _, id in ipairs(T6.order) do
        if facts[id] == true and used[id] ~= true then return id end
    end
    return nil
end

function T6.openKey(fact)
    return "T6_OPEN." .. tostring(fact)
end

function T6.hash(text)
    return FT.hash(text)
end

function T6.seenHas(list, text)
    if type(list) ~= "table" then return false end
    local value = T6.hash(text)
    for index = 1, #list do
        if list[index] == value then return true end
    end
    return false
end

function T6.seenPush(list, text)
    local value = T6.hash(text)
    for index = #list, 1, -1 do
        if list[index] == value then table.remove(list, index) end
    end
    list[#list + 1] = value
    while #list > T6.numbers.seenPerNpc do table.remove(list, 1) end
    return list
end

function T6.townLabel(x, y)
    local regions = ProjectALife.TownRegions
    if regions == nil or type(regions.distanceToTown) ~= "function" or x == nil or y == nil then return nil end
    local distance, town = regions.distanceToTown({ x = x, y = y })
    if town == nil or distance == nil or distance > T6.numbers.townNearTiles then return nil end
    return town.label
end

function T6.afterGate(row)
    return function(ctx, def)
        if ctx.record == nil or ctx.player == nil then return false, "gate" end
        local key = ProjectALife.Speech.playerKey(ctx.player)
        local now = T6.nowMs()
        if not T6.recent(key, ctx.record.uid, row.after, now) then return false, "gate" end
        return true
    end
end

function T6.rowGate(row)
    local after = row.after ~= nil and T6.afterGate(row) or nil
    return function(ctx, def)
        if not T6.on() then return false, "off" end
        if after ~= nil then return after(ctx, def) end
        return true
    end
end

function T6.merge()
    for key, set in pairs(ProjectALife.Talk6Lines.sets) do Lines.sets[key] = set end
end

function T6.register()
    for _, row in ipairs(T6.rows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = row.priority,
            experiment = row.parent and "talk6_asks" or "talk6_follow", need = row.need,
            cooldownHours = row.parent and T6.numbers.askCooldownHours or T6.numbers.followCooldownHours,
            stances = { friendly = true, neutral = true } }
        def.gate = T6.rowGate(row)
        if Hook.register(def) then T6.metrics.rows = T6.metrics.rows + 1 end
    end
end

T6.merge()
T6.register()

return T6
