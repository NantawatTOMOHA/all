# Dual Companion B42.23 in-game validation plan

This plan is required before calling the addon release-ready. Run on a **backup copy** of a Single Player save. Keep the user's normal mod stack enabled for the integration pass; do not reduce zombie counts or disable ZombieBuddy, Viewpoint, or Project A-Life to make the test pass.

## Preconditions

- Game build: B42.23.0 `bda9fe80f6`.
- Single Player only.
- Stay With Me and Dual Companion enabled.
- Record the primary companion's identity/status before spawning the second.
- Start in a clear, flat area with no active timed action, vehicle, sleep state, or combat.

## Functional matrix

| Test | Action | Expected result |
|---|---|---|
| Spawn | Use radial menu → Dual Companion → Spawn | Exactly one additional humanized companion appears; primary remains unchanged. |
| Status | Use Status after spawn | Primary and secondary persistent IDs are distinct; secondary reports one world-list match. |
| Follow | Walk, jog, sprint, turn sharply, and stop | Secondary follows without stop-start jitter; path updates do not freeze the primary. |
| Move task queue | Queue same-floor waypoints for Companion 2, then cancel a separate queue | Only the secondary moves; queue status advances; arrival removes the item; cancel empties only the secondary queue. Queue does not survive reload in this version. |
| Task validation | Try NaN/out-of-range coordinates, cross-floor targets, multiplayer, and more than eight queued waypoints | Invalid requests fail without mutating the queue or primary controller. |
| Formation | Walk in a straight line and turn in place | Secondary maintains separation; no persistent body overlap or mutual pushing. |
| Wait | Set Companion 2 to Wait while primary remains Follow | Only the secondary stops; primary behavior is unchanged. |
| Stay | Set Companion 2 to Stay, move away, then return | Secondary stays in place and resumes only when commanded. |
| Action handoff | Start a timed action, climb, sit, sleep, or enter a vehicle | Secondary yields movement; it does not interrupt the action or move the player/primary. |
| Obstacle | Try doors, windows, fences, stairs, and narrow corridors | Record any blocked route. Current build does not claim full traversal-handler parity. |
| Save/reload | Save, exit to menu, reload the same backup | Exactly one secondary is recovered with its saved mode; no duplicate is spawned. |
| Chunk transition | Move far enough to unload the secondary's chunk, then return | The saved identity is re-registered; no replacement duplicate appears. |
| Secondary removal | Use Remove | Only Companion 2 is removed; primary remains controlled and its ID is unchanged. |
| Third-body guard | Attempt another Spawn while two companions are alive | Spawn is rejected without creating or deleting a body. |
| Primary loss/re-adoption | Only test on a disposable save | Secondary must never be promoted into the primary `Bridge.body` slot. |
| Integration | Repeat Follow/Wait/save tests with ZombieBuddy, Viewpoint, and Project A-Life active | No repeated Lua errors, stuck movement, or unexpected NPC adoption/cleanup. |

## Evidence to collect

1. Record the exact game build and active mod list.
2. Use the addon Status action before spawn, after spawn, after reload, and after removal.
3. Save the console output and `console.txt` after each failed case.
4. Note whether the issue occurs while walking, turning, entering an obstacle, changing mode, saving, loading, or crossing a chunk boundary.
5. Do not merge or use the addon on the only copy of an important save until every critical row passes.

## Current scope boundary

The current v0.5.1 implementation is a movement-focused second follower with a bounded same-floor movement-waypoint queue. Independent combat, target selection, Stay With Me jobs/chores, inventory, appearance persistence/UI, and full traversal-handler parity are not implemented. A passing test in this matrix does not imply those features exist.


## v0.4.17 performance regression

- With an ordinary unregistered zombie, call `Bridge.onZombieUpdate(zombie)` and verify the original Stay With Me handler still runs exactly once.
- Instrument or log `getPersistentOutfitID()` on that ordinary zombie; the Dual Companion wrapper must not call it during the update.
- Repeat with a large loaded zombie population and compare update cost before/after. Do not treat the mocked regression as a real-world performance benchmark.


## v0.5.0 controller-context regression checks

- Spawn Companion 2 and call `DualCompanion.getControllerState(1)` and `getControllerState(2)`.
- Verify the primary reports `primary-readonly` and the secondary reports `secondary`.
- Verify combat, task, inventory, appearance, traversal, and formation snapshots are distinct tables.
- Mutate returned snapshot tables and verify a fresh snapshot is unchanged; callers must never receive mutable internal state.
- Verify no call path from the addon writes `Bridge.body` or replaces the stock singleton controllers.
- These checks validate state isolation only. They do not validate independent combat, task execution, inventory mutation, appearance UI, traversal, or real in-game formation.

- Verify slot 1 cannot be changed by the addon; set Companion 2 to Left, Rear, and Right; reject unknown slot names; confirm the selected slot appears in the context snapshot and persists after replacing the Java wrapper through a simulated chunk reload.
- In game, test both companions moving through narrow doors, stairs, fences, and crowds. Formation goal offsets must never teleport either body or disable collision.


## v0.5.1 movement task regression checks

- Queue a same-floor move task and verify only Companion 2 issues a `PathFindBehavior2:pathToLocationF` request.
- Advance the secondary to the waypoint and verify the queue becomes empty with `completed` status.
- Reject a floor mismatch and NaN coordinates.
- Queue and cancel a waypoint; verify the primary task snapshot remains empty and unchanged.
- In game, verify the secondary yields to climbs, door/window actions, combat, and recovery; no task should forcibly replace an action-owned state.
