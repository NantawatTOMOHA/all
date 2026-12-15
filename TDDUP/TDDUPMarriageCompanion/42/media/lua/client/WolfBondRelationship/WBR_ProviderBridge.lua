pcall(require, "WolfBondRelationship/WBR_State")
WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.ProviderBridge = WolfBondRelationship.ProviderBridge or {}
local B = WolfBondRelationship.ProviderBridge
B.VERSION = "TDDUPMoodArcIntegration-v0.1-safe-shim"
function B.Status() return { loaded = true, safeShim = true, version = B.VERSION } end
return B
