require "ISUI/ISUIElement"
require "ProjectALife/Tools/ALifeMarks"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/Talk/ALifeTalkUi"

ProjectALife = ProjectALife or {}

if ProjectALife.MarksOverlay ~= nil then return ProjectALife.MarksOverlay end

local Overlay = { layer = nil, class = nil, margin = 90, metrics = { frames = 0, pins = 0 } }
ProjectALife.MarksOverlay = Overlay

function Overlay.project(x, y, z)
    if type(isoToScreenX) ~= "function" or type(isoToScreenY) ~= "function" then return nil end
    local left = type(getPlayerScreenLeft) == "function" and getPlayerScreenLeft(0) or 0
    local top = type(getPlayerScreenTop) == "function" and getPlayerScreenTop(0) or 0
    return isoToScreenX(0, x, y, z) - left, isoToScreenY(0, x, y, z) - top
end

function Overlay.view()
    local core = type(getCore) == "function" and getCore() or nil
    if core == nil then return 0, 0, 1920, 1080 end
    local width = type(getPlayerScreenWidth) == "function" and getPlayerScreenWidth(0) or core:getScreenWidth()
    local height = type(getPlayerScreenHeight) == "function" and getPlayerScreenHeight(0) or core:getScreenHeight()
    return 0, 0, width, height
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

function Overlay.outline(layer, mark, floor, w, h, color, font)
    local corners = {}
    local z = math.max(mark.z1, math.min(mark.z2, floor))
    local xs = { mark.x1, mark.x2 + 1, mark.x2 + 1, mark.x1 }
    local ys = { mark.y1, mark.y1, mark.y2 + 1, mark.y2 + 1 }
    local any = false
    for index = 1, 4 do
        local sx, sy = Overlay.project(xs[index], ys[index], z)
        if sx == nil then return end
        corners[index] = { sx, sy }
        if Overlay.inView(sx, sy, w, h) then any = true end
    end
    if not any then
        local minX, maxX, minY, maxY = corners[1][1], corners[1][1], corners[1][2], corners[1][2]
        for index = 2, 4 do
            minX, maxX = math.min(minX, corners[index][1]), math.max(maxX, corners[index][1])
            minY, maxY = math.min(minY, corners[index][2]), math.max(maxY, corners[index][2])
        end
        if maxX < 0 or minX > w or maxY < 0 or minY > h then return end
    end
    for index = 1, 4 do
        local a, b = corners[index], corners[index % 4 + 1]
        layer:drawLine2(a[1], a[2], b[1], b[2], 0.95, color.r, color.g, color.b)
    end
    layer:drawTextCentre("M" .. tostring(mark.n), corners[1][1], corners[1][2] - 18, color.r, color.g, color.b, 1, font)
    Overlay.metrics.pins = Overlay.metrics.pins + 1
end

function Overlay.paint(layer)
    local Marks = ProjectALife.Marks
    local list = Marks.items
    local pending = Marks.pending
    if #list == 0 and pending == nil then return end
    local floor = Overlay.floorOf()
    if floor == nil or UIFont == nil then return end
    Overlay.metrics.frames = Overlay.metrics.frames + 1
    local c = ProjectALife.UI2Theme.skin("tools")
    local font = UIFont.Small
    local _, _, w, h = Overlay.view()
    for index = 1, #list do
        local mark = list[index]
        if mark.kind == "point" then
            if mark.z == floor then
                local sx, sy = Overlay.project(mark.x + 0.5, mark.y + 0.5, mark.z)
                if sx ~= nil and Overlay.inView(sx, sy, w, h) then
                    Overlay.pin(layer, sx, sy, "M" .. tostring(mark.n), mark.note, c.optImportant, font)
                end
            end
        elseif floor >= mark.z1 and floor <= mark.z2 then
            Overlay.outline(layer, mark, floor, w, h, c.optSelect, font)
        end
    end
    if pending ~= nil and pending.z == floor then
        local sx, sy = Overlay.project(pending.x + 0.5, pending.y + 0.5, pending.z)
        if sx ~= nil and Overlay.inView(sx, sy, w, h) then Overlay.pin(layer, sx, sy, "A", nil, c.amber, font) end
    end
end

function Overlay.make()
    if Overlay.class == nil then
        if ISUIElement == nil or type(ISUIElement.derive) ~= "function" then return nil end
        local class = ISUIElement:derive("ALifeMarksLayer")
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
    if type(ProjectALife.TalkUi.dragPass) == "function" then ProjectALife.TalkUi.dragPass("marks", layer) end
    return layer
end

function Overlay.wanted()
    local Marks = ProjectALife.Marks
    return Marks.on() and (#Marks.items > 0 or Marks.pending ~= nil)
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

ProjectALife.Marks.watch(Overlay.sync)

if type(Events) == "table" then
    if Events.OnResolutionChange ~= nil then Events.OnResolutionChange.Add(Overlay.reset) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Overlay.sync) end
end

return Overlay
