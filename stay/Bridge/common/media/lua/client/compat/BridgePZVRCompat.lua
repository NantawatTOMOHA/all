require "ISUI/ISUIElement"

BridgePZVRCompat = BridgePZVRCompat or {}

local M = BridgePZVRCompat

local MOD_ID = "PZVR"

local function log(text)
    if BridgeLog ~= nil and type(BridgeLog.on) == "function" and BridgeLog.on() then
        print("[BridgePZVR] " .. tostring(text))
    end
end

local function hasMod(mods, id)
    if mods == nil then return false end
    local function match(value)
        value = tostring(value)
        return value == id or value == "\\" .. id
    end
    if type(mods) == "table" then
        for _, value in ipairs(mods) do
            if match(value) then return true end
        end
        return false
    end
    local ok, yes = pcall(function() return mods:contains(id) end)
    if ok and yes then return true end
    ok, yes = pcall(function() return mods:contains("\\" .. id) end)
    if ok and yes then return true end
    local n = 0
    pcall(function() n = mods:size() end)
    for i = 0, n - 1 do
        local value = nil
        pcall(function() value = mods:get(i) end)
        if value ~= nil and match(value) then return true end
    end
    return false
end

local modCache = nil

function M.modActive()
    if modCache == true then return true end
    local on = false
    pcall(function() on = hasMod(getActivatedMods(), MOD_ID) end)
    if on then modCache = true end
    return on
end

function M.vrActive()
    if type(VrApi) ~= "table" or type(VrApi.status) ~= "function" then return false end
    if type(PZVRHandUI) ~= "table" then return false end
    local ok, status = pcall(VrApi.status)
    return ok and status == "VR_ACTIVE"
end

local function activeLines()
    if Bridge == nil then return nil end
    if type(Bridge.subtitlesOn) == "function" and Bridge.subtitlesOn()
        and type(Bridge.subtitleLines) == "table" and #Bridge.subtitleLines > 0 then
        return Bridge.subtitleLines
    end
    if type(Bridge.speechBubblesOn) == "function" and Bridge.speechBubblesOn()
        and type(Bridge.speechLines) == "table" and #Bridge.speechLines > 0 then
        return Bridge.speechLines
    end
    return nil
end

local function prune()
    if Bridge == nil then return end
    if type(Bridge.subtitlePrune) == "function" then pcall(Bridge.subtitlePrune) end
    if type(Bridge.speechOverlayPrune) == "function" then pcall(Bridge.speechOverlayPrune) end
end

BridgeSpeechVRPanel = ISUIElement:derive("BridgeSpeechVRPanel")

function BridgeSpeechVRPanel:new(x, y, w, h)
    local o = ISUIElement.new(self, x, y, w, h)
    return o
end

function BridgeSpeechVRPanel:render()
    if Bridge == nil then return end
    local lines = activeLines()
    if lines == nil then return end
    local font = Bridge.speechFont()
    local cr, cg, cb = Bridge.speechColor()
    local sr, sg, sb, sa = Bridge.speechShadow()
    local tm = getTextManager()
    local lineH = tm:getFontHeight(font) + 1
    local maxWidth = self:getWidth()
    local fadeMs = 500
    if Bridge.CFG ~= nil and Bridge.CFG.SPEECH ~= nil and Bridge.CFG.SPEECH.FADE_MS ~= nil then
        fadeMs = Bridge.CFG.SPEECH.FADE_MS
    end
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    local entries = {}
    for i = 1, #lines do
        local line = lines[i]
        local alpha = 1
        local remaining = (line.untilMs or 0) - now
        if remaining < fadeMs then
            alpha = remaining / fadeMs
            if alpha < 0 then alpha = 0 end
        end
        if alpha > 0 then
            local rows = Bridge.speechWrapRows(font, line.text, maxWidth, true)
            for r = 1, #rows do
                if rows[r] ~= "" then
                    entries[#entries + 1] = { text = rows[r], alpha = alpha }
                end
            end
        end
    end
    while #entries > 6 do
        table.remove(entries, 1)
    end
    if #entries == 0 then return end
    local cx = maxWidth / 2
    local y = 0
    for i = 1, #entries do
        local entry = entries[i]
        local a = sa * entry.alpha
        self:drawTextCentre(entry.text, cx - 1, y, sr, sg, sb, a, font)
        self:drawTextCentre(entry.text, cx + 1, y, sr, sg, sb, a, font)
        self:drawTextCentre(entry.text, cx, y - 1, sr, sg, sb, a, font)
        self:drawTextCentre(entry.text, cx, y + 1, sr, sg, sb, a, font)
        self:drawTextCentre(entry.text, cx, y, cr, cg, cb, entry.alpha, font)
        y = y + lineH
    end
end

function M.ensurePanel()
    if M.panel ~= nil then return M.panel end
    local panel = BridgeSpeechVRPanel:new(0, 0, 1, 1)
    panel:initialise()
    panel:instantiate()
    panel.anchorLeft = true
    panel.anchorTop = true
    panel:setWantMouseEvents(false)
    panel:setWantKeyEvents(true)
    panel:setCapture(false)
    panel:addToUIManager()
    panel:setVisible(false)
    M.panel = panel
    log("speech panel created")
    return panel
end

function M.tick()
    if not M.modActive() then return end
    if not M.vrActive() then
        if M.panel ~= nil then M.panel:setVisible(false) end
        return
    end
    prune()
    if Bridge == nil then return end
    local blocked = false
    if type(Bridge.subtitlesBlockedByUI) == "function" then
        local ok, value = pcall(Bridge.subtitlesBlockedByUI)
        if ok then blocked = value == true end
    end
    if blocked then
        if M.panel ~= nil then M.panel:setVisible(false) end
        return
    end
    local lines = activeLines()
    if lines == nil then
        if M.panel ~= nil then M.panel:setVisible(false) end
        return
    end
    local panel = M.ensurePanel()
    local font = Bridge.speechFont()
    local tm = getTextManager()
    local lineH = tm:getFontHeight(font) + 1
    local sw = getCore():getScreenWidth()
    local sh = getCore():getScreenHeight()
    local maxWidth = math.floor(sw * 0.55)
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    local rowsCount = 0
    for i = 1, #lines do
        local line = lines[i]
        local remaining = (line.untilMs or 0) - now
        if remaining > 0 then
            local rows = Bridge.speechWrapRows(font, line.text, maxWidth, true)
            for r = 1, #rows do
                if rows[r] ~= "" then rowsCount = rowsCount + 1 end
            end
        end
    end
    if rowsCount == 0 then
        panel:setVisible(false)
        return
    end
    if rowsCount > 6 then rowsCount = 6 end
    local w = maxWidth
    local h = rowsCount * lineH
    local x = math.floor((sw - w) / 2)
    local y = math.floor(sh * 0.82) - h
    if x < 0 then x = 0 end
    if y < 0 then y = 0 end
    if x + w > sw then w = sw - x end
    if y + h > sh then h = sh - y end
    panel:setX(x)
    panel:setY(y)
    panel:setWidth(w)
    panel:setHeight(h)
    panel:setVisible(true)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() M.panel = nil end)
end

if Events ~= nil and Events.OnTick ~= nil then
    Events.OnTick.Add(function() pcall(M.tick) end)
end
