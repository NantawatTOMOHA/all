require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeTalkIntents"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Missions/ALifeTaskRules"

ProjectALife = ProjectALife or {}

local Hook = { rows = {}, order = {}, listeners = {}, providers = {},
    metrics = { registered = 0, evaluated = 0, opened = 0, refused = 0, merged = 0 } }
ProjectALife.TalkRowHook = Hook

local FT = ProjectALife.FactionTalk
local Data = ProjectALife.FactionTalkData

Hook.limits = { visible = Data.limits.visible, hookMax = 3, ordersMax = 2, openMax = 8 }

function Hook.never()
    return false
end

function Hook.on()
    return FT.enabled("talk2_hook")
end

function Hook.enabled(def)
    if not Hook.on() then return false end
    if type(def) == "table" and def.experiment ~= nil and not FT.enabled(def.experiment) then return false end
    return true
end

function Hook.sort()
    Hook.order = {}
    for _, def in pairs(Hook.rows) do Hook.order[#Hook.order + 1] = def end
    table.sort(Hook.order, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.id < b.id
    end)
end

function Hook.register(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then return false, "bad_id" end
    if type(def.text) ~= "string" or def.text == "" or type(def.impact) ~= "string" or def.impact == "" then return false, "bad_text" end
    local tab = def.tab or "Personal"
    if tab ~= "Personal" and tab ~= "Orders" then return false, "bad_tab" end
    def.tab = tab
    def.priority = tonumber(def.priority) or 50
    local tone = def.tone
    local added = ProjectALife.TalkIntents.addChoice({ id = def.id, text = def.text, words = string.lower(def.text), topic = tab,
        show = Hook.never, tone = tone, f2 = true, hook = true })
    if not added then return false, "intent_refused" end
    Hook.rows[def.id] = def
    FT.byId[def.id] = def
    Hook.metrics.registered = Hook.metrics.registered + 1
    Hook.sort()
    for _, listener in ipairs(Hook.listeners) do listener(def) end
    return true
end

function Hook.onRegister(listener)
    Hook.listeners[#Hook.listeners + 1] = listener
    for _, def in ipairs(Hook.order) do listener(def) end
end

function Hook.provider(name, fn)
    Hook.providers[name] = fn
end

function Hook.facts(ctx, name)
    if type(ctx) ~= "table" then return nil end
    ctx.facts = ctx.facts or {}
    local cached = ctx.facts[name]
    if cached == nil then
        local provider = Hook.providers[name]
        cached = type(provider) == "function" and provider(ctx) or false
        ctx.facts[name] = cached
    end
    if cached == false then return nil end
    return cached
end

function Hook.memoryKey(def)
    return def.group or def.id
end

function Hook.siblings(def)
    local out = {}
    local key = Hook.memoryKey(def)
    for _, row in ipairs(Hook.order) do
        if Hook.memoryKey(row) == key then out[#out + 1] = row.id end
    end
    if #out == 0 then out[1] = def.id end
    return out
end

function Hook.evaluate(def, ctx)
    Hook.metrics.evaluated = Hook.metrics.evaluated + 1
    if not Hook.enabled(def) then return false, "off" end
    local ok, why = FT.gate(def, ctx)
    if not ok then return false, why end
    if not FT.crewAllows(def, ctx.record, ctx.player, ctx.party == true) then return false, "not_crew" end
    if def.need ~= nil and not FT.needMet(def.need, ctx) then return false, "need" end
    if type(def.gate) == "function" then
        local good, reason = def.gate(ctx, def)
        if good ~= true then return false, reason or "gate" end
    end
    return true, nil
end

function Hook.open(ctx, asked, limit)
    local out = {}
    if not Hook.on() then return out end
    asked = asked or {}
    limit = limit or Hook.limits.openMax
    for _, def in ipairs(Hook.order) do
        if #out >= limit then break end
        if asked[def.id] ~= true and Hook.evaluate(def, ctx) then out[#out + 1] = def.id end
    end
    local answers = Hook.answersOnly(out)
    if answers ~= nil then
        Hook.metrics.focused = (Hook.metrics.focused or 0) + 1
        Hook.metrics.opened = Hook.metrics.opened + #answers
        return answers, true
    end
    Hook.metrics.opened = Hook.metrics.opened + #out
    return out, false
end

function Hook.answersOnly(ids)
    local E = ProjectALife.Experiments
    if E == nil or type(E.enabled) ~= "function" or E.enabled("dialogue5_lines") ~= true then return nil end
    local answers = nil
    for _, id in ipairs(ids) do
        local def = Hook.rows[id]
        if def ~= nil and def.answers ~= nil then
            answers = answers or {}
            answers[#answers + 1] = id
        end
    end
    return answers
end

function Hook.share(score)
    local rules = ProjectALife.TaskRules
    if rules == nil or type(rules.chance) ~= "function" then return 0.20 end
    return rules.chance(score)
end

function Hook.slots(score)
    local share = Hook.share(score)
    if share < 0.10 then return 1 end
    if share < 0.25 then return 2 end
    return Hook.limits.hookMax
end

function Hook.tier(score)
    local share = Hook.share(score)
    if share < 0.10 then return "low" end
    if share < 0.25 then return "mid" end
    return "high"
end

function Hook.merge(base, extra, slots, limit)
    limit = limit or Hook.limits.visible
    local out, seen = {}, {}
    for _, row in ipairs(extra) do
        if #out >= slots or #out >= limit then break end
        if not seen[row.id] then
            out[#out + 1] = row
            seen[row.id] = true
        end
    end
    local hints = {}
    for _, row in ipairs(base) do
        if not seen[row.id] then
            if row.locked == true then hints[#hints + 1] = row
            elseif #out < limit then out[#out + 1] = row; seen[row.id] = true end
        end
    end
    for _, row in ipairs(hints) do
        if #out < limit then out[#out + 1] = row end
    end
    Hook.metrics.merged = Hook.metrics.merged + 1
    return out
end

return Hook
