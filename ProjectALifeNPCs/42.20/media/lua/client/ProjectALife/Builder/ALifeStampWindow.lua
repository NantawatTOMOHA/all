require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISTickBox"
require "ISUI/ISWorldObjectContextMenu"
require "ProjectALife/Builder/ALifeBuildWindow"
require "ProjectALife/Builder/ALifeBuildTools"
require "ProjectALife/Builder/ALifeStampClient"

ProjectALife = ProjectALife or {}

ALifeStampWindow = ISCollapsableWindow:derive("ALifeStampWindow")
ALifeStampWindow.instance = nil
ALifeStampWindow.lastState = nil
ALifeStampWindow.confirmMs = 4000
ALifeStampWindow.saveEveryMs = 1500
ALifeStampWindow.prefsFile = "alife_stamp_prefs.txt"
ALifeStampWindow.prefKeys = { "font", "x", "y", "w", "h", "replace" }
ALifeStampWindow.capture = "(last capture)"
ALifeStampWindow.none = "(pick one)"
ALifeStampWindow.rotations = { [0] = "0 degrees", [1] = "90 degrees", [2] = "180 degrees", [3] = "270 degrees" }
ProjectALife.BuilderStampWindow = ALifeStampWindow

function ALifeStampWindow.stack(m, th, rh, resultH)
    local row = m.bh + m.gap
    local head = m.lh + m.gap + 2
    local p = {}
    local y = th + m.pad
    p.top1 = y - math.floor(m.pad / 2)
    y = y + head
    p.r1 = y
    y = y + row
    p.r2 = y
    y = y + row
    p.sum = y
    y = y + m.lh * 2 + m.gap
    p.end1 = y
    y = y + m.pad
    p.top2 = y - math.floor(m.pad / 2)
    y = y + head
    p.r3 = y
    y = y + row
    p.r4 = y
    y = y + row
    p.r5 = y
    y = y + row
    p.r6 = y
    y = y + m.lh + m.gap
    p.tgt = y
    y = y + m.lh + m.gap
    p.end2 = y
    y = y + m.pad
    p.top3 = y - math.floor(m.pad / 2)
    y = y + head
    p.r7 = y
    y = y + row
    p.bar = y
    y = y + math.floor(m.lh * 0.7) + m.gap
    p.result = y
    y = y + resultH + m.gap
    p.end3 = y
    y = y + m.pad
    p.top4 = y - math.floor(m.pad / 2)
    y = y + head
    p.r8 = y
    y = y + row
    p.end4 = y
    y = y + m.pad
    p.hint = y
    p.status = y + m.lh + m.gap
    y = y + m.lh * 4 + m.gap * 2
    p.r9 = y
    y = y + row
    p.total = y + rh
    return p
end

function ALifeStampWindow.neededHeight(m, th, rh)
    return ALifeStampWindow.stack(m, th, rh, m.resultMin).total
end

function ALifeStampWindow.neededWidth(m)
    return math.max(m.lh * 34, 460)
end

function ALifeStampWindow.fitFont(wanted, th, rh)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local sw, sh = W.screen()
    local index = wanted
    while index > 1 do
        local m = W.metrics(index)
        if S.neededHeight(m, th, rh) <= sh - W.margin and S.neededWidth(m) <= sw - W.margin then break end
        index = index - 1
    end
    return index
end

function ALifeStampWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    self.c = {}
    local c = self.c
    c.list = W.combo(self, { S.none }, S.onList, "Blueprints saved with the Builder, and the last capture.")
    c.refresh = W.button(self, "Refresh list", S.onRefresh, "Read the list of saved blueprints again.")
    c.file = W.entry(self, "", "A blueprint file name without alife_bp_ and .txt, for example mybase.")
    c.load = W.button(self, "Load file", S.onLoad, "Read that blueprint from the Zomboid/Lua folder.")
    c.pick = W.button(self, "Pick target square", S.onPick, "Then click the square the blueprint's anchor goes on.")
    c.mine = W.button(self, "Use my square", S.onMine, "Use the square you stand on as the target.")
    c.dzMinus = W.button(self, "-", S.onDzMinus, "Put the stamp one floor lower.")
    c.dzPlus = W.button(self, "+", S.onDzPlus, "Put the stamp one floor higher.")
    c.left = W.button(self, "Turn left", S.onLeft, "Turn the stamp a quarter turn counter-clockwise.")
    c.right = W.button(self, "Turn right", S.onRight, "Turn the stamp a quarter turn clockwise.")
    c.replace = W.tick(self, "Replace what is there", S.onReplace,
        "Also stamp over player built objects, safehouses and items, and remove what is in the way. Off is safer.")
    c.preview = W.button(self, "Preview", S.onPreview, "Check the target without changing anything.")
    c.cancel = W.button(self, "Cancel", S.onCancel, "Stop the check or the placing.")
    c.result = W.entry(self, "", "What the preview found.")
    c.result:setMultipleLine(true)
    c.result:setEditable(false)
    c.place = W.button(self, "Place stamp", S.onPlace, "Build it for real. Click twice to confirm.")
    c.undo = W.button(self, "Undo last stamp", S.onUndo, "Take back the most recent stamp.")
    c.font = W.button(self, "Text", S.onFont, "Change the size of the text and buttons.")
    c.close = W.button(self, "Close", S.onClose, "Close this window.")
    self.fontIndex = S.fitFont(self.fontIndex or 1, self:titleBarHeight(), self:resizeWidgetHeight())
    self.cache = {}
    S.applyFont(self)
    S.fillList(self)
    S.refit(self)
    S.sync(self)
end

function ALifeStampWindow.applyFont(self)
    local W = ALifeBuildWindow
    local m = W.metrics(self.fontIndex)
    self.m = m
    local c = self.c
    for _, key in ipairs({ "refresh", "load", "pick", "mine", "dzMinus", "dzPlus", "left", "right", "preview", "cancel",
        "place", "undo", "font", "close" }) do
        c[key]:setFont(m.font)
    end
    c.list.font = m.font
    c.file:setFont(m.font)
    c.result:setFont(m.font)
    c.replace:setFont(m.font)
    if type(c.replace.setWidthToFit) == "function" then c.replace:setWidthToFit() end
end

function ALifeStampWindow.fillList(self)
    local S = ALifeStampWindow
    local combo = self.c.list
    local names = { S.none }
    local last = self.state
    if self.lastCapture ~= nil then names[#names + 1] = S.capture end
    for index = 1, #last.stems do names[#names + 1] = last.stems[index] end
    if type(combo.clear) == "function" then
        combo:clear()
    else
        combo.options = {}
    end
    for index = 1, #names do combo:addOptionWithData(names[index], names[index]) end
    combo.selected = 1
    for index = 1, #names do
        if names[index] == (last.stem or "") then combo.selected = index end
    end
end

function ALifeStampWindow.layout(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local m, c = self.m, self.c
    local th, rh = self:titleBarHeight(), self:resizeWidgetHeight()
    self.draws, self.panels, self.slots = {}, {}, {}
    local base = S.stack(m, th, rh, 0)
    local free = self.height - base.total
    local resultH = math.max(m.resultMin, free)
    local p = S.stack(m, th, rh, resultH)
    local row = m.bh + m.gap
    W.head(self, "1", "Pick the blueprint", p.top1 + math.floor(m.pad / 2))
    W.row(self, p.r1, m.bh, { { c = c.list, weight = 3 }, { c = c.refresh, weight = 1 } })
    W.row(self, p.r2, m.bh, { { label = "File" }, { c = c.file, weight = 3 }, { c = c.load, weight = 1 } })
    self.slots.sum = { x = m.pad, y = p.sum }
    W.panel(self, p.top1, p.end1)
    W.head(self, "2", "Choose where", p.top2 + math.floor(m.pad / 2))
    W.row(self, p.r3, m.bh, { { c = c.pick, weight = 1 }, { c = c.mine, weight = 1 } })
    W.row(self, p.r4, m.bh, { { label = "Floors up" }, { c = c.dzMinus, fixed = m.bh }, { slot = "dz" },
        { c = c.dzPlus, fixed = m.bh } })
    W.row(self, p.r5, m.bh, { { label = "Turn" }, { c = c.left, weight = 1 }, { c = c.right, weight = 1 } })
    W.row(self, p.r6, m.lh, { { c = c.replace, weight = 1 } })
    c.replace:setHeight(m.lh + 2)
    self.slots.tgt = { x = m.pad, y = p.tgt }
    W.panel(self, p.top2, p.end2)
    W.head(self, "3", "Check", p.top3 + math.floor(m.pad / 2))
    W.row(self, p.r7, m.bh, { { c = c.preview, weight = 3 }, { c = c.cancel, weight = 1 } })
    self.slots.bar = { x = m.pad, y = p.bar, w = self.width - 2 * m.pad, h = math.floor(m.lh * 0.7) }
    W.place(c.result, m.pad, p.result, self.width - 2 * m.pad, resultH)
    W.panel(self, p.top3, p.end3)
    W.head(self, "4", "Place", p.top4 + math.floor(m.pad / 2))
    W.row(self, p.r8, m.bh, { { c = c.place, weight = 2 }, { c = c.undo, weight = 1 } })
    W.panel(self, p.top4, p.end4)
    self.slots.hint = { x = m.pad, y = p.hint }
    self.slots.status = { x = m.pad, y = p.status }
    W.row(self, p.r9, m.bh, { { c = c.font, weight = 1 }, { c = c.close, weight = 1 } })
    self.laidW, self.laidH, self.laidFont = self.width, self.height, self.fontIndex
    self.minimumWidth = S.neededWidth(m)
    self.minimumHeight = S.neededHeight(m, th, rh)
    self.rowHeight = row
end

function ALifeStampWindow.refit(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local sw, sh = W.screen()
    local m = self.m
    local needW = S.neededWidth(m)
    local needH = S.neededHeight(m, self:titleBarHeight(), self:resizeWidgetHeight())
    self.minimumWidth, self.minimumHeight = needW, needH
    self:setWidth(math.min(sw - W.margin, math.max(self.width, needW)))
    self:setHeight(math.min(sh - W.margin, math.max(self.height, needH)))
    W.clamp(self)
    S.layout(self)
end

function ALifeStampWindow.availability(self)
    local Client = ProjectALife.BuilderStampClient
    local s = self.state
    local a = {}
    local why = Client.problem(s)
    if why == nil and Client.busy(s) then why = "Wait for the current step to finish." end
    a.preview = { ok = why == nil, why = why }
    local placeWhy = why
    if placeWhy == nil then
        if s.server == nil or s.server.sig ~= Client.signature(s) then
            placeWhy = "Preview this exact target first (step 3)."
        elseif s.server.canPlace ~= true then
            placeWhy = Client.blockerLine(s.server)
        end
    end
    a.place = { ok = placeWhy == nil, why = placeWhy }
    local undoWhy = nil
    if not Client.allowed(s) then
        undoWhy = "You need admin or GM access."
    elseif Client.busy(s) then
        undoWhy = "Wait for the current step to finish."
    end
    a.undo = { ok = undoWhy == nil, why = undoWhy }
    a.cancel = { ok = Client.busy(s), why = "Nothing is running." }
    local loadWhy = nil
    if Client.busy(s) or s.loading ~= nil then loadWhy = "Wait for the current step to finish." end
    a.load = { ok = loadWhy == nil, why = loadWhy }
    return a
end

function ALifeStampWindow.changed(self, key, value)
    if self.cache[key] == value then return false end
    self.cache[key] = value
    return true
end

function ALifeStampWindow.resultText(self)
    local Client = ProjectALife.BuilderStampClient
    local s = self.state
    if Client.busy(s) then return "Working..." end
    if s.loading ~= nil then return "Reading the blueprint..." end
    local summary = s.server or s.localSummary
    if summary == nil then
        if s.done ~= nil then return Client.doneLine(s.done) end
        return "Nothing checked yet. Pick a blueprint (step 1), a target (step 2), then press Preview."
    end
    local lines = Client.summaryLines(summary)
    if s.server == nil then lines[#lines + 1] = "(your game's own view; the server's check comes next)" end
    return table.concat(lines, "\n")
end

function ALifeStampWindow.sync(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local Client = ProjectALife.BuilderStampClient
    local s = self.state
    local c = self.c
    local a = S.availability(self)
    W.action(self, "preview", a.preview, nil, "Check the target without changing anything.")
    W.action(self, "place", a.place, nil, "Build it for real. Click twice to confirm.")
    W.action(self, "undo", a.undo, nil, "Take back the most recent stamp.")
    W.action(self, "load", a.load, nil, "Read that blueprint from the Zomboid/Lua folder.")
    W.setEnabled(c.cancel, a.cancel.ok)
    c.place:setTitle(self.armed == "place" and "Click to confirm" or "Place stamp")
    c.pick:setTitle(self.mode == "target" and "Cancel (click now)" or "Pick target square")
    c.font:setTitle(W.fontLabels[self.fontIndex])
    local text = S.resultText(self)
    if S.changed(self, "result", text) then c.result:setText(text) end
    self.armedPlace = self.armed == "place"
    self.busy = Client.busy(s)
end

function ALifeStampWindow.disarm(self)
    self.armed, self.armedAt = nil, nil
end

function ALifeStampWindow.confirm(self, key)
    local S = ALifeStampWindow
    if self.armed == key then
        S.disarm(self)
        return true
    end
    self.armed = key
    self.armedAt = ALifeBuildWindow.now()
    S.sync(self)
    return false
end

function ALifeStampWindow.setMode(self, mode)
    if self.dragging then ISWorldObjectContextMenu.disableWorldMenu = false end
    self.mode = mode
    self.dragging = false
    if mode ~= nil and ProjectALife.BuilderClickGuard ~= nil then ProjectALife.BuilderClickGuard.install() end
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onList(self, combo)
    local S = ALifeStampWindow
    local value = ALifeBuildWindow.comboValue(combo, S.none)
    if value == S.none then return end
    local Client = ProjectALife.BuilderStampClient
    if value == S.capture then
        if self.lastCapture ~= nil then
            Client.loadLines(self.state, self.lastCapture.lines, self.lastCapture.stem, true)
        end
    else
        Client.loadStem(self.state, value, true)
    end
    S.sync(self)
end

function ALifeStampWindow.onRefresh(self)
    local S = ALifeStampWindow
    ProjectALife.BuilderStampClient.refreshStems(self.state)
    S.pullCapture(self)
    S.fillList(self)
    ProjectALife.BuilderStampClient.say(self.state, "info", "Found " .. #self.state.stems .. " saved blueprints.")
    S.sync(self)
end

function ALifeStampWindow.onLoad(self)
    local text = self.c.file:getText()
    ProjectALife.BuilderStampClient.loadStem(self.state, text, true)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onPick(self)
    local S = ALifeStampWindow
    if self.mode == "target" then
        S.setMode(self, nil)
    else
        S.setMode(self, "target")
    end
end

function ALifeStampWindow.onMine(self)
    local x, y, z = ALifeBuildWindow.playerSquare(self.playerNum)
    ProjectALife.BuilderStampClient.setTarget(self.state, x, y, z)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onDzMinus(self)
    ProjectALife.BuilderStampClient.shift(self.state, -1)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onDzPlus(self)
    ProjectALife.BuilderStampClient.shift(self.state, 1)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onLeft(self)
    ProjectALife.BuilderStampClient.turn(self.state, -1)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onRight(self)
    ProjectALife.BuilderStampClient.turn(self.state, 1)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onReplace(self, index, selected)
    ProjectALife.BuilderStampClient.setReplace(self.state, selected == true)
    ALifeStampWindow.savePrefs(self)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onPreview(self)
    local S = ALifeStampWindow
    S.setMode(self, nil)
    ProjectALife.BuilderStampClient.preview(self.state)
    S.sync(self)
end

function ALifeStampWindow.onCancel(self)
    ProjectALife.BuilderStampClient.cancel(self.state)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onPlace(self)
    local S = ALifeStampWindow
    local a = S.availability(self)
    if not a.place.ok then
        ProjectALife.BuilderStampClient.say(self.state, "error", "Cannot place: " .. tostring(a.place.why))
        S.sync(self)
        return
    end
    if not S.confirm(self, "place") then return end
    ProjectALife.BuilderStampClient.place(self.state)
    S.sync(self)
end

function ALifeStampWindow.onUndo(self)
    ProjectALife.BuilderStampClient.undo(self.state)
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.onFont(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local wanted = self.fontIndex + 1
    if wanted > #W.fontNames then wanted = 1 end
    self.fontIndex = S.fitFont(wanted, self:titleBarHeight(), self:resizeWidgetHeight())
    self.fontWanted = wanted
    S.applyFont(self)
    S.refit(self)
    S.savePrefs(self)
    S.sync(self)
end

function ALifeStampWindow.onClose(self)
    self:close()
end

function ALifeStampWindow.pullCapture(self)
    local builder = ALifeBuildWindow ~= nil and ALifeBuildWindow.lastState or nil
    local result = builder ~= nil and builder.result or nil
    if result ~= nil and type(result.lines) == "table" and #result.lines > 0 then
        self.lastCapture = { lines = result.lines, stem = result.stem }
    end
end

function ALifeStampWindow:onMouseDownOutside(x, y)
    ISCollapsableWindow.onMouseDownOutside(self, x, y)
    if self.mode == nil or self.playerNum ~= 0 then return end
    local wx, wy, wz = ALifeBuildWindow.mouseSquare(self)
    if wx == nil then return end
    self.downX, self.downY, self.downZ = wx, wy, wz
    self.dragging = true
    ISWorldObjectContextMenu.disableWorldMenu = true
end

function ALifeStampWindow:onMouseUpOutside(x, y)
    ISCollapsableWindow.onMouseUpOutside(self, x, y)
    ALifeStampWindow.release(self)
end

function ALifeStampWindow:onMouseUp(x, y)
    ISCollapsableWindow.onMouseUp(self, x, y)
    ALifeStampWindow.release(self)
end

function ALifeStampWindow.release(self)
    if not self.dragging then return end
    self.dragging = false
    ISWorldObjectContextMenu.disableWorldMenu = false
    if self.mode == "target" then
        ProjectALife.BuilderStampClient.setTarget(self.state, self.downX, self.downY, self.downZ)
        ALifeStampWindow.setMode(self, nil)
    end
    ALifeStampWindow.sync(self)
end

function ALifeStampWindow.footprint(self)
    local s = self.state
    if s.bp == nil or s.bp.box == nil or s.x == nil then return nil end
    local Plan = ProjectALife.BuilderPlan
    local b = s.bp.box
    local xs, ys = {}, {}
    local corners = { { b.dx1, b.dy1 }, { b.dx2, b.dy2 }, { b.dx1, b.dy2 }, { b.dx2, b.dy1 } }
    for index = 1, 4 do
        local rx, ry = Plan.turn(corners[index][1], corners[index][2], s.rot)
        xs[#xs + 1], ys[#ys + 1] = s.x + rx, s.y + ry
    end
    return math.min(xs[1], xs[2], xs[3], xs[4]), math.min(ys[1], ys[2], ys[3], ys[4]),
        math.max(xs[1], xs[2], xs[3], xs[4]), math.max(ys[1], ys[2], ys[3], ys[4]),
        s.z + s.dz + b.dz1, s.z + s.dz + b.dz2
end

function ALifeStampWindow.highlight(self)
    if type(addAreaHighlightForPlayer) ~= "function" then return end
    local playerNum, s = self.playerNum, self.state
    local x1, y1, x2, y2, z1, z2 = ALifeStampWindow.footprint(self)
    if x1 ~= nil then
        for z = z1, z2 do addAreaHighlightForPlayer(playerNum, x1, y1, x2 + 1, y2 + 1, z, 0.2, 0.8, 1.0, 0.3) end
        addAreaHighlightForPlayer(playerNum, s.x, s.y, s.x + 1, s.y + 1, s.z, 1.0, 0.9, 0.1, 0.8)
    end
    local ghost = s.ghost
    if ghost ~= nil then
        for index = 1, #ghost.squares do
            local q = ghost.squares[index]
            local r, g, b = 1.0, 0.2, 0.2
            if q.why == "unloaded" then r, g, b = 1.0, 0.6, 0.1 end
            addAreaHighlightForPlayer(playerNum, q.x, q.y, q.x + 1, q.y + 1, q.z, r, g, b, 0.6)
        end
    end
    if self.mode ~= nil and not self.dragging then
        local wx, wy, wz = ALifeBuildWindow.mouseSquare(self)
        if wx ~= nil then addAreaHighlightForPlayer(playerNum, wx, wy, wx + 1, wy + 1, wz, 1.0, 1.0, 1.0, 0.6) end
    end
end

function ALifeStampWindow.hintText(self)
    local Client = ProjectALife.BuilderStampClient
    local s = self.state
    if self.mode == "target" then return "Click the square for the blueprint's anchor. Esc cancels." end
    if Client.busy(s) then return "Working. You can keep playing." end
    if s.loading ~= nil then return "Reading the blueprint. You can keep playing." end
    if s.bp == nil then return "Next: pick a blueprint in step 1." end
    if s.x == nil then return "Next: pick the target square (step 2)." end
    if s.server == nil then return "Next: press Preview." end
    if s.server.sig ~= Client.signature(s) then return "Something changed. Press Preview again." end
    if s.server.canPlace then return "Next: press Place stamp (click twice)." end
    return "Fix what the preview lists, then preview again."
end

function ALifeStampWindow.targetText(self)
    local Format = ProjectALife.BuilderFormat
    local s = self.state
    if s.x == nil then return "No target yet." end
    return "Target " .. Format.xyz(s.x, s.y, s.z) .. ", turned " .. ALifeStampWindow.rotations[s.rot] .. ", floors up "
        .. Format.int(s.dz)
end

function ALifeStampWindow:prerender()
    local K = ProjectALife.UI2Theme.skin("ui")
    ISCollapsableWindow.prerender(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    S.highlight(self)
    if self.isCollapsed then return end
    W.clamp(self)
    if self.laidW ~= self.width or self.laidH ~= self.height then S.layout(self) end
    local m, s, p = self.m, self.state, W.palette
    for _, panel in ipairs(self.panels) do
        self:drawRect(4, panel.y, self.width - 8, panel.h, p.panel.a, p.panel.r, p.panel.g, p.panel.b)
        self:drawRectBorder(4, panel.y, self.width - 8, panel.h, 0.6, p.border.r, p.border.g, p.border.b)
    end
    for _, item in ipairs(self.draws) do
        local col = p[item.color] or p.text
        self:drawText(item.text, item.x, item.y, col.r, col.g, col.b, 1, m.font)
    end
    local slots = self.slots
    if slots.dz then
        self:drawText(ProjectALife.BuilderFormat.int(s.dz), slots.dz.x, slots.dz.y, p.text.r, p.text.g, p.text.b, 1, m.font)
    end
    local Client = ProjectALife.BuilderStampClient
    local summary = Client.blueprintLine(s)
    local lines = W.wrap(m.font, summary, self.width - 2 * m.pad)
    local col = p.info
    if s.bp == nil then col = p.dim end
    for index = 1, math.min(2, #lines) do
        self:drawText(lines[index], slots.sum.x, slots.sum.y + (index - 1) * m.lh, col.r, col.g, col.b, 1, m.font)
    end
    self:drawText(S.targetText(self), slots.tgt.x, slots.tgt.y, p.head.r, p.head.g, p.head.b, 1, m.font)
    local bar = slots.bar
    self:drawRect(bar.x, bar.y, bar.w, bar.h, K.ink.r, K.ink.g, K.ink.b, 0.06)
    self:drawRectBorder(bar.x, bar.y, bar.w, bar.h, 1, p.border.r, p.border.g, p.border.b)
    local fraction = s.progress
    if fraction == nil and s.localSummary ~= nil then fraction = 1 end
    if s.plan ~= nil and s.plan.phase ~= "done" then
        fraction = math.max(fraction or 0, ProjectALife.BuilderPlan.progress(s.plan) * 0.5)
    end
    if fraction ~= nil then
        self:drawRect(bar.x + 1, bar.y + 1, math.floor((bar.w - 2) * fraction), bar.h - 2, 1, p.bar.r, p.bar.g, p.bar.b)
    end
    local hint = S.hintText(self)
    self:drawText(hint, slots.hint.x, slots.hint.y, p.head.r, p.head.g, p.head.b, 1, m.font)
    local status, kind = S.statusLines(self)
    local color = p[kind] or p.dim
    for index = 1, #status do
        self:drawText(status[index], slots.status.x, slots.status.y + (index - 1) * m.lh, color.r, color.g, color.b, 1, m.font)
    end
end

function ALifeStampWindow.statusLines(self)
    local W = ALifeBuildWindow
    local message = self.state.message
    if message == nil or message.text == "" then return {}, "dim" end
    local lines = W.wrap(self.m.font, message.text, self.width - 2 * self.m.pad)
    if #lines > 3 then
        local last = lines[3]
        local width = self.width - 2 * self.m.pad
        while #last > 1 and W.measure(self.m.font, last .. " ...") > width do last = string.sub(last, 1, #last - 1) end
        lines[3] = last .. " ..."
        for index = #lines, 4, -1 do lines[index] = nil end
    end
    return lines, message.kind
end

function ALifeStampWindow:update()
    ISCollapsableWindow.update(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    if self.c == nil then return end
    ProjectALife.BuilderStampClient.pump(self.state)
    if self.armed ~= nil and W.now() - (self.armedAt or 0) > S.confirmMs then
        S.disarm(self)
    end
    S.tickPrefs(self)
    S.sync(self)
end

function ALifeStampWindow.prefsTable(self)
    return {
        font = tostring(self.fontWanted or self.fontIndex), x = tostring(math.floor(self.x)),
        y = tostring(math.floor(self.y)), w = tostring(math.floor(self.width)), h = tostring(math.floor(self.height)),
        replace = tostring(self.state.replace == true),
    }
end

function ALifeStampWindow.loadPrefs()
    local S = ALifeStampWindow
    local lines = ProjectALife.BuilderFormat.readLines(S.prefsFile)
    local prefs = {}
    if lines == nil then return prefs end
    for index = 1, #lines do
        local key, value = string.match(lines[index], "^(%a+)=(.*)$")
        if key ~= nil then
            for at = 1, #S.prefKeys do
                if S.prefKeys[at] == key then prefs[key] = value end
            end
        end
    end
    return prefs
end

function ALifeStampWindow.savePrefs(self)
    local S = ALifeStampWindow
    local prefs = S.prefsTable(self)
    local lines, key = {}, ""
    for index = 1, #S.prefKeys do
        local name = S.prefKeys[index]
        lines[#lines + 1] = name .. "=" .. prefs[name]
        key = key .. prefs[name] .. ";"
    end
    if S.savedKey == key then return end
    S.savedKey = key
    ProjectALife.BuilderFormat.writeLines(S.prefsFile, lines)
end

function ALifeStampWindow.tickPrefs(self)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local now = W.now()
    if now - (self.prefsAt or 0) < S.saveEveryMs then return end
    self.prefsAt = now
    if type(isMouseButtonDown) == "function" and isMouseButtonDown(0) then return end
    S.savePrefs(self)
end

function ALifeStampWindow.onKey(key)
    local S = ALifeStampWindow
    local self = S.instance
    if self == nil or not self:getIsVisible() then return false end
    local escape = 1
    if type(Keyboard) == "table" then escape = Keyboard.KEY_ESCAPE or escape end
    if key == escape then
        if self.mode ~= nil then
            S.setMode(self, nil)
        else
            self:close()
        end
        return true
    end
    return false
end

function ALifeStampWindow:close()
    local S = ALifeStampWindow
    S.setMode(self, nil)
    if ProjectALife.BuilderStampClient.busy(self.state) then ProjectALife.BuilderStampClient.cancel(self.state) end
    S.savePrefs(self)
    S.lastState = self.state
    if ProjectALife.BuilderStampClient.current == self.state then ProjectALife.BuilderStampClient.current = nil end
    self:setVisible(false)
    self:removeFromUIManager()
    S.instance = nil
end

function ALifeStampWindow:new(playerNum, state, prefs)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    prefs = prefs or {}
    local sw, sh = W.screen()
    local wanted = tonumber(prefs.font)
    if wanted == nil or wanted < 1 or wanted > #W.fontNames then wanted = W.autoFont(sh) end
    wanted = math.floor(wanted)
    local th = ISCollapsableWindow.TitleBarHeight()
    local rh = 12
    local index = S.fitFont(wanted, th, rh)
    local m = W.metrics(index)
    local width = math.max(tonumber(prefs.w) or 0, S.neededWidth(m))
    local height = math.max(tonumber(prefs.h) or 0, S.neededHeight(m, th, rh))
    width = math.min(width, sw - W.margin)
    height = math.min(height, sh - W.margin)
    local x = math.max(0, math.min(tonumber(prefs.x) or 60, sw - width))
    local y = math.max(0, math.min(tonumber(prefs.y) or 60, sh - height))
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = playerNum
    o.state = state
    o.mode = nil
    o.dragging = false
    o.pin = true
    o.resizable = true
    o.fontIndex = index
    o.fontWanted = wanted
    o.minimumWidth, o.minimumHeight = S.neededWidth(m), S.neededHeight(m, th, rh)
    o.draws, o.panels, o.slots = {}, {}, {}
    o.backgroundColor = ALifeBuildWindow.windowColor()
    o:setTitle("A-Life Stamp (dev)")
    return o
end

function ALifeStampWindow.open(playerNum, square)
    local W, S = ALifeBuildWindow, ALifeStampWindow
    local Client = ProjectALife.BuilderStampClient
    local player = getSpecificPlayer(playerNum)
    if player == nil or not ProjectALife.BuilderAccess.allowed(player, "tools_stamp") then return nil end
    W.applyTheme()
    if S.instance ~= nil then
        S.instance:bringToTop()
        return S.instance
    end
    local prefs = S.loadPrefs()
    local state = S.lastState
    if state == nil or state.playerNum ~= playerNum then
        state = Client.new(playerNum)
        Client.say(state, "info", "Start with step 1.")
    else
        Client.say(state, "info", "Your last stamp session is back.")
    end
    if prefs.replace == "true" then state.replace = true end
    Client.refreshStems(state)
    S.lastState = state
    Client.current = state
    local window = S:new(playerNum, state, prefs)
    S.pullCapture(window)
    window:initialise()
    window:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "stamp") end
    S.instance = window
    return window
end

function ALifeStampWindow.openTool(playerNum, square)
    return ALifeStampWindow.open(playerNum, square)
end

ProjectALife.BuilderTools.register({ id = "stamp", label = "Stamp a blueprint...", open = ALifeStampWindow.openTool })

if Events ~= nil and Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(ALifeStampWindow.onKey) end

return ALifeStampWindow
