# Project Zomboid B42.22.2 — Stutter Patch Bundle

This is a single-run, reversible patch bundle for the A-Life workload measured in the 2026-11-30 profiler capture.

## Included changes

### ProjectALifeNPCs
- `ALifeCorpseAnimal.lua`: preserves the existing one-frame scan as a rollback path and adds a 12-animal-per-OnTick sliced scan. It re-fetches the current Java animal list each frame instead of retaining Java animal objects across frames.
- `ALifeExperiments.lua`: adds the `corpseanimal_slice` feature gate.

### ALifeChatPlus
- `ALifeFx.lua`: removes the temporary per-painter profiler from the overlay hot path and checks screen dimensions every 500 ms rather than every render frame.
- `ALifeFxGlyphs.lua`: caches world-to-screen/head-glyph data for 100 ms while drawing each UI frame.
- `ALifeFxArrows.lua`: caches off-screen arrow projections for 100 ms while keeping arrow drawing and hover labels live.
- `ALifeFxFight.lua`: caches party-presence checks for 500 ms.

Head icons, off-screen arrows, and RTS orders are retained. No save files, NPC records, combat logic, movement logic, or zombie AI decisions are modified.

## Installer

Run PowerShell 5.1 from the folder containing the script:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-StutterPatch.ps1 -DryRun
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-StutterPatch.ps1
```

The installer:
1. Requires the game to be closed.
2. Locates the exact A-Life 42.20 source paths and the ALifeChatPlus overlay files under the Project Zomboid Workshop root.
3. Stops if a target is missing or ambiguous.
4. Downloads and verifies all six patch files before changing any installed file.
5. Backs up all originals to a timestamped Desktop folder.
6. Writes all six files; if a write fails, it restores the originals.

If Steam is installed elsewhere, pass `-WorkshopRoot` with the full `steamapps\workshop\content\108600` path.

## Rollback

Use the backup folder printed by the installer:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-StutterPatch.ps1 -Rollback -RollbackPath "C:\Users\YOUR_USER\Desktop\PZ_StutterPatch_Backup_YYYYMMDD_HHMMSS"
```

## Detailed review report

See [`STUTTER_PATCH_REPORT.md`](./STUTTER_PATCH_REPORT.md) for the profiler findings, exact installed-file list, why the Runtime/Handlers loop is not blindly throttled, and the B42.22.2 acceptance test.

## Validation status and limits

- Source files and pinned patch commits were checked against the GitHub repositories.
- The installer has not been executed on the user's PC, and the game has not been runtime-tested on B42.22.2 in this environment.
- The profiler's larger `Runtime.tick` and `ALifeHandlers` totals are not patched by blindly changing event cadence. The existing runtime already has subsystem timing, spread budgeting, and sampled handler profiling. Changing those event schedules without identifying the specific expensive callback could change NPC behavior or delay gameplay events.
- Therefore this bundle targets the demonstrated overlay and animal-scan work without claiming that every source of stutter is eliminated. Compare the same save/scenario and profiler capture after installation before further runtime changes.
