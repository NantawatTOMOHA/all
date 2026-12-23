
require "ISUI/ISCollapsableWindow"
require "ISUI/ISTabPanel"
require "ISUI/ISPanel"
require "ISUI/ISLabel"
require "ISUI/ISRect"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISUI3DModel"
require "ISUI/ISColorPickerHSB"
pcall(require, "RadioCom/ISUIRadio/ISSliderPanel")
require "ISUI/ISTextEntryBox"

BridgeAppearance = BridgeAppearance or {}

local PAD = 10
local PREVIEW_W, PREVIEW_H = 260, 300
local VIEW_GAP = 4

local FONT_S, FONT_M, BTN_H, SLIDER_H = 0, 0, 0, 18
local function refreshFonts()
    FONT_S = getTextManager():getFontHeight(UIFont.Small)
    FONT_M = getTextManager():getFontHeight(UIFont.Medium)
    BTN_H = FONT_S + 6
    SLIDER_H = math.max(18, FONT_S + 8)
end
refreshFonts()

if ISSliderPanel ~= nil then
    BridgeAppearanceSlider = ISSliderPanel:derive("BridgeAppearanceSlider")
    function BridgeAppearanceSlider:onMouseDown(x, y)
        if not self.disabled then
            self:setCapture(true)
            ISSliderPanel.onMouseDown(self, x, y)
        end
        return true
    end
    function BridgeAppearanceSlider:onMouseMove(x, y)
        ISSliderPanel.onMouseMove(self, x, y)
        return true
    end
    function BridgeAppearanceSlider:onMouseUp(x, y)
        self:setCapture(false)
        ISSliderPanel.onMouseUp(self, x, y)
        if type(self.onRelease) == "function" then self.onRelease(self) end
        return true
    end
    function BridgeAppearanceSlider:onMouseUpOutside(x, y)
        self:setCapture(false)
        ISSliderPanel.onMouseUpOutside(self, x, y)
        if type(self.onRelease) == "function" then self.onRelease(self) end
        return true
    end
end

local function textW(font, text)
    local w = 0
    pcall(function() w = getTextManager():MeasureStringX(font, tostring(text or "")) end)
    return w or 0
end

local function fitText(font, text, maxW)
    text = tostring(text or "")
    if maxW <= 0 or textW(font, text) <= maxW then return text end
    local ell = "..."
    if textW(font, ell) > maxW then return "" end
    local n = #text
    while n > 0 and textW(font, string.sub(text, 1, n) .. ell) > maxW do
        n = n - 1
        local b = string.byte(text, n + 1)
        while n > 0 and b ~= nil and b >= 128 and b < 192 do
            n = n - 1
            b = string.byte(text, n + 1)
        end
    end
    return string.sub(text, 1, n) .. ell
end

local function comboLabel(combo, index)
    if combo == nil or type(combo.options) ~= "table" then return "" end
    local option = combo.options[index]
    if type(option) == "table" then return tostring(option.text or "") end
    return tostring(option or "")
end

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeAppearance] " .. tostring(text)) end end
local function warn(text) print("[BridgeAppearance] " .. tostring(text)) end

local function tr(key, a)
    local text = key
    pcall(function()
        if a ~= nil then text = getText("IGUI_NotAlone_" .. key, a) else text = getText("IGUI_NotAlone_" .. key) end
    end)
    return text
end

local function gameText(key, fallback)
    local text = nil
    pcall(function() text = getTextOrNull(key) end)
    if text == nil or text == "" then return fallback end
    return text
end

local function vanillaText(key, fallback)
    if type(getTextOrNull) ~= "function" then return fallback end
    local text = getTextOrNull(key)
    if type(text) ~= "string" or text == "" or text == key then return fallback end
    return text
end

local function sizeCompat()
    if BridgeSizeMatterCompat == nil then return nil end
    if type(BridgeSizeMatterCompat.available) ~= "function" or BridgeSizeMatterCompat.available() ~= true then
        return nil
    end
    return BridgeSizeMatterCompat
end

local function sizeLabel(key, fallback)
    local text = nil
    pcall(function() text = getTextOrNull("IGUI_NotAlone_" .. key) end)
    if type(text) ~= "string" or text == "" or text == ("IGUI_NotAlone_" .. key) then return fallback end
    return text
end

local function copyColor(c)
    return { r = c.r, g = c.g, b = c.b }
end

local function sameColor(a, b)
    if a == nil or b == nil then return false end
    return math.abs(a.r - b.r) < 0.01 and math.abs(a.g - b.g) < 0.01 and math.abs(a.b - b.b) < 0.01
end

local function mark(btn, on)
    if on then
        btn.borderColor = { r = 1, g = 0.85, b = 0.2, a = 1 }
    else
        btn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    end
end



BridgeAppearance.Catalog = BridgeAppearance.Catalog or {}


function BridgeAppearance.furMod()
    if type(FurManager) ~= "table" then return nil end
    if type(FurManager.speciesGroups) ~= "table" then return nil end
    return FurManager
end

function BridgeAppearance.furOn()
    return BridgeAppearance.furMod() ~= nil
end

function BridgeAppearance.furrySelected()
    if not BridgeAppearance.furOn() then return false end
    local c = BridgeAppearance.candidate
    local f = c ~= nil and c.fur or nil
    return f ~= nil and f ~= "" and f ~= "Hooman"
end

function BridgeAppearance.Catalog.furEntries()
    local out = {}
    local fm = BridgeAppearance.furMod()
    if fm == nil then return out end
    for _, group in ipairs(fm.speciesGroups) do
        local gd = tostring(group.display or group.name or "")
        for _, species in ipairs(group.species or {}) do
            local sd = tostring(species.display or species.name or "")
            local label = sd
            if gd ~= "" and sd ~= "" then label = gd .. " " .. sd elseif sd == "" then label = gd end
            out[#out + 1] = { name = species.name, label = label }
        end
    end
    return out
end

function BridgeAppearance.Catalog.bodyEntries()
    local out = {}
    local skins = BridgeData.skinsFor(BridgeData.genderOf(BridgeAppearance.uiStore()))
    for i, id in ipairs(skins) do
        out[#out + 1] = { id = id, label = tr("SkinTone", i) }
    end
    return out
end

function BridgeAppearance.Catalog.hairEntries()
    local out = {}
    local styles = (BridgeWindow ~= nil and BridgeWindow.hairStyles ~= nil)
        and BridgeWindow.hairStyles(BridgeData.genderOf(BridgeAppearance.uiStore())) or {}
    for _, s in ipairs(styles) do
        out[#out + 1] = { name = s.id, label = s.label }
    end
    return out
end

function BridgeAppearance.Catalog.faceEntries()
    local out = { { name = "", label = tr("AppearanceDefaultFace") } }
    for _, e in ipairs(BridgeData.spnccFaces(BridgeData.genderOf(BridgeAppearance.uiStore())) or {}) do
        local label = gameText("IGUI_Face_" .. tostring(e.display or e.name), tostring(e.display or e.name))
        out[#out + 1] = { name = e.name, label = label }
    end
    return out
end

function BridgeAppearance.Catalog.detailEntries()
    local out = {}
    for _, e in ipairs(BridgeData.spnccDetails(BridgeData.genderOf(BridgeAppearance.uiStore())) or {}) do
        local label = gameText("IGUI_Detail_" .. tostring(e.display or e.name), tostring(e.display or e.name))
        out[#out + 1] = { name = e.name, label = tostring(label) }
    end
    local totals = {}
    for _, e in ipairs(out) do totals[e.label] = (totals[e.label] or 0) + 1 end
    local seen = {}
    for _, e in ipairs(out) do
        if totals[e.label] > 1 then
            seen[e.label] = (seen[e.label] or 0) + 1
            e.label = e.label .. " " .. tostring(seen[e.label])
        end
    end
    return out
end

function BridgeAppearance.Catalog.hairColorPresets()
    local out = {}
    pcall(function()
        local desc = SurvivorFactory.CreateSurvivor()
        local list = desc:getCommonHairColor()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local c = list:get(i)
            out[#out + 1] = { r = c:getRedFloat(), g = c:getGreenFloat(), b = c:getBlueFloat() }
        end
    end)
    if #out == 0 then
        out = {
            { r = 0.05, g = 0.03, b = 0.02 },
            { r = 0.16, g = 0.09, b = 0.05 },
            { r = 0.35, g = 0.18, b = 0.08 },
            { r = 0.55, g = 0.12, b = 0.12 },
            { r = 0.72, g = 0.50, b = 0.18 },
            { r = 0.90, g = 0.80, b = 0.55 },
            { r = 0.62, g = 0.62, b = 0.62 },
            { r = 0.92, g = 0.92, b = 0.92 },
        }
    end
    return out
end



local FUR_TAG_RLS = { "furrymod:FurB42", "Fur" }

local furTagCache
local function furTag()
    if furTagCache ~= nil then return furTagCache end
    local tag = nil
    pcall(function()
        if ResourceLocation == nil or ItemTag == nil then return end
        for _, rl in ipairs(FUR_TAG_RLS) do
            local t = nil
            pcall(function() t = ItemTag.get(ResourceLocation.of(rl)) end)
            if t ~= nil then tag = t break end
        end
    end)
    furTagCache = tag or false
    return furTagCache
end
local function isFurItem(it, tag)
    if it == nil then return false end
    if tag ~= nil and tag ~= false then
        local yes = false
        pcall(function() yes = it:hasTag(tag) == true end)
        if yes then return true end
    end
    local t = ""
    pcall(function() t = tostring(it:getType() or "") end)
    if string.sub(t, 1, 6) == "Furry_" then return true end
    local loc = ""
    pcall(function() loc = tostring(it:getBodyLocation() or "") end)
    if loc ~= "" and string.find(loc, "Fur", 1, true) ~= nil then return true end
    return false
end

local function typeShort(id)
    if type(id) ~= "string" or id == "" then return nil end
    return string.match(id, "%.([^%.]+)$") or id
end

local function wornFur(b)
    if b == nil then return nil end
    local fm = BridgeAppearance.furMod()
    if fm ~= nil and type(fm.getPlayerWornFur) == "function" then
        local ok, item = pcall(function() return fm.getPlayerWornFur(b) end)
        if ok and item ~= nil then return item end
    end
    local tag = furTag()
    local found = nil
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local it = worn:getItemByIndex(i)
            if isFurItem(it, tag) then found = it break end
        end
    end)
    return found
end

function BridgeAppearance.furSpeciesOf(b)
    local item = wornFur(b)
    if item == nil then return "Hooman" end
    local t, ft = nil, nil
    pcall(function() t = item:getType() end)
    pcall(function() ft = item:getFullType() end)
    if t == "Furry_HoomanPlaceholder" then return "Hooman" end
    local fm = BridgeAppearance.furMod()
    if fm ~= nil then
        for _, group in ipairs(fm.speciesGroups) do
            for _, species in ipairs(group.species or {}) do
                for _, id in ipairs({ species.maleClothing, species.femaleClothing }) do
                    if id ~= nil and id ~= "" and (id == t or id == ft or typeShort(id) == t) then
                        return species.name
                    end
                end
            end
        end
    end
    return "Hooman"
end

function BridgeAppearance.setFur(speciesName)
    if Bridge == nil then return end
    local b = Bridge.body
    if b == nil then return end
    local fm = BridgeAppearance.furMod()
    if fm == nil then return end
    if speciesName == nil or speciesName == "" then speciesName = "Hooman" end
    local tag = furTag()

    pcall(function()
        local worn = b:getWornItems()
        for i = worn:size() - 1, 0, -1 do
            local it = worn:getItemByIndex(i)
            if isFurItem(it, tag) then
                local loc = nil
                pcall(function() loc = it:getBodyLocation() end)
                if loc ~= nil then pcall(function() b:setWornItem(loc, nil) end) end
                pcall(function() b:getInventory():Remove(it) end)
            end
        end
    end)
    pcall(function()
        local items = b:getInventory():getItems()
        for i = items:size() - 1, 0, -1 do
            if isFurItem(items:get(i), tag) then b:getInventory():Remove(items:get(i)) end
        end
    end)

    if speciesName ~= "Hooman" and type(fm.determineFurClothingName) == "function" then
        local isFemale = BridgeData.genderOf(BridgeAppearance.uiStore()) ~= "male"
        local id = nil
        pcall(function() id = fm.determineFurClothingName(isFemale, speciesName) end)
        if type(id) == "string" and id ~= "" then
            local it = nil
            pcall(function() it = b:getInventory():AddItem(id) end)
            if it ~= nil and BridgeInventory ~= nil and type(BridgeInventory.putOn) == "function" then
                pcall(function() BridgeInventory.putOn(b, it) end)
            end
        end
    end

    pcall(function() if BridgeInventory ~= nil and type(BridgeInventory.redress) == "function" then BridgeInventory.redress(b, true) end end)
    pcall(function() if Bridge.saveOutfit then Bridge.saveOutfit() end end)
end

function BridgeAppearance.fixFurVariant()
    if Bridge == nil then return end
    local b = Bridge.body
    if b == nil then return end
    local fm = BridgeAppearance.furMod()
    if fm == nil then return end
    if type(fm.determineFurClothingName) ~= "function" then return end
    local species = BridgeAppearance.furSpeciesOf(b)
    if species == "Hooman" then return end
    local isFemale = BridgeData.genderOf(BridgeAppearance.uiStore()) ~= "male"
    local id = nil
    pcall(function() id = fm.determineFurClothingName(isFemale, species) end)
    if type(id) ~= "string" or id == "" then return end
    local item = wornFur(b)
    local t = nil
    if item ~= nil then pcall(function() t = item:getType() end) end
    if t ~= typeShort(id) then BridgeAppearance.setFur(species) end
end

BridgeAppearance.candidate = { skin = nil, hair = nil, hairColor = nil, face = nil, details = {}, muscle = 0, makeup = {}, beard = "", beardColor = nil, fur = nil, voice = nil, vsmBody = nil, rbsWeight = nil, rbsHeight = nil }

function BridgeAppearance.uiStore()
    if BridgeAppearance.draftStore ~= nil then return BridgeAppearance.draftStore end
    if type(Bridge) ~= "table" then return nil end
    return Bridge.store
end

function BridgeAppearance.animSetOptions()
    local out = {}
    for _, entry in ipairs(BridgeData.ANIM_SETS or {}) do
        if entry.mod == nil or BridgeData.animSetModActive(entry.mod) then
            out[#out + 1] = { label = entry.label, id = entry.id }
        end
    end
    return out
end

function BridgeAppearance.defaultCandidate(gender)
    local male = gender == "male"
    local color = male and BridgeData.DEFAULT_MALE_HAIR_COLOR or BridgeData.DEFAULT_HAIR_COLOR
    local beardColor = nil
    if male then beardColor = copyColor(BridgeData.DEFAULT_MALE_HAIR_COLOR) end
    return {
        skin = male and BridgeData.DEFAULT_MALE_SKIN or BridgeData.DEFAULT_SKIN,
        hair = male and BridgeData.DEFAULT_MALE_HAIR or BridgeData.DEFAULT_HAIR,
        hairColor = copyColor(color),
        face = nil,
        details = {},
        muscle = 0,
        makeup = {},
        beard = male and BridgeData.DEFAULT_MALE_BEARD or "",
        beardColor = beardColor,
        fur = nil,
        voice = BridgeData.defaultVoice(gender),
        animSet = "default",
        vsmBody = nil,
        rbsWeight = nil,
        rbsHeight = nil,
    }
end

function BridgeAppearance.initCandidate(gender)
    local g = gender == "male" and "male" or "female"
    local c = BridgeAppearance.candidate
    local defaults = BridgeAppearance.defaultCandidate(g)
    c.face = nil
    c.fur = nil
    c.beardColor = nil
    c.vsmBody = nil
    c.rbsWeight = nil
    c.rbsHeight = nil
    for k, v in pairs(defaults) do c[k] = v end
    c.gender = g
    if g == "male" then c.male = c else c.male = nil end
    return c
end

function BridgeAppearance.captureCandidate(c)
    c = c or BridgeAppearance.candidate
    local out = {
        skin = c.skin,
        hair = c.hair,
        hairColor = c.hairColor ~= nil and copyColor(c.hairColor) or nil,
        face = c.face,
        details = {},
        muscle = c.muscle,
        makeup = {},
        beard = c.beard,
        beardColor = c.beardColor ~= nil and copyColor(c.beardColor) or nil,
        fur = c.fur,
        animSet = c.animSet,
        voice = nil,
        gender = c.gender,
        vsmBody = nil,
        rbsWeight = c.rbsWeight,
        rbsHeight = c.rbsHeight,
    }
    for i, d in ipairs(c.details or {}) do out.details[i] = d end
    for i, m in ipairs(c.makeup or {}) do out.makeup[i] = m end
    if type(c.voice) == "table" then
        out.voice = {
            name = c.voice.name,
            prefix = c.voice.prefix,
            type = c.voice.type,
            pitch = c.voice.pitch,
        }
    end
    local compat = sizeCompat()
    if compat ~= nil and c.vsmBody ~= nil then out.vsmBody = compat.copyProfile(c.vsmBody) end
    return out
end

function BridgeAppearance.restoreCandidate(snap)
    if type(snap) ~= "table" then return end
    local c = BridgeAppearance.candidate
    c.skin = snap.skin
    c.hair = snap.hair
    c.hairColor = snap.hairColor ~= nil and copyColor(snap.hairColor) or nil
    c.face = snap.face
    c.details = {}
    for i, d in ipairs(snap.details or {}) do c.details[i] = d end
    c.muscle = snap.muscle
    c.makeup = {}
    for i, m in ipairs(snap.makeup or {}) do c.makeup[i] = m end
    c.beard = snap.beard
    c.beardColor = snap.beardColor ~= nil and copyColor(snap.beardColor) or nil
    c.fur = snap.fur
    c.animSet = snap.animSet or "default"
    if type(snap.voice) == "table" then
        c.voice = {
            name = snap.voice.name,
            prefix = snap.voice.prefix,
            type = snap.voice.type,
            pitch = snap.voice.pitch,
        }
    else
        c.voice = nil
    end
    c.gender = snap.gender
    c.rbsWeight = snap.rbsWeight
    c.rbsHeight = snap.rbsHeight
    local compat = sizeCompat()
    if compat ~= nil and snap.vsmBody ~= nil then
        c.vsmBody = compat.copyProfile(snap.vsmBody)
    else
        c.vsmBody = nil
    end
    if c.gender == "male" then c.male = c else c.male = nil end
end

function BridgeAppearance.loadCandidate(draft)
    local g = nil
    if type(draft) == "table" and (draft.gender == "male" or draft.gender == "female") then
        g = draft.gender
    else
        g = BridgeData.genderOf(BridgeAppearance.uiStore())
    end
    local c = BridgeAppearance.initCandidate(g)
    local look = nil
    if type(draft) == "table" then
        look = (g == "male") and draft.maleLook or draft.femaleLook
    end
    if look ~= nil then
        local ok, err = pcall(BridgeLooks.applyTo, look, c, g)
        if not ok then warn("load candidate failed: " .. tostring(err)) end
    end
    if type(draft) == "table" then
        local voice = (g == "male") and draft.voiceMale or draft.voiceFemale
        local cleaned = BridgeData.cleanVoice(voice, g)
        if cleaned ~= nil then c.voice = cleaned end
        local species = (g == "male") and draft.speciesMale or draft.speciesFemale
        if type(species) == "string" and species ~= "" and species ~= "Hooman" then
            c.fur = species
        else
            c.fur = nil
        end
    end
    c.face = BridgeData.cleanFace(c.face, g)
    c.details = BridgeData.cleanDetails(c.details, g) or {}
    return c
end

function BridgeAppearance.voiceToken(voice, gender)
    local cleaned = BridgeData.cleanVoice(voice, gender)
    if cleaned == nil then return nil end
    return string.format("%s|%s|%d|%d", cleaned.name, cleaned.prefix, cleaned.type, cleaned.pitch)
end

function BridgeAppearance.voiceFromToken(text, gender)
    if type(text) ~= "string" or text == "" or #text > 200 then return nil end
    local name, prefix, ty, pitch = string.match(text, "^(.-)|(.-)|(%-?%d+)|(%-?%d+)$")
    if name == nil then return nil end
    return BridgeData.cleanVoice({
        name = name,
        prefix = prefix,
        type = tonumber(ty),
        pitch = tonumber(pitch),
    }, gender)
end

function BridgeAppearance.speciesName(text)
    if type(text) ~= "string" then return nil end
    if #text == 0 or #text > 64 then return nil end
    if string.find(text, "[^%w_%- ]") ~= nil then return nil end
    return text
end

function BridgeAppearance.copyClothing(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for i = 1, #list do
        local e = list[i]
        if type(e) == "table" and type(e.loc) == "string" and type(e.t) == "string" then
            local tint = nil
            if type(e.tint) == "table" then
                tint = { tonumber(e.tint[1]) or 0, tonumber(e.tint[2]) or 0, tonumber(e.tint[3]) or 0 }
            end
            out[#out + 1] = {
                loc = e.loc,
                t = e.t,
                alt = e.alt,
                tc = tonumber(e.tc),
                bt = tonumber(e.bt),
                tint = tint,
                altTint = type(e.altTint) == "table" and { tonumber(e.altTint[1]) or 0, tonumber(e.altTint[2]) or 0, tonumber(e.altTint[3]) or 0 } or nil,
            }
        end
    end
    return out
end

function BridgeAppearance.clothingAt(list, loc)
    if type(list) ~= "table" or type(loc) ~= "string" then return nil, nil end
    for i = 1, #list do
        if type(list[i]) == "table" and list[i].loc == loc then return list[i], i end
    end
    return nil, nil
end

local function clothNumber(value, maxValue)
    local n = tonumber(value)
    if n == nil or n ~= n then return nil end
    n = math.floor(n)
    if n < 0 then n = 0 end
    if n > maxValue then n = maxValue end
    return n
end

function BridgeAppearance.clothToken(list)
    if type(list) ~= "table" then return "" end
    local parts = {}
    for i = 1, #list do
        local e = list[i]
        if #parts >= 96 then break end
        if type(e) == "table" and type(e.loc) == "string" and type(e.t) == "string"
            and string.find(e.loc, "^[%w_]+$") ~= nil and #e.t <= 128 then
            local tint = ""
            if type(e.tint) == "table" then
                tint = string.format("%.3f,%.3f,%.3f", tonumber(e.tint[1]) or 0, tonumber(e.tint[2]) or 0, tonumber(e.tint[3]) or 0)
            end
            local tcNumber = clothNumber(e.tc, 64)
            local btNumber = clothNumber(e.bt, 64)
            local tc = tcNumber ~= nil and tostring(tcNumber) or ""
            local bt = btNumber ~= nil and tostring(btNumber) or ""
            local part = e.loc .. ":" .. e.t .. ":" .. tc .. ":" .. bt .. ":" .. tint
            if #table.concat(parts, "|") + #part + 1 > 6000 then break end
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, "|")
end

function BridgeAppearance.clothFromToken(text)
    local out = {}
    if type(text) ~= "string" then return out end
    if text == "" then return out end
    if #text > 6000 then return nil end
    local start = 1
    while start <= #text and #out < 96 do
        local sep = string.find(text, "|", start, true)
        local part = nil
        if sep == nil then
            part = string.sub(text, start)
            start = #text + 1
        else
            part = string.sub(text, start, sep - 1)
            start = sep + 1
        end
        if part ~= "" then
            local loc, item, tc, bt, tint = string.match(part, "^([^:]*):([^:]*):([^:]*):([^:]*):(.*)$")
            if loc ~= nil and string.find(loc, "^[%w_]+$") ~= nil and item ~= "" and #item <= 128 then
                local color = nil
                if tint ~= "" then
                    local r, g, b = string.match(tint, "^([^,]*),([^,]*),([^,]*)$")
                    if r ~= nil then
                        local function clamp(v)
                            local n = tonumber(v)
                            if n == nil or n ~= n then return 0 end
                            if n < 0 then return 0 end
                            if n > 1 then return 1 end
                            return n
                        end
                        color = { clamp(r), clamp(g), clamp(b) }
                    end
                end
                out[#out + 1] = { loc = loc, t = item, tc = clothNumber(tc, 64), bt = clothNumber(bt, 64), tint = color }
            end
        end
    end
    if #out == 0 then return nil end
    return out
end

function BridgeAppearance.snapshotCandidate(draft)
    local g = nil
    if type(draft) == "table" and (draft.gender == "male" or draft.gender == "female") then
        g = draft.gender
    else
        g = BridgeData.genderOf(BridgeAppearance.uiStore())
    end
    local snap = BridgeLooks.capture(BridgeAppearance.candidate)
    snap.name = BridgeLooks.defaultName(g)
    snap.builtin = false
    if type(draft) == "table" then
        local voice = (g == "male") and draft.voiceMale or draft.voiceFemale
        local voiceText = BridgeAppearance.voiceToken(voice, g)
        if voiceText ~= nil then
            snap.has.voice = true
            snap.raw.voice = voiceText
        end
        local species = (g == "male") and draft.speciesMale or draft.speciesFemale
        if type(species) == "string" and species ~= "" then
            snap.has.species = true
            snap.raw.species = species
        end
        local cloth = (g == "male") and draft.clothMale or draft.clothFemale
        if type(cloth) == "table" then
            snap.has.clothing = true
            snap.raw.clothing = BridgeAppearance.clothToken(cloth)
        end
        if g == "male" then draft.maleLook = snap else draft.femaleLook = snap end
    end
    return snap
end

function BridgeAppearance.applyToRecord(rec, c, gender)
    if type(rec) ~= "table" or type(c) ~= "table" then return false end
    local g = gender
    if g ~= "male" and g ~= "female" then g = BridgeData.genderOf(rec) end
    local target = rec
    if g == "male" then
        if type(rec.male) ~= "table" then rec.male = {} end
        target = rec.male
    end
    local skin = BridgeData.cleanSkinFor(c.skin, g)
    if skin ~= nil then target.skin = skin end
    local hair = BridgeData.cleanHair(c.hair)
    if hair ~= nil then target.hair = hair end
    local color = BridgeData.cleanHairColor(c.hairColor)
    if color ~= nil then target.hairColor = copyColor(color) end
    if BridgeData.spnccFaces(g) ~= nil then
        if c.face == nil or c.face == "" then
            target.face = nil
        else
            local face = BridgeData.cleanFace(c.face, g)
            if face ~= nil then target.face = face end
        end
    end
    local details = BridgeData.cleanDetails(c.details, g)
    if details ~= nil then target.details = details end
    local muscle = tonumber(c.muscle)
    if muscle ~= nil and muscle == muscle then target.muscle = BridgeData.muscleOf({ muscle = muscle }) end
    local makeup = BridgeData.cleanMakeup(c.makeup)
    if makeup ~= nil then target.makeup = makeup end
    if g == "male" then
        local beard = BridgeData.cleanBeard(c.beard)
        if beard ~= nil then target.beard = beard end
        local beardColor = BridgeData.cleanHairColor(c.beardColor)
        if beardColor ~= nil then target.beardColor = copyColor(beardColor) end
    end
    local compat = sizeCompat()
    if compat ~= nil and c.vsmBody ~= nil then
        target.vsmBody = compat.copyProfile(c.vsmBody)
    end
    target.animSet = BridgeData.cleanAnimSet(c.animSet) or "default"
    return true
end

function BridgeAppearance.makePreviewDesc(starterOutfit, clothing)
    local st = BridgeAppearance.uiStore() or {}
    local c = BridgeAppearance.previewOverride or BridgeAppearance.candidate
    local gender = BridgeData.genderOf(st)


    local items = st.items
    if BridgeAppearance.previewClothing ~= nil then items = "" end
    local tmp = { gender = gender, items = items }
    local target = tmp
    if gender == "male" then
        tmp.male = {}
        target = tmp.male
    end
    target.skin = c.skin
    target.hair = c.hair
    target.hairColor = c.hairColor
    target.face = c.face
    target.details = c.details
    target.muscle = c.muscle
    target.makeup = c.makeup
    target.beard = c.beard
    target.beardColor = c.beardColor
    local cloth = clothing
    if type(cloth) ~= "table" then cloth = starterOutfit == true end
    return BridgeWindow.makeDesc(tmp, c.fur, cloth)
end

function BridgeAppearance.updateSizePreview()
    local w = BridgeAppearance.instance
    if w == nil or w.preview == nil then return end
    local compat = sizeCompat()
    if compat == nil then return end
    if w.form == nil then
        local c = BridgeAppearance.candidate
        if c == nil or c.fur ~= nil then return end
        local profile = c.vsmBody
        if type(profile) ~= "table" then profile = compat.neutralProfile() end
        local gender = (type(w.draft) == "table" and w.draft.gender) or "female"
        pcall(compat.applyProfilePreview, w.preview, profile, gender)
        return
    end
    local form = w.form
    if form.sizeOn ~= true then return end
    if BridgeAppearance.furrySelected() then return end
    local source = BridgeAppearance.previewOverride
    local profile = nil
    if type(source) == "table" and type(source.vsmBody) == "table" then
        profile = source.vsmBody
    elseif type(BridgeAppearance.candidate.vsmBody) == "table" then
        profile = BridgeAppearance.candidate.vsmBody
    end
    if type(profile) ~= "table" then profile = compat.neutralProfile() end
    if type(profile) ~= "table" then return end
    local preview = w.preview
    preview.vsmHeightCm = profile.height
    preview.vsmBodyShape = profile.shape
    preview.vsmMuscular = profile.muscle
    preview.vsmDetails = profile.details
    preview.vsmBodyModel = profile.bodyModel
    preview.vsmMorphFemale = BridgeData.genderOf(BridgeAppearance.uiStore()) ~= "male"
end

function BridgeAppearance.applyPreviewAnimSet(preview, c)
    if preview == nil then return end
    local id = BridgeData.cleanAnimSet(c ~= nil and c.animSet or nil) or "default"
    local vars = BridgeData.animSetVars(id)
    pcall(function() preview:setAnimSetName("zombie") end)
    pcall(function() preview:setState("idle") end)
    pcall(function() preview:setVariable("NotAloneBody", true) end)
    for _, name in ipairs(BridgeData.ANIM_SET_VARS) do
        local on = vars[name] == true
        pcall(function() preview:setVariable(name, on) end)
    end
end

function BridgeAppearance.refreshPreview()
    local w = BridgeAppearance.instance
    if w == nil or w.preview == nil then return end
    BridgeAppearance.updateSizePreview()
    local body = Bridge.body
    local useLive = body ~= nil and w.form ~= nil and w.form.rbsOn == true
    if useLive then
        local ok, err = pcall(function() w.preview:setCharacter(body) end)
        if ok then return end
        warn("live preview failed: " .. tostring(err))
    end
    local starter = BridgeAppearance.previewStarter == true
    local clothing = BridgeAppearance.previewClothing
    local ok, err = pcall(function() w.preview:setSurvivorDesc(BridgeAppearance.makePreviewDesc(starter, clothing)) end)
    if not ok then warn("preview failed: " .. tostring(err)) end
    if w.form ~= nil then
        BridgeAppearance.applyPreviewAnimSet(w.preview, BridgeAppearance.previewOverride or BridgeAppearance.candidate)
    end
end

BridgeAppearance.previewAgainAt = nil

function BridgeAppearance.schedulePreviewRefresh()
    local now = 0
    pcall(function() now = getTimestampMs() end)
    BridgeAppearance.previewAgainAt = { now + 2600, now + 4200 }
end

function BridgeAppearance.previewTick()
    local at = BridgeAppearance.previewAgainAt
    if at == nil or #at == 0 then return end
    local now = 0
    pcall(function() now = getTimestampMs() end)
    while #at > 0 and now >= at[1] do
        table.remove(at, 1)
        BridgeAppearance.refreshPreview()
    end
end

function BridgeAppearance.refreshViews()
    local w = BridgeAppearance.instance
    if w == nil then return end
    pcall(function() w:refresh() end)
end

function BridgeAppearance.close()
    local w = BridgeAppearance.instance
    if w ~= nil then pcall(function() w:close() end) end
end

function BridgeAppearance.setSkin(id)
    local skin = BridgeData.cleanSkin(id)
    if skin == nil then return end
    BridgeAppearance.candidate.skin = skin
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setHair(id)
    local hair = BridgeData.cleanHair(id)
    if hair == nil then return end
    BridgeAppearance.candidate.hair = hair
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setColor(c)
    local color = BridgeData.cleanHairColor(c)
    if color == nil then return end
    BridgeAppearance.candidate.hairColor = color
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setFace(name)
    if name == nil or name == "" then
        BridgeAppearance.candidate.face = nil
    else
        BridgeAppearance.candidate.face = BridgeData.cleanFace(name)
    end
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.hasDetail(name)
    for _, n in ipairs(BridgeAppearance.candidate.details) do
        if n == name then return true end
    end
    return false
end

function BridgeAppearance.toggleDetail(name)
    local valid = false
    for _, e in ipairs(BridgeData.spnccDetails(BridgeData.genderOf(BridgeAppearance.uiStore())) or {}) do
        if e.name == name then valid = true break end
    end
    if not valid then return end
    local out, removed = {}, false
    for _, n in ipairs(BridgeAppearance.candidate.details) do
        if n == name then removed = true else out[#out + 1] = n end
    end
    if not removed then out[#out + 1] = name end
    BridgeAppearance.candidate.details = out
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setMuscle(level)
    local m = tonumber(level)
    if m == nil or m ~= m then return end
    m = math.floor(m)
    if m < 0 then m = 0 end
    if m > BridgeData.MUSCLE_MAX then m = BridgeData.MUSCLE_MAX end
    BridgeAppearance.candidate.muscle = m
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setMakeup(category, itemType)
    local out = {}
    for _, t in ipairs(BridgeAppearance.candidate.makeup) do
        local m = BridgeData.makeupMeta(t)
        if m == nil or m.category ~= category then out[#out + 1] = t end
    end
    if itemType ~= nil and itemType ~= "" then out[#out + 1] = itemType end
    BridgeAppearance.candidate.makeup = out
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setBeard(name)
    local beard = BridgeData.cleanBeard(name)
    if beard == nil then return end
    BridgeAppearance.candidate.beard = beard
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearance.setBeardColor(c)
    local color = BridgeData.cleanHairColor(c)
    if color == nil then return end
    BridgeAppearance.candidate.beardColor = { r = color.r, g = color.g, b = color.b }
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

local function rgbToHsb(r, g, b)
    r, g, b = tonumber(r) or 0, tonumber(g) or 0, tonumber(b) or 0
    local cMax = math.max(r, g, b)
    local cMin = math.min(r, g, b)
    local delta = cMax - cMin
    local h = 0
    if delta ~= 0 then
        if cMax == r then
            h = 60 * ((g - b) / delta)
        elseif cMax == g then
            h = 60 * (((b - r) / delta) + 2)
        else
            h = 60 * (((r - g) / delta) + 4)
        end
    end
    h = math.fmod(1 + h / 360, 1)
    local s = (cMax == 0) and 0 or (delta / cMax)
    return h, s, cMax
end

function BridgeAppearance.openColorPicker(button, mode, loc, initial)
    mode = mode or "hair"
    BridgeAppearance.pickerMode = mode
    BridgeAppearance.pickerLoc = loc
    local cur
    if mode == "beard" then
        cur = BridgeAppearance.candidate.beardColor or BridgeData.beardColorOf(BridgeAppearance.uiStore())
    elseif mode == "cloth" then
        cur = initial or { r = 1, g = 1, b = 1 }
    else
        cur = BridgeAppearance.candidate.hairColor or BridgeData.DEFAULT_HAIR_COLOR
    end
    local picker = nil
    local ok, err = pcall(function()
        local info = ColorInfo.new(cur.r, cur.g, cur.b, 1)
        picker = ISColorPickerHSB:new(0, 0, info)
        picker:initialise()
        picker.keepOnScreen = true
        picker.pickedTarget = BridgeAppearance
        picker.resetFocusTo = BridgeAppearance.instance
        picker:setPickedFunc(BridgeAppearance.onCustomColor)
        picker:setInitialColor(info)
        local h, s, v = rgbToHsb(cur.r, cur.g, cur.b)
        picker.h, picker.s, picker.b = h, s, v
        if picker.pickedRGB ~= nil then
            picker.pickedRGB.r = cur.r
            picker.pickedRGB.g = cur.g
            picker.pickedRGB.b = cur.b
        end
        if picker.valSlider ~= nil and picker.hueSlider ~= nil and picker.satSlider ~= nil then
            picker:setCurrentColor(h, s, v)
        end
        if button ~= nil then
            picker:setX(button:getAbsoluteX())
            picker:setY(button:getAbsoluteY() + button:getHeight())
        end
        picker:addToUIManager()
        picker:setCapture(false)
    end)
    if not ok then warn("color picker failed: " .. tostring(err)) end
    if picker ~= nil then
        local screen = BridgeAppearance.instance
        local joypad = screen and screen.joyfocus or nil
        if joypad == nil then
            pcall(function() joypad = JoypadState.getMainMenuJoypad() end)
        end
        if joypad == nil then
            pcall(function() joypad = CoopCharacterCreation.getJoypad() end)
        end
        if joypad ~= nil then
            joypad.focus = picker
            pcall(function() updateJoypadFocus(joypad) end)
        end
    end
    BridgeAppearance.picker = picker
    return picker
end

function BridgeAppearance.onCustomColor(target, color, mouseUp)
    if color ~= nil then
        local c = { r = color.r, g = color.g, b = color.b }
        if BridgeAppearance.pickerMode == "beard" then
            BridgeAppearance.setBeardColor(c)
        elseif BridgeAppearance.pickerMode == "cloth" then
            if type(BridgeAppearance.onClothingColor) == "function" then
                BridgeAppearance.onClothingColor(BridgeAppearance.pickerLoc, c)
            end
        else
            BridgeAppearance.setColor(c)
        end
    end
    BridgeAppearance.pickerMode = nil
    BridgeAppearance.pickerLoc = nil
    local picker = BridgeAppearance.picker
    BridgeAppearance.picker = nil
    local joypad = picker and picker.joyfocus or nil
    if picker ~= nil then pcall(function() picker:removeSelf() end) end
    if joypad ~= nil and BridgeAppearance.instance ~= nil then
        joypad.focus = BridgeAppearance.instance
        pcall(function() updateJoypadFocus(joypad) end)
    end
end



BridgeAppearanceBody = ISPanel:derive("BridgeAppearanceBody")

function BridgeAppearanceBody:createChildren()
    ISPanel.createChildren(self)
    self.skinCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceBody.onSkin)
    self.skinCombo:initialise()
    local skins = BridgeData.skinsFor(BridgeData.genderOf(BridgeAppearance.uiStore()))
    for i, id in ipairs(skins) do
        self.skinCombo:addOptionWithData(tr("SkinTone", i), id)
    end
    self:addChild(self.skinCombo)

    self.muscleLabelY = nil
    self.muscleCombo = nil
    if BridgeData.spnccMuscle(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        self.muscleCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceBody.onMuscle)
        self.muscleCombo:initialise()
        self.muscleCombo:addOptionWithData(tr("Muscle_0"), 0)
        self.muscleCombo:addOptionWithData(tr("Muscle_1"), 1)
        self.muscleCombo:addOptionWithData(tr("Muscle_2"), 2)
        self:addChild(self.muscleCombo)
    end

    self.furLabelY = nil
    self.furCombo = nil
    if self.hideFur ~= true and BridgeAppearance.furOn() then
        self.furCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceBody.onFur)
        self.furCombo:initialise()
        self.furCombo:addOptionWithData(gameText("IGUI_NotAlone_AppearanceHuman", "Human"), "Hooman")
        for _, e in ipairs(BridgeAppearance.Catalog.furEntries()) do
            self.furCombo:addOptionWithData(tostring(e.label), e.name)
        end
        self:addChild(self.furCombo)
    end

    self.voiceCombo = nil
    if self.hideVoice ~= true then
        self.voiceCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceBody.onVoice)
        self.voiceCombo:initialise()
        local styles = {}
        if BridgeVoice ~= nil and type(BridgeVoice.stylesFor) == "function" then
            pcall(function() styles = BridgeVoice.stylesFor(BridgeData.genderOf(BridgeAppearance.uiStore())) end)
        end
        if type(styles) ~= "table" or #styles == 0 then styles = { BridgeData.defaultVoice(BridgeAppearance.uiStore()) } end
        for i = 1, #styles do
            local s = styles[i]
            local label = vanillaText("IGUI_Voice_" .. tostring(s.name), tostring(s.name))
            self.voiceCombo:addOptionWithData(label, s)
        end
        self:addChild(self.voiceCombo)
    end

    self:layout()
end

function BridgeAppearanceBody:layout()
    local cw = math.min(260, self.width - PAD * 2)
    if cw < 60 then cw = 60 end
    local furry = BridgeAppearance.furrySelected()
    local y = PAD
    self.skinLabelY = nil
    self.muscleLabelY = nil
    self.furLabelY = nil
    if not furry then
        self.skinLabelY = y
        y = y + FONT_S + 4
        self.skinCombo:setVisible(true)
        self.skinCombo:setX(PAD)
        self.skinCombo:setY(y)
        self.skinCombo:setWidth(cw)
        self.skinCombo:setHeight(BTN_H)
        y = y + BTN_H + PAD
        if self.muscleCombo ~= nil then
            self.muscleLabelY = y
            y = y + FONT_S + 4
            self.muscleCombo:setVisible(true)
            self.muscleCombo:setX(PAD)
            self.muscleCombo:setY(y)
            self.muscleCombo:setWidth(cw)
            self.muscleCombo:setHeight(BTN_H)
            y = y + BTN_H + PAD
        end
    else
        self.skinCombo:setVisible(false)
        if self.muscleCombo ~= nil then self.muscleCombo:setVisible(false) end
    end
    if self.furCombo ~= nil then
        self.furLabelY = y
        y = y + FONT_S + 4
        self.furCombo:setVisible(true)
        self.furCombo:setX(PAD)
        self.furCombo:setY(y)
        self.furCombo:setWidth(cw)
        self.furCombo:setHeight(BTN_H)
        y = y + BTN_H + PAD
    end

    self.voiceLabelY = nil
    if self.voiceCombo ~= nil then
        self.voiceLabelY = y
        y = y + FONT_S + 4
        self.voiceCombo:setVisible(true)
        self.voiceCombo:setX(PAD)
        self.voiceCombo:setY(y)
        self.voiceCombo:setWidth(cw)
        self.voiceCombo:setHeight(BTN_H)
        y = y + BTN_H + PAD
    end
end

function BridgeAppearanceBody:minHeight()
    local rows = 0
    if not BridgeAppearance.furrySelected() then
        rows = 1
        if self.muscleCombo ~= nil then rows = rows + 1 end
    end
    if self.furCombo ~= nil then rows = rows + 1 end
    if self.voiceCombo ~= nil then rows = rows + 1 end
    if rows < 1 then rows = 1 end
    return PAD + rows * (FONT_S + 4 + BTN_H + PAD)
end

function BridgeAppearanceBody:render()
    if self.skinLabelY ~= nil then
        self:drawText(tr("AppearanceSkin"), PAD, self.skinLabelY, 1, 1, 1, 1, UIFont.Small)
    end
    if self.muscleLabelY ~= nil then
        self:drawText(tr("AppearanceBody"), PAD, self.muscleLabelY, 1, 1, 1, 1, UIFont.Small)
    end
    if self.furLabelY ~= nil then
        self:drawText(gameText("IGUI_NotAlone_AppearanceFur", "Species"), PAD, self.furLabelY, 1, 1, 1, 1, UIFont.Small)
    end
    if self.voiceLabelY ~= nil then
        self:drawText(gameText("UI_characreation_voicetype", "Voice type"), PAD, self.voiceLabelY, 1, 1, 1, 1, UIFont.Small)
    end
end

function BridgeAppearanceBody:onSkin(combo)
    BridgeAppearance.setSkin(combo:getSelectedData())
end

function BridgeAppearanceBody:onMuscle(combo)
    BridgeAppearance.setMuscle(combo:getSelectedData())
end

function BridgeAppearanceBody:onFur(combo)
    BridgeAppearance.candidate.fur = combo:getSelectedData()
    local w = BridgeAppearance.instance
    if w ~= nil and w.applyTabVisibility ~= nil then pcall(function() w:applyTabVisibility() end) end
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearanceBody:onVoice(combo)
    local sel = combo:getSelectedData()
    if type(sel) ~= "table" then return end
    local voice = {
        name = tostring(sel.name),
        prefix = tostring(sel.prefix),
        type = tonumber(sel.type) or 0,
        pitch = math.floor((tonumber(sel.pitch) or 0) + 0.5),
    }
    BridgeAppearance.candidate.voice = voice
    local player = nil
    pcall(function() player = IsoPlayer.getInstance() end)
    if Bridge.alive() and Bridge.body ~= nil and player ~= nil then
        pcall(function() BridgeSound.preview(Bridge.body, voice, "ShoutHey") end)
    end
end

function BridgeAppearanceBody:refreshVoice()
    local combo = self.voiceCombo
    if combo == nil then return end
    local voice = BridgeAppearance.candidate.voice
    if type(voice) ~= "table" then voice = BridgeData.voiceOf(BridgeAppearance.uiStore()) end
    local ty = tonumber(voice.type) or 0
    local idx = nil
    if type(combo.options) == "table" then
        for i = 1, #combo.options do
            local data = combo:getOptionData(i)
            if type(data) == "table" and tostring(data.prefix) == tostring(voice.prefix)
                and (tonumber(data.type) or 0) == ty
                and tostring(data.name) == tostring(voice.name) then
                idx = i
                break
            end
        end
    end
    if idx == nil then
        combo:addOptionWithData(tostring(voice.name or voice.prefix) .. " (missing)",
            { name = voice.name, prefix = voice.prefix, type = ty,
              pitch = tonumber(voice.pitch) or 0, bodyType = 0 })
        idx = #combo.options
    end
    combo.selected = idx
end

function BridgeAppearanceBody:refresh()
    self.skinCombo:selectData(BridgeAppearance.candidate.skin)
    if self.muscleCombo ~= nil then
        self.muscleCombo:selectData(BridgeAppearance.candidate.muscle)
    end
    if self.furCombo ~= nil then
        local fur = BridgeAppearance.candidate.fur
        if fur == nil then fur = BridgeAppearance.furSpeciesOf(Bridge.body) end
        self.furCombo:selectData(fur)
    end
    self:refreshVoice()
end

function BridgeAppearanceBody:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end




local MAX_ROWS = 6

local function fitRows(viewH, extraH)
    local headerH = PAD + FONT_S + PAD
    local rowH = BTN_H + 6
    local avail = viewH - headerH - BTN_H - (extraH or 0) - PAD
    local rows = math.floor(avail / rowH)
    if rows < 1 then rows = 1 end
    if rows > MAX_ROWS then rows = MAX_ROWS end
    return rows
end



local function gridButton(view, i, onClick)
    local b = ISButton:new(PAD, PAD, 10, BTN_H + 2, "", view, onClick)
    b:initialise()
    b:instantiate()
    mark(b, false)
    view:addChild(b)
    return b
end

local function addPager(view, onPrev, onNext)
    local pw = BTN_H + 20
    view.prevBtn = ISButton:new(PAD, 0, pw, BTN_H, "<", view, onPrev)
    view.prevBtn:initialise()
    view.prevBtn:instantiate()
    view:addChild(view.prevBtn)
    view.nextBtn = ISButton:new(PAD, 0, pw, BTN_H, ">", view, onNext)
    view.nextBtn:initialise()
    view.nextBtn:instantiate()
    view:addChild(view.nextBtn)
end


local function gridNeed(extraH)
    return PAD + FONT_S + PAD + (BTN_H + 6) + BTN_H + (extraH or 0) + PAD
end

local function gridLayout(view, extraH)
    local first = ((view.page or 1) - 1) * (view.per or 1) + 1
    local rows = fitRows(view.height, extraH)
    view.rows = rows
    view.per = view.cols * rows
    view.page = math.floor((first - 1) / view.per) + 1
    local rowH = BTN_H + 6
    local bw = math.floor((view.width - PAD * (view.cols + 1)) / view.cols)
    if bw < 20 then bw = 20 end
    for i = 1, #view.btns do
        local b = view.btns[i]
        if i <= view.per then
            local row = math.floor((i - 1) / view.cols)
            local col = (i - 1) - row * view.cols
            b:setX(PAD + col * (bw + PAD))
            b:setY(PAD + FONT_S + PAD + row * rowH)
            b:setWidth(bw)
            b:setHeight(BTN_H + 2)
            b:setVisible(true)
        else
            b:setVisible(false)
        end
    end
    view.pageY = PAD + FONT_S + PAD + rows * rowH
    local pw = BTN_H + 20
    view.prevBtn:setX(PAD)
    view.prevBtn:setY(view.pageY)
    view.prevBtn:setWidth(pw)
    view.prevBtn:setHeight(BTN_H)
    view.nextBtn:setX(PAD + pw + PAD)
    view.nextBtn:setY(view.pageY)
    view.nextBtn:setWidth(pw)
    view.nextBtn:setHeight(BTN_H)
end

local function pagerRefresh(view, selectedName, isSelected)
    local pages = math.max(1, math.ceil(#view.entries / view.per))
    if view.page > pages then view.page = pages end
    if view.page < 1 then view.page = 1 end
    local start = (view.page - 1) * view.per
    for i, b in ipairs(view.btns) do
        if i > view.per then
            b:setVisible(false)
            b:setEnable(false)
            b.entryName = nil
            mark(b, false)
        else
            b:setVisible(true)
            local e = view.entries[start + i]
            if e ~= nil then
                b:setTitle(fitText(b.font or UIFont.Small, e.label, b.width or 0))
                b:setEnable(true)
                b.entryName = e.name or e.id
                mark(b, isSelected(b.entryName))
            else
                b:setTitle("")
                b:setEnable(false)
                b.entryName = nil
                mark(b, false)
            end
        end
    end
    view.pageText = view.page .. " / " .. pages
    view.prevBtn:setEnable(view.page > 1)
    view.nextBtn:setEnable(view.page < pages)
end



BridgeAppearanceFace = ISPanel:derive("BridgeAppearanceFace")

function BridgeAppearanceFace:createChildren()
    ISPanel.createChildren(self)
    self.entries = BridgeAppearance.Catalog.faceEntries()
    self.cols = 2
    self.rows = 1
    self.per = self.cols
    self.page = 1
    self.pageText = "1 / 1"
    self.btns = {}
    for i = 1, self.cols * MAX_ROWS do
        self.btns[i] = gridButton(self, i, BridgeAppearanceFace.onPick)
    end
    addPager(self, BridgeAppearanceFace.onPrev, BridgeAppearanceFace.onNext)
    self:layout()
end

function BridgeAppearanceFace:layout()
    gridLayout(self, 0)
    self:refresh()
end

function BridgeAppearanceFace:minHeight() return gridNeed(0) end

function BridgeAppearanceFace:render()
    self:drawText(tr("AppearanceFace"), PAD, PAD, 1, 1, 1, 1, UIFont.Small)
    self:drawText(self.pageText, self.nextBtn:getRight() + PAD, self.pageY + 3, 0.8, 0.8, 0.8, 1, UIFont.Small)
end

function BridgeAppearanceFace:onPick(button)
    if button.entryName ~= nil then BridgeAppearance.setFace(button.entryName) end
end

function BridgeAppearanceFace:onPrev() self.page = self.page - 1 self:refresh() end
function BridgeAppearanceFace:onNext() self.page = self.page + 1 self:refresh() end

function BridgeAppearanceFace:refresh()
    pagerRefresh(self, nil, function(name) return (BridgeAppearance.candidate.face or "") == name end)
end

function BridgeAppearanceFace:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeAppearanceDetails = ISPanel:derive("BridgeAppearanceDetails")

function BridgeAppearanceDetails:createChildren()
    ISPanel.createChildren(self)
    self.entries = BridgeAppearance.Catalog.detailEntries()
    self.cols = 2
    self.rows = 1
    self.per = self.cols
    self.page = 1
    self.pageText = "1 / 1"
    self.btns = {}
    for i = 1, self.cols * MAX_ROWS do
        self.btns[i] = gridButton(self, i, BridgeAppearanceDetails.onToggle)
    end
    addPager(self, BridgeAppearanceDetails.onPrev, BridgeAppearanceDetails.onNext)
    self.clearBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("AppearanceClearDetails"), self, BridgeAppearanceDetails.onClear)
    self.clearBtn:initialise()
    self.clearBtn:instantiate()
    self:addChild(self.clearBtn)
    self:layout()
end

function BridgeAppearanceDetails:minHeight() return gridNeed(PAD + BTN_H) end

function BridgeAppearanceDetails:layout()
    gridLayout(self, PAD + BTN_H)
    self.clearBtn:setX(PAD)
    self.clearBtn:setY(self.pageY + BTN_H + PAD)
    self.clearBtn:setWidth(self.width - PAD * 2)
    self.clearBtn:setHeight(BTN_H)
    self:refresh()
end

function BridgeAppearanceDetails:render()
    self:drawText(tr("AppearanceDetails"), PAD, PAD, 1, 1, 1, 1, UIFont.Small)
    self:drawText(self.pageText, self.nextBtn:getRight() + PAD, self.pageY + 3, 0.8, 0.8, 0.8, 1, UIFont.Small)
end

function BridgeAppearanceDetails:onToggle(button)
    if button.entryName ~= nil then BridgeAppearance.toggleDetail(button.entryName) end
end

function BridgeAppearanceDetails:onClear()
    BridgeAppearance.candidate.details = {}
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearanceDetails:onPrev() self.page = self.page - 1 self:refresh() end
function BridgeAppearanceDetails:onNext() self.page = self.page + 1 self:refresh() end

function BridgeAppearanceDetails:refresh()
    pagerRefresh(self, nil, function(name) return BridgeAppearance.hasDetail(name) end)
end

function BridgeAppearanceDetails:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeAppearanceHair = ISPanel:derive("BridgeAppearanceHair")

function BridgeAppearanceHair:createChildren()
    ISPanel.createChildren(self)
    self.entries = BridgeAppearance.Catalog.hairEntries()
    self.cols = 2
    self.rows = 1
    self.per = self.cols
    self.page = 1
    self.pageText = "1 / 1"
    self.btns = {}
    for i = 1, self.cols * MAX_ROWS do
        self.btns[i] = gridButton(self, i, BridgeAppearanceHair.onStyle)
    end
    addPager(self, BridgeAppearanceHair.onPrev, BridgeAppearanceHair.onNext)

    self.swatches = {}
    local presets = BridgeAppearance.Catalog.hairColorPresets()
    for _, c in ipairs(presets) do
        local b = ISButton:new(PAD, 0, 24, 24, "", self, BridgeAppearanceHair.onColor)
        b:initialise()
        b:instantiate()
        b.backgroundColor = { r = c.r, g = c.g, b = c.b, a = 1 }
        b.colorValue = c
        mark(b, false)
        self:addChild(b)
        self.swatches[#self.swatches + 1] = b
    end
    self.customBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("AppearanceCustomColor"), self, BridgeAppearanceHair.onCustom)
    self.customBtn:initialise()
    self.customBtn:instantiate()
    self:addChild(self.customBtn)
    self:layout()
end

local SWATCH = 24

function BridgeAppearanceHair:minHeight() return gridNeed(PAD + FONT_S + PAD + SWATCH + PAD + BTN_H) end

function BridgeAppearanceHair:layout()
    local sw = SWATCH
    gridLayout(self, PAD + FONT_S + PAD + sw + PAD + BTN_H)
    self.colorY = self.pageY + BTN_H + PAD + FONT_S + PAD
    local sx = PAD
    for _, b in ipairs(self.swatches) do
        if sx + sw > self.width - PAD then
            b:setVisible(false)
        else
            b:setVisible(true)
            b:setX(sx)
            b:setY(self.colorY)
            b:setWidth(sw)
            b:setHeight(sw)
            sx = sx + sw + 4
        end
    end
    self.customBtn:setX(PAD)
    self.customBtn:setY(self.colorY + sw + PAD)
    self.customBtn:setWidth(self.width - PAD * 2)
    self.customBtn:setHeight(BTN_H)
    self:refresh()
end

function BridgeAppearanceHair:render()
    self:drawText(tr("AppearanceHair"), PAD, PAD, 1, 1, 1, 1, UIFont.Small)
    self:drawText(self.pageText, self.nextBtn:getRight() + PAD, self.pageY + 3, 0.8, 0.8, 0.8, 1, UIFont.Small)
    self:drawText(tr("AppearanceColor"), PAD, self.pageY + BTN_H + PAD, 1, 1, 1, 1, UIFont.Small)
end

function BridgeAppearanceHair:onStyle(button)
    if button.entryName ~= nil then BridgeAppearance.setHair(button.entryName) end
end

function BridgeAppearanceHair:onColor(button)
    if button.colorValue ~= nil then BridgeAppearance.setColor(button.colorValue) end
end

function BridgeAppearanceHair:onCustom(button)
    BridgeAppearance.openColorPicker(button)
end

function BridgeAppearanceHair:onPrev() self.page = self.page - 1 self:refresh() end
function BridgeAppearanceHair:onNext() self.page = self.page + 1 self:refresh() end

function BridgeAppearanceHair:refresh()
    pagerRefresh(self, nil, function(name) return BridgeAppearance.candidate.hair == name end)
    local cur = BridgeAppearance.candidate.hairColor
    for _, b in ipairs(self.swatches) do
        mark(b, sameColor(b.colorValue, cur))
    end
end

function BridgeAppearanceHair:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeAppearanceBeard = ISPanel:derive("BridgeAppearanceBeard")

function BridgeAppearanceBeard:createChildren()
    ISPanel.createChildren(self)
    self.entries = (BridgeWindow ~= nil and type(BridgeWindow.beardStyles) == "function") and BridgeWindow.beardStyles() or {}
    self.cols = 2
    self.rows = 1
    self.per = self.cols
    self.page = 1
    self.pageText = "1 / 1"
    self.btns = {}
    for i = 1, self.cols * MAX_ROWS do
        self.btns[i] = gridButton(self, i, BridgeAppearanceBeard.onStyle)
    end
    addPager(self, BridgeAppearanceBeard.onPrev, BridgeAppearanceBeard.onNext)

    self.swatches = {}
    local presets = BridgeAppearance.Catalog.hairColorPresets()
    for _, c in ipairs(presets) do
        local b = ISButton:new(PAD, 0, 24, 24, "", self, BridgeAppearanceBeard.onColor)
        b:initialise()
        b:instantiate()
        b.backgroundColor = { r = c.r, g = c.g, b = c.b, a = 1 }
        b.colorValue = c
        mark(b, false)
        self:addChild(b)
        self.swatches[#self.swatches + 1] = b
    end
    self.customBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("AppearanceCustomColor"), self, BridgeAppearanceBeard.onCustom)
    self.customBtn:initialise()
    self.customBtn:instantiate()
    self:addChild(self.customBtn)
    self:layout()
end

function BridgeAppearanceBeard:minHeight() return gridNeed(PAD + FONT_S + PAD + SWATCH + PAD + BTN_H) end

function BridgeAppearanceBeard:layout()
    local sw = SWATCH
    gridLayout(self, PAD + FONT_S + PAD + sw + PAD + BTN_H)
    self.colorY = self.pageY + BTN_H + PAD + FONT_S + PAD
    local sx = PAD
    for _, b in ipairs(self.swatches) do
        if sx + sw > self.width - PAD then
            b:setVisible(false)
        else
            b:setVisible(true)
            b:setX(sx)
            b:setY(self.colorY)
            b:setWidth(sw)
            b:setHeight(sw)
            sx = sx + sw + 4
        end
    end
    self.customBtn:setX(PAD)
    self.customBtn:setY(self.colorY + sw + PAD)
    self.customBtn:setWidth(self.width - PAD * 2)
    self.customBtn:setHeight(BTN_H)
    self:refresh()
end

function BridgeAppearanceBeard:render()
    self:drawText(tr("AppearanceBeard"), PAD, PAD, 1, 1, 1, 1, UIFont.Small)
    self:drawText(self.pageText, self.nextBtn:getRight() + PAD, self.pageY + 3, 0.8, 0.8, 0.8, 1, UIFont.Small)
    self:drawText(tr("AppearanceColor"), PAD, self.pageY + BTN_H + PAD, 1, 1, 1, 1, UIFont.Small)
end

function BridgeAppearanceBeard:onStyle(button)
    if button.entryName ~= nil then BridgeAppearance.setBeard(button.entryName) end
end

function BridgeAppearanceBeard:onColor(button)
    if button.colorValue ~= nil then BridgeAppearance.setBeardColor(button.colorValue) end
end

function BridgeAppearanceBeard:onCustom(button)
    BridgeAppearance.openColorPicker(button, "beard")
end

function BridgeAppearanceBeard:onPrev() self.page = self.page - 1 self:refresh() end
function BridgeAppearanceBeard:onNext() self.page = self.page + 1 self:refresh() end

function BridgeAppearanceBeard:refresh()
    pagerRefresh(self, nil, function(name) return BridgeAppearance.candidate.beard == name end)
    local cur = BridgeAppearance.candidate.beardColor or BridgeData.beardColorOf(BridgeAppearance.uiStore())
    for _, b in ipairs(self.swatches) do
        mark(b, sameColor(b.colorValue, cur))
    end
end

function BridgeAppearanceBeard:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



BridgeAppearanceMakeup = ISPanel:derive("BridgeAppearanceMakeup")

function BridgeAppearanceMakeup:createChildren()
    ISPanel.createChildren(self)
    self.combos, self.labelY, self.comboOrder = {}, {}, {}
    local defs = rawget(_G, "MakeUpDefinitions")
    local order = { "FullFace", "Eyes", "EyesShadow", "Lips" }
    for _, cat in ipairs(order) do
        local info = defs ~= nil and defs.categories ~= nil and defs.categories[cat] or nil
        if info ~= nil then
            local combo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceMakeup.onPick)
            combo:initialise()
            combo.category = cat
            combo:addOptionWithData(tr("AppearanceNone"), nil)
            for _, m in ipairs(defs.makeup) do
                if m.category == cat then
                    combo:addOptionWithData(gameText("MakeUpType_" .. tostring(m.name), tostring(m.name)), m.item)
                end
            end
            self:addChild(combo)
            self.combos[cat] = combo
            self.comboOrder[#self.comboOrder + 1] = cat
        end
    end
    self:layout()
end

function BridgeAppearanceMakeup:layout()
    local cw = math.min(260, self.width - PAD * 2)
    if cw < 60 then cw = 60 end
    local y = PAD + FONT_S + PAD
    for _, cat in ipairs(self.comboOrder) do
        local combo = self.combos[cat]
        self.labelY[cat] = y
        y = y + FONT_S + 4
        combo:setX(PAD)
        combo:setY(y)
        combo:setWidth(cw)
        combo:setHeight(BTN_H)
        y = y + BTN_H + PAD
    end
end

function BridgeAppearanceMakeup:minHeight()
    return PAD + FONT_S + PAD + #self.comboOrder * (FONT_S + 4 + BTN_H + PAD)
end

function BridgeAppearanceMakeup:render()
    self:drawText(tr("AppearanceMakeup"), PAD, PAD, 1, 1, 1, 1, UIFont.Small)
    local defs = rawget(_G, "MakeUpDefinitions")
    for cat, ly in pairs(self.labelY) do
        local info = defs ~= nil and defs.categories ~= nil and defs.categories[cat] or nil
        local label = cat
        if info ~= nil then label = gameText("MakeUpCategory_" .. tostring(info.name), cat) end
        self:drawText(label, PAD, ly, 1, 1, 1, 1, UIFont.Small)
    end
end

function BridgeAppearanceMakeup:onPick(combo)
    BridgeAppearance.setMakeup(combo.category, combo:getSelectedData())
end

function BridgeAppearanceMakeup:refresh()
    for cat, combo in pairs(self.combos) do
        local current = nil
        for _, t in ipairs(BridgeAppearance.candidate.makeup) do
            local m = BridgeData.makeupMeta(t)
            if m ~= nil and m.category == cat then current = t break end
        end
        combo:selectData(current)
    end
end

function BridgeAppearanceMakeup:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



local FORM_MIN_H = 120
local LABEL_W = 88
local COLOR_BTN_W = 48

local function paintColorButton(button, color)
    if button == nil then return end
    local c = color or { r = 1, g = 1, b = 1 }
    button.backgroundColor = { r = c.r or 1, g = c.g or 1, b = c.b or 1, a = 1 }
    button:setTitle("")
end

BridgeAppearanceForm = ISPanel:derive("BridgeAppearanceForm")

function BridgeAppearanceForm:addHeading(key, text)
    local h = ISLabel:new(PAD, 0, FONT_S, text, 1, 1, 1, 1, UIFont.Small, true)
    h:initialise()
    self:addChild(h)
    self.headings[key] = h
    local d = ISRect:new(PAD, 0, 10, 1, 0.30, 0.35, 0.40, 0.55)
    d:initialise()
    self:addChild(d)
    self.dividers[key] = d
end

function BridgeAppearanceForm:addLabel(key, text)
    local l = ISLabel:new(PAD, 0, FONT_S, text, 0.75, 0.75, 0.75, 1, UIFont.Small, true)
    l:initialise()
    self:addChild(l)
    self.labels[key] = l
    return l
end

function BridgeAppearanceForm:addControl(control)
    self:addChild(control)
    self.controls[#self.controls + 1] = control
    return control
end

function BridgeAppearanceForm:previewCandidate()
    local c = BridgeAppearance.candidate
    local out = {
        skin = c.skin,
        hair = c.hair,
        hairColor = c.hairColor ~= nil and copyColor(c.hairColor) or nil,
        face = c.face,
        details = {},
        muscle = c.muscle,
        makeup = {},
        beard = c.beard,
        beardColor = c.beardColor ~= nil and copyColor(c.beardColor) or nil,
        fur = c.fur,
        animSet = c.animSet,
        voice = c.voice,
        vsmBody = nil,
    }
    for i, d in ipairs(c.details or {}) do out.details[i] = d end
    for i, m in ipairs(c.makeup or {}) do out.makeup[i] = m end
    local compat = sizeCompat()
    if compat ~= nil and c.vsmBody ~= nil then out.vsmBody = compat.copyProfile(c.vsmBody) end
    return out
end

function BridgeAppearanceForm:applyHover(mutator)
    local c = self:previewCandidate()
    if type(mutator) == "function" then mutator(c) end
    BridgeAppearance.previewOverride = c
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:restoreHover()
    if BridgeAppearance.previewOverride == nil then return end
    BridgeAppearance.previewOverride = nil
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:bindHover(combo, mutator)
    if combo == nil then return end
    combo.pointOnItem = function(_combo, index)
        if self.filling or _combo.__hoverIndex == index then return end
        _combo.__hoverIndex = index
        local data = _combo:getOptionData(index)
        self:applyHover(function(c) mutator(c, data, index) end)
    end
    combo.onMouseMoveOutside = function(_combo)
        _combo.__hoverIndex = nil
        self:restoreHover()
    end
end

function BridgeAppearanceForm:createChildren()
    ISPanel.createChildren(self)
    self:noBackground()
    self.gender = BridgeData.genderOf(BridgeAppearance.uiStore())
    self.headings = {}
    self.dividers = {}
    self.labels = {}
    self.controls = {}
    self.makeupCombos = {}
    self.makeupOrder = {}
    self.sectionY = {}
    self.sectionVisible = {}

    self:addHeading("body", tr("AppearanceBody"))
    self:addHeading("size", sizeLabel("AppearanceSize", "Size and shape"))
    self:addHeading("hair", tr("AppearanceHair"))
    self:addHeading("beard", tr("AppearanceBeard"))
    self:addHeading("face", tr("PregameHead"))
    self:addHeading("details", tr("AppearanceDetails"))
    self:addHeading("makeup", tr("AppearanceMakeup"))

    self:addLabel("skin", tr("AppearanceSkin"))
    self:addLabel("muscle", tr("AppearanceBody"))
    self:addLabel("species", gameText("IGUI_NotAlone_AppearanceFur", "Species"))
    self:addLabel("voice", gameText("UI_characreation_voicetype", "Voice type"))
    self:addLabel("animSet", gameText("IGUI_NotAlone_AppearanceAnimSet", "Animation set"))
    self:addLabel("hairStyle", tr("PregameStyle"))
    self:addLabel("hairColor", tr("PregameColor"))
    self:addLabel("beardStyle", tr("PregameStyle"))
    self:addLabel("beardColor", tr("PregameColor"))
    self:addLabel("face", tr("AppearanceFace"))
    self:addLabel("detail", tr("PregameDetail"))

    self.skinCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onSkin)
    self.skinCombo:initialise()
    local skins = BridgeData.skinsFor(self.gender)
    for i, id in ipairs(skins) do
        self.skinCombo:addOptionWithData(tr("SkinTone", i), id)
    end
    self:addControl(self.skinCombo)

    self.muscleCombo = nil
    if BridgeData.spnccMuscle(self.gender) ~= nil then
        self.muscleCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onMuscle)
        self.muscleCombo:initialise()
        for level = 0, BridgeData.MUSCLE_MAX do
            self.muscleCombo:addOptionWithData(tr("Muscle_" .. level), level)
        end
        self:addControl(self.muscleCombo)
    end

    self.speciesCombo = nil
    if self.hideFur ~= true and BridgeAppearance.furOn() then
        self.speciesCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onSpecies)
        self.speciesCombo:initialise()
        self.speciesCombo:addOptionWithData(gameText("IGUI_NotAlone_AppearanceHuman", "Human"), "Hooman")
        for _, e in ipairs(BridgeAppearance.Catalog.furEntries()) do
            self.speciesCombo:addOptionWithData(tostring(e.label), e.name)
        end
        self:addControl(self.speciesCombo)
    end

    self.voiceCombo = nil
    if self.hideVoice ~= true then
        self.voiceCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onVoice)
        self.voiceCombo:initialise()
        local styles = {}
        if BridgeVoice ~= nil and type(BridgeVoice.stylesFor) == "function" then
            pcall(function() styles = BridgeVoice.stylesFor(self.gender) end)
        end
        if type(styles) ~= "table" or #styles == 0 then styles = { BridgeData.defaultVoice(BridgeAppearance.uiStore()) } end
        for i = 1, #styles do
            local s = styles[i]
            local label = vanillaText("IGUI_Voice_" .. tostring(s.name), tostring(s.name))
            self.voiceCombo:addOptionWithData(label, s)
        end
        self:addControl(self.voiceCombo)
    end

    self.animSetCombo = nil
    if self.gender ~= "male" then
        local animOptions = BridgeAppearance.animSetOptions()
        if #animOptions > 1 then
            self.animSetCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onAnimSet)
            self.animSetCombo:initialise()
            for _, entry in ipairs(animOptions) do
                self.animSetCombo:addOptionWithData(entry.label, entry.id)
            end
            self:addControl(self.animSetCombo)
        end
    end

    self.sizeOn = false
    self.sizeSliders = {}
    self.sizeEntries = { details = {} }
    self.sizeDetailSliders = {}
    self.sizeDetailResets = {}
    self.sizeGroupButtons = {}
    self.sizeActiveGroup = 1
    self.vsmUndo = nil
    local sizeMod = sizeCompat()
    if sizeMod ~= nil and BridgeAppearanceSlider ~= nil then
        self.sizeOn = true
        self.sizeGroupDivider = ISRect:new(PAD, 0, 10, 1, 0.45, 0.55, 0.55, 0.55)
        self.sizeGroupDivider:initialise()
        self:addChild(self.sizeGroupDivider)
        self:addLabel("sizeHeight", sizeLabel("SizeHeight", "Height"))
        self:addLabel("sizeShape", sizeLabel("SizeShape", "Body shape"))
        self:addLabel("sizeMuscle", sizeLabel("SizeMuscle", "Muscle size"))
        self:addLabel("sizeModel", sizeLabel("SizeModel", "Body model"))

        local function makeSizeEntry()
            local box = ISTextEntryBox:new("", PAD, 0, 52, BTN_H)
            box:initialise()
            box:instantiate()
            box:setMaxTextLength(6)
            box.target = self
            box.onTextChangeFunction = function(form, target) form:onSizeTextChange(target) end
            box.onCommandEntered = function(target) self:commitSizeText(target) end
            box.onLostFocus = function(target) self:commitSizeText(target) end
            self:addControl(box)
            return box
        end

        local resetText = sizeLabel("SizeRowReset", "Reset")
        local function makeReset(callback)
            local button = ISButton:new(PAD, 0, 48, BTN_H, resetText, self, callback)
            button:initialise()
            button:instantiate()
            self:addControl(button)
            return button
        end

        self.heightMinusBtn = ISButton:new(PAD, 0, 24, BTN_H, "-", self, BridgeAppearanceForm.onSizeHeightMinus)
        self.heightMinusBtn:initialise()
        self.heightMinusBtn:instantiate()
        self:addControl(self.heightMinusBtn)

        self.heightEntry = ISTextEntryBox:new("", PAD, 0, 60, BTN_H)
        self.heightEntry:initialise()
        self.heightEntry:instantiate()
        self.heightEntry:setOnlyNumbers(true)
        self.heightEntry:setMaxTextLength(10)
        self.heightEntry.onCommandEntered = function(box) self:applySizeHeight(box) end
        self.heightEntry.onLostFocus = function(box) self:applySizeHeight(box) end
        self:addControl(self.heightEntry)

        self.heightPlusBtn = ISButton:new(PAD, 0, 24, BTN_H, "+", self, BridgeAppearanceForm.onSizeHeightPlus)
        self.heightPlusBtn:initialise()
        self.heightPlusBtn:instantiate()
        self:addControl(self.heightPlusBtn)

        self.heightUnit = ISLabel:new(PAD, 0, FONT_S, "cm", 0.82, 0.82, 0.82, 1, UIFont.Small, true)
        self.heightUnit:initialise()
        self:addChild(self.heightUnit)

        local slo, shi = sizeMod.shapeBounds()
        local shape = BridgeAppearanceSlider:new(PAD, 0, 10, SLIDER_H, self, BridgeAppearanceForm.onSizeShape)
        shape:initialise()
        shape:instantiate()
        shape:setValues(slo, shi, 1, 10, true)
        self:addControl(shape)
        self.sizeSliders.shape = shape
        self.sizeEntries.shape = makeSizeEntry()
        self.sizeEntries.shape.sizeField = "shape"
        self.sizeShapeReset = makeReset(BridgeAppearanceForm.onSizeShapeReset)

        local mlo, mhi = sizeMod.muscleBounds()
        local muscle = BridgeAppearanceSlider:new(PAD, 0, 10, SLIDER_H, self, BridgeAppearanceForm.onSizeMuscle)
        muscle:initialise()
        muscle:instantiate()
        muscle:setValues(mlo, mhi, 1, 10, true)
        self:addControl(muscle)
        self.sizeSliders.muscle = muscle
        self.sizeEntries.muscle = makeSizeEntry()
        self.sizeEntries.muscle.sizeField = "muscle"
        self.sizeMuscleReset = makeReset(BridgeAppearanceForm.onSizeMuscleReset)

        self.modelCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onSizeModel)
        self.modelCombo:initialise()
        self.modelCombo:addOptionWithData(sizeLabel("SizeOriginal", "Original"), "original")
        if type(sizeMod.bodyModelsAvailable) == "function" and sizeMod.bodyModelsAvailable() then
            self.modelCombo:addOptionWithData(sizeLabel("SizeTomb", "Tomb's"), "tomb")
        end
        self:addControl(self.modelCombo)

        for _, group in ipairs(sizeMod.GROUPS) do
            local groupIndex = #self.sizeGroupButtons + 1
            local button = ISButton:new(PAD, 0, 64, BTN_H, sizeLabel("SizeGroup_" .. group.id, group.id),
                self, function(form) form:onSizeGroup(groupIndex) end)
            button:initialise()
            button:instantiate()
            self:addControl(button)
            self.sizeGroupButtons[groupIndex] = button
            for _, index in ipairs(group.indexes) do
                local entry = sizeMod.DETAILS[index]
                if entry ~= nil then
                    self:addLabel("sizeDetail_" .. entry.id, sizeLabel("SizeDetail_" .. entry.id, entry.label))
                    local detailIndex = index
                    local slider = BridgeAppearanceSlider:new(PAD, 0, 10, SLIDER_H, self,
                        function(form, value) form:onSizeDetail(detailIndex, value) end)
                    slider:initialise()
                    slider:instantiate()
                    slider:setValues(-100, 100, 1, 10, true)
                    self:addControl(slider)
                    self.sizeDetailSliders[index] = slider
                    local box = makeSizeEntry()
                    box.sizeIndex = index
                    self.sizeEntries.details[index] = box
                    self.sizeDetailResets[index] = makeReset(function(form) form:onSizeDetailReset(detailIndex) end)
                end
            end
        end

        self.sizeResetBtn = ISButton:new(PAD, 0, 10, BTN_H, sizeLabel("SizeReset", "Reset size"),
            self, BridgeAppearanceForm.onSizeReset)
        self.sizeResetBtn:initialise()
        self.sizeResetBtn:instantiate()
        self:addControl(self.sizeResetBtn)

        self.sizeUndoBtn = ISButton:new(PAD, 0, 10, BTN_H, sizeLabel("SizeUndo", "Undo last"),
            self, BridgeAppearanceForm.onSizeUndo)
        self.sizeUndoBtn:initialise()
        self.sizeUndoBtn:instantiate()
        self:addControl(self.sizeUndoBtn)
    end

    self.rbsOn = false
    self.rbsBodySlider = nil
    self.rbsHeightSlider = nil
    self.rbsDefaultBtn = nil
    if BridgeRealBodyShapeCompat ~= nil and type(BridgeRealBodyShapeCompat.available) == "function"
        and BridgeRealBodyShapeCompat.available() == true and BridgeAppearanceSlider ~= nil then
        self.rbsOn = true
        self:addHeading("rbs", sizeLabel("AppearanceRBS", "Real Body Shape"))
        self:addLabel("rbsBody", sizeLabel("RBSBody", "Body"))
        self:addLabel("rbsHeight", sizeLabel("RBSHeight", "Height"))
        self:addLabel("rbsBodyValue", "")
        self:addLabel("rbsHeightValue", "")
        local steps = BridgeRealBodyShapeCompat.steps()
        self.rbsBodySlider = BridgeAppearanceSlider:new(PAD, 0, 10, SLIDER_H, self,
            BridgeAppearanceForm.onRbsBody)
        self.rbsBodySlider:initialise()
        self.rbsBodySlider:instantiate()
        self.rbsBodySlider:setValues(1, #steps, 1, 10, true)
        self.rbsBodySlider.onRelease = function(slider)
            local c = BridgeAppearance.candidate
            pcall(function() Bridge.setRbsShape(c.rbsWeight, c.rbsHeight) end)
        end
        self:addControl(self.rbsBodySlider)
        self.rbsHeightSlider = BridgeAppearanceSlider:new(PAD, 0, 10, SLIDER_H, self,
            BridgeAppearanceForm.onRbsHeight)
        self.rbsHeightSlider:initialise()
        self.rbsHeightSlider:instantiate()
        self.rbsHeightSlider:setValues(85, 115, 1, 10, true)
        self.rbsHeightSlider.onRelease = function(slider)
            local c = BridgeAppearance.candidate
            pcall(function() Bridge.setRbsShape(c.rbsWeight, c.rbsHeight) end)
        end
        self:addControl(self.rbsHeightSlider)
        self.rbsDefaultBtn = ISButton:new(PAD, 0, 10, BTN_H, sizeLabel("RBSDefault", "Default"),
            self, BridgeAppearanceForm.onRbsDefault)
        self.rbsDefaultBtn:initialise()
        self.rbsDefaultBtn:instantiate()
        self:addControl(self.rbsDefaultBtn)
    end

    self.hairCombo = nil
    local hairEntries = BridgeAppearance.Catalog.hairEntries()
    if #hairEntries > 0 then
        self.hairCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onHair)
        self.hairCombo:initialise()
        for _, e in ipairs(hairEntries) do
            self.hairCombo:addOptionWithData(tostring(e.label), e.name)
        end
        self:addControl(self.hairCombo)
    end

    self.hairColorBtn = ISButton:new(PAD, 0, COLOR_BTN_W, BTN_H, "", self, BridgeAppearanceForm.onHairColor)
    self.hairColorBtn:initialise()
    self.hairColorBtn:instantiate()
    self:addControl(self.hairColorBtn)

    self.beardCombo = nil
    self.beardColorBtn = nil
    if BridgeData.isMale(BridgeAppearance.uiStore()) then
        local beardEntries = {}
        pcall(function()
            if BridgeWindow ~= nil and type(BridgeWindow.beardStyles) == "function" then
                beardEntries = BridgeWindow.beardStyles()
            end
        end)
        if type(beardEntries) ~= "table" then beardEntries = {} end
        if #beardEntries > 0 then
            self.beardCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onBeard)
            self.beardCombo:initialise()
            for _, e in ipairs(beardEntries) do
                self.beardCombo:addOptionWithData(tostring(e.label), e.id)
            end
            self:addControl(self.beardCombo)
        end
        self.beardColorBtn = ISButton:new(PAD, 0, COLOR_BTN_W, BTN_H, "", self, BridgeAppearanceForm.onBeardColor)
        self.beardColorBtn:initialise()
        self.beardColorBtn:instantiate()
        self:addControl(self.beardColorBtn)
    end

    self.faceCombo = nil
    if BridgeData.spnccFaces(self.gender) ~= nil then
        self.faceCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onFace)
        self.faceCombo:initialise()
        for _, e in ipairs(BridgeAppearance.Catalog.faceEntries()) do
            self.faceCombo:addOptionWithData(tostring(e.label), e.name)
        end
        self:addControl(self.faceCombo)
    end

    self.detailCombo = nil
    self.detailAddBtn = nil
    self.detailRemoveBtn = nil
    self.detailClearBtn = nil
    self.detailLines = {}
    self.detailLabelByName = {}
    local detailEntries = BridgeAppearance.Catalog.detailEntries()
    for _, e in ipairs(detailEntries) do self.detailLabelByName[e.name] = e.label end
    if BridgeData.spnccDetails(self.gender) ~= nil and #detailEntries > 0 then
        self.detailCombo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onDetailSelect)
        self.detailCombo:initialise()
        for _, e in ipairs(detailEntries) do
            self.detailCombo:addOptionWithData(tostring(e.label), e.name)
        end
        self:addControl(self.detailCombo)
        self.detailAddBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("PregameAdd"), self, BridgeAppearanceForm.onDetailAdd)
        self.detailAddBtn:initialise()
        self.detailAddBtn:instantiate()
        self:addControl(self.detailAddBtn)
        self.detailRemoveBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("PregameRemove"), self, BridgeAppearanceForm.onDetailRemove)
        self.detailRemoveBtn:initialise()
        self.detailRemoveBtn:instantiate()
        self:addControl(self.detailRemoveBtn)
        self.detailClearBtn = ISButton:new(PAD, 0, 10, BTN_H, tr("AppearanceClearDetails"), self, BridgeAppearanceForm.onDetailClear)
        self.detailClearBtn:initialise()
        self.detailClearBtn:instantiate()
        self:addControl(self.detailClearBtn)
        self:addLabel("detailList", tr("PregameSelected"))
    end

    local defs = rawget(_G, "MakeUpDefinitions")
    if defs ~= nil and type(defs.categories) == "table" and type(defs.makeup) == "table" then
        local order = { "FullFace", "Eyes", "EyesShadow", "Lips" }
        for _, cat in ipairs(order) do
            local info = defs.categories[cat]
            if info ~= nil then
                local combo = ISComboBox:new(PAD, 0, 10, BTN_H, self, BridgeAppearanceForm.onMakeup)
                combo:initialise()
                combo.category = cat
                combo:addOptionWithData(tr("AppearanceNone"), nil)
                for _, m in ipairs(defs.makeup) do
                    if m.category == cat then
                        combo:addOptionWithData(gameText("MakeUpType_" .. tostring(m.name), tostring(m.name)), m.item)
                    end
                end
                self:addControl(combo)
                self.makeupCombos[cat] = combo
                self.makeupOrder[#self.makeupOrder + 1] = cat
                self:addLabel("makeup_" .. cat, gameText("MakeUpCategory_" .. tostring(info.name), cat))
            end
        end
    end

    self:bindHover(self.skinCombo, function(c, data) c.skin = data end)
    self:bindHover(self.muscleCombo, function(c, data) c.muscle = tonumber(data) or 0 end)
    self:bindHover(self.speciesCombo, function(c, data) c.fur = (data ~= "Hooman") and data or nil end)
    self:bindHover(self.hairCombo, function(c, data) c.hair = data end)
    self:bindHover(self.beardCombo, function(c, data) c.beard = data end)
    self:bindHover(self.faceCombo, function(c, data) c.face = data end)
    self:bindHover(self.detailCombo, function(c, data)
        local out = {}
        for i, name in ipairs(c.details or {}) do out[i] = name end
        if data ~= nil then
            local present = false
            for _, name in ipairs(out) do if name == data then present = true break end end
            if not present then out[#out + 1] = data end
        end
        c.details = out
    end)
    for _, cat in ipairs(self.makeupOrder) do
        local combo = self.makeupCombos[cat]
        local category = cat
        self:bindHover(combo, function(c, data)
            local out = {}
            for _, itemType in ipairs(c.makeup or {}) do
                local meta = nil
                pcall(function() meta = BridgeData.makeupMeta(itemType) end)
                if meta == nil or meta.category ~= category then out[#out + 1] = itemType end
            end
            if data ~= nil then out[#out + 1] = data end
            c.makeup = out
        end)
    end

    self:refresh()
end

function BridgeAppearanceForm:prerender()
    ISPanel.prerender(self)
    self:setStencilRect(0, 0, self.width, self.height)
end

function BridgeAppearanceForm:render()
    ISUIElement.render(self)
    self:clearStencilRect()
end

function BridgeAppearanceForm:onMouseWheel(del)
    self:setYScroll(self:getYScroll() - del * 40)
end

function BridgeAppearanceForm:selectedDetail()
    local combo = self.detailCombo
    if combo == nil then return nil end
    local name = combo:getSelectedData()
    if type(name) ~= "string" or name == "" then return nil end
    return name
end

function BridgeAppearanceForm:ensureDetailLine(i)
    local line = self.detailLines[i]
    if line == nil then
        line = ISLabel:new(PAD, 0, FONT_S, "", 0.82, 0.82, 0.82, 1, UIFont.Small, true)
        line:initialise()
        self:addChild(line)
        self.detailLines[i] = line
    end
    return line
end

function BridgeAppearanceForm:refreshDetailList()
    local details = BridgeAppearance.candidate.details or {}
    for i, name in ipairs(details) do
        local line = self:ensureDetailLine(i)
        local label = self.detailLabelByName[name] or name
        if type(line.setNameWithoutMoving) == "function" then
            line:setNameWithoutMoving("- " .. tostring(label))
        else
            line:setName("- " .. tostring(label))
        end
    end
    for i = #details + 1, #self.detailLines do
        self.detailLines[i]:setVisible(false)
    end
end

function BridgeAppearanceForm:refreshDetailButtons()
    local name = self:selectedDetail()
    local has = name ~= nil and BridgeAppearance.hasDetail(name)
    if self.detailAddBtn ~= nil then
        self.detailAddBtn:setEnable(name ~= nil and not has)
    end
    if self.detailRemoveBtn ~= nil then
        self.detailRemoveBtn:setEnable(name ~= nil and has)
    end
    if self.detailClearBtn ~= nil then
        local any = type(BridgeAppearance.candidate.details) == "table" and #BridgeAppearance.candidate.details > 0
        self.detailClearBtn:setEnable(any)
    end
    self:refreshDetailList()
end

function BridgeAppearanceForm:refreshVoice()
    local combo = self.voiceCombo
    if combo == nil then return end
    local voice = BridgeAppearance.candidate.voice
    if type(voice) ~= "table" then voice = BridgeData.voiceOf(BridgeAppearance.uiStore()) end
    local ty = tonumber(voice.type) or 0
    local idx = nil
    if type(combo.options) == "table" then
        for i = 1, #combo.options do
            local data = combo:getOptionData(i)
            if type(data) == "table" and tostring(data.prefix) == tostring(voice.prefix)
                and (tonumber(data.type) or 0) == ty
                and tostring(data.name) == tostring(voice.name) then
                idx = i
                break
            end
        end
    end
    if idx == nil then
        combo:addOptionWithData(tostring(voice.name or voice.prefix) .. " (missing)",
            { name = voice.name, prefix = voice.prefix, type = ty,
              pitch = tonumber(voice.pitch) or 0, bodyType = 0 })
        idx = #combo.options
    end
    combo.selected = idx
end

function BridgeAppearanceForm:refresh()
    self.filling = true
    local c = BridgeAppearance.candidate
    if self.skinCombo ~= nil then self.skinCombo:selectData(c.skin) end
    if self.muscleCombo ~= nil then self.muscleCombo:selectData(c.muscle) end
    if self.speciesCombo ~= nil then
        local fur = c.fur
        if fur == nil then fur = BridgeAppearance.furSpeciesOf(Bridge.body) end
        self.speciesCombo:selectData(fur)
    end
    if self.voiceCombo ~= nil then self:refreshVoice() end
    if self.animSetCombo ~= nil then
        local animSet = c.animSet or "default"
        self.animSetCombo:selectData(animSet)
        if self.animSetCombo:getSelectedData() ~= animSet then
            self.animSetCombo:selectData("default")
        end
    end
    if self.hairCombo ~= nil then self.hairCombo:selectData(c.hair) end
    if self.beardCombo ~= nil then self.beardCombo:selectData(c.beard) end
    if self.faceCombo ~= nil then
        self.faceCombo:selectData(c.face or "")
        if type(self.faceCombo.selected) ~= "number" or self.faceCombo.selected < 1 then
            self.faceCombo.selected = 1
            c.face = nil
        end
    end
    for cat, combo in pairs(self.makeupCombos) do
        local current = nil
        for _, t in ipairs(c.makeup or {}) do
            local m = BridgeData.makeupMeta(t)
            if m ~= nil and m.category == cat then current = t break end
        end
        combo:selectData(current)
    end
    if self.hairColorBtn ~= nil then
        paintColorButton(self.hairColorBtn, c.hairColor or BridgeData.DEFAULT_HAIR_COLOR)
    end
    if self.beardColorBtn ~= nil then
        paintColorButton(self.beardColorBtn, c.beardColor or BridgeData.beardColorOf(BridgeAppearance.uiStore()))
    end
    if self.detailCombo ~= nil then
        if type(self.detailCombo.selected) ~= "number" or self.detailCombo.selected < 1 then
            self.detailCombo.selected = 1
        end
        self:refreshDetailButtons()
    end
    if self.sizeOn then self:refreshSize() end
    if self.rbsOn then self:refreshRbs() end
    self.filling = false
    self:layout()
end

function BridgeAppearanceForm:refreshRbs()
    if not self.rbsOn then return end
    local compat = BridgeRealBodyShapeCompat
    if compat == nil then return end
    local c = BridgeAppearance.candidate
    local index = compat.stepIndex(c.rbsWeight)
    if self.rbsBodySlider ~= nil then self.rbsBodySlider:setCurrentValue(index, true) end
    if self.rbsHeightSlider ~= nil then
        local h = c.rbsHeight or 1.0
        self.rbsHeightSlider:setCurrentValue(math.floor(h * 100 + 0.5), true)
    end
    self:refreshRbsLabels()
end

local function setLabelText(label, text)
    if label == nil then return end
    label.name = text
    pcall(function() label:setName(text) end)
end

function BridgeAppearanceForm:refreshRbsLabels()
    if not self.rbsOn then return end
    local compat = BridgeRealBodyShapeCompat
    if compat == nil then return end
    local c = BridgeAppearance.candidate
    local steps = compat.steps()
    local index = compat.stepIndex(c.rbsWeight)
    local step = steps[index]
    local bodyText = step ~= nil and sizeLabel("RBSStep" .. index, tostring(step.name or step.kg)) or ""
    local heightText = c.rbsHeight ~= nil and string.format("%.2f", c.rbsHeight) or "1.00"
    setLabelText(self.labels.rbsBodyValue, bodyText)
    setLabelText(self.labels.rbsHeightValue, heightText)
end

function BridgeAppearanceForm:onRbsBody(value)
    if self.filling then return end
    local compat = BridgeRealBodyShapeCompat
    if compat == nil then return end
    local steps = compat.steps()
    local i = math.floor((tonumber(value) or 1) + 0.5)
    if i < 1 then i = 1 end
    if i > #steps then i = #steps end
    local step = steps[i]
    if step == nil then return end
    BridgeAppearance.candidate.rbsWeight = step.kg
    self:refreshRbsLabels()
end

function BridgeAppearanceForm:onRbsHeight(value)
    if self.filling then return end
    local n = tonumber(value)
    if n == nil then return end
    BridgeAppearance.candidate.rbsHeight = n / 100
    self:refreshRbsLabels()
end

function BridgeAppearanceForm:onRbsDefault()
    if self.filling then return end
    BridgeAppearance.candidate.rbsWeight = 68
    BridgeAppearance.candidate.rbsHeight = 1.0
    self:refreshRbs()
    pcall(function() Bridge.setRbsShape(68, 1.0) end)
end

function BridgeAppearanceForm:sizeBaseline()
    local compat = sizeCompat()
    if compat == nil then return nil end
    return compat.neutralProfile()
end

function BridgeAppearanceForm:sizeCurrent()
    local c = BridgeAppearance.candidate
    if type(c.vsmBody) == "table" then return c.vsmBody end
    return self:sizeBaseline()
end

function BridgeAppearanceForm:setSizeEntryText(box, value)
    if box == nil then return end
    local text = tostring(value)
    if box:getText() ~= text then box:setText(text) end
end

function BridgeAppearanceForm:refreshSize()
    if not self.sizeOn then return end
    local compat = sizeCompat()
    if compat == nil then return end
    local profile = BridgeAppearance.candidate.vsmBody
    if type(profile) ~= "table" then profile = compat.neutralProfile() end
    if type(profile) ~= "table" then return end
    local was = self.filling
    self.filling = true
    if self.heightEntry ~= nil then
        self:setSizeEntryText(self.heightEntry, profile.height)
    end
    if self.sizeSliders.shape ~= nil then self.sizeSliders.shape:setCurrentValue(profile.shape, true) end
    if self.sizeSliders.muscle ~= nil then self.sizeSliders.muscle:setCurrentValue(profile.muscle, true) end
    self:setSizeEntryText(self.sizeEntries.shape, profile.shape)
    self:setSizeEntryText(self.sizeEntries.muscle, profile.muscle)
    for i, slider in ipairs(self.sizeDetailSliders) do
        local value = compat.detailAt(profile.details, i)
        slider:setCurrentValue(value, true)
        self:setSizeEntryText(self.sizeEntries.details[i], value)
    end
    if self.modelCombo ~= nil then self.modelCombo:selectData(profile.bodyModel) end
    if self.sizeUndoBtn ~= nil then self.sizeUndoBtn:setEnable(self.vsmUndo ~= nil) end
    self.filling = was
end

function BridgeAppearanceForm:sizeEdit(field, value)
    if self.filling then return end
    local compat = sizeCompat()
    if compat == nil then return end
    local current = self:sizeCurrent()
    if type(current) ~= "table" then return end
    self.vsmUndo = compat.copyProfile(current)
    local nextValue = compat.copyProfile(current)
    if nextValue == nil then return end
    nextValue[field] = value
    local clean = compat.cleanProfile(nextValue)
    if clean == nil then return end
    BridgeAppearance.candidate.vsmBody = clean
    self:refreshSize()
    BridgeAppearance.updateSizePreview()
end

function BridgeAppearanceForm:sizeEditDetail(index, value)
    if self.filling then return end
    local compat = sizeCompat()
    if compat == nil then return end
    local current = self:sizeCurrent()
    if type(current) ~= "table" then return end
    self.vsmUndo = compat.copyProfile(current)
    local nextValue = compat.copyProfile(current)
    if nextValue == nil then return end
    nextValue.details = compat.detailSet(nextValue.details, index, value)
    local clean = compat.cleanProfile(nextValue)
    if clean == nil then return end
    BridgeAppearance.candidate.vsmBody = clean
    self:refreshSize()
    BridgeAppearance.updateSizePreview()
end

function BridgeAppearanceForm:applySizeHeight(box)
    if self.filling or box == nil then return end
    local n = tonumber(box:getText())
    if n == nil then
        self:refreshSize()
        return
    end
    self:sizeEdit("height", math.floor(n + 0.5))
end

function BridgeAppearanceForm:onSizeHeightMinus()
    local compat = sizeCompat()
    local profile = self:sizeCurrent()
    if compat == nil or type(profile) ~= "table" then return end
    self:sizeEdit("height", profile.height - 1)
end

function BridgeAppearanceForm:onSizeHeightPlus()
    local compat = sizeCompat()
    local profile = self:sizeCurrent()
    if compat == nil or type(profile) ~= "table" then return end
    self:sizeEdit("height", profile.height + 1)
end

function BridgeAppearanceForm:onSizeShape(value)
    self:sizeEdit("shape", math.floor((tonumber(value) or 0) + 0.5))
end

function BridgeAppearanceForm:onSizeMuscle(value)
    self:sizeEdit("muscle", math.floor((tonumber(value) or 0) + 0.5))
end

function BridgeAppearanceForm:onSizeDetail(index, value)
    self:sizeEditDetail(index, math.floor((tonumber(value) or 0) + 0.5))
end

function BridgeAppearanceForm:applySizeText(box, commit)
    if self.filling or box == nil then return end
    local n = tonumber(box:getText())
    if n == nil then
        if commit then self:refreshSize() end
        return
    end
    local compat = sizeCompat()
    if compat == nil then return end
    local current = self:sizeCurrent()
    if type(current) ~= "table" then return end
    self.vsmUndo = compat.copyProfile(current)
    local nextValue = compat.copyProfile(current)
    if nextValue == nil then return end
    if box.sizeIndex ~= nil then
        nextValue.details = compat.detailSet(nextValue.details, box.sizeIndex, n)
    elseif box.sizeField ~= nil then
        nextValue[box.sizeField] = math.floor(n + 0.5)
    else
        return
    end
    local clean = compat.cleanProfile(nextValue)
    if clean == nil then return end
    BridgeAppearance.candidate.vsmBody = clean
    if self.sizeUndoBtn ~= nil then self.sizeUndoBtn:setEnable(true) end
    if commit then
        self:refreshSize()
    else
        local slider = nil
        local value = nil
        if box.sizeField ~= nil then
            slider = self.sizeSliders[box.sizeField]
            value = clean[box.sizeField]
        else
            slider = self.sizeDetailSliders[box.sizeIndex]
            value = compat.detailAt(clean.details, box.sizeIndex)
        end
        if slider ~= nil then slider:setCurrentValue(value, true) end
    end
    BridgeAppearance.updateSizePreview()
end

function BridgeAppearanceForm:onSizeTextChange(box)
    self:applySizeText(box, false)
end

function BridgeAppearanceForm:commitSizeText(box)
    self:applySizeText(box, true)
end

function BridgeAppearanceForm:onSizeShapeReset()
    local baseline = self:sizeBaseline()
    if baseline == nil then return end
    self:sizeEdit("shape", baseline.shape)
end

function BridgeAppearanceForm:onSizeMuscleReset()
    local baseline = self:sizeBaseline()
    if baseline == nil then return end
    self:sizeEdit("muscle", baseline.muscle)
end

function BridgeAppearanceForm:onSizeDetailReset(index)
    local baseline = self:sizeBaseline()
    local compat = sizeCompat()
    if baseline == nil or compat == nil then return end
    self:sizeEditDetail(index, compat.detailAt(baseline.details, index))
end

function BridgeAppearanceForm:onSizeGroup(index)
    index = tonumber(index) or 1
    if self.sizeActiveGroup == index then return end
    self.sizeActiveGroup = index
    self:layout()
end

function BridgeAppearanceForm:onSizeModel(combo)
    if self.filling or combo == nil then return end
    local data = combo:getSelectedData()
    if type(data) ~= "string" then return end
    self:sizeEdit("bodyModel", data)
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:onSizeReset()
    if self.filling then return end
    local compat = sizeCompat()
    if compat == nil then return end
    local current = self:sizeCurrent()
    if type(current) == "table" then self.vsmUndo = compat.copyProfile(current) end
    local neutral = compat.neutralProfile()
    if neutral == nil then return end
    BridgeAppearance.candidate.vsmBody = neutral
    self:refreshSize()
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:onSizeUndo()
    if self.filling then return end
    local compat = sizeCompat()
    if compat == nil or self.vsmUndo == nil then return end
    local previous = compat.copyProfile(self.vsmUndo)
    self.vsmUndo = nil
    if previous == nil then return end
    BridgeAppearance.candidate.vsmBody = previous
    self:refreshSize()
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:layout()
    local furry = BridgeAppearance.furrySelected()
    local w = self.width
    local scrollW = 18
    if w > 60 then
        if self.__bridgeScrollBars ~= true then
            local ok = pcall(function() self:addScrollBars() end)
            if ok then self.__bridgeScrollBars = true end
        end
        pcall(function() self:setScrollChildren(true) end)
        if self.vscroll ~= nil then
            pcall(function()
                self.vscroll:setX(w - 17)
                self.vscroll:setY(0)
                self.vscroll:setWidth(17)
                self.vscroll:setHeight(self.height)
            end)
        end
    else
        scrollW = 0
    end
    local controlW = w - PAD * 2 - LABEL_W - scrollW
    if controlW < 60 then controlW = 60 end
    local comboList = {
        self.skinCombo, self.muscleCombo, self.speciesCombo, self.voiceCombo,
        self.animSetCombo,
        self.hairCombo, self.beardCombo, self.faceCombo, self.detailCombo,
        self.modelCombo,
    }
    for _, cat in ipairs(self.makeupOrder or {}) do
        comboList[#comboList + 1] = self.makeupCombos[cat]
    end
    local comboTextW = 0
    for _, combo in ipairs(comboList) do
        if combo ~= nil then
            local index = tonumber(combo.selected) or 1
            local width = textW(UIFont.Small, comboLabel(combo, index))
            if width > comboTextW then comboTextW = width end
        end
    end
    local uniformComboW = math.floor(comboTextW + 36)
    if uniformComboW < 160 then uniformComboW = 160 end
    if uniformComboW > 240 then uniformComboW = 240 end
    if uniformComboW > controlW then uniformComboW = controlW end
    local scroll = 0
    pcall(function() scroll = self:getYScroll() end)

    for _, h in pairs(self.headings) do h:setVisible(false) end
    for _, d in pairs(self.dividers) do d:setVisible(false) end
    for _, l in pairs(self.labels) do l:setVisible(false) end
    for _, l in ipairs(self.detailLines or {}) do l:setVisible(false) end
    for _, c in ipairs(self.controls) do c:setVisible(false) end
    if self.heightUnit ~= nil then self.heightUnit:setVisible(false) end
    if self.sizeGroupDivider ~= nil then self.sizeGroupDivider:setVisible(false) end

    local y = PAD

    local function heading(key)
        local h = self.headings[key]
        local d = self.dividers[key]
        if key ~= "body" then y = y + PAD end
        self.sectionY[key] = y
        h:setX(PAD)
        h:setY(y)
        h:setVisible(true)
        y = y + FONT_S + 3
        d:setX(PAD)
        d:setY(y)
        d:setWidth(w - PAD * 2 - scrollW)
        d:setVisible(true)
        y = y + 6
    end

    local function row(key, control, width)
        if control == nil then return end
        local lab = self.labels[key]
        if lab ~= nil then
            lab:setX(PAD)
            lab:setY(y + 3)
            lab:setVisible(true)
        end
        local cw = width
        if cw == nil then
            if type(control.options) == "table" then
                cw = uniformComboW
            else
                cw = controlW
            end
        end
        control:setVisible(true)
        control:setX(PAD + LABEL_W)
        control:setY(y)
        control:setWidth(cw)
        control:setHeight(BTN_H)
        control.openUpwards = y > self.height * 0.55
        y = y + BTN_H + 3
    end

    heading("body")
    if not furry then
        row("skin", self.skinCombo)
        row("muscle", self.muscleCombo)
    end
    row("species", self.speciesCombo)
    row("voice", self.voiceCombo)
    row("animSet", self.animSetCombo)

    local sizeMod = sizeCompat()
    local sizeVisible = (not furry) and self.sizeOn == true and sizeMod ~= nil
    if sizeVisible then
        heading("size")
        local entryW = 52
        local resetW = math.max(48, textW(UIFont.Small, sizeLabel("SizeRowReset", "Reset")) + 16)
        local gap = 4
        local fullSliderW = controlW - entryW - resetW - gap * 2
        if fullSliderW < 60 then fullSliderW = 60 end
        local sliderW = math.floor(fullSliderW * 0.5)
        if sliderW < 80 then sliderW = fullSliderW end
        local rowH = math.max(BTN_H, SLIDER_H)
        local heightLabel = self.labels.sizeHeight
        if heightLabel ~= nil then
            heightLabel:setX(PAD)
            heightLabel:setY(y + 3)
            heightLabel:setVisible(true)
        end
        local bx = PAD + LABEL_W
        self.heightMinusBtn:setVisible(true)
        self.heightMinusBtn:setX(bx)
        self.heightMinusBtn:setY(y)
        self.heightMinusBtn:setWidth(24)
        self.heightMinusBtn:setHeight(BTN_H)
        self.heightEntry:setVisible(true)
        self.heightEntry:setX(bx + 28)
        self.heightEntry:setY(y)
        self.heightEntry:setWidth(60)
        self.heightEntry:setHeight(BTN_H)
        self.heightPlusBtn:setVisible(true)
        self.heightPlusBtn:setX(bx + 92)
        self.heightPlusBtn:setY(y)
        self.heightPlusBtn:setWidth(24)
        self.heightPlusBtn:setHeight(BTN_H)
        self.heightUnit:setVisible(true)
        self.heightUnit:setX(bx + 120)
        self.heightUnit:setY(y + 3)
        y = y + BTN_H + 3

        local modelLabel = self.labels.sizeModel
        if modelLabel ~= nil then
            modelLabel:setX(PAD)
            modelLabel:setY(y + 3)
            modelLabel:setVisible(true)
        end
        self.modelCombo:setVisible(true)
        self.modelCombo:setX(PAD + LABEL_W)
        self.modelCombo:setY(y)
        self.modelCombo:setWidth(uniformComboW)
        self.modelCombo:setHeight(BTN_H)
        self.modelCombo.openUpwards = y > self.height * 0.55
        y = y + BTN_H + 3

        local function sliderRow(key, slider, box, reset)
            local label = self.labels[key]
            if label ~= nil then
                label:setX(PAD)
                label:setY(y + 3)
                label:setVisible(true)
            end
            slider:setVisible(true)
            slider:setX(PAD + LABEL_W)
            slider:setY(y + math.floor((rowH - SLIDER_H) / 2))
            slider:setWidth(sliderW)
            slider:setHeight(SLIDER_H)
            local boxX = PAD + LABEL_W + sliderW + gap
            box:setVisible(true)
            box:setX(boxX)
            box:setY(y + math.floor((rowH - BTN_H) / 2))
            box:setWidth(entryW)
            box:setHeight(BTN_H)
            reset:setVisible(true)
            reset:setX(boxX + entryW + gap)
            reset:setY(y + math.floor((rowH - BTN_H) / 2))
            reset:setWidth(resetW)
            reset:setHeight(BTN_H)
            y = y + rowH + 3
        end

        sliderRow("sizeShape", self.sizeSliders.shape, self.sizeEntries.shape, self.sizeShapeReset)
        sliderRow("sizeMuscle", self.sizeSliders.muscle, self.sizeEntries.muscle, self.sizeMuscleReset)

        y = y + PAD + 4
        local groupGap = 4
        local gx = PAD
        local gy = y
        for i, group in ipairs(sizeMod.GROUPS) do
            local button = self.sizeGroupButtons[i]
            if button ~= nil then
                local groupText = sizeLabel("SizeGroup_" .. group.id, group.id)
                local bw = math.max(56, textW(UIFont.Small, groupText) + 16)
                if gx > PAD and gx + bw > w - PAD - scrollW then
                    gx = PAD
                    gy = gy + BTN_H + groupGap
                end
                button:setVisible(true)
                button:setX(gx)
                button:setY(gy)
                button:setWidth(bw)
                button:setHeight(BTN_H)
                mark(button, i == self.sizeActiveGroup)
                gx = gx + bw + groupGap
            end
        end
        y = gy + BTN_H + 4
        if self.sizeGroupDivider ~= nil then
            self.sizeGroupDivider:setX(PAD)
            self.sizeGroupDivider:setY(y)
            self.sizeGroupDivider:setWidth(w - PAD * 2 - scrollW)
            self.sizeGroupDivider:setVisible(true)
            y = y + 6
        end

        local activeGroup = sizeMod.GROUPS[self.sizeActiveGroup] or sizeMod.GROUPS[1]
        if activeGroup ~= nil then
            for _, index in ipairs(activeGroup.indexes) do
                local entry = sizeMod.DETAILS[index]
                if entry ~= nil then
                    sliderRow("sizeDetail_" .. entry.id, self.sizeDetailSliders[index],
                        self.sizeEntries.details[index], self.sizeDetailResets[index])
                end
            end
        end

        local maxBtnW = math.floor((controlW - gap) / 2)
        local resetBtnW = math.max(80, textW(UIFont.Small, sizeLabel("SizeReset", "Reset size")) + 20)
        local undoBtnW = math.max(80, textW(UIFont.Small, sizeLabel("SizeUndo", "Undo last")) + 20)
        if resetBtnW > maxBtnW then resetBtnW = maxBtnW end
        if undoBtnW > maxBtnW then undoBtnW = maxBtnW end
        local btnX = PAD + LABEL_W
        self.sizeResetBtn:setVisible(true)
        self.sizeResetBtn:setX(btnX)
        self.sizeResetBtn:setY(y)
        self.sizeResetBtn:setWidth(resetBtnW)
        self.sizeResetBtn:setHeight(BTN_H)
        self.sizeUndoBtn:setVisible(true)
        self.sizeUndoBtn:setX(btnX + resetBtnW + gap)
        self.sizeUndoBtn:setY(y)
        self.sizeUndoBtn:setWidth(undoBtnW)
        self.sizeUndoBtn:setHeight(BTN_H)
        self.sizeUndoBtn:setEnable(self.vsmUndo ~= nil)
        y = y + BTN_H + 3
    end

    local rbsVisible = (not furry) and self.rbsOn == true
    if rbsVisible then
        heading("rbs")
        local rowH = math.max(BTN_H, SLIDER_H)
        local valueW = 96
        local sliderW = controlW - valueW - 4
        if sliderW < 80 then sliderW = 80 end
        local function rbsRow(key, slider, valueLabel)
            local lab = self.labels[key]
            if lab ~= nil then
                lab:setX(PAD)
                lab:setY(y + 3)
                lab:setVisible(true)
            end
            slider:setVisible(true)
            slider:setX(PAD + LABEL_W)
            slider:setY(y + math.floor((rowH - SLIDER_H) / 2))
            slider:setWidth(sliderW)
            slider:setHeight(SLIDER_H)
            if valueLabel ~= nil then
                valueLabel:setX(PAD + LABEL_W + sliderW + 4)
                valueLabel:setY(y + 3)
                valueLabel:setVisible(true)
            end
            y = y + rowH + 3
        end
        rbsRow("rbsBody", self.rbsBodySlider, self.labels.rbsBodyValue)
        rbsRow("rbsHeight", self.rbsHeightSlider, self.labels.rbsHeightValue)
        self.rbsDefaultBtn:setVisible(true)
        self.rbsDefaultBtn:setX(PAD + LABEL_W)
        self.rbsDefaultBtn:setY(y)
        self.rbsDefaultBtn:setWidth(math.max(80, textW(UIFont.Small, sizeLabel("RBSDefault", "Default")) + 20))
        self.rbsDefaultBtn:setHeight(BTN_H)
        y = y + BTN_H + PAD
    end
    self.sectionVisible.rbs = rbsVisible

    local hairVisible = (not furry) and self.hairCombo ~= nil and self.hairColorBtn ~= nil
    if hairVisible then
        heading("hair")
        row("hairStyle", self.hairCombo)
        row("hairColor", self.hairColorBtn, COLOR_BTN_W)
    end

    local beardVisible = (not furry) and self.beardCombo ~= nil and self.beardColorBtn ~= nil
    if beardVisible then
        heading("beard")
        row("beardStyle", self.beardCombo)
        row("beardColor", self.beardColorBtn, COLOR_BTN_W)
    end

    local faceVisible = (not furry) and self.faceCombo ~= nil
    if faceVisible then
        heading("face")
        row("face", self.faceCombo)
    end

    local detailsVisible = (not furry) and self.detailCombo ~= nil
    if detailsVisible then
        heading("details")
        row("detail", self.detailCombo)
        if self.detailAddBtn ~= nil and self.detailRemoveBtn ~= nil and self.detailClearBtn ~= nil then
            local gap = 4
            local bw = math.floor((controlW - gap) / 2)
            local bx = PAD + LABEL_W
            self.detailAddBtn:setVisible(true)
            self.detailAddBtn:setX(bx)
            self.detailAddBtn:setY(y)
            self.detailAddBtn:setWidth(bw)
            self.detailAddBtn:setHeight(BTN_H)
            self.detailRemoveBtn:setVisible(true)
            self.detailRemoveBtn:setX(bx + bw + gap)
            self.detailRemoveBtn:setY(y)
            self.detailRemoveBtn:setWidth(controlW - bw - gap)
            self.detailRemoveBtn:setHeight(BTN_H)
            y = y + BTN_H + 3
            self.detailClearBtn:setVisible(true)
            self.detailClearBtn:setX(bx)
            self.detailClearBtn:setY(y)
            self.detailClearBtn:setWidth(controlW)
            self.detailClearBtn:setHeight(BTN_H)
            y = y + BTN_H + 3
        end
        local details = BridgeAppearance.candidate.details or {}
        if #details > 0 then
            local head = self.labels.detailList
            if head ~= nil then
                head:setX(PAD)
                head:setY(y)
                head:setVisible(true)
                y = y + FONT_S + 3
            end
            for i = 1, #details do
                local line = self.detailLines[i]
                if line ~= nil then
                    line:setX(PAD + 10)
                    line:setY(y)
                    line:setVisible(true)
                    y = y + FONT_S + 2
                end
            end
            y = y + PAD
        end
    end

    local makeupVisible = (not furry) and #self.makeupOrder > 0
    if makeupVisible then
        heading("makeup")
        for _, cat in ipairs(self.makeupOrder) do
            row("makeup_" .. cat, self.makeupCombos[cat])
        end
    end

    self.sectionVisible.body = true
    self.sectionVisible.size = sizeVisible
    self.sectionVisible.hair = hairVisible
    self.sectionVisible.beard = beardVisible
    self.sectionVisible.face = faceVisible
    self.sectionVisible.details = detailsVisible
    self.sectionVisible.makeup = makeupVisible

    for _, combo in ipairs(comboList) do
        if combo ~= nil then combo:setWidth(uniformComboW) end
    end
    self.contentH = y + PAD
    pcall(function() self:setScrollHeight(math.max(self.contentH, self.height)) end)
    pcall(function() self:setYScroll(scroll) end)
end

function BridgeAppearanceForm:minHeight()
    return FORM_MIN_H
end

function BridgeAppearanceForm:scrollTo(key)
    if key == nil then key = "body" end
    if self.sectionVisible[key] ~= true then key = "body" end
    local y = self.sectionY[key] or 0
    pcall(function() self:setYScroll(-math.max(0, y - PAD)) end)
end

function BridgeAppearanceForm:onSkin(combo)
    if self.filling then return end
    BridgeAppearance.setSkin(combo:getSelectedData())
end

function BridgeAppearanceForm:onMuscle(combo)
    if self.filling then return end
    BridgeAppearance.setMuscle(combo:getSelectedData())
end

function BridgeAppearanceForm:onSpecies(combo)
    if self.filling then return end
    BridgeAppearance.candidate.fur = combo:getSelectedData()
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearanceForm:onVoice(combo)
    if self.filling then return end
    local sel = combo:getSelectedData()
    if type(sel) ~= "table" then return end
    local voice = {
        name = tostring(sel.name),
        prefix = tostring(sel.prefix),
        type = tonumber(sel.type) or 0,
        pitch = math.floor((tonumber(sel.pitch) or 0) + 0.5),
    }
    BridgeAppearance.candidate.voice = voice
    local player = nil
    pcall(function() player = IsoPlayer.getInstance() end)
    if Bridge.alive() and Bridge.body ~= nil and player ~= nil then
        pcall(function() BridgeSound.preview(Bridge.body, voice, "ShoutHey") end)
    end
end

function BridgeAppearanceForm:onHair(combo)
    if self.filling then return end
    BridgeAppearance.setHair(combo:getSelectedData())
end

function BridgeAppearanceForm:onAnimSet(combo)
    if self.filling then return end
    BridgeAppearance.candidate.animSet = combo:getSelectedData()
    BridgeAppearance.refreshPreview()
end

function BridgeAppearanceForm:onBeard(combo)
    if self.filling then return end
    BridgeAppearance.setBeard(combo:getSelectedData())
end

function BridgeAppearanceForm:onFace(combo)
    if self.filling then return end
    BridgeAppearance.setFace(combo:getSelectedData())
end

function BridgeAppearanceForm:onHairColor(button)
    if self.filling then return end
    BridgeAppearance.openColorPicker(button, "hair")
end

function BridgeAppearanceForm:onBeardColor(button)
    if self.filling then return end
    BridgeAppearance.openColorPicker(button, "beard")
end

function BridgeAppearanceForm:onDetailSelect(combo)
    if self.filling then return end
    self:refreshDetailButtons()
end

function BridgeAppearanceForm:onDetailAdd(button)
    if self.filling then return end
    local name = self:selectedDetail()
    if name ~= nil and not BridgeAppearance.hasDetail(name) then
        BridgeAppearance.toggleDetail(name)
    end
    self:refreshDetailButtons()
end

function BridgeAppearanceForm:onDetailRemove(button)
    if self.filling then return end
    local name = self:selectedDetail()
    if name ~= nil and BridgeAppearance.hasDetail(name) then
        BridgeAppearance.toggleDetail(name)
    end
    self:refreshDetailButtons()
end

function BridgeAppearanceForm:onDetailClear(button)
    if self.filling then return end
    BridgeAppearance.candidate.details = {}
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
end

function BridgeAppearanceForm:onMakeup(combo)
    if self.filling then return end
    BridgeAppearance.setMakeup(combo.category, combo:getSelectedData())
end

function BridgeAppearanceForm:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    return o
end



BridgeAppearance.Window = ISCollapsableWindow:derive("BridgeAppearanceWindow")

BridgeAppearance.ZOOM_MIN = 0
BridgeAppearance.ZOOM_MAX = 20
BridgeAppearance.ZOOM_STEP = 4
BridgeAppearance.ZOOM = { body = 0, size = 0, rbs = 0, face = 18, hair = 16, beard = 18, details = 18, makeup = 20 }

local function zoomY(zoom)
    local z = zoom
    if z > 18 then z = 18 end
    local y = -0.5 + (z / 18) * (-0.375)
    if y < -0.875 then y = -0.875 end
    return y
end


function BridgeAppearance.buildTabs(host, opts)
    if host == nil then return end
    host.panel = ISTabPanel:new(0, 0, 10, 10)
    host.panel:initialise()
    host.panel.tabPadX = PAD
    host.panel.equalTabWidth = false
    host:addChild(host.panel)

    host.bodyView = BridgeAppearanceBody:new(0, 0, 10, 10)
    host.bodyView.tabKey = "body"
    if type(opts) == "table" and opts.noVoice == true then host.bodyView.hideVoice = true end
    if type(opts) == "table" and opts.noFur == true then host.bodyView.hideFur = true end
    host.bodyView:initialise()
    host.panel:addView(tr("AppearanceBody"), host.bodyView)

    host.faceView = nil
    if BridgeData.spnccFaces(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        host.faceView = BridgeAppearanceFace:new(0, 0, 10, 10)
        host.faceView.tabKey = "face"
        host.faceView:initialise()
        host.panel:addView(tr("AppearanceFace"), host.faceView)
    end

    host.hairView = BridgeAppearanceHair:new(0, 0, 10, 10)
    host.hairView.tabKey = "hair"
    host.hairView:initialise()
    host.panel:addView(tr("AppearanceHair"), host.hairView)

    host.beardView = nil
    if BridgeData.isMale(BridgeAppearance.uiStore()) then
        host.beardView = BridgeAppearanceBeard:new(0, 0, 10, 10)
        host.beardView.tabKey = "beard"
        host.beardView:initialise()
        host.panel:addView(tr("AppearanceBeard"), host.beardView)
    end

    host.detailView = nil
    if BridgeData.spnccDetails(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        host.detailView = BridgeAppearanceDetails:new(0, 0, 10, 10)
        host.detailView.tabKey = "details"
        host.detailView:initialise()
        host.panel:addView(tr("AppearanceDetails"), host.detailView)
    end

    host.makeupView = nil
    if BridgeData.makeupList() ~= nil then
        host.makeupView = BridgeAppearanceMakeup:new(0, 0, 10, 10)
        host.makeupView.tabKey = "makeup"
        host.makeupView:initialise()
        host.panel:addView(tr("AppearanceMakeup"), host.makeupView)
    end
end

function BridgeAppearance.buildForm(host, opts)
    if host == nil then return end
    host.form = BridgeAppearanceForm:new(0, 0, 10, 10)
    if type(opts) == "table" and opts.noVoice == true then host.form.hideVoice = true end
    if type(opts) == "table" and opts.noFur == true then host.form.hideFur = true end
    host.form:initialise()
    host:addChild(host.form)
end

function BridgeAppearance.Window:createChildren()
    ISCollapsableWindow.createChildren(self)

    for _, rw in ipairs({ self.resizeWidget or false, self.resizeWidget2 or false }) do
        if rw then
            local up, upOutside = rw.onMouseUp, rw.onMouseUpOutside
            rw.onMouseUp = function(widget, x, y)
                local r = up ~= nil and up(widget, x, y) or nil
                self:saveGeometry()
                return r
            end
            rw.onMouseUpOutside = function(widget, x, y)
                local r = upOutside ~= nil and upOutside(widget, x, y) or nil
                self:saveGeometry()
                return r
            end

            rw.resizeFunction = function(target, nw, nh)
                local sw = getCore():getScreenWidth()
                if target:getX() + nw > sw then nw = math.max(target.minimumWidth or 0, sw - target:getX()) end
                target:setWidth(nw)
                target:setHeight(nh)
            end
        end
    end

    self.preview = ISUI3DModel:new(PAD, PAD, PREVIEW_W, PREVIEW_H)
    self.preview:initialise()
    self.preview:instantiate()
    self:addChild(self.preview)
    pcall(function() self.preview:setState("idle") end)
    pcall(function() self.preview:setDirection(IsoDirections.S) end)
    pcall(function() self.preview:setIsometric(false) end)
    self.previewBack = getTexture("media/ui/avatarBackgroundWhite.png")

    BridgeAppearance.buildForm(self)

    self.zoomOutBtn = ISButton:new(PAD, 0, 30, BTN_H, "-", self, BridgeAppearance.Window.onZoomOut)
    self.zoomOutBtn:initialise()
    self.zoomOutBtn:instantiate()
    self.zoomOutBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.zoomOutBtn)
    self.zoomInBtn = ISButton:new(PAD, 0, 30, BTN_H, "+", self, BridgeAppearance.Window.onZoomIn)
    self.zoomInBtn:initialise()
    self.zoomInBtn:instantiate()
    self.zoomInBtn.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
    self:addChild(self.zoomInBtn)

    local D = IsoDirections or {}
    self.viewDirection = D.S
    self.viewButtons = {}
    local function viewButton(label, direction)
        local button = ISButton:new(PAD, 0, 10, BTN_H, label, self,
            function(window) window:setViewDirection(direction) end)
        button:initialise()
        button:instantiate()
        button.borderColor = { r = 1, g = 1, b = 1, a = 0.1 }
        self:addChild(button)
        self.viewButtons[#self.viewButtons + 1] = { button = button, direction = direction }
        return button
    end
    self.viewFrontBtn = viewButton(tr("ViewFront"), D.S)
    self.viewSideBtn = viewButton(tr("ViewSide"), D.E)
    self.viewBackBtn = viewButton(tr("ViewBack"), D.N)
    self:setViewDirection(D.S)

    self.applyText = tr("AppearanceApply")
    self.closeText = tr("Close")
    self.applyBtn = ISButton:new(0, 0, 10, BTN_H, self.applyText, self, BridgeAppearance.Window.onApply)
    self.applyBtn:initialise()
    self.applyBtn:instantiate()
    self:addChild(self.applyBtn)
    self.closeBtn = ISButton:new(0, 0, 10, BTN_H, self.closeText, self, BridgeAppearance.Window.onClose)
    self.closeBtn:initialise()
    self.closeBtn:instantiate()
    self:addChild(self.closeBtn)

    self.resetText = vanillaText("IGUI_WorldMapEditor_Reset", "Reset")
    self.resetBtn = ISButton:new(0, 0, 10, BTN_H, self.resetText, self, BridgeAppearance.Window.onReset)
    self.resetBtn:initialise()
    self.resetBtn:instantiate()
    self:addChild(self.resetBtn)

    self.saveText = vanillaText("UI_characreation_BuildSave", "Save")
    self.delText = vanillaText("UI_characreation_BuildDel", "Del")
    self.lookCombo = ISComboBox:new(0, 0, 10, BTN_H, self, BridgeAppearance.Window.onLook)
    self.lookCombo:initialise()
    self.lookCombo.openUpwards = true
    self.lookCombo.noSelectionText = ""
    self:addChild(self.lookCombo)
    self.saveBtn = ISButton:new(0, 0, 10, BTN_H, self.saveText, self, BridgeAppearance.Window.onSave)
    self.saveBtn:initialise()
    self.saveBtn:instantiate()
    if self.saveBtn.enableAcceptColor ~= nil then self.saveBtn:enableAcceptColor() end
    self:addChild(self.saveBtn)
    self.deleteBtn = ISButton:new(0, 0, 10, BTN_H, self.delText, self, BridgeAppearance.Window.onDelete)
    self.deleteBtn:initialise()
    self.deleteBtn:instantiate()
    if self.deleteBtn.enableCancelColor ~= nil then self.deleteBtn:enableCancelColor() end
    self.deleteBtn:setEnable(false)
    self:addChild(self.deleteBtn)

    if self.collapseButton ~= nil then self.collapseButton:setVisible(false) end
    if self.pinButton ~= nil then self.pinButton:setVisible(false) end
    if self.closeButton ~= nil then
        self.closeButton.anchorLeft = false
        self.closeButton.anchorRight = true
    end

    local mw, mh = self:minSize()
    self.minimumWidth, self.minimumHeight = mw, mh
    if self.width < mw then self:setWidth(mw) end
    if self.height < mh then self:setHeight(mh) end
    self:layout()
    self:applyTabVisibility()
    if BridgeWindow ~= nil and type(BridgeWindow.styleControls) == "function" then
        BridgeWindow.styleControls(self)
    end
end

local PREVIEW_MIN_H = 120

function BridgeAppearance.Window:footerWidths()
    local applyW = textW(UIFont.Small, self.applyText) + PAD * 3
    local closeW = textW(UIFont.Small, self.closeText) + PAD * 3
    local saveW = math.max(50, textW(UIFont.Small, self.saveText) + PAD * 2)
    local delW = math.max(50, textW(UIFont.Small, self.delText) + PAD * 2)
    local resetW = math.max(50, textW(UIFont.Small, self.resetText) + PAD * 2)
    return applyW, closeW, saveW, delW, resetW
end

function BridgeAppearance.Window:minSize()
    local th = self:titleBarHeight()
    local rh = self:resizeWidgetHeight()
    local footerH = BTN_H + PAD * 2
    local need = FORM_MIN_H
    if self.form ~= nil and type(self.form.minHeight) == "function" then need = self.form:minHeight() end
    local byForm = th + PAD + need + PAD + rh + footerH
    local byPreview = th + PAD + PREVIEW_MIN_H + PAD + BTN_H + PAD + rh + footerH
    local applyW, closeW, saveW, delW, resetW = self:footerWidths()
    local byFooter = PAD + 80 + PAD + saveW + PAD + delW + PAD + resetW + PAD + applyW + PAD + closeW + PAD
    return math.max(BridgeAppearance.MIN_WIDTH, byFooter),
        math.max(BridgeAppearance.MIN_HEIGHT, byForm, byPreview)
end



function BridgeAppearance.Window:layout()
    local th = self:titleBarHeight()
    local rh = self:resizeWidgetHeight()
    local footerH = BTN_H + PAD * 2



    local formX = PAD + PREVIEW_W + PAD
    local formW = self.width - formX - PAD
    if formW < 80 then formW = 80 end
    local formY = th + PAD
    local formH = self.height - formY - rh - footerH - PAD
    if formH < 40 then formH = 40 end

    local previewH = formH - BTN_H
    if previewH < 40 then previewH = 40 end
    self.previewH = previewH
    self.preview:setX(PAD)
    self.preview:setY(th + PAD)
    self.preview:setWidth(PREVIEW_W)
    self.preview:setHeight(previewH)

    if self.form ~= nil then
        self.form:setX(formX)
        self.form:setY(formY)
        self.form:setWidth(formW)
        self.form:setHeight(formH)
        self.form:layout()
    end

    local vy = th + PAD + previewH + PAD
    local row = { self.viewFrontBtn, self.viewSideBtn, self.viewBackBtn, self.zoomInBtn, self.zoomOutBtn }
    local vw = math.floor((PREVIEW_W - VIEW_GAP * 4) / 5)
    for i = 1, 5 do
        local button = row[i]
        if button ~= nil then
            button:setX(PAD + (i - 1) * (vw + VIEW_GAP))
            button:setY(vy)
            button:setWidth(vw)
            button:setHeight(BTN_H)
        end
    end

    local by = self.height - rh - footerH + PAD
    local applyW, closeW, saveW, delW, resetW = self:footerWidths()
    local gap = PAD

    if self.closeButton ~= nil then
        self.closeButton:setX(self.width - 1 - self.closeButton:getWidth())
        self.closeButton:setY(1)
    end

    self.closeBtn:setX(self.width - PAD - closeW)
    self.closeBtn:setY(by)
    self.closeBtn:setWidth(closeW)
    self.closeBtn:setHeight(BTN_H)
    self.applyBtn:setX(self.closeBtn:getX() - PAD - applyW)
    self.applyBtn:setY(by)
    self.applyBtn:setWidth(applyW)
    self.applyBtn:setHeight(BTN_H)
    self.resetBtn:setX(self.applyBtn:getX() - PAD - resetW)
    self.resetBtn:setY(by)
    self.resetBtn:setWidth(resetW)
    self.resetBtn:setHeight(BTN_H)

    local limit = self.resetBtn:getX() - gap
    local comboW = math.min(PREVIEW_W, limit - PAD - saveW - delW - gap * 2)
    if comboW < 80 then comboW = 80 end
    self.lookCombo:setX(PAD)
    self.lookCombo:setY(by)
    self.lookCombo:setWidth(comboW)
    self.lookCombo:setHeight(BTN_H)
    self.saveBtn:setX(PAD + comboW + gap)
    self.saveBtn:setY(by)
    self.saveBtn:setWidth(saveW)
    self.saveBtn:setHeight(BTN_H)
    self.deleteBtn:setX(self.saveBtn:getX() + saveW + gap)
    self.deleteBtn:setY(by)
    self.deleteBtn:setWidth(delW)
    self.deleteBtn:setHeight(BTN_H)
end

function BridgeAppearance.Window:onResize()
    local base = ISCollapsableWindow.onResize
    if type(base) == "function" then base(self) end
    if self.preview ~= nil then
        self:layout()
    end
end

function BridgeAppearance.Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.preview ~= nil then
        local py = self:titleBarHeight() + PAD
        local ph = self.previewH or PREVIEW_H
        self:drawRectBorder(PAD - 2, py - 2, PREVIEW_W + 4, ph + 4, 1, 0.25, 0.30, 0.36)
        self:drawTextureScaled(self.previewBack, PAD, py, PREVIEW_W, ph, 1, 0.4, 0.4, 0.4)
    end
end

function BridgeAppearance.Window:setZoom(zoom)
    if zoom == nil then zoom = 0 end
    if zoom < BridgeAppearance.ZOOM_MIN then zoom = BridgeAppearance.ZOOM_MIN end
    if zoom > BridgeAppearance.ZOOM_MAX then zoom = BridgeAppearance.ZOOM_MAX end
    self.zoom = zoom
    if self.preview ~= nil then
        pcall(function() self.preview:setZoom(zoom) end)
        pcall(function() self.preview:setYOffset(zoomY(zoom)) end)
        pcall(function() self.preview:setXOffset(0) end)
    end
    if self.zoomInBtn ~= nil then self.zoomInBtn:setEnable(zoom < BridgeAppearance.ZOOM_MAX) end
    if self.zoomOutBtn ~= nil then self.zoomOutBtn:setEnable(zoom > BridgeAppearance.ZOOM_MIN) end
end

function BridgeAppearance.Window:setViewDirection(direction)
    if direction == nil then return end
    self.viewDirection = direction
    if self.preview ~= nil then
        pcall(function() self.preview:setDirection(direction) end)
    end
    for _, entry in ipairs(self.viewButtons or {}) do
        if entry.button ~= nil then entry.button:setEnable(entry.direction ~= direction) end
    end
end

function BridgeAppearance.Window:applyTabZoom(key)
    local z = BridgeAppearance.ZOOM[key]
    if z == nil then z = 0 end
    self:setZoom(z)
end

function BridgeAppearance.Window:onZoomIn()
    self:setZoom((self.zoom or 0) + BridgeAppearance.ZOOM_STEP)
end

function BridgeAppearance.Window:onZoomOut()
    self:setZoom((self.zoom or 0) - BridgeAppearance.ZOOM_STEP)
end

function BridgeAppearance.Window:update()
    ISCollapsableWindow.update(self)
    if BridgeCar ~= nil and type(BridgeCar.inCarForMenu) == "function" and BridgeCar.inCarForMenu() then
        self:close()
        return
    end
    if self.lookCombo ~= nil then self:refreshLookButtons() end
    if type(BridgeAppearance.previewTick) == "function" then pcall(BridgeAppearance.previewTick) end
end

function BridgeAppearance.Window:refresh()
    if self.form ~= nil then self.form:refresh() end
end

function BridgeAppearance.Window:tabName(which)
    if which == "body" then return tr("AppearanceBody") end
    if which == "face" then return tr("AppearanceFace") end
    if which == "details" then return tr("AppearanceDetails") end
    if which == "makeup" then return tr("AppearanceMakeup") end
    if which == "beard" then return tr("AppearanceBeard") end
    return tr("AppearanceHair")
end

function BridgeAppearance.Window:selectTab(which)
    local key = which
    if key ~= "body" and key ~= "size" and key ~= "rbs" and key ~= "face" and key ~= "hair" and key ~= "beard"
        and key ~= "details" and key ~= "makeup" then
        key = "body"
    end
    if self.form ~= nil then self.form:scrollTo(key) end
    local visible = self.form ~= nil and self.form.sectionVisible[key] == true
    local zoom = visible and BridgeAppearance.ZOOM[key] or 0
    self:setZoom(zoom or 0)
end

function BridgeAppearance.Window:refreshLookButtons()
    local combo = self.lookCombo
    local name = nil
    if combo ~= nil and type(combo.options) == "table" and type(combo.selected) == "number" then
        name = combo.options[combo.selected]
    end
    local del = self.deleteBtn
    if del ~= nil and del.setEnable ~= nil then
        local ok = type(name) == "string" and BridgeLooks ~= nil and BridgeLooks.canDelete(name) == true
        del:setEnable(ok)
    end
    local save = self.saveBtn
    if save ~= nil and save.setEnable ~= nil then
        save:setEnable(BridgeLooks ~= nil and BridgeLooks.locked ~= nil and BridgeLooks.locked() ~= true)
    end
end

function BridgeAppearance.Window:refreshLooks()
    local combo = self.lookCombo
    if combo == nil or BridgeLooks == nil or type(combo.addOption) ~= "function" then return end
    local keep = nil
    if type(combo.options) == "table" and type(combo.selected) == "number" then
        keep = combo.options[combo.selected]
    end
    self.fillingLooks = true
    combo.options = {}
    combo.selected = 0
    local list = BridgeLooks.all()
    local wantGender = BridgeData.genderOf(BridgeAppearance.uiStore())
    if type(list) == "table" then
        for i = 1, #list do
            local look = list[i]
            if type(look) == "table" and type(look.name) == "string"
                and BridgeLooks.genderOf(look) == wantGender then
                combo:addOption(look.name)
            end
        end
    end
    combo.selected = 0
    if type(keep) == "string" and type(combo.options) == "table" then
        for i = 1, #combo.options do
            if combo.options[i] == keep then combo.selected = i break end
        end
    end
    self.fillingLooks = false
    self:refreshLookButtons()
end

function BridgeAppearance.Window:selectedLook()
    local combo = self.lookCombo
    if combo == nil or type(combo.options) ~= "table" or type(combo.selected) ~= "number" then return nil end
    local name = combo.options[combo.selected]
    if type(name) ~= "string" then return nil end
    return name
end

function BridgeAppearance.Window:selectLook(name)
    local combo = self.lookCombo
    if combo == nil or type(combo.options) ~= "table" then return end
    combo.selected = 0
    if type(name) ~= "string" then return end
    for i = 1, #combo.options do
        if combo.options[i] == name then combo.selected = i return end
    end
end



function BridgeAppearance.Window:syncLook()
    if BridgeLooks == nil or self.lookCombo == nil then return end
    local rec = BridgeAppearance.candidate
    if BridgeAppearance.draftStore == nil then rec = Bridge.store or BridgeAppearance.candidate end
    self:selectLook(BridgeLooks.current(rec))
    self:refreshLookButtons()
end

function BridgeAppearance.Window:onLook(combo)
    if self.fillingLooks then return end
    if combo == nil or type(combo.options) ~= "table" or BridgeLooks == nil then return end
    local name = combo.options[combo.selected]
    if type(name) ~= "string" or BridgeAppearance.candidate == nil then return end
    local look = BridgeLooks.find(name)
    if look == nil then return end
    if BridgeLooks.genderOf(look) ~= BridgeData.genderOf(BridgeAppearance.uiStore()) then return end
    BridgeLooks.applyTo(look, BridgeAppearance.candidate, BridgeData.genderOf(BridgeAppearance.uiStore()))
    local c = BridgeAppearance.candidate
    pcall(function() Bridge.setRbsShape(c.rbsWeight, c.rbsHeight) end)
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
    self:refreshLookButtons()
end

function BridgeAppearance.Window:saveValidate(text)
    if BridgeLooks == nil then return false end
    local name = BridgeLooks.cleanName(text)
    return name ~= nil and not BridgeLooks.isBuiltin(name)
end

function BridgeAppearance.Window:onSave()
    if BridgeLooks == nil or BridgeLooks.locked() then return end
    if ISTextBox == nil then return end
    local text = self:selectedLook() or ""
    if BridgeLooks.isBuiltin(text) then text = "" end
    local modal = ISTextBox:new(0, 0, 280, 180, tr("LookPrompt"), text, self, BridgeAppearance.Window.onSaveDone)
    if type(modal.backgroundColor) == "table" then modal.backgroundColor.a = 0.9 end
    modal:initialise()
    modal:addToUIManager()
    if modal.entry ~= nil and modal.entry.setMaxTextLength ~= nil then modal.entry:setMaxTextLength(BridgeLooks.NAME_MAX) end
    if modal.setValidateFunction ~= nil then modal:setValidateFunction(self, BridgeAppearance.Window.saveValidate) end
end

function BridgeAppearance.Window:onSaveDone(button)
    if button == nil or button.internal ~= "OK" or BridgeLooks == nil then return end
    local text = nil
    if button.parent ~= nil and button.parent.entry ~= nil and button.parent.entry.getText ~= nil then
        text = button.parent.entry:getText()
    end
    local extras = nil
    if type(self.lookExtras) == "function" then
        local got = nil
        pcall(function() got = self:lookExtras() end)
        if type(got) == "table" then extras = got end
    end
    local look = BridgeLooks.save(text, BridgeAppearance.candidate, extras)
    if look == nil then return end
    self:refreshLooks()
    self:selectLook(look.name)
    self:refreshLookButtons()
end

function BridgeAppearance.Window:onDelete()
    local combo = self.lookCombo
    if combo == nil or type(combo.options) ~= "table" or BridgeLooks == nil or ISModalDialog == nil then return end
    local name = combo.options[combo.selected]
    if type(name) ~= "string" or not BridgeLooks.canDelete(name) then return end
    self.deleteName = name
    local prompt = "Delete \"" .. name .. "\"?"
    if type(getText) == "function" then
        local t = getText("UI_characreation_BuildDeletePrompt", name)
        if type(t) == "string" and t ~= "" and t ~= "UI_characreation_BuildDeletePrompt" then prompt = t end
    end
    local sw, sh = 800, 600
    if type(getCore) == "function" then
        local core = getCore()
        if core ~= nil and core.getScreenWidth ~= nil then sw = core:getScreenWidth() end
        if core ~= nil and core.getScreenHeight ~= nil then sh = core:getScreenHeight() end
    end
    local width = textW(UIFont.Small, prompt) + 48
    if width < 230 then width = 230 end
    if width > 480 then width = 480 end
    local modal = ISModalDialog:new((sw - width) / 2, (sh - 120) / 2, width, 120, prompt, true, self, BridgeAppearance.Window.onDeleteDone)
    if type(modal.backgroundColor) == "table" then modal.backgroundColor.a = 0.9 end
    modal:initialise()
    modal:addToUIManager()
    if modal.setCapture ~= nil then modal:setCapture(true) end
    if modal.setAlwaysOnTop ~= nil then modal:setAlwaysOnTop(true) end
end

function BridgeAppearance.Window:onDeleteDone(button)
    if button == nil or button.internal ~= "YES" or BridgeLooks == nil then return end
    local name = self.deleteName
    self.deleteName = nil
    if type(name) ~= "string" or not BridgeLooks.delete(name) then return end
    self:refreshLooks()
    self:syncLook()
end

function BridgeAppearance.Window:applyTabVisibility()
    self:refresh()
    self:layout()
end

function BridgeAppearance.Window:onReset()
    if self.appearanceSnapshot == nil then return end
    BridgeAppearance.previewOverride = nil
    BridgeAppearance.restoreCandidate(self.appearanceSnapshot)
    BridgeAppearance.refreshPreview()
    BridgeAppearance.refreshViews()
    self:onApply()
end

function BridgeAppearance.Window:onApply()
    local c = BridgeAppearance.candidate
    if c.skin ~= nil then pcall(function() Bridge.setSkin(c.skin) end) end
    if c.hair ~= nil then pcall(function() Bridge.setHair(c.hair) end) end
    if c.hairColor ~= nil then
        pcall(function() Bridge.setHairColor(c.hairColor.r, c.hairColor.g, c.hairColor.b) end)
    end
    if BridgeData.spnccFaces(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        pcall(function() Bridge.setFace(c.face) end)
    end
    if BridgeData.spnccMuscle(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        pcall(function() Bridge.setMuscle(c.muscle) end)
    end
    if BridgeData.spnccDetails(BridgeData.genderOf(BridgeAppearance.uiStore())) ~= nil then
        pcall(function() Bridge.setDetails(c.details) end)
    end
    if BridgeData.makeupList() ~= nil then
        pcall(function() Bridge.setMakeup(c.makeup) end)
    end
    if BridgeData.isMale(BridgeAppearance.uiStore()) then
        pcall(function() Bridge.setBeard(c.beard) end)
        if c.beardColor ~= nil then
            pcall(function() Bridge.setBeardColor(c.beardColor.r, c.beardColor.g, c.beardColor.b) end)
        end
    end
    if c.voice ~= nil then pcall(function() Bridge.setVoice(c.voice) end) end
    if c.animSet ~= nil then pcall(function() Bridge.setAnimSet(c.animSet) end) end
    if BridgeAppearance.furOn() and c.fur ~= nil then
        local worn = BridgeAppearance.furSpeciesOf(Bridge.body)
        if c.fur ~= worn then pcall(function() BridgeAppearance.setFur(c.fur) end) end
    end
    if self.form ~= nil and self.form.sizeOn == true and c.vsmBody ~= nil
        and not BridgeAppearance.furrySelected() then
        pcall(function() Bridge.setVsmBody(c.vsmBody) end)
    end
    if self.form ~= nil and self.form.rbsOn == true and not BridgeAppearance.furrySelected() then
        pcall(function() Bridge.setRbsShape(c.rbsWeight, c.rbsHeight) end)
        BridgeAppearance.refreshPreview()
        BridgeAppearance.schedulePreviewRefresh()
    end
    if BridgeLooks ~= nil then BridgeLooks.remember(self:selectedLook()) end
end

function BridgeAppearance.Window:onClose()
    self:close()
end

function BridgeAppearance.Window:close()
    self:saveGeometry()
    BridgeAppearance.previewOverride = nil
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if BridgeAppearance.instance == self then BridgeAppearance.instance = nil end
end

function BridgeAppearance.Window:onMouseUp(x, y)
    ISCollapsableWindow.onMouseUp(self, x, y)
    self:saveGeometry()
end

function BridgeAppearance.Window:onMouseUpOutside(x, y)
    ISCollapsableWindow.onMouseUpOutside(self, x, y)
    self:saveGeometry()
end

function BridgeAppearance.Window:new(x, y, width, height)
    local o = ISCollapsableWindow:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.backgroundColor = { r = 0.10, g = 0.13, b = 0.17, a = 0.95 }
    o.borderColor = { r = 0.25, g = 0.30, b = 0.36, a = 0.9 }
    o.minimumWidth = BridgeAppearance.MIN_WIDTH
    o.minimumHeight = BridgeAppearance.MIN_HEIGHT
    o:setResizable(true)
    o.title = tr("WindowAppearance")
    return o
end



BridgeAppearance.WIDTH = 620
BridgeAppearance.HEIGHT = 440
BridgeAppearance.MIN_WIDTH = 460
BridgeAppearance.MIN_HEIGHT = 320
BridgeAppearance.MAX_SCALE = 1.6

local GEO_KEY = "StayWithMeAppearanceWindow"

local function playerModData()
    local data = nil
    pcall(function()
        local p = nil
        if type(getSpecificPlayer) == "function" then p = getSpecificPlayer(0) end
        if p == nil and type(getPlayer) == "function" then p = getPlayer() end
        if p ~= nil then data = p:getModData() end
    end)
    return data
end

function BridgeAppearance.Window:saveGeometry()
    local data = playerModData()
    if data == nil then return end
    local x, y, w, h = self:getX(), self:getY(), self:getWidth(), self:getHeight()
    local g = data[GEO_KEY]
    if type(g) == "table" and g.x == x and g.y == y and g.w == w and g.h == h then return end
    data[GEO_KEY] = { x = x, y = y, w = w, h = h }
end

local function loadGeometry()
    local data = playerModData()
    if data == nil or type(data[GEO_KEY]) ~= "table" then return nil end
    local g = data[GEO_KEY]
    if type(g.w) ~= "number" or type(g.h) ~= "number" then return nil end
    return g
end

function BridgeAppearance.open(tab)
    if Bridge == nil or Bridge.store == nil then return nil end
    if BridgeCar ~= nil and type(BridgeCar.inCarForMenu) == "function" and BridgeCar.inCarForMenu() then return nil end
    if BridgeAppearance.instance ~= nil then
        BridgeAppearance.instance:selectTab(tab)
        return BridgeAppearance.instance
    end
    refreshFonts()
    local c = BridgeAppearance.candidate
    c.gender = nil
    c.male = nil
    local app = BridgeData.appearanceOf(Bridge.store)
    local gender = BridgeData.genderOf(BridgeAppearance.uiStore())
    c.skin = BridgeData.skinOf(Bridge.store)
    c.hair = BridgeData.hairOf(Bridge.store)
    c.hairColor = copyColor(BridgeData.hairColorOf(Bridge.store))
    c.face = BridgeData.cleanFace(app ~= nil and app.face or nil, gender)
    c.details = BridgeData.cleanDetails(app ~= nil and app.details or nil, gender) or {}
    c.muscle = BridgeData.muscleOf(Bridge.store)
    c.makeup = BridgeData.makeupOf(Bridge.store)
    c.beard = BridgeData.beardOf(Bridge.store)
    c.beardColor = BridgeData.beardColorOf(BridgeAppearance.uiStore())
    c.fur = BridgeAppearance.furOn() and BridgeAppearance.furSpeciesOf(Bridge.body) or nil
    c.voice = BridgeData.voiceOf(BridgeAppearance.uiStore())
    c.animSet = BridgeData.animSetOf(Bridge.store)
    local compat = sizeCompat()
    c.vsmBody = compat ~= nil and compat.profileOf(Bridge.store) or nil
    if c.vsmBody ~= nil then c.vsmBody = compat.copyProfile(c.vsmBody) end
    c.rbsWeight = nil
    c.rbsHeight = nil
    if BridgeRealBodyShapeCompat ~= nil and type(BridgeRealBodyShapeCompat.weightOf) == "function" then
        c.rbsWeight = BridgeRealBodyShapeCompat.weightOf(Bridge.store)
        c.rbsHeight = BridgeRealBodyShapeCompat.heightOf(Bridge.store)
    end

    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)

    local ww, wh, xx, yy
    local g = loadGeometry()
    if g ~= nil then
        ww, wh, xx, yy = g.w, g.h, g.x, g.y
    else
        local scale = math.max(1, math.min(BridgeAppearance.MAX_SCALE, sh / 1080))
        ww = math.floor(BridgeAppearance.WIDTH * scale)
        wh = math.floor(BridgeAppearance.HEIGHT * scale)
    end
    ww = math.max(BridgeAppearance.MIN_WIDTH, math.min(ww, sw - PAD * 2))
    wh = math.max(BridgeAppearance.MIN_HEIGHT, math.min(wh, sh - PAD * 2))
    if type(xx) ~= "number" or type(yy) ~= "number" then
        xx = math.floor((sw - ww) / 2)
        yy = math.floor((sh - wh) / 2)
    end
    xx = math.max(0, math.min(xx, sw - ww))
    yy = math.max(0, math.min(yy, sh - wh))

    local w = BridgeAppearance.Window:new(xx, yy, ww, wh)
    w:initialise()
    w:addToUIManager()
    w.appearanceSnapshot = BridgeAppearance.captureCandidate(c)
    w:setX(math.max(0, math.min(w:getX(), sw - w:getWidth())))
    w:setY(math.max(0, math.min(w:getY(), sh - w:getHeight())))
    w:setVisible(true)
    BridgeAppearance.instance = w
    w:refresh()
    if w.refreshLooks ~= nil then w:refreshLooks() end
    if w.syncLook ~= nil then w:syncLook() end
    BridgeAppearance.refreshPreview()
    w:selectTab(tab)
    log("opened")
    return w
end

log("loaded")
