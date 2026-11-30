require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalkRowLines"
require "ProjectALife/Talk/ALifeTalk"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local FT = ProjectALife.FactionTalk
local Data = ProjectALife.FactionTalkData
local FS = ProjectALife.FactionTalkServer
local Talk = ProjectALife.Talk

local HS = { metrics = { handled = 0, refused = 0, cooled = 0, remembered = 0, states = 0, silent = 0 } }
ProjectALife.TalkRowHookServer = HS

HS.keepMax = 24

function HS.score(player)
    local personal = ProjectALife.PersonalRep
    if personal == nil or type(personal.score) ~= "function" then return 0 end
    local ok, value = pcall(personal.score, player)
    if ok and tonumber(value) ~= nil then return tonumber(value) end
    return 0
end

function HS.ctx(record, shell, player, context)
    local ctx = FS.ctx(record, player, FT.info(record), context)
    ctx.record, ctx.shell, ctx.player, ctx.speech = record, shell, player, context
    ctx.score = HS.score(player)
    ctx.tier = Hook.tier(ctx.score)
    ctx.hours = FS.hours()
    ctx.facts = {}
    return ctx
end

function HS.say(ctx, key, vars)
    local group = ctx.group
    if ctx.tier == "low" then
        local harsh = FS.say(ctx.record, ctx.shell, ctx.player, key .. ".low", vars, ctx.speech, group)
        if harsh ~= nil then return harsh end
    end
    return FS.say(ctx.record, ctx.shell, ctx.player, key, vars, ctx.speech, group)
end

function HS.bookOf(record, player)
    local key = ProjectALife.Speech.playerKey(player)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local book = memory ~= nil and type(memory.ftHook) == "table" and memory.ftHook or nil
    return book ~= nil and key ~= nil and type(book[key]) == "table" and book[key] or nil
end

function HS.cooling(record, player, def)
    local row = HS.bookOf(record, player)
    if row == nil then return false end
    local at = tonumber(row[Hook.memoryKey(def)])
    local window = tonumber(def.cooldownHours) or Data.limits.askedHours
    return at ~= nil and FS.hours() - at < window
end

function HS.askedSet(record, player)
    local set = {}
    for _, def in ipairs(Hook.order) do
        if HS.cooling(record, player, def) then set[def.id] = true end
    end
    return set
end

function HS.remember(record, player, def)
    local key = ProjectALife.Speech.playerKey(player)
    if key == nil then return false end
    local hours = FS.hours()
    local memoryKey = Hook.memoryKey(def)
    local written = FS.write(record.uid, function(memory)
        local book = type(memory.ftHook) == "table" and memory.ftHook or {}
        memory.ftHook = book
        local row = type(book[key]) == "table" and book[key] or {}
        book[key] = row
        row[memoryKey] = hours
        local count = 0
        for _ in pairs(row) do count = count + 1 end
        if count > HS.keepMax then
            for id, at in pairs(row) do
                if hours - (tonumber(at) or 0) >= 48 then row[id] = nil end
            end
        end
    end)
    if (tonumber(def.cooldownHours) or 1) > 0 then
        for _, id in ipairs(Hook.siblings(def)) do FS.note(record, player, id) end
    end
    if written then HS.metrics.remembered = HS.metrics.remembered + 1 end
    return written
end

function HS.handlerFor(def)
    return function(record, shell, player, context, now)
        if not Hook.enabled(def) then return nil end
        local ctx = HS.ctx(record, shell, player, context)
        ctx.now = now
        if HS.cooling(record, player, def) then
            HS.metrics.cooled = HS.metrics.cooled + 1
            return HS.say(ctx, "T2_GATE.again"), "answered"
        end
        local ok, why = Hook.evaluate(def, ctx)
        if not ok then
            HS.metrics.refused = HS.metrics.refused + 1
            Hook.metrics.refused = Hook.metrics.refused + 1
            if why == "need" then return HS.say(ctx, "T2_GATE.cold"), "refused" end
            if why == "gate" or why == nil or why == "off" or why == "stance" or why == "pro" or why == "group" then return nil end
            return HS.say(ctx, "T2_GATE.gone"), "answered"
        end
        if type(def.handler) ~= "function" then return nil end
        local text, reason = def.handler(def, record, shell, player, ctx, now)
        if text == nil then
            HS.metrics.silent = HS.metrics.silent + 1
            return nil
        end
        HS.metrics.handled = HS.metrics.handled + 1
        HS.remember(record, player, def)
        return text, reason or "answered"
    end
end

function HS.install(def)
    Talk.choiceHandlers[def.id] = HS.handlerFor(def)
end

Hook.onRegister(HS.install)

function HS.stateFor(record, shell, player)
    local stance = Talk.stance ~= nil and Talk.stance(record, player) or nil
    local ctx = HS.ctx(record, shell, player, { stance = stance })
    ctx.stance = stance
    HS.metrics.states = HS.metrics.states + 1
    local open, focus = Hook.open(ctx, HS.askedSet(record, player), Hook.limits.openMax)
    if focus == true then return { open = open, slots = #open, tier = ctx.tier, focus = true } end
    return { open = open, slots = Hook.slots(ctx.score), tier = ctx.tier, locked = HS.lockedFor(ctx, open) }
end

HS.lockShown = { rep = true, full = true, hostile = true }

function HS.lockedFor(ctx, open)
    local def = Hook.rows.CMP_COME
    if def == nil or not Hook.enabled(def) then return nil end
    for _, id in ipairs(open or {}) do if id == "CMP_COME" then return nil end end
    local reason = nil
    if ctx.stance == "hostile" then reason = "hostile" else
        local _, why = Hook.evaluate(def, ctx)
        reason = why
    end
    if HS.lockShown[tostring(reason)] ~= true then return nil end
    local out = { CMP_COME = { reason = reason } }
    local C = ProjectALife.Companions
    if reason == "full" and C ~= nil then
        local key = C.playerKey(ctx.player)
        out.CMP_COME.have = key ~= nil and #C.roster(key) or nil
        out.CMP_COME.max = C.rules().maxPerPlayer
    end
    return out
end

local previousState = FS.stateFor
function FS.stateFor(uid, player)
    local state = previousState(uid, player)
    if state == nil or not Hook.on() then return state end
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and type(registry.read) == "function" and registry.read(uid) or nil
    local shell = type(Talk.shellFor) == "function" and Talk.shellFor(uid) or nil
    if type(record) ~= "table" or shell == nil then return state end
    state.hook = HS.stateFor(record, shell, player)
    return state
end

return HS
