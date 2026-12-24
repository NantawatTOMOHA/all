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
