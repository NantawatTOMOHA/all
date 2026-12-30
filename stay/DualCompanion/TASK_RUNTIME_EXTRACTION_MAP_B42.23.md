# Dual Companion — Task Runtime Extraction Map (B42.23)

Source of truth: `stay/Bridge/common/media/lua/client/work` and its `tasks/` directory on repository `main`, package `Bridge` B42.23 (`modversion=0.7.8.1`, `versionMin=42.23`). This is a source-level inventory, not proof of independent task execution.

## 1. Registered task-kind catalogue

The current source scan found 35 explicit `BridgeTask.kinds` registrations across the core and task modules.

| Task kind | Source file |
|---|---|
| `brushTeeth` | `tasks/BridgeTaskBrushTeeth.lua` |
| `chopTree` | `tasks/BridgeTaskChopTree.lua` |
| `cleanUp` | `tasks/BridgeTaskCleanUp.lua` |
| `clearPlants` | `tasks/BridgeTaskClearPlants.lua` |
| `deposit` | `tasks/BridgeTaskDeposit.lua` |
| `eat` | `tasks/BridgeTaskEat.lua` |
| `emptyFluid` | `tasks/BridgeTaskEmptyFluid.lua` |
| `exercise` | `tasks/BridgeTaskExercise.lua` |
| `fillWater` | `tasks/BridgeTaskFillWater.lua` |
| `animalCare`, `tendAnimals` | `tasks/BridgeTaskHutch.lua` |
| `lootArea` | `tasks/BridgeTaskLootArea.lua` |
| `moveCorpses` | `tasks/BridgeTaskMoveCorpses.lua` |
| `openDoors`, `closeDoors`, `closeWindows`, `openWindows`, `openCurtains`, `closeCurtains`, `lightsOn`, `lightsOff` | `tasks/BridgeTaskOpenings.lua` |
| `pryDoor` | `tasks/BridgeTaskPryDoor.lua` |
| `refuelGenerator` | `tasks/BridgeTaskRefuelGenerator.lua` |
| `sit`, `gift`, `read`, `roam`, `lay` | `tasks/BridgeTaskSeat.lua` |
| `shower`, `bath` | `tasks/BridgeTaskShowerBath.lua` |
| `smashWindow` | `tasks/BridgeTaskSmashWindow.lua` |
| `smoke` | `tasks/BridgeTaskSmoke.lua` |
| `fillTroughs` | `tasks/BridgeTaskTroughs.lua` |
| `washSink` | `tasks/BridgeTaskWashSink.lua` |
| `climbLadder` | `BridgeTask.lua` registration of `BridgeLadder.kind` |

`BridgeTaskFeedPlants.lua` contains plant-feed/cure helper and update functions, but the scanned B42.23 work/task sources do not assign it a standalone `BridgeTask.kinds.*` entry. It must not be advertised as a separate registered task kind without finding another registration site.

Additional feature parity outside this kind table:
- `BridgeHeal.lua` is a separate healing controller, not a `BridgeTask.kinds` handler.
- `BridgeChores.lua` is the autonomous planner and calls `BridgeTask.start(...)`; it is not a per-companion task executor.
- `BridgeWorkSelect.lua` supplies task target selection/UI and starts the same singleton task pipeline.

## 2. Shared runtime blockers verified in source

### Core task lifecycle

- `BridgeTask.start(kind, targets, corpseDest, opts)` has no actor parameter. It clears shared loot/deposit state, rejects when the singleton `BridgeTask.active` is set, checks `Bridge.body`, and stores shared chore/target/job state.
- `BridgeTask.cancel(reason)` resolves `Bridge.body`, resets the global `BridgeRoute`, invokes task leave hooks and chore callbacks, then clears the shared queue/current/phase/progress/cache fields.
- `BridgeTask.update(body)` rejects `body ~= Bridge.body` or `BridgeTask.body ~= body` and resets the singleton. The body argument does not make this API multi-actor.
- The singleton also owns job sequence, current target, queue, phase, target caches, animation timers, pending server operations, tool caches, rest/fatigue progress and watchdog state.

### Cross-subsystem coupling examples

| Source | Verified coupling | Required extraction |
|---|---|---|
| `BridgeTaskChopTree.lua` | Shared `BridgeTask.current/queue/phase`, `BridgeRoute.state.spot`, `BridgeFight` fatigue and shared tool/path helpers | Actor-owned chop phase, stamina/rest state, route state, tool reservation and tree lease |
| `BridgeTaskHutch.lua` | Shared `BridgeTask.current/kind/active`, `BridgeInventory`, `BridgeDeposit`, asynchronous hutch result callback | Actor/action-token-addressed request and response, inventory/container transaction, actor-local hutch progress |
| `BridgeTaskTroughs.lua` | Shared pending server request/result state; some operations read `Bridge.body` for owner position | Per-actor pending request ID, actor identity + generation echo, target/resource lease |
| `BridgeTaskRefuelGenerator.lua` | Shared `BridgeTask.refuelPending` and `refuelGeneratorResult` callback | Actor-bound server request/result, exact generator and fuel item reservation |
| `BridgeTaskLootArea.lua` | Shared loot source/destination caches and calls into `BridgeInventory` | Per-actor loot plan, item/container leases and verified transfer transaction |
| `BridgeTaskMoveCorpses.lua` | Shared carry-corpse/progress/rest state and `BridgeFight` fatigue | Actor-owned carry state, corpse lease, verified pickup/drop and fatigue |
| `BridgeTaskOpenings.lua` | Door/window/curtain/light handlers call shared opening helpers and global action state | Actor-local action/animation state plus exclusive world-object lease |
| `BridgeTaskSeat.lua` | Shared seat/bed planning and sit/read/lay/gift/roam state; several helpers default to `Bridge.body` | Actor-local pose/seat reservation and speaker/recipient-specific gift/read state |
| `BridgeTaskExercise.lua` | Shared exercise phase and writes body movement/animation state; uses upstream fatigue | Actor-local exercise clock, animation ownership, fatigue adapter and equipment rollback |
| `BridgeTaskEat.lua`, `BridgeTaskSmoke.lua`, `BridgeTaskBrushTeeth.lua`, `BridgeTaskWashSink.lua` | Shared task completion/chore flags, inventory and timed animation/action dependencies | Actor-local item selection/transaction, needs state, timed action and cancellation rollback |

The list is representative, not exhaustive. Every task family still needs a complete read/write/callback audit before an adapter is registered.

## 3. Safe port order

1. Keep primary `BridgeTask`/Chores untouched. Slot 2 must never call `BridgeTask.start/update/cancel`.
2. Finish generic actor-owned task lifecycle and regression coverage (implemented in `DualCompanionTaskRuntime.lua`).
3. Extract a minimal body-explicit leaf API for one task family, including all globals, caches, animation state, inventory operations, world mutations and async callbacks.
4. Add target/item/container leases before the first irreversible side effect.
5. Require precondition validation, postcondition verification, cancellation rollback and generation checks at every callback boundary.
6. Register only that audited adapter; add copied-save integration tests before adding the next family.
7. Port `BridgeChores` only after task adapters are actor-safe; its planner state, cooldowns, target scan, stuck watchdog and manual-stop behavior must be per actor.

## 4. Runtime contract implemented in the addon

`DualCompanionTaskRuntime.lua` provides:
- Explicit handler registration (`start`, `update`, and mandatory `cancel`; optional `validate`); handlers without an explicit rollback callback fail closed.
- Slot-2 persistent ID + generation validation on enqueue/update/cancel/snapshot.
- Bounded per-actor job queue and timeout; duplicate target jobs are rejected.
- Exclusive world target lease acquired before start, renewed while running, and released with exact owner/task/token.
- Exception/invalid-return handling, task timeout, reentrancy guard, corrupt queue/counter rejection, and invalidation cleanup.
- The runtime is called from the secondary update loop before Follow movement; an active handler owns that actor's tick.

**Eight of the 35 upstream task kinds are registered:** `lightsOn`, `lightsOff`, `openCurtains`, `closeCurtains`, `openDoors`, `closeDoors`, `openWindows`, and `closeWindows`, through adjacent-only leaf adapters documented below. The other 27 kinds remain unregistered. The generic runtime and these narrow handlers must not be mistaken for completed jobs/chores parity.


## 5. Two-phase cancellation and lease settlement (2026-12-25)

A follow-up lifecycle audit found that the first runtime implementation cleared `activeJob` and attempted lease release even when a handler's `cancel` callback returned false or threw. That could expose a world target while the handler still had unrolled-back side effects.

The runtime now enforces this order:

1. Mark the job as `cleanup-pending` and retain it as the actor's active job.
2. Invoke the handler's idempotent `cancel` callback. If it fails, retain the exact lease and retry on a later actor update.
3. Once rollback succeeds, persist `cleanupNeedsCancel=false`. If lease release fails, retry only the lease release; do not invoke a successful cancel callback a second time.
4. Clear `activeJob` only after both rollback (when required) and exact owner/task/token lease release have succeeded.

Cleanup retries use a 1-second monotonic backoff after callback or coordinator failures; this prevents per-frame retry storms. Explicit user cancellation may request an immediate retry, but ordinary actor ticks respect the deadline.

If the coordinator explicitly reports `lease ownership mismatch`, the runtime treats its old lease as lost only after handler rollback succeeds. It clears its stale token and never touches the replacement owner's lease. Coordinator exceptions/corrupt-state errors remain retryable and retain the active job.

Actor invalidation is a separate stale-wrapper boundary. The runtime must not invoke `handler.cancel` on a Java body that may already be unloaded, but it also must not immediately release an active job's world lease while that job may have unrolled side effects. It records the exact target/owner/task/token metadata, stops renewing the lease, drops stale actor references, and lets the coordinator's 30-second TTL expire the reservation. The next coordinator acquisition prunes expired leases. This trades a bounded temporary reservation for avoiding a resource race or unverified rollback.

The update loop checks pending cleanup before timeout handling, lease renewal, or handler update, so ordinary work cannot run while cleanup is incomplete. Unexpected cleanup exceptions no longer force-clear the active job or prematurely release its lease; the coordinator's bounded lease TTL remains the final recovery boundary if the runtime itself cannot complete cleanup.

Adapter contract: every registered handler must supply `cancel`. The callback must be idempotent because a failed/throwing rollback may be retried. They must verify the actor generation and only undo side effects owned by that job. They must not release a resource lease themselves; the runtime owns the exact lease token and release order.

Regression coverage:
- cancel callback returns false once, then succeeds: active job and target lease remain during failure; retry invokes no normal update and releases only after rollback succeeds.
- coordinator release throws/returns false after rollback succeeds: active job and lease remain; retry releases the lease without repeating the already-successful cancel callback.
- start-completed and update-completed jobs whose lease release fails remain in cleanup-pending and are finalized by a later cleanup-only tick.
- queue clearing remains independent: cancel-all removes queued jobs while retaining a failed active rollback for safe retry.


## 6. First actor-safe task adapters: `lightsOn` and `lightsOff` (v0.6.0)

Source: `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskOpenings.lua`. Upstream maps these two kinds to `U.lightUpdate(body, "open"|"close")`, which enters the shared `U.openingUpdate` planner. That planner owns `BridgeTask.queue/current/phase`, route state, and shared stand/path helpers; it is not called by the addon.

The addon implements a deliberately smaller leaf operation:

- `DualCompanion.queueLightTask(2, x, y, z, desiredOn)` accepts only slot 2, bounded integer tile coordinates, and a strict boolean desired state.
- One shared factory registers both kind names, avoiding two independent implementations of the same object-resolution, verification, and rollback logic.
- The handler resolves an `IsoLightSwitch` only from the exact target square's object/special/world-object lists. Enumeration is capped at 128 entries per list; unreadable lists, missing Java APIs, stale objects, non-boolean activation/power state, or missing switch methods fail closed.
- Validation requires a readable actor position, a live/awake/vehicle-free actor in the exact `idle` action state, same floor, and adjacent interaction radius. It yields to climb/combat/recovery/vehicle/sleep/death/unknown states; the handler does not teleport or request a path.
- The WorldCoordinator lease is acquired by Task Runtime before validation/start and is held until the task has completed or rollback has settled.
- Start snapshots the original activation state in the detached per-job state before calling `IsoLightSwitch:toggle()`; success requires a fresh readable post-state equal to the requested state.
- If the toggle partially mutates but the post-state cannot be read, `cancel` attempts rollback only when the live state still equals the state this job intended to create. If another actor/mod has changed the switch to a third state, cleanup refuses to overwrite it and retains the active job/lease for retry.
- If the object unloads, becomes stale, loses power, or cannot be inspected during rollback, cleanup remains pending rather than claiming success.
- Tests cover strict input, slot isolation, on/off state verification, already-correct no-op, foreign lease contention, partial-mutation rollback, no-power rejection, and distance rejection.

Scope limit: this is a direct adjacent switch operation, not upstream planner parity. It does not scan a room for switches, walk to targets, select stand squares, handle doors/windows/curtains, preserve upstream sound/speech behavior, or batch multiple targets. The other 33 upstream task kinds remain disabled. The adapter is a first verified leaf from which later world-action adapters can be designed; it is not a reason to bulk-register the remaining kinds.


## 7. Curtain leaf adapters: `openCurtains` and `closeCurtains` (v0.6.1)

Upstream source: `BridgeTaskOpenings.lua` registers these kinds through `U.curtainUpdate(body, mode)`. That enters the same shared `U.openingUpdate` planner as doors, windows, and lights, including the singleton task queue/current/phase and route/stand state. The addon does not call that planner.

The actor-safe leaf implementation:

- Registers `openCurtains` and `closeCurtains` through the same `makeWorldToggleHandler` factory used by the two light kinds. Validation, detached state snapshots, actual-state verification, and rollback are not separately reimplemented for curtains.
- Exposes `DualCompanion.queueCurtainTask(2, x, y, z, desiredOpen)`; the generic enqueue boundary enforces slot 2, bounded integer coordinates, strict boolean state, exact actor ID/generation, and a canonical `curtain:x:y:z` lease key.
- Resolves either a direct `IsoCurtain` on the exact square or a curtain returned by the exact `IsoWindow` / `IsoDoor` parent's `HasCurtains()`. Distinct multiple candidates are rejected as ambiguous.
- Requires `BridgeDoors.curtainOpen` and `curtainBlocked` to return readable state. Stale object index, destroyed object, missing state adapter, missing toggle API, or unknown state fails closed.
- Calls only the body-explicit `BridgeMove.toggleCurtain(body, curtain)` leaf function. Source inspection shows this function toggles the supplied curtain with the supplied body and does not read/swap `Bridge.body` or mutate `BridgeTask` / `BridgeRoute` state. The full opening planner is not called.
- Requires Companion 2 to be alive, awake, vehicle-free, idle, same-floor, and adjacent to the target. It never teleports or requests an unverified path.
- Uses the shared world-toggle transaction: snapshot the original boolean state before mutation; verify the new state; if verification fails, rollback only to the original state and verify before releasing the exact lease.
- Tests cover direct curtain object lookup, parent-window lookup, open/close, idempotent no-op, multiple-curtain ambiguity, partial mutation rollback, and exact lease cleanup.

Scope limit: no curtain room scan, distant pathing, stand-square selection, batch planner, sound/speech parity, or shared upstream chore state is implemented. The four registered leaf kinds are not full `BridgeTaskOpenings` parity.


## 8. Simple door/window leaf adapters (v0.6.2)

The four opening kinds `openDoors`, `closeDoors`, `openWindows`, and `closeWindows` use the existing shared `makeWorldToggleHandler` transaction factory. They do not enter upstream `BridgeTaskOpenings` or `BridgeTask.U.openingUpdate`.

- Public API: `DualCompanion.queueDoorTask(2, x, y, z, desiredOpen)` and `DualCompanion.queueWindowTask(2, x, y, z, desiredOpen)`. Inputs are slot-2 only, bounded integer tile coordinates, and strict booleans.
- Exact-square resolution uses the bounded world-object list reader; unreadable/oversized lists, missing objects, duplicate distinct objects, stale Java objects, and unknown states fail closed.
- Door adapter accepts only ordinary single `IsoDoor`. It requires readable double/garage classification APIs and rejects double/garage doors, locks, barricades, obstruction, destruction, and any target that `BridgeDoors.canOpen(door, secondaryActorSquare)` does not approve.
- Door mutation calls `IsoDoor:ToggleDoor(secondaryBody)` directly. It deliberately does not call `BridgeMove.toggleDoor`: the audited upstream helper can use `BridgeData.owner()` as its animation/sound actor, which is the primary player, and its side effects include global door-close bookkeeping.
- Window adapter accepts only an exact `IsoWindow`; it rejects destroyed, smashed, and barricaded windows and refuses to open locked or permanently locked windows. Closing an already-open window remains allowed when its state is otherwise safe.
- Window mutation calls `IsoWindow:ToggleWindow(secondaryBody)` directly. It does not call the upstream route/obstacle state machine.
- All four kinds snapshot original state before mutation, verify post-state, and use the shared rollback/lease settlement path if the result cannot be verified. Rollback only reverses the state this job intended to create; it will not overwrite a third-party state.
- Automated tests cover actor identity, slot/type validation, open/close state verification, locked/double/barricaded/smashed rejection, ambiguous target rejection, partial-mutation rollback, and exact lease cleanup.

Scope limit: these are direct adjacent leaf actions. They do not find doors/windows in a room, navigate to them, select stand squares, animate the actor's full opening action, handle double/garage doors, or reproduce upstream sound, door memory, and close-after-walk-away behavior. They do not complete the traversal system.

## 9. Additional source audit — seat, read, gift, roam and rest (2026-12-26)

Audited the bundled B42.23 upstream source in `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua` (2,954 lines) together with `work/BridgeTask.lua` (6,644 lines). This audit is a blocker analysis, not a claim that these tasks have been ported.

### Shared task lifecycle boundary

- `BridgeTask.start` at `BridgeTask.lua:3766` captures the primary `Bridge.body`, writes `BridgeTask.body`, and initializes shared `active/kind/current/queue/phase` state.
- `BridgeTask.update(body)` at `BridgeTask.lua:5590` rejects unless `body == Bridge.body` and `BridgeTask.body == body`. Passing a secondary body is explicitly not an actor-safe API.
- `BridgeTask.cancel` at `BridgeTask.lua:4789` resolves `Bridge.body` and clears shared route, queue, phase and task state. Slot 2 must not call any of these three entry points.

### Family-specific findings

| Family | Verified shared coupling | Porting gate |
|---|---|---|
| `sit` | `BridgeTask.current/phase/sitPlan`, shared `BridgeMove` sit/movement flags, `BridgeRoute.state.spot`, player-owner coordination, and `BridgeFight.rest`. Helpers default to `Bridge.body`; `sitStandUp` clears the primary body. | Extract a body-explicit seat/pose controller, actor-owned route and animation state, and seat reservation; do not call `BridgeTask.kinds.sit.update/leave` directly. |
| `read` | Uses shared `BridgeTask.current/phase`, `readChairPlan`, `readKind` and the shared sit/animation pipeline; the read path can reuse or mutate `sitPlan`. | Separate per-actor book/item reservation, read progress, chair/stand pose and animation lifecycle; validate item ownership and rollback before releasing reservations. |
| `gift` | Delegates handoff to `BridgeInventory.giftHanded(body, nil)` while task completion/target state remains in the singleton task pipeline. | Audit `BridgeInventory.giftHanded` internals and recipient/item transaction semantics before creating an actor-addressed gift adapter. |
| `roam` | Uses shared `BridgeTask.phase/current` and mutates `BridgeMove.forcedWalk/blendOverride/moving`; reads player-owner state and shared route helpers. | Build actor-owned roam intent, movement/animation overrides and cancellation restoration; never mutate the primary's movement fields. |
| `lay` | Uses shared `BridgeTask.current/phase/layPlan/layAnim/laySleep`, `BridgeRoute.state.spot`, `BridgeMove` and player-owner coordination. `layStandUp` clears `Bridge.body`. | Extract actor-owned bed plan, pose/sleep state, bed reservation and route state; verify bed occupancy and exact actor cleanup. |

The source also confirms that `sit` and `lay` contain player-together flows. A secondary implementation must preserve the intended player interaction without allowing Companion 2 to commandeer the primary's pose, route, animation or task state. No direct adapter was registered from this audit because the shared-state boundary is not safe to bypass with a body argument alone.

### Decision

- Keep the existing eight adjacent-only world-toggle handlers as the only registered task-kind adapters.
- Do not register `sit`, `read`, `gift`, `roam` or `lay` until their complete state, animation, inventory and callback ownership has been extracted and tested.
- The Sim Life selector remains a decision/data layer. These source findings do not turn its activity choices into executed hobbies or daily routines.

## 10. Inventory/gift source audit — outbound handoff is not implemented by the apparent helper (2026-12-26)

Audited `stay/Bridge/common/media/lua/client/inventory/BridgeInventory.lua` (6,372 lines) and the `gift` task body in `BridgeTaskSeat.lua`.

- `BridgeTask.kinds.gift.update(body)` at `BridgeTaskSeat.lua:1877` conditionally calls `BridgeInventory.giftHanded(body, nil)` only when that member exists.
- A full scan of the current `BridgeInventory.lua` source finds no `giftHanded` definition. The call is protected by `pcall` and its result is ignored, so this branch can silently do nothing rather than report a successful handoff.
- Existing `BridgeInventory.handed(item, source)` at `BridgeInventory.lua:3035` is a different direction and contract: it derives the companion using the local `body()` helper, which returns `Bridge.body`, then invokes `BridgeSocial.received(item, source)`. It is not a secondary-to-player transfer API.
- `BridgeInventory.gifted(b, item)` at `BridgeInventory.lua:3019` is a notification for an item already worn/equipped and may call `BridgeSocial.dressed`; it does not move an item between inventories.
- The transfer-action wrapper at `BridgeInventory.lua` uses `self.character`, `self.srcContainer`, and `self.destContainer` for actual inventory transfer callbacks, but also applies primary-only bookkeeping (`body()`, `Bridge.body`, outfit persistence and loot/social hooks). Reusing it for slot 2 without an actor-aware transaction boundary risks assigning the wrong owner and triggering primary-only side effects.

### Decision / required transaction contract

- Do not call `BridgeInventory.giftHanded` as if it were a verified upstream API.
- Do not substitute `BridgeInventory.handed` or `gifted`; neither implements Companion-2-to-player transfer.
- A future dual-actor gift adapter must validate the exact source item instance and source container, recipient inventory, actor generation, ownership/permission, item condition/stack quantity, and destination capacity before starting the engine transfer action.
- Completion must be confirmed from the transfer action's terminal result and the item's actual destination container; on failure, do not delete/recreate the item or claim success. Roll back only if the item remains in the transaction's original source and no third-party move occurred.
- Social 'received/gifted' callbacks must be invoked only after verified transfer, with actor identity passed explicitly; never call the existing primary-only callback as a shortcut.

This is a newly documented upstream gap and a reason the `gift` adapter remains unregistered. It does not modify the Original mod or change its immortal companion protection.

## 11. Rollback checkpoint persistence across cancel retries (2026-12-26)

- The TaskRuntime now commits a validated detached job.state snapshot after cancel() as well as after start() and update(), including when the callback throws or returns failure.
- This matters because rollback is allowed to be incremental: a handler may restore one actor/world property, record the completed rollback step, then fail while restoring a later property. A retry must resume from that checkpoint rather than replaying the first mutation blindly.
- The active job and exact world-resource lease remain held while cancellation is incomplete. The runtime releases the lease only after cancel() reports success and the state snapshot is valid.
- Regression coverage injects an exception after the first rollback checkpoint, verifies the checkpoint survives on the active job, then verifies the retry observes it and releases only the exact lease after successful completion.
- Handler contract: cancellation callbacks must still be idempotent and must only write bounded plain-data progress into job.state. A callback must not store Java wrappers, closures, metatables, or unbounded object graphs in the checkpoint.
- This closes the runtime retry-state gap; it does not implement the missing seat/read/lay task adapters or prove rollback against live B42.23 Java world objects.

## 12. Brush Teeth enqueue ambiguity — exact sink binding must outlive uncertain acceptance (2026-12-29)

A focused audit of `ZZZ_DualCompanionZZBrushAdapter.lua` found that `BA.enqueue` previously released the SinkDiscovery object binding for every non-success shape, including two cases where the task may already have been accepted: (1) `TaskRuntime.enqueue` returned `true` but no stable task ID, and (2) `TaskRuntime.enqueue` threw after a possible internal commit. Releasing the binding in either case could let a second task bind the same live sink while the first task still owns or uses it.

The adapter now distinguishes three outcomes:

- Explicit `queued ~= true`: release the exact `(targetKey, bindingToken)` because TaskRuntime rejected the enqueue.
- `queued == true` but missing/invalid task ID: report failure to the caller but retain the binding until SinkDiscovery's bounded TTL; there is no safe task ID with which to cancel the possibly accepted job.
- `pcall` failure: treat the result as ambiguous and retain the binding because the exception may have occurred after the queue commit.

Regression tests cover all three outcomes and verify that only explicit rejection releases immediately. This is intentionally fail-closed: an ambiguous outcome can temporarily reserve a sink until expiry, but cannot create two active owners of the same sink object. It does not prove live JNI timing or replace in-game validation.

## 13. Sink-binding release is a failure boundary too (2026-12-29)

A second audit of the Brush Teeth completion/cancel paths found that `SinkDiscovery.release` was called directly from completion, rollback and the explicit queue-rejection branch. If that callback threw, it could escape the adapter while the TaskRuntime still expected a boolean rollback result. The state-less cancel branch also dereferenced `job.payload.bindingToken` without first proving `payload` was a table.

The adapter now routes these operations through one local `releaseSinkBinding` helper. It validates the target key/token, protects the `release` method lookup (including a throwing metatable), invokes the callback under `pcall`, and reports a bounded diagnostic. A failed release remains pending; it does not claim cleanup success. A missing rollback payload returns failure so TaskRuntime retains its cleanup/lease state rather than assuming the sink is free.

Tests inject a throwing release callback and a malformed state-less cancel payload. The same helper is reused across all four release sites; no second release manager or duplicate lease implementation was introduced. Runtime JNI behavior still requires in-game validation.

## 14. Wash Sink task family — source audit and safe-port blockers (2026-12-29)

Code references were fetched from the bundled Original B42.23 source:

- `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskWashSink.lua` (blob `1748e8e59653d393ba58c4a8648306beb5c934aa`): `washSink.update` at lines 95–259 and `leave` at lines 261–277.
- `stay/Bridge/common/media/lua/client/work/BridgeWash.lua` (blob `d0eb53d757ca038a8387aef965d0d2b074e332b2`): dirty-item enumeration at lines 159–195; soap and water calculation at 198–251; sink/water discovery at 285–399; cleaning transaction at 883–976.

### Verified coupling and unsafe reuse

- `BridgeTaskWashSink.update` mutates singleton task fields (`BridgeTask.current`, `queue`, `washSink`, `washPhase`, `washSince`, `washTicks`, `washSoundAt`, `washScope`, `info`) and shared movement/target state (`BridgeMove.forcedWalk`, `Bridge.target`). It invokes `BridgeTask.walkTo`, `dropTarget`, and `finish`; slot 2 must not call the Original update/leave handlers.
- The wash action is not a single sink toggle. It discovers dirty skin/clothing/blood/rags, computes water need, checks soap, walks to a water source, runs a timed `washFace` animation, and mutates several different item classes.
- `BridgeWash.clean(body, sink, scope)` is syntactically body-explicit but is not an actor-isolated transaction. In client mode, water consumption is sent through `sendClientCommand(BridgeData.owner(), "Bridge", "water", ...)`, which targets the Original player owner, not a secondary persistent ID plus action token.
- Cleaning may remove/re-add item instances (`box:Remove(item)` / `box:AddItem(after)` or clean rag type), mutate clothing blood/dirt/wetness, and clear body visual dirt. The operations are wrapped in independent `pcall`s and do not provide a transaction log or rollback proof. A failure can leave a partial clean state while the helper still returns counters.
- The function calls `BridgeInventory.applyWorn(body)`, `Bridge.itemsChanged()`, and body model refresh APIs after mutation. These need separate actor-ownership and cache invalidation audits; they cannot be assumed safe because a body parameter exists.
- `BridgeWash.hasSoap` caches one `(body, Bridge.itemsChangedSeq)` tuple globally. A two-companion adapter must not use that cache as independent slot state without proving invalidation and wrapper replacement semantics.
- `BridgeTaskWashSink` calls `Bridge.saveOutfit()` after cleaning, which is primary-body/store-bound. Companion 2 requires a separate per-ID outfit/appearance persistence path.

### Safe implementation gate

Do not register `washSink` by simply passing Companion 2 to `BridgeTask.kinds.washSink.update` or `BridgeWash.clean`. Reuse only audited leaf facts (item type classification, water requirement formulas, animation names/timing) after validation. A safe port needs an actor-owned dirty-item snapshot, stable item/container identity, reservations, staged per-item mutation with verified postconditions and rollback checkpoints, a secondary-addressed water-consumption protocol, actor-local animation/sound cleanup, and independent profile/outfit persistence. It must reject ambiguous item identity and any water API that cannot prove which actor owns the request. Existing SinkDiscovery and BrushAdapter remain separate: discovery may share bounded primitives, but wash mutation cannot share the Brush Teeth completion path.
