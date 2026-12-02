require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISRichTextPanel"
require "ISUI/ISLabel"
require "ISUI/ISModalRichText"
require "PZAPI/ModOptions"

RealLimbsSettings = ISCollapsableWindow:derive("RealLimbsSettings")

local FONT_HGT = getTextManager():getFontHeight(UIFont.Small)
local ROW = FONT_HGT + 6
local BTN = FONT_HGT + 8
local PAD = 8

local function javaLoaded()
    return RealLimbs_settingsCatalog ~= nil
end

local function split(line, sep)
    local out, start = {}, 1
    while true do
        local i = string.find(line, sep, start)
        if not i then
            table.insert(out, string.sub(line, start))
            return out
        end
        table.insert(out, string.sub(line, start, i - 1))
        start = i + 1
    end
end

local function wrap(text, width)
    local out, line = {}, ""
    for word in string.gmatch(text, "%S+") do
        if string.len(line) + string.len(word) + 1 > width and line ~= "" then
            table.insert(out, line)
            line = word
        else
            line = line == "" and word or line .. " " .. word
        end
    end
    if line ~= "" then table.insert(out, line) end
    return table.concat(out, "\n")
end

local function literal(s)
    return (string.gsub(s, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

local function label(name)
    local words = string.gsub(name, "(%l)(%u)", "%1 %2")
    words = string.gsub(words, "(%u)(%u%l)", "%1 %2")
    words = string.gsub(words, "(%a)(%d)", "%1 %2")
    return string.upper(string.sub(words, 1, 1)) .. string.lower(string.sub(words, 2))
end

local MAIN = { ["Gameplay"] = true, ["Fun"] = true, ["Start here"] = true, ["Performance"] = true, ["VR"] = true, ["Other mods"] = true }

local function shown(s, v)
    if s.choices then return s.choices[(tonumber(v) or -1) + 1] or v end
    if not s.words then return v end
    return v == "true" and s.words[1] or s.words[2]
end

local function choicesOf(text)
    local names, i = {}, 0
    while true do
        local w = string.match(text, i .. " (%u%a+): ")
        if not w then break end
        names[i + 1] = w
        i = i + 1
    end
    return i >= 2 and names or nil
end

local PRESETS = {
    { title = "Light PC", tip = "Fewer bodies at once and cheaper physics, for a weaker PC.", values = { maxActive = "8", armsMax = "6", costBudget = "100", substepHz = "120" } },
    { title = "Default", tip = "The performance settings back to their defaults.", values = {} },
    { title = "Strong PC", tip = "More bodies at once, for a strong PC.", values = { maxActive = "32", armsMax = "32", costBudget = "300", substepHz = "240" } },
}

local function sameValue(a, b)
    if a == b then return true end
    local x, y = tonumber(a), tonumber(b)
    return x ~= nil and y ~= nil and math.abs(x - y) < 1e-6
end

local function readCatalog()
    local cat = { sections = {}, by = {}, all = {}, heading = {} }
    for line in string.gmatch(RealLimbs_settingsCatalog(), "[^\n]+") do
        local f = split(line, "\t")
        if #f >= 4 and f[2] ~= "" then
            local s = { section = f[1], name = f[2], kind = f[3], tag = f[5] or "", text = f[6] or "" }

            local switches = s.section == "Gameplay" or s.section == "Fun"
            s.label = switches and string.match(s.text, "^([^:]+): ") or label(s.name)
            if switches and s.kind == "boolean" then
                s.words = string.find(s.text, "Killing blow only:") and { "Every hit", "Killing blow only" } or { "On", "Off" }
            end
            if s.kind == "int" then s.choices = choicesOf(s.text) end
            s.default = RealLimbs_default(s.name)
            if s.default == "" then s.default = f[4] end
            if not cat.by[s.section] then
                cat.by[s.section] = {}
                cat.heading[s.section] = f[7] or s.section
                table.insert(cat.sections, s.section)
            end
            table.insert(cat.by[s.section], s)
            table.insert(cat.all, s)
        end
    end
    return cat
end

local function stepOf(s)
    if s.kind == "int" then return 1 end
    local d = math.abs(tonumber(s.default) or 0)
    if d < 1e-6 then return 0.1 end
    return 10 ^ math.floor(math.log(d * 0.1) / math.log(10) + 1e-6)
end

local function tidy(v)
    return tostring(math.floor(v * 10000 + 0.5) / 10000)
end

function RealLimbsSettings.tell(text)
    print("[RealLimbs] " .. string.gsub(text, "\n+", " "))
    if RealLimbsSettings.message then
        pcall(function() RealLimbsSettings.message:destroy() end)
        RealLimbsSettings.message = nil
    end
    pcall(function()
        local core = getCore()
        local w = math.min(600, core:getScreenWidth() - 40)
        local body = string.gsub(string.gsub("Project Real Limbs\n\n" .. text, "<", "under "), "\n", " <LINE> ")
        local d = ISModalRichText:new(math.floor((core:getScreenWidth() - w) / 2), math.floor(core:getScreenHeight() / 2 - 160), w, 320, body, false, nil, nil, nil)
        d.destroy = function(self)
            self:setVisible(false)
            self:removeFromUIManager()
            if RealLimbsSettings.message == self then RealLimbsSettings.message = nil end
        end
        d:initialise()
        d:addToUIManager()
        d:setAlwaysOnTop(true)
        d:bringToTop()
        RealLimbsSettings.message = d
    end)
end

local function javaLate()
    local zb = ZombieBuddy
    if javaLoaded() or zb == nil or zb.getActiveJavaMods == nil then return false end
    local ok, mods = pcall(function() return zb.getActiveJavaMods() end)
    return ok and mods ~= nil and (mods["RealLimbs"] ~= nil or mods["reallimbs"] ~= nil)
end
RealLimbsSettings.javaLate = javaLate

local LATE = "Real Limbs' Java part is loaded and the bodies run, but the game had set up its Lua before ZombieBuddy loaded it: Real Limbs "
    .. "was switched on for this save (or this server) only, not in the main menu's mod list. Until the next time the game sets its Lua up, "
    .. "the settings window and the kick key cannot reach it.\n\nGo back to the main menu and load the save again: then everything is there. "
    .. "Or also turn on Project Real Limbs in the main menu's mod list (Mods) and restart the game."

function RealLimbsSettings.whyNoJava()
    if javaLate() then return LATE end
    local zb = ZombieBuddy
    if zb == nil or zb.getVersion == nil then
        local how
        if isSystemWindows and isSystemWindows() then
            how = "Windows: run ZombieBuddy's installer, or copy ZombieBuddy.jar and zbNative.dll from ZombieBuddy's libs folder into the game "
                .. "folder and put   -agentlib:zbNative --   in the game's launch options in Steam."
        elseif isSystemMacOS and isSystemMacOS() then
            how = "macOS: copy ZombieBuddy.jar from ZombieBuddy's libs folder into the game's Contents/Java folder and put   "
                .. "-javaagent:ZombieBuddy.jar --   in the game's launch options in Steam."
        else
            how = "Linux (the native game): copy ZombieBuddy.jar from ZombieBuddy's libs folder into the folder that holds projectzomboid.sh "
                .. "(Steam > Project Zomboid > Manage > Browse local files; usually its projectzomboid folder) and put   -javaagent:ZombieBuddy.jar --   "
                .. "in the game's launch options in Steam, in place of -agentlib:zbNative (that one is for Windows and Proton only)."
        end
        return "Real Limbs' physics and these settings are Java code that ZombieBuddy loads, and ZombieBuddy's Java part is not running: "
            .. "zombies react as in the base game.\n\nSubscribe to ZombieBuddy, turn it on and do its one-time setup (its Workshop page has "
            .. "the steps):\n" .. how .. "\nThe -- at the end is needed.\n\nThen restart the game and answer Yes when ZombieBuddy asks whether to "
            .. "load Real Limbs. If it worked before, an update of the game may have undone that setup: do it again."
    end
    local version, reason = "?", ""
    pcall(function() version = tostring(zb.getVersion()) end)
    pcall(function()
        local st = zb.getJavaModStatus and zb.getJavaModStatus("RealLimbs")
        if st and st.reason and st.reason ~= "loaded" then reason = " (ZombieBuddy says: " .. tostring(st.reason) .. ")" end
    end)
    return "ZombieBuddy " .. version .. " is running, but it did not load Real Limbs' Java part" .. reason .. ": zombies react as in the "
        .. "base game.\n\nAfter each update of Real Limbs, ZombieBuddy asks again whether to load it (on some systems its window opens "
        .. "behind the game's). If you answered No or missed it, hold Shift while the game loads to be asked again, and answer Yes. "
        .. "Real Limbs needs ZombieBuddy 2.3.0 or newer."
end

function RealLimbsSettings.open()

    if not javaLoaded() then
        RealLimbsSettings.tell(RealLimbsSettings.whyNoJava())
        return
    end
    if RealLimbsSettings.instance then
        pcall(function() RealLimbsSettings.instance:close() end)
        RealLimbsSettings.instance = nil
    end
    local win
    local ok, err = pcall(function()
        local core = getCore()
        local sw, sh = core:getScreenWidth(), core:getScreenHeight()
        local w, h = math.min(1180, sw - 40), math.min(760, sh - 40)
        win = RealLimbsSettings:new(math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
        win:initialise()
        win:addToUIManager()
        win:setAlwaysOnTop(true)
        win:bringToTop()
        RealLimbsSettings.instance = win
    end)
    if not ok then
        if win then pcall(function() win:close() end) end
        RealLimbsSettings.instance = nil
        RealLimbsSettings.tell("The settings window could not open.\n" .. tostring(err) .. "\n\nYour settings are unchanged. Please post this "
            .. "message and your console.txt (in your Zomboid folder) on Real Limbs' Workshop page.")
    end
end

function RealLimbsSettings:new(x, y, w, h)
    local o = ISCollapsableWindow.new(self, x, y, w, h)
    o.title = "Project Real Limbs: settings"
    o:setResizable(false)
    o.cat = readCatalog()
    o.section = o.cat.sections[1]
    o.values = {}
    o.current = nil
    o.resetArmed = nil
    o.sectionArmed = nil
    o.everything = false
    o.changedOnly = false
    return o
end

function RealLimbsSettings:createChildren()
    ISCollapsableWindow.createChildren(self)
    local th = self:titleBarHeight()
    local top = th + PAD
    local footer = BTN * 2 + PAD * 3
    local listY = top + BTN + PAD
    local listH = self.height - listY - footer

    self.searchLabel = ISLabel:new(PAD, top, BTN, "Search", 1, 1, 1, 1, UIFont.Small, true)
    self.searchLabel:initialise()
    self:addChild(self.searchLabel)
    self.search = ISTextEntryBox:new("", PAD + 60, top, 260, BTN)
    self.search.font = UIFont.Small
    self.search.onTextChange = function()
        if RealLimbsSettings.instance then RealLimbsSettings.instance:fill() end
    end
    self:addChild(self.search)
    local tx = PAD + 330
    self.everyButton = self:button(tx, top, "Show every setting", RealLimbsSettings.onEverything, "The main sections only, or every section (the finer settings of each part of the body).", true)
    tx = self.everyButton:getRight() + PAD
    self.changedButton = self:button(tx, top, "Only what I changed", RealLimbsSettings.onChangedOnly, "Every setting that differs from its default, whatever its section.", true)
    tx = self.changedButton:getRight() + PAD
    self.sectionReset = self:button(tx, top, "Reset this section", RealLimbsSettings.onResetSection, "Every setting of the section shown back to its default (click twice).", true)
    self.hint = ISLabel:new(self.sectionReset:getRight() + PAD * 2, top, BTN, "", 0.7, 0.7, 0.7, 1, UIFont.Small, true)
    self.hint:initialise()

    local hintTooltip = self.hint.updateTooltip
    self.hint.updateTooltip = function(label)
        hintTooltip(label)
        local t = label.tooltipUI
        if t and t:getIsVisible() then
            t.desiredX, t.desiredY = getMouseX() + 23, getMouseY() + 23
            t:setX(t.desiredX)
            t:setY(t.desiredY)
        end
    end
    self:addChild(self.hint)

    self.sections = ISScrollingListBox:new(PAD, listY, 230, listH)
    self.sections:initialise()
    self.sections:instantiate()
    self.sections.itemheight = ROW
    self.sections.font = UIFont.Small
    self.sections.drawBorder = true
    self.sections.doDrawItem = RealLimbsSettings.drawSection
    self.sections:setOnMouseDownFunction(self, RealLimbsSettings.onSection)
    self:addChild(self.sections)
    self:fillSections()

    local lx = self.sections:getRight() + PAD
    self.list = ISScrollingListBox:new(lx, listY, 400, listH)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = ROW
    self.list.font = UIFont.Small
    self.list.drawBorder = true
    self.list.doDrawItem = RealLimbsSettings.drawSetting
    self.list:setOnMouseDownFunction(self, RealLimbsSettings.onSetting)

    local listTooltip = self.list.updateTooltip
    self.list.updateTooltip = function(list)
        listTooltip(list)
        local t = list.tooltipUI
        if t and t:getIsVisible() then
            t.desiredX, t.desiredY = getMouseX() + 23, getMouseY() + 23
            t:setX(t.desiredX)
            t:setY(t.desiredY)
        end
    end
    self:addChild(self.list)

    local dx = self.list:getRight() + PAD
    local dw = self.width - dx - PAD
    self.nameLabel = ISLabel:new(dx, listY, FONT_HGT + 4, "", 1, 0.85, 0.5, 1, UIFont.Medium, true)
    self.nameLabel:initialise()
    self:addChild(self.nameLabel)
    local editY = listY + listH - BTN * 2 - PAD
    self.info = ISRichTextPanel:new(dx, listY + FONT_HGT + 10, dw, editY - (listY + FONT_HGT + 10) - PAD)
    self.info:initialise()
    self:addChild(self.info)
    self.info.backgroundColor = { r = 0, g = 0, b = 0, a = 0.5 }
    self.info.autosetheight = false
    self.info.clip = true
    self.info:addScrollBars()

    self.entry = ISTextEntryBox:new("", dx, editY, 120, BTN)
    self.entry.font = UIFont.Small
    self:addChild(self.entry)
    self.minus = ISButton:new(dx + 126, editY, 30, BTN, "-", self, RealLimbsSettings.onMinus)
    self.minus:initialise()
    self:addChild(self.minus)
    self.plus = ISButton:new(dx + 160, editY, 30, BTN, "+", self, RealLimbsSettings.onPlus)
    self.plus:initialise()
    self:addChild(self.plus)
    self.apply = ISButton:new(dx + 196, editY, 60, BTN, "Set", self, RealLimbsSettings.onSet)
    self.apply:initialise()
    self:addChild(self.apply)
    self.toggle = ISButton:new(dx, editY, 256, BTN, "Switch on", self, RealLimbsSettings.onToggle)
    self.toggle:initialise()
    self:addChild(self.toggle)
    self.default = ISButton:new(dx + 262, editY, 110, BTN, "Back to default", self, RealLimbsSettings.onDefault)
    self.default:initialise()
    self:addChild(self.default)
    self.status = ISLabel:new(dx, editY + BTN + PAD, BTN, "", 0.8, 0.8, 0.8, 1, UIFont.Small, true)
    self.status:initialise()
    self:addChild(self.status)

    local by = self.height - footer + PAD
    self.exportName = ISTextEntryBox:new("my-settings", PAD, by, 180, BTN)
    self.exportName.font = UIFont.Small
    self:addChild(self.exportName)
    local x = PAD + 186
    x = self:button(x, by, "Export to that file", RealLimbsSettings.onExport, "Writes the settings you changed to Zomboid/Lua/RealLimbs/exports/<name>.txt, with the version it came from.")
    x = self:button(x, by, "Copy my changes", RealLimbsSettings.onCopy, "The settings you changed, as text, ready to paste into a message or a file to share.")
    self.resetAll = self:button(x + PAD * 3, by, "Reset all to defaults", RealLimbsSettings.onResetAll, "Every setting back to this version's default (click twice).", true)
    x = self.resetAll:getRight() + PAD * 3
    for _, p in ipairs(PRESETS) do
        local preset = p
        x = self:button(x, by, preset.title, function() RealLimbsSettings.instance:onPreset(preset) end, preset.tip)
    end

    local iy = by + BTN + PAD
    self.importLabel = ISLabel:new(PAD, iy, BTN, "Import", 1, 1, 1, 1, UIFont.Small, true)
    self.importLabel:initialise()
    self:addChild(self.importLabel)
    self.files = ISComboBox:new(PAD + 60, iy, 240, BTN, self, nil)
    self.files:initialise()
    self:addChild(self.files)
    x = PAD + 306
    x = self:button(x, iy, "Import that file", RealLimbsSettings.onImportFile, "Your settings become the file's: what it has, and every other setting at its default (your performance settings stay yours unless it has them).")
    x = self:button(x, iy, "Paste from the clipboard", RealLimbsSettings.onPaste, "Imports settings someone shared as text (copied with 'Copy my changes').")
    self:button(self.width - PAD - 80, iy, "Close", RealLimbsSettings.onClose, nil)

    self:fillFiles()
    self:fill()
    self:showSetting(nil)
end

function RealLimbsSettings:button(x, y, title, fn, tooltip, wantButton)
    local w = getTextManager():MeasureStringX(UIFont.Small, title) + 20
    local b = ISButton:new(x, y, w, BTN, title, self, fn)
    b:initialise()
    if tooltip then b.tooltip = tooltip end
    self:addChild(b)
    if wantButton then return b end
    return x + w + PAD
end

function RealLimbsSettings:close()
    RealLimbsSettings.instance = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function RealLimbsSettings:value(s)
    local v = self.values[s.name]
    if v == nil then
        v = RealLimbs_get(s.name)
        self.values[s.name] = v
    end
    return v
end

function RealLimbsSettings:refresh()
    self.values = {}
end

function RealLimbsSettings:changedIn(section)
    local n = 0
    for _, s in ipairs(self.cat.by[section] or {}) do
        if not sameValue(self:value(s), s.default) then n = n + 1 end
    end
    return n
end

function RealLimbsSettings:fillSections()
    self.sections:clear()
    for _, name in ipairs(self.cat.sections) do
        if self.everything or MAIN[name] then self.sections:addItem(name, name) end
    end
end

function RealLimbsSettings:fill()
    local q = string.lower(self.search:getInternalText() or "")
    local rows = {}
    if q ~= "" then
        local p = literal(q)
        for _, s in ipairs(self.cat.all) do
            if string.find(string.lower(s.name), p) or string.find(string.lower(s.label), p) or string.find(string.lower(s.text), p) then table.insert(rows, s) end
        end
    elseif self.changedOnly then
        for _, s in ipairs(self.cat.all) do
            if not sameValue(self:value(s), s.default) then table.insert(rows, s) end
        end
    else
        rows = self.cat.by[self.section] or {}
    end
    self.list:clear()
    for _, s in ipairs(rows) do
        self.list:addItem(s.label, s, s.text ~= "" and wrap(s.text, 70) or nil)
    end
    self:banner()
end

function RealLimbsSettings:banner()
    local server = RealLimbs_serverSettings and RealLimbs_serverSettings() or ""
    if server ~= "" then
        self:setHint(server)
        self.hint:setColor(1, 0.7, 0.3)
    elseif RealLimbs_threaded and RealLimbs_threaded() then
        self:setHint("PZ Optimization: if zombies flicker, turn off its Zombies and hordes", "PZ Optimization is on. If shot zombies flicker "
            .. "between standing and falling, open PZ Optimization's settings and turn off its Zombies and hordes category. Its other "
            .. "optimizations keep working.")
        self.hint:setColor(1, 0.4, 0.4)
    elseif RealLimbs_vr and RealLimbs_vr() then
        self:setHint("VR: real swing force is in the VR section (vrForce)", "Zomboid VR found. Turn on vrForce in the VR section and a hit "
            .. "needs a real swing, with damage that follows how hard you swing. It needs the Zomboid VR mod and a headset.")
        self.hint:setColor(0.5, 0.85, 1)
    else
        self:setHint("Hover a setting for what it does; click it to change it. Every change is saved at once.")
        self.hint:setColor(0.7, 0.7, 0.7)
    end
end

function RealLimbsSettings:setHint(text, full)
    local room = self.width - self.hint:getX() - PAD
    local shown = text
    if getTextManager():MeasureStringX(UIFont.Small, shown) > room then
        while string.len(shown) > 4 and getTextManager():MeasureStringX(UIFont.Small, shown .. "...") > room do
            shown = string.sub(shown, 1, string.len(shown) - 4)
        end
        shown = shown .. "..."
    end
    self.hint:setName(shown)
    self.hint.tooltip = wrap(full or text, 70)
end

function RealLimbsSettings:onEverything()
    self.everything = not self.everything
    self.everyButton:setTitle(self.everything and "Main settings only" or "Show every setting")
    self:fillSections()
    if not self.everything and not MAIN[self.section] then self.section = self.cat.sections[1] end
    self:fill()
end

function RealLimbsSettings:onChangedOnly()
    self.changedOnly = not self.changedOnly
    self.changedButton:setTitle(self.changedOnly and "Back to the sections" or "Only what I changed")
    self.search:setText("")
    self:fill()
    self:showSetting(nil)
end

function RealLimbsSettings:onResetSection()
    local now = getTimestampMs()
    if not self.sectionArmed or now - self.sectionArmed > 4000 then
        self.sectionArmed = now
        self.sectionReset:setTitle("Click again: " .. self.section)
        return
    end
    self.sectionArmed = nil
    self.sectionReset:setTitle("Reset this section")
    local err = ""
    for _, s in ipairs(self.cat.by[self.section] or {}) do
        if not sameValue(self:value(s), s.default) then
            local e = RealLimbs_set(s.name, s.default)
            if e ~= "" then err = e end
        end
    end
    self:refresh()
    self:fill()
    self:showSetting(nil)
    self:say(err ~= "" and err or (self.section .. ": every setting back to its default"), err ~= "")
end

function RealLimbsSettings:onPreset(p)
    local err = ""
    for _, name in ipairs({ "maxActive", "armsMax", "costBudget", "substepHz" }) do
        local v = p.values[name] or RealLimbs_default(name)
        local e = RealLimbs_set(name, v)
        if e ~= "" then err = e end
    end
    self:refresh()
    self:fill()
    self:showSetting(nil)
    self:say(err ~= "" and err or (p.title .. ": the performance settings are set (bodies at once, arms, cost, physics steps)"), err ~= "")
end

function RealLimbsSettings.drawSection(list, y, item, alt)
    local h = list.itemheight
    if y + list:getYScroll() + h < 0 or y + list:getYScroll() >= list.height then return y + h end
    local win = RealLimbsSettings.instance
    if win and win.section == item.item then
        list:drawRect(0, y, list:getWidth(), h - 1, 0.3, 0.7, 0.35, 0.15)
    end
    list:drawRectBorder(0, y, list:getWidth(), h, 0.4, 0.4, 0.4, 0.4)
    list:drawText(item.text, 8, y + 3, 0.9, 0.9, 0.9, 1, UIFont.Small)
    local n = win and win:changedIn(item.item) or 0
    if n > 0 then
        local t = tostring(n) .. " changed"
        list:drawText(t, list:getWidth() - getTextManager():MeasureStringX(UIFont.Small, t) - 18, y + 3, 1, 0.7, 0.3, 1, UIFont.Small)
    end
    return y + h
end

function RealLimbsSettings.drawSetting(list, y, item, alt)
    local h = list.itemheight
    if y + list:getYScroll() + h < 0 or y + list:getYScroll() >= list.height then return y + h end
    local win = RealLimbsSettings.instance
    local s = item.item
    if list.selected == item.index then
        list:drawRect(0, y, list:getWidth(), h - 1, 0.3, 0.7, 0.35, 0.15)
    end
    list:drawRectBorder(0, y, list:getWidth(), h, 0.4, 0.4, 0.4, 0.4)
    local v = win and win:value(s) or ""
    local r, g, b = 0.9, 0.9, 0.9
    if not sameValue(v, s.default) then r, g, b = 1, 0.7, 0.3 end
    list:drawText(s.label, 8, y + 3, r, g, b, 1, UIFont.Small)
    local vw = getTextManager():MeasureStringX(UIFont.Small, shown(s, v))
    list:drawText(shown(s, v), list:getWidth() - vw - 18, y + 3, r, g, b, 1, UIFont.Small)
    if s.tag ~= "" then
        local t = "[" .. s.tag .. "]"
        list:drawText(t, list:getWidth() - vw - 26 - getTextManager():MeasureStringX(UIFont.Small, t), y + 3, 0.4, 0.8, 1, 1, UIFont.Small)
    end
    return y + h
end

function RealLimbsSettings:onSection(name)
    self.section = name
    self.search:setText("")
    self:fill()
    self:showSetting(nil)
    self.nameLabel:setName(name)
    self:setInfo((self.cat.heading[name] or name) .. "\n\n" .. #(self.cat.by[name] or {}) .. " settings, " .. self:changedIn(name)
        .. " changed from the defaults. Hover one for what it does; click it to change it.")
end

function RealLimbsSettings:onSetting(s)
    self:showSetting(s)
end

function RealLimbsSettings:showSetting(s)
    self.current = s
    local isBool = s and s.kind == "boolean"
    local isNum = s and not isBool
    self.entry:setVisible(isNum and true or false)
    self.minus:setVisible(isNum and true or false)
    self.plus:setVisible(isNum and true or false)
    self.apply:setVisible(isNum and true or false)
    self.toggle:setVisible(isBool and true or false)
    self.default:setVisible(s ~= nil)
    if not s then
        self.nameLabel:setName("")
        self:setInfo("Choose a section on the left, then a setting. Orange values differ from the default. 'Show every setting' "
            .. "lists the finer settings of every part of the body; the presets at the bottom set what your PC can run.\n\n"
            .. "Your changes are saved in Zomboid/Lua/RealLimbs/settings.txt as you make them. They stay when you restart the game "
            .. "and when the mod updates: a setting you never changed follows the new version's default.\n\n"
            .. "Export writes the settings you changed to a file (or the clipboard) to share. Importing one makes your settings "
            .. "that file's: what it has, every other setting at its default, your performance settings kept.\n\n"
            .. "Units: m meters, s seconds, m/s meters a second, rad radians (1 rad is about 57 degrees). Kick: how far a hit "
            .. "knocks a body off balance (a rifle round is 1.6). Push: how hard it throws the part it hits.\n\n"
            .. "Settings marked [testing] are new: tell us how they play."
            .. ((RealLimbs_compatWarning and RealLimbs_compatWarning() ~= "") and ("\n\n" .. RealLimbs_compatWarning()) or ""))
        return
    end
    local v = self:value(s)
    self.nameLabel:setName(s.label)
    local unit = s.choices and ("0 to " .. (#s.choices - 1) .. ", each by its name") or s.kind == "int" and "a whole number" or s.words and string.lower(s.words[1] .. " or " .. s.words[2]) or s.kind == "boolean" and "on or off" or "a number"
    local text = (s.text ~= "" and s.text or "(no description)") .. "\n\n"
        .. "Now: " .. shown(s, v) .. "     Default: " .. shown(s, s.default) .. "\n"
        .. "Section: " .. s.section .. ", " .. unit .. (s.tag ~= "" and (", " .. s.tag) or "") .. "\n"
        .. "Code name (in exported files): " .. s.name
    self:setInfo(text)
    if isBool then
        self.toggle:setTitle(s.words and ("Switch to: " .. string.lower(shown(s, v == "true" and "false" or "true")))
            or (v == "true" and "On: switch it off" or "Off: switch it on"))
    else
        self.entry:setText(v)
    end
end

function RealLimbsSettings:setInfo(text)
    text = string.gsub(text, "<", "under ")
    self.info.text = string.gsub(text, "\n", " <LINE> ")
    self.info:paginate()
    self.info:setYScroll(0)
end

function RealLimbsSettings:say(text, bad)

    local room = self.width - self.status:getX() - PAD
    if getTextManager():MeasureStringX(UIFont.Small, text) > room then
        self:setInfo(text)
        local cut = text
        while string.len(cut) > 4 and getTextManager():MeasureStringX(UIFont.Small, cut .. "...") > room do
            cut = string.sub(cut, 1, string.len(cut) - 4)
        end
        text = cut .. "..."
    end
    self.status:setName(text)
    if bad then
        self.status:setColor(1, 0.4, 0.4)
    else
        self.status:setColor(0.6, 1, 0.6)
    end
end

function RealLimbsSettings:put(s, v)
    local err = RealLimbs_set(s.name, tostring(v))
    self.values[s.name] = nil
    if err ~= "" then
        self:say(err, true)
    else
        self:say(((s.words or s.choices) and (s.label .. ": " .. shown(s, self:value(s))) or (s.name .. " = " .. self:value(s))) .. ", saved")
    end
    self:showSetting(s)
end

function RealLimbsSettings:onSet()
    local s = self.current
    if not s then return end
    local t = self.entry:getText()
    if tonumber(t) == nil then
        self:say("not a number: " .. tostring(t), true)
        return
    end
    self:put(s, t)

    local d, v = tonumber(s.default), tonumber(t)
    if d and v and d > 0 and v > d * 5 then
        self:say(s.name .. " = " .. t .. ", saved. That is " .. tidy(v / d) .. " times the default: the physics has limits (a body moves "
            .. "at most 9 m/s), so far past the default it stops changing. Try 2 to 3 times the default for a big difference.", true)
    end
end

function RealLimbsSettings:step(sign)
    local s = self.current
    if not s then return end
    local now = tonumber(self:value(s)) or 0
    local v = now + sign * stepOf(s)
    if s.kind == "int" then v = math.floor(v + 0.5) end
    if now >= 0 and v < 0 then v = 0 end
    if s.choices and v > #s.choices - 1 then v = #s.choices - 1 end
    self:put(s, s.kind == "int" and tostring(v) or tidy(v))
end

function RealLimbsSettings:onMinus() self:step(-1) end
function RealLimbsSettings:onPlus() self:step(1) end

function RealLimbsSettings:onToggle()
    local s = self.current
    if not s then return end
    self:put(s, self:value(s) == "true" and "false" or "true")
end

function RealLimbsSettings:onDefault()
    local s = self.current
    if not s then return end
    self:put(s, s.default)
end

function RealLimbsSettings:fillFiles()
    self.files:clear()
    for line in string.gmatch(RealLimbs_exportList(), "[^\n]+") do
        self.files:addOption(line)
    end
end

function RealLimbsSettings:onExport()
    local r = RealLimbs_exportFile(self.exportName:getText())
    self:say(r, string.find(r, "^exported") == nil)
    self:fillFiles()
end

function RealLimbsSettings:onCopy()
    Clipboard.setClipboard(RealLimbs_exportText())
    self:say("your changes are copied: paste them anywhere to share")
end

function RealLimbsSettings:report(text)
    self:refresh()
    self.current = nil
    self.nameLabel:setName("Import")
    self:showSetting(nil)
    self.nameLabel:setName("Import")
    self:setInfo(text)
    self:fill()
end

function RealLimbsSettings:onImportFile()
    local name = self.files:getSelectedText()
    if not name or name == "" then
        self:say("no exported files yet: export one, or put a shared file in Zomboid/Lua/RealLimbs/exports", true)
        return
    end
    self:report(RealLimbs_importFile(name))
    self:say("imported " .. name)
end

function RealLimbsSettings:onPaste()
    local text = Clipboard.getClipboard()
    if not text or text == "" then
        self:say("the clipboard is empty", true)
        return
    end
    self:report(RealLimbs_importText(text))
    self:say("imported from the clipboard")
end

function RealLimbsSettings:onResetAll()
    local now = getTimestampMs()
    if not self.resetArmed or now - self.resetArmed > 4000 then
        self.resetArmed = now
        self.resetAll:setTitle("Click again to reset all")
        return
    end
    self.resetArmed = nil
    self.resetAll:setTitle("Reset all to defaults")
    local err = RealLimbs_resetAll()
    self:refresh()
    self:fill()
    self:showSetting(nil)
    self:say(err ~= "" and err or "every setting is back to its default", err ~= "")
end

function RealLimbsSettings:onClose()
    self:close()
end

local options = PZAPI.ModOptions:create("RealLimbs", "Project Real Limbs")
options:addDescription("Every setting of the mod, with what it does, in a window of its own. Changes are saved as you make them and kept across restarts and mod updates. Export and import them to share.")
options:addButton("open", "Open the Real Limbs settings", "All the settings by section, a search, export and import.", function() RealLimbsSettings.open() end)
local key = options:addKeyBind("key", "Open the settings while you play", 0, "A key that opens or closes the settings window in game (none by default).")

RealLimbsSettings.kickKey = options:addKeyBind("kick", "Kick", Keyboard.KEY_ADD, "Kick what is in front of you: a zombie takes the blow in its body and staggers or goes down. Numpad + by default, so it takes none of your own keys. Set any key or mouse button here, alone or with Shift, Ctrl or Alt held. Single player.")

Events.OnGameBoot.Add(function()
    pcall(function() PZAPI.ModOptions:load() end)
end)

Events.OnKeyPressed.Add(function(k)
    if k == nil or k == 0 or k ~= key:getValue() then return end
    if RealLimbsSettings.instance then
        RealLimbsSettings.instance:close()
    else
        RealLimbsSettings.open()
    end
end)

local warned = false
local function compatWarning()
    if warned or not RealLimbs_compatWarning or not ISModalDialog then return end
    local text = RealLimbs_compatWarning()
    if text == "" then return end
    warned = true
    pcall(function()
        local core = getCore()
        local w, h = 520, 260
        local d = ISModalDialog:new((core:getScreenWidth() - w) / 2, (core:getScreenHeight() - h) / 2, w, h, "Project Real Limbs\n\n" .. text, false, nil, nil)
        d:initialise()
        d:addToUIManager()
    end)
end

local toldNoJava = false
local function tellNoJava()
    if toldNoJava or javaLoaded() then return end
    toldNoJava = true
    RealLimbsSettings.tell(RealLimbsSettings.whyNoJava())
end

RealLimbsSettings.lateWait = 10000
local lateUntil
local function lateLook()
    if not lateUntil then return end
    if not javaLoaded() and getTimestampMs() < lateUntil then return end
    lateUntil = nil
    if Events.OnTick.Remove then Events.OnTick.Remove(lateLook) end
    tellNoJava()
end

local function noJavaNotice()
    if toldNoJava or javaLoaded() then return end
    if javaLate() then
        if not lateUntil then
            lateUntil = getTimestampMs() + RealLimbsSettings.lateWait
            Events.OnTick.Add(lateLook)
        end
        return
    end
    tellNoJava()
end

local function newGame() if RealLimbs_newGame then RealLimbs_newGame() end end
if Events.OnGameStart then
    Events.OnGameStart.Add(newGame)
    Events.OnGameStart.Add(compatWarning)
    Events.OnGameStart.Add(noJavaNotice)
end
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(newGame) end

if Events.OnSave then Events.OnSave.Add(function() if RealLimbs_corpsesNow then RealLimbs_corpsesNow() end end) end

