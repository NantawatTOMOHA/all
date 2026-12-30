# Dual Companion B42.23 — Architecture Contract

Status: architecture baseline for PR #46. This document is a required implementation contract, not a claim that gameplay parity is complete.

## 0. Non-negotiable invariants

1. Maximum two companions. Slot 1 remains the original Stay With Me primary; slot 2 is addon-owned.
2. Never temporarily swap `Bridge.body`, `Bridge.store`, `BridgeFight`, `BridgeTask`, or any other upstream singleton to impersonate another actor.
3. No companion may mutate another companion's controller state, active timed action, inventory transaction, target reservation, or relationship edge.
4. Existing primary behavior and existing saves must remain valid. No automatic respawn when identity resolution is ambiguous.
5. No zombie population reduction, NPC/AI disabling, or feature removal as a workaround.
6. Every task/action must have explicit actor identity, cancellation generation, ownership, timeout, and cleanup path.
7. Shared-world conflicts are arbitrated centrally; actor-local decisions remain per-companion.
8. Keep PR Draft until static tests, B42.23 API checks, copied-save runtime tests, and the full user mod-stack test pass.

## 1. Target architecture

### 1.1 Stable identity layer
- `CompanionRegistry`: maps slot -> persistent outfit/body ID -> currently loaded Java body.
- Slot 1 resolves from existing `Bridge.store.bodyId`; slot 2 resolves from `Bridge.store.dualCompanionBodyId`.
- IDs are immutable for the lifetime of a spawned body. A loaded wrapper is replaceable after chunk reload; identity is not.
- Registry states: `unconfigured`, `saved-unloaded`, `loaded`, `dead-confirmed`, `ambiguous`, `unreadable`.
- Only `loaded` with an exact unique ID may receive commands. `unreadable` and `ambiguous` fail closed.
- Spawn/remove are transactions with exact-ID verification and slot-local rollback.

### 1.2 Actor context
One context per slot, created by the registry and passed explicitly:
```lua
ActorContext = {
  slot, persistentId, body, generation,
  lifecycle = { state, lastResolvedAt },
  control = { mode, owner, actionToken },
  movement = { path, route, obstacleAction, formation },
  combat = { targetId, phase, cooldowns, fatigue, blacklist, weaponState },
  jobs = { queue, current, phase, retry, cancelGeneration },
  inventory = { transaction, itemReservations, equipment, revision },
  appearance = { profile, editorSession, revision },
  social = { directedEdges, speechCooldowns },
}
```
Context fields are data ownership boundaries. A context shell alone is not a feature implementation. All runtime controllers must accept the context explicitly and must not resolve a secondary actor from global primary defaults.

### 1.3 Controller API contract
Controllers expose the same lifecycle shape where applicable:
- `createContext(actor)`
- `validate(actor, request)`
- `start(actor, request)`
- `update(actor, tick)`
- `cancel(actor, reason)`
- `onActorUnloaded(actor)`
- `snapshot(actor)` (read-only diagnostic copy)

All public methods validate actor identity, body liveness, loaded square, slot, generation and request schema. Controller callbacks must re-check generation before applying side effects.

### 1.4 Shared world coordinator
The coordinator owns only contested resources, never actor decisions:
- world square/object/door/window/ladder/vehicle access;
- container and item-instance transfer locks;
- corpse, harvest, loot, worksite and construction target locks.
Lease identity = resource key + owner persistent ID + task/action ID + generation token.
Every lease has bounded expiry, renew, explicit release, owner-wide release, and stale pruning. A lease never proves the target is still valid; callers revalidate immediately before mutation.

## 2. Module boundaries and dependency order

| Layer | Owns | Must not own |
|---|---|---|
| Registry/lifecycle | slot identity, body resolution, spawn/remove transactions | combat/job decisions |
| Actor context | per-body controller state | global current actor |
| Movement | path requests, route progress, gait, local obstacle state | job selection, shared resource ownership |
| Traversal adapters | door/window/fence/ladder/vehicle timed actions | another actor's action token |
| Combat | target selection, threat state, attack phase, fatigue, weapon state | global `BridgeFight` mutable fields |
| Jobs | queue, job state machine, actor-specific progress | global `BridgeTask.current/queue/phase` |
| Inventory | exact item identity, transfer/equip transaction | defaulting to `Bridge.body` |
| Appearance | per-ID profile, preview session, apply/rollback | primary draft/store mutation |
| Social | directed relationship graph, consent state, scene participants | inferring romance from friendship |
| Dialogue renderer | actual speaker body, participant validation, delivery/cooldown | treating queued text as delivered dialogue |

Dependency direction:
1. Registry -> ActorContext
2. ActorContext -> Movement / Combat / Jobs / Inventory / Appearance / Social
3. Movement -> Traversal adapters
4. Jobs -> Movement + WorldCoordinator + Inventory (through explicit APIs)
5. Combat -> Movement + WorldCoordinator (target reservation)
6. Inventory -> WorldCoordinator (item/container reservation)
7. Social -> Dialogue renderer
8. UI -> controller public APIs only

No controller may call another controller's private mutable tables. Cross-controller requests use validated methods/events.

## 3. Upstream Stay With Me extraction strategy

The original modules remain the behavioral reference and primary implementation for slot 1. Do not bulk-clone whole modules.

### Combat
Source family: `client/combat/BridgeFight.lua`, `BridgeGunfight.lua`, `BridgeWeapon.lua`, `BridgeAim.lua`, `shared/combat/BridgeGunRules.lua`.
- First inventory every read/write of `BridgeFight.*` and every dependency on `Bridge.body`, player owner, `BridgeTask`, `BridgeMove`, skills, weapon, animations and timed actions.
- Classify each function: pure calculation, body-explicit operation, primary-bound operation, global mutable state, cross-module side effect.
- Extract pure calculations unchanged where safe; move mutable fields into actor combat state; add explicit actor/body parameters to operations.
- Do not route slot 2 into combat until target selection, attack, hit confirmation, recovery, weapon switching, fatigue and cancellation are actor-owned.
- Keep primary adapter behavior byte-for-byte/behaviorally stable where possible.

### Jobs
Source family: `client/work/BridgeTask.lua`, `BridgeWorkSelect.lua`, `BridgeChores.lua`, `client/work/tasks/BridgeTask*.lua`, `shared/work/*`.
- Build a complete task catalogue from task registration/dispatch and task modules before implementation.
- For every task, record target type, actor actions, required items, timed actions, world mutations, movement/traversal calls, cancellation points and verification condition.
- Implement a generic per-actor job state machine first; then port tasks by family.
- A task is not complete until start, progress, interruption, cancellation, chunk unload, death, timeout and side-effect verification are handled.
- Distinct targets may run concurrently; the same object/container/item/work square must be reserved exclusively.

### Movement and traversal
Source family: `client/movement/BridgeMove.lua`, `BridgeRoute.lua`, `BridgeDoors.lua`, `BridgeWindow.lua`, `BridgeLadder.lua`, `BridgeCar.lua`, `BridgeDrive.lua`.
- Extract path/route/action state from module globals.
- Treat door/window/fence/ladder/vehicle interactions as actor-owned action state machines plus shared leases.
- A companion blocked at an obstacle must not stall or cancel the other companion.
- Formation planner owns both slot goals and resolves overlap/narrow passages without disabling collision or teleporting.

### Inventory and appearance
- Inventory operations must address exact source and destination body/container and stable item identity; remove/add is transactional with rollback.
- Equipment selection and action gestures are per actor.
- Appearance editor sessions bind to one persistent ID; preview/cancel/apply and save/load must not touch the other slot.
- UI actions must use controller APIs; never infer active companion from `Bridge.body`.

### Social and dialogue
- Player->C1 and Player->C2 are independent consent routes.
- C1<->C2 is friendship/trust/respect only; Romance/affection/jealousy writes are rejected.
- Friendship never automatically implies romantic consent.
- A scene is delivered only when all participant IDs resolve to loaded, valid bodies and the renderer uses the exact speaker body.

## 4. Save and lifecycle contract

- Preserve existing `bodyId`, `dualCompanionBodyId`, and all unknown store fields.
- Migrations are additive, versioned, idempotent, and never replace a newer schema.
- Transient queues, leases, Java wrappers, path objects and active timed actions are not serialized.
- Persist only stable IDs, user settings, validated profiles, relationship state and safe resumable intent.
- On load/chunk reload: resolve exact IDs; rebuild transient contexts; do not replay non-idempotent actions.
- On death/removal: cancel actor actions, release leases, invalidate generation, verify exact body removal, then clear only that slot's identity.
- If cleanup cannot be verified, retain the identity and expose a recoverable error; do not silently clear it or spawn a replacement.

## 5. Failure handling matrix

| Failure | Required behavior |
|---|---|
| Body missing/unloaded | Pause actor; retain ID; no replacement spawn |
| Duplicate persistent ID | Mark ambiguous; block destructive actions |
| JNI/API read throws | Treat as unknown; do not assume dead/alive or removed |
| Chunk unload during task | Cancel transient action safely; release leases; retain resumable intent only |
| Actor dies | Cancel controllers and leases for that actor only |
| Target disappears/changes | Revalidate; abort without applying stale mutation |
| Lease expires mid-action | Reacquire or abort before side effect |
| Timed action owned by another actor/mod | Yield; never cancel foreign action |
| Inventory add/remove partially fails | Roll back verified side(s); retain transaction error if rollback uncertain |
| Appearance apply partially fails | Restore snapshot for that exact actor; never touch other profile |
| Save schema newer/corrupt | Fail closed; preserve original payload in backup |
| Controller exception | Isolate actor, release its leases, log controller/actor/task IDs; do not disable other actor |

## 6. Acceptance tests

### Architecture tests
- No temporary writes/swaps to `Bridge.body`, `Bridge.store`, `BridgeFight` or `BridgeTask` to impersonate slot 2.
- Controller contexts for two IDs have no shared mutable nested tables.
- Every action validates slot, exact persistent ID and generation.
- Lease ownership and cleanup tests include expiry, renewal, stale owner, corrupt records and concurrent targets.

### Functional matrix (must test both slots)
- Follow/Wait/Stay/Come With Me independently; one blocked does not stop the other.
- Left/right/rear formation, overlap, narrow door, stairs, window, fence, vehicle, different floors.
- Melee, firearm, target changes, player threat, companion threat, fatigue/recovery, disarm, reload, target death/unload.
- Every supported job family, distinct simultaneous targets, same-target conflict, tool/item shortage, interruption and cancellation.
- Give/take/equip/deposit/fetch, full inventory, item moved by another actor, partial transfer failure.
- Appearance preview/save/load/switch/cancel and chunk reload for both slots.
- Player/C1 and Player/C2 independent friendship and romance consent; C1/C2 friendship only; speaker-correct dialogue.
- Save/load, chunk unload/reload, death/removal/recovery, primary re-adoption, multiplayer rejection.
- Full B42.23 single-player stack with ZombieBuddy, Viewpoint and Project A-Life enabled.

## 7. Implementation sequence and exit gates

1. **Architecture and source inventory** — this document; task catalogue; combat call graph; lifecycle/save state map. Exit: all upstream mutable state and side effects are classified.
2. **Identity/context contract** — registry, actor context, generation tokens, controller lifecycle, tests. Exit: two contexts are independent and exact-ID recovery is safe.
3. **Movement/traversal foundation** — per-actor route/action state and shared leases. Exit: one actor can block/cancel without affecting the other.
4. **Combat extraction** — pure calculations + actor-owned state + explicit operations. Exit: complete melee/firearm behavior for both with primary regression tests.
5. **Job framework and task ports** — task catalogue then task families. Exit: all advertised upstream jobs supported or explicitly reported unsupported; no false parity claims.
6. **Inventory transactions** — exact body/item/container ownership. Exit: atomic transfer/equip and rollback tests.
7. **Appearance profiles/UI** — per-ID editor sessions and safe apply. Exit: both can edit/save/switch independently.
8. **Social/dialogue integration** — live event hooks, response policy, consent UI, renderer. Exit: correct three-person speaker and relationship gating in game.
9. **Integration/performance/save QA** — copied-save matrix and full mod stack. Exit: all required gates pass.
10. **Release** — update docs/version, mark PR ready only after runtime evidence; merge only after user test approval.

## 8. Explicit current status

The current v0.5.6 addon has a secondary lifecycle/path prototype, social data rules, a runtime resource lease coordinator, actor-owned traversal state, combat target-ownership foundations, and a generic actor-owned job lifecycle runtime. These are foundations only: no upstream job-kind handler is registered, melee/firearm execution is not enabled, and inventory/appearance parity remains absent. Combat, full jobs, inventory, appearance, full traversal and full formation are not complete or proven in-game. This contract must be followed before declaring feature parity.


## 9. Implemented lifecycle boundary (v0.5.2 foundation)

The addon now has an initial `DualCompanion.Registry` implementation in `DualCompanion.lua`:
- `resolve(slot)` resolves by exact saved persistent outfit ID, enumerates all returned bodies, rejects duplicates and cross-slot collisions, and fails closed on unreadable identity/death/square state.
- A dead result is considered confirmed only when the exact body also has a loaded square. A stale wrapper reporting dead without a loaded square is treated as saved-unloaded.
- `getContext(2, id, generation)` exposes only the addon-owned secondary mutable context. Slot 1 remains upstream-owned.
- `isCurrent(slot, id, generation, body)` validates the current exact wrapper and generation.
- `beginAction/validateAction/renewAction/finishAction/cancelAction` provide a bounded, actor-owned action token. Only the matching controller owner and generation may finish or renew it.
- Registry snapshots expose diagnostics, not mutable context references.

This implementation is a boundary for subsequent controllers. It does not yet move upstream combat, task, inventory, appearance or traversal state into that context. All six feature areas remain gated until their own controller implementations are extracted and tested.


## 10. Implemented traversal slice (v0.5.4; partial parity only)

`DualCompanion.Traversal` now provides actor-pinned `start/update/cancel` entry points and a live secondary update adapter for ordinary doors, openable windows, intact-window climbing (empty hands required), and positively identified low fences. Each interaction has:
- exact slot-2 persistent ID and generation;
- one owner-bound action token;
- a stable object/resource key and WorldCoordinator lease;
- loaded-square, object-key, distance, floor, primary-conflict and action-state revalidation;
- post-interaction state verification, engine climb completion tracking, safe Wait-mode handling, and lease/action cleanup;
- fail-closed lock metadata checks, secondary-inventory key lookup, and rejection of garage doors until vehicle-clearance logic exists.

It intentionally does not call upstream singleton `BridgeMove`, `BridgeRoute`, or `BridgeLadder` for slot 2, and does not disable collision or manually move/teleport the body. If identity becomes ambiguous during an engine climb, controller access is revoked while the obstacle lease is allowed to expire naturally. It does not yet implement high/tall fences, smashed-window glass cleanup, ladder/stair traversal, garage/vehicle traversal, or full route-planning parity. Those remain explicit release gates.


## 11. Combat target ownership foundation (v0.5.5; not attack parity)

The addon now defines an actor-local combat context, a target lease API, and an explicit `Combat.findTarget` selector. It validates target kind/hostility, excludes companion bodies and the primary's assigned target, checks health/floor/range/visibility, binds the target to a stable runtime ID, and renews/releases a WorldCoordinator lease under the secondary's persistent ID. The selector queries the upstream spatial index around the actor and player, uses the upstream speed score for ranking, skips foreign leases, throttles scans per actor, and caps the full-list fallback. Passive mode, Wait/Stay, and actor invalidation release the target lease.

Only `defend` and `passive` policy flags are currently accepted; they are not autonomous attack modes. This layer is intentionally not connected to autonomous combat yet. It does not select targets automatically, path to them, swing, confirm hits, manage fatigue/footwork, operate weapons, fire, reload, or process shot/reload server responses. The full extraction contract remains the one in `COMBAT_EXTRACTION_MAP_B42.23.md`; PR #46 must not claim combat parity until those behaviors are implemented and tested.
