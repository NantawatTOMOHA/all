pcall(require, "WolfBondRelationship/WBR_State")
WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.FamilyStateBridge = WolfBondRelationship.FamilyStateBridge or {}
local B = WolfBondRelationship.FamilyStateBridge
B.VERSION = "TDDUPMoodArcIntegration-v0.1-safe-shim"
function B.Status() return { loaded = true, safeShim = true, version = B.VERSION } end
return B
