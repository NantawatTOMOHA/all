pcall(require, "WolfBondRelationship/WBR_State")
pcall(require, "WolfBondRelationship/WBR_Scorer")
pcall(require, "WolfBondRelationship/WBR_Gatekeeper")
WolfBondRelationship = WolfBondRelationship or {}
WolfBondRelationship.Bootstrap = WolfBondRelationship.Bootstrap or {}
local B = WolfBondRelationship.Bootstrap
B.VERSION = "HF56-intimacy-gate-lifecycle-owner"
function B.Status()
    local gate = WolfBondRelationship and WolfBondRelationship.Gatekeeper or nil
    return { loaded=true, version=B.VERSION, gateLoaded=gate~=nil, gateHooked=gate and gate.playbackHooked==true or false }
end
return B
