# PZ_StutterEvidence

**Version:** 1.0.2  
**Target:** Project Zomboid Build 42 (client-side, single-player or client session)

A diagnostic-only mod intended to capture evidence around intermittent stutter. It does not change zombie counts, AI, combat, movement, game time, or save data.

## Install

Copy this folder into:

`%USERPROFILE%\Zomboid\mods\PZ_StutterEvidence\`

The resulting Lua file must be at:

`%USERPROFILE%\Zomboid\mods\PZ_StutterEvidence\42\media\lua\client\PZ_StutterEvidence.lua`

Enable **PZ Stutter Evidence** in the Mods menu and start the game.

## Output

CSV files are written under:

`%USERPROFILE%\Zomboid\Lua\PZ_StutterEvidence_<session>.csv`

The recorder attempts to capture:

- `FRAME_HITCH`: render callback interval at or above 33 ms (when `OnRenderTick` exists).
- `LOGIC_HITCH`: `OnTick` callback interval at or above 40 ms.
- `CONTEXT`: approximately once per second: player coordinates, moving flag, loaded zombie-list size, and Lua heap estimate.
- `SESSION_START`: recorder startup marker.

Rows are buffered and appended in batches. If the file writer is unavailable, the mod logs the failure and retries on a later flush. Missing game events are reported rather than causing a Lua indexing error.

## Important limitations

- This is an evidence recorder, not a stutter fix.
- `OnRenderTick` is only recorded if the running game exposes that event to client Lua.
- The loaded zombie count is the current cell's zombie-list size, not a total population count for the surrounding map.
- Lua heap is only the Lua garbage-collected heap estimate, not total Java/game memory.
- This source was reconstructed as a clean 1.0.2 implementation for this repository upload. It is not byte-for-byte the earlier local 1.0.1 file and has not yet been verified in the user's live game session.

## Troubleshooting

Search `console.txt` for `[PZ_StutterEvidence]`. A successful startup should report version 1.0.2 and the output filename. If the CSV cannot be opened, the console message will say so and the writer will retry.
