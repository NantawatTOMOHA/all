# Project Zomboid B42.23 Compatibility Workbench

Target: 42.23.0 (bda9fe80f6), single-player.

Tracks the eight errors supplied in Pasted text(20261214-184239).txt and provides a safe source collector.

| Errors | Mod | File / line | Failure |
|---|---|---|---|
| #1 | [B42] Buildable Garage Doors | BGD_Main.lua:22 | Add indexed on nil |
| #2 | Viewpoint | Viewpoint_Build.lua:241 | Remove indexed on nil |
| #3 | Project Viewpoint: Visible Construction | VC_Construction.lua:507 | Remove indexed on nil |
| #4–6 | Stay With Me | BridgeMain.lua:905, 997 | Java call expects 1 argument, receives 2 |
| #7–8 | Till Death Do Us Part - Family | WolfCompanion_Recruitment.lua:107,390 | no matching Java save() overload |

Chad Optimizer appears in some call stacks as a scheduler/wrapper; the log alone does not prove it caused these failures.

## Safe next step

Run Collect-B42.23-Sources.ps1 in Windows PowerShell 5.1. It only reads Workshop/user mod folders and copies the named source files into a timestamped review folder under Downloads. It does not edit installed mods, touch saves, or disable mods.

## Patch status

This is a source-audit workbench, NOT a verified compatibility patch. The supplied log has stack traces but not the source around failing lines. Exact source files and B42.23 Java signatures are needed before making safe edits. Wolf Companion member data must be preserved during any save migration. No fix is claimed until an in-game B42.23 log verifies it.
