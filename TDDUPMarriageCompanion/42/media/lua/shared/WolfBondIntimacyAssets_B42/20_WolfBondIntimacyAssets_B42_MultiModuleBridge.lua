-- 20_WolfBondIntimacyAssets_B42_MultiModuleBridge.lua
-- WolfForge v2.0. Eventless aliases for WolfBond modules.

WolfBondIntimacyAssets_B42 = WolfBondIntimacyAssets_B42 or {}
WolfBondIntimacy = WolfBondIntimacy or {}

WolfBondAffection = WolfBondAffection or {}
WolfBondSceneHygieneBridge = WolfBondSceneHygieneBridge or {}
WolfBondRelationshipCore = WolfBondRelationshipCore or {}
WolfBondPregnancyCore = WolfBondPregnancyCore or {}
WolfBondPregnancyMorphBridge = WolfBondPregnancyMorphBridge or {}
WolfBondBabyCare = WolfBondBabyCare or {}
WolfBondWellnessCore = WolfBondWellnessCore or {}
WolfBondHygieneCore = WolfBondHygieneCore or {}

local API = WolfBondIntimacyAssets_B42
local function log(msg) print("[WolfBondIntimacyAssets_B42] multi module bridge v2.0 " .. tostring(msg)) end

local Bridge = API.MultiModuleBridge or {}
API.MultiModuleBridge = Bridge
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

function Bridge.begin(sceneId, owner, actorA, actorB, opts)
    sceneId = sceneId or "generic_private"
    owner = owner or "WolfBondMultiModule"
    opts = type(opts) == "table" and opts or {}
    opts.owner = opts.owner or owner
    if API.requestOverlay and opts.useSession ~= false then
        return safeCall(API.requestOverlay, sceneId, owner, actorA, actorB, opts)
    end
    if API.beginSceneType then return safeCall(API.beginSceneType, sceneId, actorA, actorB, opts) end
    if API.showOverlay then return safeCall(API.showOverlay) end
    return false
end

function Bridge.finish(ownerOrToken)
    if API.releaseOverlay then return safeCall(API.releaseOverlay, ownerOrToken or "WolfBondMultiModule") end
    if API.endScene then return safeCall(API.endScene, ownerOrToken or "multi_module_bridge") end
    if API.hideOverlay then return safeCall(API.hideOverlay) end
    return false
end

function Bridge.cancel(ownerOrToken) return Bridge.finish(ownerOrToken or "cancelled") end
function Bridge.isActive()
    if API.isSceneActive then return API.isSceneActive() end
    if API.isOverlayVisible then return API.isOverlayVisible() end
    return false
end
function Bridge.status()
    if API.printStatus then return safeCall(API.printStatus) end
    return Bridge.getStatus()
end
function Bridge.getStatus()
    return { version=Bridge.VERSION, enabled=true, autoTrigger=false, animations=false, physicalItems=false, active=Bridge.isActive() }
end

function Bridge.beginAffection(actorA, actorB, opts) return Bridge.begin("affection_privacy", "WolfBondAffection", actorA, actorB, opts) end
function Bridge.beginHygiene(actorA, actorB, opts) return Bridge.begin("hygiene_privacy", "WolfBondSceneHygieneBridge", actorA, actorB, opts) end
function Bridge.beginRelationship(actorA, actorB, opts) return Bridge.begin("relationship_privacy", "WolfBondRelationshipCore", actorA, actorB, opts) end
function Bridge.beginPregnancy(actorA, actorB, opts) return Bridge.begin("pregnancy_privacy", "WolfBondPregnancyCore", actorA, actorB, opts) end
function Bridge.beginBabyCare(actorA, actorB, opts) return Bridge.begin("babycare_privacy", "WolfBondBabyCare", actorA, actorB, opts) end
function Bridge.beginWellness(actorA, actorB, opts) return Bridge.begin("wellness_privacy", "WolfBondWellnessCore", actorA, actorB, opts) end

local function attach(target, owner, beginFn)
    target.PrivacyOverlay = Bridge
    target.beginPrivacyOverlay = beginFn
    target.endPrivacyOverlay = function(reason) return Bridge.finish(owner) end
    target.cancelPrivacyOverlay = function(reason) return Bridge.finish(owner) end
    target.isPrivacyOverlayActive = function() return Bridge.isActive() end
end

attach(WolfBondAffection, "WolfBondAffection", function(actorA, actorB, opts) return Bridge.beginAffection(actorA, actorB, opts) end)
attach(WolfBondSceneHygieneBridge, "WolfBondSceneHygieneBridge", function(actorA, actorB, opts) return Bridge.beginHygiene(actorA, actorB, opts) end)
attach(WolfBondHygieneCore, "WolfBondHygieneCore", function(actorA, actorB, opts) return Bridge.beginHygiene(actorA, actorB, opts) end)
attach(WolfBondRelationshipCore, "WolfBondRelationshipCore", function(actorA, actorB, opts) return Bridge.beginRelationship(actorA, actorB, opts) end)
attach(WolfBondPregnancyCore, "WolfBondPregnancyCore", function(actorA, actorB, opts) return Bridge.beginPregnancy(actorA, actorB, opts) end)
attach(WolfBondPregnancyMorphBridge, "WolfBondPregnancyMorphBridge", function(actorA, actorB, opts) return Bridge.beginPregnancy(actorA, actorB, opts) end)
attach(WolfBondBabyCare, "WolfBondBabyCare", function(actorA, actorB, opts) return Bridge.beginBabyCare(actorA, actorB, opts) end)
attach(WolfBondWellnessCore, "WolfBondWellnessCore", function(actorA, actorB, opts) return Bridge.beginWellness(actorA, actorB, opts) end)

WolfBondIntimacy.MultiModuleBridge = Bridge

log("loaded; eventless aliases registered for affection/hygiene/relationship/pregnancy/baby/wellness autoTrigger=false")
return Bridge
