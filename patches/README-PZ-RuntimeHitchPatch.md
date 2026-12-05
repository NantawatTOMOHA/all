# Project Zomboid B42.22.2 — A-Life Runtime Hitch Patch

This patch targets the measured A-Life and Party HUD hitch paths in the supplied profiler logs. It updates **five required ProjectALifeNPCs server Lua files** and, when the ALifeChatPlus Workshop file is present, also patches **one optional Party HUD client Lua file**. It does not touch save data, player data, sandbox settings, or zombie/NPC simulation settings.

The installer is pinned to source commit `021c89e7f79a36b94b439f7430b72607c693278a`. It verifies both the original Git blob hashes and the downloaded patch hashes. If the installed Workshop files are not exactly the expected base version, it stops before changing anything.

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

The installer requires exactly one copy of each required target, verifies all original hashes, downloads and verifies every detected patch file, and only then creates a Desktop backup and writes the patch. The ALifeChatPlus Party HUD file is optional: if that mod is not installed it is skipped; if more than one copy is found or its source hash differs, the installer stops before changing anything. If a write fails, it restores every original file.

## Rollback

Use the backup path printed by the installer:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-RuntimeHitchPatch.ps1 -Rollback -RollbackPath "C:\Users\YOUR_USER\Desktop\PZ_RuntimeHitchPatch_Backup_YYYYMMDD_HHMMSS"
```

## What the patch changes

- **Outpost proposals:** reuse a compact registry proposal snapshot instead of rebuilding/iterating the full registry data repeatedly during one proposal.
- **IdleLife shelter:** replace the synchronous whole-building scan with the existing resumable `OutpostBuilder.probeBegin / probeStep / probeResult` path, capped at a 2 ms work budget per decision. The completed probe is reused for opening selection, boarding, and window dressing. Group-shell discovery is no longer repeated during every 600 ms hammer wait.
- **BodyLoot:** idle NPCs with no active loot action honor the existing 7–9.5 second scan cooldown before speech/fear checks. An NPC that is actively looting still checks danger every decision and still aborts immediately when threatened.
- **Zombie threat selection:** build the 8-tile spatial buckets during the existing zombie snapshot pass, visit cells in increasing lower-bound distance, and stop only when no remaining cell can contain a candidate closer than the current 48th nearest. The shortlist remains exact; this does not cap zombie counts or disable threat detection.
- **Party HUD (optional):** share one mouse-position sample and one font-height result across all buttons in a render; cache party-cap/player lookup and preferences for 250 ms, and cache static translations for the session. UI drawing is not throttled and button behavior is unchanged.

The shelter probe cache is runtime-only; it is not serialized into the save. No save migration is required. Steam Workshop updates can overwrite these local edits.

## Verification status

The Lua regression tests cover the BodyLoot cooldown, sliced/cached shelter probe, outpost proposal snapshot, exact nearest-48 dense-horde cell pruning, and Party HUD per-frame UI bridge caches. CI also validates the PowerShell Git-blob hash routine and runs the installer in dry-run mode against exact baseline Workshop fixtures. The patch has **not yet been verified in a live game session**, so this is not a claim that every source of Stutter is solved. It targets the measured `outposts:propose` and `module:idleLife` hitch paths without disabling A-Life systems or reducing the zombie population.
