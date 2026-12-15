-- 30_WolfBondIntimacyAssets_B42_PortraitOverlayPanel.lua
-- WolfForge v2.0p3-hf67c. Full-screen static privacy overlay; independent of world zoom.

require "ISUI/ISPanel"

WolfBondIntimacyAssets_B42 = WolfBondIntimacyAssets_B42 or {}
local API = WolfBondIntimacyAssets_B42

-- v1.10d18p4 context gate:
-- The overlay module still owns the portrait/session API, but its standalone
-- world-context debug root is hidden by default to avoid duplicate overlay menus.
-- Use WolfBond: Private Intimacy for current overlay toggling, and the one
-- WolfBond Core debug/archive root for print/smoke/debug calls.
API.ContextMenuEnabled = API.ContextMenuEnabled == true
API.DebugContextVisible = API.DebugContextVisible == true

local function log(msg) print("[WolfBondIntimacyAssets_B42] privacy panel v2.0p3-hf67c " .. tostring(msg)) end

local function getTextSafe(key, fallback)
    if getText then
        local ok, value = pcall(getText, key)
        if ok and value and value ~= key then return value end
    end
    return fallback
end

local function getScreenSize()
    local w, h = 1920, 1080
    if getCore then
        local core = getCore()
        if core then
            local okW, valW = pcall(function() return core:getScreenWidth() end)
            local okH, valH = pcall(function() return core:getScreenHeight() end)
            if okW and tonumber(valW) then w = tonumber(valW) end
            if okH and tonumber(valH) then h = tonumber(valH) end
        end
    end
    return w, h
end

WolfBondTeeHeeOverlayPanel = ISPanel:derive("WolfBondTeeHeeOverlayPanel")

function WolfBondTeeHeeOverlayPanel:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.backgroundColor = { r=0, g=0, b=0, a=1.0 }
    o.borderColor = { r=1, g=1, b=1, a=1.0 }
    o.moveWithMouse = false
    o.consumeMouseEvents = false
    pcall(function() if o.setCapture then o:setCapture(false) end end)
    o:noBackground()
    return o
end

function WolfBondTeeHeeOverlayPanel:initialise() ISPanel.initialise(self) end
function WolfBondTeeHeeOverlayPanel:prerender() end

-- p2: visible privacy overlay should not permanently steal world clicks.
function WolfBondTeeHeeOverlayPanel:isMouseOver() return false end
function WolfBondTeeHeeOverlayPanel:onMouseDown(...) return false end
function WolfBondTeeHeeOverlayPanel:onMouseUp(...) return false end
function WolfBondTeeHeeOverlayPanel:onMouseUpOutside(...) return false end
function WolfBondTeeHeeOverlayPanel:onRightMouseDown(...) return false end
function WolfBondTeeHeeOverlayPanel:onRightMouseUp(...) return false end
function WolfBondTeeHeeOverlayPanel:onMouseMove(...) return false end
function WolfBondTeeHeeOverlayPanel:onMouseMoveOutside(...) return false end

function WolfBondTeeHeeOverlayPanel:render()
    self:drawRect(0, 0, self.width, self.height, 1.0, 0, 0, 0)
    self:drawRectBorder(0, 0, self.width, self.height, 1.0, 1, 1, 1)
    local label = tostring(API.overlayText or "A private moment passes...")
    local cx, cy = math.floor(self.width / 2), math.floor(self.height / 2)
    local lines = {}
    for line in string.gmatch(label .. "\n", "([^\n]*)\n") do lines[#lines+1] = line end
    if #lines == 0 then lines[1] = label end
    local spacing = math.max(24, math.floor(self.height * 0.075))
    local y = cy - math.floor((#lines - 1) * spacing / 2)
    for i=1,#lines do
        if UIFont and UIFont.Large then
            self:drawTextCentre(lines[i], cx, y, 1, 1, 1, 1, UIFont.Large)
        else
            self:drawTextCentre(lines[i], cx, y, 1, 1, 1, 1)
        end
        y = y + spacing
    end
end

local overlayPanel = nil

local function calcBounds()
    -- HF67C: privacy is screen-space, not actor/world-space.  Cover the complete
    -- UI viewport so changing Project Zomboid world zoom can never reveal a scene.
    local sw, sh = getScreenSize()
    return 0, 0, sw, sh
end

local function destroyPanel()
    if overlayPanel then
        pcall(function() overlayPanel:removeFromUIManager() end)
        overlayPanel = nil
        log("panel removed")
    end
end

local function createOrRefreshPanel()
    local x, y, w, h = calcBounds()
    if not overlayPanel then
        overlayPanel = WolfBondTeeHeeOverlayPanel:new(x, y, w, h)
        overlayPanel:initialise()
        overlayPanel:addToUIManager()
        if overlayPanel.setAlwaysOnTop then pcall(function() overlayPanel:setAlwaysOnTop(true) end) end
        log("panel added x=" .. tostring(x) .. " y=" .. tostring(y) .. " w=" .. tostring(w) .. " h=" .. tostring(h))
    else
        pcall(function()
            overlayPanel:setX(x); overlayPanel:setY(y); overlayPanel:setWidth(w); overlayPanel:setHeight(h)
        end)
        log("panel refreshed x=" .. tostring(x) .. " y=" .. tostring(y) .. " w=" .. tostring(w) .. " h=" .. tostring(h))
    end
end

local function applyOverlayVisibility()
    if API.overlayVisible then createOrRefreshPanel() else destroyPanel() end
end

API.__clientApplyOverlayVisibility = applyOverlayVisibility
API.__clientRefreshOverlay = createOrRefreshPanel

local oldShow = API.showOverlay
function API.showOverlay()
    API.overlayVisible = true
    applyOverlayVisibility()
    log("show")
    return true
end

local oldHide = API.hideOverlay
function API.hideOverlay()
    API.overlayVisible = false
    applyOverlayVisibility()
    log("hide")
    return true
end

function API.toggleOverlay()
    if API.overlayVisible then return API.hideOverlay() end
    return API.showOverlay()
end

local oldBegin = API.beginScene
function API.beginScene(reason, actorA, actorB, opts)
    if type(oldBegin) == "function" then oldBegin(reason, actorA, actorB, opts) else API.overlayVisible = true end
    applyOverlayVisibility()
    log("scene begin reason=" .. tostring(reason or "manual"))
    return true
end

local oldEnd = API.endScene
function API.endScene(reason)
    if type(oldEnd) == "function" then oldEnd(reason) else API.overlayVisible = false end
    applyOverlayVisibility()
    log("scene end reason=" .. tostring(reason or "manual"))
    return true
end

function API.beginSceneType(sceneId, actorA, actorB, opts)
    local data = API.getSceneType and API.getSceneType(sceneId) or nil
    opts = type(opts) == "table" and opts or {}
    if data then
        opts.sceneId = sceneId
        opts.text = opts.text or data.text
        opts.owner = opts.owner or data.source
        return API.beginScene(data.reason or sceneId, actorA, actorB, opts)
    end
    return API.beginScene(sceneId or "manual", actorA, actorB, opts)
end

local function callAPI(methodName, ...)
    local fn = API and API[methodName]
    if type(fn) ~= "function" then log("missing API method=" .. tostring(methodName)); return end
    local ok, err = pcall(fn, ...)
    if not ok then log("API call failed method=" .. tostring(methodName) .. " err=" .. tostring(err)) end
end

local function addOptionSafe(context, name, fn)
    if context and context.addOption and type(fn) == "function" then return context:addOption(name, nil, fn) end
    return nil
end

local function addSubMenuSafe(parentContext, rootOption)
    if not parentContext or not ISContextMenu or not ISContextMenu.getNew or not rootOption then return nil end
    local sub = ISContextMenu:getNew(parentContext)
    if parentContext.addSubMenu then pcall(function() parentContext:addSubMenu(rootOption, sub) end) end
    return sub
end

local function makeContextMenu(playerIndex, context, worldobjects, test)
    if API.ContextMenuEnabled ~= true and API.DebugContextVisible ~= true then return end
    if test or not context or not ISContextMenu or not ISContextMenu.getNew then return end

    local rootOpt = addOptionSafe(context, getTextSafe("ContextMenu_WolfBondIntimacyAssets_Root", "WolfBond Privacy Overlay"), function() end)
    if not rootOpt then return end
    local rootSub = addSubMenuSafe(context, rootOpt)
    if not rootSub then return end

    local sceneOpt = addOptionSafe(rootSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_SceneRoot", "Scene overlays"), function() end)
    local sceneSub = addSubMenuSafe(rootSub, sceneOpt)
    if sceneSub then
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginPrivatePlatform", "Begin private platform scene"), function() callAPI("beginSceneType", "private_platform") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginFertility", "Begin fertility privacy scene"), function() callAPI("beginSceneType", "fertility_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginRelationship", "Begin relationship privacy scene"), function() callAPI("beginSceneType", "relationship_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginPregnancy", "Begin pregnancy privacy scene"), function() callAPI("beginSceneType", "pregnancy_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginHealth", "Begin health privacy scene"), function() callAPI("beginSceneType", "health_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginHygiene", "Begin hygiene privacy scene"), function() callAPI("beginSceneType", "hygiene_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginWellness", "Begin wellness privacy scene"), function() callAPI("beginSceneType", "wellness_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_BeginBabyCare", "Begin baby-care privacy scene"), function() callAPI("beginSceneType", "babycare_privacy") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_EndScene", "End private scene overlay"), function() callAPI("endScene", "manual_context_menu") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_ToggleOverlay", "Toggle privacy card"), function() callAPI("toggleOverlay") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_ShowOverlay", "Show privacy card"), function() callAPI("showOverlay") end)
        addOptionSafe(sceneSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_HideOverlay", "Hide privacy card"), function() callAPI("hideOverlay") end)
    end

    local reqOpt = addOptionSafe(rootSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_RequestRoot", "Session requests"), function() end)
    local reqSub = addSubMenuSafe(rootSub, reqOpt)
    if reqSub then
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_RequestPrivatePlatform", "Request overlay session: private platform"), function() callAPI("requestOverlay", "private_platform", "manual_context_menu") end)
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_RequestAffection", "Request overlay session: affection"), function() callAPI("requestOverlay", "affection_privacy", "manual_context_menu") end)
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_RequestHealth", "Request overlay session: health"), function() callAPI("requestOverlay", "health_privacy", "manual_context_menu") end)
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_RequestPregnancy", "Request overlay session: pregnancy"), function() callAPI("requestOverlay", "pregnancy_privacy", "manual_context_menu") end)
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_ReleaseManual", "Release manual overlay sessions"), function() callAPI("releaseOverlay", "manual_context_menu") end)
        addOptionSafe(reqSub, getTextSafe("ContextMenu_WolfBondIntimacyAssets_ClearRequests", "Clear all overlay requests"), function() callAPI("clearOverlayRequests", "manual_context_menu") end)
    end

end

local function onResolutionChange()
    if API.overlayVisible then createOrRefreshPanel() end
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Remove(makeContextMenu)
    Events.OnFillWorldObjectContextMenu.Add(makeContextMenu)
    log("registered OnFillWorldObjectContextMenu helper; standalone context hidden by p4 unless API.ContextMenuEnabled=true")
end

if Events and Events.OnResolutionChange then
    Events.OnResolutionChange.Remove(onResolutionChange)
    Events.OnResolutionChange.Add(onResolutionChange)
    log("registered OnResolutionChange refresh helper")
end

log("client marker loaded - complete safe opaque overlay ready; standalone developer context hidden by p4")
