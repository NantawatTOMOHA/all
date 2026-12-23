-- TDDUP HF52 - recovered central relationship gameplay event bridge.
-- Completed gameplay outcomes -> persistent MoodArc pair signals.
-- No movement, pathing, combat, Medical, Relax, timed-action, animation, or UI ownership.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
pcall(require, "TDDUPMoodArc/TDDUP_RelationshipGameplayBridge")

TDDUP = TDDUP or {}
TDDUP.RelationshipEvents = TDDUP.RelationshipEvents or {}
local E = TDDUP.RelationshipEvents
local M = TDDUP.MoodArc
-- Compatibility with HF51 and older callers that used the non-namespaced global.
TDDUPRelationshipEvents = E

E.VERSION = "0.4-hf55-marriage-events"
E.historyLimit = tonumber(E.historyLimit) or 32
E.debug = E.debug == true

-- HF51 safety rule: never arithmetic-probe Java/Kahlua objects inside pcall.
local function num(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local parsed = tonumber(tostring(v))
    if parsed ~= nil then return parsed end
    return fallback
end

local function clamp(v, lo, hi)
    v = num(v, lo) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function nowHours()
    if not getGameTime then return 0 end
    local ok, gt = pcall(getGameTime)
    if not ok or not gt or not gt.getWorldAgeHours then return 0 end
    local okH, h = pcall(function() return gt:getWorldAgeHours() end)
    return okH and (num(h, 0) or 0) or 0
end

-- Canonical IDs allow recovered HF50/HF51 callers to coexist without double-counting
-- the same completed gameplay outcome under historical spelling differences.
E.ALIASES = {
    affection_completed = "affection",
    affection_reassure = "affection",
    affection_comfort_hug = "affection",
    affection_hold_hands = "affection",
    affection_cheek_kiss = "affection",
    production_completed = "production_complete",
    medical_stabilize = "medical_stabilized",
    medical_injury_stabilized = "medical_stabilized",
    medical_revived = "medical_revive",
    shared_memento = "memento_shared",
    separation = "separation_sustained",
    sustained_separation = "separation_sustained",
    separation_started = "separation_sustained",
    combat_protection = "danger_survived",
    shared_danger_survived = "danger_survived",
    family_care_completed = "family_care",
    family_care_success = "family_care",
}

E.DEFINITIONS = {
    social_checkin = {
        cooldownHours = 2,
        actor = { trust=0.45, friendship=0.75, comfort=0.50, security=0.25 },
        partner = { trust=0.45, friendship=0.75, comfort=0.50, security=0.25 },
    },
    social_compliment = {
        cooldownHours = 4,
        actor = { affection=0.25, romance=0.10 },
        partner = { affection=0.75, friendship=0.35, attraction=0.40, comfort=0.25 },
    },
    social_flirt = {
        cooldownHours = 6,
        actor = { affection=0.45, romance=1.25, attraction=0.65, desire=0.40, comfort=0.20 },
        partner = { affection=0.45, romance=1.25, attraction=0.65, desire=0.40, comfort=0.20 },
    },
    shared_quiet_moment = {
        cooldownHours = 3,
        actor = { comfort=1.20, security=0.75, affection=0.40, longing=-0.75, familyStress=-0.25 },
        partner = { comfort=1.20, security=0.75, affection=0.40, longing=-0.75, familyStress=-0.25 },
    },
    relationship_reconnect = {
        cooldownHours = 8,
        actor = { comfort=1.75, security=1.25, trust=0.75, resentment=-1.50, longing=-2.00 },
        partner = { comfort=1.75, security=1.25, trust=0.75, resentment=-1.50, longing=-2.00 },
    },
    relationship_concern_talk = {
        cooldownHours = 8,
        actor = { trust=1.00, comfort=0.75, security=0.50, resentment=-1.25, familyStress=-0.50 },
        partner = { trust=1.00, comfort=0.75, security=0.50, resentment=-1.25, familyStress=-0.50 },
    },
    trait_recognition = {
        cooldownHours = 6,
        actor = { trust=1.5, friendship=2.0, affection=0.75 },
        partner = { trust=1.5, friendship=2.0, affection=0.75 },
    },
    trait_support = {
        cooldownHours = 6,
        actor = { trust=1.25, friendship=1.0, comfort=1.0, gratitude=0.75 },
        partner = { trust=1.25, friendship=1.0, comfort=1.0, gratitude=0.75 },
    },
    affection = {
        cooldownHours = 0.25,
        actor = { affection=0.6, comfort=1.2, security=0.4, resentment=-0.3, intimacyComfort=0.4 },
        partner = { affection=0.6, comfort=1.2, security=0.4, resentment=-0.3, intimacyComfort=0.4 },
    },
    intimacy_completed = {
        cooldownHours = 8,
        actor = { affection=3.0, romance=5.0, desire=3.0, intimacyComfort=5.0, comfort=2.0 },
        partner = { affection=3.0, romance=5.0, desire=3.0, intimacyComfort=5.0, comfort=2.0 },
    },
    medical_stabilized = {
        cooldownHours = 0.05,
        actor = { caregiverBond=1.0, protectiveness=1.0, affection=0.4, survivalReliance=0.4 },
        partner = { trust=2.0, gratitude=2.0, caregiverBond=1.5, recoveryComfort=2.5, security=1.5, resentment=-0.5 },
    },
    medical_revive = {
        cooldownHours = 12,
        actor = { caregiverBond=2.0, protectiveness=2.0, affection=1.0, survivalReliance=1.0 },
        partner = { trust=4.0, gratitude=4.0, caregiverBond=3.0, recoveryComfort=4.0, security=3.0, survivalReliance=2.0, resentment=-1.5 },
    },
    production_complete = {
        cooldownHours = 0.75,
        actor = { friendship=0.3, gratitude=0.2, survivalReliance=0.4 },
        partner = { friendship=0.5, gratitude=1.0, survivalReliance=0.8, comfort=0.3 },
    },
    meal_provided = {
        cooldownHours = 1.5,
        actor = { caregiverBond=0.5, affection=0.3, survivalReliance=0.4 },
        partner = { gratitude=1.5, comfort=1.0, security=0.5, survivalReliance=1.0, affection=0.3 },
    },
    shared_leisure = {
        cooldownHours = 4,
        actor = { comfort=0.8, affection=0.35, security=0.25 },
        partner = { comfort=0.8, affection=0.35, security=0.25 },
    },
    memento_shared = {
        cooldownHours = 72,
        actor = { affection=2.0, comfort=2.0, security=2.0, gratitude=1.0, resentment=-1.0 },
        partner = { affection=2.0, comfort=2.0, security=2.0, gratitude=1.0, resentment=-1.0 },
    },
    rings_together = {
        cooldownHours = 24,
        actor = { security=1.0, affection=0.5, comfort=0.5, longing=-0.5 },
        partner = { security=1.0, affection=0.5, comfort=0.5, longing=-0.5 },
    },
    proposal_accepted = {
        cooldownHours = 168,
        actor = { affection=2.0, romance=3.0, security=2.0, trust=1.0, longing=-1.0 },
        partner = { affection=2.0, romance=3.0, security=2.0, trust=1.0, longing=-1.0, gratitude=1.0 },
    },
    marriage_completed = {
        cooldownHours = 720,
        actor = { affection=3.0, romance=4.0, security=5.0, trust=2.0, comfort=2.0, resentment=-2.0 },
        partner = { affection=3.0, romance=4.0, security=5.0, trust=2.0, comfort=2.0, resentment=-2.0 },
    },
    reunion = {
        cooldownHours = 4,
        actor = { comfort=2.0, affection=1.0, security=2.0, longing=-4.0, resentment=-0.5 },
        partner = { comfort=2.0, affection=1.0, security=2.0, longing=-4.0, resentment=-0.5 },
    },
    separation_sustained = {
        cooldownHours = 8,
        actor = { longing=2.0, security=-1.0, comfort=-0.5, resentment=0.2 },
        partner = { longing=2.0, security=-1.0, comfort=-0.5, resentment=0.2 },
    },
    danger_survived = {
        cooldownHours = 2,
        actor = { trust=1.5, survivalReliance=2.0, protectiveness=1.5, gratitude=0.5, security=1.0 },
        partner = { trust=1.5, survivalReliance=2.0, protectiveness=1.5, gratitude=0.5, security=1.0 },
    },
    family_care = {
        cooldownHours = 0.75,
        actor = { caregiverBond=1.0, affection=0.3, protectiveness=0.4, familyStress=-0.25 },
        partner = { gratitude=1.0, caregiverBond=0.8, affection=0.4, security=0.5, familyStress=-0.25 },
    },
    -- Reserved only. No automatic producer in HF52 until actionable neglect can be proven.
    ignored_critical_concern = {
        cooldownHours = 8,
        actor = { resentment=2.0, trust=-1.0, security=-1.25, comfort=-0.75 },
        partner = { resentment=2.0, trust=-1.0, security=-1.25, comfort=-0.75 },
    },
}
E.Definitions = E.DEFINITIONS
E.Profiles = E.DEFINITIONS

local function canonical(eventName)
    eventName = tostring(eventName or "")
    return E.ALIASES[eventName] or eventName
end

local function pairRecord(a, b)
    if not M or type(M.GetPairRoot) ~= "function" then return nil end
    local ok, pair = pcall(M.GetPairRoot, a, b)
    return ok and pair or nil
end

local function eventState(pair)
    if not pair then return nil end
    pair.relationshipEvents = pair.relationshipEvents or {}
    local s = pair.relationshipEvents
    -- Recover history produced by the late HF50 branch without discarding HF51 state.
    if type(pair.gameplayEvents) == "table" and s.hf52GameplayMigrated ~= true then
        local old = pair.gameplayEvents
        s.lastByKey = s.lastByKey or old.lastByKey or {}
        s.history = s.history or old.history or {}
        s.hf52GameplayMigrated = true
    end
    s.lastByKey = s.lastByKey or {}
    s.history = s.history or {}
    return s
end

local function recentCount(state, eventName, now)
    local count = 0
    for _, rec in ipairs(state and state.history or {}) do
        local id = canonical(rec.event or rec.id)
        local hour = num(rec.hour, now) or now
        if id == eventName and now - hour <= 24 then count = count + 1 end
    end
    return count
end

local function diminishingScale(count)
    if count <= 0 then return 1.00 end
    if count == 1 then return 0.65 end
    if count == 2 then return 0.40 end
    return 0.25
end

local function appendHistory(pair, rec)
    local s = eventState(pair)
    if not s then return end
    s.history[#s.history + 1] = rec
    while #s.history > (num(E.historyLimit, 32) or 32) do table.remove(s.history, 1) end
end

local function applyDeltas(a, b, deltas, eventName, scale, context)
    if not M or type(M.AddPairSignal) ~= "function" then return false end
    local changed = false
    for axis, amount in pairs(deltas or {}) do
        local delta = (num(amount, 0) or 0) * scale
        if math.abs(delta) > 0.0001 then
            local ok, result = pcall(M.AddPairSignal, a, b, axis, delta,
                "relationship_event:" .. eventName .. ":" .. tostring(context and context.reason or "completed"),
                "TDDUPRelationshipEvents")
            if ok and result == true then changed = true end
        end
    end
    return changed
end

function E.Emit(eventName, actor, partner, context)
    local requested = tostring(eventName or "")
    eventName = canonical(requested)
    context = type(context) == "table" and context or {}
    if eventName == "" then return false, "missing_event" end
    if not actor or not partner or actor == partner then return false, "invalid_pair" end
    local def = E.DEFINITIONS[eventName]
    if type(def) ~= "table" then return false, "unknown_event:" .. requested end

    local pairA, pairB = pairRecord(actor, partner), pairRecord(partner, actor)
    if not pairA or not pairB then return false, "missing_pair_record" end
    local stateA, stateB = eventState(pairA), eventState(pairB)
    local now = nowHours()
    local keyPart = tostring(context.cooldownKey or context.kind or "default")
    local cooldownKey = eventName .. ":" .. keyPart
    local last = num(stateA.lastByKey[cooldownKey], -99999) or -99999
    local cooldown = math.max(0, num(context.cooldownHours, def.cooldownHours or 0) or 0)
    if now - last < cooldown then return false, "cooldown" end

    local repeats = recentCount(stateA, eventName, now)
    local scale = diminishingScale(repeats) * clamp(num(context.scale, 1) or 1, 0.25, 2.0)
    local a = applyDeltas(actor, partner, def.actor, eventName, scale, context)
    local b = applyDeltas(partner, actor, def.partner, eventName, scale, context)

    stateA.lastByKey[cooldownKey] = now
    stateB.lastByKey[cooldownKey] = now
    local rec = {
        hour=now, event=eventName, requestedEvent=requested, cooldownKey=cooldownKey,
        scale=scale, repeat24h=repeats,
        reason=tostring(context.reason or "completed"),
        detail=tostring(context.detail or context.kind or ""),
    }
    appendHistory(pairA, rec)
    appendHistory(pairB, rec)
    E.lastEvent = rec

    if M then
        if type(M.ReevaluatePair) == "function" then pcall(M.ReevaluatePair, actor, partner, eventName) end
        local conditionFn = M.DetermineRelationshipCondition or M.UpdateRelationshipCondition
        if type(conditionFn) == "function" then
            pcall(conditionFn, actor, partner, pairA)
            pcall(conditionFn, partner, actor, pairB)
        end
    end
    return a or b, "applied", scale
end

function E.GetCondition(a, b)
    local pair = pairRecord(a, b)
    if not pair then return "connected" end
    local fn = M and (M.DetermineRelationshipCondition or M.UpdateRelationshipCondition) or nil
    if type(fn) == "function" then
        local ok, value = pcall(fn, a, b, pair)
        if ok and value then return tostring(value) end
    end
    return tostring(pair.relationshipCondition or "connected")
end

function E.Recent(a, b, limit)
    local s = eventState(pairRecord(a, b))
    local history = s and s.history or {}
    local out = {}
    limit = math.max(1, math.min(12, math.floor(num(limit, 6) or 6)))
    for i=#history, math.max(1, #history-limit+1), -1 do out[#out+1] = history[i] end
    return out
end

function E.Status(a, b)
    local s = eventState(pairRecord(a, b))
    return {
        version=E.VERSION,
        history=s and s.history or {},
        lastByKey=s and s.lastByKey or {},
        lastEvent=E.lastEvent,
    }
end

print("[TDDUPRelationshipEvents] loaded " .. E.VERSION
    .. " safeNumeric=true eventDriven=true polling=false diminishing24h=true aliases=true")
return E
