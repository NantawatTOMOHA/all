require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeTalk4Ask"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTalk3ReactServer"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"

ProjectALife = ProjectALife or {}

local A = ProjectALife.Talk4Ask
local RS = ProjectALife.Talk3ReactServer
local FT = ProjectALife.FactionTalk
local Talk = ProjectALife.Talk

local S = { kinds = setmetatable({}, { __mode = "k" }), metrics = { scans = 0 } }
ProjectALife.Talk4AskServer = S

S.items = { meds = "Base.Bandage", water = "Base.WaterBottleFull" }

function S.carries(player, fullType)
    if type(player.getInventory) ~= "function" then return false end
    local inventory = player:getInventory()
    if inventory == nil or type(inventory.getFirstTypeRecurse) ~= "function" then return false end
    return inventory:getFirstTypeRecurse(fullType) ~= nil
end

function S.read(record, player)
    local level = RS.levelOf(record, player)
    local facts = RS.read(player, level)
    facts.meds = S.carries(player, S.items.meds)
    facts.water = S.carries(player, S.items.water)
    facts.wary = level <= 1
    return facts
end

function S.kindOf(records, context)
    local event = context.speechEvent
    if event ~= nil then
        if A.orderEvents[event] == true then return "ord" end
        return nil
    end
    local known = S.kinds[records]
    if known ~= nil then return known or nil end
    local data = ProjectALife.DialogueData
    local kind = false
    if data ~= nil and type(data.replies) == "table" then
        S.metrics.scans = S.metrics.scans + 1
        for intent, pool in pairs(data.replies) do
            if pool == records then
                if A.isAsk(intent) then kind = "ask" end
                break
            end
        end
    end
    S.kinds[records] = kind
    return kind or nil
end

function S.near(player, shell)
    if type(player.getX) ~= "function" or type(shell.getX) ~= "function" then return true end
    local dx, dy = player:getX() - shell:getX(), player:getY() - shell:getY()
    local reach = (tonumber(Talk.settings and Talk.settings.listenRadius) or 6) + 2
    return dx * dx + dy * dy <= reach * reach
end

function S.now()
    if type(Talk.adapters) == "table" and type(Talk.adapters.nowMs) == "function" then return Talk.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.later(record, shell, player, after, line)
    local uid = record.uid
    local speech = ProjectALife.Speech
    return Talk.later(A.delayFor(after), function()
        if Talk.shellFor(uid) ~= shell or not speech.alive(shell) or Talk.sequences[uid] ~= nil then return end
        if Talk.busy(record, S.now()) or not S.near(player, shell) then return end
        if speech.say(shell, line.text, { face = player }) then speech.remember(uid, speech.playerKey(player), line.raw) end
    end)
end

function S.react(record, shell, player, records, context, firstText)
    local kind = S.kindOf(records, context)
    if kind == nil then return false end
    local ask = kind == "ask"
    if not A.on(ask and "talk4_ask" or "talk4_orders") then return false end
    local stance = context.stance
    if stance == "hostile" or (ask and stance ~= "friendly" and stance ~= "neutral") then return false end
    local facts = S.read(record, player)
    local used = RS.usedFor(player, record.uid)
    local fact = A.pick(ask and A.askOrder or A.orderOrder, facts, used)
    if fact == nil then return false end
    if not FT.roll(ask and A.numbers.chance or A.numbers.orderChance, "talk4ask") then
        A.metrics.skipped = A.metrics.skipped + 1
        return false
    end
    local info = FT.info(record)
    local lines = FT.recordsFor(A.keyFor(kind, fact), info.group)
    local speech = ProjectALife.Speech
    if lines == nil then return false end
    local chosen = speech.pick(lines, {}, record.uid, speech.playerKey(player), {})
    if chosen == nil then return false end
    local text = speech.render(chosen.t, {}, shell, speech.sexOf(player))
    if not S.later(record, shell, player, firstText, { text = text, raw = chosen.t }) then return false end
    used[fact] = true
    if fact == "kills" and facts.killTotal ~= nil then RS.kills[speech.playerKey(player)] = facts.killTotal end
    if ask then A.metrics.reacted = A.metrics.reacted + 1 else A.metrics.ordered = A.metrics.ordered + 1 end
    S.queued = { uid = record.uid, text = text, fact = fact, kind = kind }
    return true
end

S.previousSpeak = Talk.speak

function Talk.speak(record, shell, player, records, context, vars, allowShortRepeat)
    local text, chosen = S.previousSpeak(record, shell, player, records, context, vars, allowShortRepeat)
    if text == nil or chosen == nil or chosen.beats ~= nil or player == nil or type(record) ~= "table" or type(context) ~= "table"
            or type(records) ~= "table" or context.scope ~= nil then return text, chosen end
    S.react(record, shell, player, records, context, text)
    return text, chosen
end

return S
