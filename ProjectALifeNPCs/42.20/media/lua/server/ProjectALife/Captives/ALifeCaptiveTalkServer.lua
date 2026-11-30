require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Captives/ALifeCaptiveTalk"
require "ProjectALife/Captives/ALifeCaptives"
require "ProjectALife/Captives/ALifeCaptiveCare"
require "ProjectALife/Captives/ALifeCaptiveIntel"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptiveTalkServer ~= nil then return ProjectALife.CaptiveTalkServer end

local CTK = ProjectALife.CaptiveTalk
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local C = ProjectALife.Captives
local D = ProjectALife.CaptivesData
local Care = ProjectALife.CaptiveCare
local Intel = ProjectALife.CaptiveIntel

local CS = { metrics = { fed = 0, chat = 0, intel = 0, force = 0, released = 0, handed = 0, joined = 0, killed = 0, state = 0 } }
ProjectALife.CaptiveTalkServer = CS

CS.feedReasons = { already_fed = "CAP_FEED.again", no_food = "CAP_FEED.no", no_water = "CAP_FEED.no", no_both = "CAP_FEED.no" }

function CS.entry(record)
    return C.entryOf(record)
end

function CS.feed(def, record, shell, player, ctx)
    local ok, why = Care.feed(player, record.uid)
    C.reply(player, "feed", record.uid, ok, why)
    if ok then
        CS.metrics.fed = CS.metrics.fed + 1
        return HS.say(ctx, "CAP_FEED.ok"), "answered"
    end
    local key = CS.feedReasons[why]
    if key == nil then return nil end
    return HS.say(ctx, key), "refused"
end

function CS.chat(def, record, shell, player, ctx)
    local cap = CS.entry(record)
    if cap == nil then return nil end
    local tier = Care.tierOf(cap)
    if (tonumber(cap.mood) or 0) <= D.mood.sullen then tier = 0 end
    local today = Care.day(C.hours())
    if cap.chatDay ~= today then
        Care.bump(record.uid, D.care.moodChat, function(held) held.chatDay = today end)
    end
    CS.metrics.chat = CS.metrics.chat + 1
    return HS.say(ctx, "CAP_CHAT.t" .. tostring(tier)), "answered"
end

function CS.tryIntel(record, player, ctx, chance, forced)
    local cap = CS.entry(record)
    local today = Care.day(C.hours())
    if cap.intelDay == today then return HS.say(ctx, "CAP_INTEL.cold"), "refused" end
    local won = C.roll(chance)
    local outcome, why = "miss", nil
    if won then outcome, why = Intel.attempt(player, record) end
    local spent = Intel.spent(outcome)
    C.write(record.uid, function(memory)
        local held = memory.captive
        if type(held) ~= "table" then return end
        held.intelDay = today
        held.tries = (tonumber(held.tries) or 0) + 1
        if spent then held.intel = true end
    end)
    if not won then
        Care.bump(record.uid, D.care.moodIntelMiss)
        outcome = "miss"
    end
    CS.metrics.intel = CS.metrics.intel + 1
    C.reply(player, "intel", record.uid, outcome == "marked" or outcome == "pending", outcome, { detail = why })
    C.dirty[cap.owner] = true
    local kind = Intel.outcomeKind(outcome)
    local line = "CAP_INTEL." .. kind
    if forced and (kind == "hit" or kind == "miss") then line = "CAP_FORCE." .. kind end
    return HS.say(ctx, line), kind == "hit" and "answered" or "refused"
end

function CS.intel(def, record, shell, player, ctx)
    local cap = CS.entry(record)
    if cap == nil then return nil end
    if (tonumber(cap.mood) or 0) <= D.mood.sullen then return HS.say(ctx, "CAP_INTEL.cold"), "refused" end
    return CS.tryIntel(record, player, ctx, Intel.talkChance(cap), false)
end

function CS.force(def, record, shell, player, ctx)
    local cap = CS.entry(record)
    if cap == nil then return nil end
    local today = Care.day(C.hours())
    if cap.intelDay == today then return HS.say(ctx, "CAP_INTEL.cold"), "refused" end
    CS.metrics.force = CS.metrics.force + 1
    local chance = Intel.forceChance(player, cap)
    Care.bump(record.uid, D.care.moodForce)
    Care.deed(player, "captive_forced", record.uid, record)
    return CS.tryIntel(record, player, ctx, chance, true)
end

function CS.release(def, record, shell, player, ctx)
    local text = HS.say(ctx, "CAP_RELEASE.ok")
    C.release(record.uid, "freed")
    Care.deed(player, "captive_freed", record.uid, record)
    CS.metrics.released = CS.metrics.released + 1
    C.reply(player, "release", record.uid, true, "freed")
    return text, "answered"
end

function CS.hand(def, record, shell, player, ctx)
    local officer = C.officersNear(player)
    if officer == nil then return nil end
    local text = HS.say(ctx, "CAP_HAND.ok")
    local x, y = officer.shell:getX(), officer.shell:getY()
    C.release(record.uid, "handed", { x = x, y = y })
    Care.deed(player, "captive_handed", record.uid, record)
    CS.metrics.handed = CS.metrics.handed + 1
    C.reply(player, "hand", record.uid, true, "handed")
    return text, "answered"
end

function CS.join(def, record, shell, player, ctx)
    local companions = ProjectALife.Companions
    local cap = CS.entry(record)
    if cap == nil or companions == nil or not C.joinReady(cap) then return HS.say(ctx, "CAP_JOIN.no"), "refused" end
    C.write(record.uid, function(memory) memory.companionCandidate = true end)
    local ok = companions.recruit(player, record.uid)
    if ok ~= true then return HS.say(ctx, "CAP_JOIN.no"), "refused" end
    local text = HS.say(ctx, "CAP_JOIN.ok")
    C.release(record.uid, "joined")
    Care.deed(player, "captive_joined", record.uid, record)
    CS.metrics.joined = CS.metrics.joined + 1
    C.reply(player, "join", record.uid, true, "joined")
    return text, "answered"
end

function CS.execute(uid, player)
    local shell = C.shellOf(uid)
    C.drop(uid, "executed")
    if not C.alive(shell) then return false end
    local sim = ProjectALife.ShellSimulation
    if sim ~= nil then sim.setHealth(shell, 0) end
    shell:Kill(player)
    return true
end

function CS.kill(def, record, shell, player, ctx)
    local text = HS.say(ctx, "CAP_KILL.ok")
    local uid = record.uid
    CS.metrics.killed = CS.metrics.killed + 1
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.later) == "function" then
        talk.later(1500, function() CS.execute(uid, player) end)
    else
        CS.execute(uid, player)
    end
    return text, "answered"
end

function CS.dayq(def, record, shell, player, ctx)
    local cap = CS.entry(record)
    if cap == nil then return nil end
    local key = "CAP_Q" .. string.sub(def.id, 6)
    if (tonumber(cap.mood) or 0) <= D.mood.sullen then key = "CAP_Q.silent" end
    CS.metrics.chat = CS.metrics.chat + 1
    return HS.say(ctx, key), "answered"
end

for day = 1, 5 do CTK.handlers["CAP_Q" .. day] = CS.dayq end
CTK.handlers.CAP_FEED = CS.feed
CTK.handlers.CAP_CHAT = CS.chat
CTK.handlers.CAP_INTEL = CS.intel
CTK.handlers.CAP_FORCE = CS.force
CTK.handlers.CAP_RELEASE = CS.release
CTK.handlers.CAP_HAND = CS.hand
CTK.handlers.CAP_JOIN = CS.join
CTK.handlers.CAP_KILL = CS.kill

function CS.stateOf(record)
    local cap = CS.entry(record)
    if cap == nil then return nil end
    return { tier = Care.tierOf(cap), fed = tonumber(cap.fed) or 0, mood = math.floor(tonumber(cap.mood) or 0),
        missed = tonumber(cap.missed) or 0, intel = cap.intel == true }
end

if FS ~= nil and type(FS.stateFor) == "function" then
    local previousState = FS.stateFor
    function FS.stateFor(uid, player)
        local state = previousState(uid, player)
        if state == nil or not C.enabled() then return state end
        local registry = ProjectALife.ActorRegistry
        local record = registry ~= nil and registry.peek(uid) or nil
        local held = CS.stateOf(record)
        if held ~= nil then
            state.captive = held
            CS.metrics.state = CS.metrics.state + 1
        end
        return state
    end
end

return CS
