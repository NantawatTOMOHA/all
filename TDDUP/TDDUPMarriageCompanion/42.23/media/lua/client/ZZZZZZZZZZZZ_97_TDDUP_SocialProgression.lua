-- TDDUP HF67G3L Social Progression Core
--
-- Sims-inspired progression layer above existing MoodArc / WBR systems.
--
-- Does NOT replace:
--   MoodArc stages / axes
--   RelationshipEvents diminishing returns
--   WBR adult-intimacy consent / hygiene / health gates
--   Marriage progression
--   Affection bridge animations/effects
--
-- Adds:
--   Warmth   = short-term "how we're doing now"
--   Bond     = long-term relationship depth
--   Chemistry= attraction/romance compatibility summary
--   Momentum = short-lived successful-interaction chain
--   data-driven interaction unlocks
--   acceptance / rejection
--   nested Relationship radial: Social / Affection / Romance / Intimacy
--
-- Cuddle and Make Out are relationship outcomes only in this build.
-- They do not claim animation ownership.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")
pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")
pcall(require, "WolfBondAffectionBridge/WBA_Core")
pcall(require, "WolfBondRelationship/WBR_Scorer")

TDDUP = TDDUP or {}
TDDUP.SocialProgression = TDDUP.SocialProgression or {}
local S = TDDUP.SocialProgression

S.VERSION = "0.1.0-hf67g3l-sims-style-social-ladder"
S.STATE_VERSION = 1
S._installed = S._installed == true
S._oldOpenRelationship = S._oldOpenRelationship
S._oldRelationshipAction = S._oldRelationshipAction
S._oldOpenAdultIntimacy = S._oldOpenAdultIntimacy

local M = TDDUP.MoodArc
local E = TDDUP.RelationshipEvents or TDDUPRelationshipEvents
local WBA = WolfBondAffectionBridge
local WBR = WolfBondRelationship

local STAGE_RANK = {
    none=0, stranger=1, survivor=1, acquaintance=2, friend=3,
    close_friend=4, romantic_interest=5, lover=6, spouse=7,
    estranged=0
}

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUP Social] safe failed " .. tostring(label)
        .. " error=" .. tostring(a))
    return fallback
end

-- B42 Java-number-safe numeric helper.
local function num(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okText,text = pcall(tostring, value)
    if not okText or text == nil then return fallback end
    local okNum,n = pcall(tonumber, text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function clamp(v,lo,hi)
    v = num(v,lo) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function nowHours()
    if getGameTime then
        local gt = safe("getGameTime", getGameTime, nil)
        if gt and gt.getWorldAgeHours then
            return num(safe("worldAgeHours",
                function() return gt:getWorldAgeHours() end,0),0)
        end
    end
    return 0
end

local function stageRank(stage)
    if M and type(M.StageRank) == "function" then
        return num(safe("StageRank",
            function() return M.StageRank(stage) end,0),0)
    end
    return STAGE_RANK[tostring(stage or "")] or 0
end

local function stageAtLeast(stage,minimum)
    return stageRank(stage) >= stageRank(minimum)
end

local function actorIsChild(actor)
    if not actor or not actor.getModData then return false end
    local md = safe("getModData",
        function() return actor:getModData() end,nil)
    if not md then return false end
    return md.WolfBondFamilyRole == "child"
        or md.familyRole == "child"
        or md.WolfBondChildActor == true
        or md.WolfBondDescendant == true
        or md.WolfBondNoAdultContent == true
        or md.WolfBondChildID ~= nil
        or md.WolfBondChildId ~= nil
end

local function player0()
    if getSpecificPlayer then
        return safe("player0",
            function() return getSpecificPlayer(0) end,nil)
    end
    return getPlayer and safe("getPlayer", getPlayer,nil) or nil
end

local function resolveSpouse(explicit)
    if explicit and not actorIsChild(explicit) then return explicit end

    if M and type(M.GetActiveSpouse) == "function" then
        local spouse = safe("MoodArc.GetActiveSpouse",
            function() return M.GetActiveSpouse() end,nil)
        if spouse and not actorIsChild(spouse) then return spouse end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            local a = WolfCompanion.members[i]
            if a and not actorIsChild(a) then
                local localPlayer = a.isLocalPlayer
                    and safe("isLocalPlayer",
                        function() return a:isLocalPlayer() end,false)
                    or false
                if localPlayer ~= true then return a end
            end
        end
    end
    return nil
end

local function pairRoot(a,b)
    if not M or type(M.GetPairRoot) ~= "function"
        or not a or not b then return nil end
    return safe("GetPairRoot",
        function() return M.GetPairRoot(a,b) end,nil)
end

local function stageFor(a,b)
    local pair = pairRoot(a,b)
    if not pair then return "none",nil end

    if M and type(M.DetermineStage) == "function" then
        local stage = safe("DetermineStage",
            function() return M.DetermineStage(a,b,pair) end,nil)
        if stage then
            pair.stage = stage
            return tostring(stage),pair
        end
    end
    return tostring(pair.stage or "survivor"),pair
end

local function conditionFor(a,b,pair)
    pair = pair or pairRoot(a,b)
    if not pair then return "connected" end
    if M and type(M.DetermineRelationshipCondition) == "function" then
        local c = safe("DetermineRelationshipCondition",
            function()
                return M.DetermineRelationshipCondition(a,b,pair)
            end,nil)
        if c then return tostring(c) end
    end
    return tostring(pair.relationshipCondition or "connected")
end

local function pairAxis(pair,key,default)
    return num(pair and pair.axes and pair.axes[key], default)
end

local function stateFor(a,b)
    local pair = pairRoot(a,b)
    if not pair then return nil,nil end
    pair.socialProgression = pair.socialProgression or {}
    local st = pair.socialProgression
    st.version = S.STATE_VERSION
    st.dailyDelta = num(st.dailyDelta,0)
    st.momentum = num(st.momentum,0)
    st.lastDecayHour = num(st.lastDecayHour,nowHours())
    st.lastInteractionHour = num(st.lastInteractionHour,-99999)
    st.lastSuccess = st.lastSuccess or {}
    st.lastReject = st.lastReject or {}
    st.history = st.history or {}
    return st,pair
end

local function mirrorSocialState(a,b,source)
    local src = select(1,stateFor(a,b))
    local dst = select(1,stateFor(b,a))
    if not src or not dst then return end

    dst.dailyDelta = src.dailyDelta
    dst.momentum = src.momentum
    dst.lastDecayHour = src.lastDecayHour
    dst.lastInteractionHour = src.lastInteractionHour
    dst.chemistryBias = src.chemistryBias
    dst.lastSuccess = dst.lastSuccess or {}
    dst.lastReject = dst.lastReject or {}

    for k,v in pairs(src.lastSuccess or {}) do dst.lastSuccess[k]=v end
    for k,v in pairs(src.lastReject or {}) do dst.lastReject[k]=v end
    dst.lastMirrorSource = tostring(source or "social")
end

local function deterministicBias(a,b)
    local aid = M and M.CharacterId and tostring(M.CharacterId(a))
        or tostring(a)
    local bid = M and M.CharacterId and tostring(M.CharacterId(b))
        or tostring(b)
    local text = aid < bid and (aid .. "|" .. bid) or (bid .. "|" .. aid)
    local hash = 0
    for i=1,#text do
        hash = (hash * 33 + string.byte(text,i)) % 100000
    end
    return (hash % 17) - 8 -- -8 .. +8
end

local function decay(a,b)
    local st = select(1,stateFor(a,b))
    if not st then return end
    local now = nowHours()
    local elapsed = math.max(0, now - num(st.lastDecayHour,now))
    if elapsed <= 0 then return end

    -- Daily feeling moves back toward the long-term relationship baseline.
    local daily = num(st.dailyDelta,0)
    local dailyDecay = 2.5 * elapsed
    if daily > 0 then daily = math.max(0,daily-dailyDecay)
    elseif daily < 0 then daily = math.min(0,daily+dailyDecay) end

    local momentum = math.max(0,num(st.momentum,0) - (8.0 * elapsed))
    st.dailyDelta = clamp(daily,-35,35)
    st.momentum = clamp(momentum,0,100)
    st.lastDecayHour = now
    mirrorSocialState(a,b,"decay")
end

local CONDITION_WARMTH = {
    secure=8, connected=0, strained=-10, distressed=-20, estranged=-35
}

function S.GetMetrics(a,b)
    if not a or not b then return nil end
    decay(a,b)

    local st,pairA = stateFor(a,b)
    local _,pairB = stateFor(b,a)
    if not st or not pairA then return nil end

    local function avgAxis(key,default)
        local av = pairAxis(pairA,key,default)
        local bv = pairAxis(pairB,key,default)
        return (av+bv)/2
    end

    local condition = conditionFor(a,b,pairA)
    local stage = select(1,stageFor(a,b))

    local affection = avgAxis("affection",50)
    local comfort = avgAxis("comfort",50)
    local security = avgAxis("security",50)
    local friendship = avgAxis("friendship",20)
    local romance = avgAxis("romance",0)
    local gratitude = avgAxis("gratitude",0)
    local resentment = avgAxis("resentment",0)
    local familyStress = avgAxis("familyStress",0)

    local baseWarmth =
        affection*0.25 +
        comfort*0.23 +
        security*0.18 +
        friendship*0.14 +
        romance*0.12 +
        gratitude*0.08 -
        resentment*0.28 -
        familyStress*0.10

    local warmth = clamp(
        baseWarmth
        + num(st.dailyDelta,0)
        + num(st.momentum,0)*0.12
        + (CONDITION_WARMTH[condition] or 0),
        0,100)

    local trust = avgAxis("trust",50)
    local survival = avgAxis("survivalReliance",20)
    local caregiver = avgAxis("caregiverBond",0)
    local intimacyComfort = avgAxis("intimacyComfort",50)

    local bond = clamp(
        trust*0.24 +
        friendship*0.20 +
        affection*0.19 +
        security*0.15 +
        survival*0.09 +
        caregiver*0.05 +
        intimacyComfort*0.08 -
        resentment*0.18,
        0,100)

    if st.chemistryBias == nil then
        st.chemistryBias = deterministicBias(a,b)
    end

    local attraction = avgAxis("attraction",50)
    local desire = avgAxis("desire",0)
    local chemistry = clamp(
        attraction*0.50 +
        romance*0.25 +
        intimacyComfort*0.15 +
        desire*0.10 +
        num(st.chemistryBias,0),
        0,100)

    local moodScore = 70
    if WBR and WBR.Scorer
        and type(WBR.Scorer.ScoreMood) == "function" then
        local moodA = num(safe("ScoreMood A",
            function() return WBR.Scorer.ScoreMood(a) end,70),70)
        local moodB = num(safe("ScoreMood B",
            function() return WBR.Scorer.ScoreMood(b) end,70),70)
        moodScore = (moodA+moodB)/2
    end

    return {
        stage=stage,
        condition=condition,
        warmth=warmth,
        bond=bond,
        chemistry=chemistry,
        momentum=clamp(st.momentum,0,100),
        dailyDelta=clamp(st.dailyDelta,-35,35),
        chemistryBias=num(st.chemistryBias,0),
        mood=clamp(moodScore,0,100),
        pair=pairA,
        state=st,
    }
end

-- Extend the existing event ledger rather than creating another relationship axis owner.
local function installEventDefinitions()
    if not E or type(E.DEFINITIONS) ~= "table" then return false end

    local defs = {
        social_joke_progression = {
            cooldownHours=1.0,
            actor={friendship=1.60,comfort=0.70,affection=0.30},
            partner={friendship=1.80,comfort=0.90,affection=0.45},
        },
        social_personal_talk_progression = {
            cooldownHours=2.0,
            actor={trust=1.40,friendship=1.10,affection=0.55,comfort=0.45},
            partner={trust=1.80,friendship=1.35,affection=0.75,comfort=0.65,security=0.35},
        },
        social_flirt_progression = {
            cooldownHours=1.5,
            actor={romance=3.20,attraction=1.20,affection=0.75,desire=0.55},
            partner={romance=3.20,attraction=1.20,affection=0.75,desire=0.55},
        },
        social_romantic_touch_progression = {
            cooldownHours=2.0,
            actor={romance=1.25,affection=0.75,intimacyComfort=0.60,comfort=0.50},
            partner={romance=1.25,affection=0.75,intimacyComfort=0.60,comfort=0.50},
        },
        social_kiss_progression = {
            cooldownHours=2.5,
            actor={romance=2.00,affection=1.10,attraction=0.60,intimacyComfort=0.80},
            partner={romance=2.00,affection=1.10,attraction=0.60,intimacyComfort=0.80},
        },
        social_cuddle_progression = {
            cooldownHours=3.0,
            actor={affection=1.40,comfort=1.75,security=0.80,romance=0.75,intimacyComfort=0.75},
            partner={affection=1.40,comfort=1.75,security=0.80,romance=0.75,intimacyComfort=0.75},
        },
        social_makeout_progression = {
            cooldownHours=4.0,
            actor={romance=2.50,affection=1.50,desire=1.30,intimacyComfort=1.25,comfort=0.60},
            partner={romance=2.50,affection=1.50,desire=1.30,intimacyComfort=1.25,comfort=0.60},
        },
        social_rejection_mild = {
            cooldownHours=0.25,
            actor={comfort=-0.10},
            partner={comfort=-0.25},
        },
        social_rejection_romantic = {
            cooldownHours=0.25,
            actor={romance=-0.20,comfort=-0.30},
            partner={romance=-0.30,comfort=-0.45,intimacyComfort=-0.20,resentment=0.08},
        },
    }

    for id,def in pairs(defs) do
        if E.DEFINITIONS[id] == nil then E.DEFINITIONS[id]=def end
    end
    E.Definitions = E.DEFINITIONS
    E.Profiles = E.DEFINITIONS
    return true
end

local function emit(eventId,a,b,context)
    if not E or type(E.Emit) ~= "function" then
        return false,"relationship_events_missing"
    end
    local ok,result,why,scale = pcall(
        E.Emit,eventId,a,b,context or {})
    if not ok then return false,tostring(result) end
    return result == true,tostring(why),scale
end

local function distance(a,b)
    if not a or not b or not a.getX or not b.getX then return 999 end
    local ax = num(safe("aX",function() return a:getX() end,0),0)
    local ay = num(safe("aY",function() return a:getY() end,0),0)
    local bx = num(safe("bX",function() return b:getX() end,0),0)
    local by = num(safe("bY",function() return b:getY() end,0),0)
    local az = num(a.getZ and safe("aZ",function() return a:getZ() end,0) or 0,0)
    local bz = num(b.getZ and safe("bZ",function() return b:getZ() end,0) or 0,0)
    if math.floor(az) ~= math.floor(bz) then return 999 end
    local dx,dy=ax-bx,ay-by
    return math.sqrt(dx*dx+dy*dy)
end

local function recentSuccess(st,id,hours)
    if not st or not st.lastSuccess then return false end
    local at = num(st.lastSuccess[id],-99999)
    return (nowHours()-at) <= (hours or 12)
end

local function anyRecent(st,ids,hours)
    for _,id in ipairs(ids or {}) do
        if recentSuccess(st,id,hours) then return true end
    end
    return false
end

S.INTERACTIONS = {
    talk = {
        label="Talk", category="social",
        minStage="survivor", minWarmth=0, minBond=0, minChemistry=0,
        baseChance=98, maxDistance=14,
        momentumGain=5, warmthGain=1.5,
        event="social_checkin",
    },
    joke = {
        label="Joke", category="social",
        minStage="acquaintance", minWarmth=18, minBond=14, minChemistry=0,
        baseChance=88, maxDistance=14,
        momentumGain=8, warmthGain=3.5,
        event="social_joke_progression",
    },
    compliment = {
        label="Compliment", category="social",
        minStage="acquaintance", minWarmth=24, minBond=18, minChemistry=0,
        baseChance=85, maxDistance=14,
        momentumGain=8, warmthGain=3.0,
        event="social_compliment",
    },
    personal_talk = {
        label="Personal Talk", category="social",
        minStage="friend", minWarmth=34, minBond=32, minChemistry=0,
        baseChance=81, maxDistance=14,
        momentumGain=10, warmthGain=4.0,
        event="social_personal_talk_progression",
        prereq={ids={"talk","joke","compliment"},hours=12,momentum=7},
    },
    reassure = {
        label="Reassure", category="social",
        minStage="survivor", minWarmth=0, minBond=0, minChemistry=0,
        baseChance=96, maxDistance=14,
        momentumGain=7, warmthGain=2.5,
        affectionKind="reassure",
    },

    comfort_hug = {
        label="Comfort Hug", category="affection",
        minStage="friend", minWarmth=38, minBond=34, minChemistry=0,
        baseChance=86, maxDistance=3.5,
        momentumGain=11, warmthGain=5.0,
        affectionKind="comfort_hug",
        prereq={ids={"personal_talk","reassure","joke"},hours=18,momentum=9,bypassStage="close_friend"},
    },
    hold_hands = {
        label="Hold Hands", category="affection",
        minStage="romantic_interest", minWarmth=50, minBond=45, minChemistry=45,
        baseChance=81, maxDistance=3.5,
        momentumGain=13, warmthGain=5.5,
        affectionKind="hold_hands",
        event="social_romantic_touch_progression",
        prereq={ids={"flirt","comfort_hug"},hours=18,momentum=17,bypassStage="lover"},
    },
    kiss = {
        label="Kiss", category="affection",
        minStage="romantic_interest", minWarmth=58, minBond=50, minChemistry=50,
        baseChance=77, maxDistance=3.5,
        momentumGain=15, warmthGain=7.0,
        affectionKind="cheek_kiss",
        event="social_kiss_progression",
        prereq={ids={"flirt","hold_hands"},hours=18,momentum=23,bypassStage="lover"},
    },
    cuddle = {
        label="Cuddle", category="affection",
        minStage="lover", minWarmth=56, minBond=60, minChemistry=48,
        baseChance=84, maxDistance=3.5,
        momentumGain=14, warmthGain=6.0,
        event="social_cuddle_progression",
        socialOnly=true,
        prereq={ids={"comfort_hug","kiss"},hours=24,momentum=24,bypassStage="spouse"},
    },

    flirt = {
        label="Flirt", category="romance",
        minStage="friend", minWarmth=44, minBond=36, minChemistry=42,
        baseChance=78, maxDistance=14,
        momentumGain=12, warmthGain=4.5,
        event="social_flirt_progression",
        prereq={ids={"joke","compliment","personal_talk"},hours=18,momentum=10,bypassStage="romantic_interest"},
    },
    make_out = {
        label="Make Out", category="romance",
        minStage="lover", minWarmth=68, minBond=66, minChemistry=58,
        baseChance=74, maxDistance=3.5,
        momentumGain=18, warmthGain=8.0,
        event="social_makeout_progression",
        socialOnly=true,
        prereq={ids={"kiss"},hours=18,momentum=34,bypassStage="spouse"},
    },
    intimacy = {
        label="Intimacy", category="romance",
        minStage="lover", minWarmth=62, minBond=68, minChemistry=52,
        baseChance=100, maxDistance=3.5,
        momentumGain=0, warmthGain=0,
        opensIntimacy=true,
        prereq={ids={"kiss","make_out","cuddle"},hours=24,momentum=38,bypassStage="spouse"},
    },
}

local SUCCESS_LINES = {
    talk = {
        player={"How are you holding up?","Talk to me. How are you doing?","Got a minute to talk?"},
        partner={"I'm alright. Better for checking in.","Yeah. I could use a minute.","I'm here. What's on your mind?"},
    },
    joke = {
        player={"Okay, I have one for you.","You know what this reminds me of?","I need to make you laugh for a second."},
        partner={"That was terrible. I needed that.","Okay, that one got me.","You are ridiculous."},
    },
    compliment = {
        player={"You know, you look good today.","I don't say it enough, but you're impressive.","You handled that really well."},
        partner={"Keep talking like that and I might believe you.","Thank you. I needed to hear that.","That means a lot coming from you."},
    },
    personal_talk = {
        player={"Can I tell you something real?","There's something I've been carrying.","I want to talk about more than supplies for once."},
        partner={"Yeah. Tell me.","I'm listening.","You can talk to me."},
    },
    reassure = {
        player={"I'm here. We're going to get through this.","You don't have to carry everything alone.","I've got you."},
        partner={"I know. Thank you.","That helps more than you know.","Okay. I'm with you."},
    },
    comfort_hug = {
        player={"Come here.","You look like you need this.","Let me hold you for a second."},
        partner={"Yeah... okay.","I needed that.","Don't let go just yet."},
    },
    flirt = {
        player={"You know you're distracting when you look at me like that.","I keep finding reasons to stand closer to you.","I think you know I like you."},
        partner={"I was wondering when you'd admit it.","Careful. I might start liking this.","Good. I was hoping it wasn't just me."},
    },
    hold_hands = {
        player={"Give me your hand.","Come here. Just for a minute.","Stay close."},
        partner={"Okay.","I'm right here.","I like this."},
    },
    kiss = {
        player={"Can I kiss you?","Come here.","I've been wanting to do this."},
        partner={"Yes.","I was hoping you would.","Come here."},
    },
    cuddle = {
        player={"Stay close for a while.","Can we just be close for a minute?","Come here. No agenda."},
        partner={"I'd like that.","Yeah. Stay.","That sounds perfect."},
    },
    make_out = {
        player={"I don't really want to stop at one kiss.","Come closer.","I want you close."},
        partner={"Then don't stop.","Okay... come here.","I want that too."},
    },
}

local REJECT_LINES = {
    mild={
        "Not right now, okay?",
        "I'm not really feeling it at the moment.",
        "Give me a little time.",
    },
    romantic={
        "I'm not there right now.",
        "Can we slow down a little?",
        "Not yet. I don't want to force this.",
        "I care about you. I just need a little space right now.",
    },
}

local function pick(list)
    if not list or #list==0 then return "" end
    if ZombRand then
        local n = num(safe("ZombRand",
            function() return ZombRand(#list) end,0),0)
        return list[math.max(1,math.min(#list,math.floor(n)+1))]
    end
    return list[1]
end

local function say(actor,text,role,defer,source)
    if not actor or not text or text=="" then return false end
    if WolfBond and WolfBond.PairedDialogue
        and type(WolfBond.PairedDialogue.say)=="function" then
        local ok,result = pcall(WolfBond.PairedDialogue.say,
            actor,text,role,{
                priority=95,
                deferTicks=math.max(0,math.floor(num(defer,0))),
                source=tostring(source or "social_progression"),
            })
        if ok and result ~= false then return true end
        return false
    end
    return safe("actor:Say.fallback-no-router",function()
        if actor.Say then actor:Say(text); return true end
        return false
    end,false)
end

local function dialogueSuccess(a,b,id)
    local bank = SUCCESS_LINES[id]
    if not bank then return end
    say(a,pick(bank.player),"spouseA",0,"social."..id..".player")
    say(b,pick(bank.partner),"spouseB",95,"social."..id..".partner")
end

local function dialogueReject(a,b,romantic)
    local bank = romantic and REJECT_LINES.romantic or REJECT_LINES.mild
    say(b,pick(bank),"spouseB",25,
        romantic and "social.reject.romantic" or "social.reject.mild")
end

local function effectiveRequirements(def,metrics)
    local warmth = num(def.minWarmth,0)
    local bond = num(def.minBond,0)
    local chemistry = num(def.minChemistry,0)

    -- Existing spouse pairs keep broad relationship access, but current Warmth
    -- and WBR still determine whether the moment succeeds.
    if metrics.stage == "spouse" then
        if def.opensIntimacy == true then
            warmth = math.min(warmth,50)
            bond = math.min(bond,58)
            chemistry = math.min(chemistry,45)
        else
            warmth = math.min(warmth,42)
            bond = math.min(bond,50)
            chemistry = math.min(chemistry,45)
        end
    end
    return warmth,bond,chemistry
end

function S.CanUse(a,b,id)
    local def = S.INTERACTIONS[id]
    if not def then return false,"unknown_interaction" end
    if not a or not b or a==b then return false,"invalid_pair" end
    if actorIsChild(a) or actorIsChild(b) then
        return false,"adult_relationship_only"
    end

    local metrics = S.GetMetrics(a,b)
    if not metrics then return false,"metrics_unavailable" end

    if metrics.condition == "estranged"
        and id ~= "talk"
        and id ~= "personal_talk"
        and id ~= "reassure" then
        return false,"relationship_estranged",metrics
    end

    if not stageAtLeast(metrics.stage,def.minStage) then
        return false,"stage:"..tostring(def.minStage),metrics
    end

    local reqWarmth,reqBond,reqChem =
        effectiveRequirements(def,metrics)

    if metrics.warmth < reqWarmth then
        return false,"warmth:"..tostring(math.floor(reqWarmth)),metrics
    end
    if metrics.bond < reqBond then
        return false,"bond:"..tostring(math.floor(reqBond)),metrics
    end
    if metrics.chemistry < reqChem then
        return false,"chemistry:"..tostring(math.floor(reqChem)),metrics
    end

    local d = distance(a,b)
    if d > num(def.maxDistance,14) then
        return false,"distance",metrics
    end

    local p = def.prereq
    if p then
        local bypass = p.bypassStage
            and stageAtLeast(metrics.stage,p.bypassStage)
        if not bypass then
            local recent = anyRecent(
                metrics.state,p.ids,p.hours or 12)
            if not recent
                and metrics.momentum < num(p.momentum,0) then
                return false,"build_momentum",metrics
            end
        end
    end

    return true,"ready",metrics
end

local CONDITION_CHANCE = {
    secure=8, connected=0, strained=-10, distressed=-22, estranged=-40
}

function S.AcceptanceChance(a,b,id,metrics)
    local def = S.INTERACTIONS[id]
    metrics = metrics or S.GetMetrics(a,b)
    if not def or not metrics then return 0 end

    local reqWarmth,reqBond,reqChem =
        effectiveRequirements(def,metrics)

    local chance = num(def.baseChance,75)
        + math.max(0,metrics.warmth-reqWarmth)*0.42
        + math.max(0,metrics.bond-reqBond)*0.18
        + math.max(0,metrics.chemistry-reqChem)*0.20
        + metrics.momentum*0.08
        + (metrics.mood-50)*0.15
        + (CONDITION_CHANCE[metrics.condition] or 0)

    if id == "reassure" then chance = chance + 8 end
    if id == "talk" then chance = chance + 10 end

    return clamp(chance,5,98)
end

local function recordHistory(st,rec)
    st.history = st.history or {}
    st.history[#st.history+1]=rec
    while #st.history>24 do table.remove(st.history,1) end
end

local function applySocialSuccess(a,b,id,def,metrics)
    local st = metrics.state
    local now = nowHours()
    st.lastSuccess[id]=now
    st.lastInteractionHour=now
    st.momentum=clamp(
        st.momentum + num(def.momentumGain,5),0,100)
    st.dailyDelta=clamp(
        st.dailyDelta + num(def.warmthGain,2),-35,35)

    recordHistory(st,{
        hour=now,id=id,result="success",
        chance=metrics.lastChance,
        warmth=metrics.warmth,
        bond=metrics.bond,
        chemistry=metrics.chemistry,
    })
    mirrorSocialState(a,b,"success:"..id)
end

local function applySocialReject(a,b,id,def,metrics,chance,roll)
    local st = metrics.state
    local now = nowHours()
    local romantic =
        def.category=="romance"
        or id=="hold_hands"
        or id=="kiss"
        or id=="cuddle"

    st.lastReject[id]=now
    st.lastInteractionHour=now
    st.momentum=clamp(st.momentum-(romantic and 14 or 7),0,100)
    st.dailyDelta=clamp(
        st.dailyDelta-(romantic and 5.5 or 2.5),-35,35)

    recordHistory(st,{
        hour=now,id=id,result="reject",
        chance=chance,roll=roll,
        warmth=metrics.warmth,
        bond=metrics.bond,
        chemistry=metrics.chemistry,
    })
    mirrorSocialState(a,b,"reject:"..id)

    emit(romantic
        and "social_rejection_romantic"
        or "social_rejection_mild",
        a,b,{
            reason="social_rejection:"..id,
            cooldownKey=id,
        })

    dialogueReject(a,b,romantic)
end

local function runAffection(a,b,kind)
    if not WBA or type(WBA.DoAffection)~="function" then
        return false,"affection_bridge_missing"
    end
    local ok,result = pcall(WBA.DoAffection,a,b,kind)
    if not ok then return false,tostring(result) end
    return result==true,result==true and "started" or "rejected"
end

function S.Perform(a,b,id,opts)
    opts=opts or {}
    local def=S.INTERACTIONS[id]
    if not def then return false,"unknown_interaction" end

    local allowed,why,metrics=S.CanUse(a,b,id)
    if not allowed then
        if opts.silent~=true then
            local msg="Let's take that a little slower."
            if tostring(why):find("distance",1,true) then
                msg="Come a little closer first."
            elseif tostring(why):find("stage:",1,true) then
                msg="I don't think we're there yet."
            elseif tostring(why)=="build_momentum" then
                msg="Can we slow down and spend a little time together first?"
            elseif tostring(why)=="relationship_estranged" then
                msg="We need to talk before we do that."
            end
            say(b,msg,"spouseB",0,"social.locked."..id)
        end
        print("[TDDUP Social] blocked id="..tostring(id)
            .." reason="..tostring(why))
        return false,why
    end

    if def.opensIntimacy==true then
        -- The social ladder unlock only controls access to the adult menu.
        -- WBR remains final consent / hygiene / mood / health authority.
        local Wheel=WolfCompanion and WolfCompanion.CommandWheel or nil
        if Wheel and type(Wheel.openAdultIntimacy)=="function" then
            return Wheel.openAdultIntimacy({
                playerNum=0,playerIndex=0,member=b
            })
        end
        return false,"intimacy_menu_missing"
    end

    local chance=S.AcceptanceChance(a,b,id,metrics)
    local roll=0
    if ZombRand then
        roll=num(safe("ZombRand100",
            function() return ZombRand(100) end,99),99)
    else
        roll=math.floor(math.random()*100)
    end
    metrics.lastChance=chance

    if roll>=chance then
        applySocialReject(a,b,id,def,metrics,chance,roll)
        print("[TDDUP Social] rejected id="..tostring(id)
            .." chance="..string.format("%.1f",chance)
            .." roll="..tostring(roll))
        return false,"rejected"
    end

    local actionOK=true
    local actionWhy="social_only"

    if def.affectionKind then
        actionOK,actionWhy=runAffection(a,b,def.affectionKind)
        if actionOK~=true then
            return false,"affection_failed:"..tostring(actionWhy)
        end
    else
        dialogueSuccess(a,b,id)
    end

    if def.event then
        emit(def.event,a,b,{
            reason="social_progression_success:"..id,
            cooldownKey=id,
        })
    end

    applySocialSuccess(a,b,id,def,metrics)

    print("[TDDUP Social] success id="..tostring(id)
        .." chance="..string.format("%.1f",chance)
        .." roll="..tostring(roll)
        .." stage="..tostring(metrics.stage)
        .." warmth="..string.format("%.1f",metrics.warmth)
        .." bond="..string.format("%.1f",metrics.bond)
        .." chemistry="..string.format("%.1f",metrics.chemistry)
        .." momentum="..string.format("%.1f",metrics.momentum))
    return true,actionWhy
end

local function naturalBondLine(metrics)
    local w,b,c=metrics.warmth,metrics.bond,metrics.chemistry
    if metrics.condition=="estranged" then
        return "We need to repair what's between us before anything else."
    end
    if b>=80 and w>=70 then
        return "We're solid. I feel close to you, and I trust what we've built."
    end
    if b>=65 and w<45 then
        return "What we have matters to me. We're just not in a great place right now."
    end
    if c>=70 and b<55 then
        return "There's definitely something between us. I still want to know you better."
    end
    if b>=55 then
        return "We're getting close. I feel like I can trust you."
    end
    if w>=60 then
        return "I like being around you. This feels good."
    end
    return "We're still figuring each other out."
end

function S.Status(a,b,printIt)
    a=a or player0()
    b=resolveSpouse(b)
    if not a or not b then
        if printIt~=false then
            print("[TDDUP Social] STATUS activePair=false")
        end
        return nil
    end

    local metrics=S.GetMetrics(a,b)
    local unlocked={}
    local locked={}
    for id,def in pairs(S.INTERACTIONS) do
        local ok,why=S.CanUse(a,b,id)
        if ok then unlocked[#unlocked+1]=id
        else locked[#locked+1]=id.."("..tostring(why)..")" end
    end
    table.sort(unlocked)
    table.sort(locked)

    local out={
        version=S.VERSION,
        metrics=metrics,
        unlocked=unlocked,
        locked=locked,
    }

    if printIt~=false then
        print("[TDDUP Social] STATUS"
            .." version="..S.VERSION
            .." stage="..tostring(metrics.stage)
            .." condition="..tostring(metrics.condition)
            .." warmth="..string.format("%.1f",metrics.warmth)
            .." bond="..string.format("%.1f",metrics.bond)
            .." chemistry="..string.format("%.1f",metrics.chemistry)
            .." momentum="..string.format("%.1f",metrics.momentum)
            .." dailyDelta="..string.format("%.1f",metrics.dailyDelta)
            .." mood="..string.format("%.1f",metrics.mood)
            .." unlocked="..table.concat(unlocked,",")
            .." locked="..table.concat(locked,","))
    end
    return out
end

local function radialMenu(playerNum)
    if not getPlayerRadialMenu then return nil end
    return safe("getPlayerRadialMenu",
        function() return getPlayerRadialMenu(playerNum or 0) end,nil)
end

local function displayRadial(menu,playerNum)
    if not menu then return false end
    playerNum=playerNum or 0

    if getPlayerScreenLeft
        and getPlayerScreenTop
        and getPlayerScreenWidth
        and getPlayerScreenHeight then
        local x=getPlayerScreenLeft(playerNum)+getPlayerScreenWidth(playerNum)/2
        local y=getPlayerScreenTop(playerNum)+getPlayerScreenHeight(playerNum)/2
        safe("center radial",function()
            menu:setX(x-menu:getWidth()/2)
            menu:setY(y-menu:getHeight()/2)
            return true
        end,false)
    end

    safe("addToUIManager",
        function() menu:addToUIManager(); return true end,false)
    return true
end

local function dataPair(data)
    data=data or {}
    local pnum=math.max(0,math.floor(num(
        data.playerNum or data.playerIndex,0)))
    local a=getSpecificPlayer
        and safe("getSpecificPlayer",
            function() return getSpecificPlayer(pnum) end,nil)
        or player0()
    local b=resolveSpouse(data.member)
    return a,b,pnum
end

local function addInteractionSlice(menu,data,id)
    local a,b=dataPair(data)
    if not a or not b then return false end
    local ok=S.CanUse(a,b,id)
    if ok then
        local def=S.INTERACTIONS[id]
        menu:addSlice(def.label,nil,function(cbData)
            local aa,bb=dataPair(cbData or data)
            return S.Perform(aa,bb,id)
        end,data)
        return true
    end
    return false
end

local function addLockedHint(menu,data,category)
    local a,b=dataPair(data)
    if not a or not b then return end
    local candidates={}
    for id,def in pairs(S.INTERACTIONS) do
        if def.category==category and id~="intimacy" then
            local ok,why=S.CanUse(a,b,id)
            if not ok then
                candidates[#candidates+1]={
                    id=id,label=def.label,why=why,rank=stageRank(def.minStage)
                }
            end
        end
    end
    table.sort(candidates,function(x,y)
        if x.rank==y.rank then return x.label<y.label end
        return x.rank<y.rank
    end)
    if candidates[1] then
        local c=candidates[1]
        menu:addSlice("Next:\n"..c.label,nil,function()
            local aa,bb=dataPair(data)
            local _,why=S.CanUse(aa,bb,c.id)
            local msg="We need a little more time together first."
            if tostring(why):find("warmth:",1,true) then
                msg="Let's spend some better time together first."
            elseif tostring(why):find("bond:",1,true) then
                msg="I want us to know each other better first."
            elseif tostring(why):find("chemistry:",1,true) then
                msg="I'm not feeling that kind of spark yet."
            elseif why=="build_momentum" then
                msg="Let's not jump ahead. Stay with me for a while."
            end
            say(bb,msg,"spouseB",0,"social.next."..c.id)
            return false,why
        end)
    end
end

function S.OpenCategory(data,category)
    local a,b,pnum=dataPair(data)
    if not a or not b then return false,"pair_missing" end
    local menu=radialMenu(pnum)
    if not menu then return false,"radial_missing" end
    menu:clear()

    local order
    if category=="social" then
        order={"talk","joke","compliment","personal_talk","reassure"}
    elseif category=="affection" then
        order={"comfort_hug","hold_hands","kiss","cuddle"}
    else
        order={"flirt","kiss","make_out"}
    end

    local count=0
    for _,id in ipairs(order) do
        if addInteractionSlice(menu,data,id) then count=count+1 end
    end
    addLockedHint(menu,data,category)
    menu:addSlice("Back",nil,function()
        return S.OpenRelationship(data)
    end)
    displayRadial(menu,pnum)
    return true,"opened:"..category..":"..tostring(count)
end

function S.OpenRelationship(data)
    data=data or {}
    local a,b,pnum=dataPair(data)
    if not a or not b then return false,"pair_missing" end

    data.member=b
    data.playerNum=pnum
    data.playerIndex=pnum

    local menu=radialMenu(pnum)
    if not menu then
        if S._oldOpenRelationship then
            return S._oldOpenRelationship(data)
        end
        return false,"radial_missing"
    end
    menu:clear()

    menu:addSlice("Social",nil,function(cb)
        return S.OpenCategory(cb or data,"social")
    end,data)
    menu:addSlice("Affection",nil,function(cb)
        return S.OpenCategory(cb or data,"affection")
    end,data)
    menu:addSlice("Romance",nil,function(cb)
        return S.OpenCategory(cb or data,"romance")
    end,data)

    local intimateReady=S.CanUse(a,b,"intimacy")
    if intimateReady then
        menu:addSlice("Intimacy",nil,function(cb)
            local aa,bb=dataPair(cb or data)
            return S.Perform(aa,bb,"intimacy")
        end,data)
    end

    menu:addSlice("Our\nBond",nil,function()
        local metrics=S.GetMetrics(a,b)
        say(b,naturalBondLine(metrics),"spouseB",0,
            "social.our_bond")
        S.Status(a,b,true)
        return true
    end)

    local stage=select(1,stageFor(a,b))
    if stage=="lover"
        and S._oldRelationshipAction
        and WolfBond
        and WolfBond.MarriageProgression
        and type(WolfBond.MarriageProgression.GetStatus)=="function" then
        local ms=WolfBond.MarriageProgression.GetStatus(a,b)
        if ms and ms.engaged==true then
            menu:addSlice("Exchange\nVows",nil,function(cb)
                return S._oldRelationshipAction(
                    cb or data,"exchange_vows")
            end,data)
        else
            menu:addSlice("Propose\nMarriage",nil,function(cb)
                return S._oldRelationshipAction(
                    cb or data,"propose_marriage")
            end,data)
        end
    end

    local Wheel=WolfCompanion and WolfCompanion.CommandWheel or nil
    menu:addSlice("Back",nil,function()
        if Wheel and type(Wheel.openFlatCommands)=="function" then
            return Wheel.openFlatCommands(data)
        end
        return false
    end)

    displayRadial(menu,pnum)
    return true,"opened"
end

function S.Install()
    local Wheel=WolfCompanion and WolfCompanion.CommandWheel or nil
    if not Wheel then return false,"wheel_missing" end

    if not S._oldOpenRelationship
        and type(Wheel.openRelationship)=="function"
        and Wheel.openRelationship~=S.OpenRelationship then
        S._oldOpenRelationship=Wheel.openRelationship
    end

    if not S._oldRelationshipAction
        and type(Wheel.issueRelationshipAction)=="function" then
        S._oldRelationshipAction=Wheel.issueRelationshipAction
    end

    if not S._oldOpenAdultIntimacy
        and type(Wheel.openAdultIntimacy)=="function" then
        S._oldOpenAdultIntimacy=Wheel.openAdultIntimacy
    end

    -- Preserve the old exported adult-intimacy function. S.Perform("intimacy")
    -- deliberately delegates back through Wheel.openAdultIntimacy.
    Wheel.openRelationship=S.OpenRelationship

    installEventDefinitions()
    S._installed=true

    print("[TDDUP Social] installed " .. S.VERSION
        .. " wheel=true"
        .. " warmth=true bond=true chemistry=true momentum=true"
        .. " wbrFinalIntimacyGate=true"
        .. " cuddleAnimationOwner=false"
        .. " makeOutAnimationOwner=false")
    return true,"installed"
end

function TDDUP_SocialProgression_Status()
    return S.Status(nil,nil,true)
end

function TDDUP_SocialProgression_Do(id)
    local a=player0()
    local b=resolveSpouse(nil)
    if not a or not b then
        print("[TDDUP Social] DO pair missing")
        return false,"pair_missing"
    end
    local ok,why=S.Perform(a,b,tostring(id or "talk"))
    print("[TDDUP Social] DO id="..tostring(id)
        .." ok="..tostring(ok)
        .." result="..tostring(why))
    return ok,why
end

function TDDUP_SocialProgression_Open()
    return S.OpenRelationship({playerNum=0,playerIndex=0})
end

-- Try immediately because this file sorts very late, then retry at world start
-- in case another runtime initializes the wheel later.
S.Install()
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        S.Install()
        local a=player0()
        local b=resolveSpouse(nil)
        if a and b then S.GetMetrics(a,b) end
    end)
end

print("[TDDUP Social] loaded " .. S.VERSION
    .. " interactions=12"
    .. " social=5 affection=4 romance=2 intimacy=1"
    .. " stageOwner=false"
    .. " consentOwner=false"
    .. " animationOwner=false")
