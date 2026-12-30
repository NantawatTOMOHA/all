# Dual Companion B42.23 in-game validation plan

This plan is required before calling the addon release-ready. The v0.6.10 Push and PR CI runs both passed 3/3 jobs; this is automated validation only and does not replace any copied-save or live full-mod-stack test. Run on a **backup copy** of a Single Player save. Keep the user's normal mod stack enabled for the integration pass; do not reduce zombie counts or disable ZombieBuddy, Viewpoint, or Project A-Life to make the test pass.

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
| Formation primary-read failure | Inject/observe unreadable primary lifecycle, square, and coordinate wrappers during a chunk transition | Secondary does not route while primary occupancy is unknown; diagnostics identify the failed read; primary route remains untouched; Follow resumes after wrapper recovery. |
| Wait | Set Companion 2 to Wait while primary remains Follow | Only the secondary stops; primary behavior is unchanged. |
| Stay | Set Companion 2 to Stay, move away, then return | Secondary stays in place and resumes only when commanded. |
| Action handoff | Start a timed action, climb, sit, sleep, enter a vehicle, and switch to Wait during a climb | Secondary yields movement; an engine-owned climb is observed until it finishes, and its obstacle lease is not released while the animation is active. It must not interrupt a foreign action or move the player/primary. |
| Obstacle | Approach an ordinary door, a locked/keyed door, an open intact window, a low fence, a high fence, a garage door, stairs, and narrow corridors | Ordinary door and open-window/low-fence paths may be handled by the secondary-owned traversal controller. Locked/keyed/custom locks, high fences, garage doors, stairs, and complex routes must fail safely or be recorded as unsupported; no teleport or collision disabling. |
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

The current v0.6.10 implementation is an experimental second follower with actor-owned movement, bounded endpoint formation selection, traversal state and failure guards, combat target-ownership foundations, an actor-owned job lifecycle boundary, and defensive social/resource coordination. Nine of 35 Task Kinds have actor-owned handlers: adjacent light, curtain, simple single-door, and window leaf actions, plus safe eating from Companion 2's own direct inventory. World-object actions do not navigate to targets, and eating is not cooking/shared-meal or general inventory parity. The addon does not execute melee/firearm attacks or run autonomous combat target selection. Full Stay With Me jobs/chores, inventory mutation, appearance persistence/UI, dynamic crowd avoidance, and complete traversal-handler parity remain incomplete. A passing automated test does not imply those features exist or that the addon has passed live gameplay validation.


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


## v0.5.4 automated traversal regressions

- Verify the secondary opens an ordinary door without writing to `BridgeMove`, `BridgeRoute`, or the primary timed-action state.
- Verify a locked/keyed/custom-lock door is not bypassed and a garage door is not opened by the generic door adapter.
- Verify an already-open intact window can be climbed through only when both hands are empty; a smashed, barricaded, or otherwise invalid window must be rejected.
- Verify only positively identified low fences can be climbed; high fences must be rejected.
- Verify the traversal target is revalidated before the action, the body must move across the target edge, and the lease is released only after completion.
- Verify cancellation during an engine-owned climb does not release the lease or start another action until the climb reaches a neutral state.
- Verify Wait/Stay continues observing an active climb and releases only the secondary's traversal lease after verified completion.
- Simulate persistent-ID read failure during a climb; controller access must be revoked, the old action token invalidated, and the short-lived obstacle lease retained until expiry/recovery.
- Simulate primary use of the same door/window/fence and verify the secondary yields without cancelling the primary action.

## v0.5.5 automated combat-target ownership regressions

- Verify each actor context has independent combat, footwork, cooldown, blacklist, and weapon sub-tables.
- Acquire a hostile target by stable runtime identity; verify target movement within range does not change the lease key.
- Reject companion bodies, the primary's currently assigned target, friendly/harmless/dragged targets, dead targets, invisible targets, other-floor targets, out-of-range targets, anonymous targets, and targets with unreadable health.
- Verify a second owner cannot steal an active target lease; if a lease expires and another owner takes it, the secondary must drop its stale target state without releasing the new owner's lease.
- Verify target identity changes release the old lease; actor identity invalidation releases the target lease; passive mode and Wait/Stay release target ownership.
- Verify explicit `Combat.findTarget` scans the actor/player spatial union, includes a threat near the player but outside actor-only range, ranks threats deterministically, and skips a higher-ranked target leased by another owner.
- Verify target scans are throttled per actor and the non-spatial full-zombie-list fallback refuses to scan beyond the configured cap.
- Verify only `defend` and `passive` policy flags are accepted. These flags are not autonomous combat modes yet.
- Do not test or claim actual attacks from this target-ownership layer. Melee, firearms, reloads, hit confirmation, fatigue, footwork, and server result routing remain gated until implemented.


## v0.6.2 actor-owned door/window leaf regression checks

Automated coverage is in `tests/lua/test_dual_companion_task_runtime.lua`. In a copied B42.23 save, additionally verify:

- Place Companion 2 adjacent to an ordinary unlocked single door; queue open and close separately and verify only Companion 2 performs the interaction.
- Repeat with the primary player standing nearby; verify no primary body, animation, task, or route state is used by the secondary handler.
- Verify locked, barricaded, obstructed, destroyed, double, and garage doors are rejected without mutation. The addon intentionally does not unlock doors or operate multi-tile doors.
- Place Companion 2 adjacent to an intact window; queue open and close and verify the exact window's actual state after each action.
- Verify locked/perma-locked windows cannot be opened; smashed, destroyed, barricaded, ambiguous, and unreadable windows are rejected without mutation.
- Interrupt an action after the engine changes the object but before state verification; verify rollback restores only the original state created by that job, and the target lease remains held until rollback succeeds.
- Change the target state externally during cleanup; verify the adapter does not overwrite a third-party state and retains cleanup/lease rather than claiming success.
- Unload/reload the target chunk and actor during queued, running, and cleanup-pending phases; verify stale Java wrappers are never called and the orphan lease expires only through the coordinator TTL.
- Repeat all checks with ZombieBuddy, Viewpoint, and Project A-Life enabled. Record game build, mod versions, logs, and observed state transitions.

Scope note: these APIs operate only on an exact adjacent target tile. They do not navigate to doors/windows, choose a stand square, scan a room, reproduce upstream opening animations/sounds, or support double/garage doors. Traversal remains a separate controller and must not be inferred from these leaf actions.


## v0.6.3 formation position failure-injection checks

Automated coverage is in `tests/lua/test_dual_companion_lifecycle.lua`. The copied-save live matrix remains required:

- Follow with the owner and Companion 2 at normal coordinates; verify formation offsets and speed remain unchanged.
- Inject or reproduce unavailable/stale actor coordinate reads during a chunk transition; verify the update hook does not throw, no NaN/Infinity goal is issued, and the route is not advanced.
- Repeat with owner coordinates unreadable while Companion 2 remains loaded; verify the follower stops issuing routes until the owner position is readable again.
- Restore readable coordinates and verify Follow recovers without respawn, identity loss, duplicate path requests, or a stale route.
- Test formation slots left/right/rear at walls, doors, corners, stairs, vehicles, zombies, and tight corridors; this patch does not claim dynamic obstacle avoidance or collision resolution.
- Repeat with ZombieBuddy + Viewpoint + Project A-Life active and inspect both bodies' action/path state.


Additional v0.6.3 traversal guard:
- During a path tick, make the secondary coordinate getters throw while its forward direction is unavailable; verify obstacle probing returns no target and the update hook remains alive.
- During climb progress, make the coordinate getters temporarily unreadable; verify no false completion is recorded and the traversal lease/action cleanup follows the normal retry path.
- Inspect `getControllerState(2).formation.lastGoalFailure` after owner/primary/secondary position failures and confirm it identifies the correct failure source.


## v0.6.4 formation stand-square regression checks

Automated coverage is in tests/lua/test_dual_companion_lifecycle.lua. On a copied B42.23 save:

- Verify Follow selects a nearby stand square accepted by Bridge.standSquareOk and preserves at least one tile of owner clearance plus the configured primary-companion separation.
- Block every candidate through the validator; verify no new route is requested and formation.lastGoalFailure reports no safe formation stand square.
- Make the validator throw during a chunk/JNI transition; verify the update hook remains alive and no route is issued.
- Restore the validator and verify Follow recovers without respawn, duplicate route ownership, or primary route changes.
- Repeat at walls, corners, doors, stairs, vehicles, dense crowds, and narrow corridors with ZombieBuddy, Viewpoint, and Project A-Life enabled.

This remains endpoint selection, not continuous collision avoidance. Observe moving NPCs and zombies crossing the chosen route separately.


## v0.6.5 formation floor and square-identity checks

Automated checks in `tests/lua/test_dual_companion_lifecycle.lua` verify:

- Candidate `getGridSquare(x,y,z)` results must report the exact requested X/Y and the owner's floor; mismatched/stale square objects are rejected.
- A primary companion on another floor does not impose a false horizontal separation constraint on the secondary's destination.
- Wrong-floor candidates never reach PathFindBehavior2; restoring a valid grid lookup permits Follow to resume.
- Re-run the live copied-save matrix at stairs, landings, door thresholds, multi-level buildings, vehicles, walls, corners, and narrow corridors. The automated fixture does not replace an engine session.


## v0.6.6 traversal failure-injection regression

- Automated lifecycle coverage injects a throwing `getX()` during traversal update and verifies the call does not throw, records `actor_position_unreadable`, and releases the pre-climb resource lease.
- In a copied B42.23 save, repeat during chunk unload and target changes; confirm an active engine climb retains its lease until the engine returns to a neutral action state.
- Confirm unreadable coordinates never cause a door/window toggle, climb start, or route request.


## v0.6.7 queued movement integrity regression

- Inject a throwing primary coordinate getter during Companion 2 queued movement; the update hook must remain alive, the secondary path must not advance, and the queued task must remain present.
- Restore primary coordinates; the same queued task must resume with a Companion-2-owned path.
- Corrupt queued X/Y/Z values after enqueue and verify they fail closed at execution time rather than reaching PathFindBehavior2.
- Place primary and secondary on different floors; verify primary horizontal separation does not distort the secondary task destination.
- These controller checks do not establish live collision avoidance; run the two-companion crossing/doorway/stair/chunk-transition matrix in a copied B42.23 save.

- Inject throwing primary death-state and current-square getters; unknown lifecycle/square state must pause the secondary task, preserve its queue entry, and resume only after the primary wrapper becomes readable.


## v0.6.7 spawn-position failure matrix

- Inject a throwing primary coordinate getter before spawn; spawn must abort before NPC creation, leave the saved secondary identity unset, and preserve Bridge.body.
- Inject unreadable owner coordinates, origin square lookup failure, candidate square coordinate mismatch, and stand-square validator exceptions; no candidate may be accepted from an unverified tile.
- Verify primary/owner floor differences do not apply horizontal separation across floors.
- Repeat at chunk boundaries and with the complete ZombieBuddy + Viewpoint + Project A-Life stack in a copied save.


## v0.6.10 route destination integrity

Automated coverage in `tests/lua/test_dual_companion_lifecycle.lua` verifies:

- A route cannot transition to `moving` before a finite X/Y and integer Z destination has been committed.
- Fractional and NaN floor coordinates are rejected by the actor-owned route state machine.
- A valid goal can still be committed and requested, and existing retry/completion semantics remain intact.

On a copied B42.23 save, repeat Follow and queued-move tests on flat ground, stairs, and multi-floor buildings. This is state-machine validation only; PathFindBehavior2 still owns the actual route and corridor-level collision avoidance remains unimplemented.


## Sim Life profile and decision regression

- Start with a copied B42.23 Single Player save containing both saved companion identities.
- Confirm each identity receives its own profile, personality, primary hobby, needs, mood, habits and bounded memories; mutating a returned snapshot must not mutate stored data or the other companion.
- Set the same neutral personality values for both candidate activities, give one activity high learned affinity and the other low affinity, and verify the high-affinity activity is selected. Reverse the affinity and verify the choice reverses.
- Verify an older profile with no affinity key uses the neutral baseline (50), not a negative penalty.
- Verify explicit dislike remains stronger than learned affinity, unsafe-location selection overrides leisure choices, and invalid/newer save schemas are preserved rather than downgraded.
- Save, quit, reload the copied save, and verify affinity and profile identity persist for both companions.
- This decision suite does not prove autonomous action execution. A selected activity must not be reported as completed until an actor-owned task adapter performs and verifies the engine action.

- Verify an activity with no affinity begins at neutral 50 and its first completion increases it to 52, rather than starting at 0 and penalizing the activity.
- Verify setting or clearing Like/Dislike leaves absent affinity absent and preserves existing learned affinity values.
- Verify interrupted, failed, and declined outcomes do not increase learned affinity.
- Verify explicit Like outweighs the lowest learned affinity and explicit Dislike outweighs the highest learned affinity; clearing the explicit preference must preserve the learned value.
- Verify malformed `safe`, `indoor`, `hour`, and `available` context values fail closed; an empty availability table returns no available activity.
- Verify `safe=false` selects the emergency `seek_safety` result before normal activity scoring.
- Verify Viewpoint-inspired schedule decisions at breakfast (cooking), chores (cleaning), evening (watching TV), and bedtime (resting) while all personality/need/preference values are neutral.
- Verify high-intensity bored, tired, and sad moods influence leisure, rest, and supportive social selection respectively and report the `current_mood` reason; reset the temporary mood and restore the saved profile after the test.
- Verify low hunger selects cooking/shared meals and low household-order selects cleaning; do not treat hygiene as satisfied until a real shower/wash task adapter exists.


## Opt-in Sim Life scheduler regression and in-game gate

Automated regression coverage now exercises:
- autonomy defaults off and persists as a per-Companion-2 setting;
- stale actor generations are rejected;
- Follow mode, unsafe threat context, and a competing task/command cannot start autonomous rest;
- eligible Stay mode dispatches only the existing `sitSeat` TaskRuntime adapter;
- queued and active task ownership is retained;
- daytime (12:00) does not trigger rest when energy is not critically low; bedtime (22:00–06:00) may trigger one rest per in-game night;
- missing/unreadable in-game time fails closed; the completed-night marker persists in the profile and still blocks another rest after actor-context recreation;
- the 90-second rest timer begins only after the chair handler reports its verified `sitting` phase, not while approaching or animating;
- a pending stand-up does not record completion;
- completion is recorded only after stand-up succeeds;
- a newly detected nearby threat forces a safe stand-up and records an interruption;
- disabling autonomy prevents subsequent activity enqueue.

Copied-save B42.23 validation still required:
1. Use Companion 2 radial menu → Enable Sim Life autonomy (or `DualCompanion.SimLife.setAutonomy(2, true)`), put Companion 2 in Stay mode, and confirm it rests only when the bounded nearby scan proves the area safe and a real chair is available. Confirm the menu label changes to Disable Sim Life autonomy and that disabling it requests a safe stand-up.
2. Spawn a nearby zombie while seated; confirm the companion requests stand-up, completes the exit path, releases the chair lease, and does not receive completed-rest affinity.
3. Switch to Follow or disable autonomy while seated; confirm retryable stand-up and path cleanup, then confirm Follow resumes only after the task releases ownership.
4. Verify no false-safe behavior with unreadable zombie-list APIs, list sizes above 256, invalid JNI wrappers, chunk unload, and duplicate actor identity.
5. Save/reload with autonomy both enabled and disabled; verify the setting remains bound to Companion 2's persistent ID and no scheduler task is duplicated.

Do not count mocked regressions as proof of in-game animation, threat detection, or save/reload behavior. The scheduler currently supports chair rest only; other Sim Life activities must not be reported as implemented.

## Sim Life rest regression — 2026-12-27

Run the lifecycle suite with the scheduler's actual actor context and TaskRuntime settlement:
- Complete a chair rest, recreate the transient scheduler context, keep Energy below 25, and verify the same in-game night does not enqueue a second rest.
- Exercise deferred stand cleanup; the first tick must retain task ownership, and the later TaskRuntime-settled tick must return a settled outcome without falling through into another decision.
- Verify activity history is not advanced while stand cleanup is pending, and the once-per-night marker is written only after a completed outcome.
- Verify interrupted rest never earns the completed-only result.
- Run both Push and PR-event workflows for the exact head SHA; do not reuse older CI evidence.

## Sim Life accepted-but-pending stand settlement — 2026-12-27

- Mock the production SeatResolver contract where `stand()` returns true to indicate an accepted request while the exact active job remains present with `cleanupPending=true`.
- Verify the scheduler does not call `recordActivity`, award completed-only affinity, or persist `lastRestNight` until TaskRuntime removes the active job, sets `jobStatus=cancelled`, and advances `jobRevision` beyond the original stand request revision.
- Inject a threat interruption, then make the next threat scan safe while rollback is still pending. Verify the originally requested outcome remains `interrupted` and cannot be upgraded to completed.
- Verify bed approach remains distinct from bed Lay/GetUp: the approach handler may path to an adjacent square, but no `layBed` or `getUpBed` handler may be registered without an exact IsoZombie-safe B42.23 animation transition.
- Keep copied-save gameplay validation as a separate release gate; mocked state tests do not prove animation behavior.

## Companion 2 passive needs progression — v0.6.16

- Use a deterministic GameTime mock with independent `getWorldAgeHours()`, `getTimeOfDay()`, and `getNightsSurvived()`.
- Verify only slot 2 can advance needs; slot 1 remains Original-owned and unchanged.
- Verify fractional per-need drift accumulates across sub-hour updates rather than being rounded away every tick.
- Verify awake progression changes only energy, hunger, social, fun, and hygiene using the documented rates; stress/order are untouched.
- Verify verified `sitSeat` handler phase `sitting` selects the resting energy rate, but does not pause hunger/social/fun/hygiene.
- Verify world-age rollback resets baseline/remainders with no reverse or duplicate adjustment.
- Verify a legacy profile with no world-age baseline initializes at the first opt-in scheduler update without retroactive need loss.
- Verify a world-age jump over 24 hours applies at most 24 hours once and advances the baseline to the current world age.
- Verify needs already at 0 or 100 do not accumulate hidden fractional overflow, and unknown drift keys are removed during normalization.
- Verify malformed time values and missing/throwing GameTime methods skip progression without falling back to wall-clock time.
- Verify the production scheduler advances profile needs when autonomy is enabled, including Follow mode, without dispatching a new task; with autonomy disabled, no passive progression is invoked.
- Run B42.23 fixture CI to verify the exact GameTime method signatures, then validate rates and save persistence in a copied live save.



## v0.6.17 actor-owned eating regression and copied-save checks

Automated coverage is in `tests/lua/test_dual_companion_lifecycle.lua`; exact engine API signatures are checked against the committed B42.23.0 `projectzomboid.jar` fixture.

- Verify only slot 2 can enqueue `eatFood`; Companion 1's inventory and body remain untouched.
- Give Companion 2 a safe food item directly in its own inventory; verify the task captures only item ID/full type, then re-resolves that exact item and exact container before start and commit.
- Verify rotten, raw meat, burnt, frozen, multi-count stacks, drainable/multi-use items, replacement-on-use, hand-required, malformed, ambiguous, moved, removed, or otherwise unreadable items are rejected without consuming a replacement item.
- Verify no item is fetched from the ground, player, Companion 1, or nested containers; no manual `ItemContainer:Remove`, `BridgeTask`, or `BridgeCare.consume` path is used.
- Verify the exact IsoZombie receives the `Eat` bump animation, waits the bounded world-age duration, and removes only the exact item through its own `ItemContainer:Remove(item)` exactly once; vanilla `Eat`/Nutrition/Stats must remain untouched.
- Cancel before commit and verify the owned animation is cleared, the food remains, and no activity/hunger recovery is recorded.
- Introduce a nearby threat during the Eat animation; verify the adapter's shared threat scan interrupts before `ItemContainer:Remove`, clears the owned bump animation/latch, and preserves the food.
- Remove or move the exact item during the animation; verify the task fails safely and does not consume a different item.
- Verify GameTime rollback/missing API interrupts the task without wall-clock fallback or duplicate consumption.
- Verify the scheduler queues eating only in opt-in Stay mode, with hunger below 45, safe nearby conditions, no other task, and safe food in Companion 2's inventory.
- Verify Sim Life records `eating` and +12 profile hunger only after TaskRuntime has removed the active job, set `completed`, and advanced the job revision.
- In a copied B42.23 save, observe the actual animation, exact inventory removal, rejected replacement/hand-required items, unchanged vanilla Nutrition/Stats, cancel timing, save/reload, and repeated attempts. Repeat with ZombieBuddy, Project A-Life, Viewpoint and TDDUP enabled.

Scope boundary: this adapter does not cook, prepare food, share meals, transfer inventory, search containers, or support multiplayer. The 6-second game-time animation and +12 Sim Life profile hunger delta are initial tuning values requiring live validation.
