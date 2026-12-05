# Project Zomboid B42.22.2 Stutter Patch — Handoff (2026-12-04)

## User goal
Continue a real, evidence-driven performance patch for Project Zomboid Build 42.22.2 (revision `3d39148846`), single-player, with roughly 1,000–3,000 zombies and many A-Life NPCs. The primary symptom is movement/game-time hitching and frame-time spikes under load, even when average FPS is high.

The user explicitly requires:
- Make source changes that remove measured/reasoned CPU/GC work; do not make UI-only changes or cosmetic config changes.
- Do not claim stutter is fixed or promise a percentage without in-game measurements.
- Preserve the existing save; do not reduce zombie counts, detection range, sight checks, NPC awareness, combat, or pathfinding as a shortcut.
- Preserve ZombieBuddy and Viewpoint compatibility.
- Diagnose first, keep changes narrow, verify exact B42.22.2/Java 25 compatibility, and provide exact changed paths.
- Do not tell the user to start over in a new chat. Continue from this document and the PR.

## Repository and current work
Repository: https://github.com/NantawatTOMOHA/all

### PR #7 — scratch-table reuse
https://github.com/NantawatTOMOHA/all/pull/7
Commit: `dcc6d00c4be7ba9e6d0dfd8b35f02bf3b7aec259`
Target file: `ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua`
Change: reuse per-actor `shortlist` and `scoredCandidates` scratch tables, release transient references, clear actor scratch on actor removal.
Known CI result at time of handoff: Lua 5.1 syntax passed; Java 25/B42.22.2 SmartZOptimizer build passed in the associated workflow. No in-game runtime benchmark.

### PR #8 — remove redundant hostile sort
https://github.com/NantawatTOMOHA/all/pull/8
Branch: `perf/perception-remove-redundant-hostile-sort-2026-12-04`
Latest commit (handoff refresh): `8dffcb13a8b0b1cfa8c69fd03e4c228dd353a51a`
PR is open, draft, and mergeable. It includes the PR #7 scratch-table changes plus a new change:
- `Perception.nearbyActors()` already calls `table.sort(found, Perception.nearerFirst)`.
- `Perception.findThreat()` previously sorted the same `hostiles` list again when it exceeded `maximumActorSightChecks`.
- Removed only the duplicate second sort. Candidate ordering, cap, filtering, and target choice are intended to remain unchanged.
- This removes one redundant O(n log n) sort for scans with a large hostile list. It is not proof of a measurable end-to-end improvement.

### Latest PR #8 CI (verified)
Commit: `8dffcb13a8b0b1cfa8c69fd03e4c228dd353a51a`
Workflow run: `47374969695` — `Performance Patch Static Checks` — completed / success.
- `SmartZOptimizer Java 25 compile`: success. Exact B42.22.2 runtime revision check passed; `IsoZombie` update hook check passed; Gradle build, packaged JAR verification, and SHA-256 step passed.
- `Lua 5.1 syntax check (changed PR files)`: success. Every changed Lua file parsed.
- This validates build and syntax only. No PZ game process was launched; no runtime benchmark or gameplay compatibility test was run.

## Current code observations
File: `ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua`

1. `Perception.snapshotFor(now)` refreshes the zombie snapshot at a 200 ms cadence and iterates the full Cell zombie list when rebuilding it. This is a candidate hotspot; inspect call cadence, number of NPC callers, and profiler evidence before changing.
2. `Perception.nearbyActors()` currently allocates fresh `found` and `seen` tables per call, appends fresh result records in `offerNearby()`, and sorts the entire result. In the inspected `ALifePerception.lua`, `findThreat()` is the visible caller. Repository-wide code search did not return indexed results, so external/mod callers are not ruled out. Keep the public function's returned-table semantics unchanged unless the full call graph is verified. A private `findThreat`-only scratch path is a possible next optimization, but inspect `PerfCombat.offerNearby` and re-entrancy before implementing it.
3. `Perception.findThreat()` creates a per-call `consider` closure. Avoid speculative closure rewrites unless profiling shows this is material.
4. `snapshotFor()` already records `snapshotBuilds` and emits `Runtime.noteDetail("perception:snapshot", elapsed)` only when one rebuild exceeds 16 ms. This can be used as a runtime signal; capture profiler output before changing the 200 ms refresh cadence or full-cell scan.
5. `nearbyActors()` invokes `PerfCombat.offerNearby` when the fast path is enabled; that implementation must be inspected before trying to pool candidate rows.
6. Zombie shortlist is bounded by `maximumZombieCandidates` (default 48); sight-query budget is separately enforced. Do not silently change either.
7. `Perception.cellOrder()` builds/reuses an index order and preserves exact in-range candidates; do not change its semantics casually.

## Required next steps
1. PR #8 current-head CI is now verified green for commit `8dffcb13a8b0b1cfa8c69fd03e4c228dd353a51a`; refresh again after any subsequent commit.
2. Inspect all call sites and contracts for `nearbyActors`, `offerNearby`, and `snapshotFor` before further optimization.
3. Prefer a safe, behavior-preserving optimization backed by source-level reasoning and tests. Add a targeted regression test where practical (same nearest-first output, same cap, same dedup behavior).
4. Keep PR #8 draft until runtime tests are available, even though current-head static CI passes.
5. Runtime benchmark on a copied save, same location/time/NPC count/settings, compare baseline and patched build at 0 / 1,000 / 2,000 / 3,000 zombies. Record average frame time, 99th percentile / spikes, GC if available, CPU time, and whether NPC perception/combat/follow/work remain functional.
6. Report exact modified files and commit hashes. Never claim the game was launched or runtime-tested unless actually done.

## Safety / compatibility
- Never test against the only copy of the user's save.
- Do not reintroduce the old incompatible PZ Optimization Java Agent build. User previously removed Workshop item 3805285544 after a revision mismatch.
- User's known runtime: Windows 11, Project Zomboid B42.22.2 revision `3d39148846`, Java 25; 32 GB RAM, RTX 4070, 13th-gen Intel CPU.
- User prefers exact PowerShell/file instructions and diagnosis-first changes, not broad mod-disable lists.


---

## Continuation update — 2026-12-05 (log_02 / PR consolidation)

### Latest evidence actually inspected
Source: `sutter_log/log_02` on `main`, session `2026-12-05_00-25`:
- `stutters_2026-12-05_00-25.log`
- `summary_2026-12-05_00-25.log`
- `totals_latest.txt`

Important interpretation:
- This capture is **not** a 1,000–3,000 zombie stress test. The gameplay windows around 00:50–00:52 report only 1–2 zombies; later windows are at the main menu / 0 zombies.
- It contains a 6,993.4 ms startup/load hitch at 00:28:40, including A-Qo-Life 1,868.6 ms, vanilla WorldGen 589.6 ms and ProjectALife runtime module load 145.3 ms.
- At 00:50:10 there is a 26,458.1 ms aggregate capture/window with ProjectALife ServerBootstrap line 28 attributed 5,495.3 ms and ALifeHandlers line 283 attributed 1,168.4 ms over 23,810 calls. Matching 23,809–23,810 event counts also appear for WaterRestoration, BulkPallets and Railroader. Treat this as a large load/event-fan-out interval, not a per-frame steady-state zombie cost.
- At 00:50:26 a 1,672.1 ms frame has ProjectALifeJimmy Residents Server 125.1 ms, Adopt 113.6 ms and Manage 105.8 ms among its top contributors. These are valid source-review targets but this single low-zombie capture does not establish the high-horde movement-stutter cause.
- At 00:50:31 a 700.6 ms frame attributes 661.0 ms to ProjectALife ServerBootstrap line 53 (the OnTick callback / Runtime.tick wrapper). This is a strong lead for a follow-up attribution inside Runtime.tick, not proof that bootstrap wrapper itself is expensive.
- The session totals also show large one-off or unrelated contributors: KnoxInventoryBeta 41,295.7 ms worst, vanilla 2,362.0 ms, TIYLFullClothingUIFix 726.6 ms, A-Qo-Life 1,868.6 ms. Avoid conflating menu/startup/engine stalls with the user's dense-horde walking hitch.
- The earlier Outpost 627 ms / 658 ms report remains a separate historical measurement. The current log_02 does not show a matching `outposts:proposeOpen` attribution. Do not claim PR #10 explains this newer capture.

### all repository PR state (verified 2026-12-05)
- PR #10 remains open/draft at head `7ca737ab036562fbf275004efd70ccc6b386104c`. It targets the historical Outpost proposal path and includes incremental ground checks, compact proposal snapshot and stage/predicate telemetry. Keep it separate; no new evidence in log_02 proves it fixes the dense-horde symptom.
- PR #11 is closed and unmerged; it changes legacy `Director.propose()`, not the scheduled `proposeOpen()` path. Do not merge or revive it just to bundle.
- PR #9 is closed; portrait-name cache is not the gameplay hitch target.
- PR #8 is merged; PR #6 is merged. PR #7 was superseded by #8.
- Do not open PR #12 without a new, measured hotspot and a production-path regression test.

### ALifeChatPlus consolidation (separate repository)
Repository: https://github.com/NantawatTOMOHA/ALifeChatPlus
- PR #3: https://github.com/NantawatTOMOHA/ALifeChatPlus/pull/3 remains open/draft.
- PR #4 (Party HUD need-status/text-width cache) was closed as superseded and its source changes were copied into PR #3. PR #3 is now the single review target for that repository.
- New PR #3 head: `238fad3a8391642cdd78dcbdcd89b6d558bf4748`.
- Added `common/media/lua/client/ALifeNPCOverhaul/ALifePartyHUD.lua` caching for repeated `needWord` status resolution (250 ms, weak row keys) and repeated text-width measurements (bounded 512-entry cache).
- Added `tests/lua/test_alifepartyhud_cache.lua` and wired it into `.github/workflows/performance-patch-lua-check.yml`.
- GitHub Actions run `47432654155` completed successfully: changed Lua files parsed; fight-strip cache regression passed; Party HUD need-state cache regression passed.
- The Party HUD change has an intentional maximum 250 ms freshness window for hunger/thirst text; HP/injury alerts remain live. It reduces repeated UI-side work but does **not** establish that the logged 32–55 ms Party HUD function is solved. In particular, do not conflate the profiler's `ALifePartyHUD.lua:134` attribution with proof that the new need-status cache removes that exact cost.
- PR #3 is still draft; no in-game runtime test or save-copy comparison has been run.

### Required next engineering work
1. Do not install or merge based on static CI alone. Preserve the user's current save; any game test must use a verified copy.
2. Inspect `ALifeRuntime.tick` call graph and instrument/split its actual expensive subphases. The 661 ms OnTick attribution is a wrapper-level aggregate; find which internal phase consumed it before patching.
3. Inspect Residents `R.tick` and its scheduled Adopt/Manage/Stores work. Preserve the current cadence/behavior unless profiling proves the expensive operation and a resumable equivalent is regression-tested. Do not just lower NPC update frequency.
4. Correlate high-horde samples specifically (1,000 / 2,000 / 3,000 nearby/loaded zombies) with frame p50/p95/p99, >40 ms hitch count, Lua/GC/engine split, and A-Life function costs. The log_02 capture is insufficient for that acceptance test.
5. For PR #10, only continue if the historical Outpost hitch can be reproduced or the new internal telemetry confirms the same scheduled path is still expensive.
6. Keep PR #3 as the consolidated ALifeChatPlus UI branch; do not reopen PR #4. Keep PR #10 separate from the ALifeChatPlus changes.

### Handoff discipline
The next chat should start by reading this updated document, then inspect the current PR heads and latest log directory before making edits. Continue from these exact commits; do not recreate already-closed PRs or repeat the previous generic promise that a patch will feel faster.


---

## Continuation update — 2026-12-05 (post-handoff production-source audit)

### Repository state verified after the previous handoff
- main HEAD at inspection: d78e89070d364d157f07808789e1e8f1363c4ffc.
- That HEAD changes only this handoff document; it contains no new production-code optimization.
- PR #11 remains closed and unmerged. Its legacy Director.propose() path is not the scheduled proposeOpen() path.
- PR #10 remains open/draft and separate from the current Residents / Runtime investigation.
- No new PR was created during this audit. Do not describe this source review or the handoff update as a performance patch.

### Residents production paths inspected on main

1. ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua
   - R.tick(hours) is registered on Events.EveryOneMinute.
   - It captures B().data().bases once and reuses the base-list snapshot in both base loops.
   - It builds pendingByBase once after R.applyPending(nowMs), replacing the former per-base full scan of R.pending.
   - Complexity of that membership check is now O(B + P), rather than O(B × P), where B is bases and P is pending entries.
   - This is a valid algorithmic reduction already present on main, but the remaining callback still runs repairs, mode changes, Shifts, DayPlan, Felling, Stations, WorkActs, alarms, layout checks, pending application, resident lifecycle/wake/movement/arrival work and registry synchronization. Do not extrapolate the membership optimization to the entire R.tick cost.
   - R.tick still traverses bases in multiple phases and performs resident work in the same one-minute callback. No cadence reduction is approved.

2. ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Adopt.lua
   - A.tick() obtains resident lists for every base each minute.
   - It sorts the list of eligible bases for the rebuild schedule, processes a bounded number of due rebuild bases (five-game-minute schedule), then scans base resident lists for faction adoption with A.perTick = 4.
   - The listed actor record is deliberately re-read before adoption because profile rebuild may have changed the record revision. Do not reuse stale actor records to avoid reads.
   - Candidate cost: repeated all-base/all-resident list acquisition and schedule scans. No safe replacement was proven in this audit; a cursor or cached-list rewrite could change fairness, revision freshness, or adoption order.

3. ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Manage.lua
   - The ten-minute management pass is already staggered over successive one-minute events with a per-minute base budget and deterministic sorted base order.
   - A separate one-minute tickFetch callback still scans all bases and checks their sites. Do not assume the ten-minute scheduler bounds this separate callback.
   - Any further change must preserve weapon-fetch retries, job/training/weapon/top-up ordering, and the ten-game-minute per-base cadence.

4. ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Stores.lua
   - The ten-minute stores/quarters pass is already staggered over successive game minutes.
   - It shares one online-player position snapshot across all bases processed in the same minute.
   - It sorts the base list and checks due state each minute. No evidence yet shows that this scheduling overhead, rather than per-base stores work, dominates the 105.8 ms historical worst call.

### Runtime attribution status
- The log_02 661.0 ms attribution is to the OnTick wrapper in ALifeServerBootstrap.lua, not proof that the wrapper itself is expensive.
- The inspected ALifeRuntime.lua tick contains many subsystem and background calls. The next step is to inspect the exact timing/aggregation helpers and emit per-phase evidence for the same slow tick, not to reorder or skip subsystems.
- The Residents 125.1 / Adopt 113.6 / Manage 105.8 ms maxima came from a capture with only 1–2 zombies in the gameplay window. They are valid worst-call leads, not high-horde causal proof.

### Engineering decision — no speculative Residents PR
- No additional production code was changed in this audit.
- No new PR was opened because the source review did not isolate a safe, high-confidence hot operation whose removal can be proven without altering resident lifecycle or scheduling behavior.
- The existing pending-membership and base-list optimizations are already in main; duplicating them in another PR would be redundant.
- A production-path Residents regression test was not found at the guessed paths tests/lua/test_residents_server_tick.lua or tests/lua/test_residents_adopt.lua; both paths returned 404. Do not claim these tests exist.
- Before a new Residents patch: add focused instrumentation around R.tick phases and the separate Adopt / Manage-fetch / Stores callbacks; record calls, total, maximum and base/resident/pending counts. Keep instrumentation disabled or low-overhead by default.
- Then patch only the phase whose repeated work is confirmed. Add a regression harness that executes the production callback/module path and verifies resident movement, pending assignment, faction adoption, profile rebuild, jobs, fetch retries, stores, base expiry and event ordering.
- No change to save schema, NPC AI cadence, combat, awareness, movement, pathfinding, ZombieBuddy or Viewpoint is permitted.

### Next-chat starting point
1. Read this document and verify current main HEAD and PR #10 / #11 state again.
2. Inspect ALifeRuntime.lua timing helpers and the actual log_02 frame around 00:50:31; map the 661 ms callback into subsystem/phase costs.
3. Add narrow, opt-in Residents phase attribution before selecting a code optimization.
4. Do not open PR #12 unless the candidate has a calculated before/after work reduction, production-path regression coverage, and current-head CI.
5. Keep the existing save untouched. Any in-game A/B run must use a verified copy and the same B42.22.2 scenario.
