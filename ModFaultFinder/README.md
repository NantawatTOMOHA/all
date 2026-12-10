# Mod Fault Finder (Project Zomboid B42)

Target: Build 42.22.2. Read-only diagnostics. It does not edit saves, disable mods, patch gameplay callbacks, or alter game behavior.

## What it does

1. On game boot, prints a delimited inventory of active mod IDs to the normal log.
2. The companion PowerShell analyzer reads console.txt, groups repeated error stacks, extracts explicit (MOD:...) frames and Lua source locations, and resolves mod IDs / Workshop IDs by reading installed mod.info files.
3. Known dispatcher frames (ChadOptimizer, LuaDebugger, ModFaultFinder) are not automatically blamed when an originating mod frame is also present.
4. Java map-collision errors with no Lua owner frame are explicitly classified as un-attributed map/engine errors. It will not falsely name a map mod without coordinate or file evidence.

## Install

Copy ModFaultFinder/42 into:
%USERPROFILE%\Zomboid\mods\ModFaultFinder\42

Enable "Mod Fault Finder - B42" in the Mods menu, then start the affected save normally.

## Analyze

Run PowerShell:

    Set-ExecutionPolicy -Scope Process Bypass
    & "C:\path\to\ModFaultFinder\tools\Find-PZModFaults.ps1" -LogPath "$env:USERPROFILE\Zomboid\console.txt" -WorkshopRoot "D:\steam\steamapps\workshop\content\108600"

Default report:
%USERPROFILE%\Desktop\PZ_ModFaultFinder_Report.txt

## Attribution rules and limits

- MOD_FRAME_FOUND: an explicit mod frame exists in the stack; the first non-dispatcher frame is shown as the source candidate.
- MOD_FRAME_FOUND_BUT_NOT_IN_INSTALLED_INDEX: stack identifies a mod, but its current mod.info was not found under the supplied roots.
- DISPATCHER_ONLY_NO_ORIGIN_FRAME: only wrapper/dispatcher frames were found. No culprit is guessed.
- JAVA_MAP_COLLISION_NO_LUA_OWNER_IN_STACK: Java map collision stack has no Lua owner. It needs map-cell / map-file attribution; this report does not pretend otherwise.
- UNATTRIBUTED: insufficient evidence in the log.

A stack trace can identify the mod whose Lua file threw an exception. It cannot, by itself, prove that a different mod which registered or triggered that callback is innocent. Java engine exceptions and malformed/overlapping map data require separate map metadata analysis.

## Safety

The Lua bootstrap only reads the active-mod list and prints it. The PowerShell script only reads logs and mod.info files and writes a report. It does not change game files, mods, settings, or saves.
