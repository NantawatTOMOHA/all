require "ProjectALife/Core/ALifeVersion"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeUiMetrics"
require "ProjectALife/Interface/ALifeDiagTools"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ProjectALife/UI2/ALifeUI2ChromeWin"

ProjectALife = ProjectALife or {}

local Window = ProjectALife.BugReportWindow or {}
ProjectALife.BugReportWindow = Window
local Chrome = ProjectALife.UI2Chrome

Window.box = nil
Window.tones = { good = "green", warn = "amber", bad = "red", muted = "faint", text = "text", note = "green" }

function Window.tone(name)
    local c = ProjectALife.UI2Theme.skin("misc")
    return c[Window.tones[name] or "text"] or c.text
end

function Window.steps()
    local Text = ProjectALife.Text
    return {
        Text.ui("1. Collect the files. This window did it when it opened; press Collect again after you reproduce the bug."),
        Text.ui("2. Open the folder."),
        Text.ui("3. Drag the files and console.txt into #bugreport on discord.gg/alife and write what happened."),
    }
end

function Window.remoteText(state)
    local Text = ProjectALife.Text
    return Text.ui("You are on a server. The blackbox, QA, census and safehouse files are written on the SERVER, in its Lua folder, so the server owner has to send them. Your own part is console.txt: it already holds your client lines.")
end

function Window.offlineText()
    local Text = ProjectALife.Text
    return Text.ui("No internet on this PC? Copy the folder to a phone or another computer and post it from there, or join discord.gg/alife when you can; the files stay in the Lua folder.")
end

function Window.buttons(state)
    local Text, report, Tools = ProjectALife.Text, ProjectALife.BugReport, ProjectALife.DiagTools
    local paths = Tools.paths()
    local collecting = state.phase == "collecting"
    local collectTip = nil
    if collecting then
        collectTip = Text.ui("Waiting for the game to answer.")
    elseif not report.canCollect(state) then
        collectTip = Text.ui("One collection every 30 seconds. This turns on by itself.")
    end
    return {
        { id = "collect", label = Text.ui("Collect again"), enabled = collectTip == nil, tip = collectTip },
        { id = "open", label = Text.ui("Open folder"), enabled = paths ~= nil and Tools.canOpen(),
            tip = (paths == nil or not Tools.canOpen()) and Text.ui("Opening folders is not available here. Use the path in the lines above.") or nil },
        { id = "copyFolder", label = Text.ui("Copy folder path"), enabled = paths ~= nil and Tools.canCopy(),
            tip = (paths == nil or not Tools.canCopy()) and Text.ui("Copying is not available here.") or nil },
        { id = "copyMessage", label = Text.ui("Copy message"), enabled = Tools.canCopy(),
            tip = not Tools.canCopy() and Text.ui("Copying is not available here.") or nil },
        { id = "discord", label = Text.ui("Open Discord"), enabled = true },
    }
end

function Window.onButton(id)
    if id == "close" then Window.close(); return true end
    local report = ProjectALife.BugReport
    local state = report and report.state
    if state == nil then return false end
    if id == "collect" then return report.collect(state.playerNum) end
    if id == "open" then return report.onOpen() end
    if id == "copyFolder" then return report.onCopyFolder() end
    if id == "copyMessage" then return report.onCopyMessage() end
    if id == "discord" then return report.onDiscord() end
    return false
end

function Window.close()
    local box = Window.box
    Window.box = nil
    if box == nil then return end
    pcall(function() box:setVisible(false) end)
    pcall(function() box:removeFromUIManager() end)
end

function Window.onScale()
    if Window.box ~= nil then Window.show() end
end

function Window.refresh()
    if Window.box == nil then return false end
    return Window.show()
end

function Window.layout(state, width, scale)
    local Metrics, Text, report = ProjectALife.UiMetrics, ProjectALife.Text, ProjectALife.BugReport
    local font = UIFont.Small
    local lineH = Metrics.lineHeight(font, scale) + 4
    local limit = width - 40 * scale
    local rows, y, gap = {}, 8, math.ceil(8 * scale)
    local function add(value, tone)
        for _, piece in ipairs(Metrics.wrap(font, value, limit, scale)) do
            rows[#rows + 1] = { text = piece, y = y, tone = tone }
            y = y + lineH
        end
        y = y + math.ceil(gap / 2)
    end
    add(Text.ui("Send the A-Life team a package: the files below and console.txt. The team reads #bugreport on discord.gg/alife."), "text")
    y = y + gap
    for _, step in ipairs(Window.steps()) do add(step, "text") end
    y = y + gap
    if state.phase == "collecting" then add(Text.ui("Collecting the files..."), "warn") end
    for _, row in ipairs(report.lines(state)) do add(row.text, row.tone) end
    y = y + gap
    if state.mode == "remote" then add(Window.remoteText(state), "warn") end
    if state.note ~= nil then add(state.note, "note") end
    add(Window.offlineText(), "muted")
    y = y + gap
    local actions = {}
    local rowH = Metrics.lineHeight(font, scale) + math.ceil(12 * scale)
    local x, bottom = 8, y
    for _, entry in ipairs(Window.buttons(state)) do
        entry.width = math.min(limit, Metrics.buttonWidth(entry.label, scale))
        if x > 8 and x + entry.width > limit + 8 then x, y = 8, y + rowH + gap end
        entry.x, entry.y = x, y
        actions[#actions + 1] = entry
        x, bottom = x + entry.width + gap, y + rowH
    end
    return { rows = rows, actions = actions, height = bottom + gap, lineH = lineH, rowH = rowH }
end

function Window.show()
    local report = ProjectALife.BugReport
    local state = report and report.state
    if state == nil or type(ISPanel) ~= "table" or type(ISButton) ~= "table"
            or type(getCore) ~= "function" or type(getTextManager) ~= "function" then return false end
    if not report.available(state.playerNum) then Window.close(); return false end
    local Text, Metrics = ProjectALife.Text, ProjectALife.UiMetrics
    Metrics.listen(Window, Window.onScale)
    local core = getCore()
    local screenW, screenH = core:getScreenWidth(), core:getScreenHeight()
    local scale = Metrics.scale()
    local fontH = Metrics.lineHeight(UIFont.Small, scale)
    local engineScale = math.max(1, Metrics.fontHeight(UIFont.Small) / 16)
    local pad = math.max(12, math.floor(fontH * 0.75))
    local width = math.min(screenW - 40, math.floor(640 * engineScale * scale))
    local layout = Window.layout(state, width - pad * 2, scale)
    local title = ProjectALife.Version.title(Text.ui("A-Life bug report"))
    local titleFont = UIFont.Medium
    local titleH = Metrics.lineHeight(titleFont, scale) + 4
    local titleRows = Metrics.wrap(titleFont, title, width - pad * 2, scale)
    local bodyY = pad + #titleRows * titleH + 10
    local footerH = layout.rowH
    local height = math.min(screenH - 40, bodyY + layout.height + 10 + footerH + pad)
    local footerY = height - pad - footerH
    local previous, x, oldY, scroll = Window.box, nil, nil, 0
    if previous ~= nil then
        x, oldY = previous.x, previous.y
        if previous.body then scroll = previous.body:getYScroll() end
    end
    Window.close()
    x = math.max(0, math.min(x or math.floor((screenW - width) / 2), screenW - width))
    oldY = math.max(0, math.min(oldY or math.floor((screenH - height) / 2), screenH - height))
    local box = ISPanel:new(x, oldY, width, height)
    box:initialise()
    box.backgroundColor = ProjectALife.UI2Theme.alpha("ink", 0.98)
    box.borderColor = ProjectALife.UI2Theme.alpha("accentDim", 1)
    box.moveWithMouse = true
    box.title, box.titleRows, box.rows, box.layout = title, titleRows, layout.rows, layout
    box.pad, box.titleH, box.scale, box.textLimit = pad, titleH, scale, width - pad * 2
    box.prerender = function(self)
        if not report.available(state.playerNum) then Window.close(); return end
        Chrome.panelPre(self)
        local y = self.pad
        local white = ProjectALife.UI2Theme.skin("misc").optLight
        for _, row in ipairs(self.titleRows) do
            Metrics.draw(self, row, self.pad, y, white.r, white.g, white.b, 1, UIFont.Medium, self.scale)
            Metrics.draw(self, row, self.pad + 1, y, white.r, white.g, white.b, 1, UIFont.Medium, self.scale)
            y = y + self.titleH
        end
        Chrome.divider(self, self.pad, y + 2, self.width - self.pad * 2, 1)
    end
    local body = ISPanel:new(pad, bodyY, width - pad * 2, math.max(40, footerY - 10 - bodyY))
    body:initialise()
    body.background = false
    body.prerender = function(self)
        self:setStencilRect(0, 0, self.width, self.height)
        for _, row in ipairs(layout.rows) do
            local tone = Window.tone(row.tone)
            if row.tone ~= "text" and row.tone ~= "muted" then
                self:drawRect(1, row.y + 2, 2, layout.lineH - 6, 0.85, tone.r, tone.g, tone.b)
            end
            Metrics.draw(self, row.text, 8, row.y, tone.r, tone.g, tone.b, 1, UIFont.Small, scale)
        end
    end
    body.render = function(self) self:clearStencilRect() end
    body.onMouseWheel = function(self, delta)
        self:setYScroll(self:getYScroll() - delta * layout.lineH * 3)
        return true
    end
    box:addChild(body)
    body:setScrollChildren(true)
    body:addScrollBars()
    body:setScrollHeight(layout.height)
    body:setYScroll(math.max(math.min(0, body.height - layout.height), scroll))
    box.body, box.buttons = body, {}
    for _, entry in ipairs(layout.actions) do
        local id = entry.id
        local button = Metrics.button(entry.x, entry.y, entry.width, layout.rowH, entry.label, box,
            function() Window.onButton(id) end, scale)
        body:addChild(button)
        Chrome.skinButton(button, id == "collect" and "primary" or (id == "discord" and "warm" or nil))
        button:setEnable(entry.enabled == true)
        button.tooltip = entry.tip
        box.buttons[id] = button
    end
    local closeW = Metrics.buttonWidth(Text.ui("Close"), scale)
    local close = Metrics.button(width - pad - closeW, footerY, closeW, footerH, Text.ui("Close"), box,
        Window.close, scale)
    box:addChild(close)
    Chrome.skinButton(close, nil)
    box.buttons.close = close
    box:addToUIManager()
    box:setAlwaysOnTop(true)
    box:bringToTop()
    Window.box = box
    return true
end

return Window
