# Viewpoint Crash Watch 1.0

A standalone Windows PowerShell watcher for Project Zomboid Build 42. It is separate from Viewpoint and from the in-game Lua Mod Diagnostic.

## What it does

1. Waits for (or attaches to) ProjectZomboid64 / ProjectZomboid.
2. Waits until that game process exits, then allows the console log to flush.
3. Scans console.txt for Viewpoint stack markers: BakedPoses, CharacterRate, ModelCapture, and viewpoint.models.
4. Captures surrounding exception/stack context into ViewpointCrashReport.txt.
5. Looks for explicit Steam Workshop content paths in that crash context, extracts the Workshop ID, and tries to resolve the mod's mod.info name/id from the local Workshop folder.

## Run

Open PowerShell in this folder and run:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ViewpointCrashWatch.ps1

Default paths:

- Input: %USERPROFILE%\Zomboid\console.txt
- Output: %USERPROFILE%\Zomboid\ViewpointCrashReport.txt

If the game is already running, the watcher attaches to its process. Otherwise, leave the watcher open; it waits for the game to start.

Optional explicit paths / PID:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ViewpointCrashWatch.ps1 -ConsolePath "C:\Users\USER\Zomboid\console.txt" -OutputPath "C:\Users\USER\Zomboid\ViewpointCrashReport.txt"

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ViewpointCrashWatch.ps1 -ProcessId 12345

## What attribution means

- If a Workshop path is present in the exception context, the report prints its Workshop ID and attempts to resolve name= and id= from that local mod's mod.info.
- If no Workshop path appears in the captured context, the report explicitly says UNCONFIRMED. A Java frame such as BakedPoses.skinned does not itself identify the asset owner.
- A path in the stack is provenance evidence, but still needs to be checked against the failing model/asset before declaring root cause. Multiple IDs may appear.

## Limits

This script does not hook the JVM, prevent a crash, patch Viewpoint.jar, inspect private Java fields, or identify assets whose paths are absent from the log. It reads the log after the game process exits, so it can report a fatal process exit as long as console.txt was flushed and retained. If the process is force-killed or the log is rotated/truncated, evidence may be incomplete.

The script does not change saves, game settings, zombie counts, NPCs, animations, ZombieBuddy, or A-Life behavior.

## Validation status

Static review only. It has not been executed against a live Project Zomboid B42.23.0 crash in this environment. Attach the generated report and matching console.txt when testing so detection and attribution can be verified against the actual crash format.
