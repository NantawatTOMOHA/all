# Dual Companion — Source Reference & Developer Handoff (B42.23)

Status: persistent source map for future development sessions on PR #46. This document tells a future developer/assistant which source to inspect, what each source is authoritative for, and where the existing audits live. It is a navigation and architecture handoff, not a claim that every source file has been re-read in the current session or that gameplay parity is complete.

Last reconciled: 2026-12-26  
Target: Project Zomboid B42.23, single-player  
Working repository: `NantawatTOMOHA/all`  
Working branch: `feature/stay-with-me-dual-companion-b42-23`  
PR: #46 (Draft)
Current add-on version: `0.6.13`.

---

## 1. Authoritative source locations — do not substitute similar projects

### A. Viewpoint Stay With Me: Sim Life — reference implementation

**User-designated source:**

- Repository folder: [StayWithMeViewpointPatch](https://github.com/NantawatTOMOHA/all/tree/main/StayWithMeViewpointPatch)
- Repository: `NantawatTOMOHA/all`
- Ref: `main`
- Purpose: inspect the actual Viewpoint Stay With Me: Sim Life implementation for behavior, design, activity selection, schedules, autonomy, and other Sim Life concepts that are relevant to the add-on.

This is the exact source location supplied by the project owner. Do not replace it with the similarly named `ViewpointStayWithMeInteractions` repository; that is a different Interaction Panel project and is not the Sim Life source.

**Dependency boundary:** Viewpoint Sim Life is development-time reference only. Never add it to `require=`, never hard-import its Lua modules, never assume its Workshop files are installed, and never make core Dual Companion behavior depend on its runtime presence.

**How to use it:** inspect the folder's actual Lua tree and follow each behavior from entry point to state persistence, scheduling/tick callbacks, actor lookup, animation/action calls, and save/load. Record exact file paths and callable APIs before adapting anything. Port behavior/design, not an assumed runtime dependency. Do not copy code wholesale without checking license/permission and ownership.

### B. Stay With Me Original — primary upstream source

**Primary source (inspect first):**

- [rdflwr13/stay-with-me](https://github.com/rdflwr13/stay-with-me)
- Mod ID: `Bridge`
- Workshop ID documented by upstream README: `3800989007`
- Upstream README: [README.md](https://github.com/rdflwr13/stay-with-me/blob/main/README.md)
- Upstream AI/source guide: [AI_AGENTS.md](https://github.com/rdflwr13/stay-with-me/blob/main/Contents/mods/Bridge/AI_AGENTS.md)

The upstream README documents Lua under `Contents/mods/Bridge/common/media/lua`, separated into `client`, `server`, and `shared`. It describes the client bootstrap and the concern-based modules under `client/core`, `client/social`, and `client/world`; per-job implementations are under `client/work/tasks/`. Shared inventory/world/animal/work helpers are grouped by concern.

**Fallback source mirror (use if upstream cannot be accessed):**

- [all/stay on the Dual Companion branch](https://github.com/NantawatTOMOHA/all/tree/feature/stay-with-me-dual-companion-b42-23/stay)
- Ref: `feature/stay-with-me-dual-companion-b42-23`
- In this `stay/` tree, everything other than `stay/DualCompanion/` is the Stay With Me source mirror; `stay/DualCompanion/` is our add-on and must not be classified as Original.

**Important version/source distinction established by the B42.23 audit:**

- The B42.23 package mirror used by the PR's source audits is `stay/Bridge/common/media/lua` (package `modversion=0.7.8.1`, `versionMin=42.23`).
- A separate `Bridge/common` tree is an older B42.21 snapshot (`modversion=0.7`, `versionMin=42.21`) and is not byte-identical. Do not use that older tree as the source of truth for B42.23 behavior.
- If an upstream path is inaccessible, use the owner-designated `stay/` fallback and verify the package metadata before reading behavior. Do not silently switch to a different version.

Upstream license note: the upstream README says All Rights Reserved; reading, personal changes, and compatibility mods are allowed, but re-uploading the mod or its parts without permission is not. Keep changes in the add-on and do not redistribute Original source.

### C. Dual Companion — our add-on implementation

- [DualCompanion source folder](https://github.com/NantawatTOMOHA/all/tree/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion)
- Mod ID: `StayWithMeDualCompanion`
- `stay/DualCompanion/42/mod.info` must retain exactly `require=Bridge`.

This folder owns Companion 2 and additive coordination/extension logic. It must not replace Original files or take over Companion 1.

---

## 2. Dependency and ownership contract

| Project | Classification | Rule |
|---|---|---|
| Stay With Me Original (`Bridge`) | Main Mod / sole required runtime dependency | Owns Companion 1, original primary AI, UI, save fields and behavior. Do not edit Original in place. |
| Stay With Me – Dual Companion (`StayWithMeDualCompanion`) | Add-on / Extension | Adds Companion 2 and independent actor-scoped systems. Does not overwrite Original. |
| Viewpoint Stay With Me: Sim Life | Development-time reference only | Study source/design. No runtime dependency, imports, or assumed installed files. |
| Lifestyle: Hobbies | Optional integration | Isolated adapter only after exact API/version/permission verification. Absence/failure must not block core startup. |
| Lean & Lie | Optional integration | Isolated adapter only after exact API/version verification. Absence/incompatibility must not block core startup. |
| Project A-Life | Compatibility target | Preserve population, AI, work, detection, combat, following, and adoption. Not a dependency. |
| ZombieBuddy | Compatibility target | Preserve its actor identity, lifecycle, and behavior. Not a dependency. |
| TDDUP | Compatibility target | Preserve its NPCs, companions, tasks, and lifecycle. Not a dependency. |

Never solve integration issues by disabling A-Life/NPC systems, reducing zombie populations, taking over another mod's update handlers, or silently degrading Original Companion 1.

---

## 3. Read these existing source audits before changing code

The following files are already maintained in `stay/DualCompanion/`. Read them first; they are the project's accumulated source research and should be updated when new findings are verified.

1. **`DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md`** — normative dependency roles, optional integrations, Workshop identity/API evidence, and runtime boundaries.
2. **`UPSTREAM_SOURCE_INVENTORY_B42.23.md`** — broad Original source inventory, singleton coupling, actor defaults, movement/traversal dependencies, and extraction order.
3. **`COMBAT_EXTRACTION_MAP_B42.23.md`** — melee, firearm, weapon, aim, server request/result ownership, and why body parameters alone do not create independent combat.
4. **`TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`** — task-kind catalogue (35 registrations in the audited B42.23 source), task files, chore planner, inventory dependencies, and singleton blockers.
5. **`PARITY_AUDIT_B42.23.md`** — feature-by-feature status against Original and remaining gaps.
6. **`ARCHITECTURE_CONTRACT_B42.23.md`** — add-on architecture and controller boundaries.
7. **`FULL_DUAL_COMPANION_SPEC.md`** — complete intended behavior and acceptance criteria.
8. **`IMPLEMENTATION_CHECKLIST_B42.23.md`** — implementation ledger; distinguish automated-test coverage from in-game verification.
9. **`TEST_PLAN.md`** — automated and copied-save/live-game test matrix.
10. **`AUDIT.md`** — accumulated audit notes.
11. **`COURTSHIP_GUIDE.md`** — social/consent design guidance; not proof that the UI/event pipeline is implemented.

Navigation links:
- [Upstream source inventory](https://github.com/NantawatTOMOHA/all/blob/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion/UPSTREAM_SOURCE_INVENTORY_B42.23.md)
- [Combat extraction map](https://github.com/NantawatTOMOHA/all/blob/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion/COMBAT_EXTRACTION_MAP_B42.23.md)
- [Task runtime extraction map](https://github.com/NantawatTOMOHA/all/blob/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion/TASK_RUNTIME_EXTRACTION_MAP_B42.23.md)
- [Parity audit](https://github.com/NantawatTOMOHA/all/blob/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion/PARITY_AUDIT_B42.23.md)
- [Implementation checklist](https://github.com/NantawatTOMOHA/all/blob/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion/IMPLEMENTATION_CHECKLIST_B42.23.md)

---

## 4. Original source map — where to inspect each behavior

The paths below refer to the audited B42.23 mirror under `stay/Bridge/common/media/lua/`. Always read the extraction maps above before calling an upstream function from Companion 2.

### Bootstrap, identity, save and event routing

- `client/BridgeMain.lua` — global `Bridge` bootstrap, primary state, event registration, command/server-response routing and lifecycle glue.
- `client/core/` — upstream README's separated core concerns: item logging, spawn, settings, body AI and commands.
- `client/social/` — speech, outfit and mourning-related behavior.
- `client/world/` — claim/world integration.
- `shared/` — common data, save/store and helper modules; inspect exact load order before introducing a dependency.

### Movement, Follow and traversal

- `client/movement/BridgeMove.lua` — Follow/path progression, obstacle detection, door/window/crossing state and locomotion. It contains shared mutable module state; do not assume a body argument makes it actor-independent.
- `client/movement/BridgeRoute.lua` — route request/progress/reset. Its route state is shared and reset can affect the primary.
- `client/movement/BridgeDoors.lua` — door/key helpers and door action decisions; distinguish body-explicit read helpers from helpers that default to `Bridge.body`.
- `client/movement/BridgeLadder.lua` — ladder traversal coupled to task/route state.
- `client/movement/BridgeCar.lua`, `BridgeDrive.lua` — vehicle actions; not covered by the add-on's basic same-floor waypoint queue.

### Combat and weapons

- `client/combat/BridgeFight.lua` — public combat facade and hit/target-facing behavior.
- `client/combat/BridgeMelee.lua` — actual melee state machine (`BridgeMelee.s` is singleton-owned in audited B42.23 source).
- `client/combat/BridgeGunfight.lua` — firearm controller and primary-body guard.
- `client/combat/BridgeGunfightTarget.lua`, `BridgeGunfightFire.lua`, `BridgeGunfightReload.lua` — firearm target/fire/reload submodules sharing mutable `BridgeGunfight` state.
- `client/combat/BridgeWeapon.lua`, `BridgeAim.lua` — weapon and aiming behavior; cross-coupled with inventory/movement/combat.
- `server/combat/BridgeGunServer.lua` — server-side firearm authority, shot/reload request and result ownership. Actor identity/action-token protocol must be addressed before two independent shooters can work.

### Tasks, chores, inventory and care

- `client/work/BridgeTask.lua` — primary singleton task lifecycle and shared task state.
- `client/work/tasks/` — one file per task kind in the audited package; use the exact 35-kind catalogue in `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`.
- `client/work/BridgeChores.lua` — autonomous chore planner; planner state is separate from the task executor and also needs actor ownership.
- `client/work/BridgeWorkSelect.lua` — task target selection/UI, not a secondary-safe execution engine.
- `client/inventory/BridgeInventory.lua` — inventory traversal, UI and transfer state; audited `body()` helper defaults to `Bridge.body`.
- `client/inventory/BridgeEquip.lua`, `BridgeFetch.lua`, `BridgeDeposit.lua`, `BridgeGear.lua` — equipment, fetch, deposit and gear paths with shared state/cross-calls.
- `client/BridgeHeal.lua` or the corresponding healing module in the audited tree — healing/care is a separate controller, not automatically covered by task-kind extraction. Confirm exact path in the current source tree before editing.

### Social and Sim Life

Use the exact user-designated Viewpoint folder from Section 1A. For a Sim Life feature, inspect in this order:
1. `StayWithMeChill.lua` — actual at-home autonomous activity state, needs, scans, safety, action selection and execution.
2. `StayWithMeRoutine.lua` — clock-based weights layered over Chill; it is a schedule modifier, not the executor.
3. `StayWithMeWorkout.lua` — player-linked exercise state machine and animation/move selection.
4. `StayWithMeExtras.lua` and `StayWithMeCompat.lua` — pet/lifestyle extras and integration hooks.
5. `StayWithMeLife.lua` — encounter/recruitment/story/relationship entry flows, not the home routine.
6. Original `BridgeChill`/work/social/body APIs in the B42.23 source mirror — confirm which actions and persistence facilities actually belong to Original.

The Viewpoint scripts use Original singleton state (`Bridge.body`, `Bridge.store`, `BridgeTask`, `SWMChill`, `SWMWorkout`). Never invoke those controllers as a second actor's executor. Rebuild each adopted behavior with actor-local state, explicit actor identity/generation, exact target/item leases, precondition/postcondition checks, cancellation rollback, and save/load recovery.

The add-on's `DualCompanionSimLife.lua` currently provides persistent actor-local profiles, personality, mood, simulated needs, hobby preferences/affinity, habits, bounded memories and a decision scorer. It does **not** yet execute autonomous routines, chores, workout animations, social scenes or survival actions. Treat `chooseActivity` as a decision primitive only; a separate actor-owned scheduler and concrete task adapters are still required.

Keep Sim Life state separate for both actors. The add-on may observe/coordinate Original but must not mutate Original's primary state behind its back. Do not claim a feature is implemented merely because a design guide or reference behavior has been documented. Verify entry point, update cadence, actor binding, action completion, interruption, save/load and chunk recovery.

---

## 5. Critical architectural findings already verified against B42.23 Original

These are the reasons the add-on must build explicit per-actor controllers instead of calling Original's primary singleton pipelines twice:

- `Bridge.body`, `Bridge.store`, and several controller tables are primary-owned mutable state.
- `BridgeFight.update(body)` delegates to the singleton `BridgeMelee.s`; the body argument does not isolate melee phase, swing, target, fatigue, footwork or recovery.
- `BridgeGunfight.update(body, S)` rejects a non-`Bridge.body` body in the audited source. Target/fire/reload siblings share the same `BridgeGunfight` state.
- Server gun shot/reload result routing and reload state are player-keyed/singleton-bound; requests/results need actor persistent identity and action tokens before independent concurrent firearm use.
- `BridgeTask.start/update/cancel` are primary/singleton-bound; the task planner, queue, current target, phase, callbacks and cleanup are shared.
- `BridgeChores` owns autonomous planner/cooldown/scan state and calls the task/inventory pipeline; duplicating only the task queue is insufficient.

**Bed/Lay/GetUp extraction warning:** the owner-designated Original source `Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua` (blob `69ac6efac70869e70c661d978f65ad25fb83d8b3`) contains the reference `BridgeTask.kinds.lay` phase machine and animation names. It is not safe to port directly: `lieAt` writes actor X/Y/Z and last coordinates, `bedApplyDown` calls `U.placeAt` and disables collision, `bedClear` repositions and restores collision, and all phases/plan/sleep/up state are held in shared `BridgeTask` globals. The add-on must keep its existing fail-closed bed discovery/approach and design a separate IsoZombie-safe Lay/GetUp transition with normal collision, actor-local phases, exact bed lease, retryable rollback, and no coordinate teleport. Do not interpret the Original animation identifiers as proof that the state can safely run on a humanized IsoZombie.
- `BridgeInventory` defaults to `Bridge.body`; fetch/deposit/equip/gesture state and callbacks need actor-scoped transactions and item/container reservations.
- `BridgeMove`, `BridgeRoute`, `BridgeDoors`, and `BridgeLadder` share obstacle/route/action state; a secondary must own its own route/path/obstacle/action records and use only audited body-explicit leaf helpers.
- `BridgeCompanion.bodies()` enumerating multiple bodies does not imply independent AI.

**Forbidden shortcuts:**
- Never temporarily swap `Bridge.body`, `Bridge.store`, `BridgeFight`, `BridgeTask`, or other Original globals to impersonate Companion 2.
- Never call primary singleton reset/update/start/cancel pipelines for slot 2.
- Never replace native pathfinding with manual coordinate teleporting.
- Never disable collision/no-clip as a recovery shortcut.
- Never mutate `Bridge.body` or Original save/state as a side effect of secondary operations.
- Preserve the primary's normal update path exactly once.

---

## 6. Current add-on modules — inspect before adding another manager

The add-on's current controller boundaries include:

- `42/media/lua/client/DualCompanion.lua` — public API, identity/lifecycle, spawn/register/remove, actor contexts, movement and top-level integration.
- `42/media/lua/client/DualCompanionTaskRuntime.lua` — actor-owned secondary job lifecycle and leases.
- `42/media/lua/client/DualCompanionWorldCoordinator.lua` — shared world-target/action leases and coordination.
- `42/media/lua/client/DualCompanionSocial.lua` — independent directed relationships, consent/proposal state and dialogue queue foundations.
- `42/media/lua/client/DualCompanionSimLife.lua` — Sim Life extension foundation; compare with the user-designated Viewpoint reference before expanding.
- `42/media/lua/client/ZZZ_DualCompanionPoseController.lua` — actor-owned pose state and sit/stand controller.
- `42/media/lua/client/ZZZ_DualCompanionSeatResolver.lua` — bounded seat/bed discovery, identity and approach resolution.

Before creating a helper or manager, search these modules and the tests for an existing equivalent. Reuse one canonical actor resolver, lease coordinator, path owner and task runtime. Small module-local guards may be intentionally duplicated to avoid load-order coupling; remove semantic duplication only after proving the contracts are identical.

---

## 6A. Sim Life source ownership and current decision-core invariants

The user-designated Viewpoint reference was fetched directly from `StayWithMeViewpointPatch` on `main` on 2026-12-26:

- `StayWithMeRoutine.lua` (blob `0447247e2c587d5094ddd1c35d96fc3db542089e`) is a clock-block weight layer that wraps `SWMChill.rawWeights`; it is not the task executor.
- `StayWithMeChill.lua` (blob `b441ec2661c1a06100d74b9a8c61d8f7203aeb54`) is the home-activity runtime, but its `body()` resolves `Bridge.body` and it coordinates `BridgeTask`, `BridgeMove`, and `Bridge.setPose`. Never call it for Companion 2.
- `StayWithMeLife.lua` (blob `834f0e317aac4fd7655bc92681e18fb2a6ea9248`) owns recruitment/relationship/story entry and lifecycle hooks.
- `StayWithMeCompat.lua` (blob `05ff98544ccb6e164d0a6772774ddb373b885ef0`) is an Original integration patch with primary-singleton assumptions; it is not a reusable secondary adapter.

Current add-on separation: `DualCompanionSimLife.lua` owns actor-local profile and activity decision scoring; `DualCompanionTaskRuntime.lua` plus task adapters must own actual engine actions. Keep these concerns separate.
A call-site audit on the current branch confirms that `DualCompanion.lua` only initializes saved profiles and lazily ensures slot 2's profile. No module currently calls `chooseActivity()` or dispatches its result; TaskRuntime also has no Sim Life calls. Therefore routine/mood/needs scoring is a tested decision core, **not an autonomous life system yet**. The next integration must add a single actor-owned scheduler with bounded cadence, exact slot-2 identity/generation checks, safe context collection, action-token/lease ownership, and TaskRuntime adapters. Record activity completion only after the engine action's postcondition is verified.

Decision-core invariants added in the current continuation:
- Missing/legacy learned affinity is neutral 50, and the first completed activity moves it to 52.
- Explicit Like/Dislike is a separate modifier and must not create, zero, or reset learned affinity.
- Interrupted/failed/declined activities do not increase learned affinity.
- Invalid safety/indoor/hour/availability context is rejected rather than silently enabling activities or defaulting to midday.
- A false safety flag takes priority and returns `seek_safety` even before ordinary candidate scoring.
- Daily routine scoring maps the nine Viewpoint time blocks onto supported add-on activities only; mood/intensity scoring is an additional preference signal, not a task dispatch or moodle mutation.
- Regression coverage includes breakfast/cooking, chores/cleaning, evening/TV, bedtime/rest, and bored-mood/leisure selection. The test uses a detached profile snapshot and restores it after the scenario.
- Low hunger prioritizes cooking/shared meals; low household-order prioritizes cleaning. Hygiene remains a tracked simulated need but must not be satisfied by a fake cleaning score; add a shower/wash activity only with a verified actor-owned task adapter.

Before extending Sim Life, read this section and the current tests around the `Sim Life profiles` block in `tests/lua/test_dual_companion_lifecycle.lua`. Do not call Viewpoint's Chill or Compat runtime for slot 2.
For activity extraction, also read the **Viewpoint Chill action extraction map** in `SOURCE_REFERENCE_MAP_B42.23.md`: it records `A.cook`, `A.sleep`, `A.shower`, `A.tidy`, `A.rest`, `A.gym`, the `tryJob/chooseNext` scheduler, and the specific primary-singleton/coordinate-mutation hazards. The Original/Viewpoint action names are not evidence that their handlers are safe for IsoZombie Companion 2.

---

## 7. Required workflow for every future feature

1. Confirm branch/head and read the current checklist, parity audit and dependency contract.
2. Inspect the exact relevant Original source from `stay/Bridge/common/media/lua`; if unavailable, inspect upstream `rdflwr13/stay-with-me`. Do not use the old B42.21 tree for B42.23 conclusions.
3. Inspect the user-designated Viewpoint Sim Life folder when the feature is Sim Life-related. Record exact file path, functions, state owner, event/tick cadence and save/load behavior.
4. Trace all global reads/writes, actor defaults, event callbacks, timed actions, server messages, item/world side effects, rollback, cancellation, death, chunk unload and save/load.
5. Design the Companion 2 path as an actor-scoped adapter/controller. Do not temporarily impersonate Companion 1.
6. Search existing add-on code for semantic duplicates before adding a new module/helper. Keep one owner for each responsibility.
7. Add failure-injection and regression tests for malformed/missing API, exceptions, stale IDs, duplicate identities, chunk reload, cancellation, timeouts, and resource conflicts.
8. Update the source inventory/extraction map, parity audit, checklist and test plan in the same workstream.
9. Run all applicable CI jobs and report each job's actual result separately.
10. Keep PR #46 Draft until copied-save in-game tests pass on B42.23 with the required compatibility stack active. Automated mocks and Java API fixtures are not live-game proof.

---

## 8. Evidence and uncertainty labels

Use these labels in future reports:

- **Source verified:** exact code/path inspected in the selected B42.23 source.
- **Automated verified:** named regression/CI test passed.
- **Runtime fixture verified:** tested against pinned B42.23 API/JAR fixture; not the game itself.
- **In-game verified:** reproduced and observed in a live B42.23 session on a copied save.
- **Design/reference only:** found in Viewpoint Sim Life or specification, but not yet implemented.
- **Unknown/unverified:** source/API/load order/behavior not established; do not guess.

A source inventory is not a parity claim. A registered task kind is not proof of working task execution. Target ownership is not autonomous combat. A controller context is not a complete independent AI. Never report full completion without the live acceptance matrix.

---

## 9. First files to open in a new continuation chat

Read in this order:

1. This file: `SOURCE_REFERENCE_AND_DEVELOPER_HANDOFF_B42.23.md`
2. `DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md`
3. `IMPLEMENTATION_CHECKLIST_B42.23.md`
4. `PARITY_AUDIT_B42.23.md`
5. The relevant extraction map (`UPSTREAM_SOURCE_INVENTORY`, `COMBAT_EXTRACTION_MAP`, or `TASK_RUNTIME_EXTRACTION_MAP`)
6. The exact Original source files and, for Sim Life, the user-designated `StayWithMeViewpointPatch` source folder.

The source links in Section 1 are the owner-designated locations. Preserve them in any future handoff or PR description.


## 10. Latest Sim Life scheduler continuation state — 2026-12-26

The decision scorer now has one narrow actor-owned execution path:
- New file: `42/media/lua/client/DualCompanionSimLifeScheduler.lua`.
- `DualCompanion.lua` invokes the scheduler only after the exact slot-2 update and TaskRuntime tick. It supplies a bounded threat result and a separate `canStart` gate.
- `SL.setAutonomy(2, true/false)` persists the explicit per-profile opt-in and is exposed in the Companion 2 radial submenu as Enable/Disable Sim Life autonomy. Default is false.
- Only `resting` is currently dispatched, using `SeatResolver.enqueueSitSeat(2, 5)`; it remains actor-owned through the existing chair task. The scheduler requires the actual `getGameTime():getTimeOfDay()` and `getNightsSurvived()` values; it considers rest at 22:00–06:00 or below 25 energy and persists the completed night marker in the actor profile to avoid repeat rests after context/chunk recreation. Missing/invalid clock fails closed. Rest duration is 90 seconds measured from the handler's verified `sitting` phase (not enqueue/approach); decision cooldown is 30 seconds after task settlement. Completion waits for TaskRuntime's successful stand rollback and lease release, including multi-tick cleanup retries.
- The threat gate scans at most 256 loaded-cell zombie-list entries. Unreadable/oversized lists and JNI getter failures fail closed; any living same-floor zombie within 8 tiles blocks or interrupts rest. This is conservative and may also pause near friendly humanized NPCs.
- The scheduler records completion only after the SeatResolver stand-up/exit cleanup returns success. Early exit is interrupted; a missing task never receives a completion reward. Pending stand-up retains scheduler ownership.
- New regression cases cover stale generation, Follow/unsafe/competing-task gates, queued/active task ownership, deferred stand-up, completion postcondition, threat interruption and disabling autonomy.

## Current continuation state — v0.6.17 (2026-12-27)

- The radial Enable/Disable Sim Life autonomy toggle is implemented for Companion 2; it does not change Follow/Wait/Stay semantics.
- Passive needs progression is implemented in `DualCompanionSimLife.advanceNeeds` and called from the existing actor scheduler only when opt-in autonomy is enabled. It uses GameTime world age, preserves fractional drift, bounds catch-up, and never mutates vanilla moodles, health, inventory, movement, or Companion 1. Legacy profiles establish the baseline on their first opt-in scheduler advance without retroactive drain.
- Exact B42.23 runtime CI now checks `GameTime.getWorldAgeHours()`, `getTimeOfDay()`, and `getNightsSurvived()`.
- Verified actor-owned activity adapters now include chair rest and safe food consumption from Companion 2's own direct inventory. The `eatFood` handler revalidates item ID/full type/container, rejects rotten/raw/burnt/frozen food, uses the exact IsoZombie's `Eat` bump animation and removes only the exact food object from that actor's own ItemContainer, owns and clears only that animation, and is cancellable before the one-shot commit. It intentionally does not call vanilla Eat/Stats or Original's BridgeCare fallback. The scheduler records eating and hunger recovery only after TaskRuntime completion settlement.

Important remaining work:
1. Verify chair Sit/Stand and Eat animations, actual item consumption/hunger effects, cancellation, passive-needs tuning, save/reload and threat interruption in a copied B42.23 save, with ZombieBuddy, Project A-Life and TDDUP active.
2. Implement separate adapters for cooking/shared meal, food preparation/transfer, cleaning, shower/wash, hobbies, animal care and dialogue only after exact engine/source APIs, actor ownership, leases, cancellation and postconditions are audited. Bed Lay/GetUp remains blocked until an IsoZombie-compatible engine transition is proven.
3. Expand actual in-game time-block activity execution; the scorer has routine weights but only resting currently has a verified autonomous task adapter.
4. Reconcile save/reload, chunk unload, threat-scan edge cases and the full copied-save matrix. Do not claim autonomy parity or release readiness.

Clock source reference: B42.23 `GameTime.getTimeOfDay()`, `getNightsSurvived()`, and `getWorldAgeHours()` are documented at https://projectzomboid.com/modding/zombie/GameTime.html; vanilla code demonstrates `GameTime.getInstance():getTimeOfDay()` in https://github.com/Project-Zomboid-Community-Modding/ProjectZomboid-Vanilla-Lua/blob/main/server/Farming/SFarmingSystem.lua. Runtime calls must remain protected and fail closed.


### 2026-12-28 — Eat animation ownership follow-up

A cancellation regression now covers a second controller taking over the bump animation while the Eat task is active. The adapter must preserve both the foreign bump type and its completion latch; it must not clear a `ClimbFence` animation or force `BumpAnimFinished=true`. Only the adapter's own `Eat` animation may be cleared/restored. The exact regression lives in `tests/lua/test_dual_companion_lifecycle.lua`.

The code and regression have been committed separately. Verify fresh Push and PR CI on the new branch head before marking the checklist item green. This mock regression still requires copied-save validation in B42.23.


### 2026-12-28 — CI failure triage and cooking-reference audit

The failed lifecycle assertion on prior head `4fdda5008c8b1c70d616ae6a46ff74be96a99819` was a test isolation defect. The test correctly left a simulated foreign `ClimbFence` bump animation and its `BumpAnimFinished=false` latch untouched, but attempted to enqueue another Eat job on that still-busy mock actor. The actor-idle guard correctly refused it. The updated test now asserts that this enqueue is rejected without queue mutation, then resets the mock actor to idle using `setBumpType` and `setVariable` before the unrelated threat-interruption test.

Do not "fix" this by weakening `validActorBody` or allowing Eat to replace another controller's animation.

A source audit of both the repository fallback task directory and the primary `rdflwr13/stay-with-me` main tree found no `BridgeTaskCook.lua` or Shared Meal task implementation. The available Original work-task references include Eat and Seat, not Cook. Cooking/Shared Meal must remain unimplemented until an actual B42.23 cooking execution source and item-transaction contract are found. Never infer a cook handler from the filename or from Eat semantics.

Latest test file blob after this fix: `23a3eb850c4fc050752823b0817260e261d49b55`. The next action is to verify fresh Push and PR CI for the new head, including the Lua lifecycle suite. Java compilation failure on the prior run was an external Maven Central HTTP 429 dependency-resolution failure; retry before treating it as a code defect.


### 2026-12-28 — Exact Eat consumption semantics

Follow-up source inspection corrected an easy-to-make assumption: Original `BridgeTask.applyEat` is an inventory-consumption helper, not a direct IsoZombie nutrition-stat update. In primary Original `BridgeTask.lua` (blob `d077967e9f5367ab34860bb4db394caca26c8c38`), it removes the item, falls back to `BridgeCare.consume` when needed, and creates a `replaceOnUse` item. `BridgeCare.consume` (blob `9c5a4f2412ff942b7a20901a4b88606c02f8a4a9`) handles fluid amount/drainable use and container removal.

The Add-on's intentionally narrow Eat path removes one exact, safe, non-drainable, single-count item from Companion 2's own inventory. Sim Life hunger is profile data, not vanilla player nutrition: the configured +12 hunger recovery is awarded only after TaskRuntime confirms completed removal and settles the task/lease. The lifecycle regression verifies hunger 20 -> 32 after settlement and verifies that `body.Eat()` is never invoked.

Keep drainable/fluid items, replacement items, and hand-required foods excluded until their complete secondary-actor transaction and rollback are separately implemented and tested.


### 2026-12-28 — Foreign animation completion race

The Eat adapter now records `job.state.animationStarted=true` only after its `Eat` bump is positively read back. During cleanup, an empty bump type after a verified start is not treated as restored ownership: a different controller may have taken over and finished between ticks. In that state, preserve `BumpAnimFinished` rather than forcing it true. Only clear/restore the latch while the current bump is still the adapter's `Eat`, or restore the latch after a failed start that never verified an Eat bump and has no foreign bump active.

The regression now covers both a still-active foreign `ClimbFence` and a foreign animation that has already cleared while its latch remains false. It also verifies no new Eat job enters the queue while the foreign bump is active. Source and test blobs: `8fe86b811ec72dbef18ce6a61074d03970c85af9` and `e6648062ab6141c1c02493867dae405655e9e222`.

## 2026-12-28 — BrushTeeth / WashSink implementation gate

The primary Original task references have now been retrieved and hash-checked against the repository fallback mirror:

- `BridgeTaskBrushTeeth.lua`: `8a3bc5aa754578c70d0198a8636aa6f996eca636`.
- `BridgeTaskWashSink.lua`: `1748e8e59653d393ba58c4a8648306beb5c934aa`.
- `BridgeWash.lua`: `d0eb53d757ca038a8387aef965d0d2b074e332b2`.
- `BridgeTask.lua`: `d077967e9f5367ab34860bb4db394caca26c8c38`.

The Original BrushTeeth flow is not a safe direct adapter: it depends on singleton task phase/target/queue state, uses `holdFillItem` (weapon put-away, hand mutation, shared prop and redress), and defaults its cooldown to `Bridge.store`. The sink lookup is parameterized by body but its boundedness and world-target validation are not yet established. The WashSink flow has even broader side effects: hand/weapon transitions, visual dirt/blood mutation, sink-fluid mutation, and save-outfit behavior. Therefore neither handler is marked implemented in this revision. No unsupported handler or fake hygiene completion was added. See `SOURCE_REFERENCE_MAP_B42.23.md` for the exact source paths, SHAs and implementation gate.


## 2026-12-28 — sink discovery is not safe to reuse for Companion 2

A line-level review of Original `BridgeWash.lua` (blob SHA `d0eb53d757ca038a8387aef965d0d2b074e332b2`) found three independent hazards: `waterList` at line 410 defaults to radius 15 (up to 961 squares) and has no explicit object/candidate budget; its cache is a single module-global body/key/output tuple using `Bridge.tick`; and `spotNear` at lines 820–834 can replace its body argument with `BridgeData.owner()` when `BridgeMove.keepFar()` is true. Thus directly calling Original `findBrushWater(body)` is not a valid Companion 2 implementation. Original `BridgeWash.clean` also sends the water command using `BridgeData.owner()` at line 965.

Required implementation: write a bounded secondary-owned scan (hard caps for squares, objects per square, total objects, and candidates; overflow fails closed), use Companion 2 itself in adjacent-position resolution, reject proxies and tainted/empty/unreadable sources, derive a stable exact sink target key, reserve it through WorldCoordinator, then revalidate the same object/square/adjacent tile before and during pathing. The sink must remain leased through animation and cleanup. Do not call Original `waterList`, `findBrushWater`, `spotNear`, `holdFillItem`, `BridgeTask.setBrushCooldown`, or `BridgeWash.clean` from the secondary adapter.

This audit does not register or claim a BrushTeeth handler. It prevents an unsafe direct port while defining the next implementable slice. See Source Reference Map for exact source lines and SHAs.


## Bounded sink discovery implementation — 2026-12-28

A first isolated implementation slice now exists at `42/media/lua/client/ZZZ_DualCompanionSinkDiscovery.lua`. It scans only around the exact supplied Companion 2 body, with radius 1–8 (default 5), maximum 289 squares, 128 objects per square, 4096 total objects, and 32 candidates. Any unreadable enumeration or cap overflow returns no result rather than a partial list. It does not use Original's module-global water-list cache or `spotNear` owner substitution. Candidate classification is intentionally narrow: Original water-object helper + water rank 3 (sink/tap/bath/toilet), at least one fluid unit, readable untainted-water state, exact square identity, and an object-index-backed WorldCoordinator target key. Wells, generic fluid objects, natural-water proxies, empty and tainted sources are excluded.

Regression source: `tests/lua/test_dual_companion_sink_discovery.lua`. The static workflow now parses and runs this test. The code now includes an exact-actor adjacent-square resolver: `resolveAdjacent` calls `AdjacentFreeTileFinder.Find(candidate.square, body)` with Companion 2, rejects non-adjacent/different-floor results, and rechecks sink object/square identity. Tests assert that the finder receives Companion 2. The code is still not a BrushTeeth adapter: actor-owned path lifecycle, lease lifecycle, arrival/during-path revalidation, hand/animation transaction, threat interruption, and profile cooldown remain unimplemented. Keep the handler unregistered and do not report hygiene as supported until those stages pass.


## 2026-12-28 — Brush Teeth implementation supersedes the earlier unregistered-handler audit

The earlier sections above accurately record the state before the Brush Teeth handler existed. They are now superseded for the narrow Brush Teeth path only: the add-on registers task kind brushTeeth, the Sim Life scheduler can dispatch it when opt-in autonomy is enabled and profile hygiene is low, and the adapter uses the shared TaskRuntime, WorldCoordinator, threat scanner, and secondary path controller.

Source-of-truth references:
- Original BrushTeeth task: rdflwr13/stay-with-me, Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskBrushTeeth.lua, SHA 8a3bc5aa754578c70d0198a8636aa6f996eca636.
- Original BridgeTask.lua, SHA d077967e9f5367ab34860bb4db394caca26c8c38: `U.ffMult()`/`BridgeTask.ffMult` at lines 23–30 (true multiplier clamped to 1–10); Brush item list/constants at lines 263–274; recursive item lookup, unsafe holdFillItem and singleton cooldown.
- Original BridgeWash.lua, SHA d0eb53d757ca038a8387aef965d0d2b074e332b2: water object/rank/amount, feeding trough filter, global waterList cache and unsafe spotNear/owner substitution.
- New sink resolver: ZZZ_DualCompanionSinkDiscovery.lua, SHA 26dfedacf5d8747553d83e296f9819d6004cdf1. The active object binding is task-token scoped; stale cleanup is idempotent and cannot clear a newer binding after expiry. It pins the selected Java object wrapper in a bounded 16-entry/180-second active-lease identity map, rejects same-index replacement objects, and rejects duplicate binding attempts so a second enqueue cannot overwrite the first task's identity.
- Shared secondary path owner: `DualCompanion.lua`, SHA `ae99e7e2306781af7ebe90b09b72cfc20ee39d38`. `approachSecondary` accepts a per-task token and will not take over an active route carrying a different token; `stopSecondaryPath` is a no-op for stale tokens or absent ownership. `Movement.cleaned` clears ownership only after the engine path cleanup succeeds.
- New task adapter: ZZZ_DualCompanionZZBrushAdapter.lua, SHA b4b7a5ddbce0cac1a2cce82587fce9892ecbedde. Delayed secondary-hand restoration rechecks primary-hand ownership on every cleanup retry so it cannot overwrite a later foreign controller change. Its hand rollback is retry-safe across partial setter failures and preserves foreign secondary-hand ownership. Before beginning/continuing the animation it also requires the actor's current square to match the reserved adjacent stand square, not merely a loose radius around the target. The completion transaction uses `brushing` → `restoring` → `committing` phases so an animation that has already ended is not incorrectly required to remain active while hand/profile cleanup retries. Cooldown and hygiene commits have independent success flags, fixed cooldown expiry, and a bounded retry budget. Sim Life `recordActivity` receives the same task token as an idempotency key and stores at most 32 receipts in the profile, so a retried/re-entered task cannot apply the hygiene/activity mutation twice. Path ownership is claimed only after the shared controller confirms `moving`; the same unique per-task token is passed to `D.approachSecondary` and `D.stopSecondaryPath`. The shared controller refuses a second token while a route is active and stale/no-token cleanup cannot stop a route owned by another task. It also samples Original's 600–960 tick duration bounds and plays/stops the `NA_BrushTeeth1`–`4` sound family through Companion 2's own emitter, with retryable sound cleanup. Its timing reads Original `Bridge.time` and multiplies elapsed ticks by `getGameTime():getTrueMultiplier()` clamped to [1,10], matching the audited `BridgeTask.ffMult()` utility. The zero-based sound timer and 180-tick interval also follow Original scheduling.
- Sim Life profile cooldown and brushing activity: DualCompanionSimLife.lua, SHA 463bc70f80f763bd712b7b2a86e0d442eba83ec2.
- Opt-in scheduler dispatch/ownership: DualCompanionSimLifeScheduler.lua, SHA 1e34942960db3ab0b111db818ffbc176d3e93011.
- Regression suites: test_dual_companion_sink_discovery.lua, test_dual_companion_brush_adapter.lua, test_dual_companion_sim_life_cooldowns.lua, and test_dual_companion_sim_life_scheduler_brush.lua. Current test blob SHAs are recorded in SOURCE_REFERENCE_MAP_B42.23.md. The latest Brush adapter regression also injects cooldown/activity commit failures after animation and hand cleanup, verifies independent retries without repeating a successful cooldown, asserts busy/unowned path states are never stopped, tests periodic sound restart and failed sound-stop retry, and covers both 600-tick and 960-tick duration bounds, and verifies a 4x true multiplier completes the same Original tick duration in one-quarter of Bridge.time ticks. The lifecycle suite verifies active-route token exclusivity, stale-token and unscoped stop no-ops, and release/reacquisition by a newer owner. The Brush adapter suite also verifies that a route-update failure and a deferred abort retain cleanup ownership until the task's token-scoped stop retry settles. It also verifies that a failed route re-request cannot drop the prior task's path ownership token before cleanup. The Brush adapter suite asserts Original's sound-before-completion ordering, including the final sound handle being stopped immediately at task completion.

Implementation rules:
1. Never call Original BridgeTask.kinds.brushTeeth.update/leave, BridgeTask.holdFillItem, BridgeTask.setBrushCooldown, BridgeWash.findBrushWater, BridgeWash.spotNear, BridgeWash.waterList, or BridgeWash.clean for Companion 2.
2. Do not store Java userdata in TaskRuntime payload/handler state. Store primitive sink coordinates/object index/target key and re-resolve the exact object before use.
3. The WorldCoordinator lease is acquired by TaskRuntime before handler validation/start and renewed while active. Handler cancel must stop the shared secondary path, clear only an owned BrushTeeth animation, and restore hands only when the toothbrush is still the exact item held by Companion 2. Runtime rollback must settle before lease release.
4. Threat interruption, mode changes, task timeout, invalid sink/water state, stale object identity, path cleanup failure, and hand restore failure all fail closed. Do not clear another controller's bump animation or overwrite hands after another controller takes ownership.
5. Original does not consume sink water or the toothbrush. The add-on preserves that. Cooldown is 12 world-age hours in Companion 2's own Sim Life profile; successful brushing adds 12 to profile hygiene.
   Exact sound reference: Original `BridgeSound.lua` SHA `869a9d07cd810e8b6a59cdfcc72eac4e2f648139`; `BridgeSound.sfx(body, sound)` uses the supplied body's emitter and returns a stop handle. Exact animation reference: `na_brushteeth.xml` SHA `a879f85c2d46e78875726e903bc866b2aadd639a`, with `BrushTeeth` bump condition and `Bob_BrushTeeth` looped animation.
6. Current implementation is intentionally narrower than Original parity: toothbrush lookup is direct-inventory only (512 item cap, no nested bag traversal). Sound playback and `Bridge.time`/`ffMult` timing follow the audited Original behavior; keep the nested-container search open until B42.23 `InventoryContainer` traversal APIs and ownership rollback are verified.
7. The B42.23 workflow parses and executes mocked regression suites and checks exact Java API names for hand setters/model refresh/facing. A green CI run is not a copied-save gameplay test. Keep PR #46 Draft until latest-head CI is green and the real B42.23 in-game matrix passes with ZombieBuddy, Viewpoint, Project A-Life, and TDDUP enabled.

The latest test failure encountered before this handoff was a fixture-order error: the foreign ClimbFence test left its simulated actor busy before the next enqueue. The test was corrected to reset the fixture before enqueue. Re-check the latest branch head and both Push/PR workflow runs before treating the tests as passed.
