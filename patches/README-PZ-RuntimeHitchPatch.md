# Project Zomboid B42.22.2 — A-Life Runtime Hitch Patch

This patch targets the measured A-Life hitch paths in the supplied profiler log. It updates **four ProjectALifeNPCs server Lua files** and does not touch save data, player data, sandbox settings, or other mods.

The installer is pinned to source commit `3210c2f8382aae5392251379715b142585c29d1e`. It verifies both the original Git blob hashes and the downloaded patch hashes. If the installed Workshop files are not exactly the expected base version, it stops before changing anything.

## Install

1. Close Project Zomboid.
2. Run a source/version check:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-RuntimeHitchPatch.ps1 -DryRun
```

3. If the dry run passes, install:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-RuntimeHitchPatch.ps1
```

The default Steam path includes `D:\steam\steamapps\workshop\content\108600`. For another Steam library, pass the Workshop root explicitly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-RuntimeHitchPatch.ps1 -WorkshopRoot "D:\steam\steamapps\workshop\content\108600" -DryRun
```

The installer requires exactly one copy of each target file, checks all four original hashes, downloads and checks all four patched files, and only then creates a Desktop backup and writes the patch. If a write fails, it restores every original file.

## Rollback

Use the backup path printed by the installer:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-RuntimeHitchPatch.ps1 -Rollback -RollbackPath "C:\Users\YOUR_USER\Desktop\PZ_RuntimeHitchPatch_Backup_YYYYMMDD_HHMMSS"
```

## What the patch changes

- **Outpost proposals:** reuse a compact registry proposal snapshot instead of rebuilding/iterating the full registry data repeatedly during one proposal.
- **IdleLife shelter:** replace the synchronous whole-building scan with the existing resumable `OutpostBuilder.probeBegin / probeStep / probeResult` path, capped at a 2 ms work budget per decision. The completed probe is reused for opening selection, boarding, and window dressing. Group-shell discovery is no longer repeated during every 600 ms hammer wait.
- **BodyLoot:** idle NPCs with no active loot action honor the existing 7–9.5 second scan cooldown before speech/fear checks. An NPC that is actively looting still checks danger every decision and still aborts immediately when threatened.

The shelter probe cache is runtime-only; it is not serialized into the save. No save migration is required. Steam Workshop updates can overwrite these local edits.

## Verification status

The Lua regression tests cover the cooldown behavior, the sliced/cached shelter probe, and the outpost proposal snapshot. The patch has **not yet been verified in a live game session**, so this is not a claim that every source of Stutter is solved. It targets the measured `outposts:propose` and `module:idleLife` hitch paths without disabling A-Life systems or reducing the zombie population.
