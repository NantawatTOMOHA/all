require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISTickBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISWorldObjectContextMenu"
require "ProjectALife/Builder/ALifeBuildSession"
require "ProjectALife/UI2/ALifeUI2Theme"

ProjectALife = ProjectALife or {}

ALifeBuildWindow = ISCollapsableWindow:derive("ALifeBuildWindow")
ALifeBuildWindow.instance = nil
ALifeBuildWindow.lastState = nil
ALifeBuildWindow.margin = 20
ALifeBuildWindow.confirmMs = 4000
ALifeBuildWindow.saveEveryMs = 1500
ALifeBuildWindow.fontNames = { "Small", "Medium", "Large" }
ALifeBuildWindow.fontLabels = { "Text: small", "Text: medium", "Text: large" }
ALifeBuildWindow.palette = {
    control = ProjectALife.UI2Theme.alpha("raised", 0.98),
    border = ProjectALife.UI2Theme.alpha("border", 1),
    button = ProjectALife.UI2Theme.alpha("raised", 1),
    buttonOver = ProjectALife.UI2Theme.alpha("hover", 1),
    panel = ProjectALife.UI2Theme.alpha("panel", 0.95),
    text = ProjectALife.UI2Theme.alpha("text", 1),
    dim = ProjectALife.UI2Theme.alpha("textDim", 1),
    head = ProjectALife.UI2Theme.alpha("text", 1),
    ok = ProjectALife.UI2Theme.alpha("success", 1),
    warn = ProjectALife.UI2Theme.alpha("important", 1),
    error = ProjectALife.UI2Theme.alpha("danger", 1),
    info = ProjectALife.UI2Theme.alpha("accent", 1),
    bar = ProjectALife.UI2Theme.alpha("accent", 1),
}
ALifeBuildWindow.modeTitles = {
    area = "Cancel (dragging...)",
    anchor = "Cancel (click now)",
    marker = "Stop placing",
}
ProjectALife.BuilderWindow = ALifeBuildWindow

function ALifeBuildWindow.applyTheme()
    local theme = ProjectALife.UI2Theme
    if theme == nil or type(theme.admin) ~= "table" or type(theme.skin) ~= "function" then return false end
    local a, c, p = theme.admin, theme.skin("misc"), ALifeBuildWindow.palette
    local map = {
        control = a.control, border = a.border, button = a.control, buttonOver = a.controlOver, panel = a.card,
        text = a.text, dim = a.muted, head = c.optImportant, ok = a.good, warn = a.warn, error = a.bad,
        info = c.optCyan, bar = c.optSelect,
    }
    for name, color in pairs(map) do
        if color ~= nil and p[name] ~= nil then
            p[name].r, p[name].g, p[name].b = color.r, color.g, color.b
            if p[name].a ~= nil then p[name].a = color.a or p[name].a end
        end
    end
    return true
end

function ALifeBuildWindow.windowColor()
    local theme = ProjectALife.UI2Theme
    local panel = theme ~= nil and type(theme.admin) == "table" and theme.admin.panel or nil
    if panel == nil then return ProjectALife.UI2Theme.alpha("ink", 0.97) end
    return { r = panel.r, g = panel.g, b = panel.b, a = panel.a or 0.97 }
end

function ALifeBuildWindow.copyColor(value)
    return { r = value.r, g = value.g, b = value.b, a = value.a }
end

function ALifeBuildWindow.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function ALifeBuildWindow.screen()
    if type(getCore) ~= "function" then return 1920, 1080 end
    local core = getCore()
    return core:getScreenWidth(), core:getScreenHeight()
end

function ALifeBuildWindow.fontList()
    return { UIFont.Small, UIFont.Medium, UIFont.Large }
end

ALifeBuildWindow.openShare = 0.62

function ALifeBuildWindow.autoFont(screenHeight)
    if screenHeight < 1300 then return 1 end
    if screenHeight < 1900 then return 2 end
    return 3
end

function ALifeBuildWindow.metrics(fontIndex)
    local W = ALifeBuildWindow
    local font = W.fontList()[fontIndex]
    local lh = getTextManager():getFontHeight(font)
    local m = { font = font, index = fontIndex, lh = lh }
    m.pad = math.max(8, math.floor(lh * 0.6))
    m.gap = math.max(4, math.floor(lh * 0.35))
    m.bh = math.floor(lh * 1.7)
    m.listMin = m.bh * 3
    m.resultMin = lh * 5 + m.gap * 2
    return m
end

function ALifeBuildWindow.measure(font, text)
    return getTextManager():MeasureStringX(font, text)
end

function ALifeBuildWindow.fixedHeight(m, titleH, resizeH)
    local row = m.bh + m.gap
    local head = m.lh + m.gap + 2
    local total = titleH + m.pad
    total = total + head + row * 3 + m.lh * 2 + m.gap * 2 + m.pad
    total = total + head + row * 2 + m.gap + row + m.lh + m.gap + m.pad
    total = total + head + row + math.floor(m.lh * 0.7) + m.gap + m.pad
    total = total + head + m.gap + row * 2 + m.pad
    total = total + m.lh * 4 + m.gap * 2 + row
    return total + resizeH
end

function ALifeBuildWindow.neededHeight(m, titleH, resizeH)
    return ALifeBuildWindow.fixedHeight(m, titleH, resizeH) + m.listMin + m.resultMin
end

function ALifeBuildWindow.neededWidth(m)
    return math.max(m.lh * 34, 440)
end

function ALifeBuildWindow.fitFont(wanted, titleH, resizeH)
    local W = ALifeBuildWindow
    local sw, sh = W.screen()
    local index = wanted
    while index > 1 do
        local m = W.metrics(index)
        if W.neededHeight(m, titleH, resizeH) <= sh - W.margin and W.neededWidth(m) <= sw - W.margin then break end
        index = index - 1
    end
    return index
end

function ALifeBuildWindow.button(parent, title, onClick, tip)
    local palette = ALifeBuildWindow.palette
    local button = ISButton:new(0, 0, 80, 24, title, parent, onClick)
    button:initialise()
    button:instantiate()
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() then
        States.button(button, "quiet")
    else
        button.backgroundColor = ALifeBuildWindow.copyColor(palette.button)
        button.backgroundColorMouseOver = ALifeBuildWindow.copyColor(palette.buttonOver)
        button.borderColor = ALifeBuildWindow.copyColor(palette.border)
    end
    button.tip = tip
    button.tooltip = tip
    parent:addChild(button)
    return button
end

function ALifeBuildWindow.combo(parent, values, onChange, tip)
    local palette = ALifeBuildWindow.palette
    local combo = ISComboBox:new(0, 0, 80, 24, parent, onChange)
    combo:initialise()
    combo:instantiate()
    combo.backgroundColor = ALifeBuildWindow.copyColor(palette.control)
    combo.borderColor = ALifeBuildWindow.copyColor(palette.border)
    for index = 1, #values do combo:addOptionWithData(values[index], values[index]) end
    combo.selected = 1
    combo.tooltip = tip
    parent:addChild(combo)
    return combo
end

function ALifeBuildWindow.entry(parent, text, tip)
    local palette = ALifeBuildWindow.palette
    local entry = ISTextEntryBox:new(tostring(text or ""), 0, 0, 80, 24)
    entry:initialise()
    entry:instantiate()
    entry.backgroundColor = ALifeBuildWindow.copyColor(palette.control)
    entry.borderColor = ALifeBuildWindow.copyColor(palette.border)
    entry.tooltip = tip
    parent:addChild(entry)
    return entry
end

function ALifeBuildWindow.tick(parent, label, onChange, tip)
    local tick = ISTickBox:new(0, 0, 80, 24, "", parent, onChange)
    tick:initialise()
    parent:addChild(tick)
    tick:addOption(label)
    tick.tooltip = tip
    return tick
end

function ALifeBuildWindow.comboValue(combo, fallback)
    if combo == nil or combo.selected == nil or type(combo.getOptionData) ~= "function" then return fallback end
    local value = combo:getOptionData(combo.selected)
    if value == nil then return fallback end
    return value
end

function ALifeBuildWindow.setEnabled(button, enabled)
    if button == nil then return end
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() and type(button.setEnable) == "function" then
        States.enable(button, enabled == true)
    elseif type(button.setEnable) == "function" then
        button:setEnable(enabled)
    else
        button.enable = enabled
    end
end

function ALifeBuildWindow.place(control, x, y, w, h)
    control:setX(x)
    control:setY(y)
    control:setWidth(w)
    control:setHeight(h)
end

function ALifeBuildWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local W = ALifeBuildWindow
    local S = ProjectALife.BuilderSession
    self.c = {}
    local c = self.c
    c.name = W.entry(self, self.state.name, "Name of this build. It becomes the file name.")
    c.front = W.combo(self, S.fronts, W.onFront, "Which side is the front. NPCs use it as the default facing.")
    W.selectFront(self)
    c.area = W.button(self, "Drag area in world", W.onSelectArea,
        "Then drag a box over the ground in the game world. Release to finish.")
    c.anchor = W.button(self, "Pick anchor", W.onPickAnchor,
        "Click the square that should be the middle point of the build. Optional.")
    c.myFloor = W.button(self, "Use my floor", W.onMyFloor, "Set both floors to the one you stand on.")
    c.lowMinus = W.button(self, "-", W.onLowMinus, "Start one floor lower.")
    c.lowPlus = W.button(self, "+", W.onLowPlus, "Start one floor higher.")
    c.highMinus = W.button(self, "-", W.onHighMinus, "End one floor lower.")
    c.highPlus = W.button(self, "+", W.onHighPlus, "End one floor higher.")
    c.kind = W.combo(self, S.kinds, W.onKind, "What kind of marker to place.")
    c.place = W.button(self, "Place marker", W.onPlace, "Then click or drag on the ground to place it.")
    c.role = W.combo(self, S.roles, nil, "What this NPC does at the post.")
    c.conduct = W.combo(self, S.conducts, nil, "How this NPC behaves.")
    c.hold = W.tick(self, "Hold post", nil, "The NPC stays on the post and does not wander.")
    c.store = W.combo(self, S.stores, nil, "What the crate holds.")
    c.draws = W.entry(self, "3", "How many times the crate rolls its loot (1 to 50).")
    if type(c.draws.setOnlyNumbers) == "function" then c.draws:setOnlyNumbers(true) end
    c.note = W.entry(self, "", "Text for the note marker.")
    c.list = ISScrollingListBox:new(0, 0, 80, 80)
    c.list:initialise()
    c.list:instantiate()
    c.list.drawBorder = true
    c.list.tooltip = "Your markers. Pick one to remove it."
    self:addChild(c.list)
    c.remove = W.button(self, "Remove selected", W.onDelete, "Remove the marker picked in the list.")
    c.undo = W.button(self, "Undo last", W.onUndo, "Remove the marker you placed last.")
    c.clear = W.button(self, "Clear all", W.onClear, "Remove every marker. Asks you to click twice.")
    c.verbose = W.tick(self, "Verbose log", W.onVerbose, "Print every object to the console log too.")
    if self.state.verbose then c.verbose:setSelected(1, true) end
    c.capture = W.button(self, "Capture area", W.onCapture, "Read the tiles in the area. Takes a moment.")
    c.cancel = W.button(self, "Cancel", W.onCancelCapture, "Stop the capture.")
    c.result = W.entry(self, "", "The result. Ctrl+C here copies the whole blueprint.")
    c.result:setMultipleLine(true)
    c.result:setEditable(false)
    if type(c.result.setSelectable) == "function" then c.result:setSelectable(true) end
    c.copy = W.button(self, "Copy to clipboard", W.onCopy, "Put the whole blueprint on the clipboard.")
    c.save = W.button(self, "Save to file", W.onSave, "Write the blueprint and its log into the Zomboid/Lua folder.")
    c.folder = W.button(self, "Open folder", W.onFolder, "Open the folder with the saved files.")
    c.path = W.button(self, "Copy file path", W.onCopyPath, "Put the saved file's path on the clipboard.")
    c.font = W.button(self, "Text", W.onFont, "Change the size of the text and buttons.")
    c.reset = W.button(self, "Reset all", W.onReset, "Forget the area, markers and result. Asks you to click twice.")
    self.fontIndex = W.fitFont(self.fontIndex or 1, self:titleBarHeight(), self:resizeWidgetHeight())
    self.cache = {}
    W.applyFont(self)
    W.syncKind(self)
    W.fillList(self)
    W.refit(self)
    W.sync(self)
end

function ALifeBuildWindow.applyFont(self)
    local W = ALifeBuildWindow
    local m = W.metrics(self.fontIndex)
    self.m = m
    local c = self.c
    for _, key in ipairs({ "area", "anchor", "myFloor", "lowMinus", "lowPlus", "highMinus", "highPlus", "place",
        "remove", "undo", "clear", "capture", "cancel", "copy", "save", "folder", "path", "font", "reset" }) do
        c[key]:setFont(m.font)
    end
    for _, key in ipairs({ "front", "kind", "role", "conduct", "store" }) do c[key].font = m.font end
    for _, key in ipairs({ "name", "draws", "note", "result" }) do c[key]:setFont(m.font) end
    for _, key in ipairs({ "hold", "verbose" }) do
        c[key]:setFont(m.font)
        if type(c[key].setWidthToFit) == "function" then c[key]:setWidthToFit() end
    end
    c.list:setFont(m.font, 2)
end

function ALifeBuildWindow.selectFront(self)
    local fronts = ProjectALife.BuilderSession.fronts
    for index = 1, #fronts do
        if fronts[index] == self.state.front then self.c.front.selected = index end
    end
end

function ALifeBuildWindow.text(self, text, x, y, color)
    self.draws[#self.draws + 1] = { text = text, x = x, y = y, color = color }
end

function ALifeBuildWindow.row(self, y, h, items)
    local W = ALifeBuildWindow
    local m = self.m
    local avail = self.width - 2 * m.pad
    local fixed, weights = m.gap * (#items - 1), 0
    for _, item in ipairs(items) do
        if item.label ~= nil then
            item.w = W.measure(m.font, item.label) + m.gap
        elseif item.slot ~= nil then
            item.w = W.measure(m.font, "-00") + m.gap
        elseif item.c ~= nil and item.fixed ~= nil then
            item.w = item.fixed
        elseif item.w == nil then
            weights = weights + (item.weight or 1)
        end
        if item.w ~= nil then fixed = fixed + item.w end
    end
    local flex = math.max(0, avail - fixed)
    local x = m.pad
    for index, item in ipairs(items) do
        local w = item.w
        if w == nil then
            local share = item.weight or 1
            w = math.floor(flex * share / weights)
        end
        local ty = y + math.floor((h - m.lh) / 2)
        if item.label ~= nil then
            W.text(self, item.label, x, ty, "dim")
        elseif item.slot ~= nil then
            self.slots[item.slot] = { x = x, y = ty }
        elseif item.c ~= nil then
            W.place(item.c, x, y, w, h)
        end
        x = x + w + m.gap
    end
end

function ALifeBuildWindow.head(self, number, title, y)
    local m = self.m
    ALifeBuildWindow.text(self, number .. "  " .. title, m.pad, y, "head")
    return y + m.lh + m.gap + 2
end

function ALifeBuildWindow.panel(self, top, bottom)
    self.panels[#self.panels + 1] = { y = top, h = bottom - top }
end

function ALifeBuildWindow.show(control, visible)
    control:setVisible(visible)
end

function ALifeBuildWindow.layout(self)
    local W = ALifeBuildWindow
    local m = self.m
    local c = self.c
    local th = self:titleBarHeight()
    local rh = self:resizeWidgetHeight()
    self.draws, self.panels, self.slots = {}, {}, {}
    local row = m.bh + m.gap
    local free = self.height - W.fixedHeight(m, th, rh)
    local listH = math.max(m.listMin, math.floor(free * 0.4))
    local resultH = math.max(m.resultMin, free - listH)
    local y = th + m.pad
    local top = y - math.floor(m.pad / 2)

    y = W.head(self, "1", "Pick the area", y)
    W.row(self, y, m.bh, { { c = c.area, weight = 1 }, { c = c.anchor, weight = 1 }, { c = c.myFloor, weight = 1 } })
    y = y + row
    W.row(self, y, m.bh, { { label = "Name" }, { c = c.name, weight = 3 }, { label = "Front" },
        { c = c.front, fixed = math.max(m.bh * 2, W.measure(m.font, "W") + m.bh * 2) } })
    y = y + row
    W.row(self, y, m.bh, { { label = "Floors from" }, { c = c.lowMinus, fixed = m.bh }, { slot = "low" },
        { c = c.lowPlus, fixed = m.bh }, { label = "to" }, { c = c.highMinus, fixed = m.bh }, { slot = "high" },
        { c = c.highPlus, fixed = m.bh } })
    y = y + row
    self.slots.size = { x = m.pad, y = y }
    self.slots.anchor = { x = m.pad, y = y + m.lh }
    y = y + m.lh * 2 + m.gap
    W.panel(self, top, y)
    y = y + m.pad
    top = y - math.floor(m.pad / 2)

    y = W.head(self, "2", "Choose what to capture", y)
    W.row(self, y, m.bh, { { label = "Marker" }, { c = c.kind, weight = 1 }, { c = c.place, weight = 1 } })
    y = y + row
    self.optionsY = y
    W.layoutOptions(self, y)
    y = y + row
    W.place(c.list, m.pad, y, self.width - 2 * m.pad, listH)
    y = y + listH + m.gap
    W.row(self, y, m.bh, { { c = c.remove, weight = 1 }, { c = c.undo, weight = 1 }, { c = c.clear, weight = 1 } })
    y = y + row
    W.row(self, y, m.lh, { { c = c.verbose, weight = 1 } })
    c.verbose:setHeight(m.lh + 2)
    y = y + m.lh + m.gap
    W.panel(self, top, y)
    y = y + m.pad
    top = y - math.floor(m.pad / 2)

    y = W.head(self, "3", "Capture", y)
    W.row(self, y, m.bh, { { c = c.capture, weight = 3 }, { c = c.cancel, weight = 1 } })
    y = y + row
    self.slots.bar = { x = m.pad, y = y, w = self.width - 2 * m.pad, h = math.floor(m.lh * 0.7) }
    y = y + self.slots.bar.h + m.gap
    W.panel(self, top, y)
    y = y + m.pad
    top = y - math.floor(m.pad / 2)

    y = W.head(self, "4", "Copy or save", y)
    W.place(c.result, m.pad, y, self.width - 2 * m.pad, resultH)
    y = y + resultH + m.gap
    W.row(self, y, m.bh, { { c = c.copy, weight = 1 }, { c = c.save, weight = 1 } })
    y = y + row
    W.row(self, y, m.bh, { { c = c.folder, weight = 1 }, { c = c.path, weight = 1 } })
    y = y + row
    W.panel(self, top, y)
    y = y + m.pad

    self.slots.hint = { x = m.pad, y = y }
    self.slots.status = { x = m.pad, y = y + m.lh + m.gap }
    y = y + m.lh * 4 + m.gap * 2
    W.row(self, y, m.bh, { { c = c.font, weight = 1 }, { c = c.reset, weight = 1 } })
    self.laidW, self.laidH, self.laidFont = self.width, self.height, self.fontIndex
    self.minimumWidth = W.neededWidth(m)
    self.minimumHeight = W.neededHeight(m, th, rh)
end

function ALifeBuildWindow.layoutOptions(self, y)
    local W = ALifeBuildWindow
    local m = self.m
    local c = self.c
    local kind = self.kind
    if kind == "post" then
        W.row(self, y, m.bh, { { label = "Role" }, { c = c.role, weight = 1 }, { label = "Style" },
            { c = c.conduct, weight = 1 }, { c = c.hold, fixed = m.bh + W.measure(m.font, "Hold post") + m.gap } })
        c.hold:setHeight(m.lh + 2)
        c.hold:setY(y + math.floor((m.bh - m.lh) / 2))
    elseif kind == "loot" then
        W.row(self, y, m.bh, { { label = "Store" }, { c = c.store, weight = 2 }, { label = "Draws" },
            { c = c.draws, fixed = W.measure(m.font, "00000") + m.gap * 2 } })
    elseif kind == "note" then
        W.row(self, y, m.bh, { { label = "Text" }, { c = c.note, weight = 1 } })
    elseif kind == "entrance" then
        W.text(self, "Drag toward the side people come in from.", m.pad, y + math.floor((m.bh - m.lh) / 2), "dim")
    else
        W.text(self, "Click squares in the order they are walked.", m.pad, y + math.floor((m.bh - m.lh) / 2), "dim")
    end
end

function ALifeBuildWindow.syncKind(self)
    local W = ALifeBuildWindow
    local kind = W.comboValue(self.c.kind, "post")
    local changed = self.kind ~= kind
    self.kind = kind
    local c = self.c
    c.role:setVisible(kind == "post")
    c.conduct:setVisible(kind == "post")
    c.hold:setVisible(kind == "post")
    c.store:setVisible(kind == "loot")
    c.draws:setVisible(kind == "loot")
    c.note:setVisible(kind == "note")
    c.kind.tooltip = ProjectALife.BuilderSession.kindHelp[kind]
    if changed and self.m ~= nil and self.draws ~= nil then W.layout(self) end
end

function ALifeBuildWindow.changed(self, key, value)
    if self.cache[key] == value then return false end
    self.cache[key] = value
    return true
end

function ALifeBuildWindow.action(self, key, entry, on, tip)
    local W = ALifeBuildWindow
    local button = self.c[key]
    local ok = entry.ok == true
    W.setEnabled(button, ok)
    if ok then
        button.tooltip = tip
    else
        button.tooltip = tip .. " Not now: " .. tostring(entry.why)
    end
end

function ALifeBuildWindow.env()
    return {
        clipboard = Clipboard ~= nil and type(Clipboard.setClipboard) == "function",
        folder = type(showFolderInDesktop) == "function",
    }
end

function ALifeBuildWindow.resultText(self)
    local S = ProjectALife.BuilderSession
    local state = self.state
    if state.job ~= nil then return "Capturing..." end
    if state.result == nil then
        return "Nothing captured yet. Pick an area (step 1), then press Capture area (step 3)."
    end
    local lines = S.summaryLines(state)
    local warnings = state.result.warnings
    for index = 1, math.min(#warnings, 4) do
        lines[#lines + 1] = "! " .. string.gsub(warnings[index], "^%[ALIFE%-BUILD%] warn ", "")
    end
    if #warnings > 4 then lines[#lines + 1] = "! and " .. (#warnings - 4) .. " more in the log file" end
    return table.concat(lines, "\n")
end

function ALifeBuildWindow.sync(self)
    local W = ALifeBuildWindow
    local S = ProjectALife.BuilderSession
    local state = self.state
    local c = self.c
    local av = S.availability(state, W.env())
    W.action(self, "capture", av.capture, nil, "Read the tiles in the area.")
    W.action(self, "copy", av.copy, nil, "Put the whole blueprint on the clipboard.")
    W.action(self, "save", av.save, nil, "Write the blueprint and its log into the Zomboid/Lua folder.")
    W.action(self, "path", av.copyPath, nil, "Put the saved file's path on the clipboard.")
    W.action(self, "folder", av.openFolder, nil, "Open the folder with the saved files.")
    W.action(self, "undo", av.undo, nil, "Remove the marker you placed last.")
    local sel = c.list.selected
    local picked = type(sel) == "number" and state.markers[sel] ~= nil
    local pickWhy = "Pick a marker in the list first."
    if #state.markers == 0 then pickWhy = "There are no markers yet." end
    W.action(self, "remove", { ok = picked, why = pickWhy }, nil, "Remove the marker picked in the list.")
    W.setEnabled(c.clear, av.clear.ok)
    if av.clear.ok then
        c.clear.tooltip = "Remove every marker. Asks you to click twice."
    else
        c.clear.tooltip = "Remove every marker. Not now: " .. av.clear.why
    end
    if state.job ~= nil then
        c.capture.tooltip = "A capture is running."
    end
    local armed = self.armed
    c.clear:setTitle(armed == "clear" and "Click to confirm" or "Clear all")
    c.reset:setTitle(armed == "reset" and "Click to confirm" or "Reset all")
    c.font:setTitle(W.fontLabels[self.fontIndex])
    c.area:setTitle(self.mode == "area" and W.modeTitles.area or "Drag area in world")
    c.anchor:setTitle(self.mode == "anchor" and W.modeTitles.anchor or "Pick anchor")
    c.place:setTitle(self.mode == "marker" and W.modeTitles.marker or "Place marker")
    c.cancel:setVisible(state.job ~= nil)
    W.setEnabled(c.cancel, state.job ~= nil)
    local text = W.resultText(self)
    if W.changed(self, "result", text) then c.result:setText(text) end
end

function ALifeBuildWindow.fillList(self)
    local list = self.c.list
    list:clear()
    local markers = self.state.markers
    for index = 1, #markers do list:addItem(markers[index].label or markers[index].kind, markers[index]) end
end

function ALifeBuildWindow.setMode(self, mode)
    if self.dragging then ISWorldObjectContextMenu.disableWorldMenu = false end
    self.mode = mode
    self.dragging = false
    if mode ~= nil and ProjectALife.BuilderClickGuard ~= nil then ProjectALife.BuilderClickGuard.install() end
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.toggleMode(self, mode)
    if self.mode == mode then
        ALifeBuildWindow.setMode(self, nil)
    else
        ALifeBuildWindow.setMode(self, mode)
    end
end

function ALifeBuildWindow.disarm(self)
    self.armed = nil
    self.armedAt = nil
end

function ALifeBuildWindow.confirm(self, key)
    local W = ALifeBuildWindow
    if self.armed == key then
        W.disarm(self)
        return true
    end
    self.armed = key
    self.armedAt = W.now()
    W.sync(self)
    return false
end

function ALifeBuildWindow.onSelectArea(self)
    ALifeBuildWindow.toggleMode(self, "area")
end

function ALifeBuildWindow.onPickAnchor(self)
    ALifeBuildWindow.toggleMode(self, "anchor")
end

function ALifeBuildWindow.onPlace(self)
    ALifeBuildWindow.toggleMode(self, "marker")
end

function ALifeBuildWindow.onMyFloor(self)
    local x, y, z = ALifeBuildWindow.playerSquare(self.playerNum)
    ProjectALife.BuilderSession.setFloors(self.state, z, z)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onFront(self, combo)
    ProjectALife.BuilderSession.setFront(self.state, ALifeBuildWindow.comboValue(combo, "S"))
    ALifeBuildWindow.savePrefs(self)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onKind(self)
    ALifeBuildWindow.syncKind(self)
end

function ALifeBuildWindow.floor(self, which, delta)
    ProjectALife.BuilderSession.shiftFloor(self.state, which, delta)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onLowMinus(self) ALifeBuildWindow.floor(self, "low", -1) end
function ALifeBuildWindow.onLowPlus(self) ALifeBuildWindow.floor(self, "low", 1) end
function ALifeBuildWindow.onHighMinus(self) ALifeBuildWindow.floor(self, "high", -1) end
function ALifeBuildWindow.onHighPlus(self) ALifeBuildWindow.floor(self, "high", 1) end

function ALifeBuildWindow.onDelete(self)
    local index = self.c.list.selected
    if type(index) == "number" and ProjectALife.BuilderSession.removeMarker(self.state, index) then
        ALifeBuildWindow.fillList(self)
    end
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onUndo(self)
    if ProjectALife.BuilderSession.undoMarker(self.state) then ALifeBuildWindow.fillList(self) end
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onClear(self)
    if #self.state.markers == 0 then return end
    if not ALifeBuildWindow.confirm(self, "clear") then return end
    ProjectALife.BuilderSession.clearMarkers(self.state)
    ALifeBuildWindow.fillList(self)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onVerbose(self, index, selected)
    self.state.verbose = selected == true
    ALifeBuildWindow.savePrefs(self)
end

function ALifeBuildWindow.onCapture(self)
    local W = ALifeBuildWindow
    W.setMode(self, nil)
    ProjectALife.BuilderSession.setName(self.state, self.c.name:getText())
    ProjectALife.BuilderSession.start(self.state, getSpecificPlayer(self.playerNum))
    W.sync(self)
end

function ALifeBuildWindow.onCancelCapture(self)
    ProjectALife.BuilderSession.cancel(self.state)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onSave(self)
    ProjectALife.BuilderSession.save(self.state)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onCopy(self)
    ProjectALife.BuilderSession.copy(self.state)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onCopyPath(self)
    ProjectALife.BuilderSession.copyPath(self.state)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onFolder(self)
    ProjectALife.BuilderSession.openFolder(self.state)
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.onFont(self)
    local W = ALifeBuildWindow
    local wanted = self.fontIndex + 1
    if wanted > #W.fontNames then wanted = 1 end
    self.fontIndex = W.fitFont(wanted, self:titleBarHeight(), self:resizeWidgetHeight())
    self.fontWanted = wanted
    W.applyFont(self)
    W.refit(self)
    W.savePrefs(self)
    W.sync(self)
end

function ALifeBuildWindow.refit(self)
    local W = ALifeBuildWindow
    local sw, sh = W.screen()
    local m = self.m
    local needW = W.neededWidth(m)
    local needH = W.neededHeight(m, self:titleBarHeight(), self:resizeWidgetHeight())
    self.minimumWidth, self.minimumHeight = needW, needH
    local width = math.min(sw - W.margin, math.max(self.width, needW))
    local height = math.min(sh - W.margin, math.max(self.height, needH))
    self:setWidth(width)
    self:setHeight(height)
    W.clamp(self)
    W.layout(self)
end

function ALifeBuildWindow.onReset(self)
    local W = ALifeBuildWindow
    if not W.confirm(self, "reset") then return end
    W.setMode(self, nil)
    local x, y, z = W.playerSquare(self.playerNum)
    local old = self.state
    self.state = ProjectALife.BuilderSession.new(self.playerNum, x, y, z)
    self.state.front, self.state.verbose = old.front, old.verbose
    ProjectALife.BuilderSession.refresh(self.state)
    ProjectALife.BuilderSession.say(self.state, "info", "Started over.")
    W.lastState = self.state
    self.c.name:setText("")
    self.c.verbose:setSelected(1, self.state.verbose)
    W.selectFront(self)
    W.fillList(self)
    W.sync(self)
end

function ALifeBuildWindow.playerSquare(playerNum)
    local player = getSpecificPlayer(playerNum)
    if player == nil then return 0, 0, 0 end
    return math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
end

function ALifeBuildWindow.mouseSquare(self)
    local player = getSpecificPlayer(self.playerNum)
    if player == nil or type(screenToIsoX) ~= "function" or type(screenToIsoY) ~= "function" then return nil end
    local z = math.floor(player:getZ())
    local sx, sy = getMouseX(), getMouseY()
    local wx = screenToIsoX(self.playerNum, sx, sy, z)
    local wy = screenToIsoY(self.playerNum, sx, sy, z)
    if wx == nil or wy == nil then return nil end
    return math.floor(wx), math.floor(wy), z
end

function ALifeBuildWindow:onMouseDownOutside(x, y)
    ISCollapsableWindow.onMouseDownOutside(self, x, y)
    if self.mode == nil or self.playerNum ~= 0 then return end
    local wx, wy, wz = ALifeBuildWindow.mouseSquare(self)
    if wx == nil then return end
    self.downX, self.downY, self.downZ = wx, wy, wz
    self.curX, self.curY = wx, wy
    self.dragging = true
    ISWorldObjectContextMenu.disableWorldMenu = true
end

function ALifeBuildWindow:onMouseMoveOutside(dx, dy)
    ISCollapsableWindow.onMouseMoveOutside(self, dx, dy)
    ALifeBuildWindow.track(self)
end

function ALifeBuildWindow:onMouseMove(dx, dy)
    ISCollapsableWindow.onMouseMove(self, dx, dy)
    ALifeBuildWindow.track(self)
end

function ALifeBuildWindow.track(self)
    if not self.dragging then return end
    local wx, wy = ALifeBuildWindow.mouseSquare(self)
    if wx ~= nil then self.curX, self.curY = wx, wy end
end

function ALifeBuildWindow:onMouseUpOutside(x, y)
    ISCollapsableWindow.onMouseUpOutside(self, x, y)
    ALifeBuildWindow.release(self)
end

function ALifeBuildWindow:onMouseUp(x, y)
    ISCollapsableWindow.onMouseUp(self, x, y)
    ALifeBuildWindow.release(self)
end

function ALifeBuildWindow.release(self)
    if not self.dragging then return end
    ALifeBuildWindow.track(self)
    self.dragging = false
    ISWorldObjectContextMenu.disableWorldMenu = false
    local S = ProjectALife.BuilderSession
    local mode = self.mode
    if mode == "area" then
        S.setArea(self.state, self.downX, self.downY, self.curX, self.curY)
        ALifeBuildWindow.setMode(self, nil)
        S.say(self.state, "info", self.state.sizeText)
    elseif mode == "anchor" then
        S.setAnchor(self.state, self.downX, self.downY, self.downZ)
        ALifeBuildWindow.setMode(self, nil)
    elseif mode == "marker" then
        ALifeBuildWindow.placeMarker(self)
    end
    ALifeBuildWindow.sync(self)
end

function ALifeBuildWindow.placeMarker(self)
    local W = ALifeBuildWindow
    local c = self.c
    local options = {
        role = W.comboValue(c.role, "guard"),
        conduct = W.comboValue(c.conduct, "none"),
        hold = c.hold:isSelected(1) == true,
        store = W.comboValue(c.store, "munitions"),
        draws = c.draws:getText(),
        text = c.note:getText(),
    }
    ProjectALife.BuilderSession.addMarker(self.state, self.kind, self.downX, self.downY, self.downZ,
        self.curX, self.curY, options)
    W.fillList(self)
end

function ALifeBuildWindow.markerColor(kind)
    if kind == "post" then return 0.2, 0.9, 0.3 end
    if kind == "entrance" then return 1.0, 0.55, 0.1 end
    if kind == "loot" then return 0.7, 0.3, 0.9 end
    if kind == "route" then return 1.0, 1.0, 1.0 end
    return 0.3, 0.9, 0.9
end

function ALifeBuildWindow.highlight(self)
    if type(addAreaHighlightForPlayer) ~= "function" then return end
    local s, playerNum = self.state, self.playerNum
    local x1, y1, x2, y2 = s.x1, s.y1, s.x2, s.y2
    local show = s.areaPicked
    if self.dragging and self.mode == "area" then
        x1, x2 = math.min(self.downX, self.curX), math.max(self.downX, self.curX)
        y1, y2 = math.min(self.downY, self.curY), math.max(self.downY, self.curY)
        show = true
    end
    local r, g, b = 0.2, 0.8, 1.0
    if s.big then r, g, b = 1.0, 0.15, 0.15 end
    if show then
        for z = s.z1, s.z2 do addAreaHighlightForPlayer(playerNum, x1, y1, x2 + 1, y2 + 1, z, r, g, b, 0.35) end
        addAreaHighlightForPlayer(playerNum, s.ax, s.ay, s.ax + 1, s.ay + 1, s.az, 1.0, 0.9, 0.1, 0.8)
    end
    local markers = s.markers
    for index = 1, #markers do
        local m = markers[index]
        local mr, mg, mb = ALifeBuildWindow.markerColor(m.kind)
        addAreaHighlightForPlayer(playerNum, m.x, m.y, m.x + 1, m.y + 1, m.z, mr, mg, mb, 0.8)
        if m.fx ~= nil then addAreaHighlightForPlayer(playerNum, m.fx, m.fy, m.fx + 1, m.fy + 1, m.z, mr, mg, mb, 0.3) end
    end
    if self.mode ~= nil then
        if self.dragging and self.mode == "marker" then
            addAreaHighlightForPlayer(playerNum, self.curX, self.curY, self.curX + 1, self.curY + 1, self.downZ,
                1.0, 1.0, 1.0, 0.5)
        elseif not self.dragging then
            local wx, wy, wz = ALifeBuildWindow.mouseSquare(self)
            if wx ~= nil then addAreaHighlightForPlayer(playerNum, wx, wy, wx + 1, wy + 1, wz, 1.0, 1.0, 1.0, 0.6) end
        end
    end
end

function ALifeBuildWindow.wrap(font, text, width)
    local lines, line = {}, ""
    local measure = ALifeBuildWindow.measure
    text = tostring(text)
    local pos = 1
    while true do
        local first, last = string.find(text, "%S+", pos)
        if first == nil then break end
        pos = last + 1
        local word = string.sub(text, first, last)
        local try = word
        if line ~= "" then try = line .. " " .. word end
        if measure(font, try) <= width then
            line = try
        else
            if line ~= "" then lines[#lines + 1] = line end
            line = word
            while measure(font, line) > width and #line > 1 do
                local cut = #line - 1
                while cut > 1 and measure(font, string.sub(line, 1, cut)) > width do cut = cut - 1 end
                lines[#lines + 1] = string.sub(line, 1, cut)
                line = string.sub(line, cut + 1)
            end
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

function ALifeBuildWindow.color(name)
    return ALifeBuildWindow.palette[name]
end

function ALifeBuildWindow.statusLines(self)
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

function ALifeBuildWindow.hintText(self)
    local S = ProjectALife.BuilderSession
    if self.mode == "area" then return "Drag over the ground to pick the area. Esc cancels." end
    if self.mode == "anchor" then return "Click the square to use as the anchor. Esc cancels." end
    if self.mode == "marker" then return "Click or drag on the ground to place a " .. self.kind .. ". Esc stops." end
    return S.hint(self.state)
end

function ALifeBuildWindow.clamp(self)
    local W = ALifeBuildWindow
    local sw, sh = W.screen()
    local width, height = math.min(self.width, sw), math.min(self.height, sh)
    if width ~= self.width then self:setWidth(width) end
    if height ~= self.height then self:setHeight(height) end
    local x = math.max(0, math.min(self.x, sw - width))
    local y = math.max(0, math.min(self.y, sh - height))
    if x ~= self.x then self:setX(x) end
    if y ~= self.y then self:setY(y) end
end

function ALifeBuildWindow:prerender()
    local K = ProjectALife.UI2Theme.skin("ui")
    ISCollapsableWindow.prerender(self)
    local W = ALifeBuildWindow
    W.highlight(self)
    if self.isCollapsed then return end
    W.clamp(self)
    if self.laidW ~= self.width or self.laidH ~= self.height then W.layout(self) end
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
    if slots.low then self:drawText(s.lowText, slots.low.x, slots.low.y, p.text.r, p.text.g, p.text.b, 1, m.font) end
    if slots.high then self:drawText(s.highText, slots.high.x, slots.high.y, p.text.r, p.text.g, p.text.b, 1, m.font) end
    local sizeCol = p.info
    local sizeText = s.sizeText
    if not s.areaPicked then
        sizeText, sizeCol = "No area yet. " .. s.sizeText, p.dim
    elseif s.big then
        sizeText, sizeCol = s.sizeText .. ". " .. s.sizeProblem, p.error
    end
    local lines = W.wrap(m.font, sizeText, self.width - 2 * m.pad)
    self:drawText(lines[1] or "", slots.size.x, slots.size.y, sizeCol.r, sizeCol.g, sizeCol.b, 1, m.font)
    self:drawText(s.anchorText, slots.anchor.x, slots.anchor.y, p.head.r, p.head.g, p.head.b, 1, m.font)
    local bar = slots.bar
    self:drawRect(bar.x, bar.y, bar.w, bar.h, K.ink.r, K.ink.g, K.ink.b, 0.06)
    self:drawRectBorder(bar.x, bar.y, bar.w, bar.h, 1, p.border.r, p.border.g, p.border.b)
    local fraction = ProjectALife.BuilderSession.progress(s)
    if fraction == nil and s.result ~= nil and not s.stale then fraction = 1 end
    if fraction ~= nil then
        self:drawRect(bar.x + 1, bar.y + 1, math.floor((bar.w - 2) * fraction), bar.h - 2, 1, p.bar.r, p.bar.g, p.bar.b)
    end
    local hint = W.hintText(self)
    self:drawText(hint, slots.hint.x, slots.hint.y, p.head.r, p.head.g, p.head.b, 1, m.font)
    local status, kind = W.statusLines(self)
    local col = p[kind] or p.dim
    for index = 1, #status do
        self:drawText(status[index], slots.status.x, slots.status.y + (index - 1) * m.lh, col.r, col.g, col.b, 1, m.font)
    end
end

function ALifeBuildWindow:update()
    ISCollapsableWindow.update(self)
    local W = ALifeBuildWindow
    local S = ProjectALife.BuilderSession
    if self.c == nil then return end
    if self.state.job ~= nil then
        S.pump(self.state)
        W.sync(self)
    end
    S.setName(self.state, self.c.name:getText())
    if self.armed ~= nil and W.now() - (self.armedAt or 0) > W.confirmMs then
        W.disarm(self)
        W.sync(self)
    end
    W.tickPrefs(self)
    W.syncKind(self)
    W.sync(self)
end

function ALifeBuildWindow.prefsTable(self)
    local state = self.state
    return {
        front = state.front, verbose = tostring(state.verbose == true), font = tostring(self.fontWanted or self.fontIndex),
        x = tostring(math.floor(self.x)), y = tostring(math.floor(self.y)),
        w = tostring(math.floor(self.width)), h = tostring(math.floor(self.height)),
    }
end

function ALifeBuildWindow.savePrefs(self)
    local W = ALifeBuildWindow
    local prefs = W.prefsTable(self)
    local key = prefs.front .. prefs.verbose .. prefs.font .. prefs.x .. prefs.y .. prefs.w .. prefs.h
    if W.savedKey == key then return end
    W.savedKey = key
    ProjectALife.BuilderSession.savePrefs(prefs)
end

function ALifeBuildWindow.tickPrefs(self)
    local W = ALifeBuildWindow
    local now = W.now()
    if now - (self.prefsAt or 0) < W.saveEveryMs then return end
    self.prefsAt = now
    if type(isMouseButtonDown) == "function" and isMouseButtonDown(0) then return end
    W.savePrefs(self)
end

function ALifeBuildWindow.onKey(key)
    local W = ALifeBuildWindow
    local self = W.instance
    if self == nil or not self:getIsVisible() then return false end
    local escape, letterC = 1, 46
    if type(Keyboard) == "table" then
        escape = Keyboard.KEY_ESCAPE or escape
        letterC = Keyboard.KEY_C or letterC
    end
    if key == escape then
        if self.mode ~= nil then
            W.setMode(self, nil)
        else
            self:close()
        end
        return true
    end
    if key == letterC and type(isCtrlKeyDown) == "function" and isCtrlKeyDown() then
        local box = self.c.result
        if box ~= nil and type(box.isFocused) == "function" and box:isFocused() then
            ProjectALife.BuilderSession.copy(self.state)
            W.sync(self)
            return true
        end
    end
    return false
end

function ALifeBuildWindow:close()
    local W = ALifeBuildWindow
    W.setMode(self, nil)
    ProjectALife.BuilderSession.cancel(self.state)
    if self.c ~= nil then ProjectALife.BuilderSession.setName(self.state, self.c.name:getText()) end
    W.savePrefs(self)
    W.lastState = self.state
    self:setVisible(false)
    self:removeFromUIManager()
    W.instance = nil
end

function ALifeBuildWindow:new(playerNum, state, prefs)
    local W = ALifeBuildWindow
    prefs = prefs or {}
    local sw, sh = W.screen()
    local wanted = tonumber(prefs.font)
    if wanted == nil or wanted < 1 or wanted > #W.fontNames then wanted = W.autoFont(sh) end
    wanted = math.floor(wanted)
    local th = ISCollapsableWindow.TitleBarHeight()
    local rh = 12
    local index = W.fitFont(wanted, th, rh)
    local m = W.metrics(index)
    local needW, needH = W.neededWidth(m), W.neededHeight(m, th, rh)
    local width = math.min(math.max(tonumber(prefs.w) or 0, needW), math.max(needW, math.floor(sw * W.openShare)))
    local height = math.min(math.max(tonumber(prefs.h) or 0, needH), math.max(needH, math.floor(sh * W.openShare)))
    width = math.min(width, sw - W.margin)
    height = math.min(height, sh - W.margin)
    local x = math.max(0, math.min(tonumber(prefs.x) or 40, sw - width))
    local y = math.max(0, math.min(tonumber(prefs.y) or 40, sh - height))
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = playerNum
    o.state = state
    o.kind = "post"
    o.mode = nil
    o.dragging = false
    o.pin = true
    o.resizable = true
    o.fontIndex = index
    o.fontWanted = wanted
    o.minimumWidth, o.minimumHeight = W.neededWidth(m), W.neededHeight(m, th, rh)
    o.draws, o.panels, o.slots = {}, {}, {}
    o.backgroundColor = ALifeBuildWindow.windowColor()
    o:setTitle("A-Life Builder (dev)")
    return o
end

function ALifeBuildWindow.squareXYZ(square, player, playerNum)
    if square ~= nil and type(square.getX) == "function" then
        return square:getX(), square:getY(), math.floor(player:getZ())
    end
    return ALifeBuildWindow.playerSquare(playerNum)
end

function ALifeBuildWindow.open(playerNum, square)
    local W = ALifeBuildWindow
    local player = getSpecificPlayer(playerNum)
    if player == nil or not ProjectALife.BuilderSession.allowed(player) then return nil end
    W.applyTheme()
    if W.instance ~= nil then
        W.instance:bringToTop()
        return W.instance
    end
    local S = ProjectALife.BuilderSession
    local prefs = S.prefs()
    local state = W.lastState
    if state == nil or state.playerNum ~= playerNum then
        local x, y, z = W.squareXYZ(square, player, playerNum)
        state = S.new(playerNum, x, y, z)
        S.applyPrefs(state, prefs)
        S.say(state, "info", "Start with step 1.")
    else
        S.say(state, "info", "Your last session is back. Reset all starts over.")
    end
    W.lastState = state
    local window = W:new(playerNum, state, prefs)
    window:initialise()
    window:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "build") end
    W.instance = window
    return window
end

return ALifeBuildWindow
