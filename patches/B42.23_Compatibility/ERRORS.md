# Error evidence and acceptance criteria

1. Buildable Garage Doors — investigate unavailable event registration at BGD_Main.lua:22 using the actual B42.23 event API; preserve initialization.
2. Viewpoint — repair event removal at Viewpoint_Build.lua:241; preserve Viewpoint behavior.
3. Visible Construction — repair event lifecycle at VC_Construction.lua:507; preserve construction visibility.
4. Stay With Me — inspect Java calls at BridgeMain.lua:905 and 997. B42.23 reports one expected argument but two supplied. Confirm exposed signatures before editing; preserve zombie-body hiding and humanization.
5. Wolf Companion — replace unsupported Java save(IsoPlayer, String) at WolfCompanion_Recruitment.lua:107/390 with a B42.23-supported persistence method. Preserve recruited-member data and load compatibility; never delete existing member files during migration.

## Validation gates

- Source audit identifies active Workshop copies and records SHA-256.
- Lua syntax check passes for changed Lua files.
- Java/JAR compatibility checked against B42.23 runtime if Java code changes.
- Installer backs up targets and refuses unknown hashes or ambiguous matches.
- Test on a copied save; verify core features and confirm errors #1–8 do not recur.
- Do not mark fixed until an actual in-game B42.23 log confirms it.
