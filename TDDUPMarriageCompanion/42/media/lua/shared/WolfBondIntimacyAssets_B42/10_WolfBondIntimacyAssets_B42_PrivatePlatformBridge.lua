-- 10_WolfBondIntimacyAssets_B42_PrivatePlatformBridge.lua
-- WolfForge v2.0. Safe WolfBondPrivatePlatform bridge aliases only.

WolfBondIntimacyAssets_B42 = WolfBondIntimacyAssets_B42 or {}
WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
WolfBondIntimacy = WolfBondIntimacy or {}

local API = WolfBondIntimacyAssets_B42
local function log(msg) print("[WolfBondIntimacyAssets_B42] private platform bridge v2.0 " .. tostring(msg)) end

local Bridge = API.PrivatePlatformBridge or {}
API.PrivatePlatformBridge = Bridge
Bridge.VERSION = "v2.0"
Bridge.enabled = true
Bridge.autoTrigger = false
Bridge.animations = false
Bridge.physicalItems = false

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    log("safeCall failed err=" .. tostring(result))
    return false
end

function Bridge.begin(sceneId, actorA, actorB, opts)
    sceneId = sceneId or "private_platform"
    opts = type(opts) == "table" and opts or {}
    opts.owner = opts.owner or "WolfBondPrivatePlatform"
    if API.requestOverlay and opts.useSession ~= false then
        return safeCall(API.requestOverlay, sceneId, opts.owner, actorA, actorB, opts)
    end
    if API.beginSceneType then return safeCall(API.beginSceneType, sceneId, actorA, actorB, opts) end
    if API.showOverlay then return safeCall(API.showOverlay) end
    return false
end

function Bridge.beginPrivatePlatform(actorA, actorB, opts) return Bridge.begin("private_platform", actorA, actorB, opts) end
function Bridge.beginFertility(actorA, actorB, opts) return Bridge.begin("fertility_privacy", actorA, actorB, opts) end
function Bridge.beginRelationship(actorA, actorB, opts) return Bridge.begin("relationship_privacy", actorA, actorB, opts) end

function Bridge.finish(reason)
    if API.releaseOverlay then safeCall(API.releaseOverlay, "WolfBondPrivatePlatform") end
    if API.endPrivateScene then return safeCall(API.endPrivateScene, reason or "private_platform") end
    if API.hideOverlay then return safeCall(API.hideOverlay) end
    return false
end

function Bridge.cancel(reason) return Bridge.finish(reason or "cancelled") end

function Bridge.isActive()
    if API.isPrivateSceneActive then return API.isPrivateSceneActive() end
    if API.isSceneActive then return API.isSceneActive() end
    if API.isOverlayVisible then return API.isOverlayVisible() end
    return false
end

function Bridge.status()
    if API.printStatus then return safeCall(API.printStatus) end
    return Bridge.getStatus()
end

function Bridge.getStatus()
    return { version=Bridge.VERSION, enabled=Bridge.enabled, autoTrigger=false, animations=false, physicalItems=false, active=Bridge.isActive() }
end

WolfBondPrivatePlatform.IntimacyAssetsBridge = Bridge
WolfBondPrivatePlatform.PrivacyOverlay = Bridge
WolfBondPrivatePlatform.PrivateSceneOverlay = Bridge
WolfBondPrivatePlatform.beginPrivateOverlay = function(actorA, actorB, opts) return Bridge.beginPrivatePlatform(actorA, actorB, opts) end
WolfBondPrivatePlatform.beginFertilityOverlay = function(actorA, actorB, opts) return Bridge.beginFertility(actorA, actorB, opts) end
WolfBondPrivatePlatform.beginRelationshipOverlay = function(actorA, actorB, opts) return Bridge.beginRelationship(actorA, actorB, opts) end
WolfBondPrivatePlatform.endPrivateOverlay = function(reason) return Bridge.finish(reason) end
WolfBondPrivatePlatform.cancelPrivateOverlay = function(reason) return Bridge.cancel(reason) end
WolfBondPrivatePlatform.isPrivateOverlayActive = function() return Bridge.isActive() end

WolfBondIntimacy.PrivatePlatformBridge = Bridge
log("loaded; bridge aliases registered autoTrigger=false physicalItems=false animations=false")
return Bridge
