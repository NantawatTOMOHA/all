# A-Life Outpost proposal hot-path hotfix (B42.22.2)

This is a separate, reversible server-side optimization for the repeated `OutpostDirector.proposeOpen` spike seen in the 2026-11-30 console capture.

## Install

Close Project Zomboid first. From the directory containing this script, run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-A-Life-OutpostHotfix.ps1 -DryRun
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-A-Life-OutpostHotfix.ps1
```

If Steam is installed elsewhere, pass the full Workshop root:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-A-Life-OutpostHotfix.ps1 -WorkshopRoot "D:\steam\steamapps\workshop\content\108600" -DryRun
```

The installer requires exactly one matching copy of each B42.20 target, downloads and checks both patched files before writing, backs up the originals to a timestamped Desktop folder, and writes a rollback manifest. If a write fails, it restores both originals.

## Rollback

Use the backup path printed by the installer:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-PZ-A-Life-OutpostHotfix.ps1 -Rollback -RollbackPath "C:\Users\YOUR_USER\Desktop\PZ_ALifeOutpostHotfix_Backup_YYYYMMDD_HHMMSS"
```

## What it changes

- Shares the faction-site count snapshot across holder checks within one proposal.
- Uses the existing short-circuit `FactionSpawnRules.anyPick` instead of allocating a full weighted candidate list for a yes/no holder test.
- Avoids compound registry scans for presets that fail earlier eligibility checks.
- Counts compound sites once per proposal and computes each candidate weight once.
- Uses the same short-circuit path in the holder diagnostic, with a compatibility fallback.

It does not throttle A-Life globally or alter combat, movement, zombie AI, persistence, save data, recruitment, or event ordering.

See [ALIFE_OUTPOST_HOTFIX_REPORT.md](./ALIFE_OUTPOST_HOTFIX_REPORT.md) for evidence, limitations, and the exact A/B acceptance test. This patch has not been run in-game; it is a reversible candidate.
