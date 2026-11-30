require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local Fx = { row = "ui_folderdrag", slideMs = 140, settleMs = 160, moveStart = 5, holdMs = 150, holdMove = 2, scale = 1.03, margin = 1 }
ProjectALife.FolderDragFx = Fx

function Fx.active()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(Fx.row) == true
end

function Fx.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Fx.ease(t)
    t = tonumber(t) or 0
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = 1 - t
    return 1 - u * u * u
end

function Fx.mix(from, to, t, mixer)
    return from + (to - from) * (mixer or Fx.ease)(t)
end

function Fx.ready(distance, heldMs)
    distance, heldMs = tonumber(distance) or 0, tonumber(heldMs) or 0
    if distance >= Fx.moveStart then return true end
    return heldMs >= Fx.holdMs and distance >= Fx.holdMove
end

function Fx.slotIndex(centers, heldIdx, movable, pointerY)
    local index = 1
    for position = 1, movable do
        if position ~= heldIdx and pointerY > centers[position] then index = index + 1 end
    end
    if index > movable then return movable end
    return index
end

function Fx.targets(blocks, heldIdx, newIdx, movable)
    local y = blocks[1].baseY
    for slot = 1, movable do
        local occupant = heldIdx
        if slot ~= newIdx then
            local other = slot < newIdx and slot or slot - 1
            occupant = other < heldIdx and other or other + 1
        end
        local block = blocks[occupant]
        local want = y - block.baseY
        if block.to ~= want then
            block.from, block.t0, block.to = block.cur, Fx.now(), want
        end
        y = y + block.h
    end
end

function Fx.dropTarget(ids, heldIdx, newIdx)
    if newIdx == heldIdx or ids[newIdx] == nil then return nil, false end
    return ids[newIdx], newIdx > heldIdx
end

function Fx.outside(mouseX, mouseY, x, y, w, h, margin)
    return mouseX < x - margin or mouseX > x + w + margin or mouseY < y - margin or mouseY > y + h + margin
end

function Fx.clampScroll(offset, maxOffset)
    offset, maxOffset = tonumber(offset) or 0, math.max(0, tonumber(maxOffset) or 0)
    if offset < 0 then return 0 end
    if offset > maxOffset then return maxOffset end
    return offset
end

function Fx.build(window)
    local panels = window.factionCards or {}
    local blocks, current = {}, nil
    for _, panel in ipairs(panels) do
        if panel.entry ~= nil and panel.entry.kind == "folder" then
            current = { header = panel, panels = { panel }, ids = panel.folderId, movable = panel.entry.folder ~= nil, baseY = panel:getY(),
                cur = 0, from = 0, to = 0, t0 = 0, last = 0 }
            blocks[#blocks + 1] = current
        elseif current ~= nil then
            current.panels[#current.panels + 1] = panel
        end
        if current ~= nil then panel.fxRel = panel:getY() - current.baseY end
    end
    local movable = 0
    for index, block in ipairs(blocks) do
        local nextBlock = blocks[index + 1]
        local lastPanel = block.panels[#block.panels]
        block.h = nextBlock ~= nil and (nextBlock.baseY - block.baseY) or (lastPanel:getY() + lastPanel:getHeight() - block.baseY + ProjectALife.CreatorScreen.px(4))
        if block.movable then movable = movable + 1 end
    end
    return blocks, movable
end

function Fx.begin(window, drag)
    local blocks, movable = Fx.build(window)
    local held
    for index, block in ipairs(blocks) do
        if block.ids == drag.folderId and block.movable then held = index end
    end
    if held == nil or movable < 1 then return false end
    local ids = {}
    local centers = {}
    for index = 1, movable do
        ids[index] = blocks[index].ids
        centers[index] = blocks[index].baseY + blocks[index].h / 2
        if not blocks[index].movable then return false end
    end
    local area = window.factionCardsArea
    local header = blocks[held].header
    local fx = { blocks = blocks, movable = movable, held = held, slot = held, ids = ids, centers = centers, heldH = blocks[held].h,
        grabX = Fx.mouseX() - header:getAbsoluteX(), grabY = Fx.mouseY() - header:getAbsoluteY(), header = header, area = area,
        ph = { cur = blocks[held].baseY, from = blocks[held].baseY, to = blocks[held].baseY, t0 = 0 }, releasing = nil }
    for _, panel in ipairs(blocks[held].panels) do
        panel.fxHeld = true
        if panel ~= header then panel:setVisible(false) end
    end
    local base = header.prerender
    fx.basePrerender = base
    header.prerender = function(self)
        if self.fxHeld then return end
        base(self)
    end
    for _, name in ipairs({ "moveUpButton", "moveDownButton", "renameButton" }) do
        if header[name] ~= nil then header[name]:setVisible(false) end
    end
    drag.fx = fx
    return true
end

function Fx.mouseX()
    if type(getMouseX) == "function" then return getMouseX() end
    return 0
end

function Fx.mouseY()
    if type(getMouseY) == "function" then return getMouseY() end
    return 0
end

function Fx.note(window, drag)
    if drag.active then return end
    if drag.startMs == nil then drag.startMs = Fx.now() end
    if not Fx.ready(drag.distance, Fx.now() - drag.startMs) then return end
    Fx.begin(window, drag)
    drag.active = true
end

function Fx.apply(block, now)
    if block.cur == block.to then return end
    local t = (now - block.t0) / Fx.slideMs
    local value = t >= 1 and block.to or Fx.mix(block.from, block.to, t)
    block.cur = value
    local y = math.floor(block.baseY + value + 0.5)
    if y ~= block.last then
        block.last = y
        for _, panel in ipairs(block.panels) do panel:setY(y + panel.fxRel) end
    end
end

function Fx.step(window, drag)
    local fx = drag.fx
    local now = Fx.now()
    if fx.releasing == nil then
        local pointer = Fx.mouseY() - fx.area:getAbsoluteY() - fx.grabY + fx.heldH / 2
        local slot = Fx.slotIndex(fx.centers, fx.held, fx.movable, pointer)
        if slot ~= fx.slot then
            fx.slot = slot
            Fx.targets(fx.blocks, fx.held, slot, fx.movable)
        end
    end
    for _, block in ipairs(fx.blocks) do Fx.apply(block, now) end
    return now
end

function Fx.release(window, drag)
    local fx = drag.fx
    local area = fx.area
    local cancel = Fx.outside(Fx.mouseX(), Fx.mouseY(), area:getAbsoluteX(), area:getAbsoluteY(), area:getWidth(), area:getHeight(), fx.header:getHeight() * Fx.margin)
    if cancel and fx.slot ~= fx.held then
        fx.slot = fx.held
        Fx.targets(fx.blocks, fx.held, fx.held, fx.movable)
    end
    local held = fx.blocks[fx.held]
    fx.releasing = { t0 = Fx.now(), x0 = fx.ghostX or (Fx.mouseX() - fx.grabX), y0 = fx.ghostY or (Fx.mouseY() - fx.grabY),
        x1 = fx.header:getAbsoluteX(), cancel = cancel }
    return true
end

function Fx.finish(window, drag)
    local fx = drag.fx
    local cancel = fx.releasing.cancel
    local target, after = Fx.dropTarget(fx.ids, fx.held, fx.slot)
    if cancel or target == nil then
        Fx.restore(window, drag)
        return
    end
    drag.fx = nil
    local creator = ProjectALife.CreatorScreen
    creator.commitFolderMove(window, drag.folderId, target, after)
end

function Fx.restore(window, drag)
    local fx = drag.fx
    for _, block in ipairs(fx.blocks) do
        for _, panel in ipairs(block.panels) do
            panel:setY(block.baseY + panel.fxRel)
            panel.fxHeld = nil
            panel:setVisible(true)
        end
    end
    fx.header.prerender = fx.basePrerender
    window.folderDrag = nil
end

function Fx.render(window, drag)
    local fx = drag.fx
    local now = Fx.step(window, drag)
    local mx, my = Fx.mouseX(), Fx.mouseY()
    local wx, wy = window:getAbsoluteX(), window:getAbsoluteY()
    local header = fx.header
    local x, y = mx - fx.grabX, my - fx.grabY
    local area = fx.area
    local held = fx.blocks[fx.held]
    local slotY = area:getAbsoluteY() + held.baseY + (fx.releasing ~= nil and held.to or held.cur)
    local rel = fx.releasing
    if rel ~= nil then
        local t = (now - rel.t0) / Fx.settleMs
        local e = Fx.ease(t)
        x = rel.x0 + (rel.x1 - rel.x0) * e
        y = rel.y0 + (slotY - rel.y0) * e
        if t >= 1 then
            Fx.finish(window, drag)
            return
        end
    end
    fx.ghostX, fx.ghostY = x, y
    Fx.paint(window, drag, x - wx, y - wy, slotY - wy, area:getAbsoluteX() - wx, rel ~= nil)
end

function Fx.paint(window, drag, x, y, slotY, slotX, settling)
    local Kit = ProjectALife.UI2Kit
    local K = ProjectALife.UI2Theme.skin("ui")
    local fx = drag.fx
    local header = fx.header
    local entry = header.entry
    local w, h = header:getWidth(), header:getHeight()
    local gw, gh = math.floor(w * Fx.scale), math.floor(h * Fx.scale)
    local gx, gy = math.floor(x - (gw - w) / 2), math.floor(y - (gh - h) / 2)
    Kit.rect(window, slotX, slotY, w, h, K.ink, 0.5)
    Kit.frame(window, slotX, slotY, w, h, K.accentDim, 0.7)
    local lift = settling and 0 or 4
    Kit.rect(window, gx + lift, gy + lift, gw, gh, K.ink, 0.45)
    Kit.rect(window, gx, gy, gw, gh, K.panel, 0.9)
    Kit.rect(window, gx, gy, 3, gh, K.accent, 0.9)
    Kit.frame(window, gx, gy, gw, gh, K.accent, 0.9)
    local font = UIFont.Small
    local fh = Kit.fontH(font)
    local ty = gy + math.floor((gh - fh) / 2)
    local collapsed = entry.folder and entry.folder.collapsed or entry.collapsed == true
    Kit.text(window, collapsed and ">" or "v", gx + 10, ty, K.textMuted, 0.9, font)
    local count = tostring(entry.count or 0)
    local countW = Kit.measure(font, count)
    Kit.textRight(window, count, gx + gw - 12, ty, K.textMuted, 0.9, font)
    local name = Kit.fit(font, string.upper(tostring(entry.name or "")), math.max(10, gw - 28 - countW - 24))
    Kit.text(window, name, gx + 28, ty, K.text, 0.9, font)
end

return Fx
