# Bridge (Stay With Me) — diagnostic probe performance patch

Target mod:
- Mod ID: `Bridge`
- Workshop ID: `3800989007`
- Upstream source: `rdflwr13/stay-with-me`
- Target file: `common/media/lua/client/BridgeMain.lua`

## Why this patch exists

The 2026-12-02 profiler totals attribute 2,264.5 ms to `BridgeMain.lua:10515` over 2,861 calls, with a 259.2 ms worst call. The upstream source currently sets:

```lua
Bridge.probe = Bridge.probe ~= false
```

That enables the per-zombie diagnostic probe by default. The `timedZombieUpdate` wrapper then calls `getTimestampMs()` twice for every `OnZombieUpdate`, even though the timing is diagnostic and does not affect companion behavior.

The local patch:
1. Changes the default to opt-in: `Bridge.probe = Bridge.probe == true`.
2. Adds a fast path that calls `Bridge.onZombieUpdate(z)` directly when the probe is disabled.
3. Preserves the original timing path when `Bridge.probe` is explicitly set to `true`.

This is a diagnostics-only change. It does not change the companion's AI, target selection, movement, combat, or schedules.

## Apply on a test copy first

Run PowerShell from the repository root. Pass the **Bridge mod root folder**, not the path to `BridgeMain.lua`:

```powershell
$bridge = "D:\steam\steamapps\workshop\content\108600\3800989007\mods\Bridge"

.`patches\Bridge\Apply-BridgeProbePatch.ps1 -ModPath $bridge -Action Status
.`patches\Bridge\Apply-BridgeProbePatch.ps1 -ModPath $bridge -Action Apply
.`patches\Bridge\Apply-BridgeProbePatch.ps1 -ModPath $bridge -Action Status
```

If Steam uses a different library folder, change `$bridge` to the actual Workshop path. The script refuses to modify the file unless both expected source blocks match exactly.

## Rollback

```powershell
.`patches\Bridge\Apply-BridgeProbePatch.ps1 -ModPath $bridge -Action Rollback
```

The original file is saved beside `BridgeMain.lua` as `BridgeMain.lua.pre-stutterpatch.bak`. Rollback restores that exact backup and leaves it in place.

## Validation

- Run on a copied save before the main save.
- Verify the companion still follows, fights, talks, changes outfits, and returns home.
- Confirm no `probe zupd` diagnostic lines are emitted while the probe is off.
- Compare the same route and horde benchmark before/after using frame-time spikes, not average FPS alone.

Do not treat this patch as proof that the Bridge AI itself is free of expensive paths. The 259.2 ms maximum includes the complete `Bridge.onZombieUpdate` call; a separate targeted profile with `Bridge.probe=true` is needed to identify its internal cost.
