require "ProjectALife/Core/ALifeVersion"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISTickBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"

ProjectALife = ProjectALife or {}

local Client = {
    state = nil, lists = {}, listKind = "pending", overrides = {}, message = nil, markersOn = false,
    markerText = "[A-Life site]", lastScanTotal = nil, requestedAt = {},
}
ProjectALife.CleanupClient = Client

Client.reasons = {
    admin_required = "Only an admin may use this.",
    cleanup_busy = "A scan or a cleanup is already running.",
    cleanup_running = "A cleanup is already running.",
    confirm_phrase_required = "Type the confirmation phrase exactly.",
    second_confirmation_required = "Type the second confirmation phrase too.",
    no_scope = "Tick at least one thing to remove.",
    runtime_not_started = "A-Life is not running in this world yet. Wait for it to start.",
    already_done = "The cleanup is finished. Use 'Let A-Life spawn again' to undo the lock.",
    nothing_to_cancel = "Nothing to cancel.",
    nothing_to_finish = "There is no running cleanup to finish.",
    rate_limited = "Too fast, try again in a moment.",
    no_job = "Run a scan first.",
    unknown_list = "That list does not exist.",
}

Client.rows = {
    { key = "npcs", label = "People: NPCs, squads, visitors, raiders", count = "npcs.found", on = true },
    { key = "bases", label = "Bases: outposts, camps, scenes, props", count = "bases.found", on = true },
    { key = "vehicles", label = "Vehicles A-Life placed", count = "vehicles.found", on = true },
    { key = "markers", label = "Map markers and contact lists", count = "markers.havens", on = true },
    { key = "worldState", label = "A-Life world data (mod data)", count = "world.tables", on = true },
    { key = "corpsesAndLoot", label = "NPC corpses and A-Life issued loot", count = "loot.corpses", on = false },
    { key = "companions", label = "Companions that follow you", count = "npcs.companions", on = false },
    { key = "reputation", label = "Reputation (risky)", count = "reputation.tables", on = false, risky = true },
    { key = "unverified", label = "Unverified objects (risky)", count = "bases.unverified", on = false, risky = true },
    { key = "safehouses", label = "Also objects inside safehouses", count = "bases.protected", on = false },
    { key = "creatorStore", label = "Server copy of Creator data (risky)", count = "creator.tables", on = false, risky = true },
}

Client.tabs = {
    { kind = "pending", label = "Pending" }, { kind = "sites", label = "Sites" }, { kind = "skipped", label = "Skipped" },
    { kind = "protected", label = "Protected" }, { kind = "unverified", label = "Unverified" },
    { kind = "companions", label = "Companions" }, { kind = "report", label = "Report" },
}

function Client.send(command, args)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", command, args or {})
    return true
end

function Client.counts()
    local state = Client.state
    local job = type(state) == "table" and state.job or nil
    return type(job) == "table" and job.counts or {}
end

function Client.mode()
    local state = Client.state
    return type(state) == "table" and state.mode or "idle"
end

function Client.sumFound(counts)
    local total = 0
    for _, key in ipairs({ "npcs.found", "bases.found", "vehicles.found", "loot.corpses", "bases.protected", "bases.unverified" }) do
        total = total + (tonumber(counts[key]) or 0)
    end
    return total
end

function Client.removedTotal(counts)
    local total = 0
    for key, value in pairs(counts) do
        if string.sub(key, -8) == ".removed" then total = total + (tonumber(value) or 0) end
    end
    return total
end

function Client.reasonText(reason)
    return Client.reasons[tostring(reason)] or tostring(reason)
end

function Client.clearMarkers(arguments)
    local instance = ISWorldMap_instance
    local api = instance ~= nil and instance.mapAPI ~= nil and type(instance.mapAPI.getSymbolsAPI) == "function"
        and instance.mapAPI:getSymbolsAPI() or nil
    local removed = 0
    if api ~= nil and type(api.getSymbolCount) == "function" and type(api.removeSymbolByIndex) == "function" then
        local prefixes = { "Camp", "House", "Outpost", "Post", "Home" }
        for index = api:getSymbolCount() - 1, 0, -1 do
            local symbol = api:getSymbolByIndex(index)
            if symbol ~= nil and type(symbol.getWorldX) == "function" then
                local text = nil
                if type(symbol.getUntranslatedText) == "function" then text = symbol:getUntranslatedText() end
                if text == nil and type(symbol.getTranslatedText) == "function" then text = symbol:getTranslatedText() end
                local named = false
                for _, prefix in ipairs(prefixes) do
                    if type(text) == "string" and string.sub(text, 1, #prefix) == prefix then named = true end
                end
                if text == Client.markerText then named = true end
                if named then
                    for _, row in ipairs(type(arguments.rows) == "table" and arguments.rows or {}) do
                        if math.abs(symbol:getWorldX() - tonumber(row.x)) <= 1.5 and math.abs(symbol:getWorldY() - tonumber(row.y)) <= 1.5 then
                            api:removeSymbolByIndex(index)
                            removed = removed + 1
                            break
                        end
                    end
                end
            end
        end
    end
    local radio = ProjectALife.FieldRadioData
    if radio ~= nil and type(radio.reset) == "function" then pcall(radio.reset) end
    Client.message = "Map markers removed here: " .. tostring(removed)
    return removed
end

function Client.toggleMarkers()
    local instance = ISWorldMap_instance
    if instance == nil and ISWorldMap ~= nil and type(ISWorldMap.ShowWorldMap) == "function" then
        pcall(ISWorldMap.ShowWorldMap, 0, 0, 0, 1.0)
        instance = ISWorldMap_instance
    end
    local api = instance ~= nil and instance.mapAPI ~= nil and type(instance.mapAPI.getSymbolsAPI) == "function"
        and instance.mapAPI:getSymbolsAPI() or nil
    if api == nil then
        Client.message = "Open the world map once, then press this again."
        return false
    end
    if Client.markersOn then
        for index = api:getSymbolCount() - 1, 0, -1 do
            local symbol = api:getSymbolByIndex(index)
            local text = symbol ~= nil and type(symbol.getUntranslatedText) == "function" and symbol:getUntranslatedText() or nil
            if text == Client.markerText then api:removeSymbolByIndex(index) end
        end
        Client.markersOn = false
        return true
    end
    local rows = {}
    for _, kind in ipairs({ "pending", "sites", "protected", "unverified", "skipped" }) do
        local list = Client.lists[kind]
        for _, row in ipairs(list ~= nil and list.rows or {}) do rows[#rows + 1] = row end
    end
    for _, row in ipairs(type(Client.state) == "table" and Client.state.pendingRows or {}) do rows[#rows + 1] = row end
    for _, row in ipairs(rows) do
        if tonumber(row.x) ~= nil and tonumber(row.y) ~= nil then
            pcall(function()
                local symbol = api:addUntranslatedText(Client.markerText, api:getDefaultTextLayerID(), tonumber(row.x), tonumber(row.y))
                local mark = ProjectALife.UI2Theme.skin("ui").danger
                symbol:setRGBA(mark.r, mark.g, mark.b, 1.0)
                symbol:setAnchor(0.5, 0.5)
            end)
        end
    end
    Client.markersOn = true
    return true
end

function Client.teleport(row)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(row) ~= "table" or tonumber(row.x) == nil or tonumber(row.y) == nil then return false end
    local x, y, z = math.floor(tonumber(row.x)), math.floor(tonumber(row.y)), math.floor(tonumber(row.z) or 0)
    if type(isClient) == "function" and isClient() == true then
        if type(SendCommandToServer) ~= "function" then return false end
        SendCommandToServer("/teleportto " .. x .. "," .. y .. "," .. z)
        return true
    end
    if type(player.teleportTo) == "function" then
        return pcall(player.teleportTo, player, x + 0.5, y + 0.5, z)
    end
    local ok = pcall(function()
        player:setX(x + 0.5)
        player:setY(y + 0.5)
        player:setZ(z)
        player:setLastX(x + 0.5)
        player:setLastY(y + 0.5)
        player:setLastZ(z)
    end)
    return ok
end

function Client.showOnMap(row)
    if type(row) ~= "table" or tonumber(row.x) == nil or ISWorldMap == nil or type(ISWorldMap.ShowWorldMap) ~= "function" then
        return false
    end
    return pcall(ISWorldMap.ShowWorldMap, 0, tonumber(row.x), tonumber(row.y), 12.0)
end

function Client.receive(module, command, args)
    if module ~= "ProjectALife" or type(command) ~= "string" or string.sub(command, 1, 7) ~= "cleanup" then return end
    args = type(args) == "table" and args or {}
    if command == "cleanupMarkers" then
        Client.clearMarkers(args)
    elseif command == "cleanupListResult" then
        if args.ok == true and args.kind ~= nil then Client.lists[args.kind] = args else Client.message = Client.reasonText(args.reason) end
    else
        if args.ok == false and args.reason ~= nil then Client.message = Client.reasonText(args.reason) else Client.message = nil end
        if args.mode ~= nil then
            Client.state = args
            local job = args.job
            if type(job) == "table" and job.kind == "scan" and job.finished == true then
                Client.lastScanTotal = Client.sumFound(job.counts or {})
            end
        end
    end
    local window = ALifeCleanupWindow ~= nil and ALifeCleanupWindow.instance or nil
    if window ~= nil then window:refresh() end
end

ALifeCleanupWindow = ISCollapsableWindow:derive("ALifeCleanupWindow")
ALifeCleanupWindow.instance = nil

local PAD, GAP = 12, 8
local HINT = {
    "Safe uninstall: 1. back up the save.  2. Scan.  3. Remove with the ticked scopes.",
    "4. Walk to the Pending places until the counter is 0.  5. Scan again: all zero.  6. Disable the mod.",
    "Only things A-Life made are removed. Player builds, safehouses and other mods are skipped and listed.",
}
local CONFIRM1 = "Confirmation: type REMOVE ALIFE"
local CONFIRM2 = "Risky scopes: type I UNDERSTAND"
local RISKY_ON = "Risky scope or override ticked: the second phrase is required."
local RISKY_OFF = "Risky scopes are off."
local COUNT_ROOM = "  (00000)"

local function fontHeight(font)
    return getTextManager():getFontHeight(font)
end

local function textWidth(font, text)
    return getTextManager():MeasureStringX(font, text)
end

function ALifeCleanupWindow.wrap(font, text, width)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(text), "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and textWidth(font, try) > width then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

local function flow(buttons, x, y, width, apply)
    local cx, rowH = x, 0
    for _, button in ipairs(buttons) do
        if cx > x and cx + button.width > x + width then
            cx = x
            y = y + rowH + GAP / 2
            rowH = 0
        end
        if apply then
            button:setX(cx)
            button:setY(y)
        end
        cx = cx + button.width + GAP / 2
        rowH = math.max(rowH, button.height)
    end
    return y + rowH
end

function ALifeCleanupWindow:new()
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local width, height = math.min(900, screenW - 20), math.min(680, screenH - 20)
    local window = ISCollapsableWindow.new(self, math.max(10, (screenW - width) / 2), math.max(10, (screenH - height) / 2), width, height)
    window.resizable = true
    window:setTitle(ProjectALife.Version.title("CLEANUP A-LIFE"))
    ProjectALife.UI2Chrome.styleWindow(window)
    return window
end

function ALifeCleanupWindow:addButton(label, handler)
    local font = UIFont.Small
    local button = ISButton:new(0, 0, textWidth(font, label) + 24, math.max(24, fontHeight(font) + 8), label, self, handler)
    button:initialise()
    button:instantiate()
    ProjectALife.UI2Chrome.styleButton(button, false)
    self:addChild(button)
    return button
end

function ALifeCleanupWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local lineH = fontHeight(UIFont.Small)
    self.ticks = ISTickBox:new(PAD, 0, 10, math.max(16, lineH - 2), "", self, ALifeCleanupWindow.onTick)
    self.ticks:initialise()
    self.ticks:instantiate()
    self:addChild(self.ticks)
    for _, row in ipairs(Client.rows) do self.ticks:addOption(row.label, row.key) end
    local saved = Client.saved
    for index, row in ipairs(Client.rows) do
        local on = row.on == true
        if saved ~= nil and saved.ticks[row.key] ~= nil then on = saved.ticks[row.key] end
        self.ticks:setSelected(index, on)
    end
    local widest = 0
    for _, row in ipairs(Client.rows) do widest = math.max(widest, textWidth(UIFont.Small, row.label .. COUNT_ROOM)) end
    self.leftNeed = math.max(320, self.ticks.boxSize + self.ticks.textGap + widest + 4)

    self.phrase = ISTextEntryBox:new("", PAD, 0, 200, lineH + 8)
    self.phrase:initialise()
    self.phrase:instantiate()
    self:addChild(self.phrase)
    self.phrase2 = ISTextEntryBox:new("", PAD, 0, 200, lineH + 8)
    self.phrase2:initialise()
    self.phrase2:instantiate()
    self:addChild(self.phrase2)

    self.scanButton = self:addButton("1. Scan", ALifeCleanupWindow.onScan)
    self.cancelButton = self:addButton("Cancel run", ALifeCleanupWindow.onCancel)
    self.runButton = self:addButton("2. REMOVE", ALifeCleanupWindow.onRun)
    self:tint(self.runButton, "danger")
    self.finishButton = self:addButton("Finish, leave pending", ALifeCleanupWindow.onFinish)
    self.reopenButton = self:addButton("Let A-Life spawn again", ALifeCleanupWindow.onReopen)
    self.refreshButton = self:addButton("Refresh", ALifeCleanupWindow.onRefresh)
    self.mapButton = self:addButton("Markers on map", ALifeCleanupWindow.onToggleMarkers)
    self.closeButton = self:addButton("Close", ALifeCleanupWindow.onClose)

    self.tabButtons = {}
    for _, tab in ipairs(Client.tabs) do
        local button = self:addButton(tab.label, ALifeCleanupWindow.onTab)
        button.internal = tab.kind
        self.tabButtons[#self.tabButtons + 1] = button
    end
    self.list = ISScrollingListBox:new(0, 0, 300, 200)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = math.max(20, lineH + 4)
    self.list.font = UIFont.Small
    self.list.drawBorder = true
    self.list.backgroundColor = ProjectALife.UI2Theme.rgba("panel", 0.98)
    self:addChild(self.list)
    self.teleportButton = self:addButton("Teleport", ALifeCleanupWindow.onTeleport)
    self.mapRowButton = self:addButton("Show on map", ALifeCleanupWindow.onMapRow)
    self.overrideButton = self:addButton("Include this site's protected", ALifeCleanupWindow.onOverride)
    self:refresh()
    self:fitToScreen()
end

function ALifeCleanupWindow:fitToScreen()
    self:layout()
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local width = math.min(screenW - 20, math.max(self.width, self.minimumWidth))
    local height = math.min(screenH - 20, math.max(self.height, self.minimumHeight))
    self:setWidth(width)
    self:setHeight(height)
    self:setX(math.max(10, math.min(self.x, screenW - width - 10)))
    self:setY(math.max(10, math.min(self.y, screenH - height - 10)))
    self:layout()
end

function ALifeCleanupWindow:layout()
    if self.ticks == nil then return end
    local small, large = UIFont.Small, UIFont.Large
    local lineH = fontHeight(small)
    local top = self:titleBarHeight()
    local bottomPad = self.resizable and self:resizeWidgetHeight() or 0
    local L = {}
    self.L = L
    local y = top + PAD
    L.titleY = y
    y = y + fontHeight(large) + GAP
    L.hint, L.hintY = {}, y
    for _, line in ipairs(HINT) do
        for _, part in ipairs(ALifeCleanupWindow.wrap(small, line, self.width - 2 * PAD)) do L.hint[#L.hint + 1] = part end
    end
    y = y + #L.hint * lineH + GAP
    local colTop = y

    local leftW = math.min(self.leftNeed, self.width - 3 * PAD - 300)
    L.leftW = leftW
    local ly = colTop
    L.scopeY = ly
    ly = ly + lineH + 4
    self.ticks:setX(PAD)
    self.ticks:setY(ly)
    self.ticks:setWidth(leftW)
    ly = ly + self.ticks.height + GAP
    L.riskyY = ly
    local riskyLines = math.max(#ALifeCleanupWindow.wrap(small, RISKY_ON, leftW), #ALifeCleanupWindow.wrap(small, RISKY_OFF, leftW))
    ly = ly + riskyLines * lineH + GAP
    L.confirm1 = ALifeCleanupWindow.wrap(small, CONFIRM1, leftW)
    L.confirm1Y = ly
    ly = ly + #L.confirm1 * lineH + 2
    self.phrase:setX(PAD)
    self.phrase:setY(ly)
    self.phrase:setWidth(leftW)
    ly = ly + self.phrase.height + GAP
    L.confirm2 = ALifeCleanupWindow.wrap(small, CONFIRM2, leftW)
    L.confirm2Y = ly
    ly = ly + #L.confirm2 * lineH + 2
    self.phrase2:setX(PAD)
    self.phrase2:setY(ly)
    self.phrase2:setWidth(leftW)
    ly = ly + self.phrase2.height + GAP + 4
    ly = flow({ self.scanButton, self.cancelButton }, PAD, ly, leftW, true) + GAP
    ly = flow({ self.runButton }, PAD, ly, leftW, true) + GAP
    ly = flow({ self.finishButton, self.reopenButton }, PAD, ly, leftW, true)

    local barH = self.closeButton.height
    local barY = self.height - bottomPad - PAD - barH
    flow({ self.refreshButton, self.mapButton }, PAD, barY, leftW, true)
    self.closeButton:setX(self.width - PAD - self.closeButton.width)
    self.closeButton:setY(barY)

    local rx = PAD + leftW + 2 * PAD
    local rw = math.max(120, self.width - rx - PAD)
    L.rx, L.rw = rx, rw
    local ry = colTop
    L.status = {}
    for _, line in ipairs(self:statusLines()) do
        for _, part in ipairs(ALifeCleanupWindow.wrap(small, line, rw)) do L.status[#L.status + 1] = part end
    end
    L.statusY = ry
    ry = ry + #L.status * lineH + 4
    L.barY = ry
    ry = ry + math.max(14, lineH) + 4
    L.message = Client.message ~= nil and ALifeCleanupWindow.wrap(small, Client.message, rw) or {}
    L.messageY = ry
    ry = ry + #L.message * lineH
    L.refusedY = ry
    ry = ry + lineH + GAP
    ry = flow(self.tabButtons, rx, ry, rw, true) + 4
    L.listInfoY = ry
    ry = ry + lineH + 2
    local rowButtons = { self.teleportButton, self.mapRowButton, self.overrideButton }
    local rowH = flow(rowButtons, rx, 0, rw, false)
    local listBottom = barY - GAP - rowH - GAP
    local listH = math.max(self.list.itemheight * 3, listBottom - ry)
    self.list:setX(rx)
    self.list:setY(ry)
    self.list:setWidth(rw)
    self.list:setHeight(listH)
    flow(rowButtons, rx, ry + listH + GAP, rw, true)

    local rightNeed = (ry - colTop) + self.list.itemheight * 3 + GAP + rowH + GAP
    local contentBottom = math.max(ly, colTop + rightNeed)
    self.minimumWidth = PAD + self.leftNeed + 2 * PAD + 300 + PAD
    self.minimumHeight = contentBottom + GAP + barH + PAD + bottomPad
    self.lastW, self.lastH = self.width, self.height
end

function ALifeCleanupWindow:statusLines()
    local state = Client.state
    local mode = Client.mode()
    local label = "World: no cleanup started"
    if mode == "running" then label = "World: CLEANUP RUNNING, A-Life spawning is locked"
    elseif mode == "done" then label = "World: CLEANUP DONE, A-Life is inert in this world" end
    local job = type(state) == "table" and state.job or nil
    local counts = type(job) == "table" and job.counts or {}
    return {
        label,
        "Last job: " .. (job ~= nil and (tostring(job.kind) .. " / " .. tostring(job.stage)) or "none"),
        "Removed " .. tostring(Client.removedTotal(counts)) .. "  skipped " .. tostring(job and job.skippedTotal or 0)
            .. "  errors " .. tostring(job and job.errors or 0) .. "  pending " .. tostring(job and job.pending or 0),
        "Sites " .. tostring(counts["bases.sites"] or 0) .. " (tagged " .. tostring(counts["bases.sites_tagged"] or 0)
            .. ", old worlds " .. tostring(counts["bases.sites_legacy"] or 0) .. ")  proven " .. tostring(counts["bases.found"] or 0)
            .. "  unverified " .. tostring(counts["bases.unverified"] or 0),
        "Bare ground " .. tostring(counts["bases.area_bare"] or 0) .. "  filled "
            .. tostring((counts["bases.area_ground_filled"] or 0) + (counts["bases.ground_filled"] or 0)),
        "People " .. tostring(counts["npcs.found"] or counts["npcs.removed"] or 0) .. "  live " .. tostring(counts["npcs.live"] or 0)
            .. "  companions " .. tostring(counts["npcs.companions"] or counts["npcs.companions_kept"] or 0),
    }
end

function ALifeCleanupWindow:remember()
    if self.ticks == nil then return end
    local saved = { ticks = {} }
    for index, row in ipairs(Client.rows) do saved.ticks[row.key] = self.ticks:isSelected(index) == true end
    Client.saved = saved
end

function ALifeCleanupWindow:scopes()
    local list = {}
    for index, row in ipairs(Client.rows) do
        if self.ticks:isSelected(index) then list[#list + 1] = row.key end
    end
    return list
end

function ALifeCleanupWindow:risky()
    for index, row in ipairs(Client.rows) do
        if row.risky and self.ticks:isSelected(index) then return true end
    end
    for _ in pairs(Client.overrides) do return true end
    return false
end

function ALifeCleanupWindow:onTick()
    self:remember()
    self:refresh()
end

function ALifeCleanupWindow:onScan()
    Client.lists = {}
    Client.send("cleanupScan", { scopes = {} })
end

function ALifeCleanupWindow:onRun()
    Client.send("cleanupRun", { scopes = self:scopes(), confirm = self.phrase:getText(), confirm2 = self.phrase2:getText(),
        overrides = Client.overrides })
end

function ALifeCleanupWindow:onCancel()
    Client.send("cleanupCancel", {})
end

function ALifeCleanupWindow:onFinish()
    Client.send("cleanupFinish", { confirm = self.phrase:getText() })
end

function ALifeCleanupWindow:onReopen()
    Client.send("cleanupCancel", { reopen = true })
end

function ALifeCleanupWindow:onRefresh()
    Client.send("cleanupStatus", {})
    Client.send("cleanupList", { kind = Client.listKind })
end

function ALifeCleanupWindow:onClose()
    self:remember()
    self:setVisible(false)
    self:removeFromUIManager()
    ALifeCleanupWindow.instance = nil
end

function ALifeCleanupWindow:close()
    self:onClose()
end

function ALifeCleanupWindow:onToggleMarkers()
    Client.toggleMarkers()
    self:refresh()
end

function ALifeCleanupWindow:onTab(button)
    Client.listKind = button.internal
    Client.send("cleanupList", { kind = Client.listKind })
    self:refresh()
end

function ALifeCleanupWindow:selectedRow()
    local list = self.list
    local entry = list.items ~= nil and list.items[list.selected] or nil
    return entry ~= nil and entry.item or nil
end

function ALifeCleanupWindow:onTeleport()
    Client.teleport(self:selectedRow())
end

function ALifeCleanupWindow:onMapRow()
    Client.showOnMap(self:selectedRow())
end

function ALifeCleanupWindow:onOverride()
    local row = self:selectedRow()
    local id = type(row) == "table" and (row.site or row.id) or nil
    if id == nil then return end
    if Client.overrides[id] ~= nil then
        Client.overrides[id] = nil
    else
        Client.overrides[id] = { safehouse = true, playerBuilt = true, unverified = true }
    end
    self:refresh()
end

function ALifeCleanupWindow.rowText(kind, row)
    if type(row) ~= "table" then return tostring(row) end
    if kind == "report" then return tostring(row) end
    local place = tostring(row.x) .. ", " .. tostring(row.y) .. ", " .. tostring(row.z or 0)
    local mark = ""
    local id = row.site or row.id
    if id ~= nil and Client.overrides[id] ~= nil then mark = " [override]" end
    if kind == "pending" then
        return tostring(row.kind) .. " " .. tostring(row.id) .. "  at " .. place .. "  (" .. tostring(row.left) .. " left)" .. mark
    elseif kind == "sites" then
        return tostring(row.id) .. " " .. tostring(row.preset) .. " " .. tostring(row.state) .. "  at " .. place
            .. "  rows " .. tostring(row.rows) .. mark
    elseif kind == "companions" then
        return tostring(row.name or row.profile) .. "  group " .. tostring(row.group)
    end
    return tostring(row.what) .. "  " .. tostring(row.why) .. "  at " .. place .. (row.site ~= nil and ("  " .. tostring(row.site)) or "") .. mark
end

function ALifeCleanupWindow:refresh()
    if self.ticks == nil then return end
    local counts = Client.counts()
    local state = Client.state
    for index, row in ipairs(Client.rows) do
        local suffix = ""
        if counts[row.count] ~= nil then suffix = "  (" .. tostring(counts[row.count]) .. ")" end
        if self.ticks.options ~= nil and self.ticks.options[index] ~= nil then
            self.ticks.options[index] = row.label .. suffix
            if self.ticks.optionsIndex ~= nil then self.ticks.optionsIndex[index] = row.label .. suffix end
        end
    end
    local kind = Client.listKind
    local rows
    local data = Client.lists[kind]
    if kind == "pending" and (data == nil or data.rows == nil) and type(state) == "table" then
        rows = state.pendingRows or {}
    elseif data ~= nil then
        rows = data.rows or {}
    else
        rows = {}
    end
    self.list:clear()
    for _, row in ipairs(rows) do self.list:addItem(ALifeCleanupWindow.rowText(kind, row), row) end
    local mode = Client.mode()
    local scanning = type(state) == "table" and type(state.job) == "table" and state.job.kind == "scan" and state.job.finished ~= true
    local running = mode == "running"
    self:setOn(self.runButton, not running and not scanning)
    self:setOn(self.cancelButton, running or scanning)
    self:setOn(self.finishButton, running)
    self:setOn(self.reopenButton, mode == "done")
    self:setOn(self.scanButton, not running and not scanning)
    for _, button in ipairs(self.tabButtons) do
        button.borderColor = ALifeCleanupWindow.tone(button.internal == kind and "important" or "border")
    end
    self:layout()
end

function ALifeCleanupWindow.tone(role, alpha)
    local c = ProjectALife.UI2Theme.skin("ui")[role]
    return { r = c.r, g = c.g, b = c.b, a = alpha or 1 }
end

function ALifeCleanupWindow:tint(button, kind)
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() then
        States.button(button, kind)
        return
    end
    button.borderColor = ALifeCleanupWindow.tone(kind)
end

function ALifeCleanupWindow:setOn(button, on)
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() then
        States.enable(button, on)
        return
    end
    button:setEnable(on)
    if not on then
        local edge = ALifeCleanupWindow.tone("divider")
        button:setBorderRGBA(edge.r, edge.g, edge.b, 1)
    end
    button.textColor = ALifeCleanupWindow.tone(on and "text" or "textDisabled")
end

function ALifeCleanupWindow:prerender()
    local K = ProjectALife.UI2Theme.skin("ui")
    ISCollapsableWindow.prerender(self)
    if self.L == nil or self.width ~= self.lastW or self.height ~= self.lastH then self:layout() end
    local L = self.L
    local small = UIFont.Small
    local lineH = fontHeight(small)
    self:drawTextCentre("CLEANUP A-LIFE", self.width / 2, L.titleY, K.text.r, K.text.g, K.text.b, 1, UIFont.Large)
    for index, line in ipairs(L.hint) do
        self:drawText(line, PAD, L.hintY + (index - 1) * lineH, K.textDim.r, K.textDim.g, K.textDim.b, 1, small)
    end
    self:drawText("What to remove", PAD, L.scopeY, K.text.r, K.text.g, K.text.b, 1, small)
    local risky = self:risky()
    local riskyText = ALifeCleanupWindow.wrap(small, risky and RISKY_ON or RISKY_OFF, L.leftW)
    for index, line in ipairs(riskyText) do
        local tone = risky and K.danger or K.textMuted
        self:drawText(line, PAD, L.riskyY + (index - 1) * lineH, tone.r, tone.g, tone.b, 1, small)
    end
    for index, line in ipairs(L.confirm1) do
        self:drawText(line, PAD, L.confirm1Y + (index - 1) * lineH, K.important.r, K.important.g, K.important.b, 1, small)
    end
    for index, line in ipairs(L.confirm2) do
        local tone = risky and K.important or K.textMuted
        self:drawText(line, PAD, L.confirm2Y + (index - 1) * lineH, tone.r, tone.g, tone.b, 1, small)
    end
    self:drawRect(L.rx - PAD, L.statusY, 1, self.list.y + self.list.height - L.statusY, 0.6, K.frame.r, K.frame.g, K.frame.b)
    local state = Client.state
    local mode = Client.mode()
    local running = mode == "running"
    for index, line in ipairs(L.status) do
        local first = index == 1
        self:drawText(line, L.rx, L.statusY + (index - 1) * lineH, K.text.r, K.text.g, K.text.b, 1, small)
    end
    local job = type(state) == "table" and state.job or nil
    local counts = type(job) == "table" and job.counts or {}
    local total = Client.lastScanTotal
    local fraction = 0
    if running or mode == "done" then
        if total ~= nil and total > 0 then
            fraction = math.min(1, (Client.removedTotal(counts) + (job and job.skippedTotal or 0)) / total)
        else
            fraction = mode == "done" and 1 or 0
        end
    end
    if mode == "done" then fraction = 1 end
    local barH = math.max(14, lineH)
    self:drawRectBorder(L.rx, L.barY, L.rw, barH, K.frame.r, K.frame.g, K.frame.b, 0.4)
    self:drawRect(L.rx + 1, L.barY + 1, (L.rw - 2) * fraction, barH - 2, K.accent.r, K.accent.g, K.accent.b, 0.32)
    if running then
        self:drawTextCentre(string.format("%d%%", math.floor(fraction * 100)), L.rx + L.rw / 2, L.barY + (barH - lineH) / 2, K.text.r, K.text.g, K.text.b, 1, small)
    end
    for index, line in ipairs(L.message) do
        self:drawText(line, L.rx, L.messageY + (index - 1) * lineH, K.danger.r, K.danger.g, K.danger.b, 1, small)
    end
    local refusals = type(state) == "table" and state.refusals or nil
    local refused = 0
    for _, entry in ipairs(refusals or {}) do refused = refused + (tonumber(entry.count) or 0) end
    self:drawText("Spawns refused while locked: " .. tostring(refused), L.rx, L.refusedY, K.textMuted.r, K.textMuted.g, K.textMuted.b, 1, small)
    local phraseOk = self.phrase ~= nil and self.phrase:getText() == "REMOVE ALIFE"
    if self.runButton ~= nil and self.runButton.enable ~= false then
        self.runButton.textColor = ProjectALife.UI2Theme.rgba(phraseOk and "text" or "faint", 1)
    end
    local list = Client.lists[Client.listKind]
    local info = tostring(Client.listKind)
    if list ~= nil and tonumber(list.total) ~= nil then info = info .. ": " .. tostring(list.total) .. " rows" end
    self:drawText(info, L.rx, L.listInfoY, K.textMuted.r, K.textMuted.g, K.textMuted.b, 1, small)
end

function ALifeCleanupWindow.open(playerNum)
    if ALifeCleanupWindow.instance ~= nil then ALifeCleanupWindow.instance:onClose() end
    local window = ALifeCleanupWindow:new()
    window:initialise()
    window:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(window, "cleanup") end
    ALifeCleanupWindow.instance = window
    Client.send("cleanupStatus", {})
    Client.send("cleanupList", { kind = Client.listKind })
    return window
end

local Window = { open = ALifeCleanupWindow.open }
Window.tab = { id = "cleanup", title = "Cleanup", open = ALifeCleanupWindow.open }
ProjectALife.CleanupWindow = Window

function Window.register()
    if Window.registered == true then return true end
    Window.registered = true
    return true
end

Window.register()

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
        Events.OnServerCommand.Add(Client.receive)
    end
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
        Events.OnGameStart.Add(Window.register)
    end
end

return Window
