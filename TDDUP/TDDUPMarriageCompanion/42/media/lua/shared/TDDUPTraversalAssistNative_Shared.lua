TDDUPTraversalAssistNative = TDDUPTraversalAssistNative or {}

TDDUPTraversalAssistNative.MOD_ID = "TDDUPTraversalAssistNative"
TDDUPTraversalAssistNative.VERSION = "0.3.7-perf05-neutral-handoff-follow-lease+v28hy"
TDDUPTraversalAssistNative.TAG = "[TDDUP NativeTraversal]"

TDDUPTraversalAssistNative.Config = TDDUPTraversalAssistNative.Config or {}

local function default(key, value)
    if TDDUPTraversalAssistNative.Config[key] == nil then
        TDDUPTraversalAssistNative.Config[key] = value
    end
end

default("enabled", true)
default("debug", false)
default("loadBannerEnabled", false)
default("hardPlayerSafetyLock", true)
default("followOnly", true)
default("tickStride", 3)

-- Native traversal gates.
default("nativeDoorOpenEnabled", true)
default("nativeWindowEnabled", true)
default("nativeWindowOpenEnabled", true)
default("nativeLowFenceEnabled", false)
default("nativeTallFenceEnabled", true)
default("stairsPathRefreshEnabled", true)

-- Keep normal running/follow ownership intact; assist only acts near a relevant obstacle.
default("maxAssistDistance", 7.0)
default("maxObstacleApproachDistance", 2.35)
default("recentPlayerEventTicks", 260)
default("attemptCooldownTicks", 18)
default("pathRefreshCooldownTicks", 9)
default("doorExitHandbackEnabled", true)
default("doorExitReacquireEnabled", true)
default("doorExitReacquireDistance", 3.5)
default("doorExitReacquireStuckTicks", 12)
default("doorExitReacquireWindowTicks", 240)
default("doorEventClearWhenOpen", true)
default("doorCrossingPathRefreshTicks", 48)
default("doorEventMaxPlayerDrift", 6.0)
default("postTraversalFollowHoldTicks", 12)
default("eventApproachDoorEnabled", false)
default("eventApproachWindowEnabled", false)
default("eventApproachTallFenceEnabled", true)
default("localDoorOpenAssistEnabled", true)
default("localWindowAssistEnabled", false)
default("allowBroadDoorObjectScan", false)
default("allowBroadWindowObjectScan", false)

-- v0.2.7: local indoor obstacle probing is conservative.  The add-on reacts to
-- player-confirmed crossings, while direct local probing only keeps tall-fence
-- native follow alive.
default("immediateObstacleAssistEnabled", false)
default("immediateTallFenceAssistEnabled", true)
default("nativeWindowFrameClimbEnabled", false)
default("doorAttemptCooldownTicks", 90)
default("windowAttemptCooldownTicks", 90)
default("crouchStuckRecoveryEnabled", true)
default("crouchStuckTicks", 90)
default("visualCrouchStuckRecoveryEnabled", true)
default("visualCrouchStuckTicks", 75)

-- Broken-window safety.
default("windowGlassSafetyEnabled", true)
default("windowAutoRemoveBrokenGlass", true)
default("windowBlockUnsafeBrokenGlass", true)

-- Tall fence only fallback placement. Door/window/counter teleport remains disabled.
default("tallFenceFinishAssistEnabled", false)
default("tallFenceFinishDelayTicks", 240)
default("tallFenceFinishMaxDistance", 4.0)
default("tallFenceFallbackRequireStuck", true)
default("tallFenceFallbackStuckTicks", 180)
default("tallFenceFinishDeadlineTicks", 260)
default("outdoorRescueAfterTallFenceEvent", false)

-- Outdoor catch-up rescue after failed tall-fence/window traversal or interior-exit stuck.
default("outdoorRescueEnabled", true)
default("outdoorRescueMinDistance", 12.0)
default("outdoorRescueInteriorMinDistance", 7.5)
default("outdoorRescueStuckTicks", 120)
default("outdoorRescueCooldownTicks", 180)
default("outdoorRescueRearMinTiles", 5)
default("outdoorRescueRearMaxTiles", 6)
default("outdoorRescueAllowRearVisibleFallback", true)

-- Zombie guards.
default("blockTraversalNearZombies", true)
default("dangerZombieBlockRadius", 2.75)
default("outdoorRescueZombieBlockRadius", 4.0)

-- v0.2.4+: Remnants-style tall-fence detection and hard movement stop before native climbs.
default("disableRawStateFallbacks", true)
default("hardStopBeforeTraversal", true)
default("nativeFenceTimedActionFallback", true)
default("tallFencePreferNativeDirect", true)
default("tallFenceTimedActionFirst", true)
default("tallFenceDirectNativeFallback", true)
default("tallFenceRequireEdgeSquareBeforeNative", true)
default("tallFenceEdgeAttemptDistance", 1.10)
default("tallFenceApproachPathEnabled", true)
default("tallFenceNoTeleportByDefault", true)

-- Only prints a line when a tall-fence climb is requested, so the next console proves
-- whether detection/call is happening without turning on all debug spam.
default("tallFenceEventDebugPrint", false)

-- v0.2.6 combat/traversal safety guards.
default("windowStrictOpenBeforeClimb", true)
default("blockCombatThroughClosedDoors", true)
default("blockCombatThroughWindows", true)
default("blockCombatThroughFencesWithoutSpear", true)
default("combatObstacleGuardDebug", false)
default("combatObstacleAuthorityGuard", false)
default("activeCombatObstacleGuardEnabled", false)
default("combatObstacleShouldSuppressHookEnabled", false)
default("combatObstacleHardClearActions", false)
default("combatObstacleGuardRadius", 4.25)
default("blockedCombatSuppressionTicks", 18)
default("blockCombatWhenCloseLOSBlocked", true)
default("combatCloseLOSBlockRadius", 3)

-- v0.3.3: traversal is allowed to help movement, but must yield to immediate
-- open threats so breadcrumb/path targets do not keep spouse jogging while attacked.
default("yieldTraversalForImmediateThreats", true)
default("threatYieldSpouseRadius", 3.25)
default("threatYieldPlayerRadius", 2.25)
default("threatYieldWindowTicks", 36)
default("threatYieldOnlyWhenTraversalActive", true)
default("threatYieldCancelPath", true)
default("combatObstacleGlobalClearEnabled", false)
default("combatObstacleFollowAfterBlockEnabled", false)

-- v0.3.4: combat must not continue into corpses or targets hidden by walls/fences.
-- Keep this narrow so normal open combat stays responsive.
default("deadTargetCleanupEnabled", true)
default("deadTargetCleanupTicks", 48)
default("combatRequireNpcCanSeeTarget", true)
default("combatBlockThroughWalls", true)
default("combatBlockIfSquareBlocked", true)
default("combatBlockIfVisionBlocked", true)
default("combatObstacleAuthorityGuard", true)
default("combatObstacleGuardOnlyWhenNoOpenThreat", true)
default("combatObstacleGuardRadius", 3.25)
default("blockedCombatSuppressionTicks", 6)

return TDDUPTraversalAssistNative
