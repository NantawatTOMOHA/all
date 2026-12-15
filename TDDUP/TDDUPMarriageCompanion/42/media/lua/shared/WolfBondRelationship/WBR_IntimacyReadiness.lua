-- HF79: persisted, per-adult readiness and outcome ledger.
-- This is gameplay simulation, not a medical model. Only successful paired
-- action completion advances recovery or climax timers; stop/cancel is inert.
-- MoodArc remains the sole relationship-state owner.
local R = {}
R.VERSION = "HF81-ready-and-outcomes-v1"
R.Config = {
    sceneRecoveryHours = 1.25,
    maleEjaculationRecoveryHours = 8.0,
    femaleClimaxRecoveryHours = 2.0,
    givingOralRecoveryHours = 0.40,
    noClimaxRecoveryHours = 0.75,
    highFatigue = 0.78,
    highStress = 0.82,
    highPanic = 65,
    poorBodyHygiene = 32,
    poorOralHygiene = 32,
    -- Fallback when third-party wash actions do not clear our scene-hygiene
    -- flag; keep hygiene meaningful without creating an endless lockout.
    sceneHygieneHoldHours = 0.5,
    repeatedRequestHours = 2.0,
}
local function num(v, fallback)
    if type(v) == "number" then return v end
    if v == nil then return fallback end
    local n = tonumber(tostring(v))
    return n == nil and fallback or n
end
local function clamp(v, lo, hi)
    v = num(v, lo)
    return math.max(lo, math.min(hi, v))
end
local function hours()
    local ok, t = pcall(function() return getGameTime and getGameTime() end)
    if ok and t and t.getWorldAgeHours then
        local ok2, h = pcall(function() return t:getWorldAgeHours() end)
        if ok2 then return num(h, 0) end
    end
    return 0
end
local function md(actor)
    if not actor or not actor.getModData then return nil end
    local ok, data = pcall(function() return actor:getModData() end)
    if ok and type(data) == "table" then return data end
    return nil
end
function R.Get(actor)
    local root = md(actor)
    if not root then return nil end
    root.TDDUPIntimacyReadiness = root.TDDUPIntimacyReadiness or {
        arousal=50, recoveryUntil=0, ejaculateUntil=0, climaxUntil=0,
        completed=0, lastClimaxHour=-9999, lastSceneHour=-9999,
    }
    return root.TDDUPIntimacyReadiness
end
local function female(actor)
    if not actor or not actor.isFemale then return false end
    local ok, yes = pcall(function() return actor:isFemale() end)
    return ok and yes == true
end
local function routeOf(animation)
    local id = type(animation) == "table" and animation.id or animation
    local ok, P = pcall(require, "WolfBondPrivatePlatform/WBP_ScenePolicy")
    if ok and P and P.Get then
        local policy = P.Get(id)
        if policy and policy.route then return tostring(policy.route), policy end
    end
    local okT, T = pcall(require, "WolfBondRelationship/WBR_AnimationTaxonomy")
    if okT and T and T.Get then
        local taxonomy = T.Get(animation)
        if taxonomy and taxonomy.category == "ContactHeavy" then return "oral" end
        if taxonomy and taxonomy.category == "RearRoute" then return "anal" end
        if taxonomy and taxonomy.internal == true then return "vaginal" end
    end
    return "unknown", nil
end
function R.IsSexual(animation)
    local route = routeOf(animation)
    return route == "oral" or route == "vaginal" or route == "anal" or route == "manual"
end
function R.Check(actor, ctx, animation, role)
    if not R.IsSexual(animation) then return nil end
    role = tostring(role or "receiver")
    local s = R.Get(actor)
    if not s then return role .. "_readiness_unavailable" end
    local now = hours()
    if (num(s.ejaculateUntil, 0) or 0) > now and not female(actor) then
        return role .. "_ejaculation_recovery"
    end
    if (num(s.climaxUntil, 0) or 0) > now then return role .. "_climax_recovery" end
    if (num(s.recoveryUntil, 0) or 0) > now then return role .. "_rest_needed" end
    ctx = ctx or {}
    if num(ctx.fatigue, 0) >= R.Config.highFatigue then return role .. "_too_tired" end
    if num(ctx.stress, 0) >= R.Config.highStress then return role .. "_too_stressed" end
    if num(ctx.panic, 0) >= R.Config.highPanic then return role .. "_too_panicked" end
    if ctx.anySoilage == true and now - num(s.lastSceneHour, -9999) < R.Config.sceneHygieneHoldHours then
        return role .. "_needs_wash"
    end
    if num(ctx.bodyHygieneScore, 70) <= R.Config.poorBodyHygiene then return role .. "_needs_wash" end
    local route = routeOf(animation)
    if route == "oral" and num(ctx.oralHygiene, 70) <= R.Config.poorOralHygiene then
        return role .. "_needs_brush"
    end
    return nil
end
function R.ChanceModifier(actor)
    local s = R.Get(actor)
    if not s then return 0 end
    return clamp((num(s.arousal, 50) - 50) * 0.17, -8, 8)
end
local DIALOGUE = {
    ejaculation_recovery = {"Give me a while to recover.", "I'd like to, but I need more time."},
    climax_recovery = {"I need a little time to myself.", "Can we take it slower for now?"},
    rest_needed = {"Can we rest together first?", "Give me a moment to catch my breath."},
    too_tired = {"I'm worn out. Could we rest first?", "I need sleep more than anything tonight."},
    too_stressed = {"My mind isn't there right now.", "Can we settle down together first?"},
    too_panicked = {"Not while we're still in danger.", "I can't relax right now."},
    needs_wash = {"Let's get cleaned up first.", "After a wash, maybe."},
    needs_brush = {"Let's freshen up first.", "Could we brush our teeth first?"},
    soiled = {"Let's get cleaned up first."},
    heavy_grime = {"I'd rather we wash up first."},
    body_grime = {"A shower first, please."},
    dirty_hands = {"Let's clean our hands first."},
    unsafe_hands = {"Not with those hands. Wash first."},
    oral_hygiene = {"Let's freshen up first."},
    consent_roll_failed = {"Not right now, love.", "I'm not in the mood just yet.", "How about we just stay close for now?"},
    receiver_desire = {"I'm not feeling ready for that.", "Let's just be together a while."},
    desire_gap = {"That's a little more than I'm comfortable with right now."},
}
function R.RefusalDialogue(eval)
    local reasons = eval and eval.reasons or {}
    local reason = tostring(reasons[1] or "consent_roll_failed")
    local key = reason:gsub("^initiator_", ""):gsub("^receiver_", "")
    if key:find("receiver_desire", 1, true) then key = "receiver_desire" end
    if key:find("desire_gap", 1, true) then key = "desire_gap" end
    local variants = DIALOGUE[key] or DIALOGUE.consent_roll_failed
    local n = #variants
    local idx = n == 1 and 1 or (ZombRand and (ZombRand(n) + 1) or math.random(n))
    return variants[idx], reason
end
local function mood(actor, partner, axis, value, why)
    if not actor or not partner then return end
    local m = TDDUP and TDDUP.MoodArc
    if m and type(m.AddPairSignal) == "function" then
        pcall(function()
            m.AddPairSignal(actor, partner, axis, value, why, "WolfBondRelationshipShim")
        end)
    end
end
function R.OnRefusal(initiator, receiver, eval)
    local reason = tostring(eval and eval.reasons and eval.reasons[1] or "")
    -- An initiator being physically unable to continue is not a refusal by the partner.
    if reason:find("^initiator_") then return end
    local s = R.Get(receiver)
    if not s then return end
    local now = hours()
    local repeated = num(s.lastRefusalHour, -9999) > now - R.Config.repeatedRequestHours
    s.lastRefusalHour = now
    mood(initiator, receiver, "comfort", -0.6, "intimacy_refused")
    mood(initiator, receiver, "longing", 0.7, "intimacy_refused")
    -- A boundary being respected slightly builds trust, without converting the
    -- actual decline into a positive intimacy event.
    mood(receiver, initiator, "trust", 0.2, "intimacy_boundary_respected")
    if repeated then
        -- Only persistent pressure is penalized as disrespectful, not saying no.
        mood(receiver, initiator, "trust", -0.8, "intimacy_persistent_pressure")
        mood(receiver, initiator, "resentment", 1.2, "intimacy_persistent_pressure")
    end
end
local function roll(chance)
    chance = clamp(chance, 0, 98)
    if ZombRand then return ZombRand(10000) < math.floor(chance * 100) end
    return math.random() * 100 < chance
end
local function context(actor)
    local ok, Scanner = pcall(require, "WolfBondRelationship/WBR_ContextScanner")
    if ok and Scanner and Scanner.Scan then
        local good, data = pcall(Scanner.Scan, actor)
        if good and data then return data end
    end
    return {}
end
-- Keep benefits tangible in ordinary PZ moodles as well as MoodArc.
-- Feature-detect every B42 setter; never assume an optional Stats API exists.
local function adjustStat(obj, getterName, setterName, delta, lo, hi)
    if not obj or obj[getterName] == nil or obj[setterName] == nil then return end
    local ok, old = pcall(obj[getterName], obj)
    if not ok then return end
    local current = num(old)
    if not current then return end
    pcall(obj[setterName], obj, clamp(current + delta, lo, hi))
end
local function applyWellbeing(actor, climax)
    if not actor then return end
    if actor.getStats then
        local ok, stats = pcall(function() return actor:getStats() end)
        if ok and stats then
            adjustStat(stats, "getStress", "setStress", climax and -0.055 or -0.030, 0, 1)
            adjustStat(stats, "getFatigue", "setFatigue", 0.020, 0, 1)
            adjustStat(stats, "getBoredom", "setBoredom", -4, 0, 100)
        end
    end
    if actor.getBodyDamage then
        local ok, body = pcall(function() return actor:getBodyDamage() end)
        if ok and body then
            adjustStat(body, "getUnhappynessLevel", "setUnhappynessLevel", climax and -6 or -3, 0, 100)
        end
    end
end

local function updateActor(actor, now, climax, route, role, stress)
    local s = R.Get(actor)
    if not s then return end
    s.completed = num(s.completed, 0) + 1
    s.lastSceneHour = now
    s.lastOutcome = (climax and "climax" or "no_climax")
    s.lastRole = role
    s.lastRoute = route
    local recovery = R.Config.sceneRecoveryHours + clamp(stress, 0, 1) * 0.5
    if route == "oral" and role == "giver" then recovery = R.Config.givingOralRecoveryHours end
    if not climax then recovery = math.min(recovery, R.Config.noClimaxRecoveryHours) end
    s.recoveryUntil = math.max(num(s.recoveryUntil, 0), now + recovery)
    if climax then
        s.lastClimaxHour = now
        if female(actor) then
            s.climaxUntil = now + R.Config.femaleClimaxRecoveryHours
        else
            s.ejaculateUntil = now + R.Config.maleEjaculationRecoveryHours
        end
        s.arousal = clamp(num(s.arousal, 50) - 40, 0, 100)
    else
        local amount = (route == "oral" and role == "giver") and 15 or 12
        s.arousal = clamp(num(s.arousal, 50) + amount, 0, 100)
    end
end
R.completedTokens = R.completedTokens or {}
R.completedTokenOrder = R.completedTokenOrder or {}
function R.OnCompleted(actors, policy, sceneToken)
    if type(actors) ~= "table" or #actors < 2 then return nil end
    -- The paired action has two Perform callbacks; accept exactly one result
    -- even if two independent optional adapters try to resolve it.
    if type(sceneToken) == "string" and sceneToken ~= "" then
        if R.completedTokens[sceneToken] then return R.completedTokens[sceneToken] end
    end
    local route = policy and tostring(policy.route or "") or ""
    if route ~= "vaginal" and route ~= "anal" and route ~= "oral" and route ~= "manual" then return nil end
    local now = hours()
    local male, femaleActor
    for _, actor in ipairs(actors) do
        if female(actor) then femaleActor = femaleActor or actor else male = male or actor end
    end
    local maleOrgasm, femaleOrgasm = false, false
    local femaleReceivingOral = policy and policy.femaleReceivesOral == true
    local maleReceivingOral = route == "oral" and not femaleReceivingOral
    if male then
        local s, ctx = R.Get(male), context(male)
        local base = route == "vaginal" and 73 or route == "anal" and 62 or route == "manual" and 58 or (maleReceivingOral and 86 or 0)
        if base > 0 then
            maleOrgasm = roll(base + (num(s and s.arousal, 50) - 50) * 0.16
                - num(ctx.fatigue, 0) * 16 - num(ctx.stress, 0) * 12)
        end
    end
    if femaleActor then
        local s, ctx = R.Get(femaleActor), context(femaleActor)
        local base = route == "vaginal" and 37 or route == "anal" and 18 or route == "manual" and 30 or (femaleReceivingOral and 68 or 0)
        if base > 0 then
            femaleOrgasm = roll(base + (num(s and s.arousal, 50) - 50) * 0.18
                - num(ctx.fatigue, 0) * 12 - num(ctx.stress, 0) * 10)
        end
    end
    for _, actor in ipairs(actors) do
        local f = female(actor)
        local climax
        if f then climax = femaleOrgasm else climax = maleOrgasm end
        local giver = route == "oral" and ((femaleReceivingOral and not f) or (maleReceivingOral and f))
        local ctx = context(actor)
        updateActor(actor, now, climax, route, giver and "giver" or "receiver", num(ctx.stress, 0))
        applyWellbeing(actor, climax)
    end
    local result = { route=route, maleClimax=maleOrgasm, femaleClimax=femaleOrgasm,
        hour=now, sceneToken=tostring(sceneToken or ""),
        bothSatisfied=maleOrgasm and femaleOrgasm }
    if type(sceneToken) == "string" and sceneToken ~= "" then
        R.completedTokens[sceneToken] = result
        R.completedTokenOrder[#R.completedTokenOrder + 1] = sceneToken
        if #R.completedTokenOrder > 128 then
            local oldest = table.remove(R.completedTokenOrder, 1)
            R.completedTokens[oldest] = nil
        end
    end
    print("[TDDUP HF81 Readiness] completed route=" .. route
        .. " maleClimax=" .. tostring(maleOrgasm)
        .. " femaleClimax=" .. tostring(femaleOrgasm)
        .. " recovery=tracked")
    return result
end
function R.GetStatus(actor)
    local s = R.Get(actor)
    if not s then return nil end
    local now = hours()
    return {
        arousal=num(s.arousal, 50),
        restHours=math.max(0,num(s.recoveryUntil,0)-now),
        ejaculationHours=math.max(0,num(s.ejaculateUntil,0)-now),
        climaxHours=math.max(0,num(s.climaxUntil,0)-now),
        lastOutcome=s.lastOutcome,
    }
end
return R
