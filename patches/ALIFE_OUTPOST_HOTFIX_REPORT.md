# B42.22.2 A-Life Outpost proposal hot-path patch

Base: `d72fa956c14bb57b4aef0108a4b18c24ba01b561` (the 2026-11-30 profiler/log snapshot in the repository at patch creation).
Patch branch: `perf/alife-outpost-proposal-hotpath-2026-12-01`.

## Evidence and scope

The supplied whole-session profiler totals report:
- `ProjectALifeNPCs`: 7,175,784.4 ms across 29,501,727 calls; worst 5,404.4 ms.
- `ALifeHandlers.lua:283`: 3,186,924.7 ms across 6,438,844 calls; worst 227.0 ms.
- `ALifeServerBootstrap.lua:53`: 2,387,755.2 ms across 97,041 calls; worst 1,191.9 ms.
- `ALifeCorpseAnimal.lua:260`: 583,367.3 ms across 97,041 calls; worst 196.4 ms.
- `PRPGE_Tick.lua:29`: 678,511.0 ms across 97,041 calls; worst 152.2 ms.
- The associated console capture separately records Outpost proposal spikes around 672–703 ms, with `proposeOpen` / `diag:proposeOpen` dominating those individual spikes.

These figures are inclusive call-site/callback timings, not proof that dispatcher overhead alone caused the time. The outpost proposal trace is the specific hotspot this patch targets. The available capture does not provide a complete, independently verifiable matched pair of populated-area and empty-area logs, so this patch does not claim a measured zombie-density delta.

## Changes

### `ALifeOutpostDirector.lua`
- `Director.hasHolder` accepts a proposal-local context.
- The faction site-count snapshot is computed once on the first uncached holder check and shared across the remaining preset checks in that proposal.
- Uses `FactionSpawnRules.anyPick` whenever available. Its source documents that it is equivalent to checking whether `pickList` is nonempty, but short-circuits at the first qualifying faction and avoids constructing/weighting a complete candidate list.
- Retains `pickList` as a compatibility fallback.
- Reorders eligibility checks so presets that are placeholders/manual-only, outside their day range, rejected by the caller, or rotation-ineligible do not trigger compound registry scans.
- Computes the compound count at most once per proposal when an otherwise eligible compound preset is encountered.
- Computes each eligible preset's weight once and reuses it for total and weighted selection.

### `ALifeOutpostHolderDiag.lua`
- Uses the same short-circuit `anyPick` test where available.
- Shares one faction-site count snapshot across the diagnostic holder checks.
- Retains the original full-list fallback for older rule modules.

## Behavior intentionally preserved

- No change to the 100 ms Runtime tick cadence, handler registration/order, or event callback cadence.
- No global A-Life throttling, no change to NPC decision budgets, zombie count, zombie AI, NPC movement, combat, recruitment, persistence, or save data.
- No outpost generation chance, preset weights, faction rules, or placement rules intentionally changed.
- Head icons, off-screen arrows, and RTS orders are unaffected by this separate server-side patch.
- The existing hourly holder-result cache remains as it was; this patch does not broaden its lifetime.

## Why this is not a complete A-Life fix

The capture shows other expensive areas (client overlay painters, health/party UI, runtime callbacks, and other mods). Runtime tick and handler timing include invoked subsystem work. Blindly slowing handlers or changing callback order risks delayed shooting, grenade fuse progression, movement, orders, and persistence. Those are not safe changes without per-callback evidence.

The user also reported delayed/failed weapon fire and delayed grenade detonation under large hordes. A stalled main game thread can plausibly delay these actions, but the present data does not prove the outpost code alone causes them. The profiler includes a large isolated `ViewpointAdvancedThrowables/VAT_Server.lua:454` maximum; that source is outside this repository, so it is not modified here.

## Installer and rollback

Run `Install-PZ-A-Life-OutpostHotfix.ps1 -DryRun` first, then run without `-DryRun`. The installer finds exactly one matching B42.20 source file for each target, verifies downloaded markers, backs up both originals with a manifest, and restores originals automatically if a write fails. Roll back with `-Rollback -RollbackPath <backup-folder>`.

## Validation status

- Source changes and target paths reviewed against the repository.
- No Lua interpreter/parser is available in this environment, so this is not a compiled/syntax-validated artifact.
- PowerShell installer has not been executed on the user's PC.
- No in-game B42.22.2 A/B test has been performed. Treat as a reversible candidate, not a proven performance win.

## Acceptance test

1. Back up the save and both installed Lua files. Close the game before installation.
2. Run DryRun, then install. Keep the same mod list and do not combine with unrelated mod updates.
3. Use the same save and repeat the same route/scenario for at least five minutes in a high-zombie area and five minutes in a low/empty area. Keep profiler settings identical.
4. Compare per-minute (not just whole-run totals): >40 ms and >50 ms hitch counts, worst frame, Outposts `proposeOpen` and `diag:proposeOpen` maxima/averages, `Rules.pickList/anyPick` call counts if instrumented, `Runtime.tick`, handler callback attribution, and zeds/chunks/corpse counts.
5. Check that NPCs still recruit, move, fight, obey RTS orders, persist after save/reload, and that head icons/arrows remain visible. Check firearm response and grenade fuse timing.
6. If outpost spikes fall but weapon/grenade delays remain, continue tracing the named non-outpost callbacks rather than lowering global tick frequency.
