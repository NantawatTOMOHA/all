-- Lines that remember: NPCs bring up real things you did to their people.
-- A-Life's talk builds facts (Talk.observations) and placeholder values
-- (Talk.varsFor), and picks lines from pools per intent gated by stance and
-- `fact=`. We add at most one fact per conversation - the most telling of what
-- this NPC's faction (or group) knows about you - plus {place} and {when}, and
-- our own weighted lines to the greeting pools. Only reported deeds count (see
-- Standing: witnesses), and each memory line plays at most once a game day per NPC.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Standing"
local J = ProjectALifeJimmy
local S = J.StandingService

local M = { weight = 15, repeatHours = 24, said = {}, ours = {}, metrics = { facts = 0, spoken = 0 },
    -- What a faction remembers, most telling first: fact, event kinds, how long (game hours).
    memories = {
        { fact = "jimmy_group_grateful", group = 20 },
        { fact = "jimmy_group_wronged", group = -30 },
        { fact = "jimmy_killed_ours", kinds = { kill = true, ["kill (accident)"] = true, ["kill (doubt)"] = true }, hours = 24 * 14 },
        { fact = "jimmy_hurt_ours", kinds = { attack = true }, hours = 24 * 3 },
        { fact = "jimmy_gave", kinds = { gift = true }, hours = 24 * 7 },
        { fact = "jimmy_helped", kinds = { helped = true }, hours = 24 * 3 },
        { fact = "jimmy_clumsy", kinds = { ["attack (accident)"] = true, ["attack (doubt)"] = true }, hours = 24 },
    },
}
J.Memories = M

-- Lines per fact (greeting pools). st = the stances they fit.
-- Lines per fact (greeting pools): st = the stances they fit; key = the Translate/EN lines
-- (IGUI_ALJ_Memory_*_1..n, read when the pools are built). {place} and {when} are A-Life's
-- placeholders: translations keep them as they are.
M.lines = {
    jimmy_group_grateful = { st = "friendly,neutral,careful", key = "IGUI_ALJ_Memory_GroupGrateful" },
    jimmy_group_wronged = { st = "neutral,careful,hostile", key = "IGUI_ALJ_Memory_GroupWronged" },
    jimmy_killed_ours = { st = "friendly,neutral,careful,hostile", key = "IGUI_ALJ_Memory_KilledOurs" },
    jimmy_hurt_ours = { st = "friendly,neutral,careful,hostile", key = "IGUI_ALJ_Memory_HurtOurs" },
    jimmy_gave = { st = "friendly,neutral,careful", key = "IGUI_ALJ_Memory_Gave" },
    jimmy_helped = { st = "friendly,neutral,careful", key = "IGUI_ALJ_Memory_Helped" },
    jimmy_clumsy = { st = "friendly,neutral,careful", key = "IGUI_ALJ_Memory_Clumsy" },
}
M.intents = { "GREETING", "NPC_OPEN" }

local function enabled() return J.enabled("memory_lines") end

local function when(hours)
    local ago = J.worldHours() - (tonumber(hours) or 0)
    if ago < 12 then return J.t("IGUI_ALJ_Memory_Today") elseif ago < 36 then return J.t("IGUI_ALJ_Memory_Yesterday")
    elseif ago < 24 * 5 then return J.t("IGUI_ALJ_Memory_FewDays") else return J.t("IGUI_ALJ_Memory_WhileBack") end
end

-- The one memory this NPC brings up with this player, or nil. Returns fact, vars.
function M.factFor(record, player)
    local key = J.playerKey(player)
    if key == nil or type(record) ~= "table" or record.factionId == nil then return nil end
    local memory = type(record.memory) == "table" and record.memory or {}
    local groupId = memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
    local groupPoints = groupId and S.groupPoints(key, groupId) or 0
    local events = S.events(key, record.factionId)
    local now = J.worldHours()
    for _, row in ipairs(M.memories) do
        local said = M.said[key .. ":" .. tostring(record.uid) .. ":" .. row.fact]
        if said == nil or now - said >= M.repeatHours then
            if row.group ~= nil then
                if (row.group > 0 and groupPoints >= row.group) or (row.group < 0 and groupPoints <= row.group) then
                    return row.fact, {}
                end
            else
                for i = #events, 1, -1 do
                    local e = events[i]
                    if row.kinds[e.kind] and now - (tonumber(e.hours) or -math.huge) <= row.hours then
                        return row.fact, { place = e.place or J.t("IGUI_ALJ_Memory_Here"), when = when(e.hours) }
                    end
                end
            end
        end
    end
    return nil
end

-- Add our lines to A-Life's greeting pools (once, after its data is loaded).
function M.addLines()
    local data = ProjectALife and ProjectALife.DialogueData
    if data == nil or M.added then return false end
    if type(data.load) == "function" then pcall(data.load) end
    data.replies = type(data.replies) == "table" and data.replies or {}
    for fact, spec in pairs(M.lines) do
        local gate = "fact=" .. fact .. "|st=" .. spec.st
        local parsed = type(data.parseGate) == "function" and data.parseGate(gate) or { fact = fact }
        for _, text in ipairs(J.lines(spec.key)) do
            M.ours[text] = fact
            for _, intent in ipairs(M.intents) do
                data.replies[intent] = type(data.replies[intent]) == "table" and data.replies[intent] or {}
                table.insert(data.replies[intent], { t = text, g = parsed, w = M.weight })
            end
        end
    end
    M.added = true
    return true
end

J.feature{
    id = "memory_lines", option = "Memories_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { memory_lines = delta("memory_lines", M.metrics.spoken) }
    end,
    install = function()
        M.addLines()
        J.wrap("memory_lines", "ProjectALife.Talk", "observations", function(original)
            return function(record, shell, player, now, ...)
                local facts = original(record, shell, player, now, ...)
                if enabled() then
                    local ok, fact = pcall(M.factFor, record, player)
                    if ok and fact ~= nil then
                        facts = type(facts) == "table" and facts or {}
                        facts[fact] = true
                        M.metrics.facts = M.metrics.facts + 1
                    end
                end
                return facts
            end
        end)
        J.wrap("memory_lines", "ProjectALife.Talk", "varsFor", function(original)
            return function(intent, record, shell, player, text, ...)
                local vars = original(intent, record, shell, player, text, ...)
                if enabled() then
                    local ok, fact, extra = pcall(M.factFor, record, player)
                    if ok and fact ~= nil and type(extra) == "table" then
                        vars = type(vars) == "table" and vars or {}
                        for k, v in pairs(extra) do if vars[k] == nil then vars[k] = v end end
                    end
                end
                return vars
            end
        end)
        -- Once one of our lines is actually said, don't repeat that memory for a day.
        J.wrap("memory_lines", "ProjectALife.Speech", "remember", function(original)
            return function(uid, playerKey, text, ...)
                local fact = M.ours[text]
                if fact ~= nil and playerKey ~= nil then
                    M.said[tostring(playerKey) .. ":" .. tostring(uid) .. ":" .. fact] = J.worldHours()
                    M.metrics.spoken = M.metrics.spoken + 1
                end
                return original(uid, playerKey, text, ...)
            end
        end)
    end,
}

return M
