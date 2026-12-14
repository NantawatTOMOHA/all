# Patch status

- [x] Separate Git branch created from `main`.
- [x] Patch directory committed separately from the original mod/source snapshots.
- [x] Buildable Garage Doors event registration guarded.
- [x] Viewpoint event removal/registration guarded.
- [x] Visible Construction event removal/registration guarded.
- [x] Bridge `setInvisible` changed from two arguments to one.
- [x] All five identified Bridge `setGodMod` calls changed from two arguments to one.
- [ ] Lua syntax check against the exact installed mod versions.
- [ ] Confirm the event object exists (or safely skips) in B42.23.0 at runtime.
- [ ] In-game test with the user's active mod stack and a copied save.

No Workshop files or save files are changed by this repository patch.


## Installer package added

A reversible Windows PowerShell installer is now available in `Installer/`:
- `Install-PZ-B42.23-Compatibility.ps1`
- `README.md`
- `STATUS.md`

It locates the four owning Workshop files, preflights exact source snippets, backs up originals, applies the edits, and supports Verify and Rollback. It is not a standalone loadable Lua mod because the reported faults occur inside the owning mods before a separate compatibility mod can safely intercept them.

Still untested on the user's machine and in-game.