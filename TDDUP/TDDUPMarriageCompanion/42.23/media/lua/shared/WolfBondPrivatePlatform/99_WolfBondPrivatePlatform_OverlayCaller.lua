-- 99_WolfBondPrivatePlatform_OverlayCaller.lua
-- WolfForge v1.0
-- Safe caller/adapter layer for WolfBondPrivatePlatform -> WolfBondIntimacyAssets_B42.
--
-- Purpose:
--   WolfBondPrivatePlatform decides when privacy is needed, then calls the passive
--   WolfBondIntimacyAssets_B42 overlay framework if it is present.
--
-- Safety rules:
--   * no hard require
--   * no automatic scene trigger
--   * no movement
--   * no equipment/item changes
--   * no animation playback
--   * no tick loop

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}

local MODULE_TAG = "WolfBondPrivatePlatform_OverlayCaller"
local OWNER = "WolfBondPrivatePlatform"

local Caller = WolfBondPrivatePlatform.OverlayCaller or {}
WolfBondPrivatePlatform.OverlayCaller = Caller

Caller.VERSION = "v1.0-safe-overlay-caller"
Caller.enabled = true
Caller.autoTrigger = false
Caller.tickLoops = false
Caller.animations = false
Caller.physicalItems = false
Caller.owner = OWNER
Caller.defaultPriority = 50
Caller.debug = Caller.debug == true
Caller.lastToken = Caller.lastToken
Caller.lastSceneId = Caller.lastSceneId
Caller.lastResult = Caller.lastResult

local function log(msg)
    if Caller.debug then
        print("[" .. MODULE_TAG .. "] " .. tostring(msg))
    end
end

local function warn(msg)
    print("[" .. MODULE_TAG .. "] " .. tostring(msg))
end

local function safeCall(label, fn, ...)
    if type(fn) ~= "function" then
        return false
    end

    local ok, result = pcall(fn, ...)
    if ok then
        return result
    end

    warn("safeCall failed label=" .. tostring(label) .. " err=" .. tostring(result))
    return false
end

local function getOverlayFramework()
    if type(WolfBondIntimacyAssets_B42) == "table" then
        return WolfBondIntimacyAssets_B42
    end
    return nil
end

local function hasOverlayFramework()
    return getOverlayFramework() ~= nil
end

local function copyTable(t)
    local out = {}
    if type(t) == "table" then
        for k, v in pairs(t) do
            out[k] = v
        end
    end
    return out
end

local function normalizeOptions(opts, defaultSceneId)
    local out = copyTable(opts)
    out.sceneId = out.sceneId or defaultSceneId or "private_platform"
    out.priority = tonumber(out.priority) or Caller.defaultPriority or 50
    out.owner = out.owner or OWNER
    return out
end

local function rememberBegin(sceneId, result)
    Caller.lastSceneId = sceneId
    Caller.lastResult = result
    if result ~= nil and result ~= false then
        Caller.lastToken = result
    end
    return result
end

local function clearRemembered()
    Caller.lastToken = nil
    Caller.lastSceneId = nil
    Caller.lastResult = nil
end

function Caller.hasOverlayFramework()
    return hasOverlayFramework()
end

function Caller.getOverlayFrameworkVersion()
    local API = getOverlayFramework()
    if API then
        return API.VERSION or API.version or "present"
    end
    return nil
end

function Caller.setDebug(enabled)
    Caller.debug = enabled == true
    return Caller.debug
end

function Caller.beginPrivacyOverlay(actorA, actorB, opts)
    local API = getOverlayFramework()
    local callOpts = normalizeOptions(opts, "private_platform")
    local sceneId = callOpts.sceneId or "private_platform"

    if not API then
        log("begin ignored; WolfBondIntimacyAssets_B42 is absent")
        clearRemembered()
        return false
    end

    if type(API.requestOverlay) == "function" then
        local token = safeCall("requestOverlay", API.requestOverlay, sceneId, OWNER, actorA, actorB, callOpts)
        return rememberBegin(sceneId, token)
    end

    if type(API.beginSceneType) == "function" then
        local result = safeCall("beginSceneType", API.beginSceneType, sceneId, actorA, actorB, callOpts)
        return rememberBegin(sceneId, result)
    end

    log("begin ignored; overlay framework has no requestOverlay/beginSceneType")
    clearRemembered()
    return false
end

function Caller.endPrivacyOverlay(reason)
    local API = getOverlayFramework()
    if not API then
        log("end ignored; WolfBondIntimacyAssets_B42 is absent")
        clearRemembered()
        return false
    end

    if type(API.releaseOverlay) == "function" then
        local result = safeCall("releaseOverlay", API.releaseOverlay, OWNER)
        clearRemembered()
        return result
    end

    if type(API.endScene) == "function" then
        local result = safeCall("endScene", API.endScene, reason or "private_platform")
        clearRemembered()
        return result
    end

    if type(API.endPrivateScene) == "function" then
        local result = safeCall("endPrivateScene", API.endPrivateScene, reason or "private_platform")
        clearRemembered()
        return result
    end

    log("end ignored; overlay framework has no releaseOverlay/endScene")
    clearRemembered()
    return false
end

function Caller.isPrivateOverlayActive()
    local API = getOverlayFramework()
    if not API then
        return false
    end

    if type(API.getOverlayRequests) == "function" then
        local requests = safeCall("getOverlayRequests", API.getOverlayRequests)
        if type(requests) == "table" then
            for _, req in pairs(requests) do
                if type(req) == "table" and req.owner == OWNER and req.active ~= false then
                    return true
                end
            end
        end
    end

    if type(API.isSceneActive) == "function" and safeCall("isSceneActive", API.isSceneActive) == true then
        return true
    end

    if type(API.isPrivateSceneActive) == "function" and safeCall("isPrivateSceneActive", API.isPrivateSceneActive) == true then
        return true
    end

    if type(API.isOverlayVisible) == "function" and safeCall("isOverlayVisible", API.isOverlayVisible) == true then
        return true
    end

    return false
end

function Caller.getStatus()
    return {
        version = Caller.VERSION,
        enabled = Caller.enabled,
        owner = OWNER,
        frameworkPresent = hasOverlayFramework(),
        frameworkVersion = Caller.getOverlayFrameworkVersion(),
        active = Caller.isPrivateOverlayActive(),
        lastToken = Caller.lastToken,
        lastSceneId = Caller.lastSceneId,
        autoTrigger = false,
        tickLoops = false,
        animations = false,
        physicalItems = false,
    }
end

function Caller.printStatus()
    local status = Caller.getStatus()
    warn("STATUS version=" .. tostring(status.version)
        .. " frameworkPresent=" .. tostring(status.frameworkPresent)
        .. " frameworkVersion=" .. tostring(status.frameworkVersion)
        .. " active=" .. tostring(status.active)
        .. " lastSceneId=" .. tostring(status.lastSceneId)
        .. " lastToken=" .. tostring(status.lastToken)
        .. " autoTrigger=false tickLoops=false animations=false physicalItems=false")
    return status
end

local function beginWithScene(sceneId, actorA, actorB, opts)
    local callOpts = normalizeOptions(opts, sceneId)
    callOpts.sceneId = sceneId
    return Caller.beginPrivacyOverlay(actorA, actorB, callOpts)
end

function Caller.beginPrivateOverlay(actorA, actorB, opts)
    return beginWithScene("private_platform", actorA, actorB, opts)
end

function Caller.beginFertilityOverlay(actorA, actorB, opts)
    return beginWithScene("fertility_privacy", actorA, actorB, opts)
end

function Caller.beginRelationshipOverlay(actorA, actorB, opts)
    return beginWithScene("relationship_privacy", actorA, actorB, opts)
end

function Caller.endPrivateOverlay(reason)
    return Caller.endPrivacyOverlay(reason or "private_platform")
end

function Caller.cancelPrivateOverlay(reason)
    return Caller.endPrivacyOverlay(reason or "cancelled")
end

local function installAliases()
    WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
    WolfBondPrivatePlatform.OverlayCaller = Caller
    WolfBondPrivatePlatform.PrivacyOverlayCaller = Caller

    WolfBondPrivatePlatform.beginPrivacyOverlay = function(actorA, actorB, opts)
        return Caller.beginPrivacyOverlay(actorA, actorB, opts)
    end

    WolfBondPrivatePlatform.endPrivacyOverlay = function(reason)
        return Caller.endPrivacyOverlay(reason)
    end

    WolfBondPrivatePlatform.beginPrivateOverlay = function(actorA, actorB, opts)
        return Caller.beginPrivateOverlay(actorA, actorB, opts)
    end

    WolfBondPrivatePlatform.beginFertilityOverlay = function(actorA, actorB, opts)
        return Caller.beginFertilityOverlay(actorA, actorB, opts)
    end

    WolfBondPrivatePlatform.beginRelationshipOverlay = function(actorA, actorB, opts)
        return Caller.beginRelationshipOverlay(actorA, actorB, opts)
    end

    WolfBondPrivatePlatform.endPrivateOverlay = function(reason)
        return Caller.endPrivateOverlay(reason)
    end

    WolfBondPrivatePlatform.cancelPrivateOverlay = function(reason)
        return Caller.cancelPrivateOverlay(reason)
    end

    WolfBondPrivatePlatform.isPrivateOverlayActive = function()
        return Caller.isPrivateOverlayActive()
    end

    WolfBondPrivatePlatform.printPrivacyOverlayCallerStatus = function()
        return Caller.printStatus()
    end

    return Caller
end

installAliases()

-- One-shot alias reattach only. This is not a scene trigger and not a tick loop.
-- It protects the caller if another WolfBondPrivatePlatform file recreates the table later in load.
if type(Events) == "table" and Events.OnGameStart and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(function()
        installAliases()
    end)
end

warn("loaded; optional framework caller ready autoTrigger=false tickLoops=false animations=false physicalItems=false")

return Caller
