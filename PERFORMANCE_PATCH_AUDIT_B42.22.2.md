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
- Lua static source checks: passed for the health cursor helper being used by both hoisted and fallback runtime paths, and for the AI-fence loop remaining server-side and full-cadence.
- Uploaded `projectzomboid(1).jar` was inspected: `zombie.GitVersion.REVISION` is exactly `3d39148846` and the class-file major version is 69 (Java 25). Uploaded `ZombieBuddy.jar` manifest reports implementation version `2.3.4`.
- Java compilation: NOT run. The current build container only has JDK 21 and no Gradle; it cannot compile against the Java-25 game classes. Do not downgrade or rewrite the game JAR's class versions to force a local compile. The Gradle build now accepts the exact game directory so it can be run on the user's Windows machine with JDK 25 and Gradle 9.x.
- Packaged JAR rebuilt: no.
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
