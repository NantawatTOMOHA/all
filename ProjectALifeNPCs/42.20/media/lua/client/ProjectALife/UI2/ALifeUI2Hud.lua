require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Viewpoint"
require "ProjectALife/Interface/ALifeUiSwitch"
require "ProjectALife/UI2/ALifeUI2Pos"

ProjectALife = ProjectALife or {}

local Hud = { painters = {}, order = {}, layer = nil, faults = {}, maxFaults = 3, anim = {}, clickers = {}, clickOrder = {}, hovers = {}, hoverOrder = {} }
ProjectALife.UI2Hud = Hud

Hud.groups = { missionTracker = "uiHud", missionTrackerDrag = "uiHud", taskArrow = "uiHud", taskMarker = "uiHud",
    notify = "uiToasts", missionToasts = "uiToasts", repBar = "uiRepBar" }

function Hud.allowed(id)
    local gate = Hud.groups[id]
    local switch = ProjectALife.UiSwitch
    return gate == nil or switch == nil or switch.on(gate)
end

function Hud.onClick(id, fn)
    if Hud.clickers[id] == nil then Hud.clickOrder[#Hud.clickOrder + 1] = id end
    Hud.clickers[id] = fn
end

function Hud.onHover(id, fn)
    if Hud.hovers[id] == nil then Hud.hoverOrder[#Hud.hoverOrder + 1] = id end
    Hud.hovers[id] = fn
end

-- A painter moved by the player (UIPos) is hit-tested where it is drawn.
function Hud.pointFor(id, x, y)
    local place = ProjectALife.UIPos
    if place == nil then return x, y end
    return place.point(id, x, y)
end

function Hud.wantsFull()
    local ux = ProjectALife.TalkUx
    if ux ~= nil and type(ux.anyOpen) == "function" then
        local ok, open = pcall(ux.anyOpen)
        if ok and open == true then return true end
    end
    if #Hud.hoverOrder == 0 or type(getMouseX) ~= "function" or type(getMouseY) ~= "function" then return false end
    local mx, my = getMouseX(), getMouseY()
    for _, id in ipairs(Hud.hoverOrder) do
        local fn = Hud.hovers[id]
        if fn ~= nil and Hud.allowed(id) then
            local px, py = Hud.pointFor(id, mx, my)
            local ok, hit = pcall(fn, px, py)
            if ok and hit == true then return true end
        end
    end
    return false
end

function Hud.paintSize(self)
    if self.screenW ~= nil and self.screenH ~= nil then return self.screenW, self.screenH end
    return self.width, self.height
end

function Hud.layerDown(layer, x, y)
    local ox = type(layer.getX) == "function" and layer:getX() or 0
    local oy = type(layer.getY) == "function" and layer:getY() or 0
    for _, id in ipairs(Hud.clickOrder) do
        local fn = Hud.clickers[id]
        if fn ~= nil and Hud.allowed(id) then
            local px, py = Hud.pointFor(id, ox + x, oy + y)
            local ok, hit = pcall(fn, px, py)
            if ok and hit == true then return true end
        end
    end
    return false
end

function Hud.register(id, order, fn)
    Hud.painters[id] = { order = order or 50, fn = fn }
    Hud.order = {}
    for key, painter in pairs(Hud.painters) do Hud.order[#Hud.order + 1] = { id = key, order = painter.order, fn = painter.fn } end
    table.sort(Hud.order, function(a, b) return a.order < b.order end)
end

function Hud.class()
    if Hud.Layer ~= nil then return Hud.Layer end
    if ISUIElement == nil or type(ISUIElement.derive) ~= "function" then return nil end
    local class = ISUIElement:derive("ALifeUI2HudLayer")
    class.prerender = Hud.noop
    class.render = Hud.render
    Hud.Layer = class
    return class
end

function Hud.noop() end

function Hud.render(self)
    local dt, now = ProjectALife.UI2Kit.tick(Hud.anim)
    local w, h = Hud.paintSize(self)
    local place = ProjectALife.UIPos
    if place ~= nil then place.frameStart() end
    for _, painter in ipairs(Hud.order) do
        if (Hud.faults[painter.id] or 0) < Hud.maxFaults and Hud.allowed(painter.id) then
            local token = nil
            if place ~= nil then
                local began, made = pcall(place.beginPaint, self, painter.id)
                if began then token = made end
            end
            local ok, err = pcall(painter.fn, self, w, h, dt, now)
            if token ~= nil then pcall(place.endPaint, self, token) end
            if not ok then
                Hud.faults[painter.id] = (Hud.faults[painter.id] or 0) + 1
                print("[ALIFE-UI2] painter " .. tostring(painter.id) .. " failed: " .. string.sub(tostring(err), 1, 160))
            end
        end
    end
end

function Hud.screen()
    local core = getCore()
    return core:getScreenWidth(), core:getScreenHeight()
end

function Hud.ensure()
    if type(getSpecificPlayer) ~= "function" or getSpecificPlayer(0) == nil then return nil end
    local w, h = Hud.screen()
    local layer = Hud.layer
    if layer ~= nil and (layer.screenW ~= w or layer.screenH ~= h) then
        pcall(layer.removeFromUIManager, layer)
        layer, Hud.layer = nil, nil
    end
    if layer == nil then
        local class = Hud.class()
        if class == nil then return nil end
        layer = class:new(0, 0, w, h)
        layer:initialise()
        layer.screenW, layer.screenH, layer.wantsFull = w, h, Hud.wantsFull
        layer.anchorRight, layer.anchorBottom = true, true
        ProjectALife.TalkUi.passThrough(layer)
        if ProjectALife.TalkUx ~= nil then ProjectALife.TalkUx.attachLayer(layer) end
        layer.onMouseDown = Hud.layerDown
        layer:addToUIManager()
        if type(layer.backMost) == "function" then layer:backMost() end
        layer:setVisible(true)
        if type(ProjectALife.TalkUi.dragPass) == "function" then ProjectALife.TalkUi.dragPass("hud", layer) end
        Hud.layer = layer
    end
    return layer
end

function Hud.restart()
    if Hud.layer ~= nil then pcall(Hud.layer.removeFromUIManager, Hud.layer) end
    Hud.layer = nil
    Hud.faults = {}
    Hud.ensure()
end

function Hud.project(x, y, z)
    if type(isoToScreenX) ~= "function" or type(isoToScreenY) ~= "function" then return nil end
    local left = type(getPlayerScreenLeft) == "function" and getPlayerScreenLeft(0) or 0
    local top = type(getPlayerScreenTop) == "function" and getPlayerScreenTop(0) or 0
    return isoToScreenX(0, x, y, z) - left, isoToScreenY(0, x, y, z) - top
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Hud.restart)) end
    if Events.OnResolutionChange ~= nil then Events.OnResolutionChange.Add(ProjectALife.TalkUi.guarded(Hud.restart)) end
    if Events.OnPlayerDeath ~= nil then
        Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(ProjectALife.TalkUi.guarded(function()
            if Hud.layer ~= nil then Hud.layer.dragHidden = nil; Hud.layer:setVisible(false) end
        end)))
    end
    if Events.OnPreUIDraw ~= nil and type(ProjectALife.TalkUi.dragSweep) == "function" then Events.OnPreUIDraw.Add(ProjectALife.TalkUi.guarded(ProjectALife.TalkUi.dragSweep)) end
    if Events.OnCreatePlayer ~= nil then Events.OnCreatePlayer.Add(ProjectALife.TalkUi.guarded(Hud.restart)) end
end

return Hud
