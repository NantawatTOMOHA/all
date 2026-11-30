require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local UI = {
    colors = ProjectALife.UI2Theme.admin,
    riskColors = { safe = "good", caution = "warn", danger = "bad" },
    metricsCache = nil,
    fitCache = {}, fitCount = 0,
}
ProjectALife.AdminUI = UI

function UI.copy(color)
    return { r = color.r, g = color.g, b = color.b, a = color.a }
end

function UI.color(name)
    return UI.copy(UI.colors[name] or UI.colors.text)
end

function UI.factionColor(relation)
    if relation == "hostile" then return UI.colors.bad end
    if relation == "friendly" or relation == "allied" then return UI.colors.good end
    if relation == "careful" then return UI.colors.warn end
    return UI.colors.text
end

function UI.font(base)
    return ProjectALife.TalkUi.font(base or UIFont.Small)
end

function UI.px(value)
    return ProjectALife.TalkUi.px(value)
end

function UI.metrics()
    local manager = getTextManager()
    local font = UI.font(UIFont.Small)
    local height = manager:getFontHeight(font)
    local cached = UI.metricsCache
    if cached ~= nil and cached.fontH == height then return cached end
    cached = { fontH = height, rowH = height + 8, buttonH = height + 8, pad = UI.px(10),
        charW = manager:MeasureStringX(font, "M"), font = font }
    UI.metricsCache = cached
    UI.fitCache, UI.fitCount = {}, 0
    return cached
end

function UI.measure(text)
    return getTextManager():MeasureStringX(ProjectALife.TalkUi.font(UIFont.Small), tostring(text))
end

function UI.fit(text, width)
    text = tostring(text or "")
    if width <= 0 then return "" end
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("audfix_a12_ui_fit_cache") ~= true then return UI.fitRaw(text, width) end
    local key = tostring(width) .. "|" .. text
    local hit = UI.fitCache[key]
    if hit ~= nil then return hit end
    local fitted = UI.fitRaw(text, width)
    if UI.fitCount >= 600 then UI.fitCache, UI.fitCount = {}, 0 end
    UI.fitCache[key] = fitted
    UI.fitCount = UI.fitCount + 1
    return fitted
end

function UI.fitRaw(text, width)
    if UI.measure(text) <= width then return text end
    local low, high = 0, #text
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if UI.measure(string.sub(text, 1, middle) .. "...") <= width then low = middle else high = middle - 1 end
    end
    if low <= 0 then return "" end
    return string.sub(text, 1, low) .. "..."
end

function UI.wrap(text, width)
    local lines = {}
    for paragraph in string.gmatch(tostring(text or "") .. "\n", "([^\n]*)\n") do
        local line = ""
        for word in string.gmatch(paragraph, "[^%s]+") do
            local trial = line == "" and word or (line .. " " .. word)
            if line ~= "" and UI.measure(trial) > width then
                lines[#lines + 1] = line
                line = word
            else
                line = trial
            end
        end
        lines[#lines + 1] = line
    end
    return lines
end

function UI.styleButton(button, accent)
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() then return States.button(button, accent and "primary" or "secondary") end
    if not accent then
        button.backgroundColor = UI.copy(UI.colors.control)
        button.backgroundColorMouseOver = UI.copy(UI.colors.controlOver)
        local c = ProjectALife.UI2Theme.skin("tools")
        button.borderColor = { r = c.optKeyEdge.r, g = c.optKeyEdge.g, b = c.optKeyEdge.b, a = 0.55 }
        button.textColor = { r = c.optCyan.r, g = c.optCyan.g, b = c.optCyan.b, a = 1 }
        return button
    end
    return ProjectALife.UI2Chrome.styleButton(button, true)
end

function UI.widgetFont(widget)
    if ProjectALife.TalkUi.textScale() == 1 then return widget end
    local font = UI.font(UIFont.Small)
    if type(widget.setFont) == "function" then widget:setFont(font) else widget.font = font end
    return widget
end

function UI.button(parent, x, y, width, height, label, target, callback, accent)
    local button = ISButton:new(x, y, width, height, label, target, callback)
    button:initialise()
    button:instantiate()
    UI.widgetFont(button)
    UI.styleButton(button, accent)
    parent:addChild(button)
    return button
end

function UI.tooltip(button, text)
    if button == nil then return end
    button.tooltip = text
end

function UI.entry(parent, x, y, width, height, text, numbers, placeholder)
    local entry = ISTextEntryBox:new(tostring(text or ""), x, y, width, height)
    entry:initialise()
    if ProjectALife.TalkUi.textScale() ~= 1 then entry.font = UI.font(UIFont.Small) end
    entry:instantiate()
    UI.widgetFont(entry)
    if numbers == true then entry:setOnlyNumbers(true) end
    if placeholder ~= nil and type(entry.setPlaceholderText) == "function" then entry:setPlaceholderText(placeholder) end
    entry.backgroundColor = UI.copy(UI.colors.control)
    entry.borderColor = UI.copy(UI.colors.border)
    parent:addChild(entry)
    return entry
end

function UI.combo(parent, x, y, width, height, target, onChange)
    local combo = ISComboBox:new(x, y, width, height, target, onChange)
    combo:initialise()
    combo:instantiate()
    UI.widgetFont(combo)
    combo.backgroundColor = UI.copy(UI.colors.control)
    combo.borderColor = UI.copy(UI.colors.border)
    parent:addChild(combo)
    return combo
end

function UI.fillCombo(combo, rows, selected)
    combo:clear()
    local chosen = 1
    for index, row in ipairs(rows) do
        combo:addOptionWithData(row[1], row[2], row[3])
        if row[2] == selected then chosen = index end
    end
    combo.selected = chosen
    return combo
end

function UI.comboData(combo)
    if combo == nil or combo.selected == nil then return nil end
    return combo:getOptionData(combo.selected)
end

function UI.tick(parent, x, y, width, height, label, selected, target, onChange)
    local box = ISTickBox:new(x, y, width, height, label, target, onChange)
    box:initialise()
    box:instantiate()
    UI.widgetFont(box)
    box:addOption(label)
    box:setSelected(1, selected == true)
    parent:addChild(box)
    return box
end

function UI.panel(parent, x, y, width, height, card)
    local panel = ISPanel:new(x, y, width, height)
    panel:initialise()
    panel.backgroundColor = UI.copy(card and UI.colors.card or UI.colors.panel)
    panel.borderColor = UI.copy(UI.colors.border)
    if parent ~= nil then parent:addChild(panel) end
    return panel
end

function UI.scrollPrerender(panel)
    ISPanel.prerender(panel)
    if panel.scrolling == true then panel:setStencilRect(0, 0, panel.width, panel.height) end
    UI.drawLabels(panel)
end

function UI.scrollRender(panel)
    if panel.scrolling == true then panel:clearStencilRect() end
end

function UI.scrollWheel(panel, delta)
    if panel.scrolling ~= true then return false end
    local limit = math.max(0, panel:getScrollHeight() - panel.height)
    local step = UI.metrics().rowH * 2
    panel:setYScroll(math.max(-limit, math.min(0, panel:getYScroll() - delta * step)))
    return true
end

function UI.scrollInit(panel)
    panel:addScrollBars()
    panel.prerender, panel.render, panel.onMouseWheel = UI.scrollPrerender, UI.scrollRender, UI.scrollWheel
end

function UI.scrollApply(panel, width, height, needed)
    local scrolling = needed > height
    panel.scrolling = scrolling
    panel:setScrollChildren(scrolling)
    if panel.vscroll ~= nil then
        UI.setBounds(panel.vscroll, width - 16, 0, 16, height)
        panel.vscroll:setVisible(scrolling)
    end
    if scrolling then
        panel:setScrollHeight(needed)
        return width - 16, true
    end
    panel:setScrollHeight(height)
    panel:setYScroll(0)
    return width, false
end

function UI.setBounds(widget, x, y, width, height)
    widget:setX(x)
    widget:setY(y)
    if width ~= nil then widget:setWidth(width) end
    if height ~= nil then widget:setHeight(height) end
end

UI.List = ISPanel:derive("ALifeAdminList")

function UI.List:new(x, y, width, height, options)
    local panel = ISPanel.new(self, x, y, width, height)
    options = options or {}
    panel.rows = {}
    panel.selected = nil
    panel.selectable = true
    panel.scroll = 0
    panel.hover = nil
    panel.rowH = options.rowH or UI.metrics().rowH
    panel.onPick = options.onPick
    panel.target = options.target
    panel.drawRowFn = options.drawRow
    panel.empty = options.empty or "(nothing to show)"
    panel.backgroundColor = UI.copy(UI.colors.panel)
    panel.borderColor = UI.copy(UI.colors.border)
    return panel
end

function UI.List:visibleCount()
    return math.max(1, math.floor(self.height / self.rowH))
end

function UI.List:clampScroll()
    local maximum = math.max(0, #self.rows - self:visibleCount())
    self.scroll = math.max(0, math.min(maximum, self.scroll))
end

function UI.List:setRows(rows, keepSelection)
    local previous = self.selectable ~= false and keepSelection and self.selected or nil
    self.rows = type(rows) == "table" and rows or {}
    self.selected = nil
    if previous ~= nil and previous <= #self.rows then self.selected = previous end
    self:clampScroll()
end

function UI.List:setSelectable(selectable)
    self.selectable = selectable ~= false
    if not self.selectable then self.selected = nil end
end

function UI.List:selectedRow()
    if self.selected == nil then return nil end
    return self.rows[self.selected]
end

function UI.List:select(index, notify)
    if self.selectable == false then return false end
    if self.rows[index] == nil then return false end
    self.selected = index
    local top, bottom = self.scroll + 1, self.scroll + self:visibleCount()
    if index < top then self.scroll = index - 1 elseif index > bottom then self.scroll = index - self:visibleCount() end
    self:clampScroll()
    if notify and type(self.onPick) == "function" then self.onPick(self.target, self.rows[index], index, self) end
    return true
end

function UI.List:rowAt(y)
    local index = self.scroll + math.floor(y / self.rowH) + 1
    if y < 0 or self.rows[index] == nil then return nil end
    return index
end

function UI.List:onMouseWheel(delta)
    self.scroll = self.scroll + (delta > 0 and 1 or -1) * 2
    self:clampScroll()
    return true
end

function UI.List:onMouseMove(dx, dy)
    self.hover = self:rowAt(self:getMouseY())
end

function UI.List:onMouseMoveOutside(dx, dy)
    self.hover = nil
end

function UI.List:onMouseUp(x, y)
    if self.selectable == false then return true end
    local index = self:rowAt(y)
    if index == nil then return false end
    self.selected = index
    if type(self.onPick) == "function" then self.onPick(self.target, self.rows[index], index, self) end
    return true
end

function UI.List:hoverRow()
    if self.hover == nil then return nil end
    return self.rows[self.hover]
end

function UI.List:render()
    local colors = UI.colors
    self:drawRect(0, 0, self.width, self.height, colors.panel.a, colors.panel.r, colors.panel.g, colors.panel.b)
    self:drawRectBorder(0, 0, self.width, self.height, colors.border.a, colors.border.r, colors.border.g, colors.border.b)
    local count = self:visibleCount()
    for offset = 0, count - 1 do
        local index = self.scroll + offset + 1
        local row = self.rows[index]
        if row == nil then break end
        local y = offset * self.rowH
        local fill = colors.row
        local selected = self.selectable ~= false and index == self.selected
        if selected then fill = colors.rowOn elseif self.selectable ~= false and index == self.hover then fill = colors.rowHover end
        local hover = self.selectable ~= false and index == self.hover
        ProjectALife.UI2Chrome.rowSoft(self, 2, y + 1, self.width - 4, self.rowH - 2, selected and 2 or (hover and 1 or 0), 1)
        if type(self.drawRowFn) == "function" then
            self.drawRowFn(self, row, y, selected)
        else
            local color = row.color or colors.text
            self:drawText(UI.fit(row.label or "?", self.width - 16), 8, y + 4, color.r, color.g, color.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
        end
    end
    if #self.rows == 0 then
        self:drawText(self.empty, 8, 4, colors.muted.r, colors.muted.g, colors.muted.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
    elseif #self.rows > count then
        local barH = math.max(8, math.floor(self.height * count / #self.rows))
        local barY = math.floor((self.height - barH) * self.scroll / math.max(1, #self.rows - count))
        self:drawRect(self.width - 4, barY, 3, barH, 0.9, ProjectALife.UI2Theme.skin("tools").optKeyEdge.r, ProjectALife.UI2Theme.skin("tools").optKeyEdge.g, ProjectALife.UI2Theme.skin("tools").optKeyEdge.b)
    end
end

UI.Report = ISPanel:derive("ALifeAdminReport")

function UI.Report:new(x, y, width, height)
    local panel = ISPanel.new(self, x, y, width, height)
    panel.lines = {}
    panel.scroll = 0
    panel.lineH = UI.metrics().fontH + 2
    panel.backgroundColor = UI.copy(UI.colors.card)
    panel.borderColor = UI.copy(UI.colors.border)
    return panel
end

function UI.Report:setLines(lines)
    self.lines = type(lines) == "table" and lines or {}
    self:clampScroll()
end

function UI.Report:visibleCount()
    return math.max(1, math.floor((self.height - 8) / self.lineH))
end

function UI.Report:clampScroll()
    self.scroll = math.max(0, math.min(math.max(0, #self.lines - self:visibleCount()), self.scroll))
end

function UI.Report:onMouseWheel(delta)
    self.scroll = self.scroll + (delta > 0 and 1 or -1) * 3
    self:clampScroll()
    return true
end

function UI.Report:text()
    local parts = {}
    for _, line in ipairs(self.lines) do parts[#parts + 1] = type(line) == "table" and tostring(line.text) or tostring(line) end
    return table.concat(parts, "\n")
end

function UI.Report:render()
    local colors = UI.colors
    self:drawRect(0, 0, self.width, self.height, colors.card.a, colors.card.r, colors.card.g, colors.card.b)
    self:drawRectBorder(0, 0, self.width, self.height, colors.border.a, colors.border.r, colors.border.g, colors.border.b)
    local count = self:visibleCount()
    for offset = 0, count - 1 do
        local line = self.lines[self.scroll + offset + 1]
        if line == nil then break end
        local text, color, indent = line, colors.text, 0
        if type(line) == "table" then
            text, color, indent = line.text, line.color or colors.text, line.indent or 0
        end
        self:drawText(UI.fit(text, self.width - 16 - indent), 8 + indent, 4 + offset * self.lineH,
            color.r, color.g, color.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
    end
    if #self.lines > count then
        local barH = math.max(8, math.floor(self.height * count / #self.lines))
        local barY = math.floor((self.height - barH) * self.scroll / math.max(1, #self.lines - count))
        self:drawRect(self.width - 4, barY, 3, barH, 0.7, colors.accent.r, colors.accent.g, colors.accent.b)
    end
end

function UI.line(text, colorName, indent)
    return { text = tostring(text), color = UI.color(colorName or "text"), indent = indent or 0 }
end

function UI.drawLabels(panel)
    ProjectALife.UI2Theme.refresh()
    local colors = UI.colors
    for _, label in ipairs(panel.labels or {}) do
        if label.hidden ~= true and label.text ~= "" then
            local color = label.color or colors.muted
            local text = UI.fit(label.text, label.width or math.max(20, panel.width - label.x - 8))
            if label.heading then color = colors.heading end
            if label.heading then
                ProjectALife.UI2Chrome.boldText(panel, text, label.x, label.y, color, 1, UIFont.Small)
            else
                panel:drawText(text, label.x, label.y, color.r, color.g, color.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
            end
        end
    end
end

function UI.addLabel(panel, text, x, y, color)
    panel.labels = panel.labels or {}
    local label = { text = tostring(text), x = x, y = y, color = color }
    panel.labels[#panel.labels + 1] = label
    return label
end

function UI.onAction(window, button)
    local console = ProjectALife.AdminConsole
    if console == nil or button == nil then return end
    console.run(button.actionId, window.playerNum, window)
end

function UI.onPin(window, button)
    local console = ProjectALife.AdminConsole
    if console == nil or button == nil then return end
    console.pin(button.actionId, window)
end

function UI.actionButton(window, panel, spec)
    local console = ProjectALife.AdminConsole
    local metrics = UI.metrics()
    local main = UI.button(panel, 0, 0, 100, metrics.buttonH, spec.label, window, UI.onAction, spec.risk == "danger")
    main.actionId = spec.id
    main.tooltip = ProjectALife.AdminActions.tooltip(spec, console.context(window.playerNum))
    main.riskName = spec.risk
    local pin = UI.button(panel, 0, 0, metrics.buttonH, metrics.buttonH, "*", window, UI.onPin, false)
    pin.actionId = spec.id
    pin.tooltip = "Pin to the toolbar (up to " .. tostring(ProjectALife.AdminActions.maxFavourites)
        .. "). Click again to unpin."
    local entry = { main = main, pin = pin, spec = spec, panel = panel }
    window.actionButtons = window.actionButtons or {}
    window.actionButtons[#window.actionButtons + 1] = entry
    return entry
end

function UI.actionGrid(window, panel, specs, columns)
    local grid = { entries = {}, columns = columns or 1 }
    for _, spec in ipairs(specs) do grid.entries[#grid.entries + 1] = UI.actionButton(window, panel, spec) end
    return grid
end

function UI.placeGrid(grid, x, y, width, gap)
    local metrics = UI.metrics()
    gap = gap or 4
    local columns = math.max(1, grid.columns)
    local cell = math.floor((width - gap * (columns - 1)) / columns)
    local rowH = metrics.buttonH
    local rows = 0
    for index, entry in ipairs(grid.entries) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        local cx, cy = x + column * (cell + gap), y + row * (rowH + gap)
        local mainW = cell - rowH - 2
        UI.setBounds(entry.main, cx, cy, mainW, rowH)
        entry.main:setTitle(UI.fit(entry.spec.label, mainW - 10))
        UI.setBounds(entry.pin, cx + cell - rowH, cy, rowH, rowH)
        rows = row + 1
    end
    return rows * (rowH + gap)
end

function UI.refreshPins(window)
    local favourites = ProjectALife.AdminPrefs.favouriteList()
    for _, entry in ipairs(window.actionButtons or {}) do
        local pinned = ProjectALife.AdminActions.isFavourite(favourites, entry.spec.id)
        entry.pin:setTitle(pinned and "#" or "*")
        local color = pinned and UI.colors.accent or UI.colors.text
        entry.pin.textColor = UI.copy(color)
    end
end

UI.Confirmation = ISPanel:derive("ALifeAdminConfirmation")

function UI.Confirmation:consumeInput()
    return true
end

for _, event in ipairs({ "onMouseDown", "onMouseUp", "onMouseDownOutside", "onMouseUpOutside",
        "onRightMouseDown", "onRightMouseUp", "onRightMouseDownOutside", "onRightMouseUpOutside",
        "onMouseDoubleClick", "onMouseMove", "onMouseMoveOutside", "onMouseWheel", "onKeyPress" }) do
    UI.Confirmation[event] = UI.Confirmation.consumeInput
end

function UI.Confirmation:isKeyConsumed(key)
    return not self.closed
end

function UI.Confirmation:onKeyRelease(key)
    if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then self:close(false) end
end

function UI.Confirmation:close(accepted)
    if self.closed then return end
    self.closed = true
    self:setCapture(false)
    self:setWantKeyEvents(false)
    self:setVisible(false)
    self:removeFromUIManager()
    if self.owner.activeConfirmation == self then self.owner.activeConfirmation = nil end
    local callback = self.onYes
    self.onYes = nil
    if self.owner:getIsVisible() then
        self.owner:bringToTop()
        if accepted == true and callback ~= nil then callback() end
    end
end

function UI.Confirmation:onCancel()
    self:close(false)
end

function UI.Confirmation:onAccept()
    self:close(true)
end

function UI.Confirmation:layout()
    local metrics = UI.metrics()
    UI.setBounds(self, self.owner:getAbsoluteX(), self.owner:getAbsoluteY(), self.owner.width, self.owner.height)
    local width = math.min(self.width - 24, math.max(440, metrics.charW * 32))
    self.lines = UI.wrap(self.message, width - 32)
    local height = 16 + metrics.fontH + 12 + #self.lines * metrics.fontH + 16 + metrics.buttonH + 16
    UI.setBounds(self.card, math.floor((self.width - width) / 2), math.floor((self.height - height) / 2), width, height)
    local cancelW = UI.measure(self.cancel.title) + 32
    local acceptW = UI.measure(self.accept.title) + 32
    local y = height - 16 - metrics.buttonH
    UI.setBounds(self.cancel, width - 16 - acceptW - 8 - cancelW, y, cancelW, metrics.buttonH)
    UI.setBounds(self.accept, width - 16 - acceptW, y, acceptW, metrics.buttonH)
end

function UI.Confirmation:update()
    if self.closed then return end
    if not self.owner:getIsVisible() or self.owner:isRemoved() then
        self:close(false)
        return
    end
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("audfix_a12_ui_fit_cache") == true then
        local owner = self.owner
        local ax, ay = owner:getAbsoluteX(), owner:getAbsoluteY()
        if self.laidX == ax and self.laidY == ay and self.laidW == owner.width and self.laidH == owner.height then
            return
        end
        self.laidX, self.laidY, self.laidW, self.laidH = ax, ay, owner.width, owner.height
    end
    self:layout()
end

function UI.Confirmation:prerender()
    self:drawRect(0, 0, self.width, self.height, 0.65, 0, 0, 0)
end

function UI.Confirmation.drawCard(card)
    ISPanel.prerender(card)
    local modal, colors = card.owner, UI.colors
    card:drawText(UI.fit(modal.title, card.width - 32), 16, 16,
        colors.heading.r, colors.heading.g, colors.heading.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
    local y = 16 + UI.metrics().fontH + 12
    for _, line in ipairs(modal.lines) do
        card:drawText(line, 16, y, colors.text.r, colors.text.g, colors.text.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
        y = y + UI.metrics().fontH
    end
end

function UI.blurEntries(parent)
    if type(parent.isFocused) == "function" and parent:isFocused() and type(parent.unfocus) == "function" then
        parent:unfocus()
    end
    for _, child in pairs(parent.children or {}) do UI.blurEntries(child) end
end

function UI.confirm(owner, title, message, onYes)
    if owner.activeConfirmation ~= nil then
        owner.activeConfirmation:bringToTop()
        return owner.activeConfirmation
    end
    UI.blurEntries(owner)
    local modal = UI.Confirmation:new(0, 0, owner.width, owner.height)
    modal.owner, modal.title, modal.message, modal.onYes = owner, title, message, onYes
    modal:initialise()
    modal.card = UI.panel(modal, 0, 0, 100, 100, true)
    modal.card.backgroundColor.a = 1
    modal.card.borderColor = UI.copy(UI.colors.heading)
    modal.card.owner, modal.card.prerender = modal, UI.Confirmation.drawCard
    modal.cancel = UI.button(modal.card, 0, 0, 100, 24, "Cancel", modal, UI.Confirmation.onCancel, false)
    modal.accept = UI.button(modal.card, 0, 0, 100, 24, "Reset", modal, UI.Confirmation.onAccept, true)
    modal:layout()
    owner.activeConfirmation = modal
    modal:addToUIManager()
    modal:setWantKeyEvents(true)
    modal:setCapture(true)
    modal:setAlwaysOnTop(true)
    modal:bringToTop()
    return modal
end

return UI
