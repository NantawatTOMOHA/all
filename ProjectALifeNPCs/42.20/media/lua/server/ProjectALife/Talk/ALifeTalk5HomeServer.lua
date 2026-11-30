require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Talk/ALifeContacts"
require "ProjectALife/Talk/ALifeTalk5Home"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"

ProjectALife = ProjectALife or {}

local C = ProjectALife.Contacts
local T5 = ProjectALife.Talk5Home
local FT = ProjectALife.FactionTalk
local FTS = ProjectALife.FactionTalkServer
local Talk = ProjectALife.Talk

local S = { pending = {}, pendingCount = 0, metrics = { answers = 0, saved = 0, longTalk = 0, commands = 0 } }
ProjectALife.Talk5HomeServer = S

S.repTags = { "stranger", "acquaintance", "known", "trusted", "friend", "ally" }

function S.stamp()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.level(record, player)
    local level = math.floor(FTS.opinionValue(record, player) / 20)
    if level < 0 then level = 0 elseif level > 5 then level = 5 end
    return level
end

function S.repOf(record, player, stance)
    local level = S.level(record, player)
    return { level = level, stance = stance, tag = S.repTags[level + 1] }
end

function S.isTrader(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return false end
    if memory.traderStock ~= nil then return true end
    return type(memory.visit) == "table" and memory.visit.event == "trader"
end

function S.capital(text)
    if type(text) ~= "string" or text == "" then return text end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function S.contactKnown(record, player)
    return record ~= nil and C.get("u:" .. tostring(record.uid), player) ~= nil
end

function S.varsFor(at, where, kind, town)
    at = at or "somewhere near here"
    return { at = at, At = S.capital(at), where = where or "not far from here", kind = T5.kindWord(kind), town = town }
end

function S.plain(verdict, text)
    return { pool = "T5_HOME", vars = {}, text = text, t5 = { verdict = verdict, key = verdict } }
end

S.fallbacks = {
    refuse = "Not telling you where I sleep",
    cant = "Can't say",
    none = "No place of my own, we move around",
}

function S.answer(previous, player, record, stance)
    if not T5.on("talk5_home") then return previous(player, record, stance) end
    local havens = ProjectALife.Havens
    local info = FT.info(record)
    local trader = S.isTrader(record)
    local home = type(havens.homeOf) == "function" and havens.homeOf(record) or nil
    local verdict = T5.verdict(info, { stance = stance, level = S.level(record, player), trader = trader, hasHome = home ~= nil })
    S.metrics.answers = S.metrics.answers + 1
    if verdict == "refuse" or verdict == "cant" or verdict == "none" then
        local metric = verdict == "refuse" and "refused" or verdict
        T5.metrics[metric] = T5.metrics[metric] + 1
        return S.plain(verdict, S.fallbacks[verdict])
    end
    if verdict == "stall" then
        local px = type(player.getX) == "function" and player:getX() or nil
        local py = type(player.getY) == "function" and player:getY() or nil
        local town, at = T5.areaOf(px, py)
        T5.metrics.stall = T5.metrics.stall + 1
        return { pool = "T5_HOME", vars = S.varsFor(at, "right around here", "stall", town), text = "I set up most days around here",
            t5 = { verdict = verdict, key = "stall", home = { kind = "stall", town = town, text = at and ("stall " .. at) or "stall nearby" } } }
    end
    local answer = previous(player, record, stance)
    if type(answer) ~= "table" or answer.marker == nil or home == nil then return answer end
    local town, at = T5.areaOf(home.x, home.y)
    local known = S.contactKnown(record, player)
    answer.pool = "T5_HOME"
    answer.vars = S.varsFor(at, answer.vars ~= nil and answer.vars.where or nil, home.kind, town)
    answer.t5 = { verdict = verdict, key = known and "again" or verdict,
        home = { kind = home.kind, x = home.x, y = home.y, z = tonumber(home.z) or 0, town = town, text = (at or "") .. ", " .. answer.vars.where } }
    if known then T5.metrics.again = T5.metrics.again + 1 else T5.metrics.told = T5.metrics.told + 1 end
    return answer
end

function S.seenOf(shell)
    local seen = {}
    if shell ~= nil and type(shell.getX) == "function" and type(shell.getY) == "function" then
        seen.x, seen.y, seen.z = shell:getX(), shell:getY(), type(shell.getZ) == "function" and shell:getZ() or 0
        local _, at = T5.areaOf(seen.x, seen.y)
        seen.text = at
    end
    return seen
end

function S.save(record, shell, player, home, source, stance)
    local havens = ProjectALife.Havens
    local names = {}
    if havens ~= nil and type(havens.annotate) == "function" then names = havens.annotate({}, record, shell) end
    local info = FT.info(record)
    local role = info.title ~= nil and info.title ~= "" and info.title or info.profession
    local status = C.add({ uid = record.uid, name = names.npc, faction = names.faction, factionId = record.factionId, role = role,
        home = home, seen = S.seenOf(shell), rep = S.repOf(record, player, stance), source = source }, player)
    if status == false or status == nil then return nil end
    S.metrics.saved = S.metrics.saved + 1
    return status
end

-- contact_on_deed: a finished job saves its giver to the player contacts, or refreshes the entry
function S.deedContact(record, player)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("contact_on_deed") ~= true then return false end
    if type(record) ~= "table" or record.uid == nil or record.lifecycle == "dead" or player == nil then return false end
    local stance = Talk.stance(record, player)
    if stance ~= "friendly" and stance ~= "neutral" and stance ~= "careful" then return false end
    local shell = Talk.shellFor(tostring(record.uid))
    local rep = S.repOf(record, player, stance)
    if S.contactKnown(record, player) then return C.touch(record.uid, S.seenOf(shell), rep, player) == true end
    if S.save(record, shell, player, nil, "deed", stance) == nil then return false end
    S.metrics.deeds = (S.metrics.deeds or 0) + 1
    return true
end

function S.pendingKey(player, uid)
    return tostring(ProjectALife.Speech.playerKey(player)) .. "|" .. tostring(uid)
end

function S.say(previous, record, shell, player, answer, stance)
    local t5 = type(answer) == "table" and answer.t5 or nil
    if t5 == nil or not T5.on("talk5_home") then return previous(record, shell, player, answer, stance) end
    local speech = ProjectALife.Speech
    local text = nil
    local records = T5.pick("T5_HOME." .. tostring(t5.key), FT.info(record))
    if records ~= nil and type(speech.contextFor) == "function" then
        local context = speech.contextFor(record, player)
        context.stance = stance
        text = Talk.speak(record, shell, player, records, context, answer.vars or {})
    end
    local said = text ~= nil
    if not said then
        said = speech.say(shell, answer.text, { face = player }) == true
        text = answer.text
    end
    if t5.home == nil then answer.marker = nil end
    if said and t5.home ~= nil then
        local status = S.save(record, shell, player, t5.home, "home", stance)
        if status ~= nil then
            if S.pendingCount > 32 then S.pending, S.pendingCount = {}, 0 end
            S.pending[S.pendingKey(player, record.uid)] = { status = status, at = S.stamp() }
            S.pendingCount = S.pendingCount + 1
        end
    end
    return text
end

function S.reply(previous, player, payload)
    if type(payload) == "table" and payload.uid ~= nil and S.pendingCount > 0 then
        local key = S.pendingKey(player, payload.uid)
        local row = S.pending[key]
        if row ~= nil then
            S.pending[key] = nil
            S.pendingCount = math.max(0, S.pendingCount - 1)
            if S.stamp() - row.at <= T5.numbers.ackMs then payload.t5 = { contact = row.status } end
        end
    end
    return previous(player, payload)
end

function S.longTalk(record, player)
    local shell = Talk.shellFor(tostring(record.uid))
    local stance = Talk.stance(record, player)
    if stance ~= "friendly" and stance ~= "neutral" then return false end
    local rep = S.repOf(record, player, stance)
    if S.contactKnown(record, player) then return C.touch(record.uid, S.seenOf(shell), rep, player) end
    local row = FTS.book(record, player)
    if row == nil or (tonumber(row.n) or 0) < T5.numbers.longTalkCount or rep.level < T5.numbers.longTalkLevel then return false end
    if S.save(record, shell, player, nil, "talk", stance) == nil then return false end
    T5.metrics.longTalk = T5.metrics.longTalk + 1
    S.metrics.longTalk = S.metrics.longTalk + 1
    return true
end

function S.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "talk5Contacts" or player == nil or type(args) ~= "table" then return end
    S.metrics.commands = S.metrics.commands + 1
    if args.op == "sync" then C.sync(player)
    elseif args.op == "remove" then C.remove(args.id, player)
    elseif args.op == "clear" then C.clear(player)
    elseif args.op == "note" then C.setNote(args.id, args.text, player) end
end

function S.counters()
    local out = {}
    for name, value in pairs(C.metrics) do out["contacts." .. name] = value end
    for name, value in pairs(T5.metrics) do out["home." .. name] = value end
    for name, value in pairs(S.metrics) do out["server." .. name] = value end
    out["contacts.count"] = C.count(nil)
    return out
end

function S.install()
    if S.installed == true then return true end
    local havens = ProjectALife.Havens
    if havens == nil or type(havens.homeAnswer) ~= "function" then return false end
    local previous = havens.homeAnswer
    havens.homeAnswer = function(player, record, stance) return S.answer(previous, player, record, stance) end
    S.installed = true
    return true
end

local previousSay = Talk.homeSay
function Talk.homeSay(record, shell, player, answer, stance)
    return S.say(previousSay, record, shell, player, answer, stance)
end

local previousReply = Talk.choiceReply
function Talk.choiceReply(player, payload)
    return S.reply(previousReply, player, payload)
end

local previousNote = FTS.note
function FTS.note(record, player, id, now)
    local written = previousNote(record, player, id, now)
    if written and T5.on("talk5_longtalk") and C.enabled() then S.longTalk(record, player) end
    return written
end

S.install()

if type(Events) == "table" then
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then Events.OnGameStart.Add(S.install) end
    if Events.OnServerStarted ~= nil and type(Events.OnServerStarted.Add) == "function" then Events.OnServerStarted.Add(S.install) end
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.onClientCommand", S.onClientCommand) or S.onClientCommand) end
end

return S
