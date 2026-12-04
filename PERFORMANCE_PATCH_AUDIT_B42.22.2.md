# Project Zomboid B42.22.2 performance patch audit

Date: 2026-12-02
Target runtime: Project Zomboid B42.22.2, revision 3d39148846, single-player save
Scope: source-level audit of the supplied stutter totals and the current repository sources.
Safety: no save files, Workshop installs, or `main` files are changed by this branch.

## Evidence from `sutter_log/log_00/totals_latest.txt`

The captured session reports 152,408 frames and 1,592 stutters above 40 ms.

| Mod | Lua time | Calls | Reported worst |
|---|---:|---:|---:|
| KnoxInventoryBeta | 61,675.8 ms | 593,672 | 41,357.9 ms |
| ALifeChatPlus | 57,015.8 ms | 685,821 | 421.8 ms |
| ProjectALifeNPCs | 52,072.8 ms | 1,163,891 | 3,215.3 ms |
| ProjectRPGExpanded | 31,733.4 ms | 128,664 | 348.5 ms |

Highest attributed functions:

- KnoxInventoryBeta `client/Knox/KnoxMenuScene.lua:2013`: 47,140.6 ms over 15,972 calls. In the current checked-in source, line 2013 is `knoxMenuUiSkip(true)` in `M:prerender`; `self.frame` follows immediately. This must be split into sub-operation timings before changing the UI lifecycle because `M:render` restores the skip state.
- ALifeChatPlus `client/ALifeNPCOverhaul/ALifeFx.lua:191`: 39,517.9 ms over 5,325 calls. The current ALifeFx source has its own per-painter profiler (`K.runPainters`, 10-second summaries); use its painter breakdown before removing or throttling UI effects. Do not treat the historical line number as a stable current function identity.
- ProjectALifeNPCs `server/ProjectALife/Core/ALifeServerBootstrap.lua:53`: 18,143.9 ms over 5,373 calls; current source registers `Runtime.tick` on `OnTick`. A separate 3,215.3 ms single call at line 28 is startup / `Runtime.safeStart`, not proof of a recurring per-frame cost.
- ProjectALifeNPCs `shared/ProjectALife/Core/ALifeHandlers.lua:283`: 11,131.4 ms over 144,169 calls. Current code is the one-argument event runner; it iterates registered handlers and can invoke the timed path when sampling is enabled.
- ProjectALifeNPCs `server/ProjectALife/Senses/ALifeInvestigation.lua:94`: 8,873.1 ms over 207,594 calls. Current line 94 is the early validation in `Investigation.onWorldSound`; inspect caller frequency and source-less noise de-duplication before changing hearing behavior.

Important interpretation: these are cumulative Lua profiler totals for a captured session, not CPU percentages. The very large Knox worst-call figure should be correlated with the matching frame log before attributing it to a reproducible 41-second UI operation.

## Confirmed source defects / compatibility blockers

### SmartZOptimizer

- The Lua options expose `ActiveChaseLOD` and call `javaRef.setActiveChaseLOD(...)`.
- The checked-in Java source did not define that method. The call was inside the same `pcall` as core options, so a missing method could abort application of particle LOD, master enable, and OpenCL settings.
- This branch adds the missing Java option and a narrow experimental implementation. It skips 1 in 4 updates only when a targeted zombie is non-running, not sound-attracted, not lunging, and in `PathFindState`. `WalkTowardState`, sprinting, sound-attracted, and lunge/combat updates remain full-rate. The option defaults OFF.
- Lua now isolates this optional setter from core option application. If an older JAR lacks it, the option is skipped with a warning while the supported settings still apply.
- The packaged `SmartZOptimizer.jar` is still the existing binary. It has NOT been rebuilt from this source or validated against B42.22.2. Do not assume the new Java code is active until rebuilt and tested.
- This branch also updates `java/build.gradle` to accept `-PGameDir=...` and fail early if either local `projectzomboid.jar` or `ZombieBuddy.jar` is missing. The Gradle deploy task targets the mod's `42` folder; it does not install into the live Steam game directory.

### Tempo PerfKit

- `Tempo_Config.lua` pins `Tempo.BUILD_SHA = 4a0e9546ec` and `Tempo.PATCH_BUILD = 42.21.0`.
- The manual-install instructions say the loose `IsoChunkMap.class`, `PerformanceSettings.class`, and `IsoWorld.class` are version-locked to B42.21.0 and must be removed after a game update.
- The target game is B42.22.2 revision `3d39148846`. Therefore the existing loose engine classes are incompatible by declared build pin and must not be installed. The Lua-only toolkit can remain separately evaluated; do not copy the B42.21.0 loose classes.

### ProjectALifeNPCs

- Current `Runtime.tick` already has a 100 ms interval, budget helpers, subsystem timing, background slots, and slice/governor components.
- The `server_shells` subsystem originally looped through the entire `Watchdog.order` on every runtime tick and called `ShellSimulation.reconcileHealth` for every binding. This branch now moves health reconciliation to a round-robin cursor with a bounded budget (minimum 32, maximum 512, approximately one quarter of the tracked set per tick). At 3,000 tracked shells, one complete health pass takes about 600 ms at the 100 ms runtime interval. The server-side AI-fence update remains at its original full cadence; only the separate health consistency pass is spread across ticks. This still requires runtime tests for damage/health acknowledgement timing.
- `ALifeOutpostDirector.actorIndex()` builds and caches a full actor index when invalidated. Before altering it, measure index rebuild frequency and identify every invalidation path; do not remove cache invalidation.
- `ALifeChatPlus/shared/ALifeNPCOverhaul/AA_Tick.lua` already consolidates background handlers into one round-robin hook with a 2 ms budget and a 3-to-12 handler cap. Avoid adding another OnTick fan-out.

## Changes in this branch

1. Add `g_ActiveChaseLOD` and `setActiveChaseLOD(boolean)` to the Java source.
2. Implement conservative, opt-in, staggered pathing LOD for a narrow subset of targeted zombies.
3. Isolate the optional Lua setter so a missing method cannot abort core option application.
4. Budget A-Life shell health reconciliation with a round-robin cursor while retaining the original server-side AI-fence cadence.
5. Add a configurable local game-directory property and input-JAR checks to the Gradle build.
6. Update the README with the build command and explicitly mark the current packaged JAR as unvalidated for B42.22.2.

## Validation status

- Static source checks: passed for the expected setter, state guards, cadence, and Lua fallback.
- Lua static source checks: passed for the health cursor helper being used by both hoisted and fallback runtime paths, and for the AI-fence loop remaining server-side and full-cadence.
- Uploaded `projectzomboid(1).jar` was inspected: `zombie.GitVersion.REVISION` is exactly `3d39148846` and the class-file major version is 69 (Java 25). Uploaded `ZombieBuddy.jar` manifest reports implementation version `2.3.4`.
- Lua 5.1 CI: passed all 12 changed Lua files in GitHub Actions run `47008728209`; the log explicitly lists each file and runs `luac5.1 -p`.
- Exact runtime pin: CI verified `zombie.GitVersion.REVISION = 3d39148846` and game class-file major version 69 before compiling.
- Java 25 build: `gradle clean jar` passed against the B42.22.2 `projectzomboid.jar` and matching `ZombieBuddy.jar` in run `47008728209`. The packaged JAR contains `smartzoptimizer.szo.SmartZOptimizer.class`, and its class-file major version is 69.
- Packaged JAR SHA-256: `64ec9857a6df4747a132978185472f49ac78da8d1b47131accab9830ac178db1`.
- Actions artifact: `SmartZOptimizer-B42.22.2-faf815502cf90929eee7e54cac78658aec7a858f` (artifact ID `15673359700`, 1,359,931 bytes), available until 2026-12-17. It is an uninstalled test artifact, not committed over the packaged Workshop binary.
- B42.22.2 launch / save-load / AI regression test: no.
- 1,000–3,000 zombie horde benchmark: no.
- Existing save / Workshop installation modified: no.

## Required runtime test before enabling the experimental option

1. Build the JAR against the exact B42.22.2 `projectzomboid.jar` and the matching ZombieBuddy API; compare exposed Lua methods against the Lua options.
2. Start a copy of the save, leave Active Chase LOD OFF, and capture a baseline at the same location / horde density.
3. Enable only Active Chase LOD; test idle targeted zombies, ordinary pathfinding, sprinting, alerted zombies, lunge/combat, sound-attracted zombies, and target changes.
4. Reject the patch if chase acquisition, movement, attack timing, or zombie responsiveness regresses.
5. Compare frame-time percentiles and the same profiler counters, not just average FPS.

Do not merge this branch or install its Java code until the runtime checks pass.


## New evidence and resident-work scheduling — 2026-12-02 05:29 capture

The newer `sutter_log/log_00` capture changes the investigation scope. It contains major menu / character-creation / world-load stalls, recurring Lua work, and GC / engine-only pauses. It does **not** reproduce the 1,000–3,000 zombie horde case: the DebugLog reports zero zombies at 05:33:50 and four at 05:34:14.

Measured examples from this same capture:

- 05:30:23: 2,025.7 ms frame; Lua 2,023.9 ms. Vanilla `MainScreen.lua:1667` 1,628.9 ms; Knox `KnoxMenuScene.lua:3278` 311.3 ms; EscapeFromZomboidFirearms 44.3 ms.
- 05:30:24: 556.3 ms frame; `TIYLFullClothingUIFix.lua:3284` 492.9 ms.
- 05:32:11: 6,570.3 ms frame; Lua 3,090.3 ms, engine 3,480.0 ms. A-Qo-Life `PublicMapServer.lua:3` 1,321.1 ms; vanilla WorldGen attachments 669.1 ms; ProjectALife runtime module load 162.9 ms.
- 05:34:14: 16,573.6 ms frame; Lua 10,692.5 ms, engine 5,881.0 ms. ProjectALife server bootstrap startup 3,215.3 ms; ALifeHandlers runner 634.3 ms / 24,038 calls; WaterRestoration 578.5 ms / 24,037 calls; BulkPallets 521.0 ms / 24,037 calls; Railroader 404.8 ms / 24,037 calls. The matching callback counts strongly suggest high-volume event fan-out during load, but the exact event still needs attribution.
- 05:34:20: 1,254.8 ms frame; Lua 947.7 ms. ProjectALifeJimmy Residents Adopt 162.1 ms, Manage 94.7 ms, Stores 92.1 ms, Residents Server 69.7 ms, and ALifeCampKit 62.5 ms.
- The collector also reports GC readings up to approximately 1.76 s and engine-only stalls above 1.6 s. Lua mod changes cannot guarantee removal of engine / JVM / GPU / driver pauses.

### ProjectALifeJimmy source changes added to this branch

- Residents Adopt: the legacy profile rebuild is round-robined by base across successive game minutes. Each base is revisited every five game minutes rather than scanning all bases every minute; new adoptions still create their profile copy through the normal adoption path.
- Residents Manage: its per-base ten-minute work is scheduled over successive game minutes. Each base retains a ten-game-minute cadence; the work is no longer executed for every base in one callback.
- Residents Stores: the per-base stores / quarters pass is similarly spread over successive game minutes, preserving a ten-game-minute per-base cadence.
- These are source-level scheduling changes only. They still require tests for recruitment/adoption delay, resident training/jobs/weapons, pantry/supplies, bed assignment, and base UI consistency.

### Source coverage gaps

The 219-mod startup list in the 2026-12-02 DebugLog includes WaterRestoration, Bridge, and TilterWreck, but the `all` repository root does not contain their source folders, so their per-square handlers cannot be patched safely from this snapshot. `A-Qo-Life/PublicMapServer.lua` appears in one stutter attribution, but `A-Qo-Life` is absent from the 219-mod startup list and its file is absent from the repository tree; treat that attribution as stale/mismatched or otherwise unconfirmed until it is correlated with the exact capture.

### ALifeChatPlus companion patch

A separate draft PR was opened in `NantawatTOMOHA/ALifeChatPlus`: https://github.com/NantawatTOMOHA/ALifeChatPlus/pull/3. It samples ALifeHealth timings (exact call counts, one-in-eight timing samples), makes ALifeFx painter profiling opt-in, avoids per-frame glyph/arrow filter-list allocations, and skips idle RTS overlay lookups. This is not part of the `all` PR diff because ALifeChatPlus is maintained in its own repository.



### LoadGridsquare fan-out: BulkPallets

The matching 24,037–24,038 call counts are consistent with the initial `LoadGridsquare` stream, not 24,000 per-frame zombie updates. The checked-in BulkPallets server source registers directly on `Events.LoadGridsquare`; Railroader's EventGate also registers one `LoadGridsquare` dispatcher. The same startup window logs ZombieBuddy patching `zombie.LoadGridsquarePerformanceWorkaround.LoadGridsquare`.

BulkPallets' per-square callback previously allocated a barrel list on every square, fetched ModData repeatedly through `getState` / `isLegacy`, and called orphan cleanup on every square whenever loose-barrel support was enabled. The branch now:
- returns immediately for an empty square;
- reads each object's ModData once where needed;
- lazily allocates the barrel list only when a loose barrel is found;
- reuses the open-drum classification;
- runs orphan cleanup only when a barrel or loose-barrel companion exists;
- preserves pallet, current-format, and legacy initialization.

This reduces the Lua and allocation cost of world-square streaming. It cannot remove the engine's cost of loading the squares themselves, and the full initial world-load hitch still requires measurement.



### ProjectRPGExpanded PDA render / docking path

The earlier profiler totals recorded `ProjectRPGExpanded/PRPGE_PDA.lua:1565` at 15,679.2 ms over 1,784 calls, with a 104.1 ms worst call. This is a PDA UI path, not zombie AI. Source review found a duplicated `PRPGE_PDAAccess` lookup in `D.Chassis` and a `D.DockTick` routine that rebuilt its active/seen tables, queried UIManager, checked every docked module, and sorted the active list every render tick.

The branch now:
- resolves the optional PDA access module at most once every five seconds instead of performing the duplicate lookup on every render;
- refreshes docked-window discovery / UIManager membership at most four times per second;
- keeps window positioning and transition updates on every frame;
- forces an immediate dock refresh after the user presses BACK and clears the cached list on undock.

This is a targeted reduction for PDA-open UI overhead. It still needs regression testing with every dockable PDA page, closing pages through their own close buttons, BACK, opening/closing the PDA, and screen resize. It is not evidence of a horde fix.



### Bridge / Stay With Me companion — diagnostic timing is enabled by default

The active 219-mod startup list includes Mod ID `Bridge` (Stay With Me, Workshop ID `3800989007`). Its upstream source is maintained at `rdflwr13/stay-with-me`; the profiler line numbers match the current `BridgeMain.lua` layout.

The profiler totals attribute 2,264.5 ms to `BridgeMain.lua:10515` over 2,861 calls, with a 259.2 ms worst call. Source review found that `Bridge.probe = Bridge.probe ~= false` makes the per-zombie timing probe default ON. The `timedZombieUpdate` wrapper calls `getTimestampMs()` before and after every `Bridge.onZombieUpdate`, even though this is diagnostic instrumentation.

A rollback-safe local patch script is added at `patches/Bridge/Apply-BridgeProbePatch.ps1`. It:
- changes the default to opt-in while preserving explicit `Bridge.probe = true`;
- bypasses both clock calls when the probe is off;
- verifies the exact expected source blocks before editing;
- creates a side-by-side backup and supports rollback.

This removes diagnostic overhead only. The 259.2 ms maximum includes the full `Bridge.onZombieUpdate` call; the companion AI itself still needs a targeted profile and in-game regression test. The script has **not** been run against the user's Workshop folder.



## 2026-12-02 fresh spike correlation and follow-up patches

The 05:28 DebugLog contains a useful correlation that was not visible from the whole-session totals alone:

- `ALIFE-PERF`: one runtime tick reached **459 ms**, with `outposts=438 ms`.
- The detail row attributes **429 ms** to `outposts:diag:proposeOpen`.
- A decision tick reached **416 ms**; `state:idle` and `decide:passive` each report a **410 ms** maximum.
- `ALifeHealth` reports `ALifeTalk_PermanentNPCs:tick` max **253.5 ms**, `ALifeLLMTalk_Main:events` max **97.2 ms**, and `ALifeLLMTalk_Settlers:tick` max **56.4 ms**.

These records were captured with only a small nearby zombie sample (roughly 4–13 in the immediate stutter entries), so they identify independent periodic spikes but do **not** constitute the requested 1,000–3,000 zombie stress test.

### ProjectALifeNPCs — passive threat scan

Source review found that `Perception.findThreat` incremented `sightChecks` only when a candidate was visible. If candidates were blocked by walls/cover, failed LOS attempts did not consume `maximumSightChecks`, allowing the scan to raycast across the whole shortlist. The patch now counts every attempted LOS query, restoring the intended bound. It also emits a runtime detail when one threat scan takes at least 16 ms, so the next capture can confirm whether this was the 410 ms passive-decision path.

### ProjectALifeNPCs — outpost proposal cold-cache spike

`Director.pickPreset` checks holder eligibility for each eligible preset, and `Director.hasHolder` caches the result per world-hour. The first proposal after the cache hour changes could therefore calculate all holder results synchronously inside `proposeOpen`. The patch warms one preset per runtime tick and defers the proposal roll until the current-hour cache is ready. This spreads the cold-cache work; it does not change the proposal chance or preset eligibility rules.

### ALifeChatPlus — permanent NPC and event background work

The companion PR now:
- batches permanent-NPC `ModData.add` writes instead of serializing the whole copies table once per NPC;
- processes permanent-NPC copy refreshes in bounded ALifeTick slices, with nearby discovery every 15 seconds and a 1 ms per-call work budget;
- prefilters distant A-Life records by their last known position before resolving live shells in `nearbyNpcs`;
- caches the single-player coordinates once per respawn scan instead of calling player position getters for every saved NPC;
- reuses `ProjectALife.Perception.snapshotFor` for ambient horde-event counting when available, avoiding a second full Java zombie-list position scan;
- splits heavy-copy and respawn timings so the next profile identifies which subtask still spikes.

The Settlers `baseTick` runs on a 30-second interval and its 56 ms maximum may be a load-repair/base-rehome pass; it remains separately measurable rather than being throttled blindly.

### Remaining source gaps / attribution cautions

- WaterRestoration and TilterWreck are in the 219-mod startup list, but their source folders are absent from `all`. `tools/Collect-PerfModSources.ps1` copies their Lua and mod metadata from Workshop folders, also collects Bridge (ID 3800989007), and searches all Workshop items for the likely LifestyleHobbies source candidate. It writes a Desktop bundle and does not modify Workshop files or saves.
- Bridge (Stay With Me, Workshop ID `3800989007`) is active and has an upstream source repository. The rollback-safe local diagnostic-probe patch is documented under `patches/Bridge`.
- `A-Qo-Life/PublicMapServer.lua` appears in one profiler attribution but is absent from the 219-mod startup list and repository tree; do not treat it as a confirmed active mod until the capture is reconciled.
- The `ALifeFx.lua:191` whole-session attribution is not yet correlated with a matching `[ALifeFxPerf]` report from the current DebugLog; do not patch it based on that line alone.
- `KnoxMenuScene.lua:2013` is a UI render bracket around the Knox menu. Its high total is not evidence of a Horde-path hotspot, and changing its true/false bracket without testing could break UI fade behavior.



## Follow-up scheduling review — 2026-12-02 19:01

A second pass over the new resident schedulers found two avoidable repeated operations introduced by splitting the ten-minute work into per-base calls:

- ProjectALifeJimmy Residents Stores previously built one online-player position snapshot for the whole ten-minute pass. After per-base scheduling, that scan would have repeated once for every base processed in the same minute. The scheduler now lazily builds one snapshot per minute and passes the same read-only snapshot to each due base, restoring one-snapshot-per-batch behavior.
- Residents Adopt's A.rebuild walked every deferred A.unmarked entry on each per-base slice. That reconciliation now runs once in A.tick before the scheduled base slices, avoiding repeated full scans of the same deferred-mark table in one minute.

These are source-level redundant-work reductions. They do not change the ten-minute per-base cadence, and still require runtime tests for player-presence/quarters behavior and resident profile persistence.


## TIYL character-creation diagnostic overhead — 2026-12-02

The profiler attributes a 492.9 ms worst call to TIYLFullClothingUIFix during Character Creation. Source inspection found temporary Probe2 instrumentation still active by default: multiple update/prerender helpers and the physique-control path read the engine clock and update timing buckets on every relevant UI pass. The branch now makes Probe2 opt-in and bypasses the timing reads/bucket writes when disabled. Clothing/wardrobe logic remains active. This specifically removes diagnostic overhead; the underlying Character Creation layout work still requires a separate profile with Probe2 enabled on demand and UI regression testing.


## Additional profiler-source coverage check — 2026-12-02

The whole-session totals also attribute 11,067 ms to the mod label Lifestyle, including LSMoodleManager and LSEffects paths. The current all repository does not contain a Lifestyle source folder. A separate 2026-11-30 DebugLog shows LifestyleHobbies loading, but that is not the same capture as the 2026-12-02 profiler; treat LifestyleHobbies as a likely source candidate, not a confirmed mapping until the exact active-mod list is correlated. The source-collection helper now also searches the Workshop tree for LifestyleHobbies, and collects Bridge alongside the known WaterRestoration and TilterWreck Workshop items.


## UI-only hotspots classified before changing behavior

A source pass on several other top-ranked profiler rows separated menu/UI stalls from the movement/Horde path:

- KnoxInventoryBeta's 41,357.9 ms maximum is attributed to the start of KnoxMenuScene.prerender, which calls the complete 3D menu-scene frame. This is a main-menu renderer, not an in-world zombie update. The capture's extreme maximum is not sufficient evidence to alter the menu scene's frame/fade lifecycle; sub-painter profiling is needed before changing it.
- GlassGreenhouse_Menu.lua:329 is inside OnFillWorldObjectContextMenu, invoked when the player opens a world-object context menu. Its 239.6 ms worst call can cause a context-menu hitch, but it is not a per-frame Horde tick. It should be profiled/optimized as a separate UI interaction path.
- PRPGE_PlayerCard render averages about 1.84 ms per call with a 4.8 ms worst in this capture. Its render path includes danger-state lookup, text/layout and multiple draw operations. No throttling was added without sub-operation evidence because that could delay danger alerts or HUD state.

These rows remain in the audit, but are not being misrepresented as proven causes of the movement stutter. The horde benchmark and frame-correlated trace remain the deciding evidence.


## Residents server tick — 2026-12-02 follow-up

The 05:29 profiler also recorded ProjectALifeJimmy Residents Server tick at 69.7 ms worst (81 calls, 676.2 ms total). Source review found an O(number of bases × number of pending residents) membership scan: every base walked the full R.pending table just to determine whether that base had a pending resident. The branch now builds a pendingByBase membership set once after applying pending work and uses O(1) lookups in the base loop; it also reuses one base-list snapshot across both phases of R.tick. This is a semantics-preserving lookup reduction under the existing per-tick order, but still requires resident movement, pending assignment, and base-expiry regression tests. The rest of the resident per-record tick remains intact; no per-base cadence was reduced here.

### ProjectALifeNPCs — dense-horde threat shortlist

The threat scan already limits retained zombie candidates to 48, but its old cap maintenance rescanned all retained rows whenever another in-range zombie was found after the cap. In a dense horde this made shortlist maintenance approximately O(N × 48) per NPC decision. The branch now keeps the nearest candidates in a bounded max-heap, reducing this maintenance to O(N log 48) while preserving the 48-nearest-candidate limit and the subsequent nearest-first scoring pass. This is a targeted algorithmic reduction for dense local zombie populations; it does not reduce the number of zombie bodies sampled or prove the complete threat scan is hitch-free.


The same hot path now reuses a per-snapshot `cellOrderBuffer` for the spatial-index result array. `findThreat` consumes that array synchronously, so the next NPC scan can clear and refill it rather than allocating another dense index list. The buffer is cleared before fallback returns, and the snapshot object is reused across its 200 ms cache window. This is intended to reduce transient Lua table allocation/GC pressure; it does not reduce the full snapshot build or candidate-distance checks.

Static randomized check: the heap selection logic matched a full sort's nearest-48 result across 900 randomized cases with candidate counts from 0 to 3,000. This validates the selection algorithm in isolation only; it is not a Lua-runtime or in-game benchmark. The next B42.22.2 test must include dense groups, equal-distance candidates, target switching, LOS/cover, and 1,000–3,000 total zombies.


## 2026-12-02 follow-up: remaining dense-horde scan cost (not yet patched)

A deeper call-path review confirms an important limit of the current heap change:

- `Perception.snapshotFor(now)` rebuilds its shared Java zombie-list snapshot when the 200 ms cache expires. That pass still calls `getX/getY/getZ` for every loaded zombie.
- Each actor that calls `Perception.findThreat` still walks the snapshot bodies to identify its nearest candidate set. The max-heap reduces shortlist maintenance from O(N × 48) to O(N log 48), but it does not remove the O(N) candidate-distance pass per actor.
- The spatial cell index is built lazily after repeated scans within a snapshot window. In a tightly packed horde, the current coverage heuristic can intentionally fall back to the full body list because the query covers more than half the snapshot.
- Therefore the current source patch is a real algorithmic improvement, but it is not yet evidence that 1,000–3,000 zombies can be handled without movement stutter. The next high-value change must be based on a horde capture that records active actor count, `snapshotBuilds`, `decisions:threatFind` slow details, and frame-correlated stalls. Do not lower snapshot freshness or candidate limits blindly: either can delay threat acquisition or alter target selection.
- The companion ALifeChatPlus ambient-horde path now reuses the same 200 ms snapshot, avoiding a duplicate full Java zombie-list pass. The registry iterator was also checked: `ActorRegistry.each` stops only when a callback returns `true`; the distance-prefilter callback's `return false` continues iteration and does not truncate the scan.

This is a source-review finding, not a new runtime fix. It is deliberately recorded as an unresolved blocker rather than claiming the horde target is already solved.


## Follow-up: avoid duplicate dense-horde distance scan (2026-12-03)

- In `Perception.cellOrder`, once the spatial-cell query had already collected every zombie index inside the requested 3D range, the `count * 8 > total` guard discarded that exact list and returned `nil`.
- `Perception.findThreat` interprets `nil` as a request to iterate the entire zombie snapshot again and repeat distance checks. In dense local-horde cases this could duplicate a substantial portion of the candidate scan.
- The guard is removed. The already-collected list is sorted by original snapshot index and consumed by the existing nearest-48 heap, preserving candidate membership and deterministic tie ordering while avoiding the second full-snapshot pass.
- Static reasoning: the list is populated only after the same exact 3D `distance <= range * range` test used by the consumer; this change does not lower sight limits, remove candidates, or change the target scoring rules.
- Validation still required: Lua runtime parse/load, B42.22.2 launch, save-copy NPC combat regression, and 1,000 / 2,000 / 3,000 zombie profiling. This is a targeted reduction in redundant scan work, not evidence that overall stutter is fixed or that 70% end-to-end confidence has been achieved.


## 2026-12-04 follow-up: indexed source-less world-sound de-duplication

- The latest `sutter_log/log_01/re/hord/totals_latest.txt` attributes 16,130.3 ms to `Investigation.onWorldSound` over 204,494 calls (about 0.079 ms/call); the 19:32 capture attributes 12,247.2 ms over 289,031 calls (about 0.042 ms/call).
- The source-less sound de-duplication path previously scanned `Investigation.marks` for a matching noise mark on every qualifying sound. A reverse scan bounded the common search by the 500 ms window, but did not remove the full `Investigation.note` scan that follows non-duplicate sounds.
- Follow-up commit `c5d7cd11e7d404b7181d01b45532d57deff87098` replaces that lookup with a coordinate index (`x -> y -> z -> mark`) for group-attributed noise marks. Mark creation, reset, merge, expiry, region-cap eviction, dead-contact removal, and the `facingLean` compaction path maintain the index. A backward-clock fallback retains the legacy scan.
- The indexed lookup is O(1) in the normal monotonic-clock path and keeps no historical keys after indexed marks are removed. The 500 ms suppression predicate and subsequent hearing/mark creation behavior are unchanged by the lookup.
- Important remaining limit: `Investigation.note` still scans the retained mark array to expire marks, coalesce same-coordinate marks, and enforce per-region limits. Therefore this follow-up only removes the dedicated duplicate-detection scan; it does not eliminate all O(number of marks) work from the measured `onWorldSound` call. A separate indexed lifecycle/count optimization would need its own semantic review and runtime validation.
- This targets one measured hot function; it does not address `Runtime.tick` / outpost spikes, engine/GC stalls, or prove a dense 1,000–3,000 zombie scenario is fixed.
- Validation required: Lua 5.1 syntax CI, B42.22.2 load, copied-save sound/hearing tests, and before/after captures with the same sound volume, actor count, and retained-mark count. No live Workshop folder or save is modified by this PR.


## 2026-12-04 follow-up: remove full retained-mark scan from Investigation.note

The earlier coordinate lookup removed only the duplicate-detection scan. A source review of the remaining `Investigation.note` body showed a second full pass over up to 768 retained marks on every accepted sound/mark event: expiry, same-coordinate coalescing, and per-region counting.

The follow-up commit `a754e0768ddb276e81be17ed9d0fa15305da738b` replaces that common-path full pass with live indexes:

- `coalescibleByX[x][y][z]` resolves the one coalescible mark at an exact coordinate. A new non-contact/non-shout mark only checks and removes that entry; inherited group/source/firstAtMs/consumed fields are preserved as before. Contact and shout marks remain excluded from coalescing.
- `marksByRegion[region]` tracks live mark references and their region slots. The region is only inspected when its bucket reaches `maximumMarks`; expired marks in that bucket are pruned, then the oldest active mark is evicted when the 12-mark region cap still applies.
- The 768-mark global capacity invokes a full expiry sweep only when the array is actually full. This is a bounded exceptional path rather than work repeated for every event.
- Mark removal now uses O(1) swap removal and updates both indexes. `destinationFor` and `facingLean` expiry/dead-contact cleanup use the same removal path. `facingLean` now removes expired entries in-place without rebuilding the full array.
- Since swap removal changes physical array order, the selection paths explicitly preserve the former insertion-order tie behavior with `seq`: newest wins equal-distance ties in `destinationFor`; oldest wins equal-expiry ties in `facingLean` and `facingFor`.
- `onWorldSound` uses the same coordinate index for the 500 ms source-less duplicate test, retaining the group-attributed condition and backwards-clock fallback.
- `Investigation.note` now performs O(1) coordinate and region lookups on the normal path, with bounded region cleanup at the per-region limit and a full scan only at the global 768-mark capacity. The AI/hearing decisions, radius, expiry duration, region cap, global cap, and NPC response cadence are not throttled.

Validation still required before treating this as a successful runtime fix: Lua 5.1 syntax CI; B42.22.2 module load; regression checks for noise coalescing/inheritance, contact/shout coexistence, expiry, region eviction, global capacity, and stable destination tie selection; then identical 1,000 / 2,000 / 3,000 zombie captures with `Investigation.note` and `onWorldSound` call counts/timing plus frame p50/p95/p99 and hitch counts. This source-level complexity reduction is not proof that end-to-end movement stutter is fixed.


### Automated regression coverage added

`tests/lua/test_alife_investigation_indexes.lua` now exercises the actual module under Lua 5.1 with game APIs stubbed: coordinate coalescing and inherited metadata, contact/shout coexistence, source-less duplicate suppression, per-region eviction and expiry cleanup, global 768-mark expiry cleanup, and stable destination/facing tie-breaking after swap removal. The PR workflow runs this test after parsing changed Lua files. The tie-order, region-eviction, and global-expiry assertions compare the actual live mark sequence values rather than assuming that reset restarts the global sequence counter. This is a Lua-runtime regression harness, not a substitute for loading the module inside Project Zomboid or profiling the game frame loop.
