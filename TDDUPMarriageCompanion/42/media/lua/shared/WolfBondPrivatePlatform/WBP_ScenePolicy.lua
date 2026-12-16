-- WBP_ScenePolicy.lua
-- WolfBond v1.10d18p5f explicit scene policy.
-- One authoritative place for route, pregnancy/insemination, protection,
-- hygiene, mood, and male visual policy. This replaces fragile string guessing.

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform

local P = {}
P.VERSION = "v1.10d18p5f-explicit-scene-policy"

local function copy(t)
    local out = {}
    for k, v in pairs(t or {}) do
        if type(v) == "table" then
            local subt = {}
            for kk, vv in pairs(v) do subt[kk] = vv end
            out[k] = subt
        else
            out[k] = v
        end
    end
    return out
end

local BASE = {
    vaginal_soft = {
        route = "vaginal",
        pregnancyPayload = true,
        inseminationPayload = true,
        condomApplies = true,
        contraceptiveApplies = true,
        condomReducesHygieneRisk = true,
        hygieneRisk = "medium",
        hygieneWeight = "medium",
        dirtyHands = 25,
        oralBrush = false,
        tabasCleanup = true,
        sceneShower = true,
        maleVisual = "RasFunctional",
        rasFunctionalPose = "default",
        anatomyProp = false,
        mood = { affinity = 2, happiness = 2, stress = -4, longing = -6, fatigue = 2 },
        relationship = { affinity = 2, longing = -6 },
    },
    vaginal_hard = {
        route = "vaginal",
        pregnancyPayload = true,
        inseminationPayload = true,
        condomApplies = true,
        contraceptiveApplies = true,
        condomReducesHygieneRisk = true,
        hygieneRisk = "medium_high",
        hygieneWeight = "medium_high",
        dirtyHands = 32,
        oralBrush = false,
        tabasCleanup = true,
        sceneShower = true,
        maleVisual = "RasFunctional",
        rasFunctionalPose = "default",
        anatomyProp = false,
        mood = { affinity = 1, happiness = 1, stress = -3, longing = -7, fatigue = 4 },
        relationship = { affinity = 1, longing = -7 },
    },
    oral = {
        route = "oral",
        pregnancyPayload = false,
        inseminationPayload = false,
        condomApplies = false,
        contraceptiveApplies = false,
        hygieneRisk = "high_oral",
        hygieneWeight = "high_oral",
        dirtyHands = 18,
        oralBrush = true,
        tabasCleanup = true,
        sceneShower = true,
        maleVisual = "RasFunctional",
        rasFunctionalPose = "default",
        anatomyProp = false,
        mood = { affinity = 1, happiness = 1, stress = -2, longing = -4, fatigue = 2 },
        relationship = { affinity = 1, longing = -4 },
    },
    anal = {
        route = "anal",
        pregnancyPayload = false,
        inseminationPayload = false,
        condomApplies = true,
        contraceptiveApplies = false,
        condomReducesHygieneRisk = true,
        hygieneRisk = "high",
        hygieneWeight = "high",
        dirtyHands = 38,
        oralBrush = false,
        tabasCleanup = true,
        sceneShower = true,
        maleVisual = "RasFunctional",
        rasFunctionalPose = "default",
        anatomyProp = false,
        mood = { affinity = 0, happiness = 1, stress = -2, longing = -5, fatigue = 5 },
        relationship = { affinity = 0, longing = -5 },
    },
    manual = {
        route = "manual",
        pregnancyPayload = false,
        inseminationPayload = false,
        condomApplies = false,
        contraceptiveApplies = false,
        hygieneRisk = "low_medium",
        hygieneWeight = "low_medium",
        dirtyHands = 18,
        oralBrush = false,
        tabasCleanup = true,
        sceneShower = true,
        maleVisual = "none",
        anatomyProp = false,
        mood = { affinity = 1, happiness = 1, stress = -2, longing = -3, fatigue = 1 },
        relationship = { affinity = 1, longing = -3 },
    },
    affection = {
        route = "affection",
        pregnancyPayload = false,
        inseminationPayload = false,
        condomApplies = false,
        contraceptiveApplies = false,
        hygieneRisk = "none",
        hygieneWeight = "none",
        dirtyHands = 0,
        oralBrush = false,
        tabasCleanup = false,
        sceneShower = false,
        maleVisual = "none",
        anatomyProp = false,
        mood = { affinity = 1, happiness = 1, stress = -1, longing = -1, fatigue = 0 },
        relationship = { affinity = 1, longing = -1 },
    },
}

local function policy(kind, extra)
    local t = copy(BASE[kind])
    t.policyKind = kind
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end

P.ByAnimationId = {
    -- Soft/vaginal pregnancy-capable scenes.
    Bond_Missionary = policy("vaginal_soft", { label = "Soft face-to-face", rasFunctionalPose = "default" }),
    Bond_Cowgirl = policy("vaginal_soft", { label = "Partner-over", rasFunctionalPose = "sitting" }),
    Bond_Doggy = policy("vaginal_soft", { label = "Rear-facing vaginal", hygieneRisk = "medium_high", hygieneWeight = "medium_high", dirtyHands = 30 }),
    Bond_SidePaired = policy("vaginal_soft", { label = "Side-by-side", rasFunctionalPose = "sitting" }),
    Bond_Tower = policy("vaginal_soft", { label = "Standing/close" }),

    -- Oral / no pregnancy, still hygiene-gated.
    Bond_BJ = policy("oral", { label = "Oral soft" }),
    Bond_OralDomination = policy("oral", { label = "Oral close/high desire", dirtyHands = 22 }),
    RoughBond_KneeBJ = policy("oral", { label = "Oral kneeling high desire", dirtyHands = 24 }),

    -- Higher desire vaginal pregnancy-capable scenes.
    RoughBond_Doggy = policy("vaginal_hard", { label = "High desire rear-facing vaginal", dirtyHands = 34 }),
    RoughBond_DoggyDomination = policy("vaginal_hard", { label = "High desire rear-facing vaginal 2", dirtyHands = 36 }),
    RoughBond_Stand_Paired = policy("vaginal_hard", { label = "High desire standing" }),
    RoughBond_chokedoggy = policy("vaginal_hard", { label = "High desire rear-facing vaginal 3", dirtyHands = 36 }),
    RoughBond_faceplant = policy("vaginal_hard", { label = "High desire faceplant", dirtyHands = 36 }),
    RoughBond_hands = policy("vaginal_hard", { label = "High desire hands", dirtyHands = 34 }),
    RoughBond_headz = policy("vaginal_hard", { label = "High desire head/close", dirtyHands = 34 }),
    RoughBond_ontheground = policy("vaginal_hard", { label = "High desire ground", rasFunctionalPose = "sitting", dirtyHands = 36 }),
    RoughBond_Stand_Paired_Tone_Deep = policy("vaginal_hard", { label = "Standing tone deep" }),
    RoughBond_Stand_Paired_Tone_High = policy("vaginal_hard", { label = "Standing tone high" }),
    RoughBond_Stand_Paired_Tone_Inter = policy("vaginal_hard", { label = "Standing tone inter" }),
    RoughBond_Stand_Paired_Tone_Low = policy("vaginal_hard", { label = "Standing tone low" }),
    RoughBond_Stand_Paired_Tone_Yonchi = policy("vaginal_hard", { label = "Standing tone yonchi" }),

    -- Explicit rear-route/anal category: no pregnancy, condom reduces hygiene risk.
    RoughBond_Acrobat_Tone_High = policy("anal", { label = "Rear-route acrobat high" }),
    RoughBond_Acrobat_Tone_Inter = policy("anal", { label = "Rear-route acrobat inter" }),
    RoughBond_Acrobat_Tone_Low = policy("anal", { label = "Rear-route acrobat low" }),

    -- Mixed/oral-heavy old animation names: no pregnancy in this policy pass.
    RoughBond_all_holes_filled_Tone_High = policy("oral", { label = "Mixed/oral high", hygieneRisk = "high", hygieneWeight = "high", dirtyHands = 30 }),
    RoughBond_all_holes_filled_Tone_Inter = policy("oral", { label = "Mixed/oral inter", hygieneRisk = "high", hygieneWeight = "high", dirtyHands = 30 }),
    RoughBond_all_holes_filled_Tone_Low = policy("oral", { label = "Mixed/oral low", hygieneRisk = "high", hygieneWeight = "high", dirtyHands = 30 }),
}

local function idFromAction(action)
    if not action then return nil end
    if action.animationData then
        if action.animationData.id then return tostring(action.animationData.id) end
        if action.animationData.sourceId then return tostring(action.animationData.sourceId) end
        if action.animationData.animName then return tostring(action.animationData.animName) end
    end
    if action.animation then return tostring(action.animation) end
    return nil
end

function P.Get(animationId)
    if not animationId then return nil end
    return P.ByAnimationId[tostring(animationId)]
end

function P.GetForAction(action)
    return P.Get(idFromAction(action))
end

function P.GetRoute(animationIdOrAction)
    local p = type(animationIdOrAction) == "table" and P.GetForAction(animationIdOrAction) or P.Get(animationIdOrAction)
    return p and p.route or nil
end

function P.CondomApplies(policy)
    return policy and policy.condomApplies == true
end

function P.ContraceptiveApplies(policy)
    return policy and policy.contraceptiveApplies == true
end

function P.PregnancyApplies(policy)
    return policy and policy.pregnancyPayload == true and policy.route == "vaginal"
end

function P.ApplyToBucket(bucket, policy)
    if not bucket or not policy then return bucket end
    bucket.hygieneWeight = policy.hygieneWeight or bucket.hygieneWeight
    bucket.dirtyHands = policy.dirtyHands or bucket.dirtyHands
    bucket.oralBrush = policy.oralBrush == true
    bucket.tabasCleanup = policy.tabasCleanup == true
    bucket.pregnancyPayload = policy.pregnancyPayload == true
    bucket.anatomyProp = policy.anatomyProp == true
    if policy.mood then
        bucket.affinity = policy.mood.affinity or bucket.affinity
        bucket.happiness = policy.mood.happiness or bucket.happiness
        bucket.stress = policy.mood.stress or bucket.stress
        bucket.longing = policy.mood.longing or bucket.longing
    end
    return bucket
end

function P.DebugPrint()
    local n = 0
    for _ in pairs(P.ByAnimationId) do n = n + 1 end
    print("[WolfBondPrivatePlatform] ScenePolicy " .. tostring(P.VERSION) .. " entries=" .. tostring(n))
end

WBP.ScenePolicy = P
print("[WolfBondPrivatePlatform] scene policy loaded " .. tostring(P.VERSION))
return P
