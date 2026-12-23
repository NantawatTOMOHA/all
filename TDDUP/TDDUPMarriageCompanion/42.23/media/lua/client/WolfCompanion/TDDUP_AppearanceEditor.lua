-- TDDUP B42.23 - actor-specific appearance editor.
-- Inspired by the workflow of Stay With Me; no Bridge/NotAlone dependencies.
-- All saved looks are stored on the selected NPC's ModData.

require "ISUI/ISCollapsableWindow"
require "ISUI/ISLabel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "ISUI/ISComboBox"

TDDUPAppearanceEditor = TDDUPAppearanceEditor or {}
local A = TDDUPAppearanceEditor
A.VERSION = "0.1.0-b42.23"
A.MAX_LOOKS = 40
A.instance = A.instance or nil

local function safeGet(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end

local function getVisual(actor)
    if not actor or type(actor.getHumanVisual) ~= "function" then return nil end
    return safeGet(function() return actor:getHumanVisual() end, nil)
end

local function readColor(color)
    if not color then return { r=0.25, g=0.20, b=0.15 } end
    local function component(primary, alternate)
        local v = safeGet(function() return color[primary](color) end, nil)
        if v == nil and alternate then v = safeGet(function() return color[alternate](color) end, nil) end
        return tonumber(v) or 0
    end
    return {
        r=component("getR", "getRedFloat"),
        g=component("getG", "getGreenFloat"),
        b=component("getB", "getBlueFloat")
    }
end

local function colorObject(c)
    if not Color or type(Color.new) ~= "function" then return nil end
    local ok, value = pcall(function()
        return Color.new(
            math.max(0, math.min(1, tonumber(c.r) or 0)),
            math.max(0, math.min(1, tonumber(c.g) or 0)),
            math.max(0, math.min(1, tonumber(c.b) or 0)),
            1
        )
    end)
    if ok then return value end
    return nil
end

local function isFemale(actor)
    local desc = safeGet(function() return actor:getDescriptor() end, nil)
    if not desc then return false end
    return safeGet(function() return desc:isFemale() end, false) == true
end

local function snapshot(actor)
    local visual = getVisual(actor)
    if not visual then return nil end
    local result = {
        female = isFemale(actor),
        skin = safeGet(function() return visual:getSkinTextureIndex() end, 0),
        hair = safeGet(function() return visual:getHairModel() end, ""),
        beard = safeGet(function() return visual:getBeardModel() end, ""),
        hairColor = readColor(safeGet(function() return visual:getHairColor() end, nil)),
        beardColor = readColor(safeGet(function() return visual:getBeardColor() end, nil))
    }
    return result
end

local function apply(actor, data)
    if not actor or type(data) ~= "table" then return false, "NPC or appearance data missing" end
    local visual = getVisual(actor)
    if not visual then return false, "NPC human visual unavailable" end

    local ok, err = pcall(function()
        local desc = actor:getDescriptor()
        if desc and type(desc.setFemale) == "function" and type(data.female) == "boolean" then
            desc:setFemale(data.female)
        end

        if data.skin ~= nil and type(visual.setSkinTextureIndex) == "function" then
            visual:setSkinTextureIndex(math.max(0, math.floor(tonumber(data.skin) or 0)))
        end
        if type(data.hair) == "string" and type(visual.setHairModel) == "function" then
            visual:setHairModel(data.hair)
        end
        if type(data.beard) == "string" and type(visual.setBeardModel) == "function" then
            visual:setBeardModel(data.beard)
        end

        local hc = colorObject(data.hairColor or {})
        if hc and type(visual.setHairColor) == "function" then visual:setHairColor(hc) end
        local bc = colorObject(data.beardColor or {})
        if bc and type(visual.setBeardColor) == "function" then visual:setBeardColor(bc) end
    end)
    if not ok then return false, tostring(err) end

    pcall(function() if actor.setSceneCulled then actor:setSceneCulled(false) end end)
    pcall(function() if actor.resetModelNextFrame then actor:resetModelNextFrame() elseif actor.resetModel then actor:resetModel() end end)
    return true
end

local function looksFor(actor)
    local md = safeGet(function() return actor:getModData() end, nil)
    if not md then return nil end
    md.TDDUPAppearance = md.TDDUPAppearance or { version=1, looks={} }
    md.TDDUPAppearance.looks = md.TDDUPAppearance.looks or {}
    return md.TDDUPAppearance.looks
end

local function copyAppearance(data)
    return {
        female=data.female == true,
        skin=tonumber(data.skin) or 0,
        hair=tostring(data.hair or ""),
        beard=tostring(data.beard or ""),
        hairColor={r=tonumber(data.hairColor and data.hairColor.r) or 0,g=tonumber(data.hairColor and data.hairColor.g) or 0,b=tonumber(data.hairColor and data.hairColor.b) or 0},
        beardColor={r=tonumber(data.beardColor and data.beardColor.r) or 0,g=tonumber(data.beardColor and data.beardColor.g) or 0,b=tonumber(data.beardColor and data.beardColor.b) or 0}
    }
end

local function cleanName(name)
    name = tostring(name or "")
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then return nil end
    if #name > 40 then name = string.sub(name, 1, 40) end
    return name
end

local function actorName(actor)
    return safeGet(function() return actor:getFullName() end, "NPC")
end

local function parseNumber(entry, fallback, low, high)
    local n = tonumber(entry and entry:getText() or nil)
    if n == nil then n = fallback end
    return math.max(low, math.min(high, n))
end

local Window = ISCollapsableWindow:derive("TDDUPAppearanceWindow")

function Window:initialise()
    ISCollapsableWindow.initialise(self)
    self.title = "TDDUP - Appearance: " .. actorName(self.actor)
end

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    local x, y, w = 18, 34, self.width - 36
    local labelW, fieldX, fieldW = 142, 166, self.width - 190

    local function label(caption, yy)
        self:addChild(ISLabel:new(x, yy + 3, 20, caption, 1, 1, 1, 1, UIFont.Small, true))
    end
    local function entry(key, caption, value, yy)
        label(caption, yy)
        local e = ISTextEntryBox:new(tostring(value or ""), fieldX, yy, fieldW, 24)
        e:initialise()
        e:instantiate()
        self:addChild(e)
        self.fields[key] = e
    end

    label("Gender", y)
    self.gender = ISComboBox:new(fieldX, y, fieldW, 24, nil, nil)
    self.gender:initialise()
    self.gender:instantiate()
    self.gender:addOption("Female")
    self.gender:addOption("Male")
    self.gender.selected = self.draft.female and 1 or 2
    self:addChild(self.gender)

    y = y + 34
    entry("skin", "Skin texture index", self.draft.skin, y); y = y + 32
    entry("hair", "Hair model", self.draft.hair, y); y = y + 32
    entry("beard", "Beard model", self.draft.beard, y); y = y + 32
    entry("hairR", "Hair colour - Red", self.draft.hairColor.r, y); y = y + 32
    entry("hairG", "Hair colour - Green", self.draft.hairColor.g, y); y = y + 32
    entry("hairB", "Hair colour - Blue", self.draft.hairColor.b, y); y = y + 32
    entry("beardR", "Beard colour - Red", self.draft.beardColor.r, y); y = y + 32
    entry("beardG", "Beard colour - Green", self.draft.beardColor.g, y); y = y + 32
    entry("beardB", "Beard colour - Blue", self.draft.beardColor.b, y); y = y + 32

    label("Saved looks (this NPC)", y)
    self.looks = ISComboBox:new(fieldX, y, fieldW, 24, self, Window.onSelectLook)
    self.looks:initialise()
    self.looks:instantiate()
    self:addChild(self.looks)
    self:refreshLooks()

    y = y + 34
    entry("lookName", "Preset name", "", y)
    y = y + 38

    self.applyButton = ISButton:new(x, y, 104, 26, "Apply", self, Window.onApply)
    self.applyButton:initialise(); self.applyButton:instantiate(); self:addChild(self.applyButton)
    self.saveButton = ISButton:new(x + 112, y, 104, 26, "Save Look", self, Window.onSave)
    self.saveButton:initialise(); self.saveButton:instantiate(); self:addChild(self.saveButton)
    self.loadButton = ISButton:new(x + 224, y, 104, 26, "Load Look", self, Window.onLoad)
    self.loadButton:initialise(); self.loadButton:instantiate(); self:addChild(self.loadButton)
    self.deleteButton = ISButton:new(x + 336, y, 104, 26, "Delete", self, Window.onDelete)
    self.deleteButton:initialise(); self.deleteButton:instantiate(); self:addChild(self.deleteButton)
    self.status = ISLabel:new(x, y + 32, 20, "Changes are staged until Apply.", 1, 1, 1, 1, UIFont.Small, true)
    self:addChild(self.status)
end

function Window:readDraft()
    self.draft.female = self.gender and self.gender.selected == 1 or false
    self.draft.skin = math.floor(parseNumber(self.fields.skin, self.draft.skin or 0, 0, 255))
    self.draft.hair = tostring(self.fields.hair:getText() or "")
    self.draft.beard = tostring(self.fields.beard:getText() or "")
    self.draft.hairColor = {
        r=parseNumber(self.fields.hairR, self.draft.hairColor.r, 0, 1),
        g=parseNumber(self.fields.hairG, self.draft.hairColor.g, 0, 1),
        b=parseNumber(self.fields.hairB, self.draft.hairColor.b, 0, 1)
    }
    self.draft.beardColor = {
        r=parseNumber(self.fields.beardR, self.draft.beardColor.r, 0, 1),
        g=parseNumber(self.fields.beardG, self.draft.beardColor.g, 0, 1),
        b=parseNumber(self.fields.beardB, self.draft.beardColor.b, 0, 1)
    }
    return self.draft
end

function Window:setStatus(message)
    if self.status then self.status.name = tostring(message or "") end
end

function Window:refreshLooks()
    if not self.looks then return end
    self.looks:clear()
    local looks = looksFor(self.actor) or {}
    for i=1, #looks do self.looks:addOption(looks[i].name) end
    if #looks > 0 then self.looks.selected = 1 end
end

function Window:onApply()
    local ok, err = apply(self.actor, self:readDraft())
    if ok then
        self.original = snapshot(self.actor)
        self:setStatus("Appearance applied to " .. actorName(self.actor))
    else
        self:setStatus("Apply failed: " .. tostring(err))
    end
end

function Window:onSave()
    local name = cleanName(self.fields.lookName:getText())
    if not name then self:setStatus("Enter a preset name first."); return end
    local looks = looksFor(self.actor)
    if not looks then self:setStatus("NPC ModData unavailable."); return end
    local draft = self:readDraft()
    local saved = false
    for i=1, #looks do
        if looks[i].name == name then looks[i].data = copyAppearance(draft); saved = true; break end
    end
    if not saved then
        if #looks >= A.MAX_LOOKS then self:setStatus("Maximum of " .. A.MAX_LOOKS .. " looks reached."); return end
        looks[#looks + 1] = { name=name, data=copyAppearance(draft) }
    end
    self:refreshLooks()
    self:setStatus("Saved look: " .. name)
end

function Window:onLoad()
    local looks = looksFor(self.actor) or {}
    local item = looks[self.looks and self.looks.selected or 0]
    if not item or type(item.data) ~= "table" then self:setStatus("Select a saved look."); return end
    local d = item.data
    self.draft = copyAppearance(d)
    self.gender.selected = self.draft.female and 1 or 2
    local values = {
        skin=self.draft.skin, hair=self.draft.hair, beard=self.draft.beard,
        hairR=self.draft.hairColor.r, hairG=self.draft.hairColor.g, hairB=self.draft.hairColor.b,
        beardR=self.draft.beardColor.r, beardG=self.draft.beardColor.g, beardB=self.draft.beardColor.b
    }
    for key, value in pairs(values) do self.fields[key]:setText(tostring(value)) end
    self:setStatus("Loaded look: " .. tostring(item.name) .. " (press Apply)")
end

function Window:onDelete()
    local looks = looksFor(self.actor) or {}
    local index = self.looks and self.looks.selected or 0
    if index < 1 or not looks[index] then self:setStatus("Select a saved look."); return end
    local name = looks[index].name
    table.remove(looks, index)
    self:refreshLooks()
    self:setStatus("Deleted look: " .. tostring(name))
end

function Window:onClose()
    if self.original then
        -- No rollback is needed until Apply has been pressed; the NPC is not mutated while editing.
    end
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if A.instance == self then A.instance = nil end
end

function A.open(actor)
    if not actor then return false end
    if A.instance then
        if A.instance.actor == actor then A.instance:bringToTop(); return true end
        A.instance:onClose()
    end
    local data = snapshot(actor)
    if not data then return false end
    local sw, sh = 1280, 800
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    local width, height = 500, 590
    local window = Window:new(math.max(20, (sw-width)/2), math.max(20, (sh-height)/2), width, height)
    window.actor = actor
    window.original = data
    window.draft = {
        female=data.female, skin=data.skin, hair=data.hair, beard=data.beard,
        hairColor={r=data.hairColor.r,g=data.hairColor.g,b=data.hairColor.b},
        beardColor={r=data.beardColor.r,g=data.beardColor.g,b=data.beardColor.b}
    }
    window.fields = {}
    window.selectedLookIndex = 1
    window:initialise()
    window:instantiate()
    window:addToUIManager()
    window:setVisible(true)
    A.instance = window
    return true
end

print("[TDDUP Appearance] loaded " .. A.VERSION)
return A
