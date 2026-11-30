require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeLegacyIds"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Decisions/ALifeStandoff"
require "ProjectALife/Decisions/ALifeEncounterScript"
require "ProjectALife/Talk/ALifeAnswerChannel"

ProjectALife = ProjectALife or {}

local FT = ProjectALife.FactionTalk
local Data = ProjectALife.FactionTalkData
local S = ProjectALife.FactionTalkServer
local Standoff = ProjectALife.Standoff
local Script = ProjectALife.EncounterScript
local Channel = ProjectALife.AnswerChannel

local E = { current = nil, metrics = { variants = 0, helpAsked = 0, badge = 0, didtime = 0, claim = 0, trimmed = 0 } }
ProjectALife.FactionEncounters = E

Standoff.choiceKinds.ENC_ANS_BADGE = "badge"
Standoff.choiceKinds.ENC_ANS_CLAIM = "claim"
Standoff.choiceKinds.ENC_ANS_DIDTIME = "didtime"
Standoff.answerSets.ENC_ASK_HELP = { "ENC_ANS_HELP", "ENC_ANS_SPARE", "ENC_ANS_LEAVING", "ENC_ANS_REFUSE" }
Standoff.choiceKinds.ENC_ANS_HELP = "join"
Standoff.choiceKinds.ENC_ANS_SPARE = "pay"
Script.classOf.ENC_ASK_HELP = "challenge"
Script.gestures.ENC_ASK_HELP = "come_here"

function E.hour()
    if type(getGameTime) ~= "function" then return nil end
    local clock = getGameTime()
    if clock == nil or type(clock.getTimeOfDay) ~= "function" then return nil end
    return tonumber(clock:getTimeOfDay())
end

function E.context(actor, shell, player)
    local info = FT.info(actor)
    local base = S.ctx(actor, player, info, nil)
    local tiers = ProjectALife.Speech.reputationTiers(actor, player)
    local infamous = false
    for _, tier in ipairs(type(tiers) == "table" and tiers or {}) do
        if tier == "bad" or tier == "worst" then infamous = true end
    end
    local crew = 1
    if type(Standoff.crewOf) == "function" and shell ~= nil then crew = #Standoff.crewOf(actor, shell) end
    local day = 0
    local speech = ProjectALife.Speech
    if type(speech.clock) == "function" then day = tonumber(speech.clock().daysSurvived) or 0 end
    base.hour, base.weaponVisible, base.infamous, base.crew = E.hour(), Standoff.playerArmed(player), infamous, crew
    base.seed = tostring(Standoff.crewKey(actor)) .. ":" .. tostring(day)
    return base, info
end

local previousProfile = Standoff.profileFor
function Standoff.profileFor(record)
    local profile = previousProfile(record)
    local now = E.current
    if now == nil or not FT.enabled("factions2_encounters") then return profile end
    local ctx, info = E.context(record, now.shell, now.player)
    local variant = FT.pickVariant(info.group, ctx)
    if variant == nil then return profile end
    E.metrics.variants = E.metrics.variants + 1
    return FT.applyVariant(profile, variant)
end

local previousStart = Standoff.start
function Standoff.start(actor, shell, player, requested, extra, now)
    E.current = { shell = shell, player = player }
    local s, reason = previousStart(actor, shell, player, requested, extra, now)
    E.current = nil
    return s, reason
end

local previousSay = Script.say
function Script.say(state, record, shell, player, event, context, vars)
    local variant = type(state) == "table" and type(state.profile) == "table" and state.profile.variant or nil
    if variant ~= nil and FT.enabled("factions2_encounters") then
        local records = FT.recordsForEncounter(variant, event)
        if records ~= nil and Script.mayDraw(state, event) then
            Script.gesture(shell, Script.gestures[event])
            local text = ProjectALife.Talk.speak(record, shell, player, records, type(context) == "table" and context or {}, vars)
            if text ~= nil then
                Script.mark(state, event)
                return text, true
            end
        end
    end
    return previousSay(state, record, shell, player, event, context, vars)
end

function E.helpOptions(s, options)
    local beg = type(s.profile) == "table" and FT.alias(s.profile.variant) == "brigand_beg"
    local out = {}
    for _, option in ipairs(options) do
        local drop = (beg and option.id == "ENC_ANS_HELP") or (not beg and option.id == "ENC_ANS_SPARE")
        if not drop then out[#out + 1] = option end
    end
    return out
end

function E.merge(s, tag, options)
    local leader = Standoff.read(s.leaderUid)
    local ids = {}
    for index = 1, #options do ids[index] = options[index].id end
    local ctx = { badge = S.hasBadge(s.player), group = leader ~= nil and FT.info(leader).group or nil }
    local limit = FT.enabled("factions2_questions") and Data.limits.visible or Channel.maxOptions
    local merged = FT.mergeAnswers(ids, FT.extrasFor(tag, ctx), limit)
    if #merged ~= #options then E.metrics.trimmed = E.metrics.trimmed + 1 end
    local byId = {}
    for _, option in ipairs(options) do byId[option.id] = option end
    local out = {}
    for _, id in ipairs(merged) do out[#out + 1] = byId[id] or { id = id, via = "choice" } end
    return out
end

local previousOptions = Standoff.askOptions
function Standoff.askOptions(s, tag)
    local options = previousOptions(s, tag)
    if #options == 0 then return options end
    if tag == "ENC_ASK_HELP" and FT.enabled("factions2_encounters") then options = E.helpOptions(s, options) end
    return E.merge(s, tag, options)
end

function E.say(s, record, shell, key, ctx)
    local text = S.say(record, shell, s.player, key, nil, ctx.speech, ctx.group)
    if text ~= nil then
        s.lastLine = text
        Standoff.noteLine(s, s.leaderUid, text)
        Standoff.relay(s, text)
    end
    return text
end

function E.kos(s, kind, now)
    local record, shell = Standoff.read(s.leaderUid), Standoff.shellFor(s.leaderUid)
    if record == nil or shell == nil then return end
    local info = FT.info(record)
    local ctx = S.ctx(record, s.player, info, { stance = "careful" })
    ctx.speech = { stance = "careful" }
    local outcome = FT.kosOutcome(kind, ctx)
    E.metrics[kind] = (E.metrics[kind] or 0) + 1
    local badgeLike = kind == "badge" or kind == "claim"
    local row = badgeLike and "F2_BADGE_SHOW" or "F2_CROOK_TIME"
    local suffix = outcome.effect
    if outcome.effect == "hostile" then suffix = badgeLike and "fail" or "mad" end
    if outcome.reason == "no_badge" or outcome.reason == "has_badge" then return Standoff.say(s, s.leaderUid, "ENC_REPLY_DOUBT") end
    E.say(s, record, shell, row .. "." .. suffix, ctx)
    S.bump(record, s.player, outcome.delta, kind == "badge" and "You showed a badge"
        or (kind == "claim" and "You claimed to be police" or "You claimed you did time"))
    if outcome.effect == "hostile" then return Standoff.turn(s, now, false, true) end
    if outcome.effect == "wary" then return end
    return Standoff.outcome(s, outcome.effect == "back_off" and "left" or "parted", now, true)
end

local previousHandle = Standoff.handle
function Standoff.handle(s, kind, now, question)
    if (kind == "badge" or kind == "didtime" or (kind == "claim" and FT.enabled("ownerlist_kos_claim"))) and FT.enabled("factions2_kos") then
        return E.kos(s, kind, now)
    end
    if question == "ENC_ASK_HELP" and FT.enabled("factions2_encounters") then
        E.metrics.helpAsked = E.metrics.helpAsked + 1
        if kind == "pay" then
            local record = Standoff.read(s.leaderUid)
            if record ~= nil then S.bump(record, s.player, 3, "You helped them out") end
            return Standoff.outcome(s, "parted", now, false)
        end
    end
    return previousHandle(s, kind, now, question)
end

local previousLabel = Channel.label
function Channel.label(id)
    if id == "ENC_ANS_BADGE" then return ProjectALife.Text.forPlayer("I'm police. Here's my badge") end
    if id == "ENC_ANS_DIDTIME" then return ProjectALife.Text.forPlayer("I did time myself") end
    if id == "ENC_ANS_CLAIM" then return ProjectALife.Text.forPlayer("I'm police") end
    if id == "ENC_ANS_HELP" then return ProjectALife.Text.forPlayer("I'll help you out") end
    if id == "ENC_ANS_SPARE" then return ProjectALife.Text.forPlayer("Here, take some of mine") end
    return previousLabel(id)
end

return E
