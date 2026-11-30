# Project Zomboid B42.22.2 — stutter patch review report

Capture reviewed: 2026-11-30 16:33, Build 42.22.2 revision `3d39148846`, single-player.
Primary evidence: `NantawatTOMOHA/ALifeChatPlus/Log/totals_latest.txt`,
`summary_2026-11-30_16-33.log`, and `stutters_2026-11-30_16-33.log`.

## Findings

- 202,392 frames; 1,076 stutters above 40 ms.
- In the parsed 1,021 stutter rows, ProjectALifeNPCs was the top-attributed mod in 935 rows (91.6%). This is an attribution signal, not proof that every hitch was caused solely by A-Life.
- ProjectALifeNPCs: 120,710.6 ms Lua total; worst function call 4,567.1 ms at startup.
- ALifeChatPlus: 197,328.1 ms Lua total.
- `ALifeFx.lua:243`: 168,697.5 ms across 3,877 calls; worst 239.3 ms. This is the full-screen overlay prerender path.
- `ALifeServerBootstrap.lua:53`: 49,750.1 ms across 997 calls; worst 715.7 ms. This is the Runtime.tick call site and its measured time is inclusive of the runtime work.
- `ALifeHandlers.lua:283`: 50,328.0 ms across 112,986 calls; worst 101.2 ms. This is the timed handler invocation path; its cost includes the invoked callbacks. It is not evidence that the loop/dispatcher overhead alone costs 50 seconds.
- `ALifeCorpseAnimal.lua:200`: 3,294.5 ms across 997 calls; worst 55.6 ms.
- `AA_Health.lua:43`: 14,041.8 ms across 48,564 calls; worst 412.9 ms. This wrapper times the wrapped callback, so its total is inclusive and must not be attributed solely to timer/bookkeeping overhead.
- `ALifePartyHUD.lua:134`: 9,056.7 ms across 2,038 calls; its update polls party data at 1.5-second intervals.
- Knox Inventory menu scene and A-Qo-Life have very large isolated calls in the capture; they are not automatically treated as the cause of the repeated walking stutter. The 39.3-second Knox scene event is menu/render context; the A-Qo-Life 2.03-second event is a one-off map/server event.

## Files this bundle changes in the installed mods (6)

### ProjectALifeNPCs (2)
1. `42.20/media/lua/server/ProjectALife/Senses/ALifeCorpseAnimal.lua`
   - Keeps the original whole-scan implementation as a fallback.
   - Adds a 12-animal-per-OnTick sliced scan.
   - Re-fetches the Java animal list each frame rather than retaining Java animal references across frames.
   - Preserves the existing animal feature gate and one-second start interval.
2. `42.20/media/lua/shared/ProjectALife/Core/ALifeExperiments.lua`
   - Adds `corpseanimal_slice` as the rollback switch.

### ALifeChatPlus (4)
3. `media/lua/client/ALifeNPCOverhaul/ALifeFx.lua`
   - Removes the temporary per-painter timing instrumentation from the hot path.
   - Checks screen dimensions every 500 ms instead of every render frame.
4. `media/lua/client/ALifeNPCOverhaul/ALifeFxGlyphs.lua`
   - Caches head-icon world lookups/projections for 100 ms; continues drawing each UI frame.
5. `media/lua/client/ALifeNPCOverhaul/ALifeFxArrows.lua`
   - Caches off-screen arrow projections/state for 100 ms; keeps drawing and hover labels live.
6. `media/lua/client/ALifeNPCOverhaul/ALifeFxFight.lua`
   - Caches party-presence lookup for 500 ms.

Head icons, off-screen arrows, and RTS orders are retained. The patch does not edit save data, NPC records, combat decisions, movement, or zombie AI.

## Repository support files (not installed into the game)

- `patches/Install-PZ-StutterPatch.ps1`: one-run installer with target discovery, pre-download/content checks, backup manifest, automatic restore on write failure, DryRun, and Rollback.
- `patches/README-PZ-StutterPatch.md`: install and rollback instructions.
- `patches/STUTTER_PATCH_REPORT.md`: this report.

## Why Runtime.tick / Handlers are not blindly throttled

The runtime already contains subsystem-level timings, tick slicing/spread budgeting, and sampled handler profiling. `Runtime.tick` is an inclusive aggregate at the bootstrap call site. The `Handlers.timed` function times each invoked callback; the measured cost includes callback work. Changing event cadence, handler order, or the 100 ms runtime interval without identifying the individual callback could delay combat, movement, talk/orders, NPC persistence, or other gameplay events. That would be an unsafe performance patch.

The capture does justify a follow-up targeted runtime fix once a trace identifies the expensive named subsystem/callback on the same repeatable hitch. This bundle deliberately does not claim to solve that unresolved portion.

## Validation status

- Source changes, target paths, pinned commit URLs, and installer content checks have been reviewed.
- The Lua game runtime has not been executed here; no B42.22.2 in-game test or A/B measurement has been performed.
- The installer has not been run on the user's PC.
- Therefore this is a reviewed, reversible candidate patch—not a verified guarantee that all stutter is eliminated.

## Acceptance test after installation

Use a copied save, same location, same zombie density, same player movement route, and same mod list. Capture at least 5 minutes each before/after, avoiding menu/loading/startup windows. Compare:
- Rukx Stutter Watch >40 ms count and worst frame.
- Lua time per mod/function and GC time.
- A-Life subsystem and handler trace lines.
- NPC movement/combat/order responsiveness, animal behavior, head icons, arrows, RTS interaction, and world right-click.
- No Lua errors, missing UI, or persistence errors.

A meaningful pass requires lower repeated stutter count and worst gameplay-frame time without new behavior regressions. If Runtime.tick/Handlers still dominate after this bundle, use the named subsystem/callback trace to target the next patch rather than globally slowing A-Life.
