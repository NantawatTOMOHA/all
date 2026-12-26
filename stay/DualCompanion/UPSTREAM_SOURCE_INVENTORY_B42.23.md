# Dual Companion — Upstream Source Inventory (B42.23)

Audit branch: `feature/stay-with-me-dual-companion-b42-23`
Reference tree: `stay/Bridge/common` at the same branch (`modversion=0.7.8.1`, `versionMin=42.23`). The separate `Bridge/common` tree is `modversion=0.7`, `versionMin=42.21`, and is not a byte-identical source mirror; it is not the source of truth for this B42.23 audit.
Purpose: concrete pre-implementation findings to prevent copying a singleton subsystem before its ownership and side effects are known.

## 1. Verified hard blockers

### Combat

| File | Evidence | Consequence |
|---|---|---|
| `client/combat/BridgeFight.lua` | 3,690 lines; 699 `BridgeFight` references; `BridgeFight.update(body)` at line 2865 delegates to `BridgeMelee.update(body)` | The body argument is only a facade; actual mutable combat state is in `BridgeMelee.s` and is published back into `BridgeFight.*`. |
| `client/combat/BridgeMelee.lua` | 2,175 lines; owns `BridgeMelee.s` with phase/target/swing/hit/approach/flee/footwork/shove state; `publishFacade` mirrors fields into `BridgeFight.*` | The real melee state machine is singleton-owned even though its entry point accepts a body. |
| `client/combat/BridgeGunfight.lua` | 2,351 lines; 1,143 `BridgeGunfight` references; `update(body,S)` at line 1261 explicitly rejects any body other than `Bridge.body`; gun fire, target and reload behavior is split into sibling modules but mutates the same table | Secondary firearm support is structurally blocked by a primary-body guard and shared state across the whole gun lifecycle. |
| `client/combat/BridgeGunfightTarget.lua`, `BridgeGunfightFire.lua`, `BridgeGunfightReload.lua` | 1,754 / 1,528 / 1,582 lines; all mutate shared `BridgeGunfight` state | Targeting, fire requests/results, reload, magazine care and ejection must be actor-scoped together. |
| `client/combat/BridgeWeapon.lua` | 45,476 bytes / 1,392 lines; 319 `BridgeWeapon` references; cross-calls inventory, movement and gunfight | Weapon assignment/draw/put-away must be actor-scoped with the inventory transaction and combat action. |
| `client/combat/BridgeAim.lua` | 13,051 bytes / 357 lines; 62 `BridgeAim` references; cross-calls movement and callouts | Aim calculations may be reusable, but movement/aim progression must be actor-scoped. |

Combat extraction cannot begin by cloning only `BridgeFight.target`: `BridgeMelee.s` is the actual melee singleton; gun state is split across four modules sharing `BridgeGunfight`; action callbacks, server shot result handlers, reload state, weapon ownership, target reservations, footwork and fatigue all participate.

### Jobs

| File | Evidence | Consequence |
|---|---|---|
| `client/work/BridgeTask.lua` | 6,644 lines; 255,661 bytes; shared `body/queue/current/phase/kind/state/jobId` and many progress/cache/hand/target fields; `start(kind,targets,corpseDest,opts)` at line 3766 has no actor argument; `cancel(reason)` uses `Bridge.body`; `update(body)` at line 5590 rejects `body ~= Bridge.body` and resets the singleton | No safe route to run two jobs through the existing public API. Need actor-owned job runtime and explicit task operations. |
| `client/work/BridgeWorkSelect.lua` | 64,114 bytes / 1,707 lines; target scanning and UI selection read task/inventory state | UI target selection must be separated from execution and bind to a slot/session ID. |
| `client/work/BridgeChores.lua` | 134,265 bytes / 3,387 lines; autonomous planner with shared cooldowns, home/scan/blacklist/row state and direct calls to `BridgeTask`, `BridgeFetch`, `BridgeDeposit` | Independent jobs require independent planner state too; duplicating only task queue will still cross-control chores. |
| `client/movement/BridgeLadder.lua` | `BridgeTask.kinds.climbLadder` registration and shared task phase/current/queue coupling | Ladder traversal is not an isolated movement helper. |

Important audit note: `BridgeTask.kinds` is initialized in BridgeTask.lua and the observed in-file registration is `climbLadder`; the full task definition catalogue is distributed across loaded Lua files and must be inventoried from the actual mod load order before porting task kinds. Do not assume the contents of this table from one file alone.

### Inventory

| File | Evidence | Consequence |
|---|---|---|
| `client/inventory/BridgeInventory.lua` | 6,372 lines; 235,465 bytes; `body()` at line 96 always returns `Bridge.body`; 851 `BridgeInventory` references; shared gesture queue/body, pending transfers, answers and UI state | Passing a secondary body to `snapshot(b)` does not make gift, gesture, equip, pending transfer or server callbacks independent. |
| `client/inventory/BridgeEquip.lua` | 80,145 bytes / 2,187 lines; window/drag/drop/session state and helpers read the primary companion | Equipment UI must be per-slot and cannot share a mutable window target. |
| `client/inventory/BridgeFetch.lua` | 60,786 bytes / 1,511 lines; fetch/pull helpers depend on `BridgeTask` and inventory caches | Job item acquisition must be actor-scoped and transactional. |
| `client/inventory/BridgeDeposit.lua` | 70,965 bytes / 1,886 lines; destination plans, reservations and transfer state are shared | Concurrent deposits require exclusive container/item leases and independent plans. |
| `client/inventory/BridgeGear.lua` | 22,810 bytes / 585 lines; equipment/visual helpers use primary defaults and shared weapon state | Visual/equipment updates need explicit actor ownership. |

### Movement and traversal

| File | Evidence | Consequence |
|---|---|---|
| `client/movement/BridgeMove.lua` | 6,601 lines; 244,592 bytes; global goal/pathing/window/obstacle/collision state; `handleObstacle(body)` at line 6014 reads shared `BridgeMove.window`, timers and route state | Independent path requests do not imply independent obstacle handling. |
| `client/movement/BridgeRoute.lua` | 208,301 bytes / 4,586 lines; route state is used by task and movement helpers | Route progress, route owner and segment state need actor ownership. |
| `client/movement/BridgeDoors.lua` | 53,574 bytes / 1,436 lines; door action/blacklist helpers interact with movement/task behavior | Door leases and per-actor action state are required. |
| `client/movement/BridgeMove.lua` | Window handling is integrated into the global obstacle pipeline (`BridgeMove.window`, `doorAct`, `pendingClimb`, `cross`); there is no separate `BridgeWindow.lua` in the B42.23 package | Window actions must be isolated and revalidated before toggle. |
| `client/movement/BridgeLadder.lua` | 27,003 bytes / 692 lines; climb state also writes task fields | Must move climb progress out of the primary task singleton. |
| `client/movement/BridgeCar.lua`, `BridgeDrive.lua` | 73,286 bytes / 2,104 lines; 36,499 bytes / 1,017 lines; vehicle lifecycle and action state | Vehicle support is a later traversal family; must not be implied by same-floor path queue. |

## 2. Required call-graph inventory before each port

For every function selected for extraction, record:
1. All reads/writes to module globals and nested tables.
2. Every default actor lookup (`Bridge.body`, `BridgeData.owner()`, `Bridge.store`).
3. Every callback/event/server response that resumes the operation.
4. Timed action ownership and animation variables on the IsoZombie.
5. Every movement, route, obstacle, inventory, weapon and task cross-call.
6. Every world mutation and its revalidation/rollback point.
7. Every cache key and whether it is actor-, target-, chunk-, or world-scoped.
8. Cancellation, timeout, death, chunk unload, exception and save/load behavior.

## 3. First extraction order (revised after source inspection)

1. Keep the already working primary implementation untouched as the reference adapter.
2. Complete identity/context lifecycle contract and add actor generation tokens.
3. Extract movement/route/traversal ownership before jobs, because both combat and jobs call movement and obstacle handlers.
4. Extract combat decision state, then firearm state as a separate but coordinated controller; do not advertise gun support until server callbacks and reload/attachment paths are actor-safe.
5. Implement a generic actor-owned job runtime and chore planner. Port task families only after their definitions and dependencies are enumerated from actual load order.
6. Extract inventory transaction state before enabling jobs that fetch/deposit/equip items.
7. Add appearance profile/editor sessions.
8. Wire social events, consent UI, and actual speaker renderer.

## 4. Current proof vs unknown

Proven by source inspection:
- `BridgeFight.update(body)` delegates to `BridgeMelee.update(body)`; `BridgeMelee.s` is singleton-owned and `BridgeMelee.publishFacade` mirrors it into `BridgeFight.*`.
- `BridgeGunfight.update(body,S)` contains a hard primary-body guard at line 1264; target/fire/reload sibling modules share its state.
- `BridgeTask.start/update/cancel` are primary/singleton-bound (`start` line 3766, `cancel` line 4789, `update` line 5590).
- `BridgeInventory.body()` defaults to `Bridge.body` (line 96).
- `BridgeMove` has shared obstacle/path state.

Not yet proven:
- Complete task-kind catalogue and module load order.
- Every Java API required for independent timed actions on two IsoZombie bodies.
- Whether every server command/response can safely address a non-primary persistent identity.
- Runtime compatibility with ZombieBuddy, Viewpoint and Project A-Life.

These unknowns are explicit blockers, not assumptions to fill with speculative code.


## 5. Movement/traversal deep audit — additional verified coupling

- `BridgeRoute.state` is one mutable global route record created by `BridgeRoute.newState()`; `BridgeRoute.request(spec)` replaces it when owner/target changes and writes progress timestamps into `BridgeTask`.
- `BridgeRoute.reset()` resets global `BridgeMove` route/path/door fields, calls `BridgeMove.stopPath(Bridge.body)`, and clears compatibility progress fields on `BridgeTask`. Calling it for Companion 2 would stop/reset primary movement and task progress.
- `BridgeRoute.step(body)` uses a single global `stepTick` guard and shared `BridgeRoute.state`; it reads/writes `Bridge.target`, `Bridge.mode`, `BridgeTask.kind`, and many `BridgeMove.*` obstacle/path fields. The `body` argument alone does not make it per-actor.
- `BridgeMove.handleObstacle(body)` stores active window/door/climb/cross state in module globals including `BridgeMove.window`, `doorAct`, `pendingClimb`, `cross`, `openingWay`, `badDoors`, and global collision/steering flags.
- `BridgeMove.startDoorAct/doorStep` share one global `doorAct`; they also check the global primary `BridgeFight.target`. The timed action cannot be run concurrently by two bodies through the original API.
- `BridgeLadder.kind.update(body)` reads/writes `BridgeTask.queue/current/phase/ladderPlan`; `ladderCleanup` calls `BridgeRoute.reset()`. Ladder progress therefore crosses task, route, movement, and body animation state.
- Ladder climbing temporarily changes the body's collision and movement flags and manually interpolates world coordinates. This is a specialized traversal protocol, not a safe helper to call for another body without actor-local rollback and chunk/death cleanup.
- `BridgeDoors.hasKey(door, body, fresh)` is body-explicit and can be used as a read-only key check. In contrast, `BridgeDoors.canOpen(door, fromSq)` has no body parameter and its internal `hasKey(door)` defaults to `Bridge.body`; do not use it to decide whether Companion 2 owns a key.
- `BridgeDoors.isLockedAny(door)`, `BridgeDoors.isDoor(obj)`, `BridgeDoors.key(door)`, and `BridgeDoors.hasKey(door, body, true)` are candidate leaf helpers after their side effects and cache ownership are checked. They do not replace a per-actor door action state machine.

### Consequence for the next controller

The secondary movement engine must own its own route/path/obstacle/action records and call only body-explicit leaf APIs. It must never call `BridgeRoute.reset/request/step`, `BridgeMove.handleObstacle/startDoorAct/doorStep`, or `BridgeLadder.kind.update` for slot 2. The primary remains on the original route pipeline.


## 6. Climb API extraction boundary

- Upstream `BridgeMove.climbStep` recognizes the engine action states `climbwindow` and `climbfence`, and delegates to body methods such as `climbThroughWindow(object)` and `climbOverFence(direction)`.
- Upstream window climbing calls `clearClimbHands(body)`, which uses `BridgeWeapon.putAway(body)` and may clear hand items. That helper is coupled to weapon/equipment state. The addon therefore currently requires empty hands for intact-window climbing instead of forcibly removing or losing equipped items.
- Upstream broken-window traversal is coupled to glass cleanup and `BridgeTask` job state. The addon refuses to climb smashed windows until an actor-owned glass-cleanup path exists.
- Low fences can use the engine `climbOverFence(direction)` action without the manual high-fence coordinate interpolation. The addon supports only a positively identified low/hoppable fence.
- High/tall fences use a longer manual movement/collision sequence in upstream `BridgeMove`; that sequence is intentionally not copied until its per-actor animation, interruption, collision restoration, and chunk/death cleanup are independently proven.
- The new addon controller waits for the engine's `climbwindow`/`climbfence` action state and verifies that the actor reaches a different square before completing the lease. It does not set `setCollidable(false)`, manually interpolate world coordinates, or teleport the body.


## 7. Inventory and appearance source audit (B42.23 package)

Audited against the actual packaged source paths under `stay/Bridge/common/media/lua` on the repository main branch. These are upstream reference files; do not patch them in place for the addon.

### Inventory — `client/inventory/BridgeInventory.lua`

- Source size at audit: 6,372 lines; more than 140 public `BridgeInventory.*` functions.
- The private `body()` resolver (line 98 in the audited source) explicitly returns `Bridge.body`; this is the primary-body default used by several menu, reachability, transfer, eating, reading, smoke and item-ownership paths.
- Body-parameterized operations do exist (for example `snapshot(b)`, `restore(b,list)`, `wear(b,item)`, `hands(b,item)`, `drop(b,item)`, `bodyArrived(b)`). That does not make the full inventory pipeline actor-independent.
- Mutable module state includes gesture queue/body/frozen visual snapshots/timers, worn-bag and container caches, pending give/take/answer tables and transfer tokens, deferred outfit-save timers, and transfer/UI diagnostic state. These are shared across both companions if the upstream module is called directly.
- The module reads and mutates `Bridge.store`, resolves `Bridge.body` in read/eat/smoke/reachability/loot paths, reads player 0's `ISTimedActionQueue`, uses `BridgeTask` and `BridgeQueue`, and routes transfer requests through player-scoped server commands. Transfer completion and outfit-save paths are not keyed by secondary persistent ID plus action token.
- `BridgeInventory.snapshot(b)` and `restore(b,list)` are useful behavioral references, but restore still reaches `Bridge.store`, `BridgeWeapon`, `BridgeGear`, `BridgeGunfight`, and global redress/visual helpers. Do not call them for slot 2 until those dependencies are actor-bound.

### Appearance — `client/ui/BridgeAppearance.lua`

- Source size at audit: 4,021 lines; 212 declared functions/methods.
- The editor has global candidate/draft/preview/UI state. Its `uiStore()` resolves `Bridge.store`; capture/load/preview/close/apply operations are not bound to a stable actor ID.
- The editor reads `Bridge.body` for fur/preview/voice and calls `BridgeSound.preview(Bridge.body,...)`. UI callbacks mutate the shared candidate and store-backed profile.
- The editor's body-specific helper functions do not provide an isolated editor session or independent profile persistence. Reusing the full upstream UI for slot 2 would risk changing slot 1's appearance.

### Outfit persistence — `client/social/BridgeOutfit.lua`

- `Bridge.saveOutfit(encoded, force)` snapshots `Bridge.body` through `BridgeInventory.snapshot(Bridge.body)`, stores the result through the primary outfit store, and restores via `BridgeInventory.restore(body,list)`.
- The restore path also calls primary store/weapon/gear/gunfight helpers. A body argument at the leaf restore function does not isolate the complete save pipeline.

### Extraction decision

Do not clone the entire upstream files or temporarily swap `Bridge.body`/`Bridge.store`. Implement slot-2 inventory as explicit item/container transactions keyed by secondary persistent ID, item ID, task ID and generation; implement appearance as a separate per-ID profile and editor session. Reserve exact item/container resources, verify every remove/add/equip/apply side effect, and roll back only the secondary actor. Keep the existing upstream primary flow unchanged.
