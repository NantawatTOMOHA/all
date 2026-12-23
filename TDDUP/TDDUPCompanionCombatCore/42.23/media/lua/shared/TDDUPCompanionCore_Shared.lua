-- TDDUP Companion Combat Core 0.6.2
-- Shared constants for the clean spouse companion combat foundation.

TDDUPCompanionCore = TDDUPCompanionCore or {}

TDDUPCompanionCore.MOD_ID = "TDDUPCompanionCombatCore"
TDDUPCompanionCore.TAG = "[TDDUP CompanionCore]"

TDDUPCompanionCore.DEFAULT_NAME = {
    forename = "Alex",
    surname = "Companion"
}

TDDUPCompanionCore.DEFAULTS = {
    followDistance = 2.70,
    repathDistance = 2.8,
    teleportDistance = 35.0,
    playerTetherMaxDistance = 2.75,
    combatTetherMaxDistance = 999.0, -- 10g: TDDUP tether suppressed; Java CompanionAuthority owns combat/follow
    combatHardBreakTetherDistance = 999.0,
    combatTaskTetherGraceDistance = 999.0,

    protectRadius = 5.0,
    defensiveProtectRadius = 5.75,
    aggressiveProtectRadius = 9.0,
    guardProtectRadius = 5.0,
    leaderDangerRadius = 1.50,
    leaderCriticalRadius = 0.75,
    leaderTargetBonus = 2.75,
    leaderDangerBonus = 1.25,
    leaderCriticalBonus = 2.25,
    memberTargetBonus = 2.00,
    targetStickinessHysteresis = 1.35,
    groundRetargetSuppressTicks = 90,
    groundFailedIgnoreTicks = 60,
    maxZombiesPerCombatScan = 160,

    attackRange = 1.45,
    meleeWeaponAttackRange = 2.75,
    meleeThreatRadius = 7.5,
    meleeEngageMaxDistance = 6.00,
    firearmAttackRange = 0.0,
    firearmMaxRange = 0.0,
    attackCooldownTicks = 32,
    pathRefreshTicks = 16,

    aiSteerSpeedWalk = 0.046,
    aiSteerSpeedRun = 0.088,
    aiSteerSpeedSprint = 0.116,
    followRunDistance = 3.40,
    followSprintDistance = 999.0, -- 10g: disable manual sprint-follow; authority can run but not sprint in place
    followPathOnlyDistance = 6.00,
    combatBreakTetherWhenPlayerRuns = 5.75,
    combatBreakTetherHordeDistance = 5.50,

    directCombatDamage = 0.42,
    firearmCombatDamage = 0.0,
    firearmDamageScale = 0.0,

    -- CompanionCore050: Java bridge owns local follow/combat; vehicle boarding restored with guards; katana is default.
    -- No Lua AttemptAttack, no scripted damage, no manual firearm sound, and no active spouse firearm combat.
    firearmStrictAimGate = false,
    firearmAimSettleTicks = 120,
    firearmShotMoveTolerance = 0.055,
    firearmShotCancelRangePad = 0.35,
}
