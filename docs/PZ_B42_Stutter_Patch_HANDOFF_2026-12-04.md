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
Latest known commit before this handoff doc: `9ad1f58872d08ec3138acd75f3ccaff92c9adafa`
PR is open, draft, and was reported mergeable. It includes the PR #7 scratch-table changes plus a new change:
- `Perception.nearbyActors()` already calls `table.sort(found, Perception.nearerFirst)`.
- `Perception.findThreat()` previously sorted the same `hostiles` list again when it exceeded `maximumActorSightChecks`.
- Removed only the duplicate second sort. Candidate ordering, cap, filtering, and target choice are intended to remain unchanged.
- This removes one redundant O(n log n) sort for scans with a large hostile list. It is not proof of a measurable end-to-end improvement.

## Current code observations
File: `ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua`

1. `Perception.snapshotFor(now)` refreshes the zombie snapshot at a 200 ms cadence and iterates the full Cell zombie list when rebuilding it. This is a candidate hotspot; inspect call cadence, number of NPC callers, and profiler evidence before changing.
2. `Perception.nearbyActors()` currently allocates fresh `found` and `seen` tables per call, appends fresh result records in `offerNearby()`, and sorts the entire result. This is a candidate for careful reuse / bounded top-K selection, but first inspect every caller and lifetime contract. Do not return a reused list if callers can retain it or call recursively.
3. `Perception.findThreat()` creates a per-call `consider` closure. Avoid speculative closure rewrites unless profiling shows this is material.
4. Zombie shortlist is bounded by `maximumZombieCandidates` (default 48); sight-query budget is separately enforced. Do not silently change either.
5. `Perception.cellOrder()` builds/reuses an index order and preserves exact in-range candidates; do not change its semantics casually.

## Required next steps
1. Refresh PR #8 status and latest branch SHA; inspect Actions for the latest commit. Do not assume old CI results apply to new commits.
2. Inspect all call sites and contracts for `nearbyActors`, `offerNearby`, and `snapshotFor` before further optimization.
3. Prefer a safe, behavior-preserving optimization backed by source-level reasoning and tests. Add a targeted regression test where practical (same nearest-first output, same cap, same dedup behavior).
4. Keep PR #8 draft until Lua 5.1 CI passes and runtime tests are available.
5. Runtime benchmark on a copied save, same location/time/NPC count/settings, compare baseline and patched build at 0 / 1,000 / 2,000 / 3,000 zombies. Record average frame time, 99th percentile / spikes, GC if available, CPU time, and whether NPC perception/combat/follow/work remain functional.
6. Report exact modified files and commit hashes. Never claim the game was launched or runtime-tested unless actually done.

## Safety / compatibility
- Never test against the only copy of the user's save.
- Do not reintroduce the old incompatible PZ Optimization Java Agent build. User previously removed Workshop item 3805285544 after a revision mismatch.
- User's known runtime: Windows 11, Project Zomboid B42.22.2 revision `3d39148846`, Java 25; 32 GB RAM, RTX 4070, 13th-gen Intel CPU.
- User prefers exact PowerShell/file instructions and diagnosis-first changes, not broad mod-disable lists.
