-- WolfBond Private Platform curation registry v0.1
-- Generated from ZomboLust Beta 0.2.0 config names/tags.
-- This registry intentionally excludes the separate nonsexual Desire affection mod.

require "WolfBondPrivatePlatform/WBP_Config"
WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local Registry = {}

Registry.VERSION = "v0.4-private-animation-quarantine"

Registry.Summary = {
    totalConfigs = 96,
    faceToFace = 48,
    faceToBack = 48,
    regular = 36,
    shy = 24,
    hardcoreDrop = 36,
    pregnancyTagged = 24,
}

Registry.FilterPolicy = {
    desireAnimationsAreSeparate = true,
    dropHardcore = true,
    dropRavageTone = true,
    dropNonHumanProps = true,
    preferFaceToFace = true,
    faceToBackHighGate = true,
    requireBabyCarrySafetyGate = true,
    requireConsentGate = true,
    requirePrivacyGate = true,
}

Registry.Buckets = {
    adult_regular_nonpreg_face_to_back = {
        wolfBondCategory = "adult_regular_nonpregnancy_high_desire",
        enabled = false,
        minDesire = 70,
        minAffinity = 50,
        minPrivacy = 65,
        hygieneWeight = "medium_high",
        tabasCleanup = true,
        dirtyHands = 25,
        oralBrush = false,
        pregnancyPayload = false,
        anatomyProp = true,
        affinity = 1,
        longing = -5,
        happiness = 1,
        stress = -3,
        priority = "high_gate",
        animations = {
            "ZomboLust_ZM0_Back_Grab_R_Fuck_Her01",
            "ZomboLust_ZM0_Back_Le_R_Fuck_Her01",
            "ZomboLust_ZM0_Back_Ly_R_Fuck_Her01",
            "ZomboLust_ZM0_Back_Os_R_Fuck_Her01",
            "ZomboLust_ZM0_Back_Sa_R_Fuck_Her01",
            "ZomboLust_ZM0_Back_So_R_Fuck_Her01",
        },
    },
    adult_regular_nonpreg_face_to_face = {
        wolfBondCategory = "adult_soft_nonpregnancy",
        enabled = true,
        minDesire = 52,
        minAffinity = 30,
        minPrivacy = 55,
        hygieneWeight = "medium",
        tabasCleanup = true,
        dirtyHands = 20,
        oralBrush = false,
        pregnancyPayload = false,
        anatomyProp = true,
        affinity = 2,
        longing = -6,
        happiness = 2,
        stress = -4,
        priority = "preferred",
        animations = {
            "ZomboLust_ZM0_Front_Grab_R_Fuck_Her01",
            "ZomboLust_ZM0_Front_Le_R_Fuck_Her01",
            "ZomboLust_ZM0_Front_Ly_R_Fuck_Her01",
            "ZomboLust_ZM0_Front_Os_R_Fuck_Her01",
            "ZomboLust_ZM0_Front_Sa_R_Fuck_Her01",
            "ZomboLust_ZM0_Front_So_R_Fuck_Her01",
        },
    },
    adult_regular_pregnancy_face_to_back = {
        wolfBondCategory = "adult_pregnancy_capable_high_desire",
        enabled = false,
        minDesire = 75,
        minAffinity = 55,
        minPrivacy = 70,
        hygieneWeight = "medium_high",
        tabasCleanup = true,
        dirtyHands = 30,
        oralBrush = false,
        pregnancyPayload = true,
        anatomyProp = true,
        affinity = 1,
        longing = -7,
        happiness = 1,
        stress = -3,
        priority = "high_gate",
        animations = {
            "ZomboLust_ZM0_Back_Grab_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Back_Le_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Back_Ly_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Back_Os_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Back_Sa_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Back_So_R_Vag_Fuck_Her01",
        },
    },
    adult_shy_manual_contact = {
        wolfBondCategory = "adult_shy_manual_contact",
        enabled = true,
        minDesire = 40,
        minAffinity = 25,
        minPrivacy = 45,
        hygieneWeight = "low_medium",
        tabasCleanup = true,
        dirtyHands = 18,
        oralBrush = false,
        pregnancyPayload = false,
        anatomyProp = false,
        affinity = 1,
        longing = -3,
        happiness = 1,
        stress = -2,
        priority = "soft",
        animations = {
            "ZomboLust_ZM0_Back_Grab_S_Jerk_Off01",
            "ZomboLust_ZM0_Back_Le_S_Jerk_Off01",
            "ZomboLust_ZM0_Back_Ly_S_Jerk_Off01",
            "ZomboLust_ZM0_Back_Os_S_Jerk_Off01",
            "ZomboLust_ZM0_Back_Sa_S_Jerk_Off01",
            "ZomboLust_ZM0_Back_So_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_Grab_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_Le_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_Ly_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_Os_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_Sa_S_Jerk_Off01",
            "ZomboLust_ZM0_Front_So_S_Jerk_Off01",
        },
    },
    adult_soft_pregnancy_face_to_face = {
        wolfBondCategory = "adult_soft_pregnancy_capable",
        enabled = true,
        minDesire = 58,
        minAffinity = 35,
        minPrivacy = 60,
        hygieneWeight = "medium",
        tabasCleanup = true,
        dirtyHands = 25,
        oralBrush = false,
        pregnancyPayload = true,
        anatomyProp = true,
        affinity = 2,
        longing = -8,
        happiness = 2,
        stress = -4,
        priority = "preferred",
        animations = {
            "ZomboLust_ZM0_Front_Grab_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Front_Le_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Front_Ly_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Front_Os_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Front_Sa_R_Vag_Fuck_Her01",
            "ZomboLust_ZM0_Front_So_R_Vag_Fuck_Her01",
        },
    },
    drop_hardcore = {
        wolfBondCategory = "drop",
        enabled = false,
        drop = true,
        reason = "does not fit WolfBond married-couple direction",
        animations = {
            "ZomboLust_ZF0_Back_Grab_H_Her_Plaything01",
            "ZomboLust_ZF0_Back_Le_H_Her_Plaything01",
            "ZomboLust_ZF0_Back_Ly_H_Her_Plaything01",
            "ZomboLust_ZF0_Back_Os_H_Her_Plaything01",
            "ZomboLust_ZF0_Back_Sa_H_Her_Plaything01",
            "ZomboLust_ZF0_Back_So_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_Grab_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_Le_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_Ly_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_Os_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_Sa_H_Her_Plaything01",
            "ZomboLust_ZF0_Front_So_H_Her_Plaything01",
            "ZomboLust_ZM0_Back_Grab_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_Grab_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Back_Le_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_Le_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Back_Ly_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_Ly_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Back_Os_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_Os_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Back_Sa_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_Sa_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Back_So_H_Ravage_Her01",
            "ZomboLust_ZM0_Back_So_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_Grab_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_Grab_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_Le_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_Le_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_Ly_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_Ly_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_Os_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_Os_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_Sa_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_Sa_H_Vag_Ravage_Her01",
            "ZomboLust_ZM0_Front_So_H_Ravage_Her01",
            "ZomboLust_ZM0_Front_So_H_Vag_Ravage_Her01",
        },
    },
    manual_partner_regular = {
        wolfBondCategory = "adult_partner_manual_contact",
        enabled = true,
        minDesire = 45,
        minAffinity = 30,
        minPrivacy = 50,
        hygieneWeight = "medium",
        tabasCleanup = true,
        dirtyHands = 20,
        oralBrush = false,
        pregnancyPayload = false,
        anatomyProp = false,
        affinity = 1,
        longing = -3,
        happiness = 1,
        stress = -2,
        priority = "soft",
        animations = {
            "ZomboLust_ZF0_Back_Grab_R_Finger_Me01",
            "ZomboLust_ZF0_Back_Le_R_Finger_Me01",
            "ZomboLust_ZF0_Back_Ly_R_Finger_Me01",
            "ZomboLust_ZF0_Back_Os_R_Finger_Me01",
            "ZomboLust_ZF0_Back_Sa_R_Finger_Me01",
            "ZomboLust_ZF0_Back_So_R_Finger_Me01",
            "ZomboLust_ZF0_Front_Grab_R_Finger_Me01",
            "ZomboLust_ZF0_Front_Le_R_Finger_Me01",
            "ZomboLust_ZF0_Front_Ly_R_Finger_Me01",
            "ZomboLust_ZF0_Front_Os_R_Finger_Me01",
            "ZomboLust_ZF0_Front_Sa_R_Finger_Me01",
            "ZomboLust_ZF0_Front_So_R_Finger_Me01",
        },
    },
    self_shy_private_drop_or_defer = {
        wolfBondCategory = "defer_private_solo",
        enabled = false,
        defer = true,
        reason = "solo/private actions are not spouse-paired yet",
        animations = {
            "ZomboLust_ZF0_Back_Grab_S_Finger_Herself01",
            "ZomboLust_ZF0_Back_Le_S_Finger_Herself01",
            "ZomboLust_ZF0_Back_Ly_S_Finger_Herself01",
            "ZomboLust_ZF0_Back_Os_S_Finger_Herself01",
            "ZomboLust_ZF0_Back_Sa_S_Finger_Herself01",
            "ZomboLust_ZF0_Back_So_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_Grab_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_Le_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_Ly_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_Os_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_Sa_S_Finger_Herself01",
            "ZomboLust_ZF0_Front_So_S_Finger_Herself01",
        },
    },
}

Registry.QuarantinePolicy = {
    version = "v0.4",
    reason = "animation_asset_not_present_or_quarantined",
    activePlaybackDefault = false,
    keepSourceAudit = true,
}

Registry.Buckets.quarantined_unavailable_animation = {
    wolfBondCategory = "quarantined_unavailable_animation",
    enabled = false,
    drop = true,
    reason = "animation asset not present in this private baseline",
    animations = {},
}

Registry.SourceAnimationToBucket = {}
Registry.AnimationToBucket = {}
Registry.QuarantinedAnimations = {}
Registry.ActiveAnimationIds = {}

local function copyList(src)
    local out = {}
    if type(src) == "table" then
        for i=1,#src do out[#out + 1] = src[i] end
    end
    return out
end

local function contains(list, id)
    if type(list) ~= "table" then return false end
    for i=1,#list do
        if tostring(list[i]) == tostring(id) then return true end
    end
    return false
end

local function quarantineSourcePools()
    if Registry.__quarantineApplied then return end
    Registry.__quarantineApplied = true

    for bucketName, bucket in pairs(Registry.Buckets or {}) do
        if bucketName ~= "quarantined_unavailable_animation" and type(bucket) == "table" then
            local source = copyList(bucket.animations or {})
            bucket.sourceAnimations = bucket.sourceAnimations or source
            bucket.quarantinedAnimations = bucket.quarantinedAnimations or {}

            for i=1,#source do
                local id = tostring(source[i])
                Registry.SourceAnimationToBucket[id] = bucketName
                Registry.QuarantinedAnimations[id] = {
                    bucket = bucketName,
                    reason = Registry.QuarantinePolicy.reason,
                }
                if not contains(bucket.quarantinedAnimations, id) then
                    bucket.quarantinedAnimations[#bucket.quarantinedAnimations + 1] = id
                end
            end

            -- Critical safety rule: bucket.animations is the ACTIVE/random-play pool.
            -- The source names stay under sourceAnimations/quarantinedAnimations for audit only.
            bucket.animations = {}
            bucket.activeAnimationCount = 0
            bucket.animationPlaybackAvailable = false
            if #source > 0 then
                bucket.unavailableReason = Registry.QuarantinePolicy.reason
            end
        end
    end
end

function Registry.RebuildActiveAnimationIndex()
    Registry.AnimationToBucket = {}
    Registry.ActiveAnimationIds = {}
    for bucketName, bucket in pairs(Registry.Buckets or {}) do
        if bucketName ~= "quarantined_unavailable_animation" and type(bucket) == "table" then
            if bucket.animationPlaybackAvailable == true and type(bucket.animations) == "table" then
                for i=1,#bucket.animations do
                    local id = tostring(bucket.animations[i])
                    Registry.AnimationToBucket[id] = bucketName
                    Registry.ActiveAnimationIds[#Registry.ActiveAnimationIds + 1] = id
                end
            end
        end
    end
    return Registry.ActiveAnimationIds
end

function Registry.IsAnimationAvailable(id)
    if not id then return false end
    return Registry.AnimationToBucket[tostring(id)] ~= nil
end

function Registry.IsAnimationQuarantined(id)
    if not id then return false end
    return Registry.QuarantinedAnimations[tostring(id)] ~= nil
end

function Registry.GetQuarantineInfo(id)
    if not id then return nil end
    return Registry.QuarantinedAnimations[tostring(id)]
end

function Registry.GetAvailableAnimationsForBucket(bucketName)
    local bucket = Registry.Buckets and Registry.Buckets[bucketName]
    if not bucket or bucket.animationPlaybackAvailable ~= true then return {} end
    return copyList(bucket.animations or {})
end

function Registry.GetQuarantinedAnimationsForBucket(bucketName)
    local bucket = Registry.Buckets and Registry.Buckets[bucketName]
    if not bucket then return {} end
    return copyList(bucket.quarantinedAnimations or {})
end

function Registry.MarkAnimationAvailable(bucketName, id)
    if not bucketName or not id then return false end
    local bucket = Registry.Buckets and Registry.Buckets[bucketName]
    if not bucket then return false end
    id = tostring(id)

    bucket.animations = bucket.animations or {}
    if not contains(bucket.animations, id) then
        bucket.animations[#bucket.animations + 1] = id
    end

    bucket.animationPlaybackAvailable = true
    bucket.activeAnimationCount = #bucket.animations
    Registry.QuarantinedAnimations[id] = nil
    Registry.AnimationToBucket[id] = bucketName
    if not contains(Registry.ActiveAnimationIds, id) then
        Registry.ActiveAnimationIds[#Registry.ActiveAnimationIds + 1] = id
    end
    return true
end

quarantineSourcePools()
Registry.RebuildActiveAnimationIndex()

Registry.HygieneRules = {
    adult_soft_pregnancy_face_to_face = {
        showerRecommended = true,
        cleanupFlag = "intimacy_body_cleanup",
        dirtyHands = 25,
        oralBrushReset = false,
        residueZones = { "lower_body", "upper_thigh", "chest_optional" },
    },
    adult_regular_pregnancy_face_to_back = {
        showerRecommended = true,
        cleanupFlag = "intimacy_body_cleanup",
        dirtyHands = 30,
        oralBrushReset = false,
        residueZones = { "lower_body", "upper_thigh", "back_optional" },
    },
    adult_regular_nonpreg_face_to_face = {
        showerRecommended = true,
        cleanupFlag = "intimacy_body_cleanup",
        dirtyHands = 20,
        oralBrushReset = false,
        residueZones = { "lower_body", "chest_optional" },
    },
    adult_regular_nonpreg_face_to_back = {
        showerRecommended = true,
        cleanupFlag = "intimacy_body_cleanup",
        dirtyHands = 25,
        oralBrushReset = false,
        residueZones = { "lower_body", "back_optional" },
    },
    adult_shy_manual_contact = {
        showerRecommended = true,
        cleanupFlag = "intimacy_hand_cleanup",
        dirtyHands = 18,
        oralBrushReset = false,
        residueZones = { "hands" },
    },
    manual_partner_regular = {
        showerRecommended = true,
        cleanupFlag = "intimacy_hand_cleanup",
        dirtyHands = 20,
        oralBrushReset = false,
        residueZones = { "hands", "lower_body_optional" },
    },
    oral_soft = {
        showerRecommended = true,
        cleanupFlag = "intimacy_oral_cleanup",
        dirtyHands = 15,
        oralBrushReset = true,
        requireBrushAfter = true,
        residueZones = { "face_optional", "mouth_context" },
    },
}

Registry.Dialogue = {
    during = {
        "Oh God, {partner}...",
        "I missed this.",
        "Don't stop.",
        "God, I love you.",
        "I love when you do that.",
        "So good, {partner}.",
        "You drive me wild when you look at me that way.",
        "Stay with me.",
        "Right there.",
        "I love being close to you.",
        "I've needed you all day.",
        "Come here, {partner}.",
        "You're all I want.",
        "I love you so much.",
        "Don't let go.",
        "I've missed you.",
        "You feel so close.",
        "Keep looking at me.",
        "That's perfect.",
        "I love this with you.",
        "You're beautiful to me.",
        "You're safe with me.",
        "I love how close we are.",
        "Just us.",
        "Stay right here.",
    },
    ending = {
        "I needed that, {partner}.",
        "Only yours.",
        "You're the best.",
        "I love you.",
        "That was exactly what I needed.",
        "Come here. Stay close.",
        "You're everything to me.",
        "I missed us.",
        "That helped more than you know.",
        "I'm glad it's you.",
        "I feel better with you.",
        "Always yours.",
        "That was good for my heart.",
        "Don't go far.",
        "I love being your wife.",
        "I love being your husband.",
        "Hold me a second.",
        "You're my home.",
        "I needed to feel close to you.",
        "That was us. I love us.",
    },
    denied = {
        "Not while we're carrying the baby.",
        "Let's get cleaned up first.",
        "Not here. I need privacy with you.",
        "I'm too tired right now.",
        "I want you, but not like this.",
        "Let's make sure we're safe first.",
    },
}

function Registry.GetBucketNameForAnimationId(id, includeQuarantined)
    if not id then return nil end
    id = tostring(id)
    local active = Registry.AnimationToBucket[id]
    if active then return active end
    if includeQuarantined == true and Registry.SourceAnimationToBucket then
        return Registry.SourceAnimationToBucket[id]
    end
    return nil
end

function Registry.GetBucketForAnimationId(id, includeQuarantined)
    local name = Registry.GetBucketNameForAnimationId(id, includeQuarantined)
    if not name then return nil, nil end
    return name, Registry.Buckets[name]
end

function Registry.GetDialogue(kind)
    kind = kind or "during"
    return Registry.Dialogue[kind] or Registry.Dialogue.during or {}
end


-- FUNCTIONAL_SCENE_GATEWAY_MAPPINGS_v0_5_BEGIN
-- Restores direct-play/private-build animation routing from the older working backup
-- without re-enabling random mature selection. Old donor/source names remain audit aliases only.
Registry.VERSION = "v0.5-functional-scene-gateway-consolidation"

Registry.Buckets.oral_soft = Registry.Buckets.oral_soft or {
    wolfBondCategory = "adult_oral_soft",
    enabled = true,
    minDesire = 50,
    minAffinity = 35,
    minPrivacy = 60,
    hygieneWeight = "high_oral",
    tabasCleanup = true,
    dirtyHands = 15,
    oralBrush = true,
    pregnancyPayload = false,
    anatomyProp = true,
    affinity = 1,
    longing = -4,
    happiness = 1,
    stress = -3,
    priority = "oral",
    animations = {},
}

if Registry.Buckets.adult_regular_pregnancy_face_to_back then
    Registry.Buckets.adult_regular_pregnancy_face_to_back.enabled = true
    Registry.Buckets.adult_regular_pregnancy_face_to_back.priority = "high_gate_direct"
end
if Registry.Buckets.adult_regular_nonpreg_face_to_back then
    Registry.Buckets.adult_regular_nonpreg_face_to_back.enabled = true
    Registry.Buckets.adult_regular_nonpreg_face_to_back.priority = "high_gate_direct"
end

Registry.FunctionalAnimationMappings = {
    { id = "Bond_BJ", sourceId = "Consent_BJ", bucket = "oral_soft" },
    { id = "Bond_Cowgirl", sourceId = "Consent_Cowgirl", bucket = "adult_soft_pregnancy_face_to_face" },
    { id = "Bond_Doggy", sourceId = "Consent_Doggy", bucket = "adult_soft_pregnancy_face_to_face" },
    { id = "Bond_Missionary", sourceId = "Consent_Missionary", bucket = "adult_soft_pregnancy_face_to_face" },
    { id = "Bond_OralDomination", sourceId = "Consent_OralDomination", bucket = "oral_soft" },
    { id = "Bond_SidePaired", sourceId = "Consent_SideFuck", bucket = "adult_soft_pregnancy_face_to_face" },
    { id = "Bond_Tower", sourceId = "Consent_Tower", bucket = "adult_soft_pregnancy_face_to_face" },
    { id = "RoughBond_Doggy", sourceId = "Defeat_Doggy", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_DoggyDomination", sourceId = "Defeat_DoggyDomination", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_KneeBJ", sourceId = "Defeat_KneeBJ", bucket = "oral_soft" },
    { id = "RoughBond_Stand_Paired", sourceId = "Defeat_Stand_Fuck", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_chokedoggy", sourceId = "a_chokedoggy", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_faceplant", sourceId = "a_faceplant", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_hands", sourceId = "a_hands", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_headz", sourceId = "a_headz", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_ontheground", sourceId = "a_ontheground", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_Acrobat_Tone_High", sourceId = "blabla_Acrobat_Tone_High", bucket = "adult_regular_nonpreg_face_to_back" },
    { id = "RoughBond_Acrobat_Tone_Inter", sourceId = "blabla_Acrobat_Tone_Inter", bucket = "adult_regular_nonpreg_face_to_back" },
    { id = "RoughBond_Acrobat_Tone_Low", sourceId = "blabla_Acrobat_Tone_Low", bucket = "adult_regular_nonpreg_face_to_back" },
    { id = "RoughBond_Stand_Paired_Tone_Deep", sourceId = "blabla_Stand_Fuck_Tone_Deep", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_Stand_Paired_Tone_High", sourceId = "blabla_Stand_Fuck_Tone_High", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_Stand_Paired_Tone_Inter", sourceId = "blabla_Stand_Fuck_Tone_Inter", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_Stand_Paired_Tone_Low", sourceId = "blabla_Stand_Fuck_Tone_Low", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_Stand_Paired_Tone_Yonchi", sourceId = "blabla_Stand_Fuck_Tone_Yonchi", bucket = "adult_regular_pregnancy_face_to_back" },
    { id = "RoughBond_all_holes_filled_Tone_High", sourceId = "blabla_all_holes_filled_Tone_High", bucket = "oral_soft" },
    { id = "RoughBond_all_holes_filled_Tone_Inter", sourceId = "blabla_all_holes_filled_Tone_Inter", bucket = "oral_soft" },
    { id = "RoughBond_all_holes_filled_Tone_Low", sourceId = "blabla_all_holes_filled_Tone_Low", bucket = "oral_soft" },
}

Registry.FunctionalSourceAliases = Registry.FunctionalSourceAliases or {}
Registry.FunctionalIdBySource = Registry.FunctionalIdBySource or {}

function Registry.ApplyFunctionalAnimationMappings()
    for _, row in ipairs(Registry.FunctionalAnimationMappings or {}) do
        if row and row.bucket and row.id then
            Registry.MarkAnimationAvailable(row.bucket, row.id)
            local bucket = Registry.Buckets[row.bucket]
            if bucket then
                bucket.allowDirectPlay = true
                bucket.allowSceneDressing = true
                bucket.allowRandom = false
            end
            if row.sourceId then
                Registry.SourceAnimationToBucket[row.sourceId] = row.bucket
                Registry.AnimationToBucket[row.sourceId] = row.bucket
                Registry.QuarantinedAnimations[row.sourceId] = nil
                Registry.FunctionalSourceAliases[row.id] = row.sourceId
                Registry.FunctionalIdBySource[row.sourceId] = row.id
            end
            Registry.QuarantinedAnimations[row.id] = nil
        end
    end
end

local __WolfBondRegistryRebuild_v05 = Registry.RebuildActiveAnimationIndex
function Registry.RebuildActiveAnimationIndex()
    local out = __WolfBondRegistryRebuild_v05()
    if Registry.ApplyFunctionalAnimationMappings then
        for _, row in ipairs(Registry.FunctionalAnimationMappings or {}) do
            if row and row.sourceId and row.bucket then
                Registry.SourceAnimationToBucket[row.sourceId] = row.bucket
                Registry.AnimationToBucket[row.sourceId] = row.bucket
                Registry.QuarantinedAnimations[row.sourceId] = nil
            end
            if row and row.id and row.bucket then
                Registry.AnimationToBucket[row.id] = row.bucket
                Registry.QuarantinedAnimations[row.id] = nil
            end
        end
    end
    return out
end

Registry.ApplyFunctionalAnimationMappings()
Registry.RebuildActiveAnimationIndex()
-- FUNCTIONAL_SCENE_GATEWAY_MAPPINGS_v0_5_END

WolfBondPrivatePlatform.MatureRegistry = Registry
return Registry
