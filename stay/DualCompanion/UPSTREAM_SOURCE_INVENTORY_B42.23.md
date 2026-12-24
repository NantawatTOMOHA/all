# Dual Companion — Upstream Source Inventory (B42.23)

Audit branch: `feature/stay-with-me-dual-companion-b42-23`
Reference tree: `Bridge/common/media/lua` at the same branch.
Purpose: concrete pre-implementation findings to prevent copying a singleton subsystem before its ownership and side effects are known.

## 1. Verified hard blockers

### Combat

| File | Evidence | Consequence |
|---|---|---|
| `client/combat/BridgeFight.lua` | 3,812 lines; mutable globals initialized around lines 289–320; 831 `BridgeFight.` references; `BridgeFight.update(body)` around line 3205 reads `Bridge.store`, `BridgeFight.*`, `BridgeMove`, `BridgeGunfight` | Passing another body to update is insufficient; target, fatigue, footwork, timing, hit, blacklist and mode state remain singleton-owned. |
| `client/combat/BridgeGunfight.lua` | 6,857 lines; 2,395 `BridgeGunfight.` references; `update(body,S)` around line 5411 explicitly rejects any body other than `Bridge.body`; global pending shot, reload, magazine-care, target, weapon, attachment, movement and animation state | Secondary firearm support is structurally blocked by an explicit primary-body guard and requires extraction of the entire gun lifecycle, not a wrapper call. |
| `client/combat/BridgeWeapon.lua` | 45 KB; weapon assignment/draw/put-away/movement helpers read global combat and gunfight modules | Weapon state must be part of actor combat context; body-explicit leaf methods still need side-effect audit. |
| `client/combat/BridgeAim.lua` | 13 KB; aim helpers call `BridgeMove` and shared state | Aim calculations may be reusable, but movement/aim progression must be actor-scoped. |

Combat extraction cannot begin by cloning only `BridgeFight.target`: gun state, action callbacks, server shot result handlers, reload state, attachment state, weapon ownership, target reservations, footwork and fatigue all participate.

### Jobs

| File | Evidence | Consequence |
|---|---|---|
| `client/work/BridgeTask.lua` | 6,445 lines; 246 KB; shared `body/queue/current/phase/kind/state/jobId` and dozens of progress/cache/hand/target fields initialized around line 342; `start(kind,targets,corpseDest,opts)` around line 3728 has no actor argument; `cancel(reason)` uses `Bridge.body`; `update(body)` around line 5401 rejects `body ~= Bridge.body` and resets the singleton | No safe route to run two jobs through the existing public API. Need actor-owned job runtime and explicit task operations. |
| `client/work/BridgeWorkSelect.lua` | 61 KB; target scanning and UI selection read task/inventory state | UI target selection must be separated from execution and bind to a slot/session ID. |
| `client/work/BridgeChores.lua` | 132 KB; autonomous planner with shared cooldowns, home/scan/blacklist/row state and direct calls to `BridgeTask`, `BridgeFetch`, `BridgeDeposit` | Independent jobs require independent planner state too; duplicating only task queue will still cross-control chores. |
| `client/movement/BridgeLadder.lua` | `BridgeTask.kinds.climbLadder` registration and shared task phase/current/queue coupling | Ladder traversal is not an isolated movement helper. |

Important audit note: `BridgeTask.kinds` is initialized in BridgeTask.lua and the observed in-file registration is `climbLadder`; the full task definition catalogue is distributed across loaded Lua files and must be inventoried from the actual mod load order before porting task kinds. Do not assume the contents of this table from one file alone.

### Inventory

| File | Evidence | Consequence |
|---|---|---|
| `client/inventory/BridgeInventory.lua` | 6,141 lines; 224 KB; `body()` around line 84 always returns `Bridge.body`; 817 `BridgeInventory.` references; shared gesture queue/body, pending transfers, answers and UI state | Passing a secondary body to `snapshot(b)` does not make gift, gesture, equip, pending transfer or server callbacks independent. |
| `client/inventory/BridgeEquip.lua` | 79 KB; window/drag/drop/session state and helpers read the primary companion | Equipment UI must be per-slot and cannot share a mutable window target. |
| `client/inventory/BridgeFetch.lua` | 59 KB; fetch/pull helpers depend on `BridgeTask` and inventory caches | Job item acquisition must be actor-scoped and transactional. |
| `client/inventory/BridgeDeposit.lua` | 69 KB; destination plans, reservations and transfer state are shared | Concurrent deposits require exclusive container/item leases and independent plans. |
| `client/inventory/BridgeGear.lua` | 22 KB; equipment/visual helpers use primary defaults and shared weapon state | Visual/equipment updates need explicit actor ownership. |

### Movement and traversal

| File | Evidence | Consequence |
|---|---|---|
| `client/movement/BridgeMove.lua` | 6,452 lines; 239 KB; global goal/pathing/window/obstacle/collision state initialized around line 30; `handleObstacle(body)` around line 5866 reads shared `BridgeMove.window`, timers and route state | Independent path requests do not imply independent obstacle handling. |
| `client/movement/BridgeRoute.lua` | 206 KB; route state is used by task and movement helpers | Route progress, route owner and segment state need actor ownership. |
| `client/movement/BridgeDoors.lua` | 51 KB; door action/blacklist helpers interact with movement/task behavior | Door leases and per-actor action state are required. |
| `client/movement/BridgeWindow.lua` | 83 KB; window action state crosses movement/task code | Window actions must be isolated and revalidated before toggle. |
| `client/movement/BridgeLadder.lua` | 27 KB; climb state also writes task fields | Must move climb progress out of the primary task singleton. |
| `client/movement/BridgeCar.lua`, `BridgeDrive.lua` | 69 KB / 41 KB; vehicle lifecycle and action state | Vehicle support is a later traversal family; must not be implied by same-floor path queue. |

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
- `BridgeGunfight.update` contains a hard primary-body guard.
- `BridgeTask.start/update/cancel` are primary/singleton-bound.
- `BridgeInventory.body()` defaults to `Bridge.body`.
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
