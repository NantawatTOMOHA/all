# Project Zomboid Bone Compatibility investigation

This branch adds a conservative GLB audit utility. It does not alter Workshop files,
save data, skeleton nodes, animation tracks, vertex weights, or game configuration.

## Why this is not yet an installable compatibility mod

The repository audit CSV shows:
- Workshop 2684285534 (Spongie Clothing): 54 GLB files, GLB_JSON_PARSED, zero invalid skin-joint indices.
- Workshop 2812326159 (SpongieOpenJackets_Base): 45 GLB files, GLB_JSON_PARSED, zero invalid skin-joint indices.
- Workshop 3803984183 (ProjectALifeNPCs): 833 audited rows in the detailed CSV; many are animation .x files. The CSV's Body/Nub token hits are not proof that those names are missing at runtime.
- Workshop 3812702301 (ViewpointAdvancedMovement): 95 audited rows; likewise, token hits alone do not prove a runtime failure.

The 1,377 "Could not find bone index" messages and 116 "skinningData is null"
messages must be correlated to exact loaded asset paths before changing assets.
A blanket deletion of Body, Prop, or Nub nodes would risk animation/weapon/cloth behavior.

## Run

```powershell
py -3 .\PZ-BoneCompatibility-Audit.py "D:\steam\steamapps\workshop\content\108600" --out "$env:USERPROFILE\Desktop\PZ_BoneCompatibility_Audit"
```

The report is written to BoneCompatibility_Audit.json. The script is audit-only by
design; `--patch` currently records candidates but will not write modified assets.
Do not treat this as a completed fix. It is a repeatable validation tool while the
actual runtime asset-to-error mapping is established.
