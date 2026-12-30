# Dual Companion B42.23 — Upstream Stay With Me Parity Audit

Audit basis: repository `main` snapshot at `stay/Bridge/common` (mod.info `0.7.8.1`, minimum B42.23) and Dual Companion branch v0.5.6. The separate `Bridge/common` tree is modversion `0.7`, minimum B42.21, and is not byte-identical; it is not the B42.23 source of truth. This is a source-level architecture audit, not an in-game test.

## Executive finding

The addon currently has one primary Stay With Me body (`Bridge.body`) and one addon-managed secondary body (`Bridge.store.dualCompanionBodyId`). The secondary has its own path state and a per-body diagnostic context, but the original Stay With Me subsystems are not instance-based. They are global singleton modules whose functions and state are coupled to the primary body, primary store, or other singleton modules.

The B42.23 package source is present in this repository under `stay/Bridge/common/media/lua`. It must be treated as the source of truth for parity work; do not infer feature APIs from the addon's context tables.

## 1. Source inventory and isolation risk

| Feature | Upstream source files | Coupling observed | Dual Companion requirement |
|---|---|---|---|
| Core lifecycle / spawn | `client/BridgeMain.lua`, `shared/BridgeCompanion.lua`, `client/BridgePregame.lua` | `Bridge.body`, `Bridge.store.bodyId`, global lifecycle/update hooks, single draft/store consumption | Two stable slot identities, separate creation records, rollback per slot, exact-ID recovery; keep primary owner unchanged |
| Combat | `client/combat/BridgeFight.lua`, `BridgeMelee.lua`, `BridgeGunfight.lua`, `BridgeGunfightTarget.lua`, `BridgeGunfightFire.lua`, `BridgeGunfightReload.lua`, `BridgeWeapon.lua`, `BridgeAim.lua`, `shared/combat/BridgeGunRules.lua` | `BridgeFight.target/state/fatigue/blacklist` and shared weapon/gunfight state; functions often resolve owner/player through global Bridge | Per-body threat/target/cooldown/weapon/stamina state and body-explicit combat operations |
| Task / jobs | `client/work/BridgeTask.lua`, `BridgeWorkSelect.lua`, `BridgeChores.lua`, `client/work/tasks/BridgeTask*.lua`, `shared/work/*` | `BridgeTask.current/queue/phase`, job sequence, shared target/door/ladder progress and Bridge body/store reads | Per-companion queue/current job/progress/cancel token; task code must receive actor context; reserve world targets before side effects |
| Inventory | `client/inventory/BridgeInventory.lua`, `BridgeEquip.lua`, `BridgeFetch.lua`, `BridgeDeposit.lua`, `BridgeGear.lua`, `shared/inventory/*`, server inventory handlers | Global inventory gesture/action state, default body getter returns `Bridge.body`, store-backed policies and server transaction ownership | Body-explicit operations, per-owner transfer/equipment state, item-level reservations, no duplicate transfer |
| Appearance | `client/ui/BridgeAppearance.lua`, `BridgeLooks.lua`, `client/inventory/BridgeInventory.lua`, `client/BridgePregame.lua` | Draft/candidate/window state and preview/application paths read `Bridge.body` and `Bridge.store`; pregame draft represents one companion | Two independent profile records, per-slot editor target, apply/rollback by exact body ID; no mutation of primary profile |
| Traversal | `client/movement/BridgeMove.lua`, `BridgeRoute.lua`, `BridgeDoors.lua`, `BridgeLadder.lua`, `BridgeCar.lua`, `BridgeDrive.lua` | Route/movement state is singleton; ladder uses `BridgeTask.phase/current/queue`; window/door obstacle actions and timed-action ownership are held in the global `BridgeMove` obstacle pipeline | Per-body route/action state, explicit actor arguments, safe action handoff, exclusive door/window/ladder leases |
| Formation | Dual Companion `DualCompanion.lua` | Secondary-only slot offset and overlap relief; primary movement remains upstream singleton | Joint planner for two companion positions, collision-aware path goals, turn/narrow-door fallback and stable slot reassignment |
| Social / dialogue | `client/social/BridgeSocial.lua`, `BridgeChat.lua`, `BridgeMeet.lua`, `shared/social/BridgeSpeech.lua`, `BridgeMood.lua`, `client/ui/BridgeRadial.lua` | Relationship is primarily `Bridge.store`-backed; speech/emote/cooldown state is module-global; current speech path assumes the primary speaker | Three directed pair edges, explicit consent per player-companion route, companion-only close friendship, speaker-addressed queue and renderer |

## 2. Verified structural constraints

- `BridgePregame.newDraft/ensureDraft/consumeInto` and `BridgePregameScreen` currently describe and consume one companion draft into one store. A second slot is not a simple extra menu row; it needs a second validated draft and a separate spawn transaction.
- `BridgeMain.lua` persists the primary identity as `Bridge.store.bodyId` and routes the main lifecycle through `Bridge.body`. This identity and body must never be replaced to run Companion 2.
- `BridgeCompanion.bodies()` can enumerate multiple companion bodies, but enumeration is not proof that their AI, combat, tasks, inventory, speech, or save state are independent.
- `BridgeFight.update(body)` delegates to `BridgeMelee.update(body)`; the mutable melee state is owned by singleton `BridgeMelee.s` and published back into `BridgeFight.*`. The gun target/fire/reload modules also share the singleton `BridgeGunfight` table.
- `BridgeTask` owns global mutable job state and many task modules read/write its phase/current/queue fields. `BridgeLadder` explicitly uses the task singleton during climbing.
- Inventory and appearance accept body arguments in some functions, but their surrounding default paths, draft state, gesture state and store selection still target the primary companion.
- Movement/route functions expose body arguments in many places, but path/route/obstacle progress and action ownership are also global. Passing a second body to one leaf function does not isolate the complete traversal pipeline.

## 3. Refactor rule — do not use a mutable current-companion global

A wrapper that temporarily swaps `Bridge.body`, `Bridge.store`, `BridgeFight`, or `BridgeTask` is rejected. It is unsafe under nested callbacks, event dispatch, errors, re-entrancy, and other mods wrapping the same hooks.

The target architecture is:
1. A stable `CompanionRecord` per slot, keyed by persistent outfit/body identity.
2. Explicit `context` arguments for actor-dependent operations.
3. Per-context controllers for combat, jobs, inventory/equipment, appearance, movement/traversal, needs, and speech.
4. A shared world coordinator only for contested resources (world objects, containers, item identities, doors, work squares, vehicles).
5. Transaction boundaries for spawn, inventory transfer, appearance apply, and save migration.
6. Compatibility adapters around the upstream APIs only where they can prove body ownership and do not mutate primary singleton state.

## 4. Implementation gates by subsystem

### Gate A — identity and startup
- Two independent pregame drafts; validation of names, gender/presentation, appearance, spawn scenario, starting gear and slot enablement.
- Slot 1 maps to the existing primary identity; slot 2 maps to the addon secondary identity. Existing `bodyId` and `dualCompanionBodyId` remain migration sources.
- Spawn slot 2 only after slot 1 is verified; failure rolls back slot 2 only.
- On reload, resolve both IDs exactly once. Duplicate, ambiguous, dead, unloaded, or unreadable identities fail closed and never spawn a replacement automatically.

### Gate B — per-body combat
- Extract decision state from `BridgeFight` and gunfight/weapon modules into actor-owned records before routing any secondary combat tick.
- Every target must be revalidated (alive, loaded, hostile, reachable, not reserved by another companion) immediately before an attack.
- No shared fatigue, target, cooldown, hit, weapon, or blacklist state.
- Preserve vanilla zombie population and all upstream combat capability.

### Gate C — task and world arbitration
- Port each supported task kind individually; do not mark all jobs complete when only movement waypoints work.
- Task lifecycle: validate → acquire leases → execute actor-owned action → verify side effect → release leases. Cancellation, death, timeout, chunk unload and exceptions must release leases.
- Two jobs may run concurrently on distinct targets. Shared container/item/object/door/work-tile mutations require exclusive leases.

### Gate D — inventory and appearance
- Snapshot and mutate the exact companion inventory; no helper may default to `Bridge.body` for secondary operations.
- Transfers are atomic and reserve item identity before removal/addition; rollback if either side fails.
- Appearance editor must bind its candidate, preview, save and apply operation to one stable companion ID. Close/cancel restores only that companion.

### Gate E — traversal and formation
- Movement, route planning, door/window/ladder/fence/vehicle actions require per-body state and actor-specific timed-action ownership.
- Never cancel or replace another companion's active action.
- Formation plans both companions against player position and each other; narrow passages permit a temporary single-file slot without teleporting or disabling collision.

### Gate F — social graph and dialogue
- Player→C1, Player→C2, C1→C2 and C2→C1 are distinct directed records.
- Player routes have independent friendship/trust/affection/romance/consent/conflict state. C1↔C2 are close-friend routes only.
- Shared Life requires both player routes to have explicit accepted consent and mutual close-friend status with no severe unresolved conflict.
- Dialogue queue records speaker ID, target/participants, scene ID and line; renderer must address the actual body. A queue alone is not speech integration.

## 5. Current branch truth

Implemented prototype:
- One secondary spawn/register/remove lifecycle, Follow/Wait/Stay, secondary-only path state, secondary waypoint queue, and secondary formation offset.
- Diagnostic controller snapshots for the six named systems; these are not six working systems.
- Relationship data/rules foundation and runtime resource lease coordinator; neither is yet connected to live Stay With Me events/jobs/UI/rendering.

Not implemented or not runtime-verified:
- Two-slot pregame configuration and transactional startup.
- Independent combat brain, all Stay With Me jobs, inventory transfers/equipment, appearance UI/save/apply, traversal handlers, full formation.
- Live relationship event integration, romance UI/response AI, NPC-to-NPC conversation, three-person scene rendering.
- Save migration and integration tests with ZombieBuddy, Viewpoint, Project A-Life and the user's complete B42.23 stack.

## 6. Required evidence before release

- Lua syntax + automated mock regression tests for each isolated controller and migration.
- Exact B42.23 API verification for every Java method used.
- In-game tests on a copied save: two simultaneous jobs, separate combat targets, inventory transactions, appearance save/apply, door/window/ladder traversal, chunk unload/reload, death/removal/recovery, and three-speaker dialogue.
- Full mod-stack pass with ZombieBuddy, Viewpoint and Project A-Life active.
- No merge while any subsystem is represented only by context metadata, menu entries, or mocked tests.
