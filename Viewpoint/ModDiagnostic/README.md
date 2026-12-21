# Viewpoint Mod Diagnostic 1.0

A separate, read-only Project Zomboid Build 42 companion mod. It does **not** replace or patch Viewpoint, does not alter zombie/NPC behavior, and does not disable A-Life.

## What 1.0 currently reports

- Activated mod IDs from the game's active-mod registry.
- Current Lua global function owners where Lua debug metadata exposes a source path.
- Game build and runtime mode.
- A plain-text report written as `ViewpointModDiagnostic.txt` in the game's Zomboid output directory.

## Important limits (not silently represented as features)

This release is a Lua-side diagnostic companion, **not** an instrumented Viewpoint Java build. It cannot reliably enumerate every asset load/override, identify the exact Workshop owner of every model, inspect private Java fields, or read `BakedPoses.skins` and `modelData.size()` from inside `Viewpoint.jar`.

The requested Java-side checks (skin/modelData bounds, duplicate model override provenance, NPC/animation/cache internals) require matching Viewpoint Java source or a buildable instrumentation interface. The repository contains the 36,787,842-byte Viewpoint.jar, but a binary jar alone is not sufficient evidence that private internals can safely be patched. 1.0 therefore reports this limitation rather than pretending those checks passed.

## Install

1. Copy the `ModDiagnostic` folder into `%UserProfile%\\Zomboid\\mods\\`.
2. Enable **Viewpoint Mod Diagnostic** in the Mods menu.
3. Start a test save. The report is generated on `OnGameStart`.
4. Find `ViewpointModDiagnostic.txt` in the Zomboid user folder.

Keep Viewpoint and ZombieBuddy enabled as usual. This companion does not require either mod and does not change their files.

## Files

- `common/mod.info`
- `42/media/lua/client/ViewpointModDiagnostic.lua`

## Validation status

- Source reviewed for guarded calls and read-only behavior.
- Not run inside Project Zomboid 42.23.0.
- No Java instrumentation or BakedPoses bounds validation is included in this 1.0 Lua release.
