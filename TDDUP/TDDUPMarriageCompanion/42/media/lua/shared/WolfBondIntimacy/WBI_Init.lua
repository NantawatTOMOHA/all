
-- WBI_Init.lua
-- WolfForge v0.4a functional private scene gateway + overlay XML recovery.
-- Restores direct animation/event support while leaving public/no-animation mode controlled by config.

WolfBondIntimacy = WolfBondIntimacy or {}
local API = WolfBondIntimacy

API.VERSION = "v0.4a-functional-scene-gateway-overlay-xml-recovery"
API.API_ONLY = false
API.AssetsEnabled = true
API.AnimationEnabled = true
API.BodyLocationsEnabled = true
API.EventHooksEnabled = true

API.State = API.State or {
    lastBlockedReason = nil,
    loadedAt = os and os.time and os.time() or 0,
}

local function cfg()
    return API.Config or {}
end

function API.IsEnabled()
    local C = cfg()
    if C.Enabled == false then
        API.State.lastBlockedReason = "config_disabled"
        return false
    end
    if C.PublicFamilyFriendlyMode == true then
        API.State.lastBlockedReason = "public_family_friendly_mode"
        return false
    end
    return true
end

function API.IsApiOnly()
    return false
end

function API.GetVersion()
    return API.VERSION
end

function API.GetStatus()
    local C = cfg()
    return {
        version = API.VERSION,
        apiOnly = false,
        enabled = API.IsEnabled(),
        assetsEnabled = C.AssetsEnabled ~= false and API.AssetsEnabled == true,
        animationEnabled = C.AnimationEnabled ~= false and API.AnimationEnabled == true,
        bodyLocationsEnabled = C.BodyLocationsEnabled ~= false and API.BodyLocationsEnabled == true,
        eventHooksEnabled = C.EventHooksEnabled ~= false and API.EventHooksEnabled == true,
        directPlaybackEnabled = C.DirectPlaybackEnabled ~= false,
        randomPlaybackEnabled = C.RandomPlaybackEnabled == true,
        sceneDressingEnabled = C.SceneDressingEnabled ~= false,
        censorshipDefaultEnabled = C.CensorshipDefaultEnabled == true,
        lastBlockedReason = API.State.lastBlockedReason,
    }
end

function API.LogOnce(key, msg)
    API.__logged = API.__logged or {}
    if API.__logged[key] then return end
    API.__logged[key] = true
    print("[WolfBondIntimacyPlatform] " .. tostring(msg))
end

function API.DebugPrint(msg)
    if cfg().Debug == true then
        print("[WolfBondIntimacyPlatform] " .. tostring(msg))
    end
end

API.LogOnce("loaded", "functional scene gateway loaded " .. tostring(API.VERSION))
return API
