-- TDDUP Companion Core split shim.
-- Runtime logic now lives in TDDUPCompanionCore_00_* through TDDUPCompanionCore_99_* so each Lua chunk stays below PZ/Kahlua local limits.
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
