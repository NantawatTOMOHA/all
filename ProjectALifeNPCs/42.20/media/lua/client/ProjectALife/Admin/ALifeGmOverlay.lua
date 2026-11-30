require "ISUI/ISUIElement"
require "ProjectALife/Admin/ALifeGmPlan"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/Talk/ALifeTalkUi"

ProjectALife = ProjectALife or {}

if ProjectALife.GmOverlay ~= nil then return ProjectALife.GmOverlay end

local Overlay = { layer = nil, class = nil, margin = 90, metrics = { frames = 0, pins = 0, arrows = 0 } }
ProjectALife.GmOverlay = Overlay

Overlay.compass = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }

function Overlay.project(x, y, z)
    if type(isoToScreenX) ~= "function" or type(isoToScreenY) ~= "function" then return nil end
    local left = type(getPlayerScreenLeft) == "function" and getPlayerScreenLeft(0) or 0
    local top = type(getPlayerScreenTop) == "function" and getPlayerScreenTop(0) or 0
    return isoToScreenX(0, x, y, z) - left, isoToScreenY(0, x, y, z) - top
end

function Overlay.view()
    local core = type(getCore) == "function" and getCore() or nil
    if core == nil then return 1920, 1080 end
    local width = type(getPlayerScreenWidth) == "function" and getPlayerScreenWidth(0) or core:getScreenWidth()
    local height = type(getPlayerScreenHeight) == "function" and getPlayerScreenHeight(0) or core:getScreenHeight()
    return width, height
end

function Overlay.floorOf()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return nil end
    return math.floor(player:getZ())
end

function Overlay.inView(sx, sy, w, h)
    local margin = Overlay.margin
    return sx > -margin and sy > -margin and sx < w + margin and sy < h + margin
end

function Overlay.angle(dy, dx)
    if type(math.atan2) == "function" then return math.atan2(dy, dx) end
    return math.atan(dy, dx)
end

function Overlay.colorOf(entry)
    local c = ProjectALife.UI2Theme.skin("tools")
    if entry.type == "spawn" then return c.green end
    if entry.type == "place" then return c.optRisky end
    return c.amber
end

function Overlay.describe(entry)
    if entry.type == "spawn" then return "x" .. tostring(entry.count) end
    if entry.type == "place" then return tostring(entry.preset) .. " " .. tostring(entry.dir) end
    return tostring(entry.orderKind)
end

function Overlay.pin(layer, sx, sy, label, note, color, font)
    local K = ProjectALife.UI2Theme.skin("ui")
    layer:drawRect(sx - 4, sy - 4, 8, 8, 0.95, color.r, color.g, color.b)
    layer:drawRectBorder(sx - 5, sy - 5, 10, 10, 0.9, 0, 0, 0)
    layer:drawLine2(sx, sy - 5, sx, sy - 22, 0.9, color.r, color.g, color.b)
    layer:drawTextCentre(label, sx, sy - 40, color.r, color.g, color.b, 1, font)
    if note ~= nil and note ~= "" then
        local text = #note > 28 and (string.sub(note, 1, 28) .. "...") or note
        layer:drawTextCentre(text, sx, sy + 8, K.text.r, K.text.g, K.text.b, 0.9, font)
    end
    Overlay.metrics.pins = Overlay.metrics.pins + 1
end

function Overlay.arrow(layer, ax, ay, bx, by, color)
    layer:drawLine2(ax, ay, bx, by, 0.9, color.r, color.g, color.b)
    local back = Overlay.angle(ay - by, ax - bx)
    for _, turn in ipairs({ 0.45, -0.45 }) do
        layer:drawLine2(bx, by, bx + math.cos(back + turn) * 14, by + math.sin(back + turn) * 14, 0.9, color.r, color.g, color.b)
    end
    Overlay.metrics.arrows = Overlay.metrics.arrows + 1
end

function Overlay.paintEntry(layer, entry, index, floor, w, h, font)
    if entry.z ~= floor then return end
    local color = Overlay.colorOf(entry)
    local sx, sy = Overlay.project(entry.x + 0.5, entry.y + 0.5, entry.z)
    if sx == nil then return end
    local label = ProjectALife.GmPlan.label(index) .. " " .. Overlay.describe(entry)
    if entry.type == "order" and entry.squadX ~= nil and entry.squadY ~= nil then
        local ax, ay = Overlay.project(entry.squadX + 0.5, entry.squadY + 0.5, entry.z)
        if ax ~= nil and (Overlay.inView(ax, ay, w, h) or Overlay.inView(sx, sy, w, h)) then
            layer:drawRect(ax - 3, ay - 3, 6, 6, 0.9, color.r, color.g, color.b)
            Overlay.arrow(layer, ax, ay, sx, sy, color)
        end
    end
    if not Overlay.inView(sx, sy, w, h) then return end
    Overlay.pin(layer, sx, sy, label, entry.note, color, font)
    local vector = entry.type == "place" and Overlay.compass[entry.dir] or nil
    if vector ~= nil then
        local tx, ty = Overlay.project(entry.x + 0.5 + vector[1] * 1.5, entry.y + 0.5 + vector[2] * 1.5, entry.z)
        if tx ~= nil then Overlay.arrow(layer, sx, sy, tx, ty, color) end
    end
end

function Overlay.paint(layer)
    local Plan = ProjectALife.GmPlan
    if #Plan.items == 0 then return end
    local floor = Overlay.floorOf()
    if floor == nil or UIFont == nil then return end
    Overlay.metrics.frames = Overlay.metrics.frames + 1
    local w, h = Overlay.view()
    for index = 1, #Plan.items do
        Overlay.paintEntry(layer, Plan.items[index], index, floor, w, h, UIFont.Small)
    end
end

function Overlay.make()
    if Overlay.class == nil then
        if ISUIElement == nil or type(ISUIElement.derive) ~= "function" then return nil end
        local class = ISUIElement:derive("ALifeGmPlanLayer")
        function class:render()
            Overlay.paint(self)
        end
        Overlay.class = class
    end
    local core = type(getCore) == "function" and getCore() or nil
    local width = core ~= nil and core:getScreenWidth() or 1920
    local height = core ~= nil and core:getScreenHeight() or 1080
    local layer = Overlay.class:new(0, 0, width, height)
    layer:initialise()
    ProjectALife.TalkUi.passThrough(layer)
    layer:addToUIManager()
    if type(layer.backMost) == "function" then layer:backMost() end
    layer:setVisible(true)
    if type(ProjectALife.TalkUi.dragPass) == "function" then ProjectALife.TalkUi.dragPass("gm", layer) end
    return layer
end

function Overlay.wanted()
    local Plan = ProjectALife.GmPlan
    return Plan.on() and #Plan.items > 0
end

function Overlay.sync()
    if Overlay.wanted() then
        if Overlay.layer == nil then Overlay.layer = Overlay.make() end
    elseif Overlay.layer ~= nil then
        Overlay.layer:removeFromUIManager()
        Overlay.layer = nil
    end
end

function Overlay.reset()
    if Overlay.layer ~= nil then Overlay.layer:removeFromUIManager() end
    Overlay.layer = nil
    Overlay.sync()
end

ProjectALife.GmPlan.watch(Overlay.sync)

if type(Events) == "table" then
    if Events.OnResolutionChange ~= nil then Events.OnResolutionChange.Add(Overlay.reset) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Overlay.sync) end
end

return Overlay
