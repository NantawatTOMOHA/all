# Stutter-fix handoff — 2026-12-04 (Asia/Bangkok)

## User's non-negotiable objective
Continue actual source-level work to reduce Project Zomboid B42.22.2 movement/frame stutter. Do not answer with another generic plan or ask the user to repeat context. The user has repeatedly received patches that passed static checks but produced no perceptible improvement; do not claim success without measured before/after runtime evidence.

Keep:
- B42.22.2, single-player save safety (test on a copy; never modify the original save).
- Do not reduce zombie count, disable AI, or throttle active zombie/NPC combat, threat detection, pathfinding, movement, or ZombieBuddy/Viewpoint/A-Life functions.
- Preserve existing mod features and save compatibility.
- Diagnose first; patch the measured hot path; record exact commits/files and test status.
- Do not promise 70% or "fixed" before a controlled runtime comparison.

## Repositories / active work
- Main aggregation repository: https://github.com/NantawatTOMOHA/all
- ALifeChatPlus: https://github.com/NantawatTOMOHA/ALifeChatPlus
- ALifeChatPlus active PR: https://github.com/NantawatTOMOHA/ALifeChatPlus/pull/3
- ALifeChatPlus branch: `perf/b42-22-2-fx-idle-sampling-2026-12-02`
- Latest commit on that branch at handoff: `95425a553d139d1d7a48821a355dbaa385727224`
- Latest modified file: `common/media/lua/client/ALifeNPCOverhaul/ALifeFxFight.lua`
- Immediately preceding commit: `d850f3d45dea4262f64f39bf39535edbd5ac78ed` (fight-strip metrics cache + documentation).
- Existing main-repo ProjectALifeNPCs PR #6: https://github.com/NantawatTOMOHA/all/pull/6 (inspect current head/status before continuing; do not assume merged/current).

## Concrete evidence already retrieved
From `all` main, `sutter_log/log_01/re/hord/console_001.txt`, 120 `[ALifeFxPerf]` 10-second windows:
- fightStrip average-per-call median: 35.34 ms; min 29 ms; max 54.08 ms.
- complete ALifeFx layer average-per-frame median: 56.70 ms.
- Most recent 8 windows show fightStrip avg ~34.36–36.17 ms and layerAvg ~46.52–50.26 ms.
These numbers are profiler output, not a verified user-perceived frame-time improvement. Confirm profiler semantics and correlate timestamps with Rukx stutter records; do not treat 35 ms as an independent proof of game-wide stutter causation.

## Changes on ALifeChatPlus branch
The branch contains the earlier UI optimization work documented in `PERFORMANCE_PATCH_B42.22.2.md` and `STUTTER_DIAGNOSTICS.md`, including cached party presence, 100 ms cached projections/positions for glyphs/arrows/RTS, and opt-in painter profiling. Do not repeat or revert those changes without inspecting current branch source.

Latest follow-ups:
1. Commit `912c829ee0c62fb4afd4f0e463f90a76d113aea8`: cached TextManager reference, font height, and bounded label-width cache in `ALifeFxFight.lua`.
2. Commit `d850f3d45dea4262f64f39bf39535edbd5ac78ed`: recorded evidence and limitations in `PERFORMANCE_PATCH_B42.22.2.md`.
3. Commit `95425a553d139d1d7a48821a355dbaa385727224`: removed one purely decorative left-edge `drawRect` per fight-strip line, retaining background, coloured underline, and text. This reduces UI Java draw calls by one per displayed line, but runtime impact is not yet measured.

## Required next engineering steps (do these, not a generic A/B-test loop)
1. Inspect the exact current code and history on the active PR branch before editing. Verify whether `fightStrip` is actually visible during the captured windows and whether the 35 ms figure is genuine painter cost, profiler quantization, or instrumentation artifact. Inspect Rukx stutter timestamps in the same session.
2. Review `ALifeFxRTS` and `ALifeFxGlyphs` with the same measured-window evidence. Prior logs show them as additional possible expensive painters; do not infer they are solved by caching without a fresh capture.
3. Inspect the call sites / event cadence behind ALifeChatPlus `ALifeFx` and ProjectALifeNPCs hotspots. Avoid optimizing a low-impact UI-only issue if actual hitches correlate with zombie/world simulation or high-volume event fan-out.
4. Specifically inspect previously reported high-cost sources in user captures: ALifeChatPlus `ALifeFx.lua:243` (historical 515,496.6 ms / 9,536 calls in a different capture), ProjectALifeNPCs, KnoxInventoryBeta, ProjectALifeJimmy, and the 2026-12-02 event fan-out (ALifeHandlers, WaterRestoration, BulkPallets, Railroader). Do not treat these captures as interchangeable sessions.
5. Implement the next patch only where source and timing prove repeated work. Prefer eliminating redundant bridge calls/duplicate scans/allocations while preserving semantics. No broad cadence reduction for active AI.
6. Run Lua 5.1 syntax CI and Java build only where Java source changed; inspect the CI run attached to the exact latest commit. A successful syntax/build is not runtime validation.
7. Produce an installable patch artifact or exact file paths/commit for user. Never tell user to pull a branch until its PR/branch and commit have been verified.
8. Runtime validation still outstanding: launch B42.22.2, load a copy of the save, walk/run without horde, then test 1k/2k/3k zombie populations with the same route/camera/mod list; verify NPC detection, combat, follow, work, ZombieBuddy and Viewpoint. Collect all four Rukx outputs from each comparable run: console, stutters, summary, totals. Compare frame p50/p95/p99, hitch count/duration, GC, Lua and engine-only time. Keep diagnostic profiler off in normal performance runs.

## Truthful status at handoff
- Source edits were made on a feature branch, not merged to main.
- No game runtime, save-load, UI interaction, or 1,000–3,000 zombie benchmark has been executed in this environment.
- Therefore no claim that stutter is fixed or measurably improved is currently justified.
- The user wants the work to continue in the next chat without restarting discovery. Start by reading this handoff and inspecting the exact latest branch/PR state.
