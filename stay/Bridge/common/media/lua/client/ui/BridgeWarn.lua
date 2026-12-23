require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISRichTextPanel"

BridgeWarn = BridgeWarn or {}

BridgeWarn.VERSION = 1
BridgeWarn.SEAT_VERSION = 1
BridgeWarn.WARN_RATIO = 0.83
BridgeWarn.shown = { zombie = false, inventory = false, compat = false, seat = false }
BridgeWarn.queue = {}
BridgeWarn.active = nil
BridgeWarn.wrapped = false

BridgeWarn.PAD = 14
BridgeWarn.HEADER_H = 38
BridgeWarn.FOOTER_H = 42
BridgeWarn.MAX_W = 560
BridgeWarn.MAX_H = 440
BridgeWarn.scale = 1

local C_WINDOW = { r = 0.10, g = 0.13, b = 0.17 }
local C_HEADER = { r = 0.16, g = 0.20, b = 0.25 }
local C_BORDER = { r = 0.25, g = 0.30, b = 0.36 }
local C_TITLE  = { r = 1.000, g = 1.000, b = 1.000 }
local C_BODY   = { r = 0.75, g = 0.75, b = 0.75 }
local C_FRAME  = { r = 0.30, g = 0.35, b = 0.40 }
local C_ACCENT = { r = 0.95, g = 0.75, b = 0.35 }

local COMPATS = {
    { id = "ALifeStayWithMeCompat", name = "A-Life x Stay With Me Compat" },
    { id = "RinALifeGuard", name = "Stay With Me - A-Life Compatibility Patch" },
}

local SEAT_PUPPET_MOD = { id = "StayWithMeSeatedCompanion", name = "Stay With Me in my Car" }

local function tr(key, ...)
    local args = { ... }
    local text = nil
    pcall(function() text = getText("IGUI_NotAlone_" .. key, unpack(args)) end)
    if type(text) ~= "string" then return "" end
    return text
end

local function modActive(id)
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        on = mods ~= nil and (mods:contains(id) or mods:contains("\\" .. id))
    end)
    return on == true
end

local function zombiesDisabled()
    local off = false
    pcall(function()
        local v = nil
        if type(getSandboxOptions) == "function" then
            local opt = getSandboxOptions():getOptionByName("Zombies")
            if opt ~= nil then v = opt:getValue() end
        end
        if v == nil and SandboxVars ~= nil then v = SandboxVars.Zombies end
        if v ~= nil then off = (tonumber(v) or 0) >= 6 end
    end)
    return off
end

local function round(v)
    if type(v) ~= "number" or v ~= v then return 0 end
    return math.floor(v + 0.5)
end

local function uiFonts(S)
    local body, head, bodyH, headH = UIFont.Small, UIFont.Medium, 0, 0
    if BridgeWindow ~= nil and type(BridgeWindow.uiFonts) == "function" then
        body, head, bodyH, headH = BridgeWindow.uiFonts()
    elseif BridgeUIScale ~= nil and type(BridgeUIScale.fontsFor) == "function" then
        body, head, bodyH, headH = BridgeUIScale.fontsFor(S)
    end
    if type(bodyH) ~= "number" or bodyH <= 0 then bodyH = getTextManager():getFontHeight(body) end
    if type(headH) ~= "number" or headH <= 0 then headH = getTextManager():getFontHeight(head) end
    return body, head, bodyH, headH
end

local function esc(text)
    text = tostring(text or "")
    text = string.gsub(text, "<", "&lt;")
    text = string.gsub(text, ">", "&gt;")
    return text
end

local function measureBody(text, width, font)
    local tm = getTextManager()
    local lineH = tm:getFontHeight(font)
    local w = tm:MeasureStringX(font, tostring(text or ""))
    local lines = math.max(1, math.ceil((w + 1) / math.max(1, width)))
    return lines * lineH + 4
end

local function isClientMode()
    local v = false
    pcall(function() v = isClient() == true end)
    return v
end

function BridgeWarn.sizeFor(bodyText, subtitle, S)
    S = S or 1
    local bodyFont, headFont, bodyH, headH = uiFonts(S)
    local PAD = round(BridgeWarn.PAD * S)
    local HEADER_H = round(BridgeWarn.HEADER_H * S)
    local FOOTER_H = round(BridgeWarn.FOOTER_H * S)
    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    local W = math.min(round(BridgeWarn.MAX_W * S), sw - round(60 * S))
    local innerW = W - PAD * 2
    local subH = (type(subtitle) == "string" and subtitle ~= "" and headH or 0)
    local ruleGap = (subH > 0 and round(8 * S) or 0)
    local contentH = measureBody(bodyText, innerW, bodyFont)
    local minBody = round(60 * S)
    local maxBody = round(240 * S)
    if contentH < minBody then contentH = minBody end
    if contentH > maxBody then contentH = maxBody end
    local H = HEADER_H + PAD + subH + ruleGap + contentH + FOOTER_H + PAD
    local maxH = sh - round(80 * S)
    if H > maxH then H = maxH end
    if H < round(160 * S) then H = round(160 * S) end
    return W, H
end

BridgeWarnWindow = ISPanel:derive("BridgeWarnWindow")

function BridgeWarnWindow:computeLayout()
    local S = self.scale or 1
    local bodyFont, headFont, bodyH, headH = uiFonts(S)
    local PAD = round(BridgeWarn.PAD * S)
    local HEADER_H = round(BridgeWarn.HEADER_H * S)
    local FOOTER_H = round(BridgeWarn.FOOTER_H * S)
    local subH = (type(self.subtitle) == "string" and self.subtitle ~= "" and headH or 0)
    local ruleGap = (subH > 0 and round(8 * S) or 0)
    self.headerH = HEADER_H
    self.bodyY = HEADER_H + PAD + subH + ruleGap
    self.bodyH = self.height - self.bodyY - FOOTER_H - PAD
    if self.bodyH < round(40 * S) then self.bodyH = round(40 * S) end
end

function BridgeWarnWindow:createChildren()
    ISPanel.createChildren(self)
    local S = self.scale or 1
    local bodyFont, headFont, bodyH, headH = uiFonts(S)
    local PAD = round(BridgeWarn.PAD * S)
    local FOOTER_H = round(BridgeWarn.FOOTER_H * S)
    local BTN_H = bodyH + round(6 * S)

    self.body = ISRichTextPanel:new(PAD, self.bodyY, self.width - PAD * 2, self.bodyH)
    self.body:initialise()
    self.body.autosetheight = false
    self.body.clip = true
    self.body.background = false
    self.body.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.body.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.body.defaultFont = bodyFont
    self.body:setMargins(0, 0, 0, 0)
    self:addChild(self.body)
    self.body:addScrollBars()
    self.body.text = esc(self.bodyText or "")
    self.body:paginate()

    local okText = getText("UI_Ok")
    local btnW = getTextManager():MeasureStringX(bodyFont, okText) + PAD * 2
    local btnY = self.height - FOOTER_H + (FOOTER_H - BTN_H) / 2
    self.okBtn = ISButton:new(self.width - PAD - btnW, btnY, btnW, BTN_H, okText, self, BridgeWarnWindow.onOk)
    self.okBtn:initialise()
    self.okBtn:instantiate()
    self.okBtn:setFont(bodyFont)
    self.okBtn.backgroundColor = { r = C_HEADER.r, g = C_HEADER.g, b = C_HEADER.b, a = 0.85 }
    self.okBtn.borderColor = { r = C_BORDER.r, g = C_BORDER.g, b = C_BORDER.b, a = 0.9 }
    self.okBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    self:addChild(self.okBtn)
end

function BridgeWarnWindow:applyScaleRevision()
    if BridgeWindow ~= nil and type(BridgeWindow.refreshFonts) == "function" then
        BridgeWindow.refreshFonts()
    end
    local S = 1
    if BridgeWindow ~= nil and type(BridgeWindow.uiScale) == "function" then
        S = BridgeWindow.uiScale()
    elseif BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        S = BridgeUIScale.effectiveFor(BridgeWarn.MAX_W, BridgeWarn.MAX_H)
    end
    self.scale = S
    BridgeWarn.scale = S
    local W, H = BridgeWarn.sizeFor(self.bodyText, self.subtitle, S)
    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    self:setWidth(W)
    self:setHeight(H)
    local x = self:getX()
    local y = self:getY()
    if x + W > sw then x = math.max(0, sw - W) end
    if y + H > sh then y = math.max(0, sh - H) end
    self:setX(x)
    self:setY(y)
    if self.body ~= nil then self:removeChild(self.body); self.body = nil end
    if self.okBtn ~= nil then self:removeChild(self.okBtn); self.okBtn = nil end
    self:computeLayout()
    self:createChildren()
    self.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
end

function BridgeWarnWindow:prerender()
    local rev = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    if self.uiRevision ~= rev then
        self:applyScaleRevision()
    end
    ISPanel.prerender(self)
    local S = self.scale or 1
    local bodyFont, headFont, bodyH, headH = uiFonts(S)
    local PAD = round(BridgeWarn.PAD * S)
    local HEADER_H = round(BridgeWarn.HEADER_H * S)
    local FOOTER_H = round(BridgeWarn.FOOTER_H * S)

    self:drawRect(0, 0, self.width, HEADER_H, 1, C_HEADER.r, C_HEADER.g, C_HEADER.b)
    self:drawRect(0, 0, round(3 * S), HEADER_H, 1, C_ACCENT.r, C_ACCENT.g, C_ACCENT.b)
    self:drawRect(0, HEADER_H - 1, self.width, 1, 1, C_BORDER.r, C_BORDER.g, C_BORDER.b)
    self:drawText("STAY WITH ME", PAD, (HEADER_H - headH) / 2, C_TITLE.r, C_TITLE.g, C_TITLE.b, 1, headFont)
    self:drawTextRight("!", self.width - PAD, (HEADER_H - headH) / 2, C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 1, headFont)

    if type(self.subtitle) == "string" and self.subtitle ~= "" then
        local subY = HEADER_H + PAD
        self:drawText(self.subtitle, PAD, subY, C_TITLE.r, C_TITLE.g, C_TITLE.b, 1, headFont)
        local ruleY = subY + headH + round(4 * S)
        self:drawRect(PAD, ruleY, self.width - PAD * 2, 1, 1, C_FRAME.r, C_FRAME.g, C_FRAME.b)
    end

    self:drawRect(0, self.height - FOOTER_H, self.width, 1, 1, C_BORDER.r, C_BORDER.g, C_BORDER.b)
end

function BridgeWarnWindow:isKeyConsumed(key)
    return key == Keyboard.KEY_ESCAPE
end

function BridgeWarnWindow:onKeyRelease(key)
    if self:isVisible() and key == Keyboard.KEY_ESCAPE then self:close() end
end

function BridgeWarnWindow:onOk()
    self:close()
end

function BridgeWarnWindow:close()
    self:setVisible(false)
    self:removeFromUIManager()
    local wasActive = BridgeWarn.active == self
    if wasActive then BridgeWarn.active = nil end
    pcall(function()
        local c = UIManager.getSpeedControls()
        if c ~= nil then c:SetCurrentGameSpeed(1) end
    end)
    if not isClientMode() then
        pcall(function() UIManager.setShowPausedMessage(true) end)
    end
    pcall(function()
        if self.player ~= nil and JoypadState ~= nil and JoypadState.players ~= nil
            and JoypadState.players[self.player + 1] ~= nil then
            setJoypadFocus(self.player, self.prevFocus)
        end
    end)
    if wasActive and type(BridgeWarn.onClosed) == "function" then BridgeWarn.onClosed() end
end

function BridgeWarnWindow:new(x, y, width, height, bodyText, subtitle)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.background = true
    o.backgroundColor = { r = C_WINDOW.r, g = C_WINDOW.g, b = C_WINDOW.b, a = 0.98 }
    o.borderColor = { r = C_BORDER.r, g = C_BORDER.g, b = C_BORDER.b, a = 1 }
    o.moveWithMouse = true
    o.bodyText = bodyText or ""
    o.subtitle = subtitle or ""
    o.player = 0
    o.prevFocus = nil
    o.scale = BridgeWarn.scale or 1
    o.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    o:setWantKeyEvents(true)
    o:computeLayout()
    return o
end

function BridgeWarn.pump()
    if BridgeWarn.active ~= nil then return end
    local entry = table.remove(BridgeWarn.queue, 1)
    if entry == nil then return end
    local text = entry.text
    local subtitle = entry.subtitle
    if type(text) ~= "string" or text == "" then BridgeWarn.pump() return end
    if type(subtitle) ~= "string" or subtitle == "" then subtitle = tr("WarnTitleGeneric") end
    local shown = false
    pcall(function()
        local S = 1
        if BridgeWindow ~= nil and type(BridgeWindow.uiScale) == "function" then
            S = BridgeWindow.uiScale()
        elseif BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
            S = BridgeUIScale.effectiveFor(BridgeWarn.MAX_W, BridgeWarn.MAX_H)
        end
        BridgeWarn.scale = S
        local sw, sh = 800, 600
        pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
        local W, H = BridgeWarn.sizeFor(text, subtitle, S)
        local x = math.floor((sw - W) / 2)
        local y = math.floor((sh - H) / 2)
        local w = BridgeWarnWindow:new(x, y, W, H, text, subtitle)
        pcall(function() w.prevFocus = getJoypadFocus(0) end)
        w:initialise()
        w:addToUIManager()
        w:setVisible(true)
        if w.setAlwaysOnTop ~= nil then w:setAlwaysOnTop(true) end
        if w.setCapture ~= nil then w:setCapture(true) end
        local sc = UIManager.getSpeedControls()
        if sc ~= nil then sc:SetCurrentGameSpeed(0) end
        BridgeWarn.active = w
        shown = true
    end)
    if shown then return end
    BridgeWarn.active = nil
    pcall(function()
        if BridgeChat ~= nil and type(BridgeChat.addLine) == "function" then
            BridgeChat.addLine("Stay With Me", text, 0.95, 0.75, 0.35)
        end
    end)
    BridgeWarn.pump()
end

function BridgeWarn.show(text, subtitle)
    if type(text) ~= "string" or text == "" then return end
    if type(subtitle) ~= "string" or subtitle == "" then subtitle = tr("WarnTitleGeneric") end
    BridgeWarn.queue[#BridgeWarn.queue + 1] = { text = text, subtitle = subtitle }
    BridgeWarn.pump()
end

function BridgeWarn.onClosed()
    BridgeWarn.active = nil
    BridgeWarn.pump()
end

function BridgeWarn.shouldWarnZombie()
    if BridgeWarn.shown.zombie then return false end
    if Bridge == nil or Bridge.store == nil then return false end
    if Bridge.mp then return false end
    if Bridge.store.zombieWarned then return false end
    if not zombiesDisabled() then return false end
    local wants = false
    pcall(function() wants = BridgeData ~= nil and BridgeData.wants(Bridge.store) end)
    if not wants then return false end
    local alive = false
    pcall(function() alive = Bridge.alive() end)
    if alive then return false end
    return true
end

function BridgeWarn.showZombie()
    if BridgeWarn.shown.zombie then return end
    BridgeWarn.shown.zombie = true
    pcall(function() if Bridge.store ~= nil then Bridge.store.zombieWarned = true end end)
    local name = "Rin"
    pcall(function() if BridgeData ~= nil then name = BridgeData.nameOf(Bridge.store) end end)
    BridgeWarn.show(tr("ZombieOffWarn", tostring(name)), tr("WarnTitleZombie"))
    if BridgeLog ~= nil and BridgeLog.on() then
        print("[Bridge] warning shown: zombies disabled, companion cannot spawn")
    end
end

function BridgeWarn.checkInventory(used, cap, truncated)
    if BridgeWarn.shown.inventory then return end
    used = tonumber(used)
    cap = tonumber(cap)
    if used == nil or cap == nil or cap <= 0 then return end
    if not truncated and used < cap * BridgeWarn.WARN_RATIO then return end

    BridgeWarn.shown.inventory = true
    Bridge.noteEvent("loot_full", truncated and "truncated" or "inventory")
    pcall(function()
        if Bridge ~= nil and type(Bridge.speak) == "function" then Bridge.speak("JobLootFull") end
    end)

    local name = "Rin"
    pcall(function() if BridgeData ~= nil then name = BridgeData.nameOf(Bridge.store) end end)
    local blockAt = math.floor(cap * ((BridgeItems ~= nil and BridgeItems.BLOCK_RATIO) or 0.92))
    if truncated then
        BridgeWarn.show(tr("InvWarnTruncated", tostring(name), used, cap), tr("WarnTitleInventory"))
    else
        BridgeWarn.show(tr("InvWarnNear", tostring(name), used, cap, blockAt), tr("WarnTitleInventory"))
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        print("[Bridge] warning shown: inventory near limit (" .. tostring(used) .. " / " .. tostring(cap) .. ")")
    end
end

function BridgeWarn.checkCompat()
    if BridgeWarn.shown.compat then return end
    if Bridge == nil then return end
    if Bridge.store == nil and type(Bridge.initStore) == "function" then pcall(Bridge.initStore) end
    if type(Bridge.store) ~= "table" then return end
    local warned = tonumber(Bridge.store.compatWarned) or 0
    if warned >= BridgeWarn.VERSION then return end
    local wants = false
    pcall(function() wants = BridgeData ~= nil and BridgeData.wants(Bridge.store) == true end)
    if not wants then return end
    local names = {}
    for index = 1, #COMPATS do
        local entry = COMPATS[index]
        if modActive(entry.id) then names[#names + 1] = entry.name end
    end
    if #names == 0 then return end
    BridgeWarn.shown.compat = true
    Bridge.store.compatWarned = BridgeWarn.VERSION
    if #names == 1 then
        BridgeWarn.show(tr("CompatWarnOne", names[1]), tr("WarnTitleCompat"))
    else
        BridgeWarn.show(tr("CompatWarnMany", table.concat(names, ", ")), tr("WarnTitleCompat"))
    end
end

function BridgeWarn.checkSeatPuppet()
    if BridgeWarn.shown.seat then return end
    if Bridge == nil then return end
    if Bridge.mp then return end
    if Bridge.store == nil and type(Bridge.initStore) == "function" then pcall(Bridge.initStore) end
    if type(Bridge.store) ~= "table" then return end
    local warned = tonumber(Bridge.store.seatWarned) or 0
    if warned >= BridgeWarn.SEAT_VERSION then return end
    local wants = false
    pcall(function() wants = BridgeData ~= nil and BridgeData.wants(Bridge.store) == true end)
    if not wants then return end
    if not modActive(SEAT_PUPPET_MOD.id) then return end
    BridgeWarn.shown.seat = true
    Bridge.store.seatWarned = BridgeWarn.SEAT_VERSION
    BridgeWarn.show(tr("CompatWarnSeat", SEAT_PUPPET_MOD.name), tr("WarnTitleSeat"))
end

function BridgeWarn.install()
    if Bridge == nil or type(Bridge.spawnZombie) ~= "function" then return end
    if BridgeWarn.wrapped then return end
    BridgeWarn.wrapped = true
    local original = Bridge.spawnZombie
    Bridge.spawnZombie = function(...)
        pcall(function()
            if BridgeWarn.shouldWarnZombie() then BridgeWarn.showZombie() end
        end)
        return original(...)
    end
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function()
        BridgeWarn.shown.inventory = false
        BridgeWarn.shown.compat = false
        BridgeWarn.shown.seat = false
        BridgeWarn.queue = {}
        pcall(BridgeWarn.install)
        pcall(BridgeWarn.checkCompat)
        pcall(BridgeWarn.checkSeatPuppet)
    end)
end
