# Stay With Me – Dual Companion (B42.23)

Current add-on version: **0.6.17** (`modversion=0.6.17`).

## Dependency and integration contract (normative)

- **Stay With Me Original** (`Bridge`) is the Main Mod and the only required dependency. It owns Companion 1 and remains the authoritative upstream implementation.
- **Stay With Me – Dual Companion** (`StayWithMeDualCompanion`) is an add-on/extension. It adds Companion 2 and Dual Companion / Sim Life features without replacing or editing Original files in place.
- **Viewpoint Stay With Me: Sim Life** is a development-time source/design reference only. It is not a runtime dependency and must not be required or called by addon runtime code.
- **Lifestyle: Hobbies** and **Lean & Lie** are optional integrations. Their absence or API failure must not prevent core addon startup or operation.
- **Project A-Life**, **ZombieBuddy**, and **TDDUP** are compatibility targets, not dependencies. Their systems must remain active; do not disable them to work around conflicts.
- The addon `42/mod.info` therefore keeps `require=Bridge` and must not add any of the other projects to its required dependency list.

See [DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md](DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md) for the binding runtime rules, adapter failure behavior, and validation matrix.

## Source references for future development

- [Source Reference Map](SOURCE_REFERENCE_MAP_B42.23.md) — exact behavior-to-file map for Original, Viewpoint Sim Life, and this add-on.
- [Source Reference & Developer Handoff](SOURCE_REFERENCE_AND_DEVELOPER_HANDOFF_B42.23.md) — continuation instructions, architecture hazards, and research workflow.
- [Stay With Me Original source](https://github.com/rdflwr13/stay-with-me) — primary Original source; use the project mirror under `stay/` if this repository cannot be accessed.
- [Viewpoint Stay With Me: Sim Life source](https://github.com/NantawatTOMOHA/all/tree/main/StayWithMeViewpointPatch) — user-designated reference only; never a runtime dependency.

## Actor-scoped chair discovery (B42.23)
- Added SeatResolver to find nearby real chairs through SeatingManager and engine-provided adjacent positions.
- Candidate stand squares are checked for floor, free-space, stairs, walls, doors, windows and hoppable edges; occupied furniture is rejected.
- Reservations are tied to the exact slot-2 actor generation and re-resolve the same square/sprite/object index before use.
- Multi-tile real beds are resolved to their head tile using sprite-grid dimensions, tile position and Facing/SeatingManager direction; every sprite-grid tile must be loaded and free of other characters, and the exact head object is revalidated.
- Chair and bed discovery share a bounded same-floor scan (20,000 inspected objects, 128 retained candidates) and deterministic nearest-candidate ordering.
- `enqueueApproachSeat` and `enqueueApproachBed` use the existing TaskRuntime lease and actor-owned PathFindBehavior2 route to reach the exact SeatingManager chair position or a safe bed-adjacent stand square; occupancy is rechecked every update and cancellation uses retryable cleanup.
- The Companion 2 radial submenu exposes `Sit on nearest chair` and switches to `Stand up` while that actor-owned sit task is active. The task approaches with Companion 2's PathFindBehavior2, starts the B42.23 chair-down pose, holds the exact chair lease while seated, and performs a retryable stand-up + path exit before releasing the chair. Bed Lay/GetUp is still outstanding.
- Approach and chair Sit/Stand never write actor coordinates or collision state directly. A partial Java setter failure is rolled back before the chair lease is released. Automated regressions and all three CI jobs passed on the current code head; live B42.23 animation behavior and full mod-stack testing remain pending.

## Actor-owned pose reservation foundation
- Added a slot-2-only pose reservation controller using the existing Actor Registry, action-token arbiter, and WorldCoordinator.
- Seat/bed reservations are exclusive and bound to the exact persistent companion identity and lifecycle generation.
- PoseController remains the identity/action/resource ownership foundation. SeatResolver supplies exact chair/bed discovery and approach plus chair Sit/Stand; bed Lay/GetUp, Read/Rest, and autonomous Sim Life execution remain incomplete.
- It deliberately does not call Original BridgeTask singleton handlers, change collision, or mutate Companion 1 state. Live B42.23 engine animation and copied-save tests remain required.

## v0.6.12 — Sim Life profile and decision foundation
- Added a persistent profile per companion identity with stable personality traits, a personal primary hobby, likes/dislikes, mood with expiry, simulated needs, habits, activity history, and bounded personal memories.
- Activity selection evaluates personality, personal preferences, needs, mood, time of day, indoor/outdoor context, weather, recent repetition, and safety.
- Profiles are keyed by the exact saved persistent companion ID; reads return detached snapshots and A/B data never aliases.
- Saved profiles initialize through the add-on's single OnGameStart hook; Companion 2 also lazily binds its profile after spawn/rebind without sharing Companion 1 state.
- This is the Sim Life data/decision foundation. It does not yet autonomously execute chores, animations, social scenes, or survival actions; those require actor-owned task and activity adapters.

## v0.6.12 follow-up — learned Sim Life activity affinity
- Completed activities already accumulated per-actor affinity; the decision scorer now consumes that affinity instead of leaving learned preference inert.
- Activity affinity is scored around a neutral baseline of 50 for older profiles without an explicit value. The first completed activity starts at 50 and moves to 52; it is never initialized at zero merely because no history exists.
- Setting or clearing an explicit Like/Dislike does not manufacture, erase, or reset learned affinity. Explicit preferences remain stronger independent modifiers.
- Invalid safety, indoor, hour, weather-type, and availability context is rejected safely; malformed availability cannot accidentally enable every activity. Unsafe-location selection takes priority.
- Lifecycle regressions cover affinity-based choice changes, reversed affinity, neutral first-use learning, preference/learning separation, interrupted activity, malformed context, empty availability, and safety priority.
- The scorer now maps the Viewpoint nine-block daily schedule onto the add-on's supported activities (breakfast/cooking, chores/cleaning, evening relaxation, bedtime/rest, and free-time hobbies) without importing Viewpoint code.
- Current mood and intensity add bounded activity preferences (for example bored favors leisure, tired favors rest, and sad favors social/comfort activities); mood is not treated as a replacement for simulated needs.
- Hunger and household-order needs now influence cooking/shared-meal and cleaning choices respectively. Hygiene remains tracked but is not falsely mapped to cleaning; it needs a real shower/wash task adapter before it can be acted on.
- Regression coverage isolates breakfast, chores, evening, bedtime, and bored-mood decisions using a neutral profile snapshot and restores the saved profile afterward.
- This is a decision-quality improvement only. The selected activity is still not dispatched into a real task, animation, or autonomous routine; CI and copied-save validation remain separate gates.
- Current call-site audit confirms profiles are initialized at game start/secondary bind, but no module yet calls `chooseActivity()` or dispatches its result. Sim Life remains a tested decision core, not autonomous life behavior, until an actor-owned scheduler and verified TaskRuntime adapters are added.

## v0.6.11 — Original immortality protection preserved
- Companion 2 now reapplies the exact Stay With Me protection flags to its own actor because its independent update intentionally bypasses the primary singleton update.
- The periodic health repair reuses `Bridge.keepHealth(body)`; the addon does not introduce a second health/injury system or write health/death state itself.
- If the Original protection adapter throws or is unavailable, Companion 2's autonomous task/movement update fails closed and reports the reason.
- Automated regression coverage verifies non-shootable, invulnerable, God Mode, avoid-damage, actor-local cadence, and health-guard reuse. This is source/mock validation; copied-save runtime proof remains required.


## Locked safety requirement

- **Companion 1 and Companion 2 remain immortal under the exact protection behavior supplied by Stay With Me Original.** Sim Life, combat, needs, tasks, inventory, social systems, and optional adapters must not weaken or replace that behavior.
- The addon must not create a competing health/death system. See [`IMMORTALITY_PRESERVATION_CONTRACT_B42.23.md`](IMMORTALITY_PRESERVATION_CONTRACT_B42.23.md) for ownership, forbidden side effects, and automated/copied-save acceptance tests.


## v0.6.10 — route destination integrity
- The actor-owned movement state machine now refuses to activate a route until a complete finite X/Y/Z destination has been committed.
- Route destinations reject fractional floor coordinates and NaN floors before they reach PathFindBehavior2.
- Regression coverage verifies an uninitialized route cannot be marked active and malformed floors cannot be committed.
- This closes a controller-state gap; it does not add route-corridor collision arbitration or claim live gameplay parity.

**Status: experimental two-body prototype (v0.6.10), not a finished two-companion release.**

## v0.6.10 — fail-closed primary collision arbitration
- Formation now requires a readable primary lifecycle state, loaded square, and finite position before calculating or selecting a secondary stand destination.
- A transient failure reading `isDead()`, `getCurrentSquare()`, or X/Y/Z no longer makes the primary silently disappear from collision checks; Companion 2 cancels/holds its own route and exposes the exact failure.
- A confirmed-dead primary with a still-loaded square remains a physical clearance constraint; horizontal separation is applied only when both bodies are on the same floor.
- Added failure-injection regressions for all three primary reads and recovery after the wrapper becomes readable.
- Primary coordinates are sampled once per secondary Follow update and reused by goal calculation, overlap relief, and stand-square selection; a regression asserts exactly one primary X read per update.
- This is endpoint arbitration, not full route-corridor collision avoidance. v0.6.10 Push and PR CI both passed 3/3 jobs; live two-body collision and full mod-stack validation remain required.

## v0.6.8 — traversal-start JNI race and active-climb ownership
- Rejects a second traversal request while Companion 2 is already interacting with an obstacle or executing an engine-owned climb.
- A transient coordinate failure between obstacle detection and traversal acquisition now returns safely; it no longer dereferences an uninitialized traversal variable or changes lease/action ownership.
- Regression coverage injects a coordinate getter that succeeds during obstacle detection and throws on the immediate second read; the update hook must survive and queued intent must remain.
- Live copied-save traversal and full mod-stack validation remain required.

## v0.6.7 — queued movement primary-coordinate and spawn guards
- Queued move targets are revalidated at execution time; malformed/stale coordinates fail closed with an explicit status.
- Primary actor coordinates are read through the protected finite sampler, and horizontal separation is applied only on the same floor.
- If primary coordinates become unreadable during a secondary move, only the secondary path is paused; the queued task is preserved and resumes after recovery.
- Spawn placement snapshots protected actor coordinates, verifies exact candidate-square identity, and aborts if primary state/coordinates are unreadable.

## v0.6.6 — traversal JNI/lease failure guards
- Traversal lifecycle ticks use the protected X/Y/Z sampler; unreadable or non-finite positions fail closed with a diagnostic result.
- Resource lease acquisition and action-lease renewal are protected against adapter exceptions; invalid lease tokens cannot be treated as a successful reservation.
- Regression coverage injects a coordinate/JNI exception during a traversal update and verifies the hook survives and the pre-climb lease is released.
- Live copied-save validation remains required.

This addon is separate from the original Stay With Me files. It does not replace or overwrite the original mod.

## Runtime requirements
- Project Zomboid Build 42.23+
- Stay With Me Original (mod ID: `Bridge`) enabled as the required Main Mod dependency
- Single-player only

Optional integrations and compatibility targets are not required dependencies; see the normative dependency contract above.

## v0.5.1 — bounded secondary movement-task queue
- Adds `DualCompanion.queueMoveTask(2, x, y, z, label)` and `DualCompanion.cancelTasks(2)` for Companion 2 only.
- Executes up to eight same-floor movement waypoints using the secondary body's own `PathFindBehavior2`; exposes queued, moving, path-retry, paused, completed, failed-floor, and cancelled states.
- Rejects non-finite/out-of-range coordinates, unsupported floor changes, multiplayer use, missing/unloaded secondary bodies, and queue overflow. It yields to active non-locomotion actions and never routes through `BridgeMove`.
- This is navigation-task execution only, not Stay With Me work/job execution.

## v0.4.17 lifecycle hardening
- Unknown Java death-state or ModData reads no longer cause a registered secondary to be silently unregistered.
- The two-companion cap conservatively counts registered bodies whose Java state cannot currently be read, preventing a transient JNI failure from allowing a third spawn.
- `OnZombieCreate` can recover the exact saved secondary by persistent outfit ID even before the transient `BridgeCompanion` registry has rebuilt.
- Follow/Wait/Stay, status, removal, and stale-cleanup protection all verify the exact saved secondary ID, so another marked non-primary body cannot be selected by accident.
- Follow/Wait/Stay mode is persisted in the Stay With Me save store as well as the NPC ModData, and the saved store mode takes precedence during chunk recovery.
- Recovery and Follow/Wait/Stay/Remove remain available from the saved identity and weak registry even if the transient `BridgeCompanion` enumeration is temporarily unavailable; Status also reports the saved mode and conservative live count.
- A dead stale Java object from an unloaded chunk does not clear the saved secondary slot unless it still has a loaded world square. Radial action failures are caught and reported without disabling the whole Stay With Me wheel.
- Every failed-spawn rollback is checked against the live zombie list; if removal cannot be verified, the API reports an unverified cleanup instead of claiming the NPC was removed.
- Cleanup/adoption protection is limited to the exact saved secondary identity, not generic markers from unrelated NPC mods. Missing foreign-body protection causes cleanup guards to fail closed.
- Removal restores the NPC's humanized state whenever the world-list check cannot prove that removal succeeded.
- Liveness checks require an explicit readable `isDead() == false`; an unknown death state is not treated as alive.
- Destructive removal requires the exact persistent outfit ID to appear exactly once in the loaded zombie list before mutation, and zero times after removal.
- `dropStale()` refuses the exact saved secondary persistent ID even if registry/world candidate enumeration temporarily misses its Java wrapper.
- If spawn rollback cannot prove cleanup, the orphan's persistent ID is retained in the save store and the body is registered in Wait mode for recovery instead of being silently abandoned.
- The secondary yields to non-locomotion action states (including climb, door/window, combat, hit/recovery, sitting, and unknown states) without cancelling the active path/action state, and does not issue same-floor paths while it is on a different floor from the owner.

## What this build adds
- A separate `DualCompanion` namespace; it does not write to the original `BridgeMove` or `BridgeFight` state.
- A guarded second-NPC spawn path using the same game spawn API and Stay With Me's `Bridge.humanize` setup.
- Safe spawn-square validation using Stay With Me's square validator without resetting the primary companion's shared route planner. If creation, humanization, ModData setup, or either lifecycle guard fails, the new NPC is rolled back.
- A lifecycle adapter around `Bridge.onZombieUpdate` so an explicitly registered secondary body bypasses the original single-body handler. Stay With Me's timed `Events.OnZombieUpdate` callback itself remains untouched.
- An adoption guard that filters the registered secondary out of the original primary-body stale-body cleanup while `Bridge.adoptServerBody()` runs.
- A separate per-body path state. The secondary requests its own path and calls its own `PathFindBehavior2:update()` each zombie update; it does not advance the primary companion's path state.
- Stores the secondary persistent outfit ID in a namespaced field on Stay With Me's persistent store and re-registers the body on `OnZombieCreate` when that ID returns after a chunk reload. This prevents a third spawn when companion 2 is outside the currently loaded cell; `status()` reports `saved-not-loaded` in that case.
- Rejects unexpected spawn results unless the game returns exactly one NPC; every returned body is rolled back on an invalid or multi-body result.
- Does not clear the saved identity when a body is merely unavailable or its identity cannot be read. Removal keeps the saved ID/marker until the zombie list confirms that the exact body is absent; an unverified removal fails closed.
- A right-rear follow goal, minimum spacing from the primary body, hysteresis-based separation relief, exact-floor/coordinate-verified stand-square selection, path throttling, and persistent Follow/Wait/Stay mode. Wait/Stay finishes a current climb/door/window/recovery action before cancelling path movement.
- Owner-matched movement gait: copies the player's `WalkSpeed`, switches to Run when the player runs or the companion is far behind, and applies the walk type before advancing its path.
- A weak-key registry to avoid scanning ModData for every zombie update.
- A best-effort adapter to Stay With Me's radial wheel so the second companion can be spawned and commanded in-game without a Lua debugger.

## What it does not do yet
- It does not provide an independent combat brain, target selection, firearm/melee controller, Stay With Me work/job execution, inventory management, or appearance UI for companion 2. The registered task executors are the bounded same-floor movement waypoint queue plus eight adjacent-only leaf adapters: `lightsOn`, `lightsOff`, `openCurtains`, `closeCurtains`, `openDoors`, `closeDoors`, `openWindows`, and `closeWindows`. These adapters require Companion 2 to already be beside a readable target; they do not provide upstream room scanning, autonomous walking to targets, the full opening chore, or complete traversal behavior. The other 27 upstream task kinds remain unregistered. The original primary companion's combat and task systems are left untouched; Companion 2 still has no general Stay With Me work/chores parity.
- It does not yet implement full Stay With Me door/window/fence/ladder/vehicle traversal handlers for companion 2. The simple adjacent door/window leaf tasks are separate from walking through an opening, selecting a safe crossing point, playing the traversal action, and recovering from a blocked route. The engine pathfinder is advanced independently, but full obstacle parity requires dedicated actor-owned adapters.
- It does not move the primary companion into a left-side formation slot.
- A basic Companion 2 submenu is integrated into Stay With Me's radial wheel for Status, Spawn/Register, Follow, Wait, Stay, and Remove. The menu integration is best-effort and remains subject to testing with other mods that wrap `BridgeRadial`.
- Combat, jobs, inventory, and appearance remain movement-prototype limitations; the radial menu does not imply those systems are independently implemented.
- Primary death/re-adoption, save/load, chunk unload/reload, and interactions with ZombieBuddy, Viewpoint, A-Life, and other mods wrapping `OnZombieUpdate` have not been runtime-validated.
- No successful in-game B42.23 runtime test is claimed.

## Installation
Place this folder in `Zomboid/mods/StayWithMeDualCompanion/42/` with `mod.info` and `media/` beneath `42/`. Enable both Stay With Me and this addon.

## Lua API
Run only after a game has loaded and Stay With Me has initialized:

- `DualCompanion.status()` — registry, secondary mode, and lifecycle/adoption/stale-cleanup guard status.
- `DualCompanion.spawnSecond()` — spawn and register a second companion beside the player. Fails closed if the primary is absent, the registry already contains two live companions, no safe square exists, or required hooks cannot be installed.
- `DualCompanion.registerSecond()` — register an already-existing second live body exposed by Stay With Me's registry.
- `DualCompanion.removeSecond()` — safely release and remove the registered second body; refuses while it is inside a vehicle.
- `DualCompanion.setMode(2, "follow")` — resume following.
- `DualCompanion.setMode(2, "wait")` — stop following at the current position.
- `DualCompanion.setMode(2, "stay")` — same stationary behavior as wait for this prototype.
- `DualCompanion.queueMoveTask(2, x, y, z, label)` — queue a same-floor movement waypoint for Companion 2 (maximum eight).
- `DualCompanion.cancelTasks(2)` — cancel the queued movement waypoints for Companion 2.
- `DualCompanion.queueLightTask(2, x, y, z, true|false)` — enqueue one `lightsOn`/`lightsOff` action for an exact tile. Companion 2 must already be alive, awake, vehicle-free, idle, same-floor, and adjacent to a readable powered light switch.
- `DualCompanion.queueCurtainTask(2, x, y, z, true|false)` — enqueue one `openCurtains`/`closeCurtains` action for an exact tile. Companion 2 must already be idle and adjacent; ambiguous or unreadable curtain targets are rejected.
- `DualCompanion.queueDoorTask(2, x, y, z, true|false)` — enqueue one `openDoors`/`closeDoors` action for an exact tile. Supports only an unlocked, unobstructed, unbarricaded, simple single `IsoDoor`; double/garage doors and `IsoThumpable` are intentionally rejected.
- `DualCompanion.queueWindowTask(2, x, y, z, true|false)` — enqueue one `openWindows`/`closeWindows` action for an exact tile. Locked/perma-locked windows cannot be opened; smashed, destroyed, and barricaded windows are rejected.

The addon does not automatically spawn a second NPC on load. Call `spawnSecond()` deliberately after confirming the primary companion is present.

## In-game validation

Before using this on an important save, follow [`TEST_PLAN.md`](TEST_PLAN.md) on a backup save. It covers Follow/Wait, chunk reload, save/reload, third-body rejection, removal, and integration with ZombieBuddy, Viewpoint, and Project A-Life.

## Automated regression checks

From the repository root, run all four suites: `lua5.1 tests/lua/test_dual_companion_lifecycle.lua`, `lua5.1 tests/lua/test_dual_companion_social.lua`, `lua5.1 tests/lua/test_dual_companion_world_coordinator.lua`, and `lua5.1 tests/lua/test_dual_companion_task_runtime.lua`. The PR CI parses the Lua 5.1 sources and inspects the B42.23.0 runtime fixture at `pz42.23/projectzomboid.jar`. Passing these checks validates mocked lifecycle/lease/task contracts and the inspected API surface only; it does not prove in-game movement, task-family parity, or compatibility with other mods.

## Required validation sequence before treating this as usable
1. Back up the save and enable both mods.
2. Confirm `DualCompanion.status()` reports lifecycle, adoption, and cleanup guards on after spawning.
3. Call `DualCompanion.spawnSecond()` once; confirm the primary `Bridge.body` identity has not changed and the registry contains two live bodies.
4. Test the second body following while the primary companion follows; test wait/follow independently.
5. Test primary death/re-adoption and confirm the second body is not removed by stale-body cleanup.
6. Test doors, windows, fences, stairs, cars, combat, tasks, save/load, and chunk unload/reload.
7. Check the console for `[DualCompanion]` errors and verify the original companion still behaves normally.
8. Repeat with the full mod stack, especially ZombieBuddy, Viewpoint, and Project A-Life.

Do not use this prototype on the only copy of an important save. If a test fails, disable the addon and restore the backup. If `status()` reports `saved-not-loaded`, do not call `spawnSecond()` again; load the area containing the saved companion first.


## v0.4.17 hot-path optimization

- The secondary lifecycle wrapper no longer probes `getPersistentOutfitID()` for every unrelated zombie update. It handles only exact bodies already registered by the addon's lifecycle path.
- Exact identity recovery remains handled by `OnZombieCreate` and the throttled world-list/registry refresh, keeping JNI identity reads out of the per-zombie update hot path.
- A regression test instruments an unrelated zombie's persistent-ID getter and asserts zero calls while preserving the original `Bridge.onZombieUpdate` routing.


## v0.5.0 — isolated controller-context foundation

- Added a per-body controller context with separate combat, task, inventory/equipment, appearance, traversal, formation, path, and control state tables.
- The primary body is exposed only through a read-only inspection snapshot; the addon does not route its AI through the secondary controller.
- Added `DualCompanion.getControllerState(1|2)`, which returns defensive copies for diagnostics and does not expose mutable controller internals.
- Added lifecycle regression coverage proving the primary and secondary snapshots do not alias and that editing a returned primary snapshot cannot change the secondary snapshot.
- **This is architecture groundwork, not feature parity.** Combat execution, task execution, inventory/equipment operations, appearance UI/persistence, traversal handlers, and multi-body formation control are not yet wired to independent engines. Existing Companion 2 behavior remains Follow/Wait/Stay with pathing and spacing.

- Added functional secondary formation selection: Left, Right, and Rear. The selected slot is stored in the primary save's Dual Companion settings and mirrored to the exact secondary's ModData; it is restored when a new Java wrapper is created after chunk reload.
- The formation menu only changes Companion 2's goal offset. It does not reposition/teleport the primary or bypass collision.


## v0.5.1 task-queue boundary

The movement queue is transient runtime state and is not persisted across save/reload. It rejects cross-floor destinations; stairs, ladders, doors, fences, and other traversal interactions remain unimplemented. This queue is not independent Stay With Me job parity.


## Social and arbitration foundations (not full gameplay)
- `DualCompanionSocial.lua` v2 stores relationship data under `Bridge.store.dualCompanionSocial`, migrates v1 records additively, and binds the two social slots to the exact saved primary/secondary body IDs once both are available.
- Added `DualCompanionWorldCoordinator.lua`, a runtime-only target lease registry with owner/task validation, expiry, renew/release, and concurrent reservations for different targets.
- Stores directed pair edges by explicit stable IDs; Companion 1 and Companion 2 player routes do not share scores.
- Generic relationship events cannot directly write Romance; only an explicit accepted response can open the route. Pending/accepted/declined proposals cannot be spammed or reset. Shared Life additionally requires mutual close-friend trust/friendship and low tension.
- Romance proposals require separate trust/friendship/affection thresholds and a separate explicit yes/no/later response for each companion.
- Companion-to-companion edges reject romance, affection, and jealousy writes; the intended bond is Close Friends only.
- Duplicate event cooldowns, per-edge daily caps, bounded values, and a speaker/target dialogue queue are included.
- Added `COURTSHIP_GUIDE.md`, `PARITY_AUDIT_B42.23.md`, and regression coverage for lifecycle/social identity binding, v1 save migration, proposal consent, close-friend gating, dialogue speaker identity, and lease ownership/expiry.
- PR CI now parses both new Lua modules and runs the lifecycle, social, and world-coordinator test suites.

**Important:** this is a data/rules foundation only. It is not yet wired to in-game relationship events, NPC response logic, UI, dialogue content/rendering, startup setup, or the independent Stay With Me combat/job/inventory systems. It must not be advertised as completed romance or full dual-companion gameplay. Run both Lua test files before treating the social core as verified.

The resource coordinator is not yet called by the Stay With Me job/loot/door/chore implementations. It is a tested-by-design arbitration API foundation, not proof that live NPC tasks currently reserve targets.

The upstream source audit is based on the actual Stay With Me source in `Bridge/common/media/lua`; it documents why the original combat/task/inventory/appearance/traversal modules cannot safely be duplicated by copying a diagnostic context or temporarily swapping global singleton references.


## v0.5.2 — fail-closed actor identity registry foundation

- Added `DualCompanion.Registry.resolve(1|2)` with explicit `unconfigured`, `saved-unloaded`, `loaded`, `dead-confirmed`, `ambiguous`, and `unreadable` states.
- Resolves each slot only by its saved persistent outfit ID. It counts all matching IDs across the companion registry and rejects duplicate IDs or an ID that resolves to the other slot.
- A failed persistent-ID/JNI read makes uniqueness unprovable and blocks control; it never selects the first candidate.
- Chunk unload, unreadable identity, confirmed death, duplicate identity, and wrapper recovery invalidate the prior actor generation. A recreated wrapper gets a fresh generation so stale callbacks can be rejected.
- `DualCompanion.Registry.getContext(2, persistentId, generation)` returns the mutable context only for the addon-owned secondary slot and only when the exact ID/generation is still current. Slot 1 remains owned by upstream Stay With Me.
- `DualCompanion.Registry.isCurrent(...)` validates slot, persistent ID, generation and exact body wrapper. `snapshot(slot)` returns diagnostic metadata without exposing the mutable context.
- Regression coverage now includes duplicate/cross-slot identity collisions, unreadable JNI identity, chunk unload/reload generation changes, stale context rejection, and primary-context ownership.
- This is a lifecycle/controller boundary. It does not yet provide independent combat, jobs, inventory, appearance, or traversal behavior.


## v0.5.4 — actor-owned obstacle traversal foundation (partial parity)

- Added a secondary-owned traversal state machine for ordinary doors, openable windows, intact-window climbing, and positively identified low fences. It is integrated into the secondary update path and does not call `BridgeMove`, `BridgeRoute`, or `BridgeLadder` for slot 2.
- Each interaction is bound to the exact persistent ID, actor generation, action owner/token, object key, world square, and a renewable WorldCoordinator lease.
- The target is revalidated every update. If the actor is busy, moves away, loses its lease, the object changes, the primary is using the same obstacle, or identity becomes ambiguous, the action yields/cancels and releases its own lease.
- Door opening uses the secondary body's key inventory via `BridgeDoors.hasKey(door, body, true)`; force-locked and custom-locked doors are rejected. Double-door obstruction is checked.
- Garage doors are deliberately rejected until vehicle-clearance checks are implemented; no attempt is made to open them blindly.
- Regression tests cover ordinary/keyed/locked/force-locked/custom-locked doors, primary conflict, garage fail-closed behavior, window opening and climbing, low/high fence handling, actor movement verification, active-climb cancellation, Wait-mode completion, identity loss during a climb, lease theft, and live secondary door/fence detection.

Still incomplete: high/tall fences, smashed-window glass cleanup, ladders/stairs across floors, garage/vehicle traversal, route planning parity, and the complete Stay With Me traversal behavior. The current controller is not yet full traversal parity and has not been validated in the user's live mod stack.


## Combat extraction status

The new `COMBAT_EXTRACTION_MAP_B42.23.md` records the exact client singleton state and server protocol blockers. The addon now has an actor-local combat context, target ownership, and an explicit `Combat.findTarget` selector (spatial-index scan around actor/player, threat ranking, lease-aware fallback, scan throttling, and a bounded fallback scan). It is not yet wired to an autonomous combat tick. Only `defend` and `passive` policy flags are exposed; neither is an autonomous attack mode yet. It still does not execute attacks: `BridgeFight` owns shared melee/footwork/fatigue state, `BridgeGunfight.update` rejects non-primary bodies, shot/reload callbacks are singleton-owned, and the server currently resolves one `bodyId` per player record. Do not treat target reservation as combat parity.


## v0.5.5 — actor-owned combat target ownership (not attack parity)

- Each actor context now owns independent combat/footwork/weapon state tables.
- Added stable target identity validation, health/death/floor/range/visibility checks, companion exclusion, primary-target conflict rejection, and target leases.
- Explicit `Combat.findTarget` scans the spatial index around actor/player, ranks threats using player/self distance plus the upstream speed score, skips foreign target leases, throttles per-actor scans, and caps the full-list fallback.
- Target leases renew while valid, are dropped on identity changes or lease theft, and are released on passive mode, Wait/Stay, or actor invalidation.
- Combat policy flags currently accept only `defend` and `passive`; these do not implement autonomous attacks and target selection is not yet wired to a combat tick.
- This version still has no independent melee execution, firearm execution, hit confirmation, fatigue/footwork AI, reload state machine, or actor-aware server shot/reload protocol. See `COMBAT_EXTRACTION_MAP_B42.23.md`.


## v0.5.6 — actor-owned task lifecycle boundary (not job parity)

- Added `DualCompanionTaskRuntime.lua`, a separate job lifecycle controller for slot 2. It validates the exact persistent ID and generation, uses its own bounded `jobQueue/activeJob` state, and never calls or swaps the upstream `BridgeTask`, `BridgeChores`, `Bridge.body`, or `BridgeRoute` singleton.
- The secondary tick loop gives an active registered job handler control of that actor's tick before Follow movement. Actor invalidation never invokes callbacks on a possibly stale Java wrapper and does not release an active job's world lease while its side effects may still require rollback; the coordinator's 30-second lease TTL provides bounded recovery after renewal stops.
- Target-bound jobs acquire an exclusive WorldCoordinator lease before starting, renew it while active, and release it with the exact owner/task/token tuple. Callback exceptions, invalid results, timeout, reentrancy, corrupt queues and stale generations fail closed.
- Added `tests/lua/test_dual_companion_task_runtime.lua` and included it in the PR's Lua 5.1 and B42.23 fixture workflow.
- Added `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`, which maps 35 explicit upstream task-kind registrations and documents the shared task/chore/async callback dependencies that must be extracted before enabling each handler.

**Important:** eight narrow upstream leaf task kinds are registered, but the full Stay With Me job catalogue is not implemented for Companion 2. This runtime is not yet a working chop/loot/clean/farm/animal-care/deposit/needs/chores system. Each remaining task family requires its own actor-safe adapter, rollback contract, and copied-save validation. Check the latest PR CI; mocked tests do not substitute for an in-game B42.23 test with the full mod stack.


## v0.5.9 — retryable task rollback and lease settlement (not job parity)

- Task Runtime API v3 requires every registered task handler to implement `start`, `update`, and `cancel`; a handler without explicit rollback is rejected before enqueue.
- Cancellation is two-phase: the handler rollback must succeed before the runtime releases its exact world-resource lease and clears the active job.
- Failed or throwing rollback keeps the active job and lease in `cleanup-pending`; ordinary task updates are blocked until cleanup settles.
- Cleanup retries use a bounded 1-second monotonic backoff. If rollback succeeds but lease release fails, the runtime retries only lease release and never repeats the already-successful rollback.
- If the exact lease has been lost or replaced, the runtime settles the job only after rollback and never releases another owner's replacement lease.
- Regression tests cover false/throwing rollback callbacks, retry backoff, coordinator release failure/recovery, lost lease ownership, and completion cleanup.
- Eight adjacent-only actor-safe world-toggle leaf handlers are registered (`lightsOn`, `lightsOff`, `openCurtains`, `closeCurtains`, `openDoors`, `closeDoors`, `openWindows`, `closeWindows`). They are not full Stay With Me chore parity: they require an already-adjacent target and do not provide room scanning, autonomous navigation, full animations, or the other 27 upstream task kinds.


## v0.6.0 — first actor-safe light-switch leaf adapters (partial task parity)

- Registered the upstream task kinds `lightsOn` and `lightsOff` through one shared adapter factory. The handlers are owned by Companion 2's Task Runtime and never call `BridgeTask`, `BridgeChores`, `Bridge.body`, or `BridgeRoute`.
- Added `DualCompanion.queueLightTask(2, x, y, z, true|false)`. Coordinates must be bounded integers; desired state must be a boolean. Only slot 2 is accepted.
- The adapter resolves an exact, unambiguous `IsoLightSwitch` from the requested square, verifies object liveness, readable activation/power state, and requires Companion 2 to be alive, awake, vehicle-free, idle, on the same floor, and within adjacent interaction distance. It checks the actual activation state after toggling.
- A shared WorldCoordinator lease is acquired before the first world mutation. Already-correct switches complete idempotently without toggling.
- Rollback intent is copied into bounded per-job handler state before the engine toggle. If the engine partially mutates and the post-state cannot be verified, cancellation restores the original state only if the switch still has the exact state this job intended to create; it never overwrites a third-party state change.
- Tests cover on/off verification, idempotent no-op, primary-slot rejection, numeric-string and non-boolean input rejection, foreign lease contention, partial-mutation rollback, no-power rejection, and out-of-range rejection.
- This is deliberately an adjacent-only leaf action, not the complete upstream opening planner: no target discovery, pathing, obstacle traversal, speech/sound parity, or bulk queue is claimed. The other 33 upstream task kinds remain disabled until separately audited.


## v0.6.3 — fail-closed formation position sampling

- Follow formation now reads owner, primary, and secondary coordinates through one protected finite-number sampler.
- Non-finite offsets, failed JNI coordinate reads, invalid separation distance, or unavailable actor positions stop the current route tick and preserve actor ownership rather than throwing from the zombie update hook or issuing a path to an invalid coordinate.
- Queued movement uses the same protected body-position sampler and enters `position-unreadable` instead of dereferencing a stale body.
- Forward obstacle detection and traversal progress sampling also use the protected position read; stale coordinates cannot escape into the zombie update hook or feed an invalid forward-vector fallback.
- Controller snapshots expose `formation.lastGoalFailure` with a specific owner/primary/secondary/goal failure reason for diagnosis.
- Regression tests inject throwing coordinate accessors on both Companion 2 and the owner and assert the update hook remains safe and does not advance the path.
- This is a fail-closed guard, not dynamic collision avoidance or a completed formation controller.

## v0.6.2 — actor-owned simple door/window leaf adapters

- Adds `openDoors`, `closeDoors`, `openWindows`, and `closeWindows` through the same shared world-toggle transaction and exclusive target lease used by lights/curtains.
- Calls `IsoDoor:ToggleDoor(secondaryBody)` and `IsoWindow:ToggleWindow(secondaryBody)` directly. It never calls `BridgeMove.toggleDoor`, because that upstream helper can resolve the primary player through `BridgeData.owner()`.
- Rejects double/garage doors, locked/barricaded/obstructed doors, smashed/destroyed/barricaded windows, locked/perma-locked windows when opening, ambiguous targets, stale objects, and unreadable state.
- Bumps Task Runtime API to v6 and addon/mod metadata to `0.6.2`.
- These are adjacent-only leaf operations, not room scanning, pathing, stand-square selection, multi-tile door handling, or full `BridgeTaskOpenings` parity.

## v0.6.1 — actor-safe curtain leaf adapters and shared world-toggle transactions

- Added the upstream task kinds `openCurtains` and `closeCurtains`, using the same generic verified world-toggle state machine as `lightsOn` / `lightsOff`. The four kinds now share one validation, state-snapshot, postcondition, cancellation, and rollback implementation.
- Added `DualCompanion.queueCurtainTask(2, x, y, z, true|false)`. It accepts only slot 2, bounded integer tile coordinates, and a strict boolean desired state.
- Curtain lookup supports an exact `IsoCurtain` object or the exact curtain returned by a parent `IsoWindow` / `IsoDoor` object's `HasCurtains()`. Multiple distinct curtains on one target square are rejected as ambiguous.
- The adapter uses `BridgeMove.toggleCurtain(body, curtain)` only as a body-explicit leaf toggle. That function is inspected as not reading or swapping `Bridge.body` and does not write the primary route/task state. The addon's task runtime still owns the exact world-resource lease.
- Both light and curtain actions require a live, awake, vehicle-free Companion 2 in the neutral `idle` action state, at the same floor and adjacent to the target. Unknown or foreign action states fail closed.
- Regression coverage includes direct curtain lookup, parent-window lookup, open/close verification, already-open no-op, ambiguous target rejection, partial mutation followed by rollback, and lease settlement.
- Task Runtime API is now v5; addon/mod metadata is `0.6.1`.

This remains adjacent-only leaf behavior. It does not scan rooms, path to distant targets, reproduce upstream stand-square selection, process batches, or implement door/window traversal or the full `BridgeTaskOpenings` planner. Only 8 of 35 upstream task kinds are registered; the other 27 remain disabled.


## v0.6.4 — bounded collision-aware formation stand selection

- Follow now resolves its desired endpoint against the existing Stay With Me Bridge.standSquareOk validator using a maximum of 13 deterministic nearby candidates.
- Candidate endpoints are checked for minimum clearance from the owner and primary companion. If no safe square can be proven, Companion 2 yields the route tick and records a diagnostic instead of pathing into an occupied/blocked endpoint.
- The selector is endpoint-only: the secondary's own PathFindBehavior2 remains the sole route executor. No upstream primary route/task state, collision flags, or actor identity is changed.
- Regression coverage includes owner/primary clearance, all-candidates-blocked, throwing JNI validator, and recovery when validation becomes available.
- This reduces endpoint overlap risk; it is not full dynamic collision avoidance or a guarantee against moving crowds, tight corridors, or multi-body path contention.


## v0.6.5 — exact-floor formation candidate validation

- Verifies every candidate returned by `getGridSquare(x, y, z)` against its actual X/Y/Z before it can become a Follow destination. A stale or malformed lookup cannot silently route Companion 2 to another tile or floor.
- Requires the requested formation goal to be on the owner's current floor. The primary companion's horizontal separation is applied only when it is on that same floor; a primary on a different floor no longer incorrectly blocks all candidates.
- Moves the thirteen deterministic candidate offsets into a module-local constant, avoiding repeated nested-table allocation on every secondary zombie update.
- Adds regressions for wrong-floor grid lookup, cross-floor primary handling, blocked candidates, JNI exceptions, and recovery.
- This remains bounded endpoint validation, not dynamic collision avoidance, pairwise route reservation, or complete traversal parity.


## Opt-in Sim Life activity dispatch (2026-12-26)

- Added `DualCompanionSimLifeScheduler.lua`: an actor-owned scheduler connected to the existing TaskRuntime and SeatResolver. It dispatches verified chair rest through `enqueueSitSeat(2, 5)` and safe eating from Companion 2's own direct inventory through the actor-owned `eatFood` handler; it does not call Viewpoint's `SWMChill` or Original `BridgeTask` singletons.
- Autonomy is persisted per Companion 2 profile and is **disabled by default**. Enable/disable through `DualCompanion.SimLife.setAutonomy(2, true/false)` or the Companion 2 radial submenu's Enable/Disable Sim Life autonomy action. The setting remains off by default.
- The scheduler runs only in explicit `stay` mode, with no other active/queued task, no queued movement, no combat target, no active traversal, and a neutral actor state. A bounded nearby-zombie scan examines at most 256 entries and treats unreadable/oversized results as unsafe; living same-floor threats within 8 tiles block or interrupt rest.
- Rest is considered only during the in-game bedtime window (22:00–06:00) or when the saved energy need is below 25; the scheduler reads the actual game clock and fails closed if it cannot. A completed rest night is persisted per Companion 2 profile to prevent repeated night rests after context/chunk recreation (unless energy is still critically low).
- A rest lasts at most 90 seconds **after the chair handler confirms the actor is actually seated**; approach and sit-down animation time do not consume the rest duration. Decisions are rate-limited to 30 seconds after task settlement, and the chair search radius is 5 tiles. It records a completed activity only after TaskRuntime confirms stand-up rollback and lease release. Threat, mode change, disable, or missing task causes interruption; pending cleanup retains ownership.
- This is an incremental decision-to-task layer, not full Sim Life parity. The verified autonomous task adapters currently cover chair rest and eating safe food already inside Companion 2's own direct inventory. Cooking, shared meals, food preparation/transfer, cleaning, hobbies, shower/wash, bed sleep, dialogue and other activities remain unimplemented. In-game B42.23 verification is still required.


## Companion 2 passive needs progression (v0.6.16)

- When Companion 2 autonomy is explicitly enabled, the existing actor scheduler advances profile-only needs using `GameTime:getWorldAgeHours()`.
- Awake and verified chair-sitting use separate energy rates; hunger, social, fun and hygiene continue to progress with in-game world age.
- Fractional drift is persisted, needs remain bounded to 0–100, large catch-up is capped at 24 world hours, and world-age rollback resets the baseline safely. A legacy profile establishes its baseline on the first opt-in scheduler update without retroactive drain.
- This does not change vanilla moodles, health, inventory, movement, or Companion 1. It does not yet provide food consumption, hygiene actions, social interactions, or a complete daily routine.
- The exact B42.23 GameTime method signatures are checked by the runtime workflow. Need rates are initial tuning values and require copied-save gameplay validation.



## Companion 2 autonomous eating (v0.6.17)

- When opt-in autonomy is enabled in Stay mode and profile hunger falls below 45, the scheduler may queue one actor-owned `eatFood` task if a safe food item exists in Companion 2's own direct inventory.
- Food is re-resolved by item ID + full type and must still belong to the exact actor inventory at validation, start and commit. Rotten, raw meat, burnt and frozen food is rejected; unreadable safety APIs fail closed.
- The adapter uses the exact `IsoZombie`'s `Eat` bump animation and removes only the verified food object from that actor's own `ItemContainer`. It rejects multi-count stacks, drainable/multi-use foods, foods with `replaceOnUse`, and hand-required dependencies until safe split/replacement handling is implemented. It does not call `BridgeTask`, `BridgeCare.consume`, `IsoGameCharacter.Eat`, transfer items, or access Companion 1; vanilla Nutrition/Stats are not changed by this profile-only activity.
- The task is one-shot and cancellable before commit. Sim Life records the eating activity and hunger recovery only after TaskRuntime reports a newer, settled `completed` revision.
- This is not cooking or shared-meal support. It does not search containers, ground items, or another actor's inventory. Live animation, item consumption, save/reload and full-mod-stack checks remain release gates.
