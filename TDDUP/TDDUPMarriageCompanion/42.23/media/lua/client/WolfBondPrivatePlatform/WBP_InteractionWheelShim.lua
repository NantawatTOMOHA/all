-- WBP_InteractionWheelShim.lua
-- v1.10d18p5e
-- Public API aliases for the spouse interaction radial hierarchy.
-- The wheel can be opened from TDDUP Dev Tools, console, or the
-- vanilla emote/long-hold radial integration patch.

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
WolfBondPrivatePlatform.InteractionWheel = WolfBondPrivatePlatform.InteractionWheel or {}
local W = WolfBondPrivatePlatform.InteractionWheel
W.version = "v1.10d18p5e-spouse-hierarchy-wheel"

local function menu()
    return WolfBondPrivatePlatform
        and WolfBondPrivatePlatform.IntimacyContextMenu
        or nil
end

function W.Open(playerNum)
    local M = menu()
    if M and M.OpenSpouseWheel then return M.OpenSpouseWheel(playerNum or 0) end
    print("[WolfBondPrivatePlatform.InteractionWheel] Open failed: OpenSpouseWheel missing")
    return false
end

function W.OpenSpouse(playerNum) return W.Open(playerNum) end
function W.OpenIntimacy(playerNum)
    local M = menu()
    if M and M.OpenIntimacyWheel then return M.OpenIntimacyWheel(playerNum or 0) end
    return W.Open(playerNum)
end
function W.OpenDesire(playerNum)
    local M = menu()
    if M and M.OpenDesireWheel then return M.OpenDesireWheel(playerNum or 0) end
    return W.Open(playerNum)
end

function WolfBond_ShowSpouseInteractionWheel(playerNum)
    return W.Open(playerNum or 0)
end

function WolfBond_ShowSpouseIntimacyWheel(playerNum)
    return W.OpenIntimacy(playerNum or 0)
end

print("[WolfBondPrivatePlatform] interaction wheel shim loaded " .. tostring(W.version) .. "; use WolfBond_ShowSpouseInteractionWheel()")
return W
