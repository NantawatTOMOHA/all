




require "Viewpoint_InvStyle"
require "Viewpoint_InvData"

ViewpointInvBar = {}
local B = ViewpointInvBar
B.__index = B
local S = ViewpointInvStyle
local D = ViewpointInvData

local PLAYER = 0

local ROWS = 2


local controlList

local function controls()
    if controlList then return controlList end
    local W = D.words
    local click, drag = W("Click", "Click"), W("Drag", "Drag")
    local ctrl, alt, shift = W("KeyCtrl", "Ctrl"), W("KeyAlt", "Alt"), W("KeyShift", "Shift")
    controlList = {
        { drag, W("CtlMove", "Move") },
        { ctrl .. "+" .. click, W("CtlAcross", "Send across") },
        { W("DoubleClick", "Double-click"), W("CtlUse", "Use") },
        { W("RightClick", "Right-click"), W("CtlActions", "Actions") },
        { alt .. "+" .. click, W("CtlEquip", "Equip") },
        { shift .. "+" .. drag, W("CtlSplit", "Split") },
        { shift .. "+" .. click, W("CtlAdd", "Add to selection") },
        { W("Wheel", "Wheel"), W("CtlWorn", "Next worn item in a slot") },
    }
    local lines = { W("CtlTitle", "Mouse controls") }
    for _, c in ipairs(controlList) do table.insert(lines, c[1] .. ":  " .. c[2]) end
    controlList.lines = lines
    return controlList
end


local glyphs = {}

local function glyph(button)
    local pads = Viewpoint and Viewpoint.Pads
    local path = pads and pads.glyph(button) or ""
    if path == "" then return nil end
    glyphs[path] = glyphs[path] or getTexture(path)
    return glyphs[path]
end

function B.new()
    return setmetatable({ hits = {}, x = 0, y = 0, w = 0, h = 0 }, B)
end


function B:layout(x, y, w, h, m, side)
    self.x, self.y, self.w, self.h, self.m, self.side = x, y, w, h, m, side
end

local function hit(self, x, y, w, h, target)
    table.insert(self.hits, { x = x, y = y, w = w, h = h, target = target })
end



function B:prompts(ui, rows)
    local m = self.m
    local size = math.floor((self.h - m.pad * 2) / #rows)
    local right = self.x + self.side - m.pad
    for i, row in ipairs(rows) do
        local x, y = self.x + m.pad, self.y + m.pad + (i - 1) * size
        for _, prompt in ipairs(row) do
            local wx = x + #prompt[1] * size + m.gap
            local width = getTextManager():MeasureStringX(UIFont.Small, prompt[2])
            if wx + width > right then break end
            for j, button in ipairs(prompt[1]) do S.icon(ui, glyph(button), x + (j - 1) * size, y, size) end
            S.text(ui, prompt[2], wx, y + math.floor((size - m.font) / 2), S.muted)
            x = wx + width + m.pad * 2
        end
    end
end



local function placeCaps(list, m, left, right, rows, extra)
    local spots, x, row = {}, left, 1
    for _, c in ipairs(list) do
        local w = S.keyCapWidth(m, c[1], c[2])
        if x + w > (row == rows and right - extra or right) and x > left then
            if row == rows then break end
            row, x = row + 1, left
        end
        if x + w > (row == rows and right - extra or right) then break end
        table.insert(spots, { x = x, row = row, w = w })
        x = x + w + m.pad
    end
    return spots, x, row
end



function B:controls(ui)
    local m, list = self.m, controls()
    local rows = ROWS
    local h = math.floor((self.h - m.pad * 2 - m.gap * (rows - 1)) / rows)
    if h < m.font then rows, h = 1, math.min(self.h - m.pad * 2, m.font + m.gap * 2) end
    h = math.min(h, m.font + S.px(m, 4))
    local left, right = self.x + m.pad, self.x + self.side - m.pad
    local spots, x, row = placeCaps(list, m, left, right, rows, S.keyCapWidth(m, "?", ""))
    local more = #spots < #list
    local top = self.y + math.floor((self.h - rows * h - (rows - 1) * m.gap) / 2)
    for i, spot in ipairs(spots) do
        S.keyCap(ui, m, spot.x, top + (spot.row - 1) * (h + m.gap), h, list[i][1], list[i][2])
    end
    local y = top + (row - 1) * (h + m.gap)
    local w = S.keyCap(ui, m, x, y, h, "?", "", not more)
    hit(self, x, y, w, h, { kind = "controls", lines = list.lines })
end



function B:render(ui, view)
    self.hits = {}
    local over = view.hover
    if view.drag and over and over.kind == "hotbar" then
        S.edge(ui, over.x, over.y, over.w, over.h, view.drag.attaches[over.index] and S.drop or S.refuse)
    end
    if not view.padMode and view.config.controls == false then return end
    S.box(ui, self.x, self.y, self.side, self.h)
    hit(self, self.x, self.y, self.side, self.h, { kind = "bar" })
    if view.padMode then
        self:prompts(ui, view:padPrompts())
    else
        self:controls(ui)
    end
end


function B:hit(mx, my)
    for i = #self.hits, 1, -1 do
        local h = self.hits[i]
        if mx >= h.x and mx < h.x + h.w and my >= h.y and my < h.y + h.h then return h.target end
    end
    return nil
end



function B.hotbarAt(ui, mx, my)
    local hotbar = getPlayerHotbar(PLAYER)
    if not hotbar or not hotbar:isVisible() then return nil end
    local ox, oy = hotbar:getAbsoluteX() - ui:getAbsoluteX(), hotbar:getAbsoluteY() - ui:getAbsoluteY()
    local i = hotbar:getSlotIndexAt(mx - ox, my - oy)
    local slot = hotbar.availableSlot[i]
    if not slot then return nil end
    return { kind = "hotbar", index = i, item = hotbar.attachedItems[i], slot = slot,
             x = ox + hotbar.margins + 1 + (i - 1) * (hotbar.slotWidth + hotbar.slotPad),
             y = oy + hotbar.margins + 1, w = hotbar.slotWidth, h = hotbar.slotHeight }
end


function B.slotName(slot)
    return getTextOrNull("IGUI_HotbarAttachment_" .. slot.slotType) or slot.name
end
