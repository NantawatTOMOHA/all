require "ProjectALife/Talk/ALifeTalk6"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalk3ReactServer"
require "ProjectALife/Talk/ALifeTalk4AskServer"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"
require "ProjectALife/Talk/ALifeTalkOrders"

ProjectALife = ProjectALife or {}

local T6 = ProjectALife.Talk6
local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FT = ProjectALife.FactionTalk
local FS = ProjectALife.FactionTalkServer
local RS = ProjectALife.Talk3ReactServer
local S4 = ProjectALife.Talk4AskServer
local Talk = ProjectALife.Talk
local Orders = ProjectALife.TalkOrders

local S6 = { used = {}, usedCount = 0, seen = {}, seenCount = 0, handlers = {},
    metrics = { opened = 0, skipped = 0, follows = 0, marks = 0, filtered = 0, remembered = 0, resets = 0, silent = 0 } }
ProjectALife.Talk6Server = S6

function S6.playerKey(player)
    return ProjectALife.Speech.playerKey(player)
end

function S6.usedFor(playerKey, uid)
    local key = T6.keyOf(playerKey, uid)
    local set = S6.used[key]
    if set == nil then
        if S6.usedCount >= T6.numbers.usedMax then S6.used, S6.usedCount = {}, 0 end
        set = {}
        S6.used[key] = set
        S6.usedCount = S6.usedCount + 1
    end
    return set
end

function S6.facts(record, player)
    local facts = S4.read(record, player)
    local party = ProjectALife.Party
    facts.party = party ~= nil and type(party.friendly) == "function" and party.friendly(record, player) == true
    local tier = Hook.tier(HS.score(player))
    facts.repLow = tier == "low"
    facts.repHigh = tier == "high"
    return facts
end

function S6.groupOf(record)
    return FT.info(record).group
end

S6.previousGreet = Orders.greet

function Orders.greet(record, shell, player, context, now)
    if T6.on("talk6_open") and type(record) == "table" and type(context) == "table" and context.stance ~= "hostile" then
        local key = S6.playerKey(player)
        local used = S6.usedFor(key, record.uid)
        local fact = T6.pickFact(S6.facts(record, player), used)
        if fact ~= nil and FT.roll(T6.numbers.openChance, "talk6open") then
            local text = FS.say(record, shell, player, T6.openKey(fact), nil, context, S6.groupOf(record))
            if text ~= nil then
                used[fact] = true
                S6.metrics.opened = S6.metrics.opened + 1
                T6.metrics.picked = T6.metrics.picked + 1
                return text
            end
        end
        S6.metrics.skipped = S6.metrics.skipped + 1
    end
    return S6.previousGreet(record, shell, player, context, now)
end

S6.previousChoose = Talk.choose
S6.current = nil

function Talk.choose(player, args)
    if type(args) ~= "table" then return S6.previousChoose(player, args) end
    S6.current = { uid = tostring(args.uid or ""), choice = tostring(args.choice or ""), key = S6.playerKey(player) }
    local ok, reason = S6.previousChoose(player, args)
    S6.current = nil
    return ok, reason
end

S6.previousReply = Talk.choiceReply

function Talk.choiceReply(player, payload)
    local current = S6.current
    if current ~= nil and type(payload) == "table" and payload.ok == true and tostring(payload.uid) == current.uid then
        if T6.mark(current.key, current.uid, current.choice, T6.nowMs()) then S6.metrics.marks = S6.metrics.marks + 1 end
    end
    return S6.previousReply(player, payload)
end

S6.previousRecordsFor = FT.recordsFor

function FT.recordsFor(key, group)
    local records = S6.previousRecordsFor(key, group)
    if records == nil then return nil end
    records.t6 = true
    if #records < T6.numbers.poolMinLines and string.sub(key, 1, 3) == "T6_" and T6.on("talk6_memory") then
        local set = ProjectALife.FactionTalkLines.sets[key]
        local any = type(set) == "table" and set[group] ~= nil and set.any or nil
        if type(any) == "table" then
            for index = 1, #any do records[#records + 1] = { t = any[index], w = 1 } end
        end
    end
    return records
end

S6.previousSpeak = Talk.speak

function Talk.speak(record, shell, player, records, context, vars, allowShortRepeat)
    if type(records) ~= "table" or type(record) ~= "table" or records.t6 ~= true or #records < 2 or not T6.on("talk6_memory") then
        return S6.previousSpeak(record, shell, player, records, context, vars, allowShortRepeat)
    end
    local key = T6.keyOf(S6.playerKey(player), record.uid)
    local book = S6.seen[key]
    local use = records
    if book ~= nil and #book > 0 then
        local fresh = {}
        for index = 1, #records do
            if not T6.seenHas(book, records[index].t) then fresh[#fresh + 1] = records[index] end
        end
        if #fresh > 0 and #fresh < #records then
            use = fresh
            S6.metrics.filtered = S6.metrics.filtered + 1
        elseif #fresh == 0 then
            book = {}
            S6.seen[key] = book
            S6.metrics.resets = S6.metrics.resets + 1
        end
    end
    local text, chosen = S6.previousSpeak(record, shell, player, use, context, vars, allowShortRepeat)
    if text ~= nil and type(chosen) == "table" and type(chosen.t) == "string" and chosen.beats == nil then
        if S6.seen[key] == nil then
            if S6.seenCount >= T6.numbers.doneMax * 4 then S6.seen, S6.seenCount = {}, 0 end
            S6.seen[key] = {}
            S6.seenCount = S6.seenCount + 1
        end
        T6.seenPush(S6.seen[key], chosen.t)
        S6.metrics.remembered = S6.metrics.remembered + 1
    end
    return text, chosen
end

function S6.say(ctx, key, vars, fallback)
    local text = HS.say(ctx, key, vars)
    if text == nil and fallback ~= nil then text = HS.say(ctx, fallback, vars) end
    return text
end

function S6.shellPosition(shell)
    if shell == nil or type(shell.getX) ~= "function" or type(shell.getY) ~= "function" then return nil, nil end
    return shell:getX(), shell:getY()
end

function S6.stocked(shell)
    if shell == nil or type(shell.getInventory) ~= "function" then return true end
    local inventory = shell:getInventory()
    if inventory == nil or type(inventory.getItems) ~= "function" then return true end
    local items = inventory:getItems()
    if items == nil or type(items.size) ~= "function" then return true end
    return items:size() > 0
end

function S6.homeOf(record, player)
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.homeOf) ~= "function" or type(havens.whereText) ~= "function" then return nil end
    local home = havens.homeOf(record)
    if home == nil then return nil end
    return havens.whereText(player, home)
end

function S6.profession(ctx)
    return tostring(ctx.profession or "survivor")
end

S6.handlers.T6_JOB = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_JOB." .. S6.profession(ctx), nil, "T6_JOB.survivor"), "answered"
end

S6.handlers.T6_TRADE = function(def, record, shell, player, ctx)
    local group = ctx.group
    local level = RS.levelOf(record, player)
    if level < 1 and group ~= "out" and group ~= "raid" then return S6.say(ctx, "T6_TRADE.cold"), "answered" end
    if not S6.stocked(shell) then return S6.say(ctx, "T6_TRADE.none"), "answered" end
    return S6.say(ctx, "T6_TRADE.have"), "answered"
end

S6.handlers.T6_AROUND = function(def, record, shell, player, ctx)
    local x, y = S6.shellPosition(shell)
    local town = T6.townLabel(x, y)
    if town ~= nil then return S6.say(ctx, "T6_AROUND.town", { town = town }, "T6_AROUND.plain"), "answered" end
    return S6.say(ctx, "T6_AROUND.plain"), "answered"
end

S6.handlers.T6_FU_HOME_WAY = function(def, record, shell, player, ctx)
    local where = S6.homeOf(record, player)
    if where == nil then return nil end
    return S6.say(ctx, "T6_FU.home_way", { where = where }), "answered"
end

S6.handlers.T6_FU_HOME_VISIT = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_FU.home_visit.ok"), "answered"
end

S6.handlers.T6_FU_DANGER_WHERE = function(def, record, shell, player, ctx)
    local den = FS.den(player)
    if den == nil then return S6.say(ctx, "T6_FU.danger_where.none"), "answered" end
    return S6.say(ctx, "T6_FU.danger_where.hit", { where = tostring(den.where or "a house out past the county road") }), "answered"
end

S6.handlers.T6_FU_DANGER_WHO = function(def, record, shell, player, ctx)
    local factionId = FS.raidFact(player)
    if factionId == nil then return S6.say(ctx, "T6_FU.danger_who.none"), "answered" end
    return S6.say(ctx, "T6_FU.danger_who.hit", { faction = FS.factionName(factionId) }), "answered"
end

S6.handlers.T6_FU_JOB_HELP = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_NEED." .. S6.profession(ctx), nil, "T6_NEED.survivor"), "answered"
end

S6.handlers.T6_FU_JOB_WHY = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_FU.job_why"), "answered"
end

S6.handlers.T6_FU_TRADE_NEED = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_FU.trade_need"), "answered"
end

S6.handlers.T6_FU_TRADE_WHO = function(def, record, shell, player, ctx)
    local x, y = S6.shellPosition(shell)
    local town = T6.townLabel(x, y)
    if town ~= nil then return S6.say(ctx, "T6_FU.trade_who.town", { town = town }, "T6_FU.trade_who.plain"), "answered" end
    return S6.say(ctx, "T6_FU.trade_who.plain"), "answered"
end

S6.handlers.T6_FU_AROUND_FRIEND = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_FU.around_friend"), "answered"
end

S6.handlers.T6_FU_AROUND_AVOID = function(def, record, shell, player, ctx)
    return S6.say(ctx, "T6_FU.around_avoid"), "answered"
end

function S6.install()
    for _, row in ipairs(T6.rows) do
        local def = Hook.rows[row.id]
        if def ~= nil then
            def.handler = S6.handlers[row.id]
            if row.data == "home" then
                local base = def.gate
                def.gate = function(ctx, entry)
                    local good, why = base(ctx, entry)
                    if good ~= true then return false, why end
                    if S6.homeOf(ctx.record, ctx.player) == nil then return false, "gate" end
                    return true
                end
            end
        end
    end
end

S6.previousTrade = Talk.choiceHandlers.ASK_TRADE

Talk.choiceHandlers.ASK_TRADE = function(record, shell, player, context, now, ...)
    if T6.on("talk6_asks") and type(record) == "table" and type(context) == "table" then
        local ctx = HS.ctx(record, shell, player, context)
        local text = S6.handlers.T6_TRADE(nil, record, shell, player, ctx)
        if text ~= nil then return text, "answered" end
    end
    return S6.previousTrade(record, shell, player, context, now, ...)
end

function S6.qaLine()
    local m = S6.metrics
    return "[ALIFE-TALK6] opened=" .. m.opened .. " skipped=" .. m.skipped .. " marks=" .. m.marks .. " filtered=" .. m.filtered
        .. " remembered=" .. m.remembered .. " resets=" .. m.resets .. " rows=" .. T6.metrics.rows
end

S6.install()

return S6
