local path = "TDDUP/TDDUPCompanionCombatCore/42.23/media/lua/client/TDDUPCompanionCore_30_FollowMelee.lua"
local file = assert(io.open(path, "rb"), "cannot open " .. path)
local source = file:read("*a")
file:close()

local function contains(needle, message)
    assert(source:find(needle, 1, true), message or ("missing invariant: " .. needle))
end

local followStart = assert(source:find("function P.followPlayer(npc, brain, player)", 1, true))
local followEnd = assert(source:find("function P.getWeapon(npc)", followStart, true))
local follow = source:sub(followStart, followEnd - 1)

contains("return behavior:update()", "Follow must advance PathFindBehavior2 like Stay With Me")
contains('if lease.lastUpdateTick == tick then return true, "already-updated" end',
    "PathFindBehavior2 must not update twice during one core tick")
contains('pathResultIs(result, "Failed")', "Follow must handle failed native paths")
contains('pathResultIs(result, "Succeeded")', "Follow must handle completed native paths")
contains("noProgress >= 90", "Follow must retain its world-space stuck watchdog")
contains('targetDrift >= 0.90', "Follow retarget threshold must suppress small destination jitter")
contains('behavior:pathToLocationF(px, py, pz)', "Moving leader retargets the existing PathFindBehavior2 instead of restarting movement")
contains('lease.targetX, lease.targetY, lease.targetZ = px, py, pz', "Successful in-place retarget must advance the stored destination")
assert(not source:find('neutralizeFollowPath(npc, "follow-target-drift")', 1, true),
    "Target drift must not cancel/reset the active path and create stop-start movement")
contains("findFollowSeparationTarget(npc, player, d, followDistance)", "Follow must detect close IsoPlayer body overlap")
contains("targetSq:isFree(false) == true", "Separation targets must be genuinely free, not merely non-solid")
contains("targetSq:isVehicleIntersecting() ~= true", "Separation targets must reject vehicle-occupied squares")
assert(not source:find("leaderDistance > (followDistance + 1.25)", 1, true),
    "Companion-to-companion overlap must be checked even when the follower is temporarily far from the leader")
contains('instanceof(other, "IsoPlayer")', "Safe landing-square occupancy must still reject player-shell actors")
contains('if other and other ~= npc then', "Safe landing-square occupancy must still exclude the follower itself")
contains('local pairDistance = tonumber(leaderDistance)', "Overlap recovery must use the actual commanded leader distance")
contains('if pairDistance == nil or pairDistance > 0.85 then return nil end',
    "Separation must be limited to deep overlap, not normal close-follow spacing")
contains('Only the commanded leader defines the escape vector',
    "Another IsoPlayer companion must not become a reciprocal escape target")
contains('return { x = tx, y = ty, z = nz, reason = "body-overlap" }', "Separation must route toward a nearby safe point")
contains("issueFollowPathLease(npc, player, running, brain, refresh, pathTarget)", "Separation must reuse the single Follow path owner")

contains("if not npc or not player or npc == player then", "Follow must reject aliased leader and companion references")
contains("local followStopDistance = 2.20", "Follow must use a lower stop threshold")
contains("local followStartDistance = 3.00", "Follow must use hysteresis before starting a new path")
contains("findFollowDestination(npc, player, coreTick)", "Normal Follow must target a safe trailing slot")
contains("local function sampleFollowLeaderMotion(st, player, tick)", "Follow must sample real leader movement")
contains("motion.vx = (tonumber(motion.vx) or 0) * 0.58 + ivx * 0.42",
    "Leader velocity must be smoothed to avoid noisy heading changes")
contains("if #trail > 40 then table.remove(trail, 1) end",
    "Player trail history must retain a useful but strictly bounded route history")
contains('(tx * tx + ty * ty) >= (0.50 * 0.50)',
    "Trail points must be sampled at Stay With Me-like half-tile intervals")
contains("if trailDistance > 20.0 then break end",
    "Trail fallback must cap its cumulative route distance")
contains("sampleFollowLeaderMotion(TDDUPCompanionCore.state, player, coreTick)",
    "Motion sampling must run on the existing Follow authority cadence")
contains("local alignment = math.max(-1, math.min(1, vx * dx + vy * dy))",
    "Formation slots must be scored against measured travel direction")
contains('reason = "motion-aware-follow-slot"',
    "Follow must prefer a stable behind/side formation rather than first-free tile")
contains('reason = "recent-player-trail"',
    "Blocked formation slots must have a safe recent-trail waypoint fallback")
contains("local leaderMovingFast = measuredLeaderSpeed >= 0.065",
    "Follow gait must respond to measured movement speed, not only run booleans")
contains("local radius = 1.78 + math.min(0.38, measuredSpeed * 2.0)", "Follow spacing must adapt smoothly to measured leader speed")
contains("sq:isFree(false) == true", "Normal follow destinations must be unoccupied")
contains("local retargetDue = (targetDrift >= 0.90", "Path retarget must require meaningful destination drift")
contains("if moved >= 0.06 then", "Progress detection must count small genuine movement")

contains("TDDUPFollowEscapeUntilTick", "A stuck body overlap must have a bounded escape lease")
contains("function P.restoreFollowCollisionEscape(npc)", "Escape recovery must have a dedicated restoration hook")
local pathTickStart = assert(source:find("function P.tickFollowPathBehavior(npc, brain)", 1, true))
local pathTickEnd = assert(source:find("local function issueFollowPathLease", pathTickStart, true))
local pathTickBody = source:sub(pathTickStart, pathTickEnd - 1)
assert(not pathTickBody:find("P.restoreFollowCollisionEscape", 1, true),
    "Do not duplicate the escape ModData check in the every-tick path hot path")
contains("TDDUPFollowEscapeRetryAfterTick", "Repeated overlap recovery must be rate-limited")
contains("npc:setBlockMovement(false)", "Only the companion may briefly release body blocking during deep overlap")
contains("npc:setBlockMovement(restoreBlock == true)", "The companion's prior body-blocking state must be restored")
assert(not follow:find("player:setBlockMovement", 1, true),
    "Follow must never alter the leader's movement collision state")
contains("Keep the original owner token immutable", "Follow path ownership must not be overwritten before checking owner changes")
contains('noProgress=" .. tostring(noProgress)', "Follow must log low-frequency movement diagnostics for runtime root-cause analysis")
assert(not source:find('lease.order = brain and tostring(brain.order or "") or lease.order', 1, true),
    "The current brain order must not overwrite the path's original movement owner")
local separationStart = assert(source:find("local function findFollowSeparationTarget", 1, true))
local separationEnd = assert(source:find("function P.followPlayer(npc, brain, player)", separationStart, true))
local separation = source:sub(separationStart, separationEnd - 1)
assert(not separation:find("setCollidable(false)", 1, true),
    "Collision separation must never disable collision")
assert(not separation:find("setNoClip(true)", 1, true),
    "Collision separation must never enable no-clip")
assert(not separation:find("emergencyTeleportNearPlayer", 1, true),
    "Collision separation must use a path target, never emergency relocation")
contains("nativeTraversalOwnsLocalFollow(npc)", "NativeTraversal local-follow must be checked as a competing movement owner")
contains('dropFollowLeaseBookkeeping(st)', "Yielding to NativeTraversal must drop only stale Follow lease metadata")
contains('return false, "native-local-follow-owner"', "PathFindBehavior2 pump must yield when NativeTraversal owns the companion")
contains('brain.lastAction = "native-local-follow-owner"', "Movement-owner handoff must be diagnosable")
contains("applyFollowLocomotion(npc, player, running)", "Follow must drive player-shell locomotion state")
contains("if not ok then", "Failed path requests must release the running animation state")
contains('applyFollowLocomotion(npc, player, false)', "Follow must return to neutral locomotion after path failure")
contains('applyFollowLocomotion(npc, player, false)\n        return\n    end',
    "Follow must release the IsoPlayer run pose when it reaches its spacing band")
contains("applyFollowLocomotion(npc, leader, lease.running == true)",
    "Follow must reapply the selected player locomotion state after PathFindBehavior2 updates")
contains('npc:setMoving(false)', "Follow must clear the native moving pose when a route is cancelled or completed")
contains('npc:setVariable("bMoving", false)', "Follow must clear the animation graph moving flag on route release")
contains('P.resetFollowPathLease(npc, "traversal-owner", false)', "Follow must yield lease metadata without cancelling traversal")
contains('P.resetFollowPathLease(npc, "post-traversal-neutral-handoff", false)', "Follow must remain neutral during traversal handoff")
assert(not source:find("emergencyTeleportNearPlayer", 1, true),
    "Follow must not retain an emergency teleport helper")
assert(not source:find("setNoClip(true)", 1, true),
    "Follow must never enable no-clip as a movement recovery")
assert(not source:find("setCollidable(false)", 1, true),
    "Follow must never disable collision as a movement recovery")
contains('tostring(brain.order or "") ~= tostring(lease.order)',
    "Combat tether leases must survive non-follow orders but release when their owning order changes")

assert(not follow:find("P.applyAISteerToward", 1, true),
    "Follow must not combine manual steering with the native path owner")
assert(not follow:find("setBumpType", 1, true),
    "Do not force Stay With Me zombie BumpType animations onto the IsoPlayer companion shell")
assert(not follow:find("tostring(steered)", 1, true),
    "Follow diagnostics must not reference removed manual-steering variables")
assert(not follow:find("shouldPath and ok", 1, true),
    "Follow diagnostics must not reference removed path-selection variables")

print("PASS: TDDUP Follow path update/result lifecycle, player locomotion, traversal handoff and single-owner invariants")

local tickPath = "TDDUP/TDDUPCompanionCombatCore/42.23/media/lua/client/TDDUPCompanionCore_99_TickMenu.lua"
local tickFile = assert(io.open(tickPath, "rb"), "cannot open " .. tickPath)
local tickSource = tickFile:read("*a")
tickFile:close()
assert(tickSource:find("P.tickFollowPathBehavior", 1, true),
    "Active Follow path must advance on every game tick, not only the 3-tick AI authority stride")
local escapeRestorePos = assert(tickSource:find("P.restoreFollowCollisionEscape", 1, true))
local directControlPos = assert(tickSource:find("if TDDUPCompanionCore.state.directControlActive == true then return end", 1, true))
assert(escapeRestorePos < directControlPos,
    "The companion's temporary overlap escape must be restored before direct-control early returns")
assert(tickSource:find("type(P.followPlayer) == \"function\"", 1, true),
    "Motion-aware Lua Follow must be the normal no-threat fallback when traversal yields")
assert(tickSource:find("if brain.order == \"follow\" and supportMode", 1, true),
    "Local Follow takeover must retain the close-threat support-combat authority gate")
assert(not source:find("local moved, reason = emergencyTeleportNearPlayer(npc, player)", 1, true),
    "Long-distance Follow recovery must not invoke emergency teleport")
assert(source:find("local hasFollowPath = TDDUPCompanionCore.state.followPathLease ~= nil", 1, true),
    "Follow hysteresis must detect an already active path lease")
assert(not source:find("never relocate/teleport the spouse.\\n\\n    local hasFollowPath", 1, true),
    "Follow control flow must not be swallowed by a malformed line comment")

local traversalPath = "TDDUP/TDDUPMarriageCompanion/42.23/media/lua/client/WolfBond/ZZZZ_WolfBond_TraversalAssistNative_Client.lua"
local traversalFile = assert(io.open(traversalPath, "rb"), "cannot open " .. traversalPath)
local traversalSource = traversalFile:read("*a")
traversalFile:close()
assert(traversalSource:find("local maxExpandedNodes = 192", 1, true),
    "Door-only route planning must have a strict synchronous node budget")
assert(traversalSource:find("head<=#queue and head<=maxExpandedNodes", 1, true),
    "Door-only BFS must stop after the configured expansion budget")
assert(traversalSource:find("local maxQueuedNodes = 224", 1, true),
    "Door-only BFS queue growth must remain bounded")
assert(traversalSource:find("local maxVehicles = 96", 1, true),
    "Vehicle detour context must cap the number of inspected vehicles")
assert(traversalSource:find("if not q then return false end", 1, true),
    "Unreadable action queue must yield movement ownership instead of freezing Follow")
assert(traversalSource:find("if #q>0 then return true end", 1, true),
    "A populated timed-action queue must retain its existing action owner")
assert(traversalSource:find('nav.retry[npc]=now+60', 1, true)
        and traversalSource:find('return false', traversalSource:find('nav.retry[npc]=now+60', 1, true), true),
    "Failed door-only planning must back off and yield to normal Follow")
print("PASS: traversal route budget, queue ownership and Follow yield invariants")
