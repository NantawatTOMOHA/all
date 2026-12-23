-- namespace, config, defaults, timed action shim
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private

-- TDDUP Companion Core v1.1.0 streamlined Build 42.21 baseline.
-- Stable ownership retained: Follow/Stay/Guard, melee protection, vehicle traversal,
-- equipment/inventory, and inactive-spouse shell safety.
-- Streamlined baseline: no custom injury ledger or incapacitation/rescue state; broad Relax AI is removed.
-- Household actions are one-shot commands owned by TDDUPHousehold while active.
-- Combat/follow authority remains enabled through TDDUPCompanionAuthorityTick.

require "ISUI/ISWorldObjectContextMenu"
pcall(function() require "Vehicles/TimedActions/ISPathFindAction" end)
pcall(function() require "Vehicles/TimedActions/ISEnterVehicle" end)
pcall(function() require "Vehicles/TimedActions/ISExitVehicle" end)

TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.EXPECTED_JAVA_BRIDGE_VERSION = "0.6.4-essential-melee-only"
TDDUPCompanionCore.INTEGRATION_VERSION = "1.1.0-streamlined-household"

P.updatePlayerControlSafety = P.updatePlayerControlSafety

TDDUPCompanionCore.state = TDDUPCompanionCore.state or {
    npc = nil,
    brain = nil,
    tick = 0,
    lastPathTick = -9999,
    lastAttackTick = -9999,
    pathSerial = 0,
    aiClassResolved = false,
    aiClass = false,
    printed = {},
    useAISteer = true,
    usePathActions = true,
    spouseSelfCareEnabled = true,
    
    -- One-shot household task ownership. While true, Core yields Follow/Guard locomotion.
    householdTaskActive = false,
    householdTaskName = nil,

    -- HF63 spouse/player collision safety. The registered spouse may never own
    -- a bump/stagger/fall reaction on the active player.
    spousePlayerCollisionIsolationEnabled = true,
    spousePlayerCollisionClearCount = 0,
    spousePlayerCollisionLastTick = -9999,
    spousePlayerCollisionLastReason = nil,

    spouseNeedDialogueEnabled = true,
    spouseNeedDialogueThreshold = 62,
    spouseNeedDialogueCooldownTicks = 1800,
    -- v28bn: follow-mode need chatter is quiet for mild/moderate survival needs by default.
    -- Severe hunger/thirst/cleanliness still proctors so critical needs are not hidden.
    spouseMuteFollowNeedDialogue = true,
    spouseFollowSevereNeedThreshold = 82,
    lastNeedDialogueTick = -9999,
    lastNeedDialogueKey = nil,
    simulateDamage = false,
    protect = true,
    weapon = nil,
    weaponMode = "melee",     -- melee only; firearm stack is maintenance/inventory only
    firearmItemType = "Base.Pistol",
    weaponFullType = nil,
    weaponSource = "core",
    rulesOfEngagement = "defensive", -- passive | defensive | aggressive

    -- CompanionCore050 safety: no spouse-control switching in this branch.
    -- The inactive/AI body must stay TDDUP-brain-owned until a shadow-needs
    -- guard exists for vanilla needs, TABAS, Nature's Call, hygiene, etc.
    spouseSwitchingDisabled = true,
    dualSpouseSwitchingEnabled = false,
    allowLegacyCompanionSwitching = false,

    -- 0.7.4: automatic local-player control watchdog disabled.
    -- Build 42 marks grapple/BDO animation variables read-only; do not touch them from Lua.
    playerControlSafetyEnabled = false,
    playerControlSafetyTicks = 0,
    playerControlSafetyLastLogTick = -9999,
    playerControlSafetyLastClearTick = -9999,
    playerControlSafetyThresholdTicks = 48,

    -- CompanionCore050 vehicle bridge: restored. Use guarded direct enter/exit and
    -- never enqueue vanilla ISExitVehicle for the IsoPlayer spouse shell.
    vehicleBridgeEnabled = true,
    vehicleBoardingDistance = 6.0,
    vehiclePathRefreshTicks = 44,
    vehicleEnterRetryTicks = 64,
    followerVehicleSeat = -1,
    lastVehiclePathTick = -9999,
    lastVehicleEnterAttemptTick = -9999,
    lastVehicleExitAttemptTick = -9999,
    lastVehicleLogTick = -9999,

    -- Inactive IsoPlayer shell safety only; this is not a medical or injury system.
    deathGuardEnabled = true,
    deathGuardJavaRequiredForHardGuarantee = true,
    deathGuardJavaClassName = "tddup.v28ij.death.TDDUPDeathGuard",
    shellSafetyEnabled = true,
    shellSafetyPasses = 0,
    lastShellSafetyTick = -9999,
    lastShellSafetyReason = nil,

    autoEquipBestAfterGive = true,
    lastTargetId = nil,
    lastThreatInfo = nil,
    firearmSystemsEnabled = false,
    firearmLuaAuthorityEnabled = false,
    firearmCombatAuthorityEnabled = false,
    firearmMaintenanceOnly = true,
    firearmShotMode = "maintenance_only",
    combatMode = "java_companion_melee_node_transplant",      -- 10g: Companion follow + local combat commit
    combatDriver = "java_commit_state_probe",           -- Java owns melee execution
    holdAttackTicks = 18,
    firearmHoldAttackTicks = 30,
    damageDelayTicks = 8,
    firearmDamageDelayTicks = 12,
    firearmDefaultCooldownTicks = 56,
    firearmManualSound = false,
    firearmSoundProfile = "auto", -- auto | pistol | shotgun | suppressed | off
    firearmAimHoldMode = "long", -- normal | long
    firearmStrictAimGate = false,
    firearmNativeOnly = true,
    firearmAimGate = nil,
    firearmMinAimTicks = 120,
    firearmShotMoveTolerance = 0.055,
    firearmShotCancelRangePad = 0.35,
    scriptedCombatDamageDisabled = true,
    nativeCombatOnly = true,
    strippedVanillaCombat = false,
    manualAttackCallsDisabled = true, -- 10g: no Lua attack calls; Java owns melee/tether/follow tuning
    manualFacingDisabled = true,
    manualAimVarsDisabled = true,
    firearmAttackBridgeEnabled = false,
    firearmHoldFireWhenEquipped = true,
    meleeBridgeAttemptAttack = false,
    playerTetherMaxDistance = 3.0,
    combatTetherMaxDistance = 3.65,

    -- HF11 close-protection support role:
    -- Normal combat no longer wakes the Java authority's broad threat selector.
    -- Only zombies already inside the spouse/player protection bubble are eligible,
    -- and local structure edges are treated as hard "do not pursue" boundaries.
    supportCombatEnabled = true,
    supportCombatSelfRadius = 2.25,
    supportCombatPlayerRadius = 2.25,
    supportCombatRetainRadius = 2.75,
    supportCombatMaxAssistDistance = 4.25,
    supportCombatMaxRouteSteps = 6,
    supportTargetZombieRef = nil,

    -- Legacy values remain for the Java strike executor and emergency fallbacks.
    -- They are no longer used as the normal target-acquisition radius in HF11.
    meleeThreatRadius = 6.0,
    meleeEngageMaxDistance = 3.25,
    firearmAimSettleTicks = 120,
    firearmAutoSwapEnabled = false,
    firearmAutoSwapMinDistance = 5.25,
    firearmAutoSwapPreferredMinDistance = 6.25,
    firearmAutoSwapPreferredMaxDistance = 13.5,
    firearmAutoSwapClearanceDistance = 4.75,
    firearmAutoSwapScanStrideTicks = 18,
    firearmAutoSwapHeldScanStrideTicks = 12,
    firearmAutoSwapMaxScanZombies = 48,
    firearmAutoSwapMeleeLockTicks = 120,
    firearmAutoSwapFriendlyLockTicks = 60,
    firearmAutoSwapHordeCount = 3,
    firearmAutoSwapLogEveryTicks = 180,
    firearmOnlyDiagnosticEnabled = false,
    firearmOnlyBypassCompanionMelee = false,
    firearmOnlyDirectTickStride = 9,
    firearmOnlyTargetMaxScanZombies = 24,
    firearmOnlyNoTargetBackoffTicks = 240,
    firearmOnlyNoFirearmBackoffTicks = 360,
    firearmOnlyTargetBackoffTicks = 18,
    firearmOnlyLogEveryTicks = 600,
    firearmSoundDebugTick = -9999,
    attackHoldUntil = -9999,
    attackTemporarilyDroppedNPC = false,
    pendingHit = nil,
    finalizeDeadZombies = false,
    lastCombatDebugTick = -9999,
    lastRelaxDebugTick = -9999,
    lastActionToken = 0,
    useTimedActions = true,


    -- 0.7.19: conservative stuck/fence rescue for the IsoPlayer spouse shell.
    -- This is not pathing ownership; it only nudges an adopted spouse out of a
    -- fence/blocked square after repeated no-progress follow/combat authority ticks.
    stuckRescueEnabled = true,
    stuckRescueNoProgressTicks = 240,
    stuckRescueCooldownTicks = 900,
    stuckRescueMinPlayerDistance = 2.75,
    stuckRescueLastX = nil,
    stuckRescueLastY = nil,
    stuckRescueTicks = 0,
    stuckRescueLastNudgeTick = -9999,

    -- v28hs: Project Remnants traversal donor layer remains disabled for the restored v28gm melee profile.
    -- Keep the table only as an overwrite-safe landing spot for stale live folders.
    smartTraversalEnabled = false,
    smartTraversal = {},
    smartTraversalLastLogTick = -9999,


    -- CompanionCore050 follow catchup: older branches could load before final gameplay env
    -- and leave no visible spouse/menu activity.  Keep manual spawn, but also
    -- run one safe delayed auto-spawn attempt so spouse generation cannot silently fall off.
    autoSpawnOnGameStart = false, -- 0.7.8: disabled; TDDUPMarriageCompanion adopts its created spouse shell
    autoSpawnDelayTicks = 150,
    autoSpawnAttempted = false,
    autoSpawnDone = false,
    lastNoNpcLifecycleLogTick = -9999,
    spawnRequestSerial = 0,

    -- Ground-finisher damage on fallen zombies can be unreliable for the inactive IsoPlayer shell.
    -- After repeated zero-hit finishers, suppress that fallen target briefly so the spouse
    -- backs off, retargets standing threats, or returns to follow instead of standing on it.
    groundSuppress = {},
    lastFollowManualLogTick = -9999,

    -- CompanionCore050: TDDUP no longer owns ROE/follow/combat target arbitration.
    -- Lua remains the spouse lifecycle/menu/vehicle shell; Java owns
    -- Companion-style follow expectations, target choice, and combat cadence.
    useCompanionAuthority = true,
    suppressTDDUPROE = true,
    companionAllowGroundOpportunities = true,
    lastCompanionAuthorityLogTick = -9999,
    lastCompanionAuthorityLogKey = "",
    companionAuthorityQuiet = true,
    companionAuthorityLogEveryTicks = 7200,

    -- 0.1.36a combat-vitality hotfix:
    -- The 0.1.36 public-safe core only woke the Java authority every 6 ticks.
    -- In dense melee that can feel sluggish after a target drops or pathing shifts.
    -- v28hs keeps this melee-only; no firearm fast-path can shorten the stride.
    combatVitalityAuthorityStride = 3,
    firearmAuthorityFastEnabled = false,
    firearmAuthorityActiveStride = 3,


    bridgeRefusedUntilRestart = false,
    showFrameworkDebugContext = false,
    allowDebugTestSpawner = false,
    allowDismissAdoptedSpouse = false,
    showFrameworkStatusText = false,
    showHouseholdTaskFloatingText = false
}
TDDUPCompanionCore.SLIM_LOG = true
