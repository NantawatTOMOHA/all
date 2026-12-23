











require "ISUI/ISCollapsableWindow"
require "ISUI/ISTabPanel"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTickBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISUI3DModel"
require "ISUI/ISToolTip"
require "ISUI/ISTextEntryBox"
pcall(require, "RadioCom/ISUIRadio/ISSliderPanel")
require "BridgeOrder"
require "BridgeReport"
require "BridgeHome"
require "BridgeUIScale"

BridgeWindow = BridgeWindow or {}

local BASE_PAD = 10
local BASE_ROW = 6
local BASE_BOX = 8
local BASE_W, BASE_H = 420, 340
local BASE_AVATAR_W, BASE_AVATAR_H = 128, 256
local BASE_SKILL_GAP = 2

local PAD = BASE_PAD
local GROUP = PAD * 2
local ROW = BASE_ROW
local BOX = BASE_BOX
local AVATAR_BORDER = 2
local AVATAR_W, AVATAR_H = BASE_AVATAR_W, BASE_AVATAR_H
local SKILL_GAP = BASE_SKILL_GAP
local BLOCK_TICKS = 15
local LOOKS_TICKS = 15


local FONT_S, FONT_M, BTN_H, COMBO_H, SLIDER_H = 0, 0, 0, 0, 0
local FONT_BODY, FONT_HEAD = UIFont.Small, UIFont.Medium

local function round(value)
    if type(value) ~= "number" or value ~= value then return 0 end
    return math.floor(value + 0.5)
end

local function refreshFonts()
    local S = 1
    if BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        S = BridgeUIScale.effectiveFor(BASE_W, BASE_H)
    end
    PAD = round(BASE_PAD * S)
    GROUP = PAD * 2
    ROW = round(BASE_ROW * S)
    BOX = round(BASE_BOX * S)
    AVATAR_W = round(BASE_AVATAR_W * S)
    AVATAR_H = round(BASE_AVATAR_H * S)
    BridgeWindow.REL_BAR_H = round(8 * S)
    BridgeWindow.REL_LABEL_GAP = round(18 * S)
    SKILL_GAP = round(BASE_SKILL_GAP * S)
    BridgeWindow.WIDTH = round(BASE_W * S)
    BridgeWindow.HEIGHT = round(BASE_H * S)
    local body, head, bodyH, headH = FONT_BODY, FONT_HEAD, 0, 0
    if BridgeUIScale ~= nil and type(BridgeUIScale.fontsFor) == "function" then
        body, head, bodyH, headH = BridgeUIScale.fontsFor(S)
    end
    if type(bodyH) ~= "number" or bodyH <= 0 then bodyH = getTextManager():getFontHeight(body) end
    if type(headH) ~= "number" or headH <= 0 then headH = getTextManager():getFontHeight(head) end
    FONT_BODY = body
    FONT_HEAD = head
    FONT_S = bodyH
    FONT_M = headH
    BTN_H = FONT_S + round(6 * S)
    COMBO_H = FONT_S + round(3 * S)
    SLIDER_H = math.max(18, FONT_S + round(4 * S))
end
refreshFonts()

function BridgeWindow.refreshFonts()
    refreshFonts()
end

function BridgeWindow.uiFonts()
    return FONT_BODY, FONT_HEAD, FONT_S, FONT_M
end

function BridgeWindow.uiScale()
    if BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        return BridgeUIScale.effectiveFor(BASE_W, BASE_H)
    end
    return 1
end

local function textW(font, text)
    local w = 0
    pcall(function() w = getTextManager():MeasureStringX(font, tostring(text or "")) end)
    return w or 0
end



local CAP = {
    ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??",
    ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??",
    ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??",
    ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??",
    ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??", ["??"] = "??",
}

local function capFirst(text)
    text = tostring(text or "")
    if text == "" then return text end
    local one = string.sub(text, 1, 1)
    local up = string.upper(one)
    if up ~= one then return up .. string.sub(text, 2) end
    if CAP[one] ~= nil then return CAP[one] .. string.sub(text, 2) end
    local two = string.sub(text, 1, 2)
    if CAP[two] ~= nil then return CAP[two] .. string.sub(text, 3) end
    return text
end

local function fitText(font, text, maxW)
    text = tostring(text or "")
    if maxW <= 0 or textW(font, text) <= maxW then return text end
    local n = string.len(text)
    while n > 0 and textW(font, string.sub(text, 1, n) .. "...") > maxW do
        local b = string.byte(text, n)
        if b ~= nil and b >= 128 and b < 192 then
            while n > 1 and string.byte(text, n) >= 128 and string.byte(text, n) < 192 do
                n = n - 1
            end
        end
        n = n - 1
    end
    if n < 1 then return "..." end
    return string.sub(text, 1, n) .. "..."
end

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeWindow] " .. tostring(text)) end end
local function warn(text) print("[BridgeWindow] " .. tostring(text)) end

local function tr(key, a)
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, a) end
    local text = key
    pcall(function()
        if a ~= nil then text = getText("IGUI_NotAlone_" .. key, a) else text = getText("IGUI_NotAlone_" .. key) end
    end)
    return text
end

local function name() return Bridge.companionName() end

local function wrapHintText(font, text, maxW)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local trial = (line == "") and word or (line .. " " .. word)
        if line ~= "" and getTextManager():MeasureStringX(font, trial) > maxW then
            lines[#lines + 1] = line
            line = word
        else
            line = trial
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if #lines == 0 then lines[1] = tostring(text or "") end
    return lines
end

function BridgeWindow.hintLines(width, key, who)
    refreshFonts()
    local lines = wrapHintText(FONT_BODY, tr(key, who), math.max(40, (width or 0) - PAD * 2))
    return lines, #lines * (FONT_S + 2) + 4
end




function BridgeWindow.wornRecords(encoded)
    local out = {}
    for _, rec in ipairs(BridgeItems.decode(encoded or "")) do
        if rec.p == nil and rec.w then out[#out + 1] = rec end
    end
    return out
end


function BridgeWindow.lookKey(st, itemsKey)
    local items = (st ~= nil and st.items) or ""
    local app = BridgeData.appearanceOf(st)
    local hc = BridgeData.hairColorOf(st)
    local bc = BridgeData.beardColorOf(st)
    return BridgeData.genderOf(st) .. "|" .. BridgeData.skinOf(st) .. "|" .. BridgeData.hairOf(st) .. "|"
        .. tostring(hc.r) .. "," .. tostring(hc.g) .. "," .. tostring(hc.b) .. "|"
        .. tostring(app ~= nil and app.face or "") .. "|" .. table.concat(BridgeData.cleanDetails(app ~= nil and app.details or nil, BridgeData.genderOf(st)) or {}, ",") .. "|"
        .. tostring(BridgeData.muscleOf(st)) .. "|" .. table.concat(BridgeData.makeupOf(st), ",") .. "|"
        .. tostring(BridgeData.beardOf(st)) .. "|"
        .. tostring(bc.r) .. "," .. tostring(bc.g) .. "," .. tostring(bc.b) .. "|"
        .. (itemsKey or BridgeItems.lookKey(BridgeItems.decode(items)))
end


function BridgeWindow.dollKey(st)
    local app = BridgeData.appearanceOf(st)
    local function rawList(v)
        if type(v) == "table" then return table.concat(v, ",") end
        return tostring(v or "")
    end
    local function rawColor(c)
        if type(c) ~= "table" then return "" end
        return tostring(c.r) .. "," .. tostring(c.g) .. "," .. tostring(c.b)
    end
    local sizeToken = ""
    if BridgeSizeMatterCompat ~= nil and type(BridgeSizeMatterCompat.profileToken) == "function" then
        sizeToken = BridgeSizeMatterCompat.profileToken(app ~= nil and app.vsmBody or nil) or ""
    end
    return table.concat({
        BridgeData.genderOf(st),
        tostring(app ~= nil and app.skin or ""),
        tostring(app ~= nil and app.hair or ""),
        rawColor(app ~= nil and app.hairColor or nil),
        tostring(app ~= nil and app.face or ""),
        rawList(app ~= nil and app.details or nil),
        tostring(app ~= nil and app.muscle or ""),
        rawList(app ~= nil and app.makeup or nil),
        tostring(app ~= nil and app.beard or ""),
        rawColor(app ~= nil and app.beardColor or nil),
        tostring(app ~= nil and app.animSet or ""),
        sizeToken,
    }, "|")
end



function BridgeWindow.makeDesc(st, furSpecies, starterOutfit)
    local desc = SurvivorFactory.CreateSurvivor()
    desc:setFemale(BridgeData.isFemale(st))
    pcall(function() desc:getWornItems():clear() end)
    local hv = desc:getHumanVisual()
    pcall(function() hv:clear() end)
    pcall(function() hv:setSkinTextureName(BridgeData.skinOf(st)) end)
    pcall(function() hv:setHairModel(BridgeData.hairOf(st)) end)
    local hc = BridgeData.hairColorOf(st)
    pcall(function() hv:setHairColor(ImmutableColor.new(hc.r, hc.g, hc.b)) end)
    pcall(function() hv:setBeardModel(BridgeData.beardOf(st)) end)
    local bc = BridgeData.beardColorOf(st)
    pcall(function() hv:setBeardColor(ImmutableColor.new(bc.r, bc.g, bc.b)) end)
    pcall(function() hv:setNaturalBeardColor(ImmutableColor.new(bc.r, bc.g, bc.b)) end)
    local overrideFur = furSpecies ~= nil
    for _, rec in ipairs(BridgeWindow.wornRecords(st ~= nil and st.items or "")) do
        pcall(function()
            local base = instanceItem(rec.t)
            if base == nil then return end
            if overrideFur then
                local t = nil
                pcall(function() t = base:getType() end)
                if type(t) == "string" and string.sub(t, 1, 6) == "Furry_" then return end
            end
            local loc = nil
            if base:IsClothing() then loc = base:getBodyLocation() end
            if loc == nil then loc = base:canBeEquipped() end
            local shown = BridgeTransmog ~= nil and BridgeTransmog.visualRecord(rec) or nil
            if shown == false or loc == nil then return end
            local item = base
            local applied = rec
            if type(shown) == "table" then
                local target = instanceItem(shown.t)
                if target ~= nil then
                    item = target
                    applied = shown
                end
            end
            BridgeItems.apply(item, applied)
            desc:setWornItem(loc, item)
        end)
    end
    local clothing = nil
    if starterOutfit == true then
        clothing = BridgeData.STARTER[BridgeData.genderOf(st)] or {}
    elseif type(starterOutfit) == "table" then
        clothing = starterOutfit
    end
    for _, e in ipairs(clothing or {}) do
        pcall(function()
            local item = instanceItem(e.t)
            local tint = e.tint
            if item == nil and e.alt ~= nil then
                item = instanceItem(e.alt)
                tint = e.altTint or e.tint
            end
            if item == nil then return end
            if e.tc ~= nil then pcall(function() item:getVisual():setTextureChoice(e.tc) end) end
            if e.bt ~= nil then pcall(function() item:getVisual():setBaseTexture(e.bt) end) end
            if tint ~= nil then
                pcall(function() item:getVisual():setTint(ImmutableColor.new(tint[1], tint[2], tint[3], 1)) end)
            end
            local loc = nil
            if item:IsClothing() then loc = item:getBodyLocation() end
            if loc == nil then loc = item:canBeEquipped() end
            if loc ~= nil then desc:setWornItem(loc, item) end
        end)
    end
    BridgeWindow.addCustomDesc(desc, st)
    if overrideFur and furSpecies ~= "Hooman" and type(FurManager) == "table"
        and type(FurManager.determineFurClothingName) == "function" then
        pcall(function()
            local id = FurManager.determineFurClothingName(BridgeData.isFemale(st), furSpecies)
            local item = instanceItem(id)
            if item ~= nil then
                local loc = item:getBodyLocation()
                if loc ~= nil then desc:setWornItem(loc, item) end
            end
        end)
    end
    local body = Bridge.body
    if body ~= nil then
        pcall(function()
            local src = body:getHumanVisual()
            local dst = desc:getHumanVisual()
            if src == nil or dst == nil then return end
            local model = src:getModel()
            if model ~= nil then dst:setForceModel(model) end
            local script = src:getModelScript()
            local name = script ~= nil and script:getName() or nil
            if type(name) == "string" and name ~= "" then dst:setForceModelScript(name) end
        end)
    end
    return desc
end


function BridgeWindow.addCustomDesc(desc, st)
    if desc == nil then return end
    BridgeWindow.missingCustom = BridgeWindow.missingCustom or {}
    local idx = BridgeData.skinIndex(st)
    local function add(id, texture)
        if type(id) ~= "string" or id == "" then return end
        pcall(function()
            local item = instanceItem(id)
            if item == nil then
                if not BridgeWindow.missingCustom[id] then
                    BridgeWindow.missingCustom[id] = true
                    warn("custom item type not found: " .. tostring(id))
                end
                return
            end
            local v = item:getVisual()
            if v ~= nil and texture ~= nil then v:setBaseTexture(texture) v:setTextureChoice(texture) end
            desc:setWornItem(item:getBodyLocation(), item)
        end)
    end
    local gender = BridgeData.genderOf(st)
    local muscleOn = BridgeData.muscleOf(st) > 0 and BridgeData.spnccMuscle(gender) ~= nil
    if BridgeData.spnccOn(gender) or muscleOn then
        local face = BridgeData.faceEntry(st)
        if face ~= nil then add(face.id, BridgeData.spnccTexture(face, idx)) end
        for _, d in ipairs(BridgeData.detailEntries(st)) do
            add(d.id, BridgeData.spnccTexture(d, idx))
        end
        local m = BridgeData.muscleOf(st)
        if m > 0 then
            local mid = BridgeData.spnccMuscle(gender)
            if mid ~= nil then add(mid, idx + (m == 2 and 5 or 0)) end
        end
    end
    for _, type in ipairs(BridgeData.makeupOf(st)) do
        add(type, nil)
    end
end



BridgeWindowInfo = ISPanel:derive("BridgeWindowInfo")

function BridgeWindowInfo:createChildren()
    ISPanel.createChildren(self)
    self.avatarX = PAD + 1 + AVATAR_BORDER
    self.avatarY = PAD + 1 + AVATAR_BORDER
    self.avatarH = BridgeWindow.infoAvatarHeight()
    self.avatar = ISUI3DModel:new(self.avatarX, self.avatarY, AVATAR_W, self.avatarH)
    self.avatar:initialise()
    self.avatar:instantiate()
    self:addChild(self.avatar)
    pcall(function() self.avatar:setState("idle") end)
    pcall(function() self.avatar:setDirection(IsoDirections.S) end)
    pcall(function() self.avatar:setIsometric(false) end)
    self.avatarBack = getTexture("media/ui/avatarBackgroundWhite.png")

    local x = self.avatarX + AVATAR_W + AVATAR_BORDER + PAD
    self.textX = x
    local w = self.width - x - PAD
    self.callBtn = ISButton:new(x, 0, w, BTN_H, "", self, BridgeWindowInfo.onCall)
    self.callBtn:initialise()
    self.callBtn:instantiate()
    self.callBtn.backgroundColor = { r = 0.42, g = 0.12, b = 0.12, a = 0.85 }
    self.callBtn.borderColor = { r = 0.65, g = 0.25, b = 0.25, a = 0.9 }
    self:addChild(self.callBtn)

    local change = tr("Edit")
    self.appearBtn = ISButton:new(x, 0, w, BTN_H, change, self, BridgeWindowInfo.onAppearance)
    self.appearBtn:initialise()
    self.appearBtn:instantiate()
    self.appearBtn.backgroundColor = { r = 0.16, g = 0.20, b = 0.24, a = 0.85 }
    self.appearBtn.borderColor = { r = 0.30, g = 0.36, b = 0.42, a = 0.9 }
    self.appearBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    self:addChild(self.appearBtn)

    self.exerBtn = ISButton:new(x, 0, w, BTN_H, tr("Exercise"), self, BridgeWindowInfo.onExercise)
    self.exerBtn:initialise()
    self.exerBtn:instantiate()
    self.exerBtn.backgroundColor = { r = 0.20, g = 0.32, b = 0.45, a = 0.85 }
    self.exerBtn.borderColor = { r = 0.35, g = 0.50, b = 0.65, a = 0.9 }
    self:addChild(self.exerBtn)

    self.renameBtn = ISButton:new(0, 0, 0, BTN_H, tr("Rename"), self, BridgeWindowInfo.onRename)
    self.renameBtn:initialise()
    self.renameBtn:instantiate()
    self.renameBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.renameBtn)

    self.genderCombo = ISComboBox:new(0, 0, 0, BTN_H, self, BridgeWindowInfo.onGender)
    self.genderCombo:initialise()
    self.genderCombo:addOptionWithData(tr("GenderFemale"), "female")
    self.genderCombo:addOptionWithData(tr("GenderMale"), "male")
    self:addChild(self.genderCombo)

    local newsLabel = tr("NewsButton")
    local nbw = getTextManager():MeasureStringX(FONT_BODY, newsLabel) + PAD * 2
    self.newsBtn = ISButton:new(PAD, 0, nbw, BTN_H, newsLabel, self, BridgeWindowInfo.onNews)
    self.newsBtn:initialise()
    self.newsBtn:instantiate()
    self.newsBtn.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.newsBtn.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.newsBtn.textColor = { r = 0.70, g = 0.70, b = 0.70, a = 1 }
    self:addChild(self.newsBtn)
    self.lookItemsSrc = false
    self.lookItemsKey = nil
end


function BridgeWindowInfo:refreshAvatar()
    local st = Bridge.store
    local items = st ~= nil and st.items or nil
    if items ~= self.lookItemsSrc then
        self.lookItemsSrc = items
        self.lookItemsKey = BridgeItems.lookKey(BridgeItems.decode(items or ""))
    end
    local key = BridgeWindow.dollKey(st) .. "|" .. (self.lookItemsKey or "")
    if BridgeRealBodyShapeCompat ~= nil and type(BridgeRealBodyShapeCompat.token) == "function" then
        local ok, token = pcall(BridgeRealBodyShapeCompat.token,
            BridgeRealBodyShapeCompat.weightOf(st), BridgeRealBodyShapeCompat.heightOf(st))
        if ok and type(token) == "string" then key = key .. "|" .. token end
    end
    if key == self.avatarKey then return end
    self.avatarKey = key
    local body = Bridge.body
    if body ~= nil then
        local ok, err = pcall(function() self.avatar:setCharacter(body) end)
        if ok then return end
        warn("avatar live failed: " .. tostring(err))
    end
    if BridgeSizeMatterCompat ~= nil and type(BridgeSizeMatterCompat.applyPreview) == "function" then
        pcall(BridgeSizeMatterCompat.applyPreview, self.avatar, st)
    end
    local ok, err = pcall(function() self.avatar:setSurvivorDesc(BridgeWindow.makeDesc(st)) end)
    if not ok then warn("avatar failed: " .. tostring(err)) end
end

function BridgeWindowInfo:prerender()
    ISPanel.prerender(self)
    if Bridge == nil or Bridge.store == nil then return end
    self:refreshAvatar()
    self:drawRectBorder(self.avatarX - 2, self.avatarY - 2, AVATAR_W + 4, self.avatarH + 4, 1, 0.3, 0.3, 0.3)
    self:drawTextureScaled(self.avatarBack, self.avatarX, self.avatarY, AVATAR_W, self.avatarH, 1, 0.4, 0.4, 0.4)
end


function BridgeWindow.hairLabel(style)
    local text = nil
    pcall(function() text = getTextOrNull("IGUI_Hair_" .. tostring(style)) end)
    return text or tostring(style)
end




BridgeWindow.REL_TICKS = { 20, 45, 75 }
BridgeWindow.ROM_TICKS = { 20, 45, 75 }
BridgeWindow.ROM_COLOR = { 0.86, 0.46, 0.64 }
BridgeWindow.REL_COLORS = {
    Cold = { 0.38, 0.42, 0.50 },
    Known = { 0.50, 0.58, 0.68 },
    Pal = { 0.42, 0.62, 0.80 },
    Friend = { 0.62, 0.52, 0.82 },
    Close = { 0.86, 0.46, 0.64 },
}

function BridgeWindow.relBar(rel)
    local f = rel ~= nil and tonumber(rel.f) or 0
    if f == nil or f ~= f then f = 0 end
    local fill = f / 100
    if fill < 0 then fill = 0 elseif fill > 1 then fill = 1 end
    local tier = BridgeData.relTier(rel)
    if tier == "Close" then tier = "Friend" end
    local c = BridgeWindow.REL_COLORS[tier] or BridgeWindow.REL_COLORS.Known
    return fill, c[1], c[2], c[3]
end


function BridgeWindow.romBar(rel)
    local r = rel ~= nil and tonumber(rel.r) or 0
    if r == nil or r ~= r then r = 0 end
    local fill = r / 100
    if fill < 0 then fill = 0 elseif fill > 1 then fill = 1 end
    local c = BridgeWindow.ROM_COLOR
    return fill, c[1], c[2], c[3]
end


function BridgeWindow.relRows()
    if BridgeSocial ~= nil and type(BridgeSocial.romanceOn) == "function" and BridgeSocial.romanceOn() then return 2 end
    return 1
end


function BridgeWindow.relBarsHeight()
    local rows = BridgeWindow.relRows()
    if rows < 1 then return 0 end
    return FONT_S * rows + ROW * (rows - 1)
end

function BridgeWindowInfo:drawBar(x, y, w, h, fill, cr, cg, cb, ticks)
    self:drawRect(x, y, w, h, 1, 0.10, 0.12, 0.15)
    local fillW = math.floor(w * fill)
    if fillW > 0 then self:drawRect(x, y, fillW, h, 1, cr, cg, cb) end
    for _, t in ipairs(ticks or {}) do
        self:drawRect(x + math.floor(w * t / 100), y, 1, h, 1, 0.04, 0.05, 0.06)
    end
    self:drawRectBorder(x, y, w, h, 1, 0.30, 0.35, 0.40)
end


function BridgeWindow.relLane(w)
    local font = FONT_BODY
    local labelW = math.max(textW(font, tr("RelBarFriendly")), textW(font, tr("RelBarRomance"))) + BridgeWindow.REL_LABEL_GAP
    local barX = labelW + PAD
    local barW = w - barX
    if barW < 24 then barW = 24 end
    return barX, barW
end

function BridgeWindowInfo:drawRelRow(x, y, label, fill, cr, cg, cb, ticks, lane)
    local h = BridgeWindow.REL_BAR_H
    local barX, barW = lane[1], lane[2]
    local barY = y + math.floor((FONT_S - h) / 2)
    self:drawText(label, x, y, 1, 1, 1, 1, FONT_BODY)
    self:drawBar(x + barX, barY, barW, h, fill, cr, cg, cb, ticks)
end


function BridgeWindowInfo:drawRelBars(x, y, w)
    local rel = BridgeData.relOf(Bridge.store) or {}
    local barX, barW = BridgeWindow.relLane(w)
    local lane = { barX, barW }
    local step = FONT_S + ROW
    local fFill, fr, fg, fb = BridgeWindow.relBar(rel)
    self:drawRelRow(x, y, tr("RelBarFriendly"), fFill, fr, fg, fb, BridgeWindow.REL_TICKS, lane)
    local used = FONT_S
    if BridgeSocial ~= nil and type(BridgeSocial.romanceOn) == "function" and BridgeSocial.romanceOn() then
        local rFill, rr, rg, rb = BridgeWindow.romBar(rel)
        self:drawRelRow(x, y + step, tr("RelBarRomance"), rFill, rr, rg, rb, BridgeWindow.ROM_TICKS, lane)
        used = step + FONT_S
    end
    return used
end

function BridgeWindowInfo:drawEnds(x, y, w, label, value, lr, lg, lb, vr, vg, vb)
    local font = FONT_BODY
    local vw = textW(font, value)
    local lw = textW(font, label)
    local overflow = lw + PAD + vw - w
    if overflow > 0 then
        value = fitText(font, value, math.max(8, vw - overflow))
        vw = textW(font, value)
        overflow = lw + PAD + vw - w
        if overflow > 0 then label = fitText(font, label, math.max(8, lw - overflow)) end
    end
    self:drawText(label, x, y, lr, lg, lb, 1, font)
    self:drawTextRight(value, x + w, y, vr, vg, vb, 1, font)
    return FONT_S
end


local function relTagColor()
    local r = nil
    pcall(function() r = BridgeData.relOf(Bridge.store) end)
    if r == nil then return 0.60, 0.60, 0.60 end
    local romance = false
    pcall(function() romance = BridgeSocial.romanceOn() end)
    local rr = tonumber(r.r) or 0
    if romance and rr >= 50 then return 1.00, 0.45, 0.55 end
    if romance and rr >= 25 then return 0.95, 0.62, 0.78 end
    local tier = nil
    pcall(function() tier = BridgeData.relTier(r) end)
    if tier == "Cold" then return 0.55, 0.62, 0.72 end
    if tier == "Known" then return 0.62, 0.72, 0.78 end
    if tier == "Pal" then return 0.55, 0.82, 0.70 end
    if tier == "Friend" then return 0.62, 0.86, 0.52 end
    if tier == "Close" then return 0.95, 0.85, 0.45 end
    return 0.60, 0.60, 0.60
end

function BridgeWindowInfo:render()
    if Bridge == nil or Bridge.store == nil then return end
    local x, y = self.textX, PAD
    local colW = self.width - x - PAD
    local cardPad = PAD
    local headerH = FONT_S + 6
    local rowH = FONT_S + ROW
    local gap = PAD
    local relCardH, appCardH, actCardH = BridgeWindow.infoLayout()
    local present = BridgeMenu.isPresent()
    local inCar = BridgeCar ~= nil and BridgeCar.inCarForMenu()
    local renameW = textW(FONT_BODY, tr("Rename")) + PAD * 2
    local editW = textW(FONT_BODY, tr("Edit")) + PAD * 2
    local genderLabelW = textW(FONT_BODY, tr("Gender")) + PAD * 2

    local place, tag = "", ""
    pcall(function() place, tag = BridgeMenu.statusParts(true) end)
    if tag ~= nil and tag ~= "" then tag = capFirst(tag) end
    local tagR, tagG, tagB = relTagColor()

    self:drawRect(x, y, colW, relCardH, 0.4, 0.10, 0.13, 0.17)
    self:drawRectBorder(x, y, colW, relCardH, 0.55, 0.25, 0.30, 0.36)
    self:drawRect(x, y, colW, headerH, 1, 0.16, 0.20, 0.25)
    self:drawRectBorder(x, y, colW, headerH, 1, 0.25, 0.30, 0.36)
    self:drawText(fitText(FONT_BODY, tr("Relationship"), colW - cardPad * 2), x + cardPad, y + math.floor((headerH - FONT_S) / 2), 1, 1, 1, 1, FONT_BODY)
    local ry = y + headerH + cardPad
    self:drawText(fitText(FONT_HEAD, name(), math.max(8, colW - cardPad * 2 - renameW - PAD)), x + cardPad, ry, 1, 1, 1, 1, FONT_HEAD)
    if self.renameBtn ~= nil then
        self.renameBtn:setX(x + colW - cardPad - renameW)
        self.renameBtn:setY(ry)
        self.renameBtn:setWidth(renameW)
    end
    ry = ry + (FONT_M + 2) + cardPad
    self:drawRect(x + cardPad, ry, colW - cardPad * 2, 1, 1, 0.30, 0.35, 0.40)
    ry = ry + 1 + cardPad
    self:drawEnds(x + cardPad, ry, colW - cardPad * 2, place, tag or "", 1, 1, 1, tagR, tagG, tagB)
    ry = ry + rowH
    self:drawRelBars(x + cardPad, ry, colW - cardPad * 2)
    y = y + relCardH + gap

    self:drawRect(x, y, colW, appCardH, 0.4, 0.10, 0.13, 0.17)
    self:drawRectBorder(x, y, colW, appCardH, 0.55, 0.25, 0.30, 0.36)
    self:drawRect(x, y, colW, headerH, 1, 0.16, 0.20, 0.25)
    self:drawRectBorder(x, y, colW, headerH, 1, 0.25, 0.30, 0.36)
    self:drawText(fitText(FONT_BODY, tr("WindowAppearance"), colW - cardPad * 2), x + cardPad, y + math.floor((headerH - FONT_S) / 2), 1, 1, 1, 1, FONT_BODY)
    local ay = y + headerH + cardPad
    local shown = self.shownLook
    if self.avatarKey ~= self.shownAvatarKey or shown == nil or (Bridge.time or 0) >= (self.shownAt or 0) then
        shown = tr("LookDefault")
        if BridgeLooks ~= nil and type(BridgeLooks.shown) == "function" then
            local n = BridgeLooks.shown(Bridge.store)
            if type(n) == "string" and n ~= "" then shown = n end
        end
        self.shownLook = shown
        self.shownAvatarKey = self.avatarKey
        self.shownAt = (Bridge.time or 0) + LOOKS_TICKS
    end
    self:drawText(fitText(FONT_BODY, shown, math.max(8, colW - cardPad * 2 - editW - PAD)), x + cardPad, ay + math.floor((BTN_H - FONT_S) / 2), 1, 1, 1, 1, FONT_BODY)
    local appear = self.appearBtn
    if type(appear) == "table" or type(appear) == "userdata" then
        if appear.setX ~= nil then appear:setX(x + colW - cardPad - editW) end
        if appear.setWidth ~= nil then appear:setWidth(editW) end
        if appear.setY ~= nil then appear:setY(ay) end
        if appear.setEnable ~= nil then appear:setEnable(not inCar) end
        if appear.setTitle ~= nil then appear:setTitle(tr("Edit")) end
    end
    ay = ay + BTN_H + 2
    self:drawText(fitText(FONT_BODY, tr("AppearanceCardHint"), colW - cardPad * 2), x + cardPad, ay, 0.6, 0.6, 0.6, 1, FONT_BODY)
    ay = ay + FONT_S + 2 + cardPad
    self:drawRect(x + cardPad, ay, colW - cardPad * 2, 1, 1, 0.30, 0.35, 0.40)
    ay = ay + 1 + cardPad
    self:drawText(fitText(FONT_BODY, tr("Gender"), genderLabelW), x + cardPad, ay + math.floor((BTN_H - FONT_S) / 2), 1, 1, 1, 1, FONT_BODY)
    local gender = BridgeData.genderOf(Bridge.store)
    if self.genderCombo ~= nil then
        self.genderCombo:setX(x + cardPad + genderLabelW)
        self.genderCombo:setY(ay)
        self.genderCombo:setWidth(math.max(40, colW - cardPad * 2 - genderLabelW))
        if self.genderCombo:getSelectedData() ~= gender then self.genderCombo:selectData(gender) end
    end
    y = y + appCardH + gap

    self:drawRect(x, y, colW, actCardH, 0.4, 0.10, 0.13, 0.17)
    self:drawRectBorder(x, y, colW, actCardH, 0.55, 0.25, 0.30, 0.36)
    self:drawRect(x, y, colW, headerH, 1, 0.16, 0.20, 0.25)
    self:drawRectBorder(x, y, colW, headerH, 1, 0.25, 0.30, 0.36)
    self:drawText(fitText(FONT_BODY, tr("ActivityStats"), colW - cardPad * 2), x + cardPad, y + math.floor((headerH - FONT_S) / 2), 1, 1, 1, 1, FONT_BODY)
    local sy = y + headerH + cardPad
    local count, tier, pct = 0, "", 0
    if BridgeExercise ~= nil then
        pcall(function() count = BridgeExercise.count(Bridge.store) end)
        pcall(function() tier = BridgeExercise.tierLabel(count) end)
        pcall(function() pct = math.floor((BridgeExercise.mult(Bridge.store) - 1) * 100 + 0.5) end)
    end
    local unit = tr("ExXpWord")
    if unit == nil or unit == "" or unit == "ExXpWord" or unit == "IGUI_NotAlone_ExXpWord" then unit = "XP" end
    local trained = tostring(tier or "") .. " (" .. string.format("+%d%% %s", pct, unit) .. ")"
    self:drawEnds(x + cardPad, sy, colW - cardPad * 2, tr("Kills"), tostring(Bridge.store.kills or 0), 1, 1, 1, 0.6, 0.6, 0.6)
    sy = sy + rowH
    self:drawEnds(x + cardPad, sy, colW - cardPad * 2, tr("ExTrainingLevel"), trained, 1, 1, 1, 0.6, 0.6, 0.6)
    sy = sy + rowH
    self:drawEnds(x + cardPad, sy, colW - cardPad * 2, tr("ExWorkouts"), tostring(count), 1, 1, 1, 0.6, 0.6, 0.6)
    y = y + actCardH + gap

    local half = math.max(40, math.floor((colW - PAD) / 2))
    self.callBtn:setTitle((present or inCar) and tr("Goodbye") or tr("Call", name()))
    self.callBtn:setEnable(not inCar)
    self.callBtn:setX(x)
    self.callBtn:setWidth(half)
    self.callBtn:setY(y)
    local btn = self.exerBtn
    if (type(btn) == "table" or type(btn) == "userdata") and btn.setY ~= nil then
        if btn.setX ~= nil then btn:setX(x + half + PAD) end
        if btn.setWidth ~= nil then btn:setWidth(half) end
        btn:setY(y)
        btn:setTitle(tr("Exercise"))
        if self.blockAt == nil or (Bridge.time or 0) >= self.blockAt then
            local reason = nil
            if BridgeExercise ~= nil and BridgeExercise.blockReason ~= nil then
                pcall(function() reason = BridgeExercise.blockReason() end)
            end
            self.blockReason = reason
            self.blockAt = (Bridge.time or 0) + BLOCK_TICKS
        end
        local reason = self.blockReason
        btn:setEnable(reason == nil)
        if reason == nil then
            btn.tooltip = tr("ExReadyNow")
        elseif reason == "cooldown" then
            local left = 0
            if BridgeExercise ~= nil and BridgeExercise.cooldownLeft ~= nil then
                pcall(function() left = BridgeExercise.cooldownLeft(Bridge.store) or 0 end)
            end
            btn.tooltip = tr("ExReadyIn", string.format("%.1f", tonumber(left) or 0))
        elseif reason == "tired" then
            btn.tooltip = tr("Say_ExerciseWinded")
        elseif reason == "combat" then
            btn.tooltip = tr("ExerciseCombatTip")
        else
            btn.tooltip = nil
        end
    end
    if self.newsBtn ~= nil then
        self.newsBtn:setX(self.avatarX)
        self.newsBtn:setY(self.avatarY + self.avatarH + AVATAR_BORDER + PAD)
        self.newsBtn:setWidth(textW(FONT_BODY, tr("NewsButton")) + PAD * 2)
    end
end

function BridgeWindowInfo:onExercise()
    self.blockAt = nil
    if BridgeMenu ~= nil and BridgeMenu.onExercise ~= nil then BridgeMenu.onExercise() end
end

function BridgeWindowInfo:onCall()
    if BridgeCar ~= nil and BridgeCar.inCarForMenu() then return end
    if BridgeMenu.isPresent() then BridgeMenu.onGoodbye() else BridgeMenu.onCall() end
end


function BridgeWindow.hairStyles(gender)
    if gender == nil then gender = BridgeData.genderOf(Bridge.store) end
    local out = {}
    pcall(function()
        local inst = getHairStylesInstance()
        local all = nil
        if gender == "male" and type(inst.getAllMaleStyles) == "function" then
            all = inst:getAllMaleStyles()
        else
            all = inst:getAllFemaleStyles()
        end
        for i = 0, all:size() - 1 do
            local style = all:get(i)
            local id = style:getName()
            if id ~= nil and id ~= "" and not style:isNoChoose() and BridgeData.cleanHair(id) ~= nil then
                out[#out + 1] = { id = id, label = BridgeWindow.hairLabel(id) }
            end
        end
    end)



    local count = {}
    for _, e in ipairs(out) do count[e.label] = (count[e.label] or 0) + 1 end
    for _, e in ipairs(out) do
        if count[e.label] > 1 then e.label = e.label .. " (" .. e.id .. ")" end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

function BridgeWindow.beardStyles()
    local out = {}
    pcall(function()
        if type(getAllBeardStyles) ~= "function" then return end
        local all = getAllBeardStyles()
        if all == nil then return end
        for i = 0, all:size() - 1 do
            local id = all:get(i)
            local label
            if id == nil or id == "" then
                label = getText("IGUI_Beard_None")
            else
                label = getText("IGUI_Beard_" .. tostring(id))
            end
            out[#out + 1] = { id = id or "", label = label }
        end
    end)
    return out
end

function BridgeWindowInfo:onAppearance()
    if BridgeCar ~= nil and BridgeCar.inCarForMenu() then return end
    if BridgeAppearance ~= nil then BridgeAppearance.open("body") end
end

function BridgeWindowInfo:onGenderPick(g)
    if g == nil or Bridge == nil or type(Bridge.setGender) ~= "function" then return end
    Bridge.setGender(g)
end

function BridgeWindowInfo:onGender(combo)
    self:onGenderPick(combo:getSelectedData())
end

function BridgeWindowInfo:onRename()
    BridgeMenu.onRename(0)
end

function BridgeWindowInfo:onNews()
    if BridgeNews ~= nil and type(BridgeNews.open) == "function" then pcall(BridgeNews.open) end
end

function BridgeWindowInfo:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeWindowSettings = ISPanel:derive("BridgeWindowSettings")


BridgeWindow.TICKS = {
    { key = "autoHeal", label = "OptAutoHeal", tip = "OptAutoHealTip", section = "SettingsCare" },
    { key = "redKit", label = "OptRedKit", tip = "OptRedKitTip", section = "SettingsCare" },
    { key = "mood", label = "OptMood", tip = "OptMoodTip", section = "SettingsCare" },
    { key = "gifts", label = "OptGifts", tip = "OptGiftsTip", section = "SettingsSocial" },
    { key = "romance", label = "OptRomance", tip = "OptRomanceTip", section = "SettingsSocial" },
    { key = "sitWithRed", label = "OptSitWithRed", tip = "OptSitWithRedTip", section = "SettingsSocial" },
    { key = "exerciseWithMe", label = "OptExerciseWithMe", tip = "OptExerciseWithMeTip", section = "SettingsSocial" },
    { key = "xpPopups", label = "OptXpPopups", tip = "OptXpPopupsTip", section = "SettingsFeedback" },
    { key = "relPopups", label = "OptRelPopups", tip = "OptRelPopupsTip", section = "SettingsFeedback" },
    { key = "fatigueBar", label = "OptFatigueBar", tip = "OptFatigueBarTip", section = "SettingsFeedback" },
}

BridgeWindow.DOOR_MODES = {
    { value = "off", label = "DoorModeOff", tip = "DoorModeOffTip" },
    { value = "opened", label = "DoorModeOpened", tip = "DoorModeOpenedTip" },
    { value = "all", label = "DoorModeAll", tip = "DoorModeAllTip" },
}

function BridgeWindowSettings:createChildren()
    ISPanel.createChildren(self)
    self.hintLines, self.hintH = BridgeWindow.hintLines(self.width, "SettingsHint", name())
    self.hintY = PAD
    local top = self.hintY + self.hintH + PAD
    local gap = PAD
    local colW = math.floor((self.width - PAD * 2 - gap) / 2)
    if colW < 80 then colW = 80 end
    local leftX = PAD
    local rightX = PAD + colW + gap
    local headerH = FONT_S + ROW
    local rowH = BTN_H + 2
    local cardPad = BOX
    self.cards = {}
    self.tickByKey = {}
    self.ticks = {}

    local function addCard(x, y, w, key, count, rh, hOverride)
        rh = rh or rowH
        local h = hOverride or (cardPad + headerH + count * rh + cardPad)
        self.cards[#self.cards + 1] = { x = x, y = y, w = w, h = h, key = key }
        return y + cardPad + headerH
    end

    local function addTick(x, y, w, entry)
        local t = ISTickBox:new(x, y, w, BTN_H, "", self, BridgeWindowSettings.onTick, entry.key)
        t:initialise()
        t:instantiate()
        t:addOption(tr(entry.label))
        t.tooltip = tr(entry.tip)
        self:addChild(t)
        self.ticks[#self.ticks + 1] = t
        self.tickByKey[entry.key] = t
        return t
    end

    local byKey = {}
    for _, entry in ipairs(BridgeWindow.TICKS) do byKey[entry.key] = entry end

    local row1H = cardPad + headerH + 4 * rowH + cardPad
    local row2H = cardPad + headerH + 3 * rowH + cardPad
    local doorsDescH = FONT_S + 4
    local doorsH = cardPad + headerH + doorsDescH + 2 * rowH + cardPad
    local followLabelH = FONT_S + 4
    local followControlH = math.max(SLIDER_H, BTN_H)
    local followItemH = followLabelH + followControlH + 2
    local followH = cardPad + headerH + 2 * followItemH + cardPad
    local row3H = math.max(doorsH, followH)

    local row1Y = top
    local careRow = addCard(leftX, row1Y, colW, "SettingsCare", 4)
    local careKeys = { "autoHeal", "redKit", "mood" }
    for i, key in ipairs(careKeys) do
        local entry = byKey[key]
        if entry ~= nil then addTick(leftX + cardPad, careRow + (i - 1) * rowH, colW - cardPad * 2, entry) end
    end
    local socialRow = addCard(rightX, row1Y, colW, "SettingsSocial", 4)
    local socialKeys = { "gifts", "romance", "sitWithRed", "exerciseWithMe" }
    for i, key in ipairs(socialKeys) do
        local entry = byKey[key]
        if entry ~= nil then addTick(rightX + cardPad, socialRow + (i - 1) * rowH, colW - cardPad * 2, entry) end
    end

    local dropLabelW = math.max(
        textW(FONT_BODY, tr("OptUIScale")),
        textW(FONT_BODY, tr("OptAimSense")),
        textW(FONT_BODY, tr("OptDoorFollow")),
        textW(FONT_BODY, tr("OptDoorWork"))) + PAD
    local dropComboX = leftX + cardPad + dropLabelW
    local dropComboW = colW - cardPad * 2 - dropLabelW
    if dropComboW < 40 then dropComboW = 40 end
    local comboYOff = math.floor((rowH - COMBO_H) / 2)
    local labelYOff = comboYOff + math.floor((COMBO_H - FONT_S) / 2)

    local row2Y = row1Y + row1H + gap
    local interfaceRow = addCard(leftX, row2Y, colW, "SettingsInterface", 3)
    self.scaleLabelX = leftX + cardPad
    self.scaleLabelY = interfaceRow + labelYOff
    self.scaleCombo = ISComboBox:new(dropComboX, interfaceRow + comboYOff, dropComboW, COMBO_H, self, BridgeWindowSettings.onUIScale)
    self.scaleCombo:initialise()
    self.scaleCombo:addOptionWithData(tr("OptUIScaleAuto"), 0)
    self.scaleCombo:addOptionWithData("100%", 1.0)
    self.scaleCombo:addOptionWithData("125%", 1.25)
    self.scaleCombo:addOptionWithData("150%", 1.5)
    self.scaleCombo:addOptionWithData("175%", 1.75)
    self.scaleCombo:addOptionWithData("200%", 2.0)
    self:addChild(self.scaleCombo)
    self.aimLabelX = leftX + cardPad
    self.aimLabelY = interfaceRow + rowH + labelYOff
    self.aimCombo = ISComboBox:new(dropComboX, interfaceRow + rowH + comboYOff, dropComboW, COMBO_H, self, BridgeWindowSettings.onAimSense)
    self.aimCombo:initialise()
    for _, lvl in ipairs(BridgeData.AIM_LEVELS) do
        self.aimCombo:addOptionWithData(tr(lvl.label), lvl.value, tr(lvl.tip))
    end
    self:addChild(self.aimCombo)

    local feedbackRow = addCard(rightX, row2Y, colW, "SettingsFeedback", 3)
    local feedbackKeys = { "xpPopups", "relPopups", "fatigueBar" }
    for i, key in ipairs(feedbackKeys) do
        local entry = byKey[key]
        if entry ~= nil then addTick(rightX + cardPad, feedbackRow + (i - 1) * rowH, colW - cardPad * 2, entry) end
    end

    local row3Y = row2Y + row2H + gap
    local doorsRow = addCard(leftX, row3Y, colW, "SettingsDoors", 2, rowH, row3H)
    self.doorsCardInnerW = colW - cardPad * 2
    self.doorsDescX = leftX + cardPad
    self.doorsDescY = doorsRow + math.floor((doorsDescH - FONT_S) / 2)
    local doorsControlsRow = doorsRow + doorsDescH
    self.doorFollowLabelX = leftX + cardPad
    self.doorFollowLabelY = doorsControlsRow + labelYOff
    self.followDoorCombo = ISComboBox:new(dropComboX, doorsControlsRow + comboYOff, dropComboW, COMBO_H, self, BridgeWindowSettings.onFollowDoorMode)
    self.followDoorCombo:initialise()
    for _, entry in ipairs(BridgeWindow.DOOR_MODES) do
        self.followDoorCombo:addOptionWithData(tr(entry.label), entry.value, tr(entry.tip))
    end
    self:addChild(self.followDoorCombo)
    self.followDoorCombo:selectData(BridgeData.DEFAULT_FOLLOW_DOOR_MODE)
    self.doorWorkLabelX = leftX + cardPad
    self.doorWorkLabelY = doorsControlsRow + rowH + labelYOff
    self.workDoorCombo = ISComboBox:new(dropComboX, doorsControlsRow + rowH + comboYOff, dropComboW, COMBO_H, self, BridgeWindowSettings.onWorkDoorMode)
    self.workDoorCombo:initialise()
    for _, entry in ipairs(BridgeWindow.DOOR_MODES) do
        self.workDoorCombo:addOptionWithData(tr(entry.label), entry.value, tr(entry.tip))
    end
    self:addChild(self.workDoorCombo)
    self.workDoorCombo:selectData(BridgeData.DEFAULT_WORK_DOOR_MODE)

    local followRow = addCard(rightX, row3Y, colW, "SettingsFollowing", 2, followItemH, row3H)
    local followInnerX = rightX + cardPad
    local followInnerW = colW - cardPad * 2
    local followEntryW = math.max(52, textW(FONT_BODY, "5.0") + PAD * 2)
    local followUnitW = textW(FONT_BODY, "tiles") + PAD
    local followSliderW = followInnerW - followEntryW - followUnitW - PAD * 2
    if followSliderW < 60 then followSliderW = 60 end
    local followEntryX = followInnerX + followSliderW + PAD
    local followUnitX = followEntryX + followEntryW + PAD
    local function followPositions(index)
        local labelY = followRow + index * followItemH + math.floor((followLabelH - FONT_S) / 2)
        local controlY = followRow + index * followItemH + followLabelH
        local sliderY = controlY + math.floor((followControlH - SLIDER_H) / 2)
        local entryY = controlY + math.floor((followControlH - BTN_H) / 2)
        return labelY, sliderY, entryY
    end
    local closeLabelY, closeSliderY, closeEntryY = followPositions(0)
    local farLabelY, farSliderY, farEntryY = followPositions(1)
    self.followCardInnerW = followInnerW
    self.followCloseLabelX = followInnerX
    self.followCloseLabelY = closeLabelY
    self.followCloseUnitX = followUnitX
    self.followCloseUnitY = closeLabelY
    self.followFarLabelX = followInnerX
    self.followFarLabelY = farLabelY
    self.followFarUnitX = followUnitX
    self.followFarUnitY = farLabelY
    local sliderClass = BridgeAppearanceSlider or ISSliderPanel
    if sliderClass ~= nil then
        self.followCloseSlider = sliderClass:new(followInnerX, closeSliderY, followSliderW, SLIDER_H, self, BridgeWindowSettings.onFollowCloseDist)
        self.followCloseSlider:initialise()
        self.followCloseSlider:instantiate()
        self.followCloseSlider:setValues(BridgeData.FOLLOW_CLOSE_MIN, BridgeData.FOLLOW_CLOSE_MAX, BridgeData.FOLLOW_DIST_STEP, BridgeData.DEFAULT_FOLLOW_CLOSE_DIST, true)
        self.followCloseSlider.onRelease = function(slider)
            local v = self.followClosePending
            pcall(function() local cur = slider:getCurrentValue() if cur ~= nil then v = cur end end)
            self.followCloseDragging = false
            if v ~= nil and Bridge ~= nil and type(Bridge.setFollowDist) == "function" then Bridge.setFollowDist("close", v) end
            self:syncFollowDistUI()
        end
        self:addChild(self.followCloseSlider)
        self.followFarSlider = sliderClass:new(followInnerX, farSliderY, followSliderW, SLIDER_H, self, BridgeWindowSettings.onFollowFarDist)
        self.followFarSlider:initialise()
        self.followFarSlider:instantiate()
        self.followFarSlider:setValues(BridgeData.FOLLOW_FAR_MIN, BridgeData.FOLLOW_FAR_MAX, BridgeData.FOLLOW_DIST_STEP, BridgeData.DEFAULT_FOLLOW_FAR_DIST, true)
        self.followFarSlider.onRelease = function(slider)
            local v = self.followFarPending
            pcall(function() local cur = slider:getCurrentValue() if cur ~= nil then v = cur end end)
            self.followFarDragging = false
            if v ~= nil and Bridge ~= nil and type(Bridge.setFollowDist) == "function" then Bridge.setFollowDist("far", v) end
            self:syncFollowDistUI()
        end
        self:addChild(self.followFarSlider)
    end
    local function makeFollowEntry(y, which)
        local box = ISTextEntryBox:new("", followEntryX, y, followEntryW, BTN_H)
        box:initialise()
        box:instantiate()
        box:setMaxTextLength(5)
        box.target = self
        box.onTextChangeFunction = function(form, entry) form:onFollowDistText(which, entry) end
        box.onCommandEntered = function(entry) self:commitFollowDistText(which, entry) end
        box.onLostFocus = function(entry) self:commitFollowDistText(which, entry) end
        self:addChild(box)
        return box
    end
    self.followCloseEntry = makeFollowEntry(closeEntryY, "close")
    self.followFarEntry = makeFollowEntry(farEntryY, "far")
end

function BridgeWindowSettings:prerender()
    ISPanel.prerender(self)
    if Bridge == nil or Bridge.store == nil then return end

    if self.scaleCombo ~= nil and BridgeUIScale ~= nil then
        local req = BridgeUIScale.requested()
        if req ~= nil and self.scaleCombo:getSelectedData() ~= req then self.scaleCombo:selectData(req) end
    end
    for _, entry in ipairs(BridgeWindow.TICKS) do
        local tick = self.tickByKey[entry.key]
        if tick ~= nil then
            local want = BridgeData.optionOf(Bridge.store, entry.key)
            if tick:isSelected(1) ~= want then tick:setSelected(1, want) end
        end
    end
    if self.aimCombo ~= nil then
        local s = BridgeData.aimSense(Bridge.store)
        if self.aimCombo:getSelectedData() ~= s then self.aimCombo:selectData(s) end
    end
    if self.followDoorCombo ~= nil then
        local fm = BridgeData.followDoorModeOf(Bridge.store)
        if self.followDoorCombo:getSelectedData() ~= fm then self.followDoorCombo:selectData(fm) end
    end
    if self.workDoorCombo ~= nil then
        local wm = BridgeData.workDoorModeOf(Bridge.store)
        if self.workDoorCombo:getSelectedData() ~= wm then self.workDoorCombo:selectData(wm) end
    end
    self:syncFollowDistUI()

    local g = BridgeData.genderOf(Bridge.store)
    if self.lastGender ~= g then
        self.lastGender = g
        for _, entry in ipairs(BridgeWindow.TICKS) do
            local tick = self.tickByKey[entry.key]
            if tick ~= nil then
                local text = tr(entry.label)
                if type(tick.options) == "table" then tick.options[1] = text end
                if type(tick.optionsIndex) == "table" then tick.optionsIndex[1] = text end
                tick.tooltip = tr(entry.tip)
            end
        end
    end
end

function BridgeWindowSettings:render()
    if Bridge == nil or Bridge.store == nil then return end
    local hy = self.hintY or PAD
    for _, line in ipairs(self.hintLines or {}) do
        self:drawText(line, PAD, hy, 0.75, 0.75, 0.75, 1, FONT_BODY)
        hy = hy + getTextManager():getFontHeight(FONT_BODY) + 2
    end
    for _, c in ipairs(self.cards or {}) do
        self:drawRect(c.x, c.y, c.w, c.h, 0.4, 0.07, 0.07, 0.07)
        self:drawRectBorder(c.x, c.y, c.w, c.h, 0.55, 0.32, 0.32, 0.32)
        self:drawText(fitText(FONT_BODY, tr(c.key), c.w - BOX * 2), c.x + BOX, c.y + BOX, 0.6, 0.6, 0.6, 1, FONT_BODY)
    end
    if self.scaleCombo ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptUIScale"), self.scaleCombo:getX() - self.scaleLabelX - PAD), self.scaleLabelX, self.scaleLabelY, 1, 1, 1, 1, FONT_BODY)
    end
    if self.aimCombo ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptAimSense"), self.aimCombo:getX() - self.aimLabelX - PAD), self.aimLabelX, self.aimLabelY, 1, 1, 1, 1, FONT_BODY)
    end
    if self.followDoorCombo ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptDoorFollow"), self.followDoorCombo:getX() - self.doorFollowLabelX - PAD), self.doorFollowLabelX, self.doorFollowLabelY, 1, 1, 1, 1, FONT_BODY)
    end
    if self.workDoorCombo ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptDoorWork"), self.workDoorCombo:getX() - self.doorWorkLabelX - PAD), self.doorWorkLabelX, self.doorWorkLabelY, 1, 1, 1, 1, FONT_BODY)
    end
    if self.doorsDescX ~= nil then
        self:drawText(fitText(FONT_BODY, tr("SettingsDoorsDesc"), self.doorsCardInnerW or 0), self.doorsDescX, self.doorsDescY, 0.8, 0.8, 0.8, 1, FONT_BODY)
    end
    if self.followCloseSlider ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptFollowCloseDist"), self.followCardInnerW or 0), self.followCloseLabelX, self.followCloseLabelY, 1, 1, 1, 1, FONT_BODY)
        self:drawText("tiles", self.followCloseUnitX, self.followCloseUnitY, 0.8, 0.8, 0.8, 1, FONT_BODY)
    end
    if self.followFarSlider ~= nil then
        self:drawText(fitText(FONT_BODY, tr("OptFollowFarDist"), self.followCardInnerW or 0), self.followFarLabelX, self.followFarLabelY, 1, 1, 1, 1, FONT_BODY)
        self:drawText("tiles", self.followFarUnitX, self.followFarUnitY, 0.8, 0.8, 0.8, 1, FONT_BODY)
    end
end

function BridgeWindowSettings:onTick(index, selected, key)
    Bridge.setOption(key, selected == true)
end

function BridgeWindowSettings:onAimSense(combo)
    if combo == nil then return end
    local v = combo:getSelectedData()
    if v ~= nil and Bridge ~= nil and type(Bridge.setAimSense) == "function" then Bridge.setAimSense(v) end
end

function BridgeWindowSettings:onFollowDoorMode(combo)
    if combo == nil then return end
    local mode = combo:getSelectedData()
    if mode ~= nil and Bridge ~= nil and type(Bridge.setDoorMode) == "function" then Bridge.setDoorMode("follow", mode) end
end

function BridgeWindowSettings:onWorkDoorMode(combo)
    if combo == nil then return end
    local mode = combo:getSelectedData()
    if mode ~= nil and Bridge ~= nil and type(Bridge.setDoorMode) == "function" then Bridge.setDoorMode("work", mode) end
end

function BridgeWindowSettings:syncFollowDistUI()
    if Bridge == nil or Bridge.store == nil then return end
    if self.followCloseSlider ~= nil and not self.followCloseDragging and not self.followCloseEditing then
        local v = BridgeData.followCloseDistOf(Bridge.store)
        local cur = nil
        pcall(function() cur = self.followCloseSlider:getCurrentValue() end)
        if cur == nil or math.abs(cur - v) > 0.001 then
            self.followSyncing = true
            pcall(function() self.followCloseSlider:setCurrentValue(v, true) end)
            self.followSyncing = false
        end
    end
    if self.followFarSlider ~= nil and not self.followFarDragging and not self.followFarEditing then
        local v = BridgeData.followFarDistOf(Bridge.store)
        local cur = nil
        pcall(function() cur = self.followFarSlider:getCurrentValue() end)
        if cur == nil or math.abs(cur - v) > 0.001 then
            self.followSyncing = true
            pcall(function() self.followFarSlider:setCurrentValue(v, true) end)
            self.followSyncing = false
        end
    end
    if self.followCloseEntry ~= nil and not self.followCloseEditing then
        local text = string.format("%.1f", BridgeData.followCloseDistOf(Bridge.store))
        local cur = nil
        pcall(function() cur = self.followCloseEntry:getText() end)
        if cur ~= text then
            self.followSyncing = true
            pcall(function() self.followCloseEntry:setText(text) end)
            self.followSyncing = false
        end
    end
    if self.followFarEntry ~= nil and not self.followFarEditing then
        local text = string.format("%.1f", BridgeData.followFarDistOf(Bridge.store))
        local cur = nil
        pcall(function() cur = self.followFarEntry:getText() end)
        if cur ~= text then
            self.followSyncing = true
            pcall(function() self.followFarEntry:setText(text) end)
            self.followSyncing = false
        end
    end
end

function BridgeWindowSettings:onFollowCloseDist(value)
    if self.followSyncing then return end
    local v = tonumber(value)
    if v == nil then return end
    self.followCloseDragging = true
    self.followClosePending = v
    if self.followCloseEntry ~= nil and not self.followCloseEditing then
        self.followSyncing = true
        pcall(function() self.followCloseEntry:setText(string.format("%.1f", v)) end)
        self.followSyncing = false
    end
end

function BridgeWindowSettings:onFollowFarDist(value)
    if self.followSyncing then return end
    local v = tonumber(value)
    if v == nil then return end
    self.followFarDragging = true
    self.followFarPending = v
    if self.followFarEntry ~= nil and not self.followFarEditing then
        self.followSyncing = true
        pcall(function() self.followFarEntry:setText(string.format("%.1f", v)) end)
        self.followSyncing = false
    end
end

function BridgeWindowSettings:onFollowDistText(which, entry)
    if entry == nil or self.followSyncing then return end
    if which == "close" then self.followCloseEditing = true else self.followFarEditing = true end
    local n = tonumber(entry:getText())
    if n == nil then return end
    local min = which == "close" and BridgeData.FOLLOW_CLOSE_MIN or BridgeData.FOLLOW_FAR_MIN
    local max = which == "close" and BridgeData.FOLLOW_CLOSE_MAX or BridgeData.FOLLOW_FAR_MAX
    local fallback = which == "close" and BridgeData.DEFAULT_FOLLOW_CLOSE_DIST or BridgeData.DEFAULT_FOLLOW_FAR_DIST
    local v = BridgeData.cleanFollowDist(n, min, max, fallback)
    local slider = which == "close" and self.followCloseSlider or self.followFarSlider
    if slider ~= nil then
        self.followSyncing = true
        pcall(function() slider:setCurrentValue(v, true) end)
        self.followSyncing = false
    end
    if which == "close" then self.followClosePending = v else self.followFarPending = v end
end

function BridgeWindowSettings:commitFollowDistText(which, entry)
    if entry == nil then return end
    if which == "close" then self.followCloseEditing = false else self.followFarEditing = false end
    local n = tonumber(entry:getText())
    if n ~= nil and Bridge ~= nil and type(Bridge.setFollowDist) == "function" then
        Bridge.setFollowDist(which, n)
    end
    self:syncFollowDistUI()
end

function BridgeWindowSettings:onUIScale(combo)
    if combo == nil then return end
    local value = combo:getSelectedData()
    if value == nil then return end
    if BridgeUIScale ~= nil then BridgeUIScale.set(value) end
    BridgeWindow.scalePending = true
end

function BridgeWindowSettings:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end


BridgeInfoSettingsTab = ISPanel:derive("BridgeInfoSettingsTab")

function BridgeInfoSettingsTab.switchHeight()
    return PAD + FONT_S + 6
end

function BridgeInfoSettingsTab.heightFor(width)
    local switchH = BridgeInfoSettingsTab.switchHeight()
    local mode = BridgeWindow ~= nil and BridgeWindow.infoMode or "info"
    local pageH = nil
    if mode == "settings" then
        pageH = BridgeWindow.settingsHeight(width)
    else
        pageH = BridgeWindow.infoHeight()
    end
    if type(pageH) ~= "number" or pageH <= 0 then pageH = BridgeWindow.HEIGHT or 340 end
    return switchH + pageH
end

function BridgeInfoSettingsTab:createChildren()
    ISPanel.createChildren(self)
    local h = FONT_S + 6
    self.btnH = h
    local half = math.max(40, math.floor((self.width - PAD * 3) / 2))
    self.infoBtn = ISButton:new(PAD, PAD, half, h, tr("WindowInfo"), self, BridgeInfoSettingsTab.onModeInfo)
    self.infoBtn:initialise()
    self.infoBtn:instantiate()
    self.infoBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.infoBtn)
    self.settingsBtn = ISButton:new(PAD + half + PAD, PAD, half, h, tr("WindowSettings"), self, BridgeInfoSettingsTab.onModeSettings)
    self.settingsBtn:initialise()
    self.settingsBtn:instantiate()
    self.settingsBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.settingsBtn)

    local switchH = BridgeInfoSettingsTab.switchHeight()
    self.infoPage = BridgeWindowInfo:new(0, switchH, self.width, BridgeWindow.infoHeight())
    self.infoPage:initialise()
    self:addChild(self.infoPage)
    self.mode = (BridgeWindow ~= nil and BridgeWindow.infoMode) or "info"
    self:applyMode()
end

function BridgeInfoSettingsTab:ensureSettingsPage()
    if self.settingsPage ~= nil or BridgeWindowSettings == nil then return end
    local switchH = BridgeInfoSettingsTab.switchHeight()
    self.settingsPage = BridgeWindowSettings:new(0, switchH, self.width, BridgeWindow.settingsHeight(self.width))
    self.settingsPage:initialise()
    self:addChild(self.settingsPage)
end

function BridgeInfoSettingsTab:applyMode()
    if self.mode == "settings" then self:ensureSettingsPage() end
    local settings = self.mode == "settings"
    if self.infoPage ~= nil then self.infoPage:setVisible(not settings) end
    if self.settingsPage ~= nil then self.settingsPage:setVisible(settings) end
    local active = { r = 0.25, g = 0.45, b = 0.75, a = 0.55 }
    local idle = { r = 0.12, g = 0.12, b = 0.12, a = 0.35 }
    if self.infoBtn ~= nil then self.infoBtn.backgroundColor = settings and idle or active end
    if self.settingsBtn ~= nil then self.settingsBtn.backgroundColor = settings and active or idle end
    local switchH = BridgeInfoSettingsTab.switchHeight()
    if self.infoPage ~= nil then
        self.infoPage:setX(0)
        self.infoPage:setY(switchH)
        self.infoPage:setWidth(self.width)
    end
    if self.settingsPage ~= nil then
        self.settingsPage:setX(0)
        self.settingsPage:setY(switchH)
        self.settingsPage:setWidth(self.width)
    end
end

function BridgeInfoSettingsTab:setMode(mode)
    if mode ~= "info" and mode ~= "settings" then return end
    self.mode = mode
    if mode == "settings" then self:ensureSettingsPage() end
    if BridgeWindow ~= nil then BridgeWindow.infoMode = mode end
    self:applyMode()
    if BridgeWindow ~= nil and type(BridgeWindow.contentHeight) == "function" then
        self:applyHeight(BridgeWindow.contentHeight("infosettings", self.width))
    end
end

function BridgeInfoSettingsTab:applyHeight(h)
    self:setHeight(h)
    local switchH = BridgeInfoSettingsTab.switchHeight()
    local pageH = math.max(0, h - switchH)
    if self.infoPage ~= nil then
        if type(self.infoPage.applyHeight) == "function" then
            self.infoPage:applyHeight(pageH)
        else
            self.infoPage:setHeight(pageH)
        end
        self.infoPage:setY(switchH)
    end
    if self.settingsPage ~= nil then
        if type(self.settingsPage.applyHeight) == "function" then
            self.settingsPage:applyHeight(pageH)
        else
            self.settingsPage:setHeight(pageH)
        end
        self.settingsPage:setY(switchH)
    end
end

function BridgeInfoSettingsTab:onModeInfo()
    self:setMode("info")
end

function BridgeInfoSettingsTab:onModeSettings()
    self:setMode("settings")
end

function BridgeInfoSettingsTab:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeWindow.LOOT_TICKS = {
    { key = "lootCorpses", label = "LootCorpses", tip = "LootCorpsesTip" },
    { key = "lootVehicles", label = "LootVehicles", tip = "LootVehiclesTip" },
}

BridgeWindow.LOOT_WEIGHTS = { 0, 1, 2, 5, 10, 15, 20 }

BridgeWindow.HUTCH_FERT_CAPS = { 0, 1, 2, 3, 4, 5 }

BridgeWindow.STORE_ROWS = {
    { left = "storeMatch", right = "storeKeepSeeds" },
    { left = "storeKeepTools", right = "storeKeepLight" },
    { left = "storeKeepMeds" },
}

local LOOT_ROW_PAD = 4

BridgeLootList = ISScrollingListBox:derive("BridgeLootList")

function BridgeLootList:new(x, y, width, height)
    local o = ISScrollingListBox:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.backgroundColor = { r = 0.10, g = 0.13, b = 0.17, a = 0.3 }
    o.borderColor = { r = 1, g = 1, b = 1, a = 0.2 }
    o.drawBorder = true
    o.font = FONT_BODY
    o.fontHgt = getTextManager():getFontHeight(FONT_BODY)
    o.itemheight = math.max(o.fontHgt + LOOT_ROW_PAD * 2, 20)
    return o
end

function BridgeLootList:doDrawItem(y, item, alt)
    if not item.height then item.height = self.itemheight end
    local box = self.fontHgt
    local by = y + (item.height - box) / 2
    self:drawRectBorder(6, by, box, box, 1, 0.6, 0.6, 0.6)
    if item.on then self:drawRect(8, by + 2, box - 4, box - 4, 1, 0.72, 0.86, 0.62) end
    self:drawText(item.text, 6 + box + 8, y + (item.height - self.fontHgt) / 2, 1, 1, 1, 1, self.font)
    return y + item.height
end

function BridgeLootList:onMouseDown(x, y)
    local row = self:rowAt(x, y)
    if row < 1 or row > #self.items then return end
    local item = self.items[row]
    item.on = not item.on
    if type(self.onToggle) == "function" then self.onToggle(item) end
end


BridgeLootSettings = ISPanel:derive("BridgeLootSettings")

function BridgeLootSettings.lootRowPlan(tickLabel, optLabel, optTexts, btnH)
    local gap = 8
    local tickW = btnH + gap + textW(FONT_BODY, tr(tickLabel)) + 10
    local labelW = textW(FONT_BODY, tr(optLabel))
    local comboW = 42
    for i = 1, #optTexts do
        local tw = textW(FONT_BODY, optTexts[i]) + 42
        if tw > comboW then comboW = tw end
    end
    return tickW, labelW, comboW
end

function BridgeLootSettings.lootRowsPlan(weightTexts, fertTexts, btnH)
    local gap = 8
    local tickW1, labelW1, comboW1 = BridgeLootSettings.lootRowPlan("LootCorpses", "LootMaxWeight", weightTexts or {}, btnH)
    local tickW2, labelW2, comboW2 = BridgeLootSettings.lootRowPlan("LootVehicles", "LootHutchFertCap", fertTexts or {}, btnH)
    local tickW = math.max(tickW1, tickW2)
    local comboW = math.max(comboW1, comboW2)
    local comboX = PAD + tickW + gap
    local labelX = comboX + comboW + gap
    return tickW, comboX, labelX, comboW, math.max(labelW1, labelW2)
end

function BridgeLootSettings.storeCellPlan(key, btnH)
    local gap = 8
    return btnH + gap + textW(FONT_BODY, tr(BridgeLootSettings.storeLabel(key))) + 10
end

function BridgeLootSettings.storeRowsPlan(btnH)
    local gap = 8
    local leftW = 0
    local rightW = 0
    for _, row in ipairs(BridgeWindow.STORE_ROWS) do
        if row.right ~= nil then
            local w = BridgeLootSettings.storeCellPlan(row.left, btnH)
            if w > leftW then leftW = w end
            local rw = BridgeLootSettings.storeCellPlan(row.right, btnH)
            if rw > rightW then rightW = rw end
        end
    end
    return leftW, PAD + leftW + gap, rightW
end

function BridgeLootSettings.lootOptionsHeight()
    local fontS = getTextManager():getFontHeight(FONT_BODY)
    local btnH = fontS + 6
    return 2 * (btnH + PAD)
end

function BridgeLootSettings.storeOptionsHeight()
    local fontS = getTextManager():getFontHeight(FONT_BODY)
    local btnH = fontS + 6
    return #BridgeWindow.STORE_ROWS * (btnH + PAD)
end

function BridgeLootSettings.heightFor(width)
    local fontS = getTextManager():getFontHeight(FONT_BODY)
    local btnH = fontS + 6
    local rowH = math.max(fontS + LOOT_ROW_PAD * 2, 20)
    local listH = math.min(#BridgeData.LOOT_CATS * rowH + 4, 260)
    local mode = BridgeWindow.lootMode or "loot"
    local hintKey = mode == "store" and "StorageHint" or "LootHint"
    local _, hintH = BridgeWindow.hintLines(width, hintKey, name())
    local opts = mode == "store" and BridgeLootSettings.storeOptionsHeight() or BridgeLootSettings.lootOptionsHeight()
    return PAD + btnH + PAD + hintH + listH + PAD + opts + PAD
end

function BridgeLootSettings:createChildren()
    ISPanel.createChildren(self)
    local fontS = getTextManager():getFontHeight(FONT_BODY)
    local btnH = fontS + 6
    self.btnH = btnH
    self.mode = BridgeWindow.lootMode or "loot"
    self.hints = {
        loot = { BridgeWindow.hintLines(self.width, "LootHint", name()) },
        store = { BridgeWindow.hintLines(self.width, "StorageHint", name()) },
    }
    self.hints.loot = { lines = self.hints.loot[1], h = self.hints.loot[2] }
    self.hints.store = { lines = self.hints.store[1], h = self.hints.store[2] }
    self.hintH = math.max(self.hints.loot.h, self.hints.store.h)

    local switchY = PAD
    local gap = PAD
    local half = math.max(40, math.floor((self.width - PAD * 3) / 2))
    self.lootBtn = ISButton:new(PAD, switchY, half, btnH, tr("WindowLoot"), self, BridgeLootSettings.onModeLoot)
    self.lootBtn:initialise()
    self.lootBtn:instantiate()
    self.lootBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.lootBtn)
    self.storeBtn = ISButton:new(PAD + half + gap, switchY, half, btnH, tr("WindowStorage"), self, BridgeLootSettings.onModeStore)
    self.storeBtn:initialise()
    self.storeBtn:instantiate()
    self.storeBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.storeBtn)

    local listY = PAD + btnH + PAD + self.hintH
    local rowH = math.max(fontS + LOOT_ROW_PAD * 2, 20)
    local listH = math.min(#BridgeData.LOOT_CATS * rowH + 4, 260)
    self.list = BridgeLootList:new(PAD, listY, self.width - PAD * 2, listH)
    self.list:initialise()
    self.list:instantiate()
    self.list.onToggle = function(item) self:onToggleCat(item) end
    self:addChild(self.list)

    local ty = listY + listH + PAD
    self.lootTicks = {}
    for i, entry in ipairs(BridgeWindow.LOOT_TICKS) do
        local tick = ISTickBox:new(PAD, ty, self.width - PAD * 2, btnH, "", self, BridgeLootSettings.onTick, entry.key)
        tick:initialise()
        tick:instantiate()
        tick:addOption(tr(entry.label))
        tick.tooltip = tr(entry.tip)
        self:addChild(tick)
        self.lootTicks[i] = tick
        ty = ty + btnH + PAD
    end
    self.weightTexts = {}
    self.weightCombo = ISComboBox:new(PAD, ty, self.width - PAD * 2, btnH, self, BridgeLootSettings.onWeight)
    self.weightCombo:initialise()
    for _, wv in ipairs(BridgeWindow.LOOT_WEIGHTS) do
        local label
        if wv <= 0 then label = tr("LootMaxWeightOff") else label = string.format("%g", wv) end
        self.weightTexts[#self.weightTexts + 1] = label
        self.weightCombo:addOptionWithData(label, wv)
    end
    self:addChild(self.weightCombo)

    self.fertTexts = {}
    self.fertCapCombo = ISComboBox:new(PAD, ty, self.width - PAD * 2, btnH, self, BridgeLootSettings.onHutchFertCap)
    self.fertCapCombo:initialise()
    for _, capValue in ipairs(BridgeWindow.HUTCH_FERT_CAPS) do
        local label = tostring(capValue)
        self.fertTexts[#self.fertTexts + 1] = label
        self.fertCapCombo:addOptionWithData(label, capValue, tr("LootHutchFertCapTip"))
    end
    self:addChild(self.fertCapCombo)

    ty = listY + listH + PAD
    self.storeTicks = {}
    for _, entry in ipairs(BridgeWindow.STORE_TICKS) do
        local tick = ISTickBox:new(PAD, ty, self.width - PAD * 2, btnH, "", self, BridgeLootSettings.onTick, entry.key)
        tick:initialise()
        tick:instantiate()
        tick:addOption(tr(entry.label))
        tick.tooltip = tr(entry.tip)
        self:addChild(tick)
        self.storeTicks[entry.key] = tick
    end

    self:applyMode()
    self:applyHeight(self.height)
end

function BridgeLootSettings.storeLabel(key)
    for _, entry in ipairs(BridgeWindow.STORE_TICKS) do
        if entry.key == key then return entry.label end
    end
    return key
end

function BridgeLootSettings:layoutOptionRows(ty, btnH)
    local rows = {
        { tick = (self.lootTicks or {})[1], combo = self.weightCombo },
        { tick = (self.lootTicks or {})[2], combo = self.fertCapCombo },
    }
    local tickW, comboX, labelX, comboW = BridgeLootSettings.lootRowsPlan(self.weightTexts or {}, self.fertTexts or {}, btnH)
    for i = 1, #rows do
        local row = rows[i]
        if row.tick ~= nil and row.combo ~= nil then
            local y = ty + (i - 1) * (btnH + PAD)
            row.tick:setX(PAD)
            row.tick:setY(y)
            row.tick:setWidth(tickW)
            row.combo:setX(comboX)
            row.combo:setY(y)
            row.combo:setWidth(comboW)
            if i == 1 then
                self.weightLabelX, self.weightLabelY = labelX, y
            else
                self.fertLabelX, self.fertLabelY = labelX, y
            end
        end
    end
end

function BridgeLootSettings:applyMode()
    local store = self.mode == "store"
    for _, tick in ipairs(self.lootTicks or {}) do tick:setVisible(not store) end
    for _, entry in ipairs(BridgeWindow.STORE_TICKS) do
        local tick = (self.storeTicks or {})[entry.key]
        if tick ~= nil then tick:setVisible(store) end
    end
    if self.weightCombo ~= nil then self.weightCombo:setVisible(not store) end
    if self.fertCapCombo ~= nil then self.fertCapCombo:setVisible(not store) end
    local active = { r = 0.25, g = 0.45, b = 0.75, a = 0.55 }
    local idle = { r = 0.12, g = 0.12, b = 0.12, a = 0.35 }
    if self.lootBtn ~= nil then self.lootBtn.backgroundColor = store and idle or active end
    if self.storeBtn ~= nil then self.storeBtn.backgroundColor = store and active or idle end
    self:refresh()
end

function BridgeLootSettings:setMode(mode)
    if mode ~= "loot" and mode ~= "store" then return end
    self.mode = mode
    BridgeWindow.lootMode = mode
    self:applyMode()
    if BridgeWindow ~= nil and type(BridgeWindow.contentHeight) == "function" then
        self:applyHeight(BridgeWindow.contentHeight("loot", self.width))
    end
end

function BridgeLootSettings:onModeLoot()
    self:setMode("loot")
end

function BridgeLootSettings:onModeStore()
    self:setMode("store")
end

function BridgeLootSettings:refresh()
    local list = self.list
    if list == nil or Bridge == nil or Bridge.store == nil then return end
    local keep = list.selected
    local store = self.mode == "store"
    list.items = {}
    list.count = 0
    list:setScrollHeight(0)
    for _, entry in ipairs(BridgeData.LOOT_CATS) do
        local on = true
        if store then
            pcall(function() on = BridgeData.storeCatOn(Bridge.store, entry.id) end)
        else
            pcall(function() on = BridgeData.lootCatOn(Bridge.store, entry.id) end)
        end
        local item = list:addItem(tr(entry.label), nil)
        item.id = entry.id
        item.on = on
        item.height = list.itemheight
    end
    if keep == nil or keep < 1 or keep > #list.items then keep = 1 end
    list.selected = keep
end

function BridgeLootSettings:prerender()
    ISPanel.prerender(self)
    if Bridge == nil or Bridge.store == nil then return end
    for i, entry in ipairs(BridgeWindow.LOOT_TICKS) do
        local want = BridgeData.lootOption(Bridge.store, entry.key)
        if self.lootTicks[i] ~= nil and self.lootTicks[i]:isSelected(1) ~= want then
            self.lootTicks[i]:setSelected(1, want)
        end
    end
    for i, entry in ipairs(BridgeWindow.STORE_TICKS) do
        local want = BridgeData.optionOf(Bridge.store, entry.key)
        local tick = (self.storeTicks or {})[entry.key]
        if tick ~= nil and tick:isSelected(1) ~= want then
            tick:setSelected(1, want)
        end
    end
    if self.weightCombo ~= nil then
        local w = BridgeData.lootMaxWeight(Bridge.store)
        if self.weightCombo:getSelectedData() ~= w then self.weightCombo:selectData(w) end
    end
    if self.fertCapCombo ~= nil then
        local capValue = BridgeData.hutchFertCap(Bridge.store)
        if self.fertCapCombo:getSelectedData() ~= capValue then self.fertCapCombo:selectData(capValue) end
    end
end

function BridgeLootSettings:render()
    if Bridge == nil or Bridge.store == nil then return end
    local hint = self.hints ~= nil and self.hints[self.mode] or nil
    local y = PAD + (self.btnH or 0) + PAD
    for _, line in ipairs((hint ~= nil and hint.lines) or {}) do
        self:drawText(line, PAD, y, 0.75, 0.75, 0.75, 1, FONT_BODY)
        y = y + getTextManager():getFontHeight(FONT_BODY) + 2
    end
    if self.mode ~= "store" then
        local fontS = getTextManager():getFontHeight(FONT_BODY)
        local dy = ((self.btnH or (fontS + 6)) - fontS) / 2
        if self.weightLabelX ~= nil and self.weightLabelY ~= nil then
            self:drawText(tr("LootMaxWeight"), self.weightLabelX, self.weightLabelY + dy, 0.7, 0.7, 0.7, 1, FONT_BODY)
        end
        if self.fertLabelX ~= nil and self.fertLabelY ~= nil then
            self:drawText(tr("LootHutchFertCap"), self.fertLabelX, self.fertLabelY + dy, 0.7, 0.7, 0.7, 1, FONT_BODY)
        end
    end
end

function BridgeLootSettings:onToggleCat(item)
    if item == nil or Bridge == nil then return end
    if self.mode == "store" then
        if type(Bridge.setStoreCat) == "function" then Bridge.setStoreCat(item.id, item.on == true) end
    elseif type(Bridge.setLootCat) == "function" then
        Bridge.setLootCat(item.id, item.on == true)
    end
end

function BridgeLootSettings:onTick(index, selected, key)
    if Bridge == nil then return end
    if key ~= nil and string.sub(tostring(key), 1, 5) == "store" then
        if type(Bridge.setOption) == "function" then Bridge.setOption(key, selected == true) end
    elseif type(Bridge.setLootOption) == "function" then
        Bridge.setLootOption(key, selected == true)
    end
end

function BridgeLootSettings:onWeight(combo)
    if combo == nil then return end
    local w = combo:getSelectedData()
    if w ~= nil and Bridge ~= nil and type(Bridge.setLootMaxWeight) == "function" then Bridge.setLootMaxWeight(w) end
end

function BridgeLootSettings:onHutchFertCap(combo)
    if combo == nil then return end
    local v = combo:getSelectedData()
    if v ~= nil and Bridge ~= nil and type(Bridge.setHutchFertCap) == "function" then Bridge.setHutchFertCap(v) end
end

function BridgeLootSettings:applyHeight(h)
    self:setHeight(h)
    local fontS = getTextManager():getFontHeight(FONT_BODY)
    local btnH = self.btnH or (fontS + 6)
    local lootLines, lootH = BridgeWindow.hintLines(self.width, "LootHint", name())
    local storeLines, storeH = BridgeWindow.hintLines(self.width, "StorageHint", name())
    self.hints = { loot = { lines = lootLines, h = lootH }, store = { lines = storeLines, h = storeH } }
    local store = self.mode == "store"
    self.hintH = store and storeH or lootH
    local optsH = store and BridgeLootSettings.storeOptionsHeight() or BridgeLootSettings.lootOptionsHeight()
    local listH = h - PAD - btnH - PAD - self.hintH - PAD - optsH - PAD
    if listH < 0 then listH = 0 end
    local listY = PAD + btnH + PAD + self.hintH
    if self.list ~= nil then
        self.list:setY(listY)
        self.list:setHeight(listH)
    end
    local ty = listY + listH + PAD
    if store then
        local leftW, rightX, rightW = BridgeLootSettings.storeRowsPlan(btnH)
        for i, row in ipairs(BridgeWindow.STORE_ROWS) do
            local y = ty + (i - 1) * (btnH + PAD)
            if row.right ~= nil then
                local leftTick = (self.storeTicks or {})[row.left]
                local rightTick = (self.storeTicks or {})[row.right]
                if leftTick ~= nil then
                    leftTick:setX(PAD)
                    leftTick:setY(y)
                    leftTick:setWidth(leftW)
                end
                if rightTick ~= nil then
                    rightTick:setX(rightX)
                    rightTick:setY(y)
                    rightTick:setWidth(rightW)
                end
            else
                local tick = (self.storeTicks or {})[row.left]
                if tick ~= nil then
                    tick:setX(PAD)
                    tick:setY(y)
                    tick:setWidth(self.width - PAD * 2)
                end
            end
        end
    else
        self:layoutOptionRows(ty, btnH)
    end
end

function BridgeLootSettings:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end






BridgeWindow.STORE_TICKS = {
    { key = "storeMatch", label = "StoreMatch", tip = "StoreMatchTip" },
    { key = "storeKeepTools", label = "StoreKeepTools", tip = "StoreKeepToolsTip" },
    { key = "storeKeepMeds", label = "StoreKeepMeds", tip = "StoreKeepMedsTip" },
    { key = "storeKeepLight", label = "StoreKeepLight", tip = "StoreKeepLightTip" },
    { key = "storeKeepSeeds", label = "StoreKeepSeeds", tip = "StoreKeepSeedsTip" },
}

BridgeWindow.STATSMENU_ENABLE = 1


BridgeWindow.SKILLS = {
    { category = "IGUI_perks_Combat", rows = {
        { perk = "Axe" },
        { perk = "Blunt" },
        { perk = "SmallBlunt" },
        { perk = "LongBlade" },
        { perk = "SmallBlade" },
        { perk = "Spear" },
        { perk = "Maintenance" },
        { perk = "Aiming" },
        { perk = "Reloading" },
    }},
    { category = "IGUI_perks_Survivalist", rows = {
        { perk = "Doctor" },
        { perk = "Agriculture" },
        { perk = "Husbandry" },
    }},
    { category = "IGUI_perks_PhysicalCategory", rows = {
        { perk = "Strength" },
        { perk = "Fitness" },
    }},
}

local function skillUnit() return math.max(6, math.floor((FONT_S + 6) / 2)) end
local function skillRowH() return math.max(skillUnit() + 6, FONT_S + 6) end

local function gameText(key, fallback)
    local text = nil
    pcall(function() text = getTextOrNull(key) end)
    if text == nil or text == "" then return fallback or key end
    return text
end

function BridgeWindow.skillLabel(perk)
    return gameText("IGUI_perks_" .. perk, perk)
end



local function skillLevel(perk)
    if BridgeSkills ~= nil and BridgeSkills.level ~= nil then return BridgeSkills.level(perk) end
    return 0
end

local function skillProgress(perk)
    if BridgeSkills ~= nil and BridgeSkills.progress ~= nil then return BridgeSkills.progress(perk) end
    return 0
end


local function skillXp(perk)
    if BridgeSkills ~= nil and BridgeSkills.get ~= nil then return BridgeSkills.get(perk) end
    return 0
end

local function skillTotalForNext(perk)
    if BridgeSkills == nil or BridgeSkills.perkOf == nil or BridgeSkills.level == nil then return 0 end
    local p = BridgeSkills.perkOf(perk)
    if p == nil then return 0 end
    local lvl = BridgeSkills.level(perk)
    if lvl >= 10 then return 0 end
    local total = 0
    pcall(function() total = p:getTotalXpForLevel(lvl + 1) end)
    return total or 0
end


local GLOW_TICKS = 180
local SKILL_TICKS = 15
local function skillGlow(perk)
    if BridgeSkills == nil or BridgeSkills.lastLevelUp == nil then return 0 end
    local lu = BridgeSkills.lastLevelUp
    if lu.perk ~= perk then return 0 end
    local age = (Bridge.time or 0) - (lu.tick or 0)
    if age < 0 or age >= GLOW_TICKS then return 0 end
    return 1 - (age / GLOW_TICKS)
end

function BridgeWindow.skillsHeight(width)
    local _, hintH = BridgeWindow.hintLines(width, "SkillsHint", name())
    local h = PAD + hintH
    local groups = BridgeWindow.SKILLS or {}
    for gi, group in ipairs(groups) do
        h = h + PAD + FONT_M + 2 + PAD + #group.rows * skillRowH() + PAD
        if gi < #groups then h = h + PAD end
    end
    return h
end

function BridgeWindow.skillsPageHeight(width)
    local _, hintH = BridgeWindow.hintLines(width, "SkillsHint", name())
    local cap = 260
    if BridgeHomeChoresTab ~= nil and type(BridgeHomeChoresTab.heightFor) == "function" then
        local choresH = BridgeHomeChoresTab.heightFor(width)
        if type(choresH) == "number" and choresH > 0 then
            cap = math.max(cap, choresH - PAD - hintH)
        end
    end
    local listH = math.min(BridgeWindow.skillsListHeight(), cap)
    return PAD + hintH + listH
end

function BridgeWindow.skillsListHeight()
    local rowH = skillRowH()
    local headerH = PAD + FONT_M + 2 + PAD
    local n = 0
    local groups = BridgeWindow.SKILLS or {}
    for gi, group in ipairs(groups) do
        n = n + headerH + #group.rows * rowH + PAD
        if gi < #groups then n = n + PAD end
    end
    return n
end

function BridgeWindow.skillsWidth()
    local labelW = 0
    for _, group in ipairs(BridgeWindow.SKILLS) do
        for _, row in ipairs(group.rows) do
            labelW = math.max(labelW, textW(FONT_BODY, BridgeWindow.skillLabel(row.perk)))
        end
    end
    return PAD * 5 + labelW + (10 * skillUnit() + 9 * SKILL_GAP) + 32
end


BridgeSkillList = ISScrollingListBox:derive("BridgeSkillList")

function BridgeSkillList:new(x, y, width, height)
    local o = ISScrollingListBox:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    o.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    o.drawBorder = false
    o.font = FONT_BODY
    o.fontHgt = getTextManager():getFontHeight(FONT_BODY)
    o.itemheight = skillRowH()
    o.selected = -1
    o.unit = skillUnit()
    o.barX = PAD
    o.barW = 10 * o.unit + 9 * SKILL_GAP
    return o
end

function BridgeSkillList:onMouseDown(x, y)
    return
end

function BridgeSkillList:onMouseMove(dx, dy)
    if self:isMouseOverScrollBar() then
        if self.page ~= nil then self.page:removeTooltip() end
        return
    end
    self.mouseoverselected = self:rowAt(self:getMouseX(), self:getMouseY())
    if self.page ~= nil then self.page:onHoverItem(self.items[self.mouseoverselected]) end
end

function BridgeSkillList:onMouseMoveOutside(x, y)
    self.mouseoverselected = -1
    if self.page ~= nil then self.page:removeTooltip() end
end

function BridgeSkillList:drawBar(x, y, level, xp)
    for i = 1, 10 do
        local ux = x + (i - 1) * (self.unit + SKILL_GAP)
        if i <= level then
            self:drawRect(ux, y, self.unit, self.unit, 1, 1, 0.89, 0.38)
            self:drawRectBorder(ux, y, self.unit, self.unit, 1, 1, 0.89, 0.38)
        elseif i == level + 1 then
            self:drawRectBorder(ux, y, self.unit, self.unit, 1, 0.4, 0.4, 0.4)
            local w = math.floor(self.unit * math.max(0, math.min(1, xp or 0)))
            if w > 0 then self:drawRect(ux, y, w, self.unit, 0.35, 1, 0.89, 0.38) end
        else
            self:drawRectBorder(ux, y, self.unit, self.unit, 1, 0.2, 0.2, 0.2)
        end
    end
end

function BridgeSkillList:doDrawItem(y, item, alt)
    if not item.height then item.height = self.itemheight end
    if item.height <= 0 then return y + item.height end
    if (y + self:getYScroll() + item.height < 0) or (y + self:getYScroll() >= self.height) then
        return y + item.height
    end
    if item.kind == "header" then
        local cardX = PAD
        local cardW = self.width - PAD * 2
        self:drawRect(cardX, y, cardW, item.height, 1, 0.16, 0.20, 0.25)
        self:drawRectBorder(cardX, y, cardW, item.height, 1, 0.25, 0.30, 0.36)
        self:drawText(item.text, PAD * 2, y + PAD, 1, 1, 1, 1, FONT_HEAD)
        self:drawRect(PAD * 2, y + PAD + FONT_M + 2, self.width - PAD * 4, 1, 1, 0.30, 0.35, 0.40)
        return y + item.height
    end
    if item.kind == "row" then
        local cardX = PAD
        local cardW = self.width - PAD * 2
        local bodyH = item.height
        local rowH = item.rowH or item.height
        self:drawRect(cardX, y, cardW, bodyH, 0.4, 0.10, 0.13, 0.17)
        self:drawRect(cardX, y, 1, bodyH, 0.55, 0.25, 0.30, 0.36)
        self:drawRect(cardX + cardW - 1, y, 1, bodyH, 0.55, 0.25, 0.30, 0.36)
        if item.lastRow then
            self:drawRect(cardX, y + bodyH - 1, cardW, 1, 0.55, 0.25, 0.30, 0.36)
        end
        local contentX = PAD * 2
        local glow = skillGlow(item.perk)
        if glow > 0 then
            self:drawRect(contentX - 2, y, self.width - contentX * 2 + 4, rowH, glow * 0.45, 1, 0.89, 0.38)
        end
        local ty = y + (rowH - FONT_S) / 2
        self:drawText(item.label, contentX, ty, 1, 1, 1, 1, FONT_BODY)
        self:drawBar(self.barX, y + (rowH - self.unit) / 2, item.level or 0, item.prog or 0)
        if item.bookMult ~= nil and item.bookMult > 1 then
            local bx = self.barX + self.barW + PAD
            self:drawText("x" .. string.format("%.1f", item.bookMult), bx, ty, 1, 0.89, 0.38, 1, FONT_BODY)
        end
        return y + item.height
    end
    return y + item.height
end

BridgeWindowSkills = ISPanel:derive("BridgeWindowSkills")

function BridgeWindowSkills:createChildren()
    ISPanel.createChildren(self)
    self.unit = skillUnit()
    self.rowH = skillRowH()
    self.hintLines, self.hintH = BridgeWindow.hintLines(self.width, "SkillsHint", name())
    self.labels = {}
    self.labelW = 0
    for _, group in ipairs(BridgeWindow.SKILLS) do
        for _, row in ipairs(group.rows) do
            local label = BridgeWindow.skillLabel(row.perk)
            self.labels[row.perk] = label
            self.labelW = math.max(self.labelW, textW(FONT_BODY, label))
        end
    end
    self.barX = PAD * 3 + self.labelW
    self.barW = 10 * self.unit + 9 * SKILL_GAP
    self.skillSrc = nil
    self.skillAt = 0
    self.rowItems = {}
    self.list = BridgeSkillList:new(0, 0, self.width, self.height)
    self.list:initialise()
    self.list:instantiate()
    self.list.page = self
    self.list.unit = self.unit
    self.list.barX = self.barX
    self.list.barW = self.barW
    self.list.itemheight = self.rowH
    self.list.selected = -1
    self:addChild(self.list)
    self:rebuildList()
    self:applyHeight(self.height)
end

function BridgeWindowSkills:rebuildList()
    local list = self.list
    if list == nil then return end
    list.items = {}
    list.count = 0
    list.selected = -1
    self.rowItems = {}
    local headerH = PAD + FONT_M + 2 + PAD
    local rowH = self.rowH or skillRowH()
    local groups = BridgeWindow.SKILLS
    for gi, group in ipairs(groups) do
        local header = list:addItem(gameText(group.category, group.category), nil)
        header.kind = "header"
        header.height = headerH
        header.rowCount = #group.rows
        header.index = #list.items
        for ri, row in ipairs(group.rows) do
            local item = list:addItem(self.labels[row.perk] or BridgeWindow.skillLabel(row.perk), nil)
            item.kind = "row"
            item.perk = row.perk
            item.label = item.text
            item.rowH = rowH
            item.lastRow = ri == #group.rows
            item.height = rowH + (item.lastRow and PAD or 0)
            item.level = skillLevel(row.perk)
            item.prog = skillProgress(row.perk)
            local bm = nil
            if BridgeSkills ~= nil and type(BridgeSkills.bookMult) == "function" then
                pcall(function() bm = BridgeSkills.bookMult(row.perk) end)
            end
            item.bookMult = bm ~= nil and tonumber(bm.m) or nil
            item.bookMax = bm ~= nil and tonumber(bm.max) or nil
            item.index = #list.items
            self.rowItems[row.perk] = item
        end
        if gi < #groups then
            local space = list:addItem("", nil)
            space.kind = "space"
            space.height = PAD
            space.index = #list.items
        end
    end
    list:setScrollHeight(0)
end

function BridgeWindowSkills:refreshValues()
    local store = Bridge ~= nil and Bridge.store or nil
    local now = Bridge ~= nil and (Bridge.time or 0) or 0
    if store == self.skillSrc and now < self.skillAt then return end
    for perk, item in pairs(self.rowItems or {}) do
        item.level = skillLevel(perk)
        item.prog = skillProgress(perk)
        local bm = nil
        if BridgeSkills ~= nil and type(BridgeSkills.bookMult) == "function" then
            pcall(function() bm = BridgeSkills.bookMult(perk) end)
        end
        item.bookMult = bm ~= nil and tonumber(bm.m) or nil
        item.bookMax = bm ~= nil and tonumber(bm.max) or nil
    end
    self.skillSrc = store
    self.skillAt = now + SKILL_TICKS
end

function BridgeWindowSkills:applyHeight(h)
    self:setHeight(h)
    self.hintLines, self.hintH = BridgeWindow.hintLines(self.width, "SkillsHint", name())
    local listY = PAD + (self.hintH or 0)
    local listH = h - listY
    if listH < 0 then listH = 0 end
    if self.list ~= nil then
        self.list:setX(0)
        self.list:setY(listY)
        self.list:setWidth(self.width)
        self.list:setHeight(listH)
        if self.list.vscroll ~= nil then
            self.list.vscroll:setX(self.list:getWidth() - 16)
            self.list.vscroll:setHeight(self.list:getHeight())
        end
    end
end

function BridgeWindowSkills:prerender()
    local unit = skillUnit()
    local rowH = skillRowH()
    if unit ~= self.unit or rowH ~= self.rowH then
        self.unit = unit
        self.rowH = rowH
        self.barW = 10 * unit + 9 * SKILL_GAP
        if self.list ~= nil then
            self.list.unit = unit
            self.list.barW = self.barW
            self.list.itemheight = rowH
            for _, item in ipairs(self.list.items) do
                if item.kind == "row" then
                    item.rowH = rowH
                    item.height = rowH + (item.lastRow and PAD or 0)
                elseif item.kind == "header" then
                    item.height = PAD + FONT_M + 2 + PAD
                elseif item.kind == "space" then
                    item.height = PAD
                end
            end
        end
    end
    self:refreshValues()
    ISPanel.prerender(self)
end

function BridgeWindowSkills:render()
    local y = PAD
    for _, line in ipairs(self.hintLines or {}) do
        self:drawText(line, PAD, y, 0.75, 0.75, 0.75, 1, FONT_BODY)
        y = y + getTextManager():getFontHeight(FONT_BODY) + 2
    end
end

function BridgeWindowSkills:removeTooltip()
    self.tooltipPerk = nil
    if self.tooltip ~= nil then
        self.tooltip:setVisible(false)
        self.tooltip:removeFromUIManager()
        self.tooltip = nil
    end
end

function BridgeWindowSkills:showTooltip(perk, lvl)
    local item = self.rowItems ~= nil and self.rowItems[perk] or nil
    local cur = item ~= nil and (item.level or 0) or skillLevel(perk)
    local prog = item ~= nil and (item.prog or 0) or skillProgress(perk)
    local stamp = math.floor((Bridge ~= nil and (Bridge.time or 0) or 0) / SKILL_TICKS)
    if self.tooltip ~= nil and self.tooltipPerk == perk and self.tooltipLevel == lvl
        and self.tooltipCur == cur and self.tooltipProg == prog and self.tooltipStamp == stamp then
        return
    end
    self.tooltipPerk = perk
    self.tooltipLevel = lvl
    self.tooltipCur = cur
    self.tooltipProg = prog
    self.tooltipStamp = stamp
    local label = BridgeWindow.skillLabel(perk)
    local msg = label .. " " .. gameText("IGUI_XP_level", "level") .. " " .. (lvl + 1)
    if lvl < cur then
        msg = msg .. " <LINE> " .. gameText("IGUI_XP_UnLocked", "Unlocked")
    elseif lvl == cur then
        local need = skillTotalForNext(perk)
        if need > 0 then
            msg = msg .. " <LINE> " .. string.format("%.0f / %.0f XP  (%.0f%%)",
                skillXp(perk), need, skillProgress(perk) * 100)
        else
            msg = msg .. " <LINE> " .. string.format("%.0f XP", skillXp(perk))
        end
    else
        msg = msg .. " <LINE> " .. gameText("IGUI_XP_Locked", "Locked")
    end
    local bm = nil
    if BridgeSkills ~= nil and type(BridgeSkills.bookMult) == "function" then
        pcall(function() bm = BridgeSkills.bookMult(perk) end)
    end
    if bm ~= nil and tonumber(bm.m) ~= nil and tonumber(bm.m) > 1 then
        msg = msg .. " <LINE> " .. getText("IGUI_NotAlone_SkillsBookBoost",
            string.format("%.1f", tonumber(bm.m)), tostring(bm.max or 10))
    end
    local desc = gameText("IGUI_perks_" .. label .. "_Description", "")
    if desc ~= "" then msg = msg .. " <LINE><LINE> " .. desc end
    if self.tooltip == nil then
        self.tooltip = ISToolTip:new()
        self.tooltip:initialise()
        self.tooltip:addToUIManager()
        self.tooltip:setOwner(self)
    end
    self.tooltip.description = msg
end

function BridgeWindowSkills:onHoverItem(item)
    if item == nil or item.kind ~= "row" then
        self:removeTooltip()
        return
    end
    local list = self.list
    if list == nil then return end
    local mx = list:getMouseX()
    if mx < list.barX or mx >= list.barX + list.barW then
        self:removeTooltip()
        return
    end
    local unit = list.unit or skillUnit()
    local idx = math.floor((mx - list.barX) / (unit + SKILL_GAP))
    if idx < 0 or idx > 9 then
        self:removeTooltip()
        return
    end
    self:showTooltip(item.perk, idx)
    if self.tooltip ~= nil then
        local rowY = list:getAbsoluteY() + list:topOfItem(item.index) + list:getYScroll() + item.height + 4
        self.tooltip:setDesiredPosition(list:getAbsoluteX() + list.barX, rowY)
    end
end

function BridgeWindowSkills:onMouseMoveOutside(dx, dy)
    self:removeTooltip()
end

function BridgeWindowSkills:setVisible(visible)
    if not visible then self:removeTooltip() end
    ISPanel.setVisible(self, visible)
end

function BridgeWindowSkills:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeWindowMain = ISCollapsableWindow:derive("BridgeWindowMain")

function BridgeWindowMain.renderTabs(panel)
    local inset = 1
    local gap = 1
    local x = inset + (panel.scrollX or 0)
    local font = panel.tabFont
    local zoom = panel.tabZoom or 1.25
    local textY = math.floor((panel.tabHeight - getTextManager():getFontHeight(font) * zoom) / 2)
    panel:drawRect(0, panel.tabHeight, panel.width, panel.height - panel.tabHeight, 0, 0, 0, 0)
    for _, viewObject in ipairs(panel.viewList) do
        local tabWidth = panel.equalTabWidth and panel.maxLength or viewObject.tabWidth
        local active = panel.activeView ~= nil and viewObject.id == panel.activeView.id
        if active then
            panel:drawRect(x, 0, tabWidth, panel.tabHeight - 1, 1, 0.22, 0.34, 0.48)
            panel:drawRectBorder(x, 0, tabWidth, panel.tabHeight - 1, 1, 0.35, 0.50, 0.65)
        else
            panel:drawRect(x, 0, tabWidth, panel.tabHeight - 1, 1, 0.12, 0.16, 0.20)
            panel:drawRectBorder(x, 0, tabWidth, panel.tabHeight - 1, 1, 0.20, 0.25, 0.30)
        end
        local tw = getTextManager():MeasureStringX(font, viewObject.name) * zoom
        panel:drawTextZoomed(viewObject.name, x + (tabWidth - tw) / 2, textY, zoom, 1, 1, 1, 1, font)
        x = x + tabWidth + gap
    end
end

function BridgeWindow.styleControls(element)
    if element == nil then return end
    local children = nil
    pcall(function() children = element:getChildren() end)
    if children == nil then return end
    for _, child in ipairs(children) do
        local isCombo = child.getSelectedData ~= nil and child.addOptionWithData ~= nil
        local isButton = child.setTitle ~= nil and child.setImage ~= nil
            and type(child.title) == "string" and child.title ~= ""
        if isCombo then
            child.backgroundColor = { r = 0.10, g = 0.13, b = 0.17, a = 0.95 }
            child.backgroundColorMouseOver = { r = 0.16, g = 0.20, b = 0.24, a = 1 }
            child.borderColor = { r = 0.30, g = 0.36, b = 0.42, a = 0.9 }
            child.textColor = { r = 1, g = 1, b = 1, a = 1 }
        elseif isButton then
            child.backgroundColor = { r = 0.16, g = 0.20, b = 0.24, a = 0.85 }
            child.borderColor = { r = 0.30, g = 0.36, b = 0.42, a = 0.9 }
            child.textColor = { r = 1, g = 1, b = 1, a = 1 }
        end
        BridgeWindow.styleControls(child)
    end
end

function BridgeWindowMain:styleControls(element)
    BridgeWindow.styleControls(element)
end

function BridgeWindowMain:styleInfoButtons()
    local info = self.info
    if info == nil then return end
    if info.appearBtn ~= nil then
        info.appearBtn.backgroundColor = { r = 0.18, g = 0.34, b = 0.30, a = 0.85 }
        info.appearBtn.borderColor = { r = 0.35, g = 0.58, b = 0.50, a = 0.9 }
        info.appearBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    end
    if info.exerBtn ~= nil then
        info.exerBtn.backgroundColor = { r = 0.20, g = 0.32, b = 0.45, a = 0.85 }
        info.exerBtn.borderColor = { r = 0.35, g = 0.50, b = 0.65, a = 0.9 }
        info.exerBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    end
    if info.callBtn ~= nil then
        info.callBtn.backgroundColor = { r = 0.42, g = 0.12, b = 0.12, a = 0.85 }
        info.callBtn.borderColor = { r = 0.65, g = 0.25, b = 0.25, a = 0.9 }
        info.callBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    end
    if info.newsBtn ~= nil then
        info.newsBtn.backgroundColor = { r = 0, g = 0, b = 0, a = 0.85 }
        info.newsBtn.borderColor = { r = 0.20, g = 0.20, b = 0.20, a = 0.9 }
        info.newsBtn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    end
end

function BridgeWindowMain:onBugReport()
    if BridgeReport ~= nil and type(BridgeReport.openWindow) == "function" then
        BridgeReport.openWindow()
    end
end

BridgeReportWindow = ISCollapsableWindow:derive("BridgeReportWindow")

function BridgeReportWindow:applyScaleRevision()
    if BridgeWindow ~= nil and type(BridgeWindow.refreshFonts) == "function" then
        BridgeWindow.refreshFonts()
    end
    local S = 1
    if BridgeWindow ~= nil and type(BridgeWindow.uiScale) == "function" then
        S = BridgeWindow.uiScale()
    elseif BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        S = BridgeUIScale.effectiveFor(520, 420)
    end
    local w = math.floor(520 * S + 0.5)
    self:setWidth(w)
    if self.tab ~= nil then
        self:removeChild(self.tab)
        self.tab = nil
    end
    local tab = BridgeReportTab:new(0, self:titleBarHeight(), w, BridgeReportTab.heightFor(w))
    tab:initialise()
    self:addChild(tab)
    self.tab = tab
    self:setHeight(self:titleBarHeight() + BridgeReportTab.heightFor(w) + self:resizeWidgetHeight())
    self.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
end

function BridgeReportWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:applyScaleRevision()
end

function BridgeReportWindow:prerender()
    local rev = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    if self.uiRevision ~= rev then
        self:applyScaleRevision()
    end
    ISCollapsableWindow.prerender(self)
end

function BridgeReportWindow:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if BridgeReport.window == self then BridgeReport.window = nil end
end

function BridgeReportWindow:new(x, y, width, height)
    local o = ISCollapsableWindow:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.title = tr("WindowReport")
    o:setResizable(false)
    o.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    return o
end

function BridgeReport.openWindow()
    if BridgeReport.window ~= nil then
        BridgeReport.window:close()
        BridgeReport.window = nil
    end
    local S = 1
    if BridgeWindow ~= nil and type(BridgeWindow.uiScale) == "function" then
        S = BridgeWindow.uiScale()
    elseif BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        S = BridgeUIScale.effectiveFor(520, 420)
    end
    local w = math.floor(520 * S + 0.5)
    local win = BridgeReportWindow:new(100, 100, w, 100)
    win:initialise()
    win:addToUIManager()
    BridgeReport.window = win
end

function BridgeWindowMain:buildPages()
    local th = self:titleBarHeight()
    local rh = self:resizeWidgetHeight()
    self.panel = ISTabPanel:new(0, th, self.width, self.height - th - rh)
    self.panel:initialise()
    self.panel.tabPadX = PAD
    self.panel.equalTabWidth = false
    self.panel.tabFont = UIFont.Small
    self.panel.tabZoom = 1.25
    self.panel.tabHeight = math.floor(getTextManager():getFontHeight(self.panel.tabFont) * self.panel.tabZoom)
    self.panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.panel.borderColor = { r = 0.25, g = 0.30, b = 0.36, a = 0.9 }
    self.panel.target = self
    self.panel.onActivateView = function(target)
        if target ~= nil and target.fitHeight ~= nil then target:fitHeight() end
    end
    self.panel.render = BridgeWindowMain.renderTabs
    self:addChild(self.panel)
    local function page(kind, ctor)
        local h = BridgeWindow.contentHeight(kind, self.width)
        local view = ctor(0, self.panel.tabHeight, self.width, h)
        view:initialise()
        return view
    end
    self.info = page("info", function(x, y, w, h) return BridgeWindowInfo:new(x, y, w, h) end)
    self.panel:addView(tr("WindowInfo"), self.info)
    self.skills = nil
    if BridgeWindow.STATSMENU_ENABLE == 1 then
        self.skills = page("skills", function(x, y, w, h) return BridgeWindowSkills:new(x, y, w, h) end)
        self.panel:addView(tr("WindowSkills"), self.skills)
    end
    if BridgeHomeChoresTab ~= nil then
        self.homechores = page("homechores", function(x, y, w, h) return BridgeHomeChoresTab:new(x, y, w, h) end)
        self.panel:addView(tr("WindowHomeChores"), self.homechores)
    end
    self.loot = page("loot", function(x, y, w, h) return BridgeLootSettings:new(x, y, w, h) end)
    self.panel:addView(tr("WindowLootStorage"), self.loot)
    self.order = page("order", function(x, y, w, h) return BridgeOrder:new(x, y, w, h) end)
    self.panel:addView(tr("WindowOrder"), self.order)
    self.settings = page("settings", function(x, y, w, h) return BridgeWindowSettings:new(x, y, w, h) end)
    self.panel:addView(tr("WindowSettings"), self.settings)
    self.report = nil
    self.panel.maxLength = 0
    for _, viewObject in ipairs(self.panel.viewList) do
        viewObject.tabWidth = math.floor(getTextManager():MeasureStringX(self.panel.tabFont, viewObject.name) * self.panel.tabZoom) + self.panel.tabPadX
        if viewObject.tabWidth > self.panel.maxLength then self.panel.maxLength = viewObject.tabWidth end
    end
end

function BridgeWindowMain:titleBarHeight()
    local base = ISCollapsableWindow.titleBarHeight(self)
    local baseButton = base - 2
    local iconButton = math.floor(baseButton * 1.25 + 0.5)
    return math.max(base, iconButton + 2)
end

function BridgeWindowMain:layoutTitleButtons()
    local th = self:titleBarHeight()
    local buttonHeight = th - 2
    if self.pinButton ~= nil then
        self.pinButton.anchorRight = false
        self.pinButton.anchorLeft = false
        self.pinButton:setX(self.width - 1 - buttonHeight)
    end
    if self.collapseButton ~= nil then
        self.collapseButton.anchorRight = false
        self.collapseButton.anchorLeft = false
        self.collapseButton:setX(self.width - 1 - buttonHeight)
    end
    if self.bugButton ~= nil then
        self.bugButton.anchorRight = false
        self.bugButton.anchorLeft = false
        self.bugButton:setX(self.width - 1 - buttonHeight * 2)
    end
end

function BridgeWindowMain:createChildren()
    ISCollapsableWindow.createChildren(self)
    local buttonHeight = self:titleBarHeight() - 2
    self.bugButton = ISButton:new(self.width - 1 - buttonHeight, 1, buttonHeight, buttonHeight, "", self, BridgeWindowMain.onBugReport)
    self.bugButton:initialise()
    self.bugButton.borderColor.a = 0
    self.bugButton.backgroundColor.a = 0
    self.bugButton.backgroundColorMouseOver.a = 0.7
    self.bugButton:setImage(getTexture("media/ui/SWM/BugReport.png"))
    self.bugButton:setTooltip(tr("BugReportTooltip"))
    self:addChild(self.bugButton)
    self:layoutTitleButtons()
    self.baseWidth = self.baseWidth or self:getWidth()
    self:buildPages()
    self:styleControls(self.panel)
    self:styleInfoButtons()
    self.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    self:fitHeight()
end

function BridgeWindowMain:applyScaleRevision()
    refreshFonts()
    local activeName = nil
    if self.panel ~= nil and self.panel.activeView ~= nil then
        activeName = self.panel.activeView.name
    end
    if self.skills ~= nil and type(self.skills.removeTooltip) == "function" then
        pcall(function() self.skills:removeTooltip() end)
    end
    if self.panel ~= nil then self:removeChild(self.panel) end
    self.panel = nil
    self.info, self.settings, self.skills, self.homechores, self.loot, self.order, self.report =
        nil, nil, nil, nil, nil, nil, nil
    self.contentBrand = nil
    self.baseWidth = BridgeWindow.neededSize()
    self:setWidth(self.baseWidth)
    self:layoutTitleButtons()
    self:buildPages()
    self:styleControls(self.panel)
    self:styleInfoButtons()
    if activeName ~= nil then
        pcall(function() self.panel:activateView(activeName) end)
    end
    self.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    self:fitHeight()
end

function BridgeWindowMain:prerender()

    local rev = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    if BridgeWindow.scalePending == true or self.uiRevision ~= rev then
        BridgeWindow.scalePending = false
        self:applyScaleRevision()
    end
    self:fitHeight()
    ISCollapsableWindow.prerender(self)
end

function BridgeWindowMain:kindOf(view)
    if view == self.info then return "info" end
    if view == self.settings then return "settings" end
    if view == self.skills then return "skills" end
    if view == self.homechores then return "homechores" end
    if view == self.order then return "order" end
    if view == self.loot then return "loot" end
    if view == self.report then return "report" end
    return nil
end

function BridgeWindowMain:fitHeight()
    if self.panel == nil or self.panel.activeView == nil then return end
    local view = self.panel.activeView.view
    local kind = self:kindOf(view)
    if view == nil or kind == nil then return end
    local base = self.baseWidth
    local sw = getCore():getScreenWidth()
    local maxW = math.max(1, sw - PAD * 2)
    if type(base) == "number" and base > 0 then
        if base > maxW then base = maxW end
        self.baseWidth = base
        if self:getWidth() ~= base then self:setWidth(base) end
        self:layoutTitleButtons()
        if self.panel:getWidth() ~= base then self.panel:setWidth(base) end
    end
    local value = ""
    if kind == "loot" then
        value = tostring(BridgeWindow.lootMode or "loot")
    elseif kind == "homechores" then
        value = tostring(BridgeWindow.homeMode or "home")
    elseif kind == "order" then
        value = tostring(BridgeWindow.orderMode or "menu")
    elseif kind == "info" then
        value = tostring(BridgeWindow.relRows())
    end
    local brand = kind .. "|" .. tostring(self:getWidth()) .. "|" .. name() .. "|" .. tostring(FONT_S) .. "|" .. value
    if brand ~= self.contentBrand then
        self.contentBrand = brand
        self.contentH = BridgeWindow.contentHeight(kind, self:getWidth())
    end
    local content = self.contentH
    if type(content) ~= "number" or content <= 0 then return end
    content = math.ceil(content)
    local th = self:titleBarHeight()
    local rh = self:resizeWidgetHeight()
    local y = view:getY()
    local tabH = self.panel.tabHeight or 0
    if y < tabH then y = tabH end
    local sh = getCore():getScreenHeight()
    local maxH = sh - PAD * 2
    local h = th + y + content + rh
    if h > maxH then
        h = maxH
        content = math.floor(h - th - y - rh)
        if content < 1 then content = 1 end
    end
    if view:getHeight() ~= content then
        if view.applyHeight ~= nil then view:applyHeight(content) else view:setHeight(content) end
    end
    h = math.ceil(th + y + view:getHeight() + rh)
    if h > maxH then h = maxH end
    if self:getHeight() ~= h then self:setHeight(h) end
    local panelH = self:getHeight() - th - rh
    if self.panel:getHeight() ~= panelH then self.panel:setHeight(panelH) end
    if self:getY() + self:getHeight() > sh - PAD then
        self:setY(math.max(0, sh - PAD - self:getHeight()))
    end
    if self:getX() + self:getWidth() > sw - PAD then
        self:setX(math.max(0, sw - PAD - self:getWidth()))
    end
end

function BridgeWindowMain:close()
    if self.skills ~= nil then self.skills:removeTooltip() end
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    BridgeWindow.instance = nil
end

function BridgeWindowMain:new(x, y, width, height)
    local o = ISCollapsableWindow:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.backgroundColor = { r = 0.10, g = 0.13, b = 0.17, a = 0.95 }
    o:setResizable(false)
    o.title = tr("WindowMain")
    return o
end



function BridgeWindow.infoLayout()
    refreshFonts()
    local cardPad = PAD
    local headerH = FONT_S + 6
    local rowH = FONT_S + ROW
    local gap = PAD
    local relCardH = headerH + cardPad + (FONT_M + 2) + cardPad + 1 + cardPad + rowH + BridgeWindow.relBarsHeight() + cardPad
    local appCardH = headerH + cardPad + BTN_H + 2 + FONT_S + 2 + cardPad + 1 + cardPad + BTN_H + cardPad
    local actCardH = headerH + cardPad + rowH * 3 + cardPad
    return relCardH, appCardH, actCardH, gap
end

function BridgeWindow.infoAvatarHeight()
    refreshFonts()
    local relCardH, appCardH, actCardH, gap = BridgeWindow.infoLayout()
    local workoutsBottom = PAD + relCardH + gap + appCardH + gap + actCardH
    local avatarY = PAD + 1 + AVATAR_BORDER
    local h = workoutsBottom - avatarY - 2
    return math.max(AVATAR_H, h)
end

function BridgeWindow.infoHeight()
    refreshFonts()
    local relCardH, appCardH, actCardH, gap = BridgeWindow.infoLayout()
    local workoutsBottom = PAD + relCardH + gap + appCardH + gap + actCardH
    local text = workoutsBottom + gap + BTN_H + PAD
    local avatar = PAD + 1 + AVATAR_BORDER + BridgeWindow.infoAvatarHeight() + AVATAR_BORDER + PAD + BTN_H + PAD
    return math.max(text, avatar)
end

function BridgeWindow.settingsHeight(width)
    refreshFonts()
    local _, hintH = BridgeWindow.hintLines(width, "SettingsHint", name())
    local headerH = FONT_S + ROW
    local rowH = BTN_H + 2
    local cardPad = BOX
    local gap = PAD
    local row1H = cardPad + headerH + 4 * rowH + cardPad
    local row2H = cardPad + headerH + 3 * rowH + cardPad
    local doorsDescH = FONT_S + 4
    local doorsH = cardPad + headerH + doorsDescH + 2 * rowH + cardPad
    local followLabelH = FONT_S + 4
    local followControlH = math.max(SLIDER_H, BTN_H)
    local followItemH = followLabelH + followControlH + 2
    local followH = cardPad + headerH + 2 * followItemH + cardPad
    local row3H = math.max(doorsH, followH)
    return PAD + hintH + PAD + row1H + gap + row2H + gap + row3H + PAD
end

function BridgeWindow.contentHeight(kind, width)
    refreshFonts()
    local h = nil
    if kind == "info" then h = BridgeWindow.infoHeight()
    elseif kind == "settings" then h = BridgeWindow.settingsHeight(width)
    elseif kind == "skills" then h = BridgeWindow.skillsPageHeight(width)
    elseif kind == "homechores" and BridgeHomeChoresTab ~= nil then h = BridgeHomeChoresTab.heightFor(width)
    elseif kind == "order" and BridgeOrder ~= nil and BridgeOrder.heightFor ~= nil then h = BridgeOrder.heightFor(width)
    elseif kind == "loot" and BridgeLootSettings ~= nil then h = BridgeLootSettings.heightFor(width)
    elseif kind == "report" and BridgeReportTab ~= nil then h = BridgeReportTab.heightFor(width)
    end
    if type(h) ~= "number" or h ~= h or h <= 0 then return BridgeWindow.HEIGHT end
    return math.ceil(h)
end

function BridgeWindow.neededSize()
    refreshFonts()
    local textX = PAD + 1 + AVATAR_BORDER + AVATAR_W + AVATAR_BORDER + PAD
    local status = ""
    pcall(function() status = BridgeMenu.status(true) end)

    local lookLabel = tr("LookDefault")
    local tierW = 0
    for _, key in ipairs({ "ExTierUntrained", "ExTierWarmingUp", "ExTierRoutine", "ExTierDedicated", "ExTierAthletic", "ExTierPeak" }) do
        tierW = math.max(tierW, textW(FONT_BODY, tr(key)))
    end
    local colW = math.max(
        textW(FONT_HEAD, name()),
        textW(FONT_BODY, status),
        math.max(textW(FONT_BODY, tr("RelBarFriendly")), textW(FONT_BODY, tr("RelBarRomance"))) + BridgeWindow.REL_LABEL_GAP + PAD + 80,
        textW(FONT_BODY, tr("ExTrainingLevel")) + PAD + tierW + textW(FONT_BODY, " (+100% " .. tr("ExXpWord") .. ")") + BOX * 2,
        textW(FONT_BODY, tr("ExWorkouts")) + PAD + textW(FONT_BODY, "1000"),
        textW(FONT_BODY, tr("Goodbye")) + PAD * 2,
        textW(FONT_BODY, tr("Call", name())) + PAD * 2,
        textW(FONT_BODY, tr("AppearanceCardHint")) + BOX * 2,
        textW(FONT_BODY, lookLabel) + PAD + textW(FONT_BODY, tr("Edit")) + PAD * 2 + BOX * 2)
    local w = textX + colW + PAD
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("WindowInfoSettings")))
    w = math.max(w, PAD * 4 + textW(FONT_BODY, tr("WindowInfo")) + textW(FONT_BODY, tr("WindowSettings")))
    w = math.max(w, textX + textW(FONT_HEAD, name()) + PAD + textW(FONT_BODY, tr("Rename")) + PAD * 2)
    w = math.max(w, textX + BOX * 2 + textW(FONT_BODY, tr("AppearanceCardHint")) + PAD)
    w = math.max(w, textX + BOX * 2 + textW(FONT_BODY, lookLabel) + PAD + textW(FONT_BODY, tr("Edit")) + PAD * 2)
    local chipMin = math.max(textW(FONT_BODY, tr("GenderFemale")), textW(FONT_BODY, tr("GenderMale"))) + PAD * 2
    w = math.max(w, textX + textW(FONT_BODY, tr("Gender")) + PAD * 2 + chipMin * 2 + PAD)
    w = math.max(w, textX + textW(FONT_BODY, tr("Kills")) + PAD + textW(FONT_BODY, "1000"))
    w = math.max(w, textX + (textW(FONT_BODY, tr("Goodbye")) + PAD * 2) * 2 + PAD)
    w = math.max(w, textX + (textW(FONT_BODY, tr("Exercise")) + PAD * 2) * 2 + PAD)

    local gap = UI_BORDER_SPACING or 10
    for _, entry in ipairs(BridgeWindow.TICKS) do
        w = math.max(w, PAD * 2 + BTN_H + gap + textW(FONT_BODY, tr(entry.label)) + PAD)
    end
    local settingsLabelW = 0
    for _, entry in ipairs(BridgeWindow.TICKS) do
        settingsLabelW = math.max(settingsLabelW, textW(FONT_BODY, tr(entry.label)))
    end
    settingsLabelW = math.max(settingsLabelW,
        textW(FONT_BODY, tr("OptUIScale")),
        textW(FONT_BODY, tr("OptAimSense")),
        textW(FONT_BODY, tr("OptDoorFollow")),
        textW(FONT_BODY, tr("OptDoorWork")))
    local settingsColW = settingsLabelW + 28
    w = math.max(w, PAD * 2 + settingsColW * 2 + PAD + BOX * 4)
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("OptAimSense")) + PAD * 4 + textW(FONT_BODY, tr("AimSensNormal")))
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("WindowName") .. " " .. name()))
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("OptUIScale")) + PAD * 2 + textW(FONT_BODY, "200%") + PAD * 4)
    local followLabelW = math.max(textW(FONT_BODY, tr("OptFollowCloseDist")), textW(FONT_BODY, tr("OptFollowFarDist")))
    local followEntryW = math.max(52, textW(FONT_BODY, "5.0") + PAD * 2)
    local followUnitW = textW(FONT_BODY, "tiles") + PAD
    local followColW = math.max(followLabelW + BOX * 2, BOX * 2 + 60 + followEntryW + followUnitW + PAD * 2)
    w = math.max(w, PAD * 2 + followColW * 2 + PAD)
    local doorsDescW = textW(FONT_BODY, tr("SettingsDoorsDesc")) + BOX * 2
    w = math.max(w, PAD * 2 + doorsDescW * 2 + PAD)
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("WindowReport")))
    w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("NewsButton")))
    if BridgeWindow.STATSMENU_ENABLE == 1 then
        w = math.max(w, BridgeWindow.skillsWidth())
    end
    if BridgeLootSettings ~= nil then
        w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("WindowLootStorage")))
        w = math.max(w, PAD * 4 + textW(FONT_BODY, tr("WindowLoot")) + textW(FONT_BODY, tr("WindowStorage")))
        for _, entry in ipairs(BridgeWindow.LOOT_TICKS) do
            w = math.max(w, PAD * 2 + BTN_H + gap + textW(FONT_BODY, tr(entry.label)) + PAD)
        end
        for _, entry in ipairs(BridgeWindow.STORE_TICKS) do
            w = math.max(w, PAD * 2 + BTN_H + gap + textW(FONT_BODY, tr(entry.label)) + PAD)
        end
        local leftW, rightX, rightW = BridgeLootSettings.storeRowsPlan(BTN_H)
        w = math.max(w, rightX + rightW + PAD)
        local weightTexts = {}
        for _, wv in ipairs(BridgeWindow.LOOT_WEIGHTS) do
            weightTexts[#weightTexts + 1] = wv <= 0 and tr("LootMaxWeightOff") or string.format("%g", wv)
        end
        local fertTexts = {}
        for i = 1, #BridgeWindow.HUTCH_FERT_CAPS do fertTexts[i] = tostring(BridgeWindow.HUTCH_FERT_CAPS[i]) end
        local _, _, labelX, _, labelW = BridgeLootSettings.lootRowsPlan(weightTexts, fertTexts, BTN_H)
        w = math.max(w, labelX + labelW + PAD)
    end
    if BridgeHomeTab ~= nil then
        w = math.max(w, PAD * 2 + textW(FONT_BODY, tr("WindowHomeChores")))
        w = math.max(w, PAD * 4 + textW(FONT_BODY, tr("WindowHome")) + textW(FONT_BODY, tr("WindowChores")))
        local cardInset = PAD * 4
        w = math.max(w, cardInset + textW(FONT_BODY, tr("HomeSetHome")) + PAD * 2 + gap + textW(FONT_BODY, tr("HomeClear")) + PAD * 2)
        w = math.max(w, cardInset + textW(FONT_BODY, tr("HomeSetCorpsePile")) + PAD * 2 + gap + textW(FONT_BODY, tr("HomeClearCorpsePile")) + PAD * 2)
        w = math.max(w, cardInset + textW(FONT_BODY, tr("MarkAllHome")) + PAD * 2 + gap + textW(FONT_BODY, tr("ClearMarks")) + PAD * 2)
        w = math.max(w, cardInset + textW(FONT_BODY, tr("OptHomeResources")) + gap + BTN_H)
        w = math.max(w, cardInset + textW(FONT_BODY, tr("OptHomeAmmo")) + gap + BTN_H)
        w = math.max(w, cardInset + textW(FONT_BODY, tr("OptHomeAllFloors")) + gap + BTN_H)
        local marks = 0
        if BridgeDeposit ~= nil and type(BridgeDeposit.markedCount) == "function" then marks = BridgeDeposit.markedCount() end
        w = math.max(w, cardInset + textW(FONT_BODY, tr("HomeStorageSection") .. " · " .. tr("MarkedCount", marks)))
        w = math.max(w, cardInset + textW(FONT_BODY, BridgeHome.statusText()))
    end
    if BridgeChoresTab ~= nil then
        local readyText = tr("ChoreReady", 99)
        local runW = BridgeChoresTab.RUN_W or 38
        for _, id in ipairs(BridgeData.CHORE_IDS or {}) do
            local label = id
            if type(BridgeChoresTab.labelFor) == "function" then label = BridgeChoresTab.labelFor(id) end
            w = math.max(w, PAD * 2 + BTN_H + gap + textW(FONT_BODY, label) + PAD
                + textW(FONT_BODY, readyText) + runW + PAD * 2)
        end
        local bw = 0
        for _, key in ipairs({ "ChoreDebugRescan", "ChoreDebugCancel" }) do
            bw = math.max(bw, textW(FONT_BODY, tr(key)) + PAD * 2)
        end
        w = math.max(w, PAD * 3 + bw * 2)
        for _, key in ipairs({ "ChoreLightsOn", "ChoreLightsOff" }) do
            local labelW = math.max(60, textW(FONT_BODY, tr(key)))
            local comboW = math.max(40, textW(FONT_BODY, "00:00") + PAD * 2)
            w = math.max(w, PAD + labelW + PAD + comboW + PAD + comboW + PAD)
        end
    end
    return math.max(BridgeWindow.WIDTH, math.ceil(w))
end


function BridgeWindow.toggle(x, y)
    if Bridge == nil or Bridge.store == nil then return nil end
    if BridgeWindow.instance ~= nil then
        BridgeWindow.instance:close()
        return nil
    end
    refreshFonts()
    local width = BridgeWindow.WIDTH
    local ok, err = pcall(function() width = BridgeWindow.neededSize() end)
    if not ok then warn("size failed: " .. tostring(err)) end
    local cap = nil
    pcall(function() cap = getCore():getScreenWidth() - PAD * 2 end)
    if type(cap) == "number" and cap > 0 and width > cap then width = cap end
    if type(width) ~= "number" or width < 1 then width = 1 end
    local w = BridgeWindowMain:new(x or 100, y or 100, width, BridgeWindow.HEIGHT)

    pcall(function()
        local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
        w:setX(math.max(0, math.min(w:getX(), sw - w:getWidth() - PAD)))
        w:setY(math.max(0, math.min(w:getY(), sh - w:getHeight() - PAD)))
    end)
    if Bridge.verbose then
        log(string.format("window %dx%d, font small %d medium %d", w:getWidth(), w:getHeight(), FONT_S, FONT_M))
    end
    w:initialise()
    w:addToUIManager()
    w:setVisible(true)
    BridgeWindow.instance = w
    return w
end

log("loaded")


