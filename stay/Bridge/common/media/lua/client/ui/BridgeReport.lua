require "ISUI/ISPanel"
require "ISUI/ISButton"

local PAD = 10
local GAP = 2
local BTN_PAD = 6
local BLOCK_PAD = 4
local BASE_W = 520
local BASE_H = 420
local UI_SCALE = 1

local FONT_BODY, FONT_HEAD, FONT_S, FONT_M = UIFont.Small, UIFont.Medium, 0, 0

local function uiFonts()
    local S = 1
    if BridgeWindow ~= nil and type(BridgeWindow.uiScale) == "function" then
        S = BridgeWindow.uiScale()
    elseif BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        S = BridgeUIScale.effectiveFor(BASE_W, BASE_H)
    end
    UI_SCALE = S
    PAD = math.floor(10 * S + 0.5)
    GAP = math.max(1, math.floor(2 * S + 0.5))
    BTN_PAD = math.max(2, math.floor(6 * S + 0.5))
    BLOCK_PAD = math.max(1, math.floor(4 * S + 0.5))
    FONT_BODY, FONT_HEAD = UIFont.Small, UIFont.Medium
    FONT_S = getTextManager():getFontHeight(FONT_BODY)
    FONT_M = getTextManager():getFontHeight(FONT_HEAD)
    if BridgeWindow ~= nil and type(BridgeWindow.uiFonts) == "function" then
        local body, head, smallH, mediumH = BridgeWindow.uiFonts()
        FONT_BODY = body or FONT_BODY
        FONT_HEAD = head or FONT_HEAD
        FONT_S = smallH or FONT_S
        FONT_M = mediumH or FONT_M
    end
    return FONT_BODY, FONT_HEAD, FONT_S, FONT_M
end

local function tr(key, a)
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, a) end
    local text = key
    pcall(function()
        if a ~= nil then text = getText("IGUI_NotAlone_" .. key, a) else text = getText("IGUI_NotAlone_" .. key) end
    end)
    return text
end

local function wrapText(font, text, maxW)
    local tm = getTextManager()
    local function fits(s) return tm:MeasureStringX(font, s) <= maxW end
    local lines, line = {}, ""
    local function flush()
        if line ~= "" then lines[#lines + 1] = line line = "" end
    end
    for word in string.gmatch(tostring(text or ""), "%S+") do
        if line ~= "" then
            if fits(line .. " " .. word) then line = line .. " " .. word else flush() end
        end
        if line == "" then
            while not fits(word) and #word > 1 do
                local cut = #word
                while cut > 1 and not fits(string.sub(word, 1, cut)) do cut = cut - 1 end
                lines[#lines + 1] = string.sub(word, 1, cut)
                word = string.sub(word, cut + 1)
            end
            line = word
        end
    end
    flush()
    if #lines == 0 then lines[1] = tostring(text or "") end
    return lines
end

local function safeValue(fn)
    local v = nil
    pcall(function() v = fn() end)
    if v == nil then return "-" end
    return tostring(v)
end


BridgeReport = BridgeReport or {}
BridgeReport.EVENTS_FILE = "bridge/events.txt"
BridgeReport.EVENTS_MAX = 200
BridgeReport.CONSOLE_PATH = "%UserProfile%\\Zomboid\\console.txt"
BridgeReport.BUG_PAGE = "https://steamcommunity.com/workshop/filedetails/discussion/3800989007/500617547938336972/"


function BridgeReport.stepLines(width)
    uiFonts()
    local out = {}
    local raw = {
        tr("ReportStep1a") .. " (" .. BridgeReport.CONSOLE_PATH .. ") " .. tr("ReportStep1b"),
        tr("ReportStep2"),
    }
    for _, s in ipairs(raw) do
        for _, l in ipairs(wrapText(FONT_BODY, s, width - PAD * 2)) do out[#out + 1] = l end
    end
    return out
end


function BridgeReport.logNoteLines(width)
    uiFonts()
    local out = {}
    for _, l in ipairs(wrapText(FONT_BODY, tr("ReportLogNote"), width - PAD * 2)) do out[#out + 1] = l end
    return out
end


function BridgeReport.isoNow()
    local base, zone = "-", ""
    pcall(function()
        base = os.date("%Y-%m-%dT%H:%M:%S")
        zone = os.date("%z") or ""
        if #zone == 5 then zone = string.sub(zone, 1, 3) .. ":" .. string.sub(zone, 4, 5) end
    end)
    return base .. zone
end


function BridgeReport.ingameNow()
    local s = "-"
    pcall(function()
        local gt = getGameTime()
        s = string.format("Y%d M%d D%d %02d:%02d", gt:getYear(), gt:getMonth() + 1, gt:getDay(), gt:getHour(), gt:getMinutes())
    end)
    return s
end


function BridgeReport.sessionId()
    if BridgeReport._session == nil then
        local id = nil
        pcall(function()
            if type(os) == "table" and type(os.date) == "function" then id = os.date("%y%m%d%H%M%S") end
        end)
        BridgeReport._session = id or "session"
    end
    return BridgeReport._session
end


function BridgeReport.gameMode()
    local mp, client, server = false, false, false
    pcall(function() mp = isMultiplayer() end)
    pcall(function() client = isClient() end)
    pcall(function() server = isServer() end)
    if not mp then return "SINGLEPLAYER" end
    if server then return "MULTIPLAYER (server)" end
    if client then return "MULTIPLAYER (client)" end
    return "MULTIPLAYER"
end


function BridgeReport.modVersion(id)
    local v = "?"
    pcall(function()
        local info = getModInfoByID(id)
        if info ~= nil then v = tostring(info:getModVersion()) end
    end)
    return v
end


function BridgeReport.sandboxPreset()
    local name = "-"
    pcall(function()
        local so = getSandboxOptions()
        if so ~= nil and type(so.getPresetName) == "function" then
            local n = so:getPresetName()
            if n ~= nil and tostring(n) ~= "" then name = tostring(n) end
        end
    end)
    return name
end


function BridgeReport.playerCell()
    local s = "-"
    pcall(function()
        local p = getPlayer()
        if p ~= nil then
            local sq = p:getSquare()
            if sq ~= nil then s = string.format("%d,%d,%d", sq:getX(), sq:getY(), sq:getZ()) end
        end
    end)
    return s
end


function BridgeReport.modList()
    local ids = {}
    pcall(function()
        local mods = getActivatedMods()
        for i = 0, mods:size() - 1 do
            ids[#ids + 1] = tostring(mods:get(i))
        end
    end)
    return ids
end


function BridgeReport.modIdLabel(id)
    id = tostring(id or "")
    if string.sub(id, 1, 1) == "\\" then id = string.sub(id, 2) end
    return id
end


function BridgeReport.modInfo(id)
    local name, ver, author, status = id, "?", "?", "?"
    pcall(function()
        local info = getModInfoByID(id)
        if info ~= nil then
            name = tostring(info:getName())
            ver = tostring(info:getModVersion())
            author = tostring(info:getAuthor())
            status = info:isAvailable() and "ok" or "unavailable"
        else
            status = "not found"
        end
    end)
    return name, ver, author, status
end


function BridgeReport.recentEvents(maxLines)
    local out = {}
    pcall(function()
        local reader = getModStorage():reader(BridgeReport.EVENTS_FILE)
        if reader == nil then return end
        local all = {}
        while true do
            local l = reader:readLine()
            if l == nil then break end
            all[#all + 1] = l
            if #all > 5000 then table.remove(all, 1) end
        end
        reader:close()
        local start = math.max(1, #all - (maxLines or BridgeReport.EVENTS_MAX) + 1)
        for i = start, #all do
            local tick, kind, hex = string.match(all[i], "^(%d+)%s+(%S+)%s+(%S+)$")
            if tick ~= nil then
                local text = nil
                pcall(function() text = BridgeChat.fromHex(hex) end)
                out[#out + 1] = string.format("%s  %s  %s", tick, kind, tostring(text or hex))
            else
                out[#out + 1] = all[i]
            end
        end
    end)
    return out
end


function BridgeReport.generate()
    local out = {}
    local function line(s) out[#out + 1] = tostring(s) end
    local function section(name) line(""); line("[" .. name .. "]") end
    local function put(k, v) line(tostring(k) .. " = " .. tostring(v)) end
    local function colorText(c)
        if type(c) ~= "table" then return "-" end
        return string.format("%.3f,%.3f,%.3f", tonumber(c.r) or 0, tonumber(c.g) or 0, tonumber(c.b) or 0)
    end
    local function listText(t)
        if type(t) ~= "table" or #t == 0 then return "-" end
        local out = {}
        for i = 1, #t do out[i] = tostring(t[i]) end
        return table.concat(out, ",")
    end

    line("=== Stay With Me - Bug Report ===")
    line("report_format = 1")
    line("generated = " .. BridgeReport.isoNow())
    line("session = " .. BridgeReport.sessionId())

    line("")
    line("[HOW TO SUBMIT]")
    line(tr("ReportStep1a") .. " (" .. BridgeReport.CONSOLE_PATH .. ") " .. tr("ReportStep1b"))
    line(tr("ReportStep2"))

    section("ENVIRONMENT")
    put("mod", "Stay With Me")
    put("mod_id", "Bridge")
    put("mod_version", BridgeReport.modVersion("Bridge"))
    put("game_version", safeValue(function() return getCore():getVersion() end))
    put("game_bullet", safeValue(function() return getCore():getBulletVersion() end))
    put("mode", BridgeReport.gameMode())
    put("language", safeValue(function() return Translator.getLanguage():name() end))

    section("SAVE")
    put("save", safeValue(function() return getWorld():getWorld() end))
    put("sandbox_preset", BridgeReport.sandboxPreset())
    put("world_age_days", safeValue(function() return string.format("%.1f", getGameTime():getWorldAgeHours() / 24) end))
    put("ingame_datetime", BridgeReport.ingameNow())
    put("cell", BridgeReport.playerCell())

    local ids = BridgeReport.modList()
    line("")
    line("[MODS] (N=" .. #ids .. ")")
    line("# name | version | author | status")
    if #ids == 0 then
        line("(none)")
    else
        for i, id in ipairs(ids) do
            local name, ver, author, status = BridgeReport.modInfo(id)
            if status == "not found" then
                line(string.format("%d. %s [not found]", i, BridgeReport.modIdLabel(id)))
            else
                line(string.format("%d. %s | %s | %s | %s", i, name, ver, author, status))
            end
        end
    end

    section("MOD_SETTINGS")
    local store = Bridge ~= nil and Bridge.store or nil
    local function opt(key)
        local v = nil
        pcall(function() v = BridgeData.optionOf(store, key) end)
        if v == nil then return "-" end
        return tostring(v)
    end
    put("combat", safeValue(function() return BridgeData.combatOf(store) end))
    put("follow", tostring(Bridge ~= nil and Bridge.follow or false))
    put("mode", tostring(Bridge ~= nil and Bridge.mode or "-"))
    put("mp", tostring(Bridge ~= nil and Bridge.mp or false))
    put("equip_scale", safeValue(function() return BridgeData.equipScale(store) end))
    for _, key in ipairs({ "autoHeal", "redKit", "gifts", "romance", "mood", "xpPopups", "relPopups", "fatigueBar" }) do
        put(key, opt(key))
    end

    section("APPEARANCE")
    local appearanceOk = false
    pcall(function()
        if type(store) ~= "table" then return end
        local app = BridgeData.appearanceOf(store) or {}
        local gender = BridgeData.genderOf(store)
        put("name", BridgeData.nameOf(store))
        put("gender", gender)
        put("skin", BridgeData.skinOf(store))
        put("hair", BridgeData.hairOf(store))
        put("hair_color", colorText(BridgeData.hairColorOf(store)))
        put("face", BridgeData.cleanFace(app.face, gender) or "-")
        put("details", listText(BridgeData.cleanDetails(app.details, gender) or {}))
        put("muscle", BridgeData.muscleOf(store))
        put("makeup", listText(BridgeData.cleanMakeup(app.makeup) or {}))
        local beard = BridgeData.cleanBeard(app.beard)
        put("beard", (beard ~= nil and beard ~= "") and beard or "-")
        put("beard_color", colorText(BridgeData.beardColorOf(store)))
        put("voice", BridgeData.voiceText(store))
        local species = "Hooman"
        if Bridge ~= nil and Bridge.body ~= nil and BridgeAppearance ~= nil
            and type(BridgeAppearance.furSpeciesOf) == "function" then
            species = BridgeAppearance.furSpeciesOf(Bridge.body)
        end
        put("species", tostring(species or "Hooman"))
        appearanceOk = true
    end)
    if not appearanceOk then line("(unavailable)") end

    local sizeOk = false
    pcall(function()
        if BridgeSizeMatterCompat == nil then
            put("size_available", false)
            sizeOk = true
            return
        end
        local available = false
        if type(BridgeSizeMatterCompat.available) == "function" then
            available = BridgeSizeMatterCompat.available() == true
        end
        put("size_available", available)
        local active = false
        if type(BridgeSizeMatterCompat.active) == "function" then
            active = BridgeSizeMatterCompat.active() == true
        end
        put("size_active", active)
        local profile = nil
        if type(BridgeSizeMatterCompat.profileOf) == "function" then
            profile = BridgeSizeMatterCompat.profileOf(store)
        end
        if profile == nil then
            put("size_profile", "(none)")
        else
            put("size_profile", "present")
            put("size_height", profile.height)
            put("size_shape", profile.shape)
            put("size_muscle", profile.muscle)
            put("size_details", profile.details)
            put("size_body_model", profile.bodyModel)
        end
        if Bridge ~= nil and Bridge.body ~= nil then
            local md = nil
            pcall(function() md = Bridge.body:getModData() end)
            if type(md) == "table" then
                put("body_size_height", md.ZomboidTest1_HeightCm_v1 or "-")
                put("body_size_shape", md.VSM_BodyShape or "-")
                put("body_size_muscle", md.VSM_Muscular or "-")
                put("body_size_details", md.VSM_Details or "-")
                put("body_size_model", md.VSM_BodyModel or "-")
                put("body_size_managed", md.VSM_CompanionManaged == true)
            end
        end
        sizeOk = true
    end)
    if not sizeOk then line("(size matters unavailable)") end

    section("SANDBOX")
    local SANDBOX_KEYS = {
        "Zombies", "Distribution", "ZombieRespawn", "ZombieMigrate",
        "ZombieLore.Speed", "ZombieLore.Strength", "ZombieLore.Toughness",
        "ZombieLore.Transmission", "ZombieLore.Mortality", "ZombieLore.Reanimate",
        "ZombieLore.Cognition", "ZombieLore.Memory", "ZombieLore.Sight",
        "ZombieLore.Hearing", "ZombieLore.ZombiesDragDown", "ZombieLore.ZombiesFenceLunge",
        "ZombieLore.DisableFakeDead", "ZombieConfig.PopulationMultiplier",
    }
    for _, key in ipairs(SANDBOX_KEYS) do
        local v = "-"
        pcall(function()
            local option = getSandboxOptions():getOptionByName(key)
            if option ~= nil then v = option:getValue() end
        end)
        put(key, v)
    end

    section("STATE")
    local stateLines = {}
    if Bridge ~= nil and type(Bridge.diagLines) == "function" then
        local ok, lines = pcall(Bridge.diagLines)
        if ok and type(lines) == "table" then stateLines = lines end
    end
    if #stateLines == 0 then
        line("(none)")
    else
        for _, l in ipairs(stateLines) do line(l) end
    end

    section("RECENT_EVENTS")
    line("# last " .. tostring(BridgeReport.EVENTS_MAX) .. " bridge/events.txt lines (hex-decoded)")
    local events = BridgeReport.recentEvents(BridgeReport.EVENTS_MAX)
    if #events == 0 then
        line("(none)")
    else
        for _, l in ipairs(events) do line(l) end
    end

    section("USER_NOTES")
    line("(none)")

    section("RECENT_ERRORS")
    local buf = Bridge ~= nil and Bridge.errBuf or {}
    local cfg = Bridge ~= nil and Bridge.CFG or nil
    local raw = cfg ~= nil and cfg.ERR_RAW or "auto"
    if raw == "summary" then
        line("# tick  ingame  source  count  first_tick..last_tick  message")
        if #buf == 0 then
            line("(none)")
        else
            for _, e in ipairs(buf) do
                line(string.format("%d  %s  %s  x%d  %d..%d  %s",
                    tonumber(e.last_tick) or 0, tostring(e.ingame or "-"), tostring(e.source or "?"),
                    tonumber(e.count) or 1, tonumber(e.first_tick) or 0, tonumber(e.last_tick) or 0, tostring(e.msg)))
            end
        end
    elseif #buf == 0 then
        line("(none)")
    else
        local cap = (cfg ~= nil and tonumber(cfg.ERR_REPORT_BYTES)) or 24576
        local used = 0
        local omitted = 0
        local blocks = {}
        for i = #buf, 1, -1 do
            local e = buf[i]
            local text = tostring(e.text or e.msg or "")
            local bytes = #text
            local head = string.format("--- %s lua x%d %d..%d %s %d ---",
                tostring(e.source or "?"), tonumber(e.count) or 1,
                tonumber(e.first_tick) or 0, tonumber(e.last_tick) or 0,
                tostring(e.ingame or "-"), bytes)
            local block = head .. "\n" .. text
            if used + #block > cap then
                omitted = i
                break
            end
            used = used + #block
            blocks[#blocks + 1] = block
        end
        line("# id  tick  ingame  source  count  first..last  bytes")
        if #blocks == 0 then
            line("(none)")
        else
            for i = #blocks, 1, -1 do
                line(blocks[i])
            end
        end
        if omitted > 0 then
            line(string.format("# %d older entries omitted (byte cap)", omitted))
        end
    end

    section("ATTACH")
    line("console.txt = %UserProfile%\\Zomboid\\console.txt")

    local text = table.concat(out, "\r\n") .. "\r\n"
    local stamp = "report"
    pcall(function()
        if type(os) == "table" and type(os.date) == "function" then stamp = os.date("%Y-%m-%d_%H-%M-%S") end
    end)
    local path = "bridge/bugreport_" .. stamp .. ".txt"
    local wrote, copied = false, false
    pcall(function()
        local writer = getModStorage():writer(path)
        writer:write(text)
        writer:close()
        wrote = true
    end)
    pcall(function()
        if Clipboard ~= nil and type(Clipboard.setClipboard) == "function" then
            Clipboard.setClipboard(text)
            copied = true
        end
    end)
    return text, path, wrote, copied
end


BridgeReportTab = ISPanel:derive("BridgeReportTab")

function BridgeReportTab.heightFor(width)
    uiFonts()
    local fontS = FONT_S
    local stepH = #BridgeReport.stepLines(width) * (fontS + GAP) + BLOCK_PAD
    local noteH = #BridgeReport.logNoteLines(width) * (fontS + GAP) + BLOCK_PAD
    local btnH = fontS + BTN_PAD
    local _, hintH = BridgeWindow.hintLines(width, "ReportHint", Bridge.companionName())
    return PAD + hintH + stepH + PAD + btnH + PAD / 2 + btnH + PAD / 2 + btnH + PAD / 2 + noteH + PAD + 4 * (fontS + GAP) + PAD
end

function BridgeReportTab:createChildren()
    ISPanel.createChildren(self)
    uiFonts()
    local fontS = FONT_S
    local btnH = fontS + BTN_PAD
    self.hintLines, self.hintH = BridgeWindow.hintLines(self.width, "ReportHint", Bridge.companionName())
    self.stepLines = BridgeReport.stepLines(self.width)
    local stepH = #self.stepLines * (fontS + GAP) + BLOCK_PAD
    local btnY = PAD + self.hintH + stepH + PAD
    self.btn = ISButton:new(PAD, btnY, self.width - PAD * 2, btnH, tr("ReportButton"), self, BridgeReportTab.onGenerate)
    self.btn:initialise()
    self.btn:instantiate()
    self.btn:setFont(FONT_BODY)
    self.btn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.btn)
    local pageY = btnY + btnH + PAD / 2
    self.pageBtn = ISButton:new(PAD, pageY, self.width - PAD * 2, btnH, tr("ReportOpenPage"), self, BridgeReportTab.onOpenPage)
    self.pageBtn:initialise()
    self.pageBtn:instantiate()
    self.pageBtn:setFont(FONT_BODY)
    self.pageBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.pageBtn)
    local logY = pageY + btnH + PAD / 2
    self.logBtn = ISButton:new(PAD, logY, self.width - PAD * 2, btnH, BridgeReportTab.logLabel(), self, BridgeReportTab.onToggleLog)
    self.logBtn:initialise()
    self.logBtn:instantiate()
    self.logBtn:setFont(FONT_BODY)
    self.logBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.logBtn)
    self.noteLines = BridgeReport.logNoteLines(self.width)
    self.noteY = logY + btnH + PAD / 2
    self.status = ""
    self.statusY = self.noteY + #self.noteLines * (fontS + GAP) + PAD
end

function BridgeReportTab.logLabel()
    local on = Bridge ~= nil and Bridge.verbose == true
    return tr(on and "ReportLogOn" or "ReportLogOff")
end

function BridgeReportTab:onToggleLog()
    if Bridge == nil or type(Bridge.toggleVerbose) ~= "function" then return end
    Bridge.toggleVerbose()
    if self.logBtn ~= nil then self.logBtn:setTitle(BridgeReportTab.logLabel()) end
end

function BridgeReportTab:onOpenPage()
    local url = BridgeReport ~= nil and BridgeReport.BUG_PAGE or nil
    if url == nil then return end
    pcall(function()
        if type(isSteamOverlayEnabled) == "function" and isSteamOverlayEnabled()
            and type(activateSteamOverlayToWebPage) == "function" then
            activateSteamOverlayToWebPage(url)
        elseif type(openUrl) == "function" then
            openUrl(url)
        end
    end)
end

function BridgeReportTab:onGenerate()
    if BridgeReport == nil or type(BridgeReport.generate) ~= "function" then
        self.status = "Report generator unavailable."
        return
    end
    local ok, text, path, wrote, copied = pcall(BridgeReport.generate)
    if not ok then
        self.status = "error: " .. tostring(text)
        return
    end
    if wrote == false then
        self.status = "Could not write " .. tostring(path)
    elseif copied then
        self.status = tr("ReportDone", "Zomboid\\Lua\\" .. tostring(path))
    else
        self.status = "Zomboid\\Lua\\" .. tostring(path) .. " (clipboard unavailable)"
    end
end

function BridgeReportTab:prerender()
    ISPanel.prerender(self)
end

function BridgeReportTab:render()
    if Bridge == nil or Bridge.store == nil then return end
    uiFonts()
    local fontS = FONT_S
    local y = PAD
    for _, line in ipairs(self.hintLines or {}) do
        self:drawText(line, PAD, y, 0.75, 0.75, 0.75, 1, FONT_BODY)
        y = y + fontS + GAP
    end
    y = PAD + (self.hintH or 0)
    for _, line in ipairs(self.stepLines or {}) do
        self:drawText(line, PAD, y, 0.85, 0.85, 0.85, 1, FONT_BODY)
        y = y + fontS + GAP
    end
    y = self.noteY or y
    for _, line in ipairs(self.noteLines or {}) do
        self:drawText(line, PAD, y, 0.8, 0.8, 0.8, 1, FONT_BODY)
        y = y + fontS + GAP
    end
    y = self.statusY or (y + PAD)
    local status = self.status or ""
    if status ~= "" then
        for _, line in ipairs(wrapText(FONT_BODY, status, self.width - PAD * 2)) do
            self:drawText(line, PAD, y, 0.75, 0.95, 0.75, 1, FONT_BODY)
            y = y + fontS + GAP
        end
    end
end

function BridgeReportTab:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end
