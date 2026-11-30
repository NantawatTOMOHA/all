require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeMenuRules"
require "ProjectALife/Interface/ALifeStatusWindow"
require "ProjectALife/Interface/ALifeBugReport"
require "ProjectALife/Interface/ALifeUiSwitch"

ProjectALife = ProjectALife or {}

local Rules = ProjectALife.MenuRules

Rules.creatorKey = "ALife_OpenCreator"
Rules.statusKey = "ALife_WorldStatus"
Rules.pauseBox = { width = 220, height = 26, gap = 6, top = 24, right = 24 }

function Rules.registerKeys()
    if type(keyBinding) ~= "table" or type(Keyboard) ~= "table" then return false end
    for _, bind in ipairs(keyBinding) do
        if bind.value == Rules.creatorKey then return true end
    end
    table.insert(keyBinding, { value = "[ProjectALife]" })
    table.insert(keyBinding, { value = Rules.creatorKey, key = Keyboard.KEY_INSERT })
    table.insert(keyBinding, { value = Rules.statusKey, key = Keyboard.KEY_HOME })
    return true
end

function Rules.onKeyPressed(key)
    if key == nil or key == 0 or type(getCore) ~= "function" then return false end
    if Rules.panelOpen == true and Rules.isEscape(key) then return Rules.closePanel() end
    local core = getCore()
    if core == nil or type(core.isKey) ~= "function" then return false end
    if core:isKey(Rules.creatorKey, key) then return Rules.openCreatorKey(0) end
    if core:isKey(Rules.statusKey, key) then return Rules.openStatus(0) end
    return false
end

function Rules.openCreatorKey(playerNum)
    local creator = ProjectALife.CreatorScreen
    if creator ~= nil and creator.window ~= nil then return false end
    if not Rules.creatorAllowed(playerNum) then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
        local note = ProjectALife.Text.ui("Only a server admin can change factions and NPCs here.")
        if player ~= nil and ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", note, "warn") then
            return false
        end
        if player ~= nil and type(player.Say) == "function" then
            player:Say(note)
        end
        return false
    end
    Rules.openCreator()
    return true
end

function Rules.leavePause()
    local screen = MainScreen and MainScreen.instance or nil
    if screen == nil or screen.inGame ~= true or type(screen.isVisible) ~= "function" or not screen:isVisible() then return end
    if type(ToggleEscapeMenu) == "function" and type(KeybindId) == "table" and type(getCore) == "function" then
        ToggleEscapeMenu(getCore():getKey(KeybindId.MAIN_MENU))
    end
end

function Rules.pauseHit(button)
    if button == nil then return false end
    if button.enable == false or button.visible == false then return false end
    if type(button.getIsVisible) == "function" and button:getIsVisible() ~= true then return false end
    if type(button.isMouseOver) == "function" and button:isMouseOver() ~= true then return false end
    return true
end

function Rules.pauseStatus(_, button)
    if not Rules.pauseHit(button) then return false end
    Rules.leavePause()
    return Rules.openStatus(0)
end

function Rules.pauseCreator(_, button)
    if not Rules.pauseHit(button) then return false end
    return Rules.openCreatorKey(0)
end

function Rules.pauseReport(_, button)
    if not Rules.pauseHit(button) then return false end
    Rules.leavePause()
    return Rules.openReport(0)
end

function Rules.placePause(button, x, y)
    if button == nil then return end
    if type(button.setX) == "function" then button:setX(x) else button.x = x end
    if type(button.setY) == "function" then button:setY(y) else button.y = y end
end

function Rules.layoutPause(access)
    if access == nil or access.status == nil then return end
    local box = Rules.pauseBox
    local x = getCore():getScreenWidth() - box.width - box.right
    Rules.placePause(access.status, x, box.top)
    Rules.placePause(access.creator, x, box.top + box.height + box.gap)
    local reportY = box.top + 2 * (box.height + box.gap)
    if access.creatorShown == false then
        Rules.placePause(access.creator, x, reportY)
        reportY = box.top + box.height + box.gap
    end
    Rules.placePause(access.report, x, reportY)
end

function Rules.refreshPauseMenu(access)
    if access == nil or access.creator == nil then return end
    local allowed = Rules.creatorAllowed(0)
    access.creator.enable = allowed
    access.creator:setVisible(allowed)
    access.creatorShown = allowed
    if access.report ~= nil then
        local report = ProjectALife.BugReport
        local reportAllowed = report ~= nil and type(report.available) == "function" and report.available(0)
        access.report.enable = reportAllowed == true
        access.report:setVisible(reportAllowed == true)
    end
    Rules.layoutPause(access)
end

Rules.panelBox = { width = 240, rowH = 28, gap = 6, pad = 12, head = 30, close = 22, smallH = 22, smallGap = 3, headRow = 22 }
Rules.panelRows = { "journal", "status", "creator", "report", "discord", "diagnostics" }

Rules.devPanelRows = { "blackbox", "bbpath" }

-- diag_menu_min: Diagnostics, Blackbox dump and Open blackbox file path, for debug mode or an MP admin only
function Rules.diagMin()
    local experiments = ProjectALife.Experiments
    return type(experiments) == "table" and type(experiments.enabled) == "function" and experiments.enabled("diag_menu_min") == true
end

function Rules.devPanelRow(id)
    return id == "diagnostics" or id == "blackbox" or id == "bbpath"
end

function Rules.devShown()
    local prefs, dev, player = ProjectALife.MenuPrefs, ProjectALife.DevMode, Rules.panelPlayer()
    if prefs == nil or type(prefs.permitted) ~= "function" or prefs.permitted(player) ~= true then return false end
    if type(dev) == "table" and type(dev.allowed) == "function" then return dev.allowed(player) == true end
    return type(prefs.devBlock) ~= "function" or prefs.devBlock(player) == nil
end

function Rules.devLabel(id)
    local Text = ProjectALife.Text
    if id == "blackbox" then return Text.ui("Blackbox dump") end
    if id == "bbpath" then return Text.ui("Open blackbox file path") end
    local prefs = ProjectALife.MenuPrefs
    local on = prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
    return on and Text.ui("Diagnostics ON") or Text.ui("Diagnostics OFF")
end

function Rules.panelMode()
    local experiments = ProjectALife.Experiments
    return type(experiments) == "table" and type(experiments.enabled) == "function" and experiments.enabled("esc_alife_panel") == true
end

-- Interface group: one ON/OFF row per client toggle (ProjectALife.UiSwitch), after the action rows.
function Rules.interfaceRows()
    local switch = ProjectALife.UiSwitch
    if switch == nil or type(switch.rows) ~= "function" or not switch.rowOn() then return nil end
    return switch.rows()
end

function Rules.panelIds()
    local ids = {}
    for _, id in ipairs(Rules.panelRows) do ids[#ids + 1] = id end
    if Rules.diagMin() then
        for _, id in ipairs(Rules.devPanelRows) do ids[#ids + 1] = id end
    end
    local rows = Rules.interfaceRows()
    if rows == nil then return ids, nil end
    ids[#ids + 1] = "ifHead"
    for _, row in ipairs(rows) do ids[#ids + 1] = "if:" .. row.key end
    return ids, rows
end

function Rules.interfaceRow(id)
    local rows = Rules.interfaceRows()
    local key = type(id) == "string" and string.match(id, "^if:(.+)$") or nil
    if rows == nil or key == nil then return nil end
    for _, row in ipairs(rows) do if row.key == key then return row end end
    return nil
end

function Rules.interfaceLabel(row)
    local Text = ProjectALife.Text
    local on = ProjectALife.UiSwitch.on(row.key)
    return row.label .. (on and Text.ui(": ON") or Text.ui(": OFF"))
end

function Rules.panelPlayer()
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
end

function Rules.panelRowShown(id)
    if id == "journal" then
        local missions = ProjectALife.UI2Missions
        return missions ~= nil and type(missions.toggleJournal) == "function"
    end
    if Rules.diagMin() and Rules.devPanelRow(id) then return Rules.devShown() end
    if id == "creator" then return Rules.creatorAllowed(0) == true end
    if id == "report" then
        local report = ProjectALife.BugReport
        return report ~= nil and type(report.available) == "function" and report.available(0) == true
    end
    if id == "diagnostics" then
        local prefs = ProjectALife.MenuPrefs
        if prefs ~= nil and type(prefs.devBlock) == "function" and prefs.devBlock(Rules.panelPlayer()) ~= nil then return false end
        return prefs ~= nil and type(prefs.permitted) == "function" and prefs.permitted(Rules.panelPlayer()) == true
    end
    return true
end

function Rules.panelLabel(id)
    local Text = ProjectALife.Text
    local ifRow = Rules.interfaceRow(id)
    if ifRow ~= nil then return Rules.interfaceLabel(ifRow) end
    if Rules.diagMin() and Rules.devPanelRow(id) then return Rules.devLabel(id) end
    if id == "journal" then return Text.ui("Journal") end
    if id == "status" then return Text.ui("World Status") end
    if id == "creator" then return Text.ui("Creator") end
    if id == "report" then return Text.ui("Report a bug") end
    if id == "discord" then return Text.ui("Join the Discord") end
    local prefs = ProjectALife.MenuPrefs
    local on = prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
    return on and Text.ui("Diagnostics: ON") or Text.ui("Diagnostics: OFF")
end

function Rules.toggleDiagnosticsPref()
    local builder = ProjectALife.MenuBuilder
    if builder ~= nil and type(builder.toggleDiagnostics) == "function" then return builder.toggleDiagnostics(0) end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.setDiagnostics) ~= "function" then return nil end
    return prefs.setDiagnostics(not prefs.diagnostics())
end

function Rules.dumpBlackbox(playerNum)
    local tools, prefs = ProjectALife.DiagTools, ProjectALife.MenuPrefs
    if tools == nil or type(tools.request) ~= "function" then return false end
    if prefs == nil or type(prefs.diagnostics) ~= "function" or prefs.diagnostics() ~= true then
        tools.say(playerNum, ProjectALife.Text.ui("Blackbox dump needs Diagnostics ON"))
        return false
    end
    return tools.request(playerNum, "blackbox", nil) == true
end

-- the dump lands in Lua/ of this side; an MP client also writes its own recorder there when the result arrives
function Rules.blackboxFile()
    local tools = ProjectALife.DiagTools
    local paths = tools ~= nil and type(tools.paths) == "function" and tools.paths() or nil
    if paths == nil then return nil, nil end
    return paths.lua, paths.lua .. tools.separator(paths.lua) .. tools.kinds.blackbox.file
end

-- showFolderInDesktop opens folders only, so the toast names the file; a failed open copies the path
function Rules.openBlackboxPath(playerNum)
    local Text, tools = ProjectALife.Text, ProjectALife.DiagTools
    if tools == nil or type(tools.openFolder) ~= "function" then return false end
    local folder, file = Rules.blackboxFile()
    if folder == nil then
        tools.say(playerNum, Text.ui("Could not find your Zomboid folder."))
        return false
    end
    local opened = tools.openFolder(folder)
    if opened then
        tools.say(playerNum, Text.ui("Blackbox file: {path}", { path = file }))
    elseif tools.copyText(file) then
        tools.say(playerNum, Text.ui("Could not open the folder. Path copied: {path}", { path = file }))
    else
        tools.say(playerNum, Text.ui("Could not open the folder. It is here: {path}", { path = file }))
    end
    if tools.mode() == "remote" then tools.say(playerNum, Text.ui("Server copy: {where}", { where = tools.whereText("blackbox") })) end
    return opened
end

function Rules.panelAction(id)
    local ifRow = Rules.interfaceRow(id)
    if ifRow ~= nil then
        local on = ProjectALife.UiSwitch.flip(ifRow.key)
        Rules.layoutPanel(Rules.panel)
        return on
    end
    if id == "diagnostics" then
        local on = Rules.toggleDiagnosticsPref()
        Rules.layoutPanel(Rules.panel)
        return on
    end
    if Rules.diagMin() and id == "bbpath" then
        local opened = Rules.openBlackboxPath(0)
        Rules.layoutPanel(Rules.panel)
        return opened
    end
    Rules.closePanel()
    if id == "creator" then return Rules.openCreatorKey(0) end
    if id == "discord" then return Rules.openDiscord() end
    Rules.leavePause()
    if id == "blackbox" and Rules.diagMin() then return Rules.dumpBlackbox(0) end
    if id == "journal" then
        local missions = ProjectALife.UI2Missions
        if missions ~= nil and type(missions.toggleJournal) == "function" then missions.toggleJournal() return true end
        return false
    end
    if id == "status" then return Rules.openStatus(0) end
    if id == "report" then return Rules.openReport(0) end
    return false
end

function Rules.panelClick(_, button)
    if not Rules.pauseHit(button) or button.alifeRow == nil then return false end
    return Rules.panelAction(button.alifeRow)
end

function Rules.panelClose(_, button)
    if not Rules.pauseHit(button) then return false end
    return Rules.closePanel()
end

function Rules.panelPrerender(self)
    local Chrome, Kit, Theme = ProjectALife.UI2Chrome, ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local box = Rules.panelBox
    if Chrome ~= nil and type(Chrome.panelPre) == "function" and Kit ~= nil and type(Kit.text) == "function"
            and Theme ~= nil and type(Theme.skin) == "function" then
        Chrome.panelPre(self)
        Kit.text(self, self.alifeTitle, box.pad, box.pad - 4, Theme.skin("chrome").optLight, 1, UIFont.Medium)
        for _, head in ipairs(self.alifeHeads or {}) do
            Kit.text(self, head.text, box.pad, head.y + 2, Theme.skin("chrome").optLight, 1, UIFont.Small)
        end
        return
    end
    self:drawRect(0, 0, self.width, self.height, 0.94, 0.07, 0.07, 0.08)
    self:drawRectBorder(0, 0, self.width, self.height, 0.9, 0.45, 0.45, 0.45)
    self:drawText(self.alifeTitle, box.pad, box.pad - 4, 0.95, 0.95, 0.95, 1, UIFont.Medium)
    for _, head in ipairs(self.alifeHeads or {}) do
        self:drawText(head.text, box.pad, head.y + 2, 0.95, 0.95, 0.95, 1, UIFont.Small)
    end
end

function Rules.skinPanelButton(button)
    local Chrome = ProjectALife.UI2Chrome
    if Chrome ~= nil and type(Chrome.skinButton) == "function" then Chrome.skinButton(button, nil) end
    return button
end

function Rules.panelButton(panel, title, onclick)
    local box = Rules.panelBox
    local button = ISButton:new(box.pad, 0, panel.width - box.pad * 2, box.rowH, title, panel, onclick)
    button:initialise()
    button:instantiate()
    Rules.skinPanelButton(button)
    panel:addChild(button)
    return button
end

function Rules.buildPanel(screen)
    local Text, box = ProjectALife.Text, Rules.panelBox
    if type(ISPanel) ~= "table" or type(ISButton) ~= "table" then return nil end
    local panel = ISPanel:new(0, 0, box.width, box.head + box.pad)
    panel:initialise()
    panel:instantiate()
    panel.alifeTitle = Text.ui("A-Life")
    panel.prerender = Rules.panelPrerender
    panel.rows = {}
    panel.alifeHeads = {}
    for _, id in ipairs((Rules.panelIds())) do
        if id == "ifHead" then
            panel.rows[#panel.rows + 1] = { alifeRow = id, alifeHead = true }
        else
            local button = Rules.panelButton(panel, Rules.panelLabel(id), Rules.panelClick)
            button.alifeRow = id
            local ifRow = Rules.interfaceRow(id)
            if ifRow ~= nil then
                button.tooltip, button.alifeSmall = ifRow.tip, true
                if type(button.setHeight) == "function" then button:setHeight(Rules.panelBox.smallH) else button.height = Rules.panelBox.smallH end
            end
            panel.rows[#panel.rows + 1] = button
        end
    end
    panel.closeButton = ISButton:new(box.width - box.pad - box.close, math.floor((box.head - box.close) / 2) + 2, box.close, box.close,
        "X", panel, Rules.panelClose)
    panel.closeButton:initialise()
    panel.closeButton:instantiate()
    Rules.skinPanelButton(panel.closeButton)
    panel:addChild(panel.closeButton)
    if type(panel.setWantKeyEvents) == "function" then panel:setWantKeyEvents(true) end
    panel.isKeyConsumed = function(_, key) return Rules.isEscape(key) end
    panel.onKeyRelease = function(_, key) if Rules.isEscape(key) then Rules.closePanel() end end
    panel:setVisible(false)
    screen:addChild(panel)
    return panel
end

function Rules.isEscape(key)
    return key ~= nil and type(Keyboard) == "table" and key == Keyboard.KEY_ESCAPE
end

function Rules.layoutPanel(panel)
    if panel == nil or panel.rows == nil then return end
    local box = Rules.panelBox
    local y = box.head + box.pad
    panel.alifeHeads = {}
    for _, button in ipairs(panel.rows) do
        if button.alifeHead then
            panel.alifeHeads[#panel.alifeHeads + 1] = { y = y, text = ProjectALife.Text.ui("Interface") }
            y = y + box.headRow
        else
            local shown = Rules.panelRowShown(button.alifeRow)
            button.enable = shown
            button:setVisible(shown)
            button.title = Rules.panelLabel(button.alifeRow)
            if button.alifeRow == "diagnostics" then
                local prefs = ProjectALife.MenuPrefs
                button.alifeOn = prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
            end
            if shown then
                Rules.placePause(button, box.pad, y)
                y = y + button.height + (button.alifeSmall and box.smallGap or box.gap)
            end
        end
    end
    local height = y - box.gap + box.pad
    if type(panel.setHeight) == "function" then panel:setHeight(height) else panel.height = height end
    local core = getCore()
    local x = core:getScreenWidth() - box.width - Rules.pauseBox.right
    Rules.placePause(panel, x, Rules.pauseBox.top + Rules.pauseBox.height + Rules.pauseBox.gap)
end

function Rules.openPanel()
    local access = Rules.access
    local screen = MainScreen and MainScreen.instance or nil
    if access == nil or screen == nil then return false end
    if Rules.panel == nil then Rules.panel = Rules.buildPanel(screen) end
    local panel = Rules.panel
    if panel == nil then return false end
    Rules.layoutPanel(panel)
    panel:setVisible(true)
    if type(panel.bringToTop) == "function" then panel:bringToTop() end
    Rules.panelOpen = true
    return true
end

function Rules.closePanel()
    local panel = Rules.panel
    Rules.panelOpen = false
    if panel == nil then return false end
    panel:setVisible(false)
    return true
end

function Rules.pausePanel(_, button)
    if not Rules.pauseHit(button) then return false end
    if Rules.panelOpen == true then return Rules.closePanel() end
    return Rules.openPanel()
end

function Rules.attachPausePanel(screen)
    local Text, box = ProjectALife.Text, Rules.pauseBox
    local access = { mode = "panel" }
    access.panel = ISButton:new(0, 0, box.width, box.height, Text.ui("A-Life panel"), access, Rules.pausePanel)
    access.panel:initialise()
    access.panel:instantiate()
    screen:addChild(access.panel)
    access.panel.onEnterFromGame = function() Rules.closePanel() Rules.layoutPauseButton(access) end
    screen.alifeAccess = access
    Rules.access = access
    Rules.panel = nil
    Rules.panelOpen = false
    Rules.layoutPauseButton(access)
    return true
end

function Rules.layoutPauseButton(access)
    if access == nil or access.panel == nil then return end
    local box = Rules.pauseBox
    Rules.placePause(access.panel, getCore():getScreenWidth() - box.width - box.right, box.top)
end

function Rules.attachPauseMenu()
    local Text = ProjectALife.Text
    local screen = MainScreen and MainScreen.instance or nil
    if screen == nil or screen.inGame ~= true or screen.alifeAccess ~= nil then return false end
    if type(ISButton) ~= "table" or type(getCore) ~= "function" then return false end
    if Rules.panelMode() then return Rules.attachPausePanel(screen) end
    local box = Rules.pauseBox
    local access = {}
    access.status = ISButton:new(0, 0, box.width, box.height, Text.ui("A-Life world status"), access,
        Rules.pauseStatus)
    access.creator = ISButton:new(0, 0, box.width, box.height, Text.ui("A-Life Creator"), access,
        Rules.pauseCreator)
    access.report = ISButton:new(0, 0, box.width, box.height, Text.ui("A-Life: report a bug"), access,
        Rules.pauseReport)
    for _, button in ipairs({ access.status, access.creator, access.report }) do
        button:initialise()
        button:instantiate()
        screen:addChild(button)
    end
    access.status.onEnterFromGame = function() Rules.refreshPauseMenu(access) end
    screen.alifeAccess = access
    Rules.refreshPauseMenu(access)
    return true
end

Rules.registerKeys()
if type(Events) == "table" and Events.OnKeyPressed ~= nil
        and type(Events.OnKeyPressed.Add) == "function" then
    Events.OnKeyPressed.Add(Rules.onKeyPressed)
end
if type(Events) == "table" and Events.OnGameStart ~= nil
        and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(Rules.attachPauseMenu)
end

return Rules
