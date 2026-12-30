# Source Reference Map — Stay With Me Dual Companion (B42.23)

**Purpose:** durable handoff for future developers and ChatGPT continuation sessions. This file identifies the authoritative source for each behavior, the first files to inspect, and the rules for transferring behavior into the Dual Companion add-on. It is a navigation and architecture guide, not a claim that every upstream function has been audited or that all features are implemented.

**Last source-tree inspection:** 2026-12-29  
**Target branch:** `feature/stay-with-me-dual-companion-b42-23`

## 1. Authoritative source locations

| Source | URL | Role | Runtime dependency? |
|---|---|---|---|
| Stay With Me Original | https://github.com/rdflwr13/stay-with-me | Primary source of the original mod, Companion 1, its systems and assets | Yes. Mod ID `Bridge` is the add-on's only required dependency |
| Stay With Me Original fallback mirror in project repo | https://github.com/NantawatTOMOHA/all/tree/feature/stay-with-me-dual-companion-b42-23/stay | Use if primary Original repository is inaccessible. In this branch, everything under `stay/` except `DualCompanion/` is Original source; `DualCompanion/` is the add-on | No separate dependency; it is a source fallback |
| Viewpoint Stay With Me: Sim Life | https://github.com/NantawatTOMOHA/all/tree/main/StayWithMeViewpointPatch | Design/behavior reference for Sim Life, daily routine, hobbies, lifestyle and animations | **No. Reference-only.** Never add as a required or optional hard runtime dependency |
| Dual Companion add-on | https://github.com/NantawatTOMOHA/all/tree/feature/stay-with-me-dual-companion-b42-23/stay/DualCompanion | Our implementation of Companion 2 and its extensions | The add-on itself; requires only `Bridge` |

If the Original repository cannot be fetched, switch to the fallback path above. Do not conclude the Original source is unavailable until this fallback has been checked.

## 2. Dependency architecture — non-negotiable

1. **Stay With Me Original (`Bridge`)** is the main mod and owns Companion 1 and its existing behavior.
2. **Stay With Me – Dual Companion (`StayWithMeDualCompanion`)** is an add-on. Its `42/mod.info` must retain exactly `require=Bridge`; it owns Companion 2 and extension-only state.
3. **Viewpoint Stay With Me: Sim Life** is a source/design reference only. No imports, `require`, file-path assumptions, or runtime calls that presume it is installed.
4. **Lifestyle: Hobbies** and **Lean & Lie** are optional integrations. Core startup and core Companion 2 operation must work when either is absent or incompatible. Integrations must be isolated, capability-detected adapters based on verified APIs.
5. **Project A-Life, ZombieBuddy, and TDDUP** are compatibility targets, not dependencies. Do not disable their AI, population, work, combat, detection, following, adoption, or lifecycle systems to make this add-on work.

Never edit or overwrite Original files as part of the add-on. Do not port Original singleton handlers in a way that lets Companion 2 mutate Companion 1. Preserve save compatibility and existing Companion 1 ownership.

## 3. Original source map — where to inspect first

Primary repository root contains the mod at `Contents/mods/Bridge/`. In the project fallback mirror the equivalent root is `stay/Bridge/`.

| Concern | First source files/directories | Why |
|---|---|---|
| Mod architecture / AI integration contract | `AI_AGENTS.md` | Upstream's own system guide and intended control boundaries. Read before changing behavior |
| Main client initialization / feature wiring | `common/media/lua/client/BridgeMain.lua`, `BridgePregame.lua` | Main client initialization and integration points |
| Companion identity / body discovery | `common/media/lua/shared/BridgeCompanion.lua`, `BridgeData.lua` | Shared companion identity and data model |
| Actor movement / following / pathing | `client/movement/BridgeMove.lua`, `BridgeRoute.lua`, `BridgeDoors.lua`, `BridgeLadder.lua` | Follow and movement behavior; inspect callers and state transitions together |
| Combat / targeting / weapons | `client/combat/BridgeFight.lua`, `BridgeAim.lua`, `BridgeMelee.lua`, `BridgeGun*.lua`, `BridgeLOSCombat.lua`; `shared/combat/BridgeGunRules.lua` | Combat decisions, target selection, LOS, weapon behavior |
| Work/task scheduler | `client/work/BridgeTask.lua`, `BridgeWorkSelect.lua`, `BridgeChores.lua` | Task queue, work selection, task lifecycle |
| Individual work activities | `client/work/tasks/BridgeTask*.lua` | Task-specific behavior; inspect the matching task file rather than guessing from task names |
| Sit / lay / bed behavior | `client/work/tasks/BridgeTaskSeat.lua`, `client/work/BridgeSleep.lua` | Seat/bed selection, approach and pose behavior; do not copy unsafe placement shortcuts |
| Health / care / hygiene | `client/work/BridgeHeal.lua`, `BridgeBath.lua`, `BridgeShower.lua`, `BridgeWash.lua`; `shared/work/BridgeCare.lua` | Care actions and work selection |
| Inventory / equipment / clothing | `client/inventory/BridgeInventory.lua`, `BridgeEquip.lua`, `BridgeGear.lua`, `BridgeClothing.lua`, `BridgeFetch.lua`; `shared/inventory/*` | Item ownership, equipment, clothing and transfers |
| Appearance / looks | `client/ui/BridgeAppearance.lua`, `BridgeLooks.lua`, `client/social/BridgeOutfit.lua` | Appearance UI and actor outfit operations |
| Inventory / equipment isolation audit | `INVENTORY_EXTRACTION_MAP_B42.23.md` | Exact Original B42.23 inventory/equipment source findings, primary-singleton blockers, safe Companion 2 transaction phases and regression gates | No runtime dependency; audit/design only |
| Social / dialogue / relationships | `client/social/BridgeSocial.lua`, `BridgeChat.lua`, `BridgeSpeech.lua`, `BridgeMeet.lua`, `BridgeMoments.lua`; `shared/social/*` | Social state, dialogue, speech and relationship-adjacent behavior |
| Home / world awareness | `client/world/BridgeHome.lua`, `BridgeBuildingScan.lua`, `BridgeObjectScan.lua`, `BridgeScan.lua`, `BridgeSight.lua`, `BridgeSound.lua` | Home context and environmental discovery |
| Server authority / persistence | `server/BridgeServer.lua`, `server/state/BridgeStateServer.lua`, `server/social/BridgeSocialServer.lua`, `server/work/*` | Server-side state and persistence; check before assuming client-only behavior |
| Compatibility patterns | `client/compat/*`, `shared/compat/*`, especially `BridgeALifeCompat.lua` | Upstream examples of optional integration boundaries |

**Important:** `BridgeMain.lua` and `BridgeTask.lua` are large files. Search for the exact function/constant and trace callers/callees; do not read only the file header or assume similarly named functions are interchangeable. Check both client and server/shared implementations where persistence or multiplayer authority may matter.

**Verified bed/Lay/GetUp source warning (primary repository):** `Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua` (fetched from `rdflwr13/stay-with-me`, blob `69ac6efac70869e70c661d978f65ad25fb83d8b3`) contains the original `BridgeTask.kinds.lay` pipeline. Relevant symbols include `bedPlan`, `bedJoin`, `bedUnjoin`, `lieAt`, `layAnimFor`, `bedApplyDown`, `bedClear`, `beginLayTarget`, and `BridgeTask.kinds.lay.update/leave`. It is useful for understanding bed-part selection, phases, animation names (`LayAwake`, `LayAsleep`, `FloorLayAwake`, `FloorLayAsleep`), and cleanup intent. **Do not port its implementation as-is:** `lieAt` writes X/Y/Z and last coordinates; `bedApplyDown` calls `U.placeAt` and disables collision; `bedClear` repositions and restores collision; the state machine uses shared `BridgeTask.layPlan/phase/layUp/laySleep`, `Bridge.pose`, and `BridgeMove` globals. This violates the add-on's no-teleport/no-collision-disable and actor-isolation constraints. A safe Companion 2 Lay/GetUp must independently prove an IsoZombie-compatible animation transition while retaining normal collision and using its own TaskRuntime/PoseController/WorldCoordinator ownership.

## 4. Viewpoint Sim Life source map — reference only

The designated reference source is `StayWithMeViewpointPatch/42/` in the `main` branch of the project repository.

| Concern | Reference files |
|---|---|
| Sim Life modes / how companions are encountered or recruited | `media/lua/client/StayWithMeLife.lua` |
| Daily home routine / time blocks / activity selection | `media/lua/client/StayWithMeRoutine.lua` |
| Hobbies, relaxation and chill behavior | `media/lua/client/StayWithMeChill.lua` |
| Exercise / working out together | `media/lua/client/StayWithMeWorkout.lua` |
| Extra lifestyle activities | `media/lua/client/StayWithMeExtras.lua` |
| Sim Life / Viewpoint integration glue | `media/lua/client/StayWithMeViewpointPatch.lua`, `StayWithMeCompat.lua` |
| Guidance / player-facing help | `media/lua/client/StayWithMeGuide.lua` |
| Debugging and diagnostics | `media/lua/client/StayWithMeDebugLog.lua` |
| Sandbox settings | `42/media/sandbox-options.txt`, `42/mod.info` |
| Animation definitions | `42/media/AnimSets/zombie/bumped/na_swm*.xml` and matching `common/media/AnimSets/zombie/bumped/` assets |

The source tree inspected on 2026-12-26 contains 32 Lua/translation files under the Viewpoint patch Lua tree. Its `42/mod.info` identifies Mod ID `StayWithMeViewpointPatch`, requires both `Viewpoint` and `Bridge`, and declares `versionMin=42.21`; this confirms it is not a standalone source dependency for the add-on. The most useful behavior files and their actual responsibilities are:

- `StayWithMeLife.lua` (955 lines): encounter/recruitment and relationship entry flows (Normal, Story-find, Surprise), friend-box/bottle actions, dismissal, gender/look hooks, and menu integration. It is not the daily routine executor.
- `StayWithMeChill.lua`: the main at-home autonomous activity system. Owns the `SWMChill` state, home/base location, needs, activity queue, world/object scans, safety checks, sitting/resting/cooking/cleaning/shower/sleep and other action selection/execution. Inspect this before implementing real autonomous home life.
- `StayWithMeRoutine.lua` (81 lines): a schedule overlay. It wraps `SWMChill.rawWeights` with clock-based blocks (wake-up, breakfast, chores, lunch, free time, dinner, evening, bedtime); it does not execute actions itself. Needs and availability still come from Chill.
- `StayWithMeWorkout.lua` (381 lines): a player-linked workout state machine; detects the player's exercise/kit, selects a nearby exercise spot, chooses moves, and advances the companion workout.
- `StayWithMeExtras.lua`: additional small life behaviors such as pet interaction and lifestyle-flavored extras; inspect optional-provider guards before adapting.
- `StayWithMeCompat.lua`: compatibility hooks that connect Sim Life menus/events and existing Stay With Me actions; useful for understanding where optional systems are detected.
- `StayWithMeViewpointPatch.lua`: Viewpoint integration and interaction glue.
- `StayWithMeDebugLog.lua` and `StayWithMeGuide.lua`: diagnostics and player-facing guidance.

**State ownership warning:** these reference scripts are written around Original's singleton `Bridge.body`, `Bridge.store`, `BridgeTask`, and shared `SWMChill` state. They are behavior references, not safe drop-in multi-actor APIs. Extract the desired behavior and reimplement with per-actor state, explicit body parameters, leases, rollback, and generation checks. In particular, do not call `SWMChill` or `SWMWorkout` as if they were Companion-2-safe.

Treat these as behavior/design references. Before implementing a behavior, inspect the full relevant function and its dependencies, animation names, sandbox options, and compatibility guards. Verify B42.23 APIs and actor type compatibility for a humanized IsoZombie.

## 5. Dual Companion add-on source map

Root: `stay/DualCompanion/` on `feature/stay-with-me-dual-companion-b42-23`.

| Concern | Add-on source |
|---|---|
| Main Companion 2 controller, spawn/identity and lifecycle wiring | `42/media/lua/client/DualCompanion.lua` |
| Sim Life actor-local profiles, needs/personality/memory/decision data | `42/media/lua/client/DualCompanionSimLife.lua` |
| Social extensions | `42/media/lua/client/DualCompanionSocial.lua` |
| Actor-owned task queue and execution boundary | `42/media/lua/client/DualCompanionTaskRuntime.lua` |
| World coordination | `42/media/lua/client/DualCompanionWorldCoordinator.lua` |
| Pose state controller | `42/media/lua/client/ZZZ_DualCompanionPoseController.lua` |
| Seat/bed discovery and resolution | `42/media/lua/client/ZZZ_DualCompanionSeatResolver.lua` |
| Dependency and integration roles | `DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md` |
| Normative architecture | `ARCHITECTURE_CONTRACT_B42.23.md` |
| Full behavior specification | `FULL_DUAL_COMPANION_SPEC.md` |
| Implementation status ledger | `IMPLEMENTATION_CHECKLIST_B42.23.md` |

Current design boundary: task runtime is an actor-owned execution boundary, not a direct port of Original's global `BridgeTask`/work handlers. A task must not be marked executable until a specific actor-safe handler is audited and registered. Companion 2 must have independent identity, queues, reservations, pose state, and cleanup. Companion 1's singleton state and handlers remain owned by Original.

## 6. Behavior-to-source research workflow

For every feature or bug:
1. Identify the behavior owner: Original, Viewpoint reference, or Dual Companion add-on.
2. Inspect the corresponding Original source first when the behavior already exists in Original. Inspect Viewpoint files for Sim Life design/behavior references.
3. Trace the full call path: registration/event hook → UI/order → scheduler/controller → task handler → actor/engine API → completion/cancel/failure cleanup → save/load if state persists.
4. Record exact source path, function names, upstream assumptions, and any relevant B42.23 engine API evidence.
5. Design Companion 2 implementation with actor-local state and explicit ownership. Do not call or mutate Companion 1 singleton handlers.
6. Add tests for normal, absent optional mod, malformed API, interruption, actor removal, chunk unload/reload, save/load, and duplicate event registration where relevant.
7. Run static/fixture/CI checks, then report separately what is source-verified, test-verified, and live-game-verified.

Never infer an API from a function name. Check the implementation and callers. For animation work, verify the animation asset and the actor's animation set/state compatibility. For bed/seat work, distinguish object metadata from an actual animation/state transition. Accessors such as `setOnBed` or `setBed` alone do not prove that a character is physically positioned or animated on a bed.

## 7. Safety and non-regression rules

- Do not edit Original source in the add-on PR.
- Do not add Viewpoint, Lifestyle, Lean & Lie, Project A-Life, ZombieBuddy, or TDDUP to `require=`.
- Do not make optional-mod absence fatal; isolate adapters and fail closed.
- Do not mutate `Bridge.body` or route Companion 2 through Companion 1's singleton controller.
- Do not disable collision, directly set actor X/Y/Z to fake task completion, or replace pathfinding with teleportation. Any exceptional catch-up warp must be a separately specified, guarded recovery behavior and must not substitute for normal navigation.
- Preserve save data and Original Companion 1 behavior.
- Do not claim gameplay parity or live-game success from source inspection, Lua fixtures, or CI alone.
- Check the current target build (B42.23) before relying on APIs or third-party mod integrations.

## 8. Source revision tracking

The following Git tree revisions were observed during the 2026-12-26 inspection:
- Viewpoint source tree (`NantawatTOMOHA/all`, `main`): `986da49986282e67c889495edcf3977ceaf297be`.
- Original source tree (`rdflwr13/stay-with-me`, `main`): `6712e500d88755a091247ad1cfead1f038193c8c`.
- Project fallback/add-on branch tree (`NantawatTOMOHA/all`, `feature/stay-with-me-dual-companion-b42-23`): `a6f0b6fe148646580e975be2fe59b752dd1083ee`.

These are inspection snapshots, not permanent pins. Re-fetch current branch trees before a future implementation if upstream sources may have changed. When this guide is updated, record the new inspection date and tree revisions.

### Individually fetched reference blobs (2026-12-26)

Viewpoint Sim Life (NantawatTOMOHA/all, main):
- 42/media/lua/client/StayWithMeLife.lua: 834f0e317aac4fd7655bc92681e18fb2a6ea9248.
- 42/media/lua/client/StayWithMeChill.lua: b441ec2661c1a06100d74b9a8c61d8f7203aeb54.
- 42/media/lua/client/StayWithMeRoutine.lua: 0447247e2c587d5094ddd1c35d96fc3db542089e.
- 42/media/lua/client/StayWithMeWorkout.lua: e416584b2bb8659c3ab4cd4b9f7c2becaec3bd73.
- 42/media/lua/client/StayWithMeExtras.lua: 55b740f62b2970a2834052cf7be381783576fb01.
- 42/media/lua/client/StayWithMeCompat.lua: 05ff98544ccb6e164d0a6772774ddb373b885ef0.
- 42/mod.info: 7ba0848a2cd25a7c013edcd16b066e9fff7f2730 (requires Viewpoint and Bridge; versionMin=42.21).

Stay With Me Original (rdflwr13/stay-with-me, default branch):
- README.md: e353464ace757718c7aef50030cad11f68e9e593.
- Contents/mods/Bridge/AI_AGENTS.md: e173c819fbf4374f2fead26d4107156de085b8d6.
- Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua: 69ac6efac70869e70c661d978f65ad25fb83d8b3.

A blob SHA identifies the exact file content inspected at that moment; it does not guarantee the remote branch will remain at that revision. Re-fetch and compare before using the source for a new implementation.

### Viewpoint Chill action extraction map (verified 2026-12-26)

Exact reference: `StayWithMeViewpointPatch/42/media/lua/client/StayWithMeChill.lua`, blob `b441ec2661c1a06100d74b9a8c61d8f7203aeb54`.

| Viewpoint source symbol | Observed responsibility | Dual Companion adaptation status |
|---|---|---|
| `C.rawWeights` (line 2298) | Base weighted job catalog: cook, couch, rest, gym, gear, tidy, laundry, smoke, sew, teeth, dishes, shower, snack, sleep, fire, mechanic, loo | Design reference; our own 14-activity catalog and nine-block schedule are separate |
| `weights` / `chooseNext` (lines 2277 / 2413) | Applies cooldowns, chore session, recent action and failure windows; weighted selection; tries fallbacks | Not ported; add-on needs its own actor-scoped scheduler |
| `tryJob` (line 2398) | Protects job startup, records temporary failures and emits held dialogue only on successful start | Useful lifecycle design; must be adapted with TaskRuntime action token and exact actor generation |
| `C.start` / `C.stop` (lines 2779 / 2811) | Starts/stops home-life mode and saves home state | Uses Original mode/path/pose state; not callable for Companion 2 |
| `endActivity` / `C.hush` (lines 2582 / 2599) | Central cleanup for routes, pose, sitting, TV, sounds, clothing and interrupted activity | Cleanup inventory reference only; uses primary singleton and bed-exit coordinate writes |
| `A.cook` (line 1599) | Fridge/sink/stove sequence followed by sit-to-eat | No Companion 2 cooking adapter yet |
| `A.sleep` / `C.bedLie` (lines 1321 / 1225) | Bed/seat sleep, awake phase and bed exit | Unsafe to port: `C.bedLie` writes actor X/Y/Z and last coordinates; no IsoZombie-safe Lay/GetUp handler exists |
| `A.shower` (line 1396) | Shower/bath, wash, undress/redress and hygiene reset | No verified Companion 2 wash adapter; source writes actor coordinates for shower/bath entry and exit |
| `A.loo` (line 1635) | Toilet use and bladder reset | No adapter; source writes actor coordinates and invokes primary pose/task state |
| `A.tidy` (line 2062), `A.dishes` (line 1949), `A.laundry` (line 1688) | House cleaning, dishwashing and laundry sequences | No Companion 2 chore handlers yet |
| `A.rest` (line 1961), `A.couch` (line 1132), `A.fun` (line 1111) | Rest, sofa/TV and leisure | No autonomous adapter; some paths reuse bed/sit/pose singleton state |
| `A.gym` (line 998), `SWMWorkout.W.step` (line 248) | Gym equipment and player-mirroring workout state machine | Not callable for Companion 2; Workout uses primary `Bridge.body`, `Bridge.target`, `BridgeTask.sitStandUp`, `Bridge.setPose`, and direct treadmill coordinate setters |
| `A.pet` injected by `StayWithMeExtras.lua` (`petActivity`, line 132) | Finds nearby animals, approaches and plays a petting pose | Optional behavior reference only; helper depends on `SWMChill` and Original pose/path state |

The source uses `A[name]` as a registry of job-start functions and `chooseNext` to pick/try one. The add-on must not call `A.*` directly or import `SWMChill`; create independent actor-scoped task adapters and verify engine postconditions before recording completion. Source line numbers are navigation hints and should be rechecked against the blob SHA before future edits.

### Sim Life behavior ownership verified from source (2026-12-26)

- Viewpoint `StayWithMeRoutine.lua` (blob `0447247e2c587d5094ddd1c35d96fc3db542089e`) defines clock blocks (night, morning, breakfast, chores, lunch, free time, dinner, evening, bedtime) and wraps `SWMChill.rawWeights` to apply time-block weights and availability/need filters. It is a schedule-weight layer, not an independent actor/task executor.
- Viewpoint `StayWithMeChill.lua` (blob `b441ec2661c1a06100d74b9a8c61d8f7203aeb54`, 6,600 lines) owns the large home-activity runtime: world scans, safe spots, furniture/bed/shower/stove/fridge detection, approach/pathing, pose phases, sound/voice, and activity cleanup. Its local `body()` resolves `Bridge.body`; it directly coordinates `BridgeTask`, `BridgeMove`, and `Bridge.setPose`. **Do not call its runtime helpers for Companion 2.** Reimplement only the behavior through actor-scoped TaskRuntime/PoseController adapters.
- Viewpoint `StayWithMeLife.lua` (blob `834f0e317aac4fd7655bc92681e18fb2a6ea9248`) owns recruitment/relationship/story entry and lifecycle hooks, not the daily routine executor. Keep its scope separate from autonomous home activities.
- Viewpoint `StayWithMeCompat.lua` (blob `05ff98544ccb6e164d0a6772774ddb373b885ef0`) patches Original menus, travel/home hooks, and Original helpers; it is a compatibility layer with explicit singleton references, not a Companion 2 adapter.
- Add-on `DualCompanionSimLife.lua` owns persistent per-identity personality, needs, mood, habits, memories, preferences, learned affinity, and candidate scoring. It intentionally does not execute engine actions. `DualCompanionTaskRuntime.lua` and actor-owned task adapters must own actual world actions; do not merge decision scoring into the task executor.
- Current call-site audit: `DualCompanion.lua` calls `SimLife.ensure(2)` during secondary actor updates and `initializeSavedProfiles()` at game start, but no other add-on module calls `chooseActivity()`, `recordActivity()`, `setPreference()`, or `setMood()`. Thus profiles initialize, but routine decisions are not yet scheduled or dispatched. Do not describe the new scorer as autonomous behavior until an actor-owned scheduler calls it and a TaskRuntime adapter verifies real completion.
- Recent Sim Life regression fixes: absent affinity is neutral (50); first completed activity moves 50 to 52; setting/clearing an explicit like/dislike does not create or reset learned affinity; malformed availability/safety/indoor/hour contexts fail closed.
- The decision scorer now also adapts the Viewpoint nine-block clock routine to the add-on's activity catalog and weights current mood by mood intensity. This is a design adaptation, not a copy of Viewpoint's weight tables or runtime calls. Regression tests cover breakfast, chores, evening, bedtime, and bored-mood decisions. Simulated hunger prioritizes cooking/shared meals; low household-order prioritizes cleaning. Hygiene is intentionally not mapped to cleaning because no verified shower/wash task adapter exists yet; do not pretend a cleaning action satisfies hygiene.


### Sim Life scheduler integration — verified source and ownership (2026-12-26)

- Re-fetched the owner-designated Viewpoint sources: [StayWithMeRoutine.lua](https://raw.githubusercontent.com/NantawatTOMOHA/all/main/StayWithMeViewpointPatch/42/media/lua/client/StayWithMeRoutine.lua) and [StayWithMeChill.lua](https://raw.githubusercontent.com/NantawatTOMOHA/all/main/StayWithMeViewpointPatch/42/media/lua/client/StayWithMeChill.lua). Routine supplies time-block weights; Chill owns the actual activity registry, world scans, movement/pose phases and cleanup. Chill's local actor resolver and Original task/pose state are primary-singleton-bound, so neither runtime is called by the add-on.
- Re-fetched Original [BridgeTaskSeat.lua](https://raw.githubusercontent.com/rdflwr13/stay-with-me/main/Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua). Its shared `BridgeTask` state and bed Lay/GetUp path are not reused for Companion 2. The add-on uses its own `ZZZ_DualCompanionSeatResolver.lua` chair handler and `DualCompanionTaskRuntime.lua`.
- New `DualCompanionSimLifeScheduler.lua` binds every update to slot 2's exact persistent ID and generation via `D.Registry`. It owns only its own `context.simLifeScheduler` record and task ID; it dispatches `SeatResolver.enqueueSitSeat` / `SeatResolver.stand`, never `BridgeTask`, `Bridge.body` mutation, Viewpoint Chill, or direct coordinate/collision setters.
- Autonomy is per-profile, opt-in, and defaults false. The current adapter runs only in explicit Stay mode and only when there is no other active/queued task, queued movement, combat target, active traversal or non-neutral actor action. The caller supplies a threat gate based on a bounded scan of at most 256 entries from the loaded cell zombie list; unknown/oversized/JNI-failing scans are unsafe. Any living same-floor zombie within 8 tiles blocks or interrupts rest. The result is cached for at most 250 ms.
- Current limits: actual `getGameTime():getTimeOfDay()` / `getNightsSurvived()` clock is required; rest is eligible during 22:00–06:00 or below 25 energy, with one completed rest per in-game night persisted in the Companion 2 profile. Missing/invalid time fails closed. Chair radius 5; rest duration 90 seconds measured from the handler's verified `sitting` phase (not enqueue/approach); decision cooldown 30 seconds after task settlement. A completed rest is recorded only after TaskRuntime confirms the stand-up rollback transaction and world-lease release. A pending cleanup remains owned across ticks; if TaskRuntime later settles the exact scheduler task as cancelled, the scheduler recognizes that transaction rather than falsely marking it interrupted. Early threat/mode/disable exits are recorded as interrupted. This is a narrow first adapter, not full routine parity.
- `SL.setAutonomy(2, true/false)` is exposed through the Companion 2 radial submenu as Enable/Disable Sim Life autonomy. The setting remains opt-in and defaults false. Only `resting` is dispatched. No bed sleep, shower, cooking, meal, cleaning, hobby, pet, dialogue or other activity is currently autonomous.
- The prior call-site finding that Sim Life had no decision caller is superseded: `DualCompanion.lua` now calls `SL.updateActor` from the secondary actor update, and that scheduler calls `chooseActivity` and dispatches the chair-rest task. Do not generalize this to unsupported activities.


- The in-game clock adapter reads `getGameTime():getTimeOfDay()` and `getNightsSurvived()`; these are B42.23 GameTime methods. Cross-check against the [B42.23 GameTime API](https://projectzomboid.com/modding/zombie/GameTime.html) and vanilla's [SFarmingSystem.lua clock usage](https://github.com/Project-Zomboid-Community-Modding/ProjectZomboid-Vanilla-Lua/blob/main/server/Farming/SFarmingSystem.lua). Do not substitute wall-clock time for game time.

## Sim Life scheduler settlement correction — 2026-12-27

- Latest reviewed add-on scheduler source: `DualCompanionSimLifeScheduler.lua` (post-fix blob SHA `4bfe3d794bf7ba3c3bbc39ec5a8c10c1b3d75125`).
- Latest runtime/version update: `DualCompanion.lua` / `42/mod.info` = `0.6.14`.
- A deferred TaskRuntime stand settlement must snapshot whether the activity is resting and its requested outcome before clearing the scheduler's transient state. Otherwise the completion branch can be lost after cleanup.
- Once-per-night is unconditional after a completed rest: low energy is an eligibility condition only before a rest is completed, not an override to repeat the activity.
- Regression added for context recreation while Energy remains below 25.
- CI failure was reproduced on prior head `f3e6e2a84248fd5de0ec261aa332227489dfdbee` in run `51949624592`; exact failed assertion was deferred rest settlement. The fix is committed on the same PR branch; current CI must be read from its own head.
- No bed handler is registered. Original bed code remains reference-only; no IsoZombie-compatible collision-preserving Lay/GetUp transition has been demonstrated.

## B42.23 bed transition gate and stand-settlement source audit — 2026-12-27

Exact engine evidence from the successful PR runtime job `52065529014`, job `160988143236`, using the pinned `pz42.23/projectzomboid.jar` fixture (`zombie.GitVersion = bda9fe80f6`):

- `IsoGameCharacter.isOnBed()` bytecode only reads the `onBed` boolean field.
- `IsoGameCharacter.setOnBed(boolean)` bytecode only writes the `onBed` boolean field.
- `IsoGameCharacter.getBed()` returns the `bed` field; `setBed(IsoObject)` writes that field. These are state accessors, not a demonstrated Lay/GetUp animation transition.
- The only class found by the runtime scan for `LayAwake`, `LayAsleep`, `FloorLayAwake`, `FloorLayAsleep`, or `OnBedStarted` was `zombie.ai.states.PlayerOnBedState`.
- Its bytecode directly invokes `IsoPlayer.pressedMovement(boolean)` and sets `forceGetUp` / `OnBedStarted` animation variables. Companion 2 is an `IsoZombie`; routing it into this player-only state is not a valid adapter.
- Therefore the existing `findNearestBed` / `reserveNearestBed` / `enqueueApproachBed` code is bed discovery and actor-owned path-to-adjacent-square only. It does not implement lying down or sleeping. No `layBed` / `getUpBed` handler is registered; lifecycle tests now enforce this boundary.
- Do not copy Original `BridgeTaskSeat.lua` bed Lay/GetUp: the upstream path uses primary singleton state and direct placement/collision mutation that this PR explicitly forbids.

Stand-settlement audit:
- `TaskRuntime.finish()` leaves `task.activeJob` and its lease in place when handler rollback or lease release is pending.
- `TaskRuntime.cancel()` returns false for that pending transaction.
- `SeatResolver.stand()` intentionally converts the cleanup-pending case into `true, "chair stand-up started; ... pending"` to mean request accepted. That boolean is not a settled postcondition.
- The Sim Life scheduler now re-resolves the exact actor context and checks active-job removal, `jobStatus == "cancelled"`, and a newer `jobRevision` before recording activity.
- The initial requested outcome is frozen at the first stand request so a later safe scan cannot turn an interrupted rest into a completed rest.

Reference workflow: `.github/workflows/performance-patch-static-checks.yml`, Dual Companion runtime job section that inspects the exact B42.23 fixture and dumps IsoGameCharacter / PlayerOnBedState bytecode. Previous evidence is CI runtime/API inspection only; a live in-game animation test remains required.

## Companion 2 passive-needs clock and ownership contract — 2026-12-27

- The passive-needs clock is `GameTime:getWorldAgeHours()`, not Windows time, `getTimestampMs()`, or Bridge ticks. The official Project Zomboid Java API documents `getWorldAgeHours()` as a double-valued world-age clock and exposes `getTimeOfDay()` / `getNightsSurvived()`: https://www.projectzomboid.com/modding/zombie/GameTime.html
- The PR's pinned B42.23.0 fixture is `pz42.23/projectzomboid.jar` with GitVersion `bda9fe80f6`. The runtime workflow now runs `javap` against `zombie.GameTime` and requires the exact `double getWorldAgeHours();`, `float getTimeOfDay();`, and `int getNightsSurvived();` signatures.
- `DualCompanionSimLife.advanceNeeds(slot, worldAgeHours, resting)` is profile-only and restricted to slot 2. It never changes vanilla moodles, health, inventory, collision, animation, or movement.
- Passive progression is only invoked by `DualCompanionSimLifeScheduler.updateActor` when Companion 2 has explicitly enabled autonomy. It can advance in Follow mode as profile simulation, but it cannot dispatch an activity outside Stay mode and the existing safety/task gates.
- Rates are an initial tunable simulation model, not claims about vanilla survival physiology: awake per world hour `energy -0.8, hunger -1.0, social -0.35, fun -0.5, hygiene -0.25`; verified chair-sitting changes only energy to `+0.5`. Needs remain bounded to 0–100, fractional drift is persisted, and catch-up is capped at 24 world hours per update.
- Legacy profiles receive a current-world-age baseline on the first scheduler advance after opt-in; they are not retroactively drained. A world-age rollback resets the baseline and fractional accumulators. Missing/throwing GameTime APIs skip progression (fail closed).
- Regression coverage includes fractional accumulation, awake decay, chair-rest energy recovery, clock rollback, 24-hour catch-up cap, invalid inputs, slot-1 isolation, and the production scheduler hook. Live in-game tuning and copied-save persistence still require validation.

## Companion 2 autonomous eating — v0.6.17 (2026-12-27)

### Code references inspected

- Original Stay With Me mirror: `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskEat.lua` — upstream food selection, Eat bump animation and refusal rules. Use as a behavior reference only; do not port its singleton queue or inventory-transfer assumptions.
- Original Stay With Me mirror: `stay/Bridge/common/media/lua/client/work/BridgeTask.lua` — defines `EAT_TICKS = 360`, `EAT_ANIM = "Eat"`, and `EAT_SOUND = "Eating"`; the adapter uses the same animation and a six-second world-age duration (360 ticks at 60 ticks/second), without depending on Bridge's global tick/fast-forward helper.
- Original Stay With Me mirror: `stay/Bridge/common/media/lua/client/work/BridgeTask.lua` — `eatRefusal`, `eatCooldownLeft`, and `applyEat`. `applyEat` manually removes an item and may call `BridgeCare.consume`; the Dual Companion adapter intentionally does not reuse that path.
- Original Stay With Me mirror: `stay/Bridge/common/media/lua/client/social/BridgeSocial.lua` — `itemRotten` and `isRawMeat` are used as pure validation helpers; the adapter requires them to be present and fail-closed.
- Original Stay With Me v0.7 changelog: eating is explicitly described as cosmetic, and a bug fix prevents eating from consuming plates/pans; this informs the current profile-only hunger model and conservative rejection of `replaceOnUse` foods: https://github.com/rdflwr13/stay-with-me/blob/main/Contents/mods/Bridge/common/ChangeLog.txt.
- Add-on implementation: `stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionEatAdapter.lua` — exact Companion 2 inventory scan, item identity, safe-food filtering, animation ownership, one-shot Eat commit and cancellation.
- Add-on integration: `DualCompanionSimLifeScheduler.lua` dispatches eating only in opt-in Stay mode when hunger is below 45 and the actor is otherwise safe/idle; `DualCompanionSimLife.lua` records `eating` and +12 profile hunger only after the TaskRuntime completion revision settles.
- Tests: `tests/lua/test_dual_companion_lifecycle.lua` covers safe-food selection, slot-1 exclusion, exact-item revalidation, cancellation, missing-item failure, one-shot consumption, and scheduler completion settlement.
- Runtime gate: `.github/workflows/performance-patch-static-checks.yml` uses the pinned `pz42.23/projectzomboid.jar` to inspect `IsoZombie extends IsoGameCharacter`, bump-type and `setVariable` methods, `getInventory`, `ItemContainer.getItems/Remove`, and `InventoryItem`/`Food` identity, stack, replacement, drainable and safety methods.

### Engine/source references

- `IsoZombie` is a direct subclass of `IsoGameCharacter`, so it inherits the actor inventory and bump-animation APIs: https://www.projectzomboid.com/modding/zombie/characters/IsoGameCharacter.html
- `ItemContainer.Remove(InventoryItem)` and `getItems()` are documented APIs: https://www.projectzomboid.com/modding/zombie/inventory/ItemContainer.html
- Food-specific rotten/frozen methods: https://www.projectzomboid.com/modding/zombie/inventory/types/Food.html
- Inventory item identity and container methods: https://www.projectzomboid.com/modding/zombie/inventory/InventoryItem.html
- Container item-list API: https://www.projectzomboid.com/modding/zombie/inventory/ItemContainer.html

### Ownership and failure contract

- The adapter scans only Companion 2's direct `getInventory():getItems()` list, capped at 512 entries. It does not recurse into bags, ground containers, player inventory, Companion 1, or any other actor.
- Persistent handler state stores only primitive item ID/full type, never a Java object reference. Each phase re-resolves the exact item and verifies `item:getContainer() == body:getInventory()`. `getRequireInHandOrInventory()` is treated as its B42.23 ArrayList contract and must have size 0; `getCount()` must equal 1, `IsDrainable()` must be false, and `getCurrentUses()` must be at most 1.
- Rotten, raw meat, burnt, frozen, multi-count stacks, drainable/multi-use foods, replacement-on-use foods, hand-required foods, missing, moved, ambiguous, or unreadable items are rejected. If the safety API is unavailable, eating is unavailable rather than permissive.
- The exact actor inventory `ItemContainer:Remove(item)` is the only consume path. The adapter does not call `IsoGameCharacter.Eat` (which would alter vanilla Stats), `BridgeTask.applyEat`, `BridgeCare.consume`, or a primary singleton. Foods with `replaceOnUse` or `getRequireInHandOrInventory` are rejected until their replacement transaction is implemented.
- The `Eat` bump animation is actor-owned and cancellable before commit. The handler reuses `D.SimLifeSafety.threatSafe` before start and on each update, persisting its 250ms cache in primitive handler state so a threat can interrupt before item removal. `commitAttempted` is persisted before the irreversible container removal.
- Profile hunger/activity recovery is not awarded when the task is queued or merely animated; the scheduler requires a newer TaskRuntime `completed` revision with no active job.
- This is not cooking, shared meal, food preparation, item transfer, nested-container search, multiplayer, or live gameplay parity. Validate actual animation, consumption, save/reload and full-mod-stack behavior in a copied B42.23 save.



## Eat animation ownership — 2026-12-28 follow-up

The actor-owned adapter is `stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionEatAdapter.lua`; its upstream behavior reference is `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskEat.lua` (B42.23 Original source in this repository fallback mirror).

The add-on intentionally does not call the Original singleton. Its cancellation contract is:

- If the current bump type is still `Eat`, clear only that owned bump type and restore the completion latch.
- If another controller has replaced it with a different bump type (for example, `ClimbFence`), preserve both the foreign bump type and its current `BumpAnimFinished` value. Do not reset a latch owned by another controller.
- The regression for this handoff is in `tests/lua/test_dual_companion_lifecycle.lua`; it verifies that cancelling Eat after a foreign animation takeover preserves the foreign animation/latch and leaves the food untouched.

This is a narrow rollback ownership fix, not proof of actual engine animation arbitration. Live B42.23 copied-save verification remains required.
 

## 2026-12-28 — Eat foreign-animation regression isolation and cooking source audit

The CI failure on head `4fdda5008c8b1c70d616ae6a46ff74be96a99819` was traced to the lifecycle test fixture, not to a reason to weaken the adapter's animation guard. After the foreign-animation test correctly preserved `ClimbFence` and `BumpAnimFinished=false`, the same mock actor was immediately reused for a new Eat enqueue. `validActorBody(..., true)` correctly rejected that enqueue because the actor was still in a non-idle bump state.

The regression now explicitly verifies that Eat enqueue is rejected while a foreign bump animation remains active and that no task is added to the queue. It then restores the mock actor to idle through the actor API before starting the independent threat-interruption test. This is test-fixture isolation only; production behavior is not relaxed.

Cooking reference audit:
- Enumerated the complete `stay/Bridge/common/media/lua/client/work/tasks/` fallback directory at branch `feature/stay-with-me-dual-companion-b42-23`.
- The directory contains `BridgeTaskEat.lua` and `BridgeTaskSeat.lua`, but no `BridgeTaskCook.lua`, `BridgeTaskMeal.lua`, or cooking task implementation.
- Enumerated the primary Original repository tree at `rdflwr13/stay-with-me` main; it likewise contains `BridgeTaskEat.lua` and `BridgeTaskSeat.lua` but no cooking task source.
- Therefore do not invent a `BridgeTaskCook` contract or copy a nonexistent adapter. Cooking/Shared Meal remains blocked pending an actual Viewpoint/vanilla B42.23 cooking execution reference and a separately audited inventory transaction design.

Relevant exact references:
- Original fallback Eat: `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskEat.lua`, blob `6bfa91fd1e22ac7be3c71a24e8b216ee518203ed`.
- Add-on Eat adapter: `stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionEatAdapter.lua`, blob `407f36a9990a197e892f56f6887afbf1b75fbd63`.
- Lifecycle regression: `tests/lua/test_dual_companion_lifecycle.lua`, updated blob `23a3eb850c4fc050752823b0817260e261d49b55`.


## Eat consumption contract — exact Original helper audit (2026-12-28)

The primary Original source audit was extended beyond `BridgeTaskEat.lua` into `BridgeTask.lua` and `BridgeCare.lua`:

- `rdflwr13/stay-with-me`: `Contents/mods/Bridge/common/media/lua/client/work/BridgeTask.lua`, blob `d077967e9f5367ab34860bb4db394caca26c8c38`.
- `rdflwr13/stay-with-me`: `Contents/mods/Bridge/common/media/lua/shared/work/BridgeCare.lua`, blob `9c5a4f2412ff942b7a20901a4b88606c02f8a4a9`.
- `BridgeTask.applyEat` removes the item from its container; if direct removal fails it falls back to `BridgeCare.consume`, and it creates a `replaceOnUse` replacement item when configured.
- `BridgeCare.consume` handles fluid amount reduction and drainable `Use/UseAndSync`, or removes an item from its container. These helpers do not provide a separate IsoZombie nutrition-stat update.
- The Add-on intentionally supports only a narrow safe subset: one non-drainable, single-count food item directly in Companion 2's own inventory, with no `replaceOnUse` or hand-required dependencies. It removes only that exact identity.
- Sim Life hunger recovery is profile-only: `recordActivity("eating", "completed")` applies the configured +12 hunger delta only after TaskRuntime confirms exact item removal, task settlement, and lease cleanup. The lifecycle test asserts the profile hunger moves from 20 to 32 only after settlement and that the vanilla `body.Eat()` method is never called.

Do not describe this as changing vanilla player nutrition or invoke Original `BridgeTask.applyEat` against Companion 1's singleton. Drainable/fluid/replacement foods remain deliberately unsupported until their exact transaction and rollback semantics are implemented for the secondary actor.


## Eat animation ownership after foreign animation completion — 2026-12-28

The adapter now persists `job.state.animationStarted` only after `setBumpType("Eat")` is read back and verified. Cleanup behavior is deliberately asymmetric:

- Current bump type is `Eat`: clear the owned bump, verify it cleared, then restore the completion latch.
- Current bump type is a different non-empty animation: leave both bump and latch untouched.
- Current bump type is empty after `animationStarted=true`: do not infer that ownership returned to Eat; a foreign controller may have completed between ticks, so preserve the latch.
- Start failed before an Eat bump was ever verified: the adapter may restore the false latch it set during its own failed start, provided no foreign bump is currently present.

The lifecycle regression covers both an active foreign `ClimbFence` and the harder case where the foreign bump has already cleared but its completion latch remains false. It also verifies that enqueue is rejected while the foreign bump is still active and that the mock actor is explicitly returned to idle before the next independent scenario.

Updated blobs: Eat adapter `8fe86b811ec72dbef18ce6a61074d03970c85af9`; lifecycle test `e6648062ab6141c1c02493867dae405655e9e222`. Re-run current-head CI before marking this hardening complete.

## 2026-12-28 — BrushTeeth / WashSink actor-ownership audit

### Exact Original source references

- Primary Original repository: `rdflwr13/stay-with-me`, `Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskBrushTeeth.lua`, blob SHA `8a3bc5aa754578c70d0198a8636aa6f996eca636`. The checked-in fallback mirror `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskBrushTeeth.lua` is byte-identical (same blob SHA).
- Primary Original repository: `Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskWashSink.lua`, blob SHA `1748e8e59653d393ba58c4a8648306beb5c934aa`; fallback mirror is byte-identical.
- Primary Original repository: `Contents/mods/Bridge/common/media/lua/client/work/BridgeWash.lua`, blob SHA `d0eb53d757ca038a8387aef965d0d2b074e332b2`; fallback mirror is byte-identical.
- Primary Original repository: `Contents/mods/Bridge/common/media/lua/client/work/BridgeTask.lua`, blob SHA `d077967e9f5367ab34860bb4db394caca26c8c38`.

### Findings that block a safe direct port

- `BridgeTaskBrushTeeth.update(body)` does receive a body parameter, but it also reads/writes singleton task fields (`BridgeTask.brushSink/brushSpot/brushPhase/brushSince/brushTicks/brushSoundId`), calls singleton `BridgeTask.walkTo`, clears global `Bridge.target`, and routes completion through `BridgeTask.finish()`. These are not safe for a second concurrent actor.
- `BridgeTask.brushItem(body)` searches recursively with `getFirstTypeRecurse`; the task then calls `holdFillItem(body, brush)`. That helper calls `BridgeWeapon.putAway(body)`, changes both hand slots, may create/use a shared fill prop, calls `BridgeInventory.redress(body)`, and has hand-restoration state elsewhere on the singleton `BridgeTask`. The Add-on must not call this helper or borrow its mutable saved-hand fields.
- `BridgeTask.setBrushCooldown(rec, hours)` defaults to `Bridge.store` and may send a `Bridge` client command. A secondary adapter must persist cooldown in its own Companion 2 profile and must not call the default form.
- `BridgeWash.findBrushWater(body)` delegates to `BridgeWash.waterList(body, ...)` and `spotNear(body, object)`. It is a promising actor-parameterized discovery reference, but its scan budget, world-object validation, and path/target behavior still need separate audit before being called from an Add-on adapter.
- Original brushing checks `BridgeWash.waterUnits(sink)`, runs the `BrushTeeth` bump animation, and sets a 12-hour cooldown. It does not prove that the sink water is consumed by brushing. Do not invent a water-consumption side effect.
- `BridgeTaskWashSink.update(body)` has the same singleton task/queue/phase dependencies and additionally invokes `beginCleanHands`, `clearPoseHands`, `BridgeWash.clean(body, sink, scope)`, `Bridge.saveOutfit()`, and singleton dialogue/emote paths. `BridgeWash.clean` modifies body human-visual blood/dirt state and sink fluid; its exact per-pass water transaction, client/server behavior, and rollback semantics must be audited before implementing hygiene.

### Add-on decision

No BrushTeeth or WashSink handler is registered in Dual Companion. Do not mark hygiene as satisfied by cleaning, and do not register a cosmetic brush task that cannot safely reserve a sink, walk, own/restore the actor's hands, arbitrate the bump animation, and persist a per-companion cooldown. The next implementation step is a standalone actor-owned brush adapter using the shared TaskRuntime and WorldCoordinator, with exact sink identity/lease, bounded source scan, saved-hand snapshot/restore on the same body, animation ownership tracking like the Eat adapter, threat interruption, and TaskRuntime settlement tests. Wash/hygiene remains a separate later transaction because it mutates body visual state and sink water.


## 2026-12-28 — exact sink-discovery and actor-routing audit (follow-up)

Primary source: `rdflwr13/stay-with-me` / fallback mirror `stay/Bridge/common/media/lua/client/work/BridgeWash.lua`, blob SHA `d0eb53d757ca038a8387aef965d0d2b074e332b2`.

Exact source locations (line numbers refer to that blob):

- `BridgeWash.waterList`: line 410. Its default radius comes from `RADIUS = 15` at line 22. With no rectangle override, its nested coordinate loops visit up to 31 × 31 = 961 grid squares before accounting for the number of objects on each square. The object-list loop has no explicit per-square or aggregate candidate cap. A surrounding `pcall` prevents propagation but does not impose a work budget or report partial/overflow status. This helper is not a bounded scanner suitable for an autonomous per-tick secondary task.
- The water-list cache is four module-level singleton variables (`waterListBody`, `waterListKey`, `waterListTick`, `waterListOut`; immediately before line 410). It caches only one body/key result globally, uses `Bridge.tick`, and is shared by all callers. It is not a per-actor cache and cannot be treated as an independent Companion 2 scan state.
- `spotNear(body, sink)`: line 820. Lines 827–830 can replace the supplied body with `BridgeData.owner()` whenever `BridgeMove.keepFar()` is true. Line 834 then passes that substituted actor to `AdjacentFreeTileFinder.Find`. Therefore `findBrushWater(body)` at line 842 is not guaranteed to return a stand square selected for the supplied Companion 2 body. Do not call it as the secondary's path target resolver.
- `BridgeTaskBrushTeeth.update(body)`: Original task file line 20; calls `holdFillItem(body, brush)` at line 103 and global `BridgeTask.setBrushCooldown()` at line 154. The adapter must not reuse those singleton side effects.
- `BridgeWash.clean` sends its client water command through `BridgeData.owner()` (BridgeWash line 965), another reason not to reuse it for Companion 2 without an explicit actor-aware protocol.

### Decision

The previous source audit is strengthened: the Original sink discovery pair is not merely singleton-cache-based; it also has an unbounded default scan and a primary-owner stand-position fallback. Neither `BridgeWash.waterList` nor `BridgeWash.findBrushWater` will be called by the Companion 2 autonomous adapter. A safe replacement must own a bounded grid/object scan, reject overflow rather than return a partial best candidate, use the exact secondary body in the adjacent-position API, validate the returned square and sink again at arrival, and reserve the exact sink with WorldCoordinator before pathing. Do not use a generated proxy/natural-water square as a sink because Original BrushTeeth requires a real water object and its current flow does not define a water-drain transaction.

No runtime code was changed in this audit. It is a source-derived safety gate, not a completed BrushTeeth implementation.


### Additional exact BrushTeeth helper locations

- Original `BridgeTask.brushItem(body)`: `stay/Bridge/common/media/lua/client/work/BridgeTask.lua` lines 5699–5712; calls `body:getInventory():getFirstTypeRecurse(full)` for the three toothbrush full types. The helper itself has no explicit scan cap, so the add-on does not call it; it uses its own bounded actor-owned traversal.
- Original cooldown: `BridgeTask.brushCooldownLeft(rec)` lines 5737 onward and `setBrushCooldown(rec, hours)` at line 5748. The setter defaults to `Bridge.store`, writes `rec.brushUntil`, and in MP sends a state command to `BridgeData.owner()`. Companion 2 must use its own profile field and must not call this setter.
- Original `holdFillItem(body, item)`: `BridgeTask.lua` lines 2515–2532; calls `BridgeWeapon.putAway(body)`, assigns primary/secondary hand items, and calls `BridgeInventory.redress(body)`. It is not an animation-only helper. Original exports it as `BridgeTask.holdFillItem` at line 6629. Do not call it from the add-on.
- Original BrushTeeth invokes `holdFillItem` at `BridgeTaskBrushTeeth.lua` line 103 and calls `BridgeTask.setBrushCooldown()` at line 154. The latter omits `rec`, so it necessarily takes the primary store default in this single-player path.


## 2026-12-28 — bounded Companion 2 sink discovery slice

Primary Original source references (B42.23 package under `stay/Bridge/common`):
- `work/BridgeWash.lua`, blob SHA `d0eb53d757ca038a8387aef965d0d2b074e332b2`: `isWaterObject` / `waterUnits` / `waterSquare` / `waterProxy` around lines 260–330; `waterRank` around lines 360–400; `waterList` around lines 410–520; `spotNear` / `findBrushWater` around lines 820–850; client water command in `clean` around line 965.
- `work/tasks/BridgeTaskBrushTeeth.lua`, blob SHA `8a3bc5aa754578c70d0198a8636aa6f996eca636`: source task lifecycle; water/brush preflight and approach around lines 60–105; hand mutation around line 103; completion/cooldown around lines 145–155.
- `work/BridgeTask.lua`, blob SHA `d077967e9f5367ab34860bb4db394caca26c8c38`: Original recursive brush inventory helper, hand mutation helper, and singleton cooldown; do not call from Companion 2.

New add-on source:
- `ZZZ_DualCompanionSinkDiscovery.lua`, current blob SHA `26dfedacf5d8747553d83e296f9819d6004cdf1e`: bounded square/object/candidate enumeration, Companion 2 position anchor, exact square/object-index target key, only Original water rank 3 sink class, positive fluid amount and readable untainted water; no discovery-result cache or natural-water proxy. A separate bounded active-lease identity map pins the selected live Java object wrapper using a unique per-task token; stale release cannot clear a newer task's binding.
- `tests/lua/test_dual_companion_sink_discovery.lua`, blob SHA `0c5acfa3d03e71289a0a26f5b431fb6c8eb6ba4c`: deterministic mocked tests for exact sink identity, radius accounting, tainted/empty/well/proxy exclusion, JNI enumeration failure, per-square overflow and invalid radius.
- `.github/workflows/performance-patch-static-checks.yml`, blob SHA `19456bde94cf0ca1ec8aaaeede459396ca07d8c1`: sparse-checkout, Lua parse and execution gates for the new discovery slice.

Important boundary: the module now resolves an adjacent square by calling `AdjacentFreeTileFinder.Find(sinkSquare, exactCompanion2Body)` directly, then verifies same-floor adjacency and rechecks exact sink identity. It does not path, acquire/renew a lease, start BrushTeeth animation, mutate hands, consume water, or set cooldown. Do not register it as a task handler until those remaining contracts and failure paths are implemented.


## 2026-12-28 — Companion 2 Brush Teeth adapter and Sim Life integration

### Authoritative Original references (primary B42.23 source)
- Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskBrushTeeth.lua — blob SHA 8a3bc5aa754578c70d0198a8636aa6f996eca636. This defines BridgeTask.kinds.brushTeeth, its preflight, approach, BrushTeeth bump animation, and completion. The task uses holdFillItem(body, brush) and then BridgeTask.setBrushCooldown().
- Contents/mods/Bridge/common/media/lua/client/work/BridgeTask.lua — blob SHA d077967e9f5367ab34860bb4db394caca26c8c38. Relevant exact source: `U.ffMult()` / `BridgeTask.ffMult` lines 23–30; Brush constants/items lines 263–274; holdFillItem lines 2515–2532; recursive brushItem lines 5699–5712; singleton cooldown lines 5735–5762.
- Contents/mods/Bridge/common/media/lua/client/world/BridgeSound.lua — blob SHA `869a9d07cd810e8b6a59cdfcc72eac4e2f648139`. `BridgeSound.sfx(body, sound)` calls `body:getEmitter():playSound(sound)` and returns the emitter sound handle; Original BrushTeeth stops that handle through the same body's emitter. The add-on uses this verified actor-bound engine pattern directly and never uses a Bridge singleton sound handle.
- Contents/mods/Bridge/common/media/AnimSets/zombie/bumped/na_brushteeth.xml — blob SHA `a879f85c2d46e78875726e903bc866b2aadd639a`; confirms the `BrushTeeth` bump condition selects the `Bob_BrushTeeth` looped animation when `NotAloneBody=true`.
- Contents/mods/Bridge/common/media/lua/client/work/BridgeWash.lua — blob SHA d0eb53d757ca038a8387aef965d0d2b074e332b2. Relevant source: waterUnits lines 312–321; feeding-trough exclusion lines 367–372; waterRank lines 374–400; unbounded/global-cache waterList starts at line 410; unsafe spotNear/findBrushWater lines 820–850; Original clean water command uses BridgeData.owner() around line 965.

### Current add-on implementation references
- 42/media/lua/client/DualCompanion.lua — blob SHA ae99e7e2306781af7ebe90b09b72cfc20ee39d38. Shared secondary PathFindBehavior2 approach/stop now requires a per-task owner token, rejects takeover of an active route by a different token, and treats stale-token or unscoped stop requests as no-ops; Movement.cleaned clears the token only after verified engine path cleanup.
- 42/media/lua/client/ZZZ_DualCompanionSinkDiscovery.lua — blob SHA 26dfedacf5d8747553d83e296f9819d6004cdf1e. Bounded radius 1–8 discovery; 289-square / 128-objects-per-square / 4096-total-objects / 32-candidate caps; fail-closed on unreadable quality/enumeration/overflow; rejects feeding troughs, wells, empty/tainted/proxy sources; exact object-index target key; resolveExact re-resolves from primitive identity; resolveAdjacent passes the exact Companion 2 body to AdjacentFreeTileFinder.Find.
- 42/media/lua/client/ZZZ_DualCompanionZZBrushAdapter.lua — blob SHA b4b7a5ddbce0cac1a2cce82587fce9892ecbedde. Registers brushTeeth with TaskRuntime; reads Original's enable flag but does not mutate Original task state; scans Companion 2's direct inventory for the three upstream toothbrush types; uses exact sink identity and exact current-square/adjacent stand validation; passes the per-task binding token into the shared secondary path owner API; retains cleanup ownership across deferred path-update and re-request aborts; verifies threat safety; snapshots primitive hand identities, equips only Companion 2's brush, tracks BrushTeeth ownership, and restores hands only if the brush remains the current owned hand item. Cancellation is retryable through TaskRuntime and token-scoped path/sound cleanup. It never calls BridgeTask task helpers, BridgeWash.clean, BridgeData.owner(), or the Original cooldown setter.
- 42/media/lua/client/DualCompanionSimLife.lua — blob SHA 2c03244c165b68e1a40045c4ecbcd0edcb059a32. Adds bounded profile-local cooldown map (16 keys), brushing_teeth activity with +12 hygiene, and a 32-entry persisted idempotency-receipt map so the same task token cannot apply activity/hygiene twice after a retry or re-entry.
- 42/media/lua/client/DualCompanionSimLifeScheduler.lua — blob SHA 1e34942960db3ab0b111db818ffbc176d3e93011. When opt-in autonomy is enabled, mode is Stay, threat gate is clear, and hygiene is below 45, it asks the Brush adapter to queue the task. It retains task ID/revision, suppresses duplicates, and routes mode/threat interruption through TaskRuntime cancellation. It does not apply a second hygiene benefit after adapter completion.
- Regression files: tests/lua/test_dual_companion_sink_discovery.lua (bdcbb9739e27b4e93f9f222c310cbd668c361998), tests/lua/test_dual_companion_brush_adapter.lua (e90b7eaaa5a179e885e5b465403e7261bfdcaf9c), tests/lua/test_dual_companion_lifecycle.lua (312561d2994583ea8d6d34b61f5ded41524b1c0e), tests/lua/test_dual_companion_sim_life_cooldowns.lua (656c71363e6725bb318d58a888f3f746b26112c0), and tests/lua/test_dual_companion_sim_life_scheduler_brush.lua (b811b2dfdf97d3e3be5c338480e9283473395a4b).
- CI workflow .github/workflows/performance-patch-static-checks.yml — blob SHA 849540ea242c7693a52c181fc53875b500cb6426. Includes syntax/runtime gates, new Brush tests, and exact B42.23 API-name checks for hand setters/model refresh/facing.


- `ZZZ_DualCompanionZZBrushAdapter.lua` now uses a bounded recursive inventory walker rather than the Original unbounded `getFirstTypeRecurse` helper. The traversal is capped at 512 total items, 64 containers and depth 4; each nested container is checked with `instanceof(item, "InventoryContainer")`, `item:getInventory()`, and `getOutermostContainer() == Companion2:getInventory()`. Current adapter blob SHA: `7bd2c6bbbcc4da47457090eba3bc3770cca3c695`.
- `tests/lua/test_dual_companion_brush_adapter.lua` adds nested-bag lookup, wrong outermost-owner rejection, throwing nested getter, cycle rejection, total-item overflow, nested task validation, hand equip, and cancellation rollback. Current test blob SHA: `69981d45d776f4428f269eef776f42fb4ef81b75`.
- `.github/workflows/performance-patch-static-checks.yml` inspects the exact B42.23 runtime signatures for `ItemContainer.getItems()`, `ItemContainer.getOutermostContainer()`, `ItemContainer.getFirstTypeRecurse(String)`, and `InventoryContainer.getInventory()`. The API gate passed in Push run `52327818847` and PR run `52327827617` at commit `a472ff20aa7e2421cf069b7eb30fde31d74d558d`.


- `test_dual_companion_lifecycle.lua` now explicitly asserts that Seat approach, Bed cancellation, chair Sit approach, and chair exit-path requests carry the exact `TaskRuntime` job ID as the secondary path ownership token. This guards against unscoped or stale path cleanup in every SeatResolver lifecycle branch.

### Exact behavior boundaries and remaining parity
- Original source does not consume sink water or the toothbrush during BrushTeeth completion. The adapter preserves that behavior; it only commits the 12-hour profile-local cooldown and Sim Life hygiene benefit after successful animation and hand cleanup.
- The adapter now performs a bounded depth-first traversal of Companion 2's inventory tree: 512 total items across all containers, 64 containers, and maximum nesting depth 4. Each item must report the exact enumerated container; nested containers must resolve through `InventoryContainer.getInventory()` and prove `getOutermostContainer()` is the actor's root inventory. Cycles, unreadable JNI calls, foreign ownership, depth overflow, container overflow, and total-item overflow fail closed. The adapter does not call Original `BridgeTask.brushItem` or its unbounded recursive helper.
- Original BrushTeeth timing/audio semantics are now adapted from the audited source: each job samples `BRUSH_TICKS_MIN/MAX` (600–960), computes elapsed ticks as `(Bridge.time - startedAtTick) * getGameTime():getTrueMultiplier()` with the same [1,10] clamp as Original `BridgeTask.ffMult()`, and schedules `NA_BrushTeeth1`–`4` from the zero-based `BRUSH_SOUND_EVERY` timer before checking completion, matching Original's final-interval sound ordering. Sound handles are actor-emitter-local primitive values and stop failure retains cleanup ownership for retry. The completion path has explicit `brushing` → `restoring` → `committing` phases; failed profile commits are retried independently with a bounded attempt budget, and cooldown expiry is frozen before its first commit attempt.
- The sink finder is called at enqueue/validation/arrival, not every frame. Each active tick re-resolves the exact sink object and checks its water state; shared pathing owns intermediate obstacle changes.
- The selected Java object wrapper is pinned in a bounded module-local active-lease identity map (16 entries, 180-second TTL), separate from discovery caching and never serialized into TaskRuntime state. resolveExact rejects replacement objects even if square coordinates and object index are reused. Binding is released on validation failure, enqueue failure, completion, or successful active cancellation; queued cancellation falls back to the bounded TTL.
- A second bind for the same target is rejected while an active object binding exists, so a duplicate enqueue cannot overwrite or release the first task's Java object reference.
- Every binding also carries a unique per-task token. resolveExact requires the token, and release with a stale token is an idempotent no-op that cannot clear a newer task's binding after TTL expiry.
- The active task renews the object identity by re-resolving the exact sink each lifecycle tick; the binding itself remains bounded by a 180-second TTL and the TaskRuntime job timeout.
- The exact committed B42.23 fixture `pz42.23/projectzomboid.jar` is gated for `ItemContainer.getItems()`, `getOutermostContainer()`, `getFirstTypeRecurse(String)`, and `InventoryContainer.getInventory()` in the runtime workflow. The nested-inventory regression covers successful nested lookup, exact outermost-owner rejection, aggregate 512-item cap, Companion 2 hand equip, and cancellation rollback. Mocked regressions and Java signature inspection are not a copied-save gameplay test; actual in-game bag/hand behavior and the full mod-stack integration remain release gates.


## 8. Inventory / transfer extraction references — 2026-12-29

- [Inventory extraction map](INVENTORY_EXTRACTION_MAP_B42.23.md): exact B42.23 primary-bound inventory helpers, read-only Companion 2 snapshot foundation, and remaining actor-scoped transaction requirements.
- B42.23 Original transfer queue: `stay/Bridge/common/media/lua/client/core/BridgeQueue.lua` (blob `d7a39c5be5aa5dd286807acc90d6f62869b0cad7`). Its queue admission and tick lifecycle are coupled to `BridgeData.owner()` and `Bridge.body`; it must not be reused as Companion 2's queue.
- B42.23 Original loot transfer: `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskLootArea.lua` (blob `fecd8fcf62f125963a6b05ba8647527e58290781`). `BridgeTask.lootTake` constructs the transfer action for the player owner and dispatches through singleton `BridgeQueue`.
- B42.23 Original inventory ownership/capacity: `stay/Bridge/common/media/lua/client/inventory/BridgeInventory.lua` (blob `72835b1c7205639cd44c9a2609d1523484b4bcb9`). `isHers`, `roomVerdict`, and `overflowDest` are primary-body-bound; Companion 2 requires explicit actor-owned equivalents.
