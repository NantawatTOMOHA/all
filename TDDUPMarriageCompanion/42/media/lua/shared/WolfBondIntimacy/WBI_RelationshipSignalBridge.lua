
-- WolfBond Intimacy Platform -> Relationship/Family signal bridge.
-- Functional gateway version: reports active animation capability and delegates
-- actual desire/hygiene consent gates to WolfBondRelationship.Gatekeeper hooks.

require "WolfBondIntimacy/WBI_Init"

WolfBondIntimacy.RelationshipSignalBridge = WolfBondIntimacy.RelationshipSignalBridge or {}
local Bridge = WolfBondIntimacy.RelationshipSignalBridge
Bridge.version = "v0.2-functional-family-signal-bridge"

local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return fallback
end

function Bridge.GetSignals(actor)
    if not actor or not actor.getModData then return nil end
    local md = safe(function() return actor:getModData() end, nil)
    return md and (md.WolfBondFamilySignals or md.WolfBondRelationshipSignals) or nil
end

function Bridge.GetRelationshipContext(actor, partner)
    local signals = Bridge.GetSignals(actor)
    local relationship = nil
    local canPlay = WolfBondIntimacy and WolfBondIntimacy.IsEnabled and WolfBondIntimacy.IsEnabled() == true

    if WolfBondRelationship and WolfBondRelationship.FamilyStateBridge and WolfBondRelationship.FamilyStateBridge.ExportForPair then
        relationship = safe(function() return WolfBondRelationship.FamilyStateBridge.ExportForPair(actor, partner) end, nil)
    end

    return {
        version = Bridge.version,
        apiOnly = false,
        animationEnabled = WolfBondIntimacy.AnimationEnabled == true,
        assetsEnabled = WolfBondIntimacy.AssetsEnabled == true,
        familySignals = signals,
        relationship = relationship,
        canPlayScene = canPlay,
    }
end

function Bridge.CanPlayScene(actor, partner)
    if WolfBondIntimacy and WolfBondIntimacy.IsEnabled and not WolfBondIntimacy.IsEnabled() then
        return false, WolfBondIntimacy.State and WolfBondIntimacy.State.lastBlockedReason or "disabled"
    end
    return true, "functional_gateway_ready"
end

WolfBondIntimacy.GetRelationshipContext = Bridge.GetRelationshipContext
WolfBondIntimacy.CanPlayScene = Bridge.CanPlayScene

print("[WolfBondIntimacyPlatform] relationship signal bridge loaded " .. tostring(Bridge.version))
return Bridge
