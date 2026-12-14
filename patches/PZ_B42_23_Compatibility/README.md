# Project Zomboid B42.23.0 compatibility patch (draft)

This is a separate patch folder/branch. It does **not** edit Workshop files, the main branch, or the save.

## Evidence scope

Built from the four source snapshots already stored in `sutter_log/error_view`:

| Snapshot | SHA-1 blob |
|---|---|
| `ebb92b7e-BGD_Main.lua` | `11448a50973e8fa9f8bd8f6beca15e5df1b3e9f9` |
| `bcea1368-Viewpoint_Build.lua` | `ef1b9b658578388072dd54d9bd9af5318864e3c1` |
| `dba69107-VC_Construction.lua` | `91295b0ea80fb39a1058bf6ce0b5d856302cd136` |
| `abde3bfd-BridgeMain.lua` | `adf81903f0fab88e9869614a7b9782727d6c5245` |

## Changes

1. Guard `Events.OnDoTileBuilding2` before calling `.Add()` / `.Remove()` in Buildable Garage Doors, Viewpoint, and Project Viewpoint: Visible Construction. The public API name is retained; this patch does not assume it was renamed.
2. Remove the extra boolean argument from Bridge's `setInvisible` and `setGodMod` calls, matching the runtime error that these methods accept one argument in this build.

## Files

- `B42.23.0-compat.patch` — unified diff for manual application/review.
- `PATCH_STATUS.md` — what is fixed and what remains unverified.

## Important status

This is a **source patch draft**, not a tested in-game release. The event guards prevent nil-event indexing but do not invent a replacement event if the event is unavailable. Apply to a copied mod folder first, keep the originals as rollback, then verify in-game on a copied save. Do not merge this branch into `main` until runtime verification is complete.
