require "ISUI/ISCollapsableWindow"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Tools/ALifeMarks"
require "ProjectALife/Admin/ALifeAdminUI"

ProjectALife = ProjectALife or {}

if ProjectALife.MarksWindow ~= nil then return ProjectALife.MarksWindow end

local Window = ISCollapsableWindow:derive("ALifeMarksWindow")
local Factory = { class = Window, instance = nil, saveEveryMs = 2000, confirmMs = 4000 }
ProjectALife.MarksWindow = Factory

function Factory.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Factory.rowLabel(mark)
    local note = mark.note ~= "" and ("  " .. mark.note) or ""
    if mark.kind == "point" then
        return string.format("M%d  point  %d,%d,%d%s", mark.n, mark.x, mark.y, mark.z, note)
    end
    local w, h = ProjectALife.Marks.areaSize(mark)
    return string.format("M%d  area  %d,%d to %d,%d  %dx%d%s", mark.n, mark.x1, mark.y1, mark.x2, mark.y2, w, h, note)
end

function Factory.rows()
    local UI = ProjectALife.AdminUI
    local rows = {}
    for index = 1, #ProjectALife.Marks.items do
        local mark = ProjectALife.Marks.items[index]
        rows[index] = { label = Factory.rowLabel(mark), mark = mark, color = mark.kind == "point" and UI.colors.warn or UI.colors.accent }
    end
    return rows
end

function Factory.open(playerNum)
    if not ProjectALife.Marks.on() then return nil end
    if Factory.instance ~= nil then
        Factory.instance:bringToTop()
        return Factory.instance
    end
    local UI = ProjectALife.AdminUI
    local metrics = UI.metrics()
    local core = getCore()
    local width = math.min(core:getScreenWidth() - 40, math.max(520, metrics.charW * 78))
    local height = math.min(core:getScreenHeight() - 40, math.max(380, metrics.rowH * 17))
    local window = Window:new(60, 80, width, height)
    window.playerNum = playerNum or 0
    window:initialise()
    window:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "marks") end
    window:setVisible(true)
    Factory.instance = window
    window:refresh()
    return window
end

function Factory.onMarks()
    local window = Factory.instance
    if window ~= nil then window:refresh() end
end

function Factory.toggle(playerNum)
    if Factory.instance ~= nil then
        Factory.instance:close()
        return nil
    end
    return Factory.open(playerNum)
end

function Window:new(x, y, width, height)
    local window = ISCollapsableWindow.new(self, x, y, width, height)
    local UI = ProjectALife.AdminUI
    window.resizable = true
    window.minimumWidth = 460
    window.minimumHeight = 320
    window.backgroundColor = UI.copy(UI.colors.panel)
    window.borderColor = UI.copy(UI.colors.frame)
    window.selectedId = nil
    window.syncing = false
    window.statusText = ""
    window.lastSaveMs = 0
    window.armedUntil = 0
    window.laidWidth, window.laidHeight = nil, nil
    window:setTitle(ProjectALife.Text.ui("A-Life marks"))
    return window
end

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    local UI = ProjectALife.AdminUI
    local Text = ProjectALife.Text
    local metrics = UI.metrics()
    self.list = UI.List:new(0, 0, 100, 100, { target = self, onPick = Window.onPick,
        empty = Text.ui("No marks yet. Right-click the ground and pick Mark point here") })
    self.list:initialise()
    self:addChild(self.list)
    self.noteEntry = UI.entry(self, 0, 0, 100, metrics.buttonH, "", false, Text.ui("What goes here, how many, which faction, style"))
    self.noteEntry.target = self
    self.noteEntry.onTextChangeFunction = Window.onNoteChanged
    self.deleteButton = UI.button(self, 0, 0, 90, metrics.buttonH, Text.ui("Delete"), self, Window.onDelete, false)
    self.copyButton = UI.button(self, 0, 0, 120, metrics.buttonH, Text.ui("Copy all"), self, Window.onCopy, true)
    self.exportButton = UI.button(self, 0, 0, 120, metrics.buttonH, Text.ui("Export to file"), self, Window.onExport, false)
    self.clearButton = UI.button(self, 0, 0, 110, metrics.buttonH, Text.ui("Clear marks"), self, Window.onClear, false)
    UI.tooltip(self.copyButton, Text.ui("One line per mark, ready to paste into chat"))
    UI.tooltip(self.exportButton, Text.ui("Writes alife_marks.txt into the Zomboid Lua folder"))
end

function Window:layout()
    local UI = ProjectALife.AdminUI
    local metrics = UI.metrics()
    local pad = 10
    local top = self:titleBarHeight() + pad
    local bottom = self.height - (type(self.resizeWidgetHeight) == "function" and self:resizeWidgetHeight() or 10) - 4
    local rowH = metrics.buttonH
    local buttonY = bottom - rowH - 20
    local entryY = buttonY - rowH - 6
    local detailY = entryY - metrics.fontH * 2 - 8
    UI.setBounds(self.list, pad, top, self.width - pad * 2, math.max(rowH * 3, detailY - top - 6))
    self.detailY = detailY
    UI.setBounds(self.noteEntry, pad, entryY, self.width - pad * 2, rowH)
    local x = pad
    for _, button in ipairs({ self.deleteButton, self.copyButton, self.exportButton, self.clearButton }) do
        UI.setBounds(button, x, buttonY, button.width, rowH)
        x = x + button.width + 8
    end
    self.statusY = bottom - metrics.fontH
    self.laidWidth, self.laidHeight = self.width, self.height
end

function Window:selected()
    if self.selectedId == nil then return nil end
    return ProjectALife.Marks.get(self.selectedId)
end

function Window:refresh()
    local rows = Factory.rows()
    self.list:setRows(rows, false)
    local keep = nil
    for index = 1, #rows do
        if rows[index].mark.n == self.selectedId then keep = index end
    end
    if keep ~= nil then
        self.list.selected = keep
    else
        self.selectedId = nil
        if #rows > 0 then
            self.list:select(#rows, false)
            self.selectedId = rows[#rows].mark.n
        end
    end
    self:syncNote()
end

function Window:syncNote()
    local mark = self:selected()
    self.syncing = true
    self.noteEntry:setText(mark ~= nil and mark.note or "")
    self.syncing = false
    self.noteEntry:setEditable(mark ~= nil)
end

function Window.onPick(self, row)
    self.selectedId = row ~= nil and row.mark.n or nil
    self:syncNote()
end

function Window.onNoteChanged(self, entry)
    if self.syncing then return end
    local mark = self:selected()
    if mark == nil then return end
    ProjectALife.Marks.setNote(mark.n, entry:getText())
    local rows = self.list.rows
    for index = 1, #rows do
        if rows[index].mark == mark then rows[index].label = Factory.rowLabel(mark) end
    end
end

function Window:say(text)
    self.statusText = text
end

function Window.onDelete(self)
    local mark = self:selected()
    if mark == nil then
        self:say(ProjectALife.Text.ui("Pick a mark first"))
        return
    end
    ProjectALife.Marks.remove(mark.n)
    self:say(ProjectALife.Text.ui("Deleted M{n}", { n = mark.n }))
end

function Window.onCopy(self)
    local Text = ProjectALife.Text
    ProjectALife.Marks.flush()
    local ok, why = ProjectALife.Marks.copy()
    if ok then
        self:say(Text.ui("Copied {n} marks, paste them into chat", { n = #ProjectALife.Marks.items }))
    elseif why == "empty" then
        self:say(Text.ui("Nothing to copy yet"))
    else
        self:say(Text.ui("The clipboard is not available here, use Export to file"))
    end
end

function Window.onExport(self)
    local Text = ProjectALife.Text
    ProjectALife.Marks.flush()
    local ok, why = ProjectALife.Marks.export()
    if ok then
        self:say(Text.ui("Wrote {n} marks to alife_marks.txt in the Zomboid Lua folder", { n = #ProjectALife.Marks.items }))
    elseif why == "empty" then
        self:say(Text.ui("Nothing to export yet"))
    else
        self:say(Text.ui("Could not write the file"))
    end
end

function Window.onClear(self)
    local Text = ProjectALife.Text
    local now = Factory.now()
    if #ProjectALife.Marks.items == 0 and ProjectALife.Marks.pending == nil then
        self:say(Text.ui("Nothing to clear"))
        return
    end
    if now > self.armedUntil then
        self.armedUntil = now + Factory.confirmMs
        self.clearButton:setTitle(Text.ui("Sure? Click again"))
        self:say(Text.ui("This removes every mark"))
        return
    end
    self.armedUntil = 0
    ProjectALife.Marks.clear()
    self:say(Text.ui("All marks cleared"))
end

function Window:update()
    ISCollapsableWindow.update(self)
    local now = Factory.now()
    if self.armedUntil > 0 and now > self.armedUntil then
        self.armedUntil = 0
        self.clearButton:setTitle(ProjectALife.Text.ui("Clear marks"))
    end
    if ProjectALife.Marks.dirty and now - self.lastSaveMs > Factory.saveEveryMs then
        self.lastSaveMs = now
        ProjectALife.Marks.flush()
    end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.laidWidth ~= self.width or self.laidHeight ~= self.height then self:layout() end
end

function Window:render()
    ISCollapsableWindow.render(self)
    local UI = ProjectALife.AdminUI
    local colors = UI.colors
    local font = ProjectALife.TalkUi.font(UIFont.Small)
    local mark = self:selected()
    if mark ~= nil and self.detailY ~= nil then
        local lines = ProjectALife.Marks.line(mark)
        local wrapped = UI.wrap(lines, self.width - 20)
        for index = 1, math.min(2, #wrapped) do
            self:drawText(wrapped[index], 10, self.detailY + (index - 1) * UI.metrics().fontH, colors.text.r, colors.text.g, colors.text.b, 1, font)
        end
    end
    local pending = ProjectALife.Marks.pending
    local text = self.statusText
    if text == "" and pending ~= nil then
        text = ProjectALife.Text.ui("Corner A is set at {x},{y},{z}, now pick corner B", { x = pending.x, y = pending.y, z = pending.z })
    end
    if text ~= "" and self.statusY ~= nil then
        self:drawText(UI.fit(text, self.width - 20), 10, self.statusY, colors.muted.r, colors.muted.g, colors.muted.b, 1, font)
    end
end

function Window:close()
    ProjectALife.Marks.flush()
    self:setVisible(false)
    self:removeFromUIManager()
    if Factory.instance == self then Factory.instance = nil end
end

ProjectALife.Marks.watch(Factory.onMarks)

return Factory
