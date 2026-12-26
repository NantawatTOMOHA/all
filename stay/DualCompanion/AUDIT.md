# Dual Companion source audit (B42.23)

## Audit conclusion

A safe, complete two-companion implementation cannot be achieved by adding a second path-follow call to the existing addon. The original Stay With Me source has a single-body runtime model. This branch therefore remains a guarded prototype and is intentionally not merge-ready.

## Confirmed single-body coupling in the original source

Reviewed against `main` at the time this prototype was extended:

1. `common/media/lua/shared/BridgeCompanion.lua`
   - `BridgeCompanion.bodies()` can enumerate marked bodies, but enumeration is not a second-companion lifecycle or ownership implementation.
2. `common/media/lua/client/core/BridgeBodyAI.lua`
   - `Bridge.onZombieUpdate(zombie)` only drives the body referenced by `Bridge.body`.
   - A marked body that is not `Bridge.body` is released as a stray body. This is why the addon installs a guarded event adapter for an explicitly registered secondary body.
   - The body update pipeline references shared `BridgeMove`, `BridgeFight`, and `BridgeTask` state. Calling that pipeline for two bodies would cross-contaminate their state.
3. `common/media/lua/client/BridgeMain.lua`
   - `Bridge.adoptServerBody()` replaces the singleton `Bridge.body` and resets the shared movement/fight controllers.
   - Follow pathing reads `Bridge.follow`, `Bridge.target`, and `Bridge.lastPath`.
   - Save/restore snapshots one body's inventory, mode, position, target, and fight state.
4. `common/media/lua/client/core/BridgeCommands.lua`
   - Stop, follow, wait, and combat commands mutate singleton `Bridge`, `BridgeMove`, and `BridgeFight` values.
5. `common/media/lua/client/ui/BridgeRadial.lua`
   - Existing radial options are built around `Bridge.body` and shared task/combat state; there is no per-companion selection layer.

## v0.4.13 follow-up audit

- Registry refresh now treats a failed Java `isDead()` read as unknown, not as dead. A failed ModData read also does not clear a weak registration; only a readable marker explicitly cleared by the addon releases it.
- Companion counting is conservative: a registered body whose death state cannot be read is counted as potentially live, preventing a transient JNI read failure from allowing an accidental third companion.
- `OnZombieCreate` re-registers only when the exact persistent outfit ID matches the ID stored for companion 2. It no longer depends on `BridgeCompanion.isBody()` being ready during the creation callback, which may run before the registry is rebuilt.
- Follow/Wait/Stay selection, status reporting, removal, recovery, and stale-drop protection are bound to the exact saved secondary ID rather than whichever non-primary marked body happens to be enumerated first. The spawn path also fails closed if the primary liveness API cannot be read.
- All post-creation rollback paths verify the spawned body is absent from the live zombie list. Unexpected multi-body results attempt cleanup for every returned body even if one removal fails; an unverifiable rollback is reported as such rather than described as successful.
- Adoption and stale-cleanup guards now protect only the exact saved secondary ID (or its already-registered runtime object), not every NPC carrying a generic marker. The temporary `BridgeData.foreign` hook is restored only if it is still this addon's hook; if the foreign predicate is unavailable, the cleanup pass fails closed.
- If removal cannot be verified because the world-list read fails, the addon attempts to re-humanize the body before retaining its saved identity.
- Removal verification now checks both the transient Java object and the persistent outfit ID across the loaded zombie list; unreadable list entries make absence unprovable and preserve the saved identity.
- `removeSecond()` now aborts before world removal if `Bridge.unhumanize()` throws, retains the secondary registration, and attempts to restore its humanized state.
- `valid()` now requires a readable explicit alive state (`isDead() == false`) and a loaded square; unknown JNI death-state reads no longer authorize movement or destructive operations.
- Added a shared strict world-identity inspector. Spawn rollback and Remove require exactly one matching persistent outfit ID and the exact expected object before mutation; after removal, zero matching IDs must remain. Unreadable list entries or duplicate IDs fail closed.
- `dropStale()` now protects the saved secondary ID directly, even when weak registration and candidate enumeration temporarily miss the body.
- Vehicle/sleep checks now fail closed on JNI/API errors. The follower yields if vehicle or sleep state is unreadable; Spawn refuses an unreadable owner vehicle state; Remove refuses an unreadable secondary vehicle state.
- `patchTick()` no longer exits early when the weak secondary registry is empty. It retries lifecycle/adoption/cleanup hook installation on every tick so a late-loaded Stay With Me API or an off-chunk saved secondary cannot prevent guard installation.
- `status()` now exposes the primary persistent ID, saved secondary ID, and strict loaded-world identity result so in-game tests can distinguish a registered body, an off-chunk identity, unreadable world state, and duplicate IDs.
- `removeCreatedList()` no longer stops cleanup at the first unreadable Java list entry; it attempts verified removal for every entry it could read and reports failure if any entry was unreadable or any removal remained unverified.
- Failed spawn rollback no longer silently discards an NPC when world absence cannot be proven. It makes a best-effort humanize recovery attempt, retains the persistent ID, and registers the orphan in Wait mode so the user can recover/remove it later.
- The follower yields control to all non-neutral/non-path locomotion action states without cancelling the active action/path state, and pauses same-floor path requests when the owner and secondary are on different floors.
- Adds a best-effort radial-wheel adapter for Spawn/Register/Follow/Wait/Stay/Remove/Status; it wraps the existing `BridgeRadial.topEntries` and `ringEntries` functions without editing the original Stay With Me files.
- Adds a secondary-only hysteresis-based separation-relief goal adjustment when the bodies are already too close. It does not change primary collision flags or primary movement state. Wait/Stay lets an in-progress non-locomotion action finish before cancelling path movement.
- Persists the secondary mode in `Bridge.store.dualCompanionMode`; this is authoritative over body ModData during recovery. Registry refresh now registers only the exact saved persistent ID and can recover it even while an obsolete weak reference remains or the transient companion enumeration is unavailable. Status computes a conservative count from the primary and weak registration even if registry enumeration fails.
- A dead Java wrapper clears the saved slot only if it still has a loaded world square, reducing the risk of treating a stale unloaded-chunk object as the actual dead secondary. Radial callbacks catch action errors and report failures without propagating them into the shared wheel's global disable guard.

## What this prototype changes

- Adds `DualCompanion.spawnSecond()`, which creates a second body using the game's `addZombiesInOutfit` API and Stay With Me's `Bridge.humanize` setup, without assigning it to `Bridge.body`.
- Checks for a live primary, counts live companion bodies from both the registry and loaded zombie list to enforce the two-body cap, validates a spawn square using `Bridge.standSquareOk`, and checks required APIs before spawning. It intentionally avoids `Bridge.spawnSpot()` because that helper resets the shared `BridgeRoute` planner. It removes the new body if humanization or guard installation fails. During humanization it temporarily suppresses Stay With Me's global gesture-reset call and restores the global apply-once table so the primary's action queue/gesture state is not reset.
- Stores a secondary marker and Follow/Wait/Stay mode in that body's modData.
- Stores the secondary persistent outfit ID in `Bridge.store.dualCompanionBodyId`; this is a namespaced store field and blocks a new spawn while the second body is outside the loaded cell. The ID is cleared only when the exact saved persistent outfit ID is confirmed on the body being removed or its death is observed; an unknown Java-object state is not treated as death.
- Requires `addZombiesInOutfit` to return exactly one body. Empty, invalid, or unexpected multi-body results are rolled back by attempting to remove every returned body.
- Removal retains the saved ID and marker until the loaded zombie list confirms that the exact secondary is absent, then clears the store using the persistent ID captured before removal (so a removed Java object need not remain queryable). If the list cannot be inspected or the body remains present, removal reports failure and keeps the identity to prevent duplicate spawning.
- Restores `Bridge.creating`, `Bridge.applied`, and the temporary gesture-reset hook to their prior values after guarded operations, including failure paths.
- Uses `Events.OnZombieCreate` to re-register the body when its persistent outfit ID matches the saved secondary ID, without adding a per-zombie-update ModData scan.
- Keeps secondary-body references in a weak-key table to avoid per-zombie ModData lookups on every zombie update.
- Wraps `Bridge.onZombieUpdate` rather than replacing the `Events.OnZombieUpdate` callback. Stay With Me's timed/profiling event handler remains registered and calls the wrapped function dynamically. Explicitly registered secondary bodies bypass the original singleton AI/release path; all unregistered zombies continue through the original function.
- Adds a temporary `Bridge.companionBodies()` filter while `Bridge.adoptServerBody()` executes, preventing its stale-body cleanup from deleting the registered secondary.
- Protects the exact registered/saved secondary from `Bridge.sweepStaleBodies()` and `Bridge.restartPass()` by treating it as foreign during those cleanup calls; protects ID/online-ID/near-position matches in `Bridge.dropStale()`.
- Installs cleanup/adoption guards as early as the addon can see the original APIs, and also retries them on game start/ticks. The cleanup guards recognize the exact saved persistent outfit ID even before the weak runtime registry is rebuilt.
- Advances the secondary's own `PathFindBehavior2:update()` and stores its own path state. It mirrors the stock guest-follow gait contract by copying the owner's `WalkSpeed` and selecting Run/Walk from owner movement and distance. It does not call or mutate `BridgeMove` or `BridgeFight`.

## Known risks / incomplete requirements

- The addon can create one secondary body through `spawnSecond()` and can register an existing secondary through `registerSecond()`. This is not a full recruit/relationship workflow and does not create an independent Stay With Me save profile.
- No dedicated combat AI, target acquisition, task execution, inventory management, appearance persistence, or complete death/respawn handling exists for companion 2.
- The original single-body save/restore and re-adoption flows have not been comprehensively adapted for a second body. The addon guards known stale-body removal paths but this does not prove every lifecycle path is covered.
- Primary-left / secondary-right formation is incomplete: only the secondary right-rear goal is implemented.
- The radial integration is a thin wrapper over the existing wheel, not a standalone menu. It adds only the second-companion controls and does not make the original combat/task/appearance systems per-companion.
- The function adapter changes `Bridge.onZombieUpdate` while preserving the timed `Events.OnZombieUpdate` callback. Other mods that cached the old function reference can still bypass the adapter; test with the user's full mod stack (especially ZombieBuddy, Viewpoint, A-Life, and other mods wrapping this API).
- No Build 42.23 in-game runtime test has been performed. The GitHub write/readback checks prove repository contents only, not game compatibility.

## Required validation matrix

| Scenario | Expected result | Status |
|---|---|---|
| Spawn with no live primary | Clear failure, no NPC created | Source-guarded; runtime untested |
| Spawn when two live companions already exist | Clear failure, no third NPC created | Source-guarded; runtime untested |
| Second body exists in an unloaded cell | Persistent ID blocks a third spawn; status says saved-not-loaded | Source-implemented; runtime untested |
| Second body object is recreated after chunk reload | Exact saved persistent ID re-registers it even before registry rebuild | Source-implemented; runtime untested |
| Spawn with no safe square or missing API | Clear failure before/rollback after creation | Source-guarded; runtime untested |
| Spawn API returns zero, invalid, or multiple bodies | Remove every returned body and refuse partial registration | Source-guarded; runtime untested |
| Register invalid/missing second body | Clear failure, no state mutation | Source-guarded; runtime untested |
| Spawn/register valid second body | Secondary marker and mode are stored in ModData and the persistent save store | Source-implemented; runtime untested |
| Radial submenu | Status, Spawn/Register, Follow, Wait, Stay, Remove actions appear in the existing wheel | Source-implemented; runtime untested |
| Mode after chunk recovery | Saved store mode restores Wait/Stay/Follow even if body ModData is unavailable or stale | Source-implemented; runtime untested |
| Unregistered zombie update | Original Stay With Me handler still receives it | Source-implemented; runtime untested |
| Registered secondary update | Original singleton body handler is bypassed for that body only | Source-implemented; runtime untested |
| Wait/stay then follow | Only secondary path controller changes | Source-implemented; runtime untested |
| Secondary dies | Saved identity is cleared only when the exact persistent ID matches and the dead body still has a loaded world square | Source-guarded; runtime untested |
| Secondary unloads / Java object temporarily unavailable | Retain saved identity; do not classify unknown object state as death | Source-guarded; runtime untested |
| Primary dies/re-adopts | Secondary survives and primary resumes normally | Not validated |
| Combat, tasks, vehicles, doors, fences, stairs | No regression and no controller conflict | Not implemented/validated for secondary |
| Save/load and chunk unload/reload | Both bodies and modes recover without duplication/loss | Not validated |
| Full user's mod stack | No event-hook conflict or performance regression | Not validated |

## Test/merge policy

Do not merge this branch as a completed feature. First obtain a real second body through a supported spawn/recruit path, then test the entire matrix in B42.23 with a backed-up save. A successful static review or GitHub readback is not a substitute for runtime validation.


## Added automated lifecycle regression harness

- `tests/lua/test_dual_companion_lifecycle.lua` exercises the addon's public lifecycle against mocked Project Zomboid/Stay With Me APIs: spawn, exact saved identity, primary-body isolation, Follow/Wait handoff, one path update per Bridge tick, adoption filtering and direct secondary-adoption rejection, stale cleanup protection, off-chunk duplicate-spawn blocking, OnZombieCreate recovery after a recreated wrapper, unreadable vehicle-state fail-closed removal, verified removal, third-body rejection, multi-body rollback, spawn-API exception restoration, and registering/removing an existing second body.
- The PR workflow now runs this harness under Lua 5.1 and has a separate B42.23 runtime-inspection job against `pz42.23/projectzomboid.jar`.
- The runtime job must confirm GitVersion `bda9fe80f6`, Java class-file major version 69, and the specific path/world-list API signatures before the branch can claim B42.23 runtime API compatibility.
- These automated checks are not a substitute for an in-game test. The current addon remains movement-only for companion 2; combat, jobs, inventory, appearance, obstacle traversal, chunk transitions, and the full user's mod stack still require implementation and/or in-game validation.


## v0.4.15 adoption isolation fix

- The adoption adapter now rejects an adoption request when its candidate is the exact registered or saved secondary body. This is separate from filtering the secondary out of the stale-body list: without the candidate guard, a direct `Bridge.adoptServerBody(secondary)` call could still promote Companion 2 into the singleton `Bridge.body` slot before stale cleanup runs.
- The guard returns before calling the original adopter, records the blocked persistent ID for diagnostics, and leaves normal primary adoption untouched.
- The lifecycle regression harness now simulates the original adopter mutating `Bridge.body`; it verifies secondary adoption is blocked before the original function runs, while primary adoption still executes and the primary reference remains unchanged.


## v0.4.17 safe removal handoff

- `removeSecond()` now yields when the secondary reports a non-locomotion or unreadable action state. It does not call `Bridge.unhumanize`, remove the square/world body, or clear the saved ID while a climb/door/window/combat/recovery/sleep action may own the body.
- Vehicle state retains its explicit fail-closed check and message.
- The lifecycle harness verifies Follow does not advance its path during a simulated climb, resumes after the action yields, and refuses removal while the climb is active. The saved persistent identity is preserved until removal succeeds in a neutral state.


## v0.4.17 update-hot-path audit

- Removed the fallback persistent-ID probe from the `Bridge.onZombieUpdate` wrapper. The prior wrapper queried every unregistered zombie as it passed through the update hook, which was unnecessary work on a high-frequency, high-population path.
- Recovery remains covered by the exact-ID `OnZombieCreate` handler and the throttled `refreshRegistered` scan. This preserves chunk-reload recovery while avoiding a persistent-ID JNI call for every ordinary zombie update.
- Added a regression case that verifies unrelated zombie updates still reach the original handler and do not call `getPersistentOutfitID()`.
- This is a hot-path performance correction, not evidence of independent combat/task AI or full in-game compatibility.


## v0.5.0 controller-context audit

- Introduced distinct per-body state tables for combat, task queue, inventory/equipment metadata, appearance profile metadata, traversal phase, formation slot, path state, and controller ownership.
- The context constructor allocates fresh nested tables for every body. No singleton `BridgeFight`, `BridgeTask`, `BridgeInventory`, or `BridgeOutfit` state is copied or reassigned.
- `getControllerState(1)` marks the primary snapshot as `primary-readonly`; it is inspection-only and must not be used to drive the primary's stock AI. `getControllerState(2)` resolves the exact saved secondary identity.
- The inspection API returns copies, not internal table references.
- The context is currently transient runtime state. Task queues, target references, inventory/equipment mutations, appearance profiles, and traversal execution are deliberately not persisted or executed yet. This avoids writing unverified object references or mutating the primary's singleton controllers.
- No independent combat/task/inventory/appearance/traversal parity claim is made by this revision.

- Formation slot controls are now wired for Companion 2 only. Values are constrained to `left`, `right`, and `rear`; the exact saved secondary identity is required. Slot choice persists in `Bridge.store.dualCompanionFormationSlot` and secondary ModData, then is restored during context construction after chunk reload.
- Formation remains goal-based pathing plus the existing primary-overlap relief hysteresis. It is not a guarantee of collision-free motion in every building or narrow passage; in-game tests remain required.


## v0.5.1 — secondary movement-task queue

- Added a bounded queue of at most eight same-floor movement waypoints for the exact saved secondary identity. Public API: `DualCompanion.queueMoveTask(2, x, y, z, label)` and `DualCompanion.cancelTasks(2)`.
- Queue execution uses only the secondary body's `PathFindBehavior2:pathToLocationF` and `PathFindBehavior2:update`; it does not call `BridgeMove` or write primary controller state.
- Coordinates are checked for numeric finiteness, world bounds, and supported floor range. A floor mismatch is rejected at enqueue and a runtime floor mismatch fails the current queue item safely.
- The executor yields to non-locomotion actions, throttles path requests, retries path API failures, marks arrival/completion, and cancels its own path when a queue item completes or the queue is cancelled.
- The queue is transient and intentionally not serialized. It does not execute Stay With Me job/task kinds (loot, farm, chop, chores, animal care, etc.); it is navigation-task execution only, not task/job parity.
- Automated tests cover queue isolation, path request, completion, invalid coordinates, unsupported floors, and cancellation. These are mocked lifecycle tests; in-game pathing, obstacle behavior, and save/load remain unverified.
