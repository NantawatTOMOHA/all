pcall(require, "WolfBondRelationship/WBR_State")
WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.KnoxDiseaseBridge = WolfBondRelationship.KnoxDiseaseBridge or {}
local B = WolfBondRelationship.KnoxDiseaseBridge
B.VERSION = "TDDUPMoodArcIntegration-v0.1-safe-shim"
function B.Status() return { loaded = true, safeShim = true, version = B.VERSION } end
return B
