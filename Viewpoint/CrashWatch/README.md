# Viewpoint Crash Watch / Root Cause Diagnostic 1.1

A standalone Windows PowerShell diagnostic for Project Zomboid Build 42. It does not modify Viewpoint, saves, active mods, zombie counts, NPCs, ZombieBuddy, or A-Life.

## Files

- ViewpointCrashWatch.ps1 — original 1.0 process-exit watcher.
- ViewpointRootCauseDiagnostic.ps1 — 1.1 evidence classifier and report generator.

## Run

Start this before launching Project Zomboid, or while the game is already running. Keep the PowerShell window open until the game exits.

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ViewpointRootCauseDiagnostic.ps1

Default paths:

- Input: %USERPROFILE%\Zomboid\console.txt
- Text report: %USERPROFILE%\Zomboid\ViewpointRootCauseReport.txt
- Structured report: %USERPROFILE%\Zomboid\ViewpointRootCauseReport.json

Optional paths:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ViewpointRootCauseDiagnostic.ps1 -ConsolePath "C:\Users\USER\Zomboid\console.txt" -OutputPath "C:\Users\USER\Zomboid\ViewpointRootCauseReport.txt"

## Evidence levels

- CONFIRMED: directly present in the captured log, such as the exception, stack frame, or array bounds.
- CORRELATED: a nearby model/companion/spawn/asset clue exists, but the same Entity has not been proven.
- TRACE: a mod stack label or Workshop path appears in context; this is provenance evidence, not proof of causation.
- ROOT_CAUSE_STATUS deliberately remains NOT_CONFIRMED unless exact model/entity/provenance evidence is available.

## Important limitation

This is a log-side diagnostic, not a JVM instrumentation agent. It cannot read private fields inside Viewpoint.jar, discover an Entity ID or skin-array contents if Viewpoint does not log them, or prove which mod created a model. Definitive attribution requires a Java-side diagnostic hook immediately before the failing array write to emit Entity identity, model/script name, skin count, array capacity, and asset provenance. Those values must then be matched to the actual mod script/asset owner and confirmed with controlled A/B reproduction.

The tool does not disable Baked Poses, NPCs, zombies, or any mod.

## Validation status

Static review only. It has not been executed against a live Windows / Project Zomboid process in this environment. Test it on the next B42.23.0 run that reproduces the Viewpoint error and provide both generated reports plus the matching console.txt.
