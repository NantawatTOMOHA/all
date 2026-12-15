WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform

WBP.VERSION = "v0.6d-p5f-scene-policy-ras-functional-clothing-guard"

WBP.Config = WBP.Config or {
    Debug = false,

    -- Public fork switch. For your private build this stays false.
    -- Later public family-friendly build can set true to disable mature scene effects.
    PublicFamilyFriendlyMode = false,

    -- Safety
    BlockScenesWhenCarryingBaby = true,
    BlockScenesWithChildActors = true,
    BlockScenesWhenPregnancyLateTerm = false,

    -- Dialogue
    DialogueEnabled = true,
    DialogueDuringScenes = true,
    DialogueEnding = true,
    DialogueChancePercent = 70,
    DialogueMinIntervalMs = 7000,
    DialogueMaxIntervalMs = 14000,
    DialogueFirstLineDelayMs = 2500,
    DialogueUsePairedDialogue = true,
    DialogueRequireCuratedBucket = false,

    -- Bonding/hygiene
    ApplyBondingEffects = true,
    ApplyHygieneEffects = true,
    ApplyDirtyHands = true,
    ApplyHMLOralBrushNeed = true,
    ApplyTABASCleanupFlags = true,

    -- Private medical/fertility item support
    ContraceptiveDurationHours = 24,
    ContraceptiveChanceMultiplier = 0.15,
    CondomReadyDurationHours = 6,
    CondomChanceMultiplier = 0.08,
    LactationAidDurationHours = 24,
    LactationAidMilkBonus = 1,
    -- p5: ZLBF-inspired WolfBond-owned lactation supply rules.
    LactationCapacityUnits = 5.0,
    LactationBottleUnits = 1.0,
    LactationBaseProductionUnitsPerHour = 0.35,
    LactationExpirationHours = 168,
    LactationPostpartumMinimumHours = 240,
    LactationPostpartumInitialMilkUnits = 1.5,
    LactationPostpartumInitialMultiplier = 0.35,
    LactationAidProductionMultiplier = 0.65,
    LactationAidInitialMilkUnits = 0.25,
    LactationAidStimulusMultiplier = 0.75,
    LactationMultiplierDecayPerHour = 0.10,
    HandExpressionMilkCostUnits = 2.0,
    PumpMilkCostUnits = 1.0,
    NursingMilkCostUnits = 1.0,
    HandExpressionStimulusMultiplier = 0.10,
    PumpStimulusMultiplier = 0.20,
    NursingStimulusMultiplier = 0.35,
    AllowLactationAidInduction = true,

    -- Fertility / pregnancy backend replacing Being Female dependency.
    FertilityEnabled = true,
    PregnancyEnabled = true,
    PregnancyDurationDays = 90, -- HF56 single lifecycle clock; 10 in-game days per displayed month
    PregnancyGestationHours = 90 * 24, -- compatibility alias; derived from PregnancyDurationDays
    PregnancyBaseChancePercent = 8,
    PregnancyMinChancePercent = 0,
    PregnancyMaxChancePercent = 38,
    PregnancyDebug = false,


    -- p5f explicit scene policy / insemination lifecycle.
    ScenePolicyEnabled = true,
    InseminationViabilityHours = 72,
    AnalCondomHygieneMultiplier = 0.45,
    VaginalCondomHygieneMultiplier = 0.60,
    SceneFunctionalRasEnabled = true,
    SceneFunctionalRasRestorePrevious = true,

    -- Scene curation / animation safety
    RespectDisabledBuckets = true,
    MinimumSceneMsForEffects = 2500,

    -- v0.5: direct mature animation gateway restored from the older private backup.
    -- Random remains opt-in; public mode can still disable visuals and use implied/no-animation flows.
    AnimationPlaybackEnabled = true,
    DirectAnimationPlaybackEnabled = true,
    RandomAnimationPlaybackEnabled = false,
    BlockUnavailableAnimationIds = true,
    AllowHeuristicSceneBucketFallback = false,
    DialogueRequireCuratedBucket = true,

    -- Optional provider bridge controls.
    OptionalProviderDetectionEnabled = true,
    RedDaysBridgeEnabled = true,
    RedDaysExportToPregnancy = true,
    RedDaysOvulationPregnancyMultiplier = 1.65,
    RedDaysPhasePregnancyMultiplier = 0.35,
    NaturesCallBridgeEnabled = true,
    TABASBridgeEnabled = true,

    -- Public fork behavior: mature mechanics can resolve through gates/effects while visuals stay implied.
    PublicNoAnimationImpliesScene = true,

    -- p3: restore the player-facing context trigger that calls the renamed/sanitized
    -- direct animation IDs through RelationshipCore gates. Random remains disabled.
    EnablePrivateIntimacyContextMenu = true,
    PrivateIntimacyContextMaxRange = 2.75,
    PrivateIntimacyContextRequireNearbyPartner = true,
    PrivateIntimacyContextShowHighDesire = true,
    PrivateIntimacyContextShowDebugForce = false,
    PrivateIntimacyContextShowPrintStatus = true,

}

-- HF56: one authoritative pregnancy duration. Preserve explicit overrides while keeping
-- the older PregnancyGestationHours key synchronized for compatibility callers.
WBP.Config.PregnancyDurationDays = math.max(9, tonumber(WBP.Config.PregnancyDurationDays) or ((tonumber(WBP.Config.PregnancyGestationHours) or (90*24)) / 24))
WBP.Config.PregnancyGestationHours = WBP.Config.PregnancyDurationDays * 24
WBP.Config.PregnancyDaysPerMonth = WBP.Config.PregnancyDurationDays / 9
WBP.Config.PregnancyClockOwner = "WolfBondPrivatePlatform"
WBP.Config.PregnancyBirthOwner = "WolfBondPregnancyFeatureBridge/FamilyBirthActuator"

return WBP
