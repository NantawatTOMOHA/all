# PZ B42.23.0 Compatibility Installer

**This is a source-patch installer, not a loadable in-game Lua mod.** The faults originate inside the owning Workshop mods; a separate Lua mod cannot reliably repair their event registration and Java method signatures before those files execute.

## Install (Windows PowerShell 5.1)

1. Close Project Zomboid.
2. Extract this folder.
3. Run these commands in PowerShell:

    Set-ExecutionPolicy -Scope Process Bypass
    cd "$env:USERPROFILE\Downloads\PZ_B42_23_Compatibility\Installer"
    .\Install-PZ-B42.23-Compatibility.ps1 -Action Install

Default Workshop root: D:\steam\steamapps\workshop\content\108600. If yours differs, pass -WorkshopRoot "X:\path\to\108600".

The script preflights all four files before writing, requires exactly one matching file per mod, and validates exact source snippets. Timestamped backups and a manifest are saved under:
%USERPROFILE%\Zomboid\B42_23_Compatibility_Backups\<timestamp>

## Verify

    .\Install-PZ-B42.23-Compatibility.ps1 -Action Verify

## Rollback

Use the exact backup folder printed by Install:

    .\Install-PZ-B42.23-Compatibility.ps1 -Action Rollback -BackupPath "$env:USERPROFILE\Zomboid\B42_23_Compatibility_Backups\YYYYMMDD_HHMMSS"

## Scope and caveats

- Targets: Buildable Garage Doors, Viewpoint, Project Viewpoint: Visible Construction, Stay With Me.
- No save data is read or modified.
- No zombie/NPC count or AI behavior is changed.
- Workshop source files are edited in place, with byte-for-byte backups. Steam may overwrite edits after a Workshop update.
- Chad Optimizer is not modified; a wrapper in a stack trace is not proof it is the root cause.
- Not yet run against the user's local Workshop installation or tested in-game. If a target is missing, duplicated, or has different source text, the script stops before modifying files.
