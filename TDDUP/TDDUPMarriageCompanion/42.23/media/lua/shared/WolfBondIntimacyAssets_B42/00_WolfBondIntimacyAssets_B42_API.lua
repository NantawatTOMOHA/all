-- 00_WolfBondIntimacyAssets_B42_API.lua
-- WolfForge v2.0 Complete Safe Overlay Module
--
-- Confirmed-safe foundation:
-- - opaque screen-scaled privacy-card ISPanel overlay, client-owned
-- - named scene registry
-- - begin/end scene API
-- - owner-token session manager hooks
-- - bridge-safe API surface
--
-- Intentionally absent:
-- - automatic triggering
-- - OnTick loops / timers
-- - physical censor items
-- - clothing XML
-- - item scripts
-- - equip calls / setWornItem
-- - FBX / anims_X / AnimSets
-- - registries.lua / fileguidtable.xml
-- - animation playback

WolfBondIntimacyAssets_B42 = WolfBondIntimacyAssets_B42 or {}
WolfBondIntimacy = WolfBondIntimacy or {}

local API = WolfBondIntimacyAssets_B42
API.VERSION = "v2.0-complete-safe-overlay-module"

API.overlayVisible = false
API.overlayAlpha = 1.0
API.overlayWidthFrac = 0.62
API.overlayHeightFrac = 0.42
API.overlayText = "A private moment passes..."
API.scene = API.scene or { active=false, reason=nil, actorA=nil, actorB=nil, sceneId=nil, count=0 }
API.sceneRegistry = API.sceneRegistry or {}
API.sceneHistory = API.sceneHistory or {}

API.Flags = {
    completeSafeModule = true,
    automaticTriggering = false,
    tickLoops = false,
    physicalItems = false,
    clothingXml = false,
    itemScripts = false,
    equipCalls = false,
    animations = false,
    registries = false,
    fileGuidTable = false,
}

local function log(msg)
    print("[WolfBondIntimacyAssets_B42] " .. tostring(msg))
end

local function safeString(v, fallback)
    if type(v) == "string" and v ~= "" then return v end
    return fallback
end

local function remember(eventName, reason, sceneId, owner)
    local h = API.sceneHistory
    h[#h + 1] = {
        event=tostring(eventName or ""),
        reason=tostring(reason or ""),
        sceneId=tostring(sceneId or ""),
        owner=tostring(owner or ""),
        count=API.scene.count or 0,
    }
    while #h > 30 do table.remove(h, 1) end
end

function API.log(msg)
    log(msg)
end

function API.safeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    log("safeCall failed err=" .. tostring(result))
    return false
end

function API.registerSceneType(sceneId, data)
    if type(sceneId) ~= "string" or sceneId == "" then return false end
    data = type(data) == "table" and data or {}
    API.sceneRegistry[sceneId] = {
        id = sceneId,
        label = safeString(data.label, sceneId),
        reason = safeString(data.reason, sceneId),
        text = safeString(data.text, "A private moment passes..."),
        category = safeString(data.category, "private"),
        source = safeString(data.source, "WolfBondIntimacyAssets_B42"),
        enabled = data.enabled ~= false,
        debug = data.debug == true,
    }
    log("scene type registered id=" .. sceneId .. " label=" .. tostring(API.sceneRegistry[sceneId].label))
    return true
end

function API.getSceneType(sceneId)
    if type(sceneId) ~= "string" then return nil end
    return API.sceneRegistry[sceneId]
end

function API.listSceneTypes()
    local out = {}
    for id, _ in pairs(API.sceneRegistry) do out[#out + 1] = id end
    table.sort(out)
    return out
end

function API.printSceneTypes()
    local ids = API.listSceneTypes()
    log("scene registry count=" .. tostring(#ids))
    for _, id in ipairs(ids) do
        local data = API.sceneRegistry[id]
        log("scene id=" .. tostring(id)
            .. " label=" .. tostring(data and data.label)
            .. " category=" .. tostring(data and data.category)
            .. " source=" .. tostring(data and data.source)
            .. " enabled=" .. tostring(data and data.enabled))
    end
    return ids
end

function API.setOverlayText(text)
    API.overlayText = safeString(text, API.overlayText or "A private moment passes...")
    if type(API.__clientRefreshOverlay) == "function" then pcall(API.__clientRefreshOverlay) end
    return API.overlayText
end

function API.resetOverlayText()
    API.overlayText = "A private moment passes..."
    if type(API.__clientRefreshOverlay) == "function" then pcall(API.__clientRefreshOverlay) end
    return API.overlayText
end

function API.setOverlaySize(widthFrac, heightFrac)
    local wf = tonumber(widthFrac)
    local hf = tonumber(heightFrac)
    if wf and wf > 0.10 and wf <= 1.00 then API.overlayWidthFrac = wf end
    if hf and hf > 0.10 and hf <= 1.00 then API.overlayHeightFrac = hf end
    if type(API.__clientRefreshOverlay) == "function" then pcall(API.__clientRefreshOverlay) end
    return API.overlayWidthFrac, API.overlayHeightFrac
end

function API.showOverlay()
    API.overlayVisible = true
    if type(API.__clientApplyOverlayVisibility) == "function" then pcall(API.__clientApplyOverlayVisibility) end
    log("portrait overlay show")
    return true
end

function API.hideOverlay()
    API.overlayVisible = false
    if type(API.__clientApplyOverlayVisibility) == "function" then pcall(API.__clientApplyOverlayVisibility) end
    log("portrait overlay hide")
    return true
end

function API.toggleOverlay()
    if API.overlayVisible then return API.hideOverlay() end
    return API.showOverlay()
end

function API.isOverlayVisible()
    return API.overlayVisible == true
end

function API.beginScene(reason, actorA, actorB, opts)
    opts = type(opts) == "table" and opts or {}
    API.scene.active = true
    API.scene.reason = reason or "manual"
    API.scene.actorA = actorA
    API.scene.actorB = actorB
    API.scene.sceneId = opts.sceneId
    API.scene.owner = opts.owner
    API.scene.count = (tonumber(API.scene.count) or 0) + 1
    if type(opts.text) == "string" and opts.text ~= "" then API.setOverlayText(opts.text) end
    API.showOverlay()
    remember("begin", API.scene.reason, API.scene.sceneId, API.scene.owner)
    log("scene begin reason=" .. tostring(API.scene.reason)
        .. " sceneId=" .. tostring(API.scene.sceneId)
        .. " owner=" .. tostring(API.scene.owner)
        .. " count=" .. tostring(API.scene.count))
    return true
end

function API.endScene(reason)
    local oldReason = API.scene.reason
    local oldSceneId = API.scene.sceneId
    local oldOwner = API.scene.owner
    API.scene.active = false
    API.scene.reason = nil
    API.scene.actorA = nil
    API.scene.actorB = nil
    API.scene.sceneId = nil
    API.scene.owner = nil
    API.hideOverlay()
    API.resetOverlayText()
    remember("end", reason or oldReason, oldSceneId, oldOwner)
    log("scene end reason=" .. tostring(reason or oldReason or "manual")
        .. " sceneId=" .. tostring(oldSceneId)
        .. " owner=" .. tostring(oldOwner))
    return true
end

function API.beginSceneType(sceneId, actorA, actorB, opts)
    local data = API.getSceneType(sceneId)
    if not data then
        log("beginSceneType failed missing sceneId=" .. tostring(sceneId))
        return false
    end
    if data.enabled == false then
        log("beginSceneType skipped disabled sceneId=" .. tostring(sceneId))
        return false
    end
    opts = type(opts) == "table" and opts or {}
    opts.sceneId = sceneId
    opts.text = opts.text or data.text
    opts.owner = opts.owner or data.source
    return API.beginScene(data.reason or sceneId, actorA, actorB, opts)
end

function API.endSceneType(sceneId)
    return API.endScene(sceneId or "scene_type")
end

function API.toggleScene(reason)
    if API.scene.active then return API.endScene(reason or "manual_toggle") end
    return API.beginScene(reason or "manual_toggle")
end

function API.isSceneActive()
    return API.scene.active == true
end

function API.beginPrivateScene(reason, actorA, actorB, opts)
    return API.beginScene(reason or "private_platform", actorA, actorB, opts)
end

function API.beginPrivateSceneType(sceneId, actorA, actorB, opts)
    return API.beginSceneType(sceneId or "private_platform", actorA, actorB, opts)
end

function API.endPrivateScene(reason)
    return API.endScene(reason or "private_platform")
end

function API.cancelPrivateScene(reason)
    return API.endScene(reason or "cancelled")
end

function API.isPrivateSceneActive()
    return API.isSceneActive()
end

function API.resetModuleState(reason)
    if API.clearOverlayRequests then
        API.clearOverlayRequests(reason or "reset_module_state")
    end
    API.scene.active = false
    API.scene.reason = nil
    API.scene.actorA = nil
    API.scene.actorB = nil
    API.scene.sceneId = nil
    API.scene.owner = nil
    API.hideOverlay()
    API.resetOverlayText()
    log("module state reset reason=" .. tostring(reason or "manual"))
    return true
end

function API.getStatus()
    local requestStatus = nil
    if API.getOverlaySessionStatus then
        requestStatus = API.getOverlaySessionStatus()
    end
    return {
        version=API.VERSION,
        overlayVisible=API.overlayVisible,
        overlayAlpha=API.overlayAlpha,
        overlayWidthFrac=API.overlayWidthFrac,
        overlayHeightFrac=API.overlayHeightFrac,
        overlayText=API.overlayText,
        scene=API.scene,
        sceneTypes=API.listSceneTypes(),
        sceneTypeCount=#API.listSceneTypes(),
        sceneHistory=API.sceneHistory,
        requestStatus=requestStatus,
        flags=API.Flags,
    }
end

function API.printStatus()
    local status = API.getStatus()
    log("status version=" .. tostring(status.version)
        .. " overlayVisible=" .. tostring(API.overlayVisible)
        .. " sceneActive=" .. tostring(API.isSceneActive())
        .. " sceneReason=" .. tostring(API.scene.reason)
        .. " sceneId=" .. tostring(API.scene.sceneId)
        .. " owner=" .. tostring(API.scene.owner)
        .. " sceneTypes=" .. tostring(status.sceneTypeCount)
        .. " requests=" .. tostring(status.requestStatus and status.requestStatus.requestCount or 0)
        .. " completeSafe=true no_auto=true no_ticks=true no_physical=true no_anims=true")
    return status
end

-- Built-in scene types. These never auto-trigger.
local builtins = {
    { "generic_private", "Generic private overlay", "generic_private", "private", "WolfBondIntimacyAssets_B42" },
    { "affection_privacy", "Affection privacy overlay", "affection_privacy", "affection", "WolfBondAffection" },
    { "hygiene_privacy", "Hygiene privacy overlay", "hygiene_privacy", "hygiene", "WolfBondSceneHygieneBridge" },
    { "relationship_privacy", "Relationship privacy overlay", "relationship_privacy", "relationship", "WolfBondRelationshipCore" },
    { "private_platform", "Private platform overlay", "private_platform", "private_platform", "WolfBondPrivatePlatform" },
    { "fertility_privacy", "Fertility privacy overlay", "fertility_privacy", "fertility", "WolfBondPrivatePlatform" },
    { "pregnancy_privacy", "Pregnancy privacy overlay", "pregnancy_privacy", "pregnancy", "WolfBondPregnancyCore" },
    { "babycare_privacy", "Baby-care privacy overlay", "babycare_privacy", "babycare", "WolfBondBabyCare" },
    { "wellness_privacy", "Wellness privacy overlay", "wellness_privacy", "wellness", "WolfBondWellnessCore" },
    { "dev_privacy", "Developer privacy overlay", "dev_privacy", "developer", "WolfBondIntimacyAssets_B42" },
}

for _, row in ipairs(builtins) do
    API.registerSceneType(row[1], {
        label=row[2],
        reason=row[3],
        text="A private moment passes...",
        category=row[4],
        source=row[5],
        debug=(row[4] == "developer"),
    })
end

log("loaded v2.0 COMPLETE SAFE OVERLAY MODULE; opaque panel + scene registry + session manager + bridges + Dev Tools handoff; no automatic triggering/no ticks/no physical items/no clothing/no animations")
return API
