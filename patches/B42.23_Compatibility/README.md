# Project Zomboid B42.23 Compatibility Patch

Target: B42.23.0 (bda9fe80f6), single-player. This folder now contains a targeted event-hook patch overlay based on the source audit ZIP.

## Patched files
- Buildable Garage Doors (Workshop 3727753275): safely resolves/creates OnDoTileBuilding2 before callback registration and checks the cursor before helper access.
- Viewpoint (Workshop 3809306528): safely resolves OnDoTileBuilding2 before Remove/Add.
- Project Viewpoint: Visible Construction (Workshop 3815631078): safely resolves OnDoTileBuilding2 before replacing the vanilla callback.

## Verified, not changed
- Bridge (Workshop 3800989007): the collected 42.23 file already uses one argument for setInvisible and setGodMod, matching the current Java signatures. The 42.22 copy still has the older two-argument calls; the installer does not overwrite the 42.22 folder.
- Till Death Do Us Part - Family (Workshop 3723942896): the uploaded source calls save(String). The current public IsoPlayer API documents save(String), but the uploaded audit does not include the registration/runtime code needed to identify why the failing runtime object lacks that overload. This item remains unresolved; the patch deliberately does not mask the failure or replace it with save() (which could target the wrong save file).

## Install
Extract the ZIP, open PowerShell in the extracted patch folder, and run:
`Set-ExecutionPolicy -Scope Process Bypass -Force`
`./Install-B42.23-Compatibility.ps1 -Action Install`

The installer backs up original files under %USERPROFILE%\Zomboid\B42.23_Compatibility_Backup_<timestamp>. It does not modify saves or disable mods.

## Rollback
`./Install-B42.23-Compatibility.ps1 -Action Rollback -BackupPath "<backup folder>"`

## Validation
Static structural checks confirm the three patched files no longer directly dereference Events.OnDoTileBuilding2 for Add/Remove and instead use a guarded resolver. ZIP integrity was verified. No in-game runtime test is claimed because the game runtime is not available here.