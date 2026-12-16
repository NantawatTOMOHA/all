-- TDDUP Mood Arc Integration compatibility shim
-- Provides the old WolfBondRelationship require path as a safe, small facade.
-- It does not start private scenes, adult content, animations, UI, or pathing.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.Config = WolfBondRelationship.Config or {}
local Config = WolfBondRelationship.Config

Config.Version = Config.Version or 3.0
Config.Debug = Config.Debug == true
Config.UpdateIntervalMinutes = tonumber(Config.UpdateIntervalMinutes) or 10

Config.StartingAffinity = tonumber(Config.StartingAffinity) or 50
Config.MinAffinity = 0
Config.MaxAffinity = 100

Config.DesireWeights = Config.DesireWeights or {
    Physical = 0.10,
    Health = 0.15,
    Mood = 0.15,
    BodyHygiene = 0.10,
    HandHygiene = 0.05,
    OralHygiene = 0.05,
    Affection = 0.20,
    Longing = 0.10,
    Trust = 0.10
}

Config.ConsentWeights = Config.ConsentWeights or {
    TargetDesire = 0.25,
    InitiatorTrust = 0.20,
    TargetAffinity = 0.20,
    TargetMood = 0.15,
    ContextSafety = 0.20
}

Config.LongingGainPerHourSeparated = tonumber(Config.LongingGainPerHourSeparated) or 0.02
Config.LongingDecayPerHourTogether = tonumber(Config.LongingDecayPerHourTogether) or 0.20

-- HF56: restore the configuration contract expected by the surviving WBR gate/scorer modules.
-- The mature PrivatePlatform remains authoritative for scene hygiene/fertility outcomes; these
-- compatibility defaults therefore gate readiness without creating a second medical/fertility owner.
Config.MinimumIntimacyStage = Config.MinimumIntimacyStage or "lover"

Config.Hygiene = Config.Hygiene or {
    HardDenyBodyGrime = 80,
    HardDenyZombieHandDirt = 1,
    ContactHardDenyOralHygieneBelow = 30,
    ContactHardDenyLastBrushHoursAbove = 48,
    ContactHardDenyHandDirt = 75,
    ContactHardDenyBodyGrime = 80,
    RearRouteHardDenyBodyGrime = 65,
    RearRouteHardDenyHandDirt = 60,
}

Config.AnimationGate = Config.AnimationGate or {
    DesireGapNoPenalty = 15,
    DesireGapModerate = 25,
    DesireGapStrong = 35,
    Categories = {
        AffectionComfort = { minReceiverDesire=10, minAffinity=20, minChance=20 },
        SoftInternal     = { minReceiverDesire=45, minAffinity=55, minChance=45 },
        ContactHeavy     = { minReceiverDesire=50, minAffinity=55, minChance=50 },
        RoughInternal    = { minReceiverDesire=65, minAffinity=65, minChance=60 },
        RearRoute        = { minReceiverDesire=70, minAffinity=70, minChance=65 },
        SoloPrivate      = { minReceiverDesire=0,  minAffinity=0,  minChance=0  },
        Unknown          = { minReceiverDesire=50, minAffinity=55, minChance=50 },
    }
}

Config.RedDays = Config.RedDays or {
    Enabled = true,
    ApplyOnlyToFemalesUnlessRedDaysAffectsAllGenders = true,
    RedPhaseMultiplier = 0.65,
    OvulationBonus = 0.05,
    PMSMaxPenalty = 0.15,
    LeakPenalty = 0.20,
    RedPhaseUTIMultiplier = 1.5,
    LeakUTIMultiplier = 2.0,
    OvulationPregnancyAttemptMultiplier = 1.0,
}

-- PrivatePlatform/ScenePolicy owns current mature-scene hygiene and fertility effects.
-- Keep legacy WBR outcome tables safe/no-op so enabling Gatekeeper cannot double-apply them.
Config.HealthRisk = Config.HealthRisk or {
    BaseUTI = {
        AffectionComfort={receiver=0,initiator=0}, SoftInternal={receiver=0,initiator=0},
        ContactHeavy={receiver=0,initiator=0}, RoughInternal={receiver=0,initiator=0},
        RearRoute={receiver=0,initiator=0}, SoloPrivate={receiver=0,initiator=0}, Unknown={receiver=0,initiator=0},
    },
    BaseSepsisFemale = {
        AffectionComfort=0, SoftInternal=0, ContactHeavy=0, RoughInternal=0, RearRoute=0, SoloPrivate=0, Unknown=0,
    },
    HygieneImpact = {
        AffectionComfort={body=0,hand=0,oral=0}, SoftInternal={body=0,hand=0,oral=0},
        ContactHeavy={body=0,hand=0,oral=0}, RoughInternal={body=0,hand=0,oral=0},
        RearRoute={body=0,hand=0,oral=0}, SoloPrivate={body=0,hand=0,oral=0}, Unknown={body=0,hand=0,oral=0},
    }
}

Config.PregnancyBridge = Config.PregnancyBridge or {
    Enabled = false, -- WolfBondPrivatePlatform/WBP_Fertility is authoritative in TDDUP.
    EventName = "WolfBond_ConceptionSignal",
    MalePotentialMinimum = 0,
    AnimationFactor = {
        AffectionComfort=0, SoftInternal=0, ContactHeavy=0, RoughInternal=0, RearRoute=0, SoloPrivate=0, Unknown=0,
    }
}

function WolfBondRelationship.WorldAgeHours()
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local ok, value = pcall(function() return getGameTime():getWorldAgeHours() end)
        if ok and tonumber(value) then return tonumber(value) end
    end
    return 0
end

function WolfBondRelationship.RollPercent(chance)
    chance = WolfBondRelationship.Clamp(tonumber(chance) or 0, 0, 100)
    local roll = ZombRand and ZombRand(10000) / 100 or (math.random() * 100)
    return roll < chance, roll
end

local STAGE_RANK = {
    survivor=1, stranger=1, acquaintance=2, friend=3, close_friend=4, romantic_interest=5, lover=6, spouse=7, estranged=0
}

function WolfBondRelationship.GetRelationshipStage(a, b)
    local M = TDDUP and TDDUP.MoodArc or nil
    local pair = M and M.GetPairRoot and M.GetPairRoot(a, b) or nil
    if M and M.DetermineStage and pair then
        local ok, stage = pcall(M.DetermineStage, a, b, pair)
        if ok and stage then return tostring(stage), pair end
    end
    if pair then return tostring(pair.relationshipStage or pair.stage or "survivor"), pair end
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local ok, active = pcall(WolfBond.BondIdentity.getActivePairRecord)
        if ok and active then return "spouse", active end
    end
    return "survivor", pair
end

function WolfBondRelationship.StageAtLeast(stage, minimum)
    local M = TDDUP and TDDUP.MoodArc or nil
    if M and M.StageRank then
        local okA, a = pcall(M.StageRank, stage)
        local okB, b = pcall(M.StageRank, minimum)
        if okA and okB then return (tonumber(a) or 0) >= (tonumber(b) or 0) end
    end
    return (STAGE_RANK[tostring(stage or "")] or 0) >= (STAGE_RANK[tostring(minimum or "")] or 0)
end

function WolfBondRelationship.Clamp(value, minValue, maxValue)
    value = tonumber(value) or 0
    minValue = tonumber(minValue) or 0
    maxValue = tonumber(maxValue) or 100
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

function WolfBondRelationship.DebugPrint(message)
    if WolfBondRelationship.Config and WolfBondRelationship.Config.Debug then
        print("[WolfBondRelationship/TDDUPShim] " .. tostring(message))
    end
end

return WolfBondRelationship
