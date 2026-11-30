require "ProjectALife/Core/ALifeVersion"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISPanel"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifePerf"
require "ProjectALife/Interface/ALifeStatusStore"
require "ProjectALife/Admin/ALifeSpawnDoctor"
require "ProjectALife/Interface/ALifeSafehouseClient"
require "ProjectALife/Interface/ALifeDiscordLink"
require "ProjectALife/Interface/ALifeUiMetrics"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2ChromeWin"

ProjectALife = ProjectALife or {}

local StatusStore = ProjectALife.StatusStore
ALifeStatusWindow = ISCollapsableWindow:derive("ALifeStatusWindow")
ALifeStatusWindow.instance = nil

function ALifeStatusWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local Text, Metrics = ProjectALife.Text, ProjectALife.UiMetrics
    Metrics.listen(ALifeStatusWindow, ALifeStatusWindow.onScale)
    local function button(label, callback)
        local control = Metrics.button(0, 0, 100, 24, label, self, callback, 1, true)
        ProjectALife.UI2Chrome.styleButton(control, label == Text.ui("Join the A-Life Discord"))
        self:addChild(control)
        return control
    end
    self.refresh = button(Text.ui("Refresh"), ALifeStatusWindow.onRefresh)
    self.discord = button(Text.ui("Join the A-Life Discord"), ProjectALife.DiscordLink.onButton)
    local body = ISPanel:new(14, self:titleBarHeight() + 14, self.width - 28, 100)
    body:initialise()
    body.backgroundColor = ProjectALife.UI2Theme.alpha("ink", 1)
    body.borderColor = ProjectALife.UI2Theme.alpha("border", 1)
    body.prerender = function(panel)
        ISPanel.prerender(panel)
        panel:setStencilRect(1, 1, panel.width - 2, panel.height - 2)
        for _, row in ipairs(panel.rows or {}) do
            local color = row.heading and { 0.95, 0.75, 0.45 } or { 0.9, 0.93, 0.94 }
            if row.tone == "blocker" then color = { 1.0, 0.45, 0.42 } elseif row.tone == "limit" then color = { 1.0, 0.72, 0.2 } end
            Metrics.draw(panel, row.text, 12, row.y, color[1], color[2], color[3], 1, UIFont.Small, row.scale)
        end
    end
    body.render = function(panel) panel:clearStencilRect() end
    body.onMouseWheel = function(panel, delta)
        panel:setYScroll(panel:getYScroll() - delta * (Metrics.lineHeight(UIFont.Small, Metrics.scale()) + 8) * 3)
        return true
    end
    self:addChild(body)
    body:setScrollChildren(true)
    body:addScrollBars()
    self.body = body
    self:layoutContent()
end

function ALifeStatusWindow:layoutContent()
    if self.body == nil then return end
    local Metrics = ProjectALife.UiMetrics
    local scale = Metrics.scale()
    local fontH = Metrics.lineHeight(UIFont.Small, scale)
    if self.layoutW == self.width and self.layoutH == self.height and self.fontH == fontH then return end
    self.fontH, self.scale = fontH, scale
    local rowH, gap = fontH + math.ceil(12 * scale), 8
    local buttons = { self.refresh, self.discord }
    local x, row = 14, 0
    for _, control in ipairs(buttons) do
        local width = math.min(Metrics.buttonWidth(control.title, scale), self.width - 28)
        if x > 14 and x + width > self.width - 14 then x, row = 14, row + 1 end
        control.zoom = scale
        control:setX(x)
        control:setWidth(width)
        control:setHeight(rowH)
        control.layoutRow = row
        x = x + width + gap
    end
    local buttonY = self.height - 14 - (row + 1) * rowH - row * gap
    for _, control in ipairs(buttons) do control:setY(buttonY + control.layoutRow * (rowH + gap)) end
    local top = self:titleBarHeight() + 12
    self.body:setY(top)
    self.body:setWidth(self.width - 28)
    self.body:setHeight(math.max(60, buttonY - top - 12))
    self.layoutW, self.layoutH = self.width, self.height
    self.contentKey = nil
end

function ALifeStatusWindow:onRefresh()
    StatusStore.request(getSpecificPlayer(self.playerNum))
end

function ALifeStatusWindow:doctorRows(rows)
    local doctor = ProjectALife.SpawnDoctor
    if doctor == nil then return end
    local facts = doctor.collect()
    facts.status = self.status
    local findings = doctor.diagnose(facts)
    rows[#rows + 1] = { text = ProjectALife.Text.ui("NPC check"), heading = true }
    if #findings == 0 then
        rows[#rows + 1] = { text = ProjectALife.Text.ui("Nothing blocks spawns") }
        return
    end
    for _, finding in ipairs(findings) do
        rows[#rows + 1] = { text = finding.text .. ". " .. finding.fix, tone = finding.level }
    end
end

function ALifeStatusWindow.frameCostText(live)
    if type(live) ~= "table" or live.on ~= true or live.ready ~= true then
        return { "This computer: measuring frame cost, a few seconds..." }
    end
    local lines = {}
    lines[#lines + 1] = "This computer: " .. string.format("%.0f", live.fps or 0) .. " fps, frame "
        .. string.format("%.1f", live.gapAvg or 0) .. " ms (worst " .. string.format("%.0f", live.gapMax or 0)
        .. " ms), A-Life frame work about " .. string.format("%.2f", live.frameMs or 0)
        .. " ms (1 in " .. tostring(live.every) .. " frames timed, last few seconds)"
    local parts = {}
    for index = 1, math.min(5, #live.rows) do
        local row = live.rows[index]
        parts[#parts + 1] = tostring(row.name) .. " " .. string.format("%.2f", row.ms) .. (row.nested and "*" or "")
    end
    if #parts > 0 then lines[#lines + 1] = "Heaviest per frame (ms, * = inside another): " .. table.concat(parts, ", ") end
    return lines
end

function ALifeStatusWindow:frameCost()
    local profiler = ProjectALife.Profiler
    if profiler == nil or type(profiler.hold) ~= "function" then return nil end
    profiler.hold("statuswindow", 4000)
    local now = profiler.nowMs()
    if self.frameCostAtMs == nil or now - self.frameCostAtMs >= 2000 then
        self.frameCostAtMs = now
        self.frameCostRows = ALifeStatusWindow.frameCostText(profiler.live())
    end
    return self.frameCostRows
end

function ALifeStatusWindow:serverRows(rows)
    local check = self.status ~= nil and self.status.serverCheck or nil
    if type(check) ~= "table" then return end
    rows[#rows + 1] = { text = ProjectALife.Text.ui("Server check"), heading = true }
    if check.verdict == "OK" then
        rows[#rows + 1] = { text = ProjectALife.Text.ui("Mod files, options and mods look right") }
        return
    end
    for _, finding in ipairs(check.rows or {}) do
        rows[#rows + 1] = { text = tostring(finding.text) .. ". " .. tostring(finding.fix), tone = finding.level == "error" and "blocker" or "limit" }
    end
    if (tonumber(check.count) or 0) > #(check.rows or {}) then
        rows[#rows + 1] = { text = tostring(check.count - #check.rows) .. " more in the server log", tone = "limit" }
    end
end

function ALifeStatusWindow:costRows(rows)
    local status = self.status
    local ticked = status ~= nil and status.costPerSecond ~= nil
    local frame = self:frameCost()
    if not ticked and frame == nil then return end
    rows[#rows + 1] = { text = ProjectALife.Text.ui("A-Life cost"), heading = true }
    local perf = ProjectALife.Perf
    if perf ~= nil and type(perf.statusText) == "function" then rows[#rows + 1] = { text = perf.statusText() } end
    if ticked then
        rows[#rows + 1] = { text = "About " .. tostring(status.costPerSecond) .. " ms of work per second (a tick every "
            .. tostring(status.costIntervalMs) .. " ms averages " .. tostring(status.costTickMs) .. " ms)" }
        local parts = {}
        for _, row in ipairs(status.costRows or {}) do parts[#parts + 1] = tostring(row.name) .. " " .. tostring(row.ms) end
        if #parts > 0 then rows[#rows + 1] = { text = "Heaviest per tick (ms): " .. table.concat(parts, ", ") } end
    end
    for _, text in ipairs(frame or {}) do rows[#rows + 1] = { text = text } end
    if status ~= nil and type(status.perf) == "table" and type(status.perf.text) == "string"
            and status.perf.side ~= "sp" then
        rows[#rows + 1] = { text = "Server profiler: " .. status.perf.text }
    end
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() then
        rows[#rows + 1] = { text = "Diagnostics is on here and slows the game", tone = "limit" }
    end
end

function ALifeStatusWindow:statusRows()
    local status = self.status
    local lines
    if status == nil then
        lines = { "Waiting for server status..." }
    else
        local runtimeState = "running"
        if status.runtimeEnabled == false then
            runtimeState = "disabled"
        elseif status.runtimeStarted ~= true then
            runtimeState = "starting"
            local retry = ProjectALife.RuntimeRetry
            if status.startState ~= nil and retry ~= nil then
                runtimeState = retry.line(status.startState, status.startRetry, status.startReason)
            end
        elseif (tonumber(status.tickCount) or 0) == 0 then
            runtimeState = "waiting for first tick"
        end
        lines = {
            "Actors: " .. tostring(status.total or 0),
            "Active / spawning: " .. tostring(status.active or 0)
                .. " / " .. tostring(status.spawning or 0),
            "Dormant / dead: " .. tostring(status.dormant or 0)
                .. " / " .. tostring(status.dead or 0),
            "Physical shells: " .. tostring(status.shells or 0),
            "Running actions: " .. tostring(status.runningActions or 0),
            "Pending spawns: " .. tostring(status.pendingSpawns or 0),
            "Watchdog recoveries: " .. tostring(status.recoveries or 0),

            "Offline squads on the map: " .. tostring(status.offlineSquads or 0),
            "Offline founded / refused: " .. tostring(status.offlineFounded or 0)
                .. " / " .. tostring(status.offlineRefused or 0)
                .. (status.offlineRefusedWhy ~= nil
                    and (" (" .. tostring(status.offlineRefusedWhy) .. ")") or ""),
            "Far cleaner: " .. tostring(status.farCleanerProfile or "none") .. " map, "
                .. (status.farCleanerOn == true and "on" or "off") .. ", stowed "
                .. tostring(status.farCleanerGroups or 0) .. " groups / " .. tostring(status.farCleanerActors or 0) .. " NPCs",
            "Encounter rolls / spawned: " .. tostring(status.encounterRolls or 0)
                .. " / " .. tostring(status.encounterPlaced or 0),
            "Runtime: " .. runtimeState,
            "Pacing: " .. tostring(status.worldPressureCommitted or 0)
                .. " new crews, " .. tostring(status.worldPressureRefused or 0) .. " refusals",
            "Last pacing refusal: " .. tostring(status.worldPressureReason or "none")
                .. " (last delay " .. tostring(status.worldPressureRetryHours or 0) .. "h)",
            "Proof car: " .. tostring(status.roadProof or "off"),
            "World census: " .. tostring(status.censusAlive or 0) .. " in the world, "
                .. tostring(status.censusLiving or 0) .. " living of " .. tostring(status.censusTotal or 0)
                .. ((status.censusSetting ~= nil and status.censusSetting ~= status.censusTotal)
                    and (" (this world's pool was fixed at " .. tostring(status.censusTotal or 0)
                        .. " when it began; the setting now says " .. tostring(status.censusSetting)
                        .. " and applies to new worlds)") or "")
                .. ", killed " .. tostring(status.censusKilled or 0)
                .. ", arrivals " .. tostring(status.censusArrivals or 0),
            "Census by faction (alive/killed/arrived): " .. tostring(status.censusFactions or "none"),
            "Health: " .. ((status.healthOk == true) and "OK" or
                (tostring(status.healthErrors or 0) .. " error(s)")),
            "Runtime faults / overruns: " .. tostring(status.runtimeFaults or 0)
                .. " / " .. tostring(status.tickOverruns or 0),
            "Protected areas: " .. tostring(status.noSpawnZones or 0),
            "Tick ms (last / max): " .. tostring(status.lastTickMs or 0)
                .. " / " .. tostring(status.maximumTickMs or 0),
            "Tick count / budget: " .. tostring(status.tickCount or 0)
                .. " / " .. tostring(status.tickBudget or 0),
        }
    end
    local rows = {}
    local headings = { [1] = "NPC activity", [8] = "Squads and encounters", [11] = "Simulation",
        [14] = "World population", [16] = "Health and performance" }
    for index, line in ipairs(lines) do
        if status ~= nil and headings[index] then
            rows[#rows + 1] = { text = ProjectALife.Text.ui(headings[index]), heading = true }
        end
        rows[#rows + 1] = { text = line }
    end
    self:doctorRows(rows)
    self:costRows(rows)
    self:serverRows(rows)
    local knock = ProjectALife.SafehouseClient.statusText(self.playerNum)
    if knock ~= nil then rows[#rows + 1] = { text = knock } end
    rows[#rows + 1] = { text = ProjectALife.Text.ui("Reputation (last known)"), heading = true }
    local screen = ProjectALife.RepScreen
    local levelText = screen ~= nil and type(screen.levelName) == "function" and screen.levelName() or nil
    if levelText ~= nil then rows[#rows + 1] = { text = levelText } end
    local reputation = StatusStore.reputation
    local relations = reputation and reputation.relations or nil
    if type(relations) ~= "table" or #relations == 0 then
        rows[#rows + 1] = { text = ProjectALife.Text.ui("No faction overrides") }
    else
        for _, entry in ipairs(relations) do
            local cause = entry.cause and " (" .. tostring(entry.cause) .. ")" or ""
            rows[#rows + 1] = { text = tostring(entry.factionName or entry.factionId) .. ": "
                .. tostring(entry.status or "neutral") .. cause }
        end
    end
    return rows
end

function ALifeStatusWindow:refreshContent()
    local rows = self:statusRows()
    local scale = self.scale or 1
    local keys = { tostring(scale) }
    for _, row in ipairs(rows) do keys[#keys + 1] = row.text end
    local key = table.concat(keys, "\n")
    if self.contentKey == key then return end
    self.contentKey = key
    local body, y = self.body, 12
    body.rows = {}
    for index, row in ipairs(rows) do
        if row.heading and index > 1 then y = y + 12 * scale end
        for _, text in ipairs(ProjectALife.UiMetrics.wrap(UIFont.Small, row.text, body.width - 40, scale)) do
            body.rows[#body.rows + 1] = { text = text, y = y, heading = row.heading, tone = row.tone, scale = scale }
            y = y + self.fontH + 6
        end
        y = y + (row.heading and 4 or 2)
    end
    body:setScrollHeight(y + 12)
    body:setYScroll(math.max(math.min(0, body.height - y - 12), body:getYScroll()))
end

function ALifeStatusWindow:prerender()
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    if (self.screenW ~= sw or self.screenH ~= sh) and (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) then
        self.screenW, self.screenH = sw, sh
        ALifeStatusWindow.onScale()
    end
    self:layoutContent()
    self:refreshContent()
    ISCollapsableWindow.prerender(self)
end

function ALifeStatusWindow:close()
    local chrome = ProjectALife.UI2Chrome
    if chrome ~= nil and type(chrome.padRelease) == "function" then chrome.padRelease(self) end
    self:setVisible(false)
    self:removeFromUIManager()
    ALifeStatusWindow.instance = nil
end

function ALifeStatusWindow.size()
    local scale = math.max(1, getTextManager():getFontHeight(UIFont.Small) / 16) * ProjectALife.UiMetrics.scale()
    return math.min(math.floor(650 * scale), getCore():getScreenWidth() - 40),
        math.min(math.floor(700 * scale), getCore():getScreenHeight() - 40)
end

function ALifeStatusWindow.onScale()
    local window = ALifeStatusWindow.instance
    if window == nil then return end
    local width, height = ALifeStatusWindow.size()
    if type(window.setWidth) == "function" then window:setWidth(width) end
    if type(window.setHeight) == "function" then window:setHeight(height) end
    local maxX = math.max(0, getCore():getScreenWidth() - width)
    local maxY = math.max(0, getCore():getScreenHeight() - height)
    if type(window.setX) == "function" and window.x ~= nil and window.x > maxX then window:setX(maxX) end
    if type(window.setY) == "function" and window.y ~= nil and window.y > maxY then window:setY(maxY) end
    window.layoutW = nil
    window.contentKey = nil
end

function ALifeStatusWindow:isKeyConsumed(key)
    return Keyboard ~= nil and (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) and key == Keyboard.KEY_ESCAPE
end

function ALifeStatusWindow:onKeyRelease(key)
    if Keyboard ~= nil and (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) and key == Keyboard.KEY_ESCAPE then self:close() end
end

function ALifeStatusWindow.padScroll(window, delta)
    local body = window.body
    if body == nil or type(body.onMouseWheel) ~= "function" then return false end
    body:onMouseWheel(delta)
    return true
end

function ALifeStatusWindow:onJoypadDown(button, joypadData)
    if self.padPlayer == nil or type(Joypad) ~= "table" then return ISCollapsableWindow.onJoypadDown(self, button, joypadData) end
    if ProjectALife.UI2Chrome.padStale(self) then return end
    if button == Joypad.BButton then
        self:close()
    elseif button == Joypad.AButton then
        self:onRefresh()
    end
end

function ALifeStatusWindow:onJoypadDirUp(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirUp(self, joypadData) end
    ALifeStatusWindow.padScroll(self, -1)
end

function ALifeStatusWindow:onJoypadDirDown(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirDown(self, joypadData) end
    ALifeStatusWindow.padScroll(self, 1)
end

function ALifeStatusWindow:new(playerNum)
    local width, height = ALifeStatusWindow.size()
    local x = math.max(20, (getCore():getScreenWidth() - width) / 2)
    local y = math.max(20, (getCore():getScreenHeight() - height) / 2)
    local window = ISCollapsableWindow.new(self, x, y, width, height)
    window.playerNum = playerNum
    window.status = StatusStore.value
    window.resizable = false
    ProjectALife.UI2Chrome.styleWindow(window)
    window:setTitle(ProjectALife.Version.title("Project A-Life Status"))
    return window
end

function ALifeStatusWindow.toggle(playerNum)
    if ALifeStatusWindow.instance ~= nil then
        ALifeStatusWindow.instance:close()
        return
    end
    local window = ALifeStatusWindow:new(playerNum)
    window:initialise()
    if type(window.setWantKeyEvents) == "function" then window:setWantKeyEvents(true) end
    window:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "status") end
    ALifeStatusWindow.instance = window
    local chrome = ProjectALife.UI2Chrome
    if chrome ~= nil and type(chrome.padTake) == "function" then chrome.padTake(window, playerNum, "padfocus_popups") end
    StatusStore.request(getSpecificPlayer(playerNum))
end

StatusStore.subscribe(function(status)
    if ALifeStatusWindow.instance ~= nil then
        ALifeStatusWindow.instance.status = status
    end
end)

return ALifeStatusWindow
