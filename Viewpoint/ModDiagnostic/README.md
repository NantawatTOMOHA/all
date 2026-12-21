# Viewpoint Mod Diagnostic 1.1

A separate, read-only Project Zomboid Build 42 companion mod. It does **not** replace or patch Viewpoint, and does not alter zombie, NPC, animation, or A-Life behavior.

## What 1.1 does

- Writes a startup report containing the game build, activated mod IDs, and Lua global function source ownership where exposed by Lua debug metadata.
- Periodically (every 900 ticks) attempts to read `console.txt` while the game is running.
- If it finds a Viewpoint-related stack marker (`BakedPoses`, `CharacterRate`, `ModelCapture`, or `viewpoint.models`) alongside an exception/error marker, it writes `ViewpointCrashReport.txt` with nearby log context.
- Extracts Workshop IDs only when a Workshop path is explicitly present in the captured stack/context.
- Lists active mod IDs separately and clearly labels them as **not proven culprits**.

## Critical limitations

This is a **best-effort Lua log monitor**, not a Java exception handler. A fatal JVM/process crash can terminate the game before the next polling interval or before the report is flushed. The game may also prevent Lua from reading the live console log; if so, the startup audit still works, but no crash capture is guaranteed.

A Java stack such as `BakedPoses.skinned -> CharacterRate -> ModelCapture` does not inherently contain the Workshop owner of the model/asset. In that case this tool reports the stack and active mod list but must say **UNCONFIRMED** rather than accusing a random active mod.

This Lua companion cannot inspect private Java fields (`BakedPoses.skins`, `modelData.size()`), instrument Viewpoint's Java call path, or enumerate every model/asset override. Exact asset attribution requires Java-side instrumentation and an asset-to-mod provenance scan. Those are not included or claimed as complete in 1.1.

## Install

1. Copy `ModDiagnostic` into `%UserProfile%\\Zomboid\\mods\\`.
2. Enable **Viewpoint Mod Diagnostic** in the Mods menu.
3. Keep Viewpoint, ZombieBuddy, and A-Life enabled normally.
4. Start the game. The startup report is `ViewpointModDiagnostic.txt`; detected exceptions are written to `ViewpointCrashReport.txt` in the Zomboid user output directory.

## Validation

- Source is guarded with `pcall` around optional APIs and file operations.
- Read-only: no gameplay systems are changed.
- Not yet runtime-tested inside Project Zomboid B42.23.0.
- Console-reader behavior and crash-capture timing must be verified in-game.
- No Java instrumentation or guaranteed Workshop attribution is included.
