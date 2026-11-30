require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/Interface/Creator/ALifeCreatorUx"
require "ProjectALife/Interface/Creator/ALifeCreatorDense"
require "ProjectALife/Interface/Creator/ALifeCreatorHintData"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/Talk/ALifeTalkUi"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux
local Data = ProjectALife.CreatorHintData

local Hints = { state = nil, metrics = { shown = 0, rebuilt = 0, installed = 0, missing = 0, picks = 0 } }
Creator.hints = Hints

function Hints.on(name)
    local experiments = ProjectALife.Experiments
    return type(experiments) ~= "table" or experiments.enabled(name)
end

function Hints.now()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Hints.text(key, vars)
    local text = ProjectALife.Text
    if text == nil or type(text.lookup) ~= "function" then return nil end
    local template = text.lookup(key)
    if template == nil then return nil end
    if vars == nil then return template end
    return text.fill(template, vars)
end

function Hints.resolve(window, path)
    local node = window
    for part in string.gmatch(path, "[^.]+") do
        if type(node) ~= "table" then return nil end
        node = node[part]
    end
    if type(node) ~= "table" then return nil end
    return node
end

function Hints.clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function Hints.standardHP()
    local value = nil
    if type(Creator.healthHP) == "function" then
        local ok, result = pcall(Creator.healthHP, {})
        if ok then value = tonumber(result) end
    end
    if value == nil or value <= 0 then value = Data.hp.fallbackStandard end
    return value
end

function Hints.tierOf(value, standard)
    standard = tonumber(standard) or Data.hp.fallbackStandard
    if standard <= 0 then standard = Data.hp.fallbackStandard end
    local effective = tonumber(value) or 0
    if effective <= 0 then effective = standard end
    local ratio = effective / standard
    local bands = Data.hp.bands
    for index = 1, #bands do
        local limit = bands[index].max
        if limit == nil or ratio < limit then return index, bands[index].id end
    end
    return #bands, bands[#bands].id
end

function Hints.takenScale()
    local health = ProjectALife.NpcHealth
    if health ~= nil and type(health.takenScale) == "function" then
        local ok, value = pcall(health.takenScale)
        if ok and tonumber(value) ~= nil and value > 0 then return value end
    end
    return Data.hp.fallbackTaken
end

function Hints.shotsFor(class)
    local health = ProjectALife.NpcHealth
    local shots = health ~= nil and type(health.shots) == "table" and health.shots or nil
    local value = shots ~= nil and tonumber(shots[class]) or nil
    return value or Data.hp.fallbackShots[class]
end

function Hints.hitsFor(effective, class)
    local d = Data.hp
    local rating = Hints.clamp((tonumber(effective) or 0) / 10, d.ratingCap[1], d.ratingCap[2])
    local toughness = Hints.clamp(rating / d.toughness.per, d.toughness.min, d.toughness.max)
    local hits = Hints.shotsFor(class) / Hints.takenScale() * toughness
    return math.max(1, math.floor(hits + 0.5))
end

function Hints.sliderValue(control)
    if type(control.getCurrentValue) ~= "function" then return nil end
    local value = tonumber(control:getCurrentValue())
    if value == nil then return nil end
    return math.floor(value + 0.5)
end

function Hints.generalFor(window, value)
    local profile = window.currentProfile
    local source = type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
    local general = { healthHP = value }
    if source ~= nil then general.name, general.faction = source.name, source.faction end
    if general.faction == nil and window.currentFaction ~= nil then general.faction = window.currentFaction.id end
    if window.profileNpcClass ~= nil and type(Creator.selectedData) == "function" then
        local ok, class = pcall(Creator.selectedData, window.profileNpcClass)
        if ok and type(class) == "string" and class ~= "" then general.npcClass = class end
    elseif source ~= nil then
        general.npcClass = source.npcClass
    end
    return general
end

function Hints.inGameHP(window, value)
    if type(Creator.worldHP) ~= "function" then return nil end
    local ok, result = pcall(Creator.worldHP, Hints.generalFor(window, value))
    if ok and tonumber(result) ~= nil then return result end
    return nil
end

function Hints.theme(name)
    local theme = ProjectALife.UI2Theme
    if theme == nil or type(theme.role) ~= "function" then return { r = 1, g = 1, b = 1, a = 1 } end
    return theme.role(name)
end

function Hints.wrap(text, maxWidth, lines)
    local current = ""
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local candidate = current == "" and word or (current .. " " .. word)
        if current ~= "" and Creator.textWidth(candidate, UIFont.Small) > maxWidth then
            lines[#lines + 1] = current
            current = word
        else
            current = candidate
        end
    end
    if current ~= "" then lines[#lines + 1] = current end
end

function Hints.addBlock(content, text, role, maxWidth)
    if text == nil or text == "" then return end
    local first = #content.lines + 1
    Hints.wrap(text, maxWidth, content.lines)
    for index = first, #content.lines do content.roles[index] = role end
end

function Hints.build(state, entry)
    local content = { lines = {}, roles = {}, title = nil, titleRole = "text", value = nil, meter = nil }
    local px = Creator.px
    local textWidth = px(Data.maxWidth) - px(24)
    local window = state.window
    if entry.kind == "hp" and Hints.on("creatorhints_hp_tiers") then
        local value = Hints.sliderValue(entry.control)
        if value ~= nil then
            state.value = value
            local standard = Hints.standardHP()
            local index, id = Hints.tierOf(value, standard)
            local band = Data.hp.bands[index]
            local shown = value <= 0 and standard or value
            content.title = Hints.text(Data.tierKey(id)) or id
            content.titleRole = band.role
            content.value = Hints.text(Data.key("hpValue"), { hp = shown })
            content.meter = { index, #Data.hp.bands }
            Hints.addBlock(content, Hints.text(Data.lineKey(id)), "text", textWidth)
            local effective = Hints.inGameHP(window, value) or shown
            local rifle = Hints.hitsFor(effective, "rifle")
            local pistol = Hints.hitsFor(effective, "pistol")
            Hints.addBlock(content, Hints.text(Data.key("hpHits"), { rifle = rifle, pistol = pistol }), "textDim", textWidth)
            Hints.addBlock(content, Hints.text(Data.key("hpWorld"), { hp = effective }), "textDim", textWidth)
            local rules = ProjectALife.CompanionRules
            local mult = rules ~= nil and type(rules.buffs) == "table" and tonumber(rules.buffs.hpScale) or Data.hp.fallbackCompanion
            Hints.addBlock(content, Hints.text(Data.key("hpCompanion"), { mult = mult }), "textDim", textWidth)
        end
        Hints.addBlock(content, Hints.text(entry.key, { hp = Hints.standardHP() }), "textDim", textWidth)
    else
        Hints.addBlock(content, Hints.text(entry.key, { hp = Hints.standardHP() }), "text", textWidth)
    end
    if #content.lines == 0 and content.title == nil then return nil end
    return content
end

function Hints.layout(state, content, entry)
    local px = Creator.px
    local pad = px(10)
    local fontH = Creator.fontHeight(UIFont.Small)
    local titleH = Creator.fontHeight(UIFont.Medium)
    local width, height = px(120), pad * 2
    if content.title ~= nil then
        local titleW = Creator.textWidth(content.title, UIFont.Medium)
        if content.value ~= nil then titleW = titleW + px(16) + Creator.textWidth(content.value, UIFont.Small) end
        width = math.max(width, titleW + pad * 2)
        height = height + titleH + px(4)
        if content.meter ~= nil then height = height + px(8) end
    end
    for index = 1, #content.lines do
        width = math.max(width, Creator.textWidth(content.lines[index], UIFont.Small) + pad * 2)
        height = height + fontH + px(1)
    end
    content.pad, content.fontH, content.titleH = pad, fontH, titleH
    content.width, content.height = width, height
    local control = entry.control
    local ax, ay = control:getAbsoluteX(), control:getAbsoluteY()
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local margin = px(8)
    local x = Hints.clamp(ax, margin, math.max(margin, screenW - width - margin))
    local y = ay + control.height + px(6)
    if y + height > screenH - margin then y = ay - height - px(6) end
    if y < margin then y = margin end
    content.x, content.y = x, y
end

function Hints.paint(self)
    local state = Hints.state
    local content = state ~= nil and state.content or nil
    if content == nil or state.shown ~= true then return end
    if not Hints.live(state.window) then
        Hints.hide(state)
        return
    end
    local px = Creator.px
    local fill, edge = Hints.theme("raised"), Hints.theme("border")
    self:drawRect(0, 0, self.width, self.height, 0.98, fill.r, fill.g, fill.b)
    self:drawRectBorder(0, 0, self.width, self.height, 1, edge.r, edge.g, edge.b)
    local accent = Hints.theme(content.titleRole)
    self:drawRect(0, 0, px(2), self.height, 1, accent.r, accent.g, accent.b)
    local pad, y = content.pad, content.pad
    if content.title ~= nil then
        self:drawText(content.title, pad, y, accent.r, accent.g, accent.b, 1, UIFont.Medium)
        if content.value ~= nil then
            local dim = Hints.theme("textDim")
            self:drawTextRight(content.value, self.width - pad, y + content.titleH - content.fontH - px(2),
                dim.r, dim.g, dim.b, 1, UIFont.Small)
        end
        y = y + content.titleH + px(4)
        if content.meter ~= nil then
            local on, total = content.meter[1], content.meter[2]
            local gap = px(3)
            local segment = math.floor((self.width - pad * 2 - gap * (total - 1)) / total)
            local off = Hints.theme("track")
            for index = 1, total do
                local c = index <= on and accent or off
                self:drawRect(pad + (index - 1) * (segment + gap), y, segment, px(3), 1, c.r, c.g, c.b)
            end
            y = y + px(8)
        end
    end
    for index = 1, #content.lines do
        local c = Hints.theme(content.roles[index] or "text")
        self:drawText(content.lines[index], pad, y, c.r, c.g, c.b, 1, UIFont.Small)
        y = y + content.fontH + px(1)
    end
end

function Hints.panelClass()
    if Hints.Panel ~= nil then return Hints.Panel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeCreatorHintPanel")
    class.prerender = Hints.paint
    class.render = Hints.noop
    Hints.Panel = class
    return class
end

function Hints.noop()
end

function Hints.ensurePanel(state)
    if state.panel ~= nil then return state.panel end
    local class = Hints.panelClass()
    if class == nil then return nil end
    local panel = class:new(0, 0, 10, 10)
    panel:initialise()
    panel:instantiate()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    if type(panel.javaObject) == "table" or type(panel.javaObject) == "userdata" then
        if type(panel.javaObject.setConsumeMouseEvents) == "function" then panel.javaObject:setConsumeMouseEvents(false) end
    end
    if ProjectALife.TalkUi ~= nil and type(ProjectALife.TalkUi.passThrough) == "function" then
        ProjectALife.TalkUi.passThrough(panel)
    end
    state.panel = panel
    return panel
end

function Hints.show(state, entry)
    local content = Hints.build(state, entry)
    if content == nil then return false end
    local panel = Hints.ensurePanel(state)
    if panel == nil then return false end
    Hints.layout(state, content, entry)
    state.content = content
    state.shown = true
    panel:setX(content.x)
    panel:setY(content.y)
    panel:setWidth(content.width)
    panel:setHeight(content.height)
    if state.added ~= true then
        panel:addToUIManager()
        state.added = true
    end
    panel:setVisible(true)
    if type(panel.setAlwaysOnTop) == "function" then panel:setAlwaysOnTop(true) end
    if type(panel.bringToTop) == "function" then panel:bringToTop() end
    Hints.metrics.shown = Hints.metrics.shown + 1
    return true
end

function Hints.hide(state)
    state.shown = false
    state.content = nil
    state.value = nil
    if state.panel ~= nil then state.panel:setVisible(false) end
end

function Hints.live(control)
    if type(control.isReallyVisible) == "function" then return control:isReallyVisible() == true end
    return control:getIsVisible() ~= false
end

function Hints.inside(state, entry, mx, my, wide)
    local control = entry.control
    local ax, ay = control:getAbsoluteX(), control:getAbsoluteY()
    local x0, y0 = ax, ay
    if wide then
        if entry.grow then y0 = y0 - state.grow end
        if entry.side then x0 = x0 - state.reach end
    end
    return mx >= x0 and mx < ax + control.width and my >= y0 and my < ay + control.height
end

function Hints.clipped(control, mx, my)
    local node = control.parent
    local depth = 0
    while node ~= nil and depth < 12 do
        if type(node.getAbsoluteX) == "function" and node.width ~= nil and node.height ~= nil then
            local ax, ay = node:getAbsoluteX(), node:getAbsoluteY()
            if mx < ax or my < ay or mx >= ax + node.width or my >= ay + node.height then return true end
        end
        node = node.parent
        depth = depth + 1
    end
    return false
end

function Hints.pick(state, mx, my)
    Hints.metrics.picks = Hints.metrics.picks + 1
    local entries = state.entries
    local fallback = nil
    for index = 1, #entries do
        local entry = entries[index]
        local control = entry.control
        if Hints.inside(state, entry, mx, my, false) then
            if Hints.live(control) and not Hints.clipped(control, mx, my) then return entry end
        elseif fallback == nil and (entry.grow or entry.side) and Hints.inside(state, entry, mx, my, true) then
            if Hints.live(control) and not Hints.clipped(control, mx, my) then fallback = entry end
        end
    end
    return fallback
end

function Hints.blocked(state)
    local window = state.window
    if window.helpBox ~= nil then return true end
    if Ux.overlayOpen ~= nil and Ux.overlayOpen(window) then return true end
    return false
end

function Hints.tick(window)
    local state = Hints.state
    if state == nil or state.window ~= window then return end
    local mx, my = getMouseX(), getMouseY()
    local now = Hints.now()
    if mx ~= state.mx or my ~= state.my then
        state.mx, state.my = mx, my
        local entry = nil
        if not Hints.blocked(state) then entry = Hints.pick(state, mx, my) end
        if entry ~= state.hot then
            state.hot, state.since, state.suppressed = entry, now, false
            if state.shown then Hints.hide(state) end
        end
    end
    local hot = state.hot
    if hot == nil then
        if state.shown then Hints.hide(state) end
        return
    end
    if hot.kind ~= "hp" and not state.suppressed and type(isMouseButtonDown) == "function" and isMouseButtonDown(0) then
        state.suppressed = true
    end
    if state.suppressed or hot.control.expanded == true then
        if state.shown then Hints.hide(state) end
        return
    end
    if not state.shown then
        if now - state.since >= Data.delayMs then Hints.show(state, hot) end
    elseif hot.kind == "hp" and Hints.sliderValue(hot.control) ~= state.value then
        Hints.metrics.rebuilt = Hints.metrics.rebuilt + 1
        Hints.show(state, hot)
    end
end

function Hints.takeOver(control)
    if control.tooltip ~= nil then
        control.alifeHintStash = control.tooltip
        control.tooltip = nil
    end
end

function Hints.install(window)
    Hints.dispose()
    if not Hints.on("creatorhints_tips") then return 0 end
    local px = Creator.px
    local state = { window = window, entries = {}, grow = px(Data.growPx), reach = px(Data.sideReachPx) }
    for _, row in ipairs(Data.controls) do
        local control = Hints.resolve(window, row[1])
        if control ~= nil and type(control.getAbsoluteX) == "function" then
            state.entries[#state.entries + 1] = { control = control, key = Data.key(row[2]), grow = row.grow == true,
                side = row.side == true, kind = row.kind, path = row[1] }
            Hints.takeOver(control)
        else
            Hints.metrics.missing = Hints.metrics.missing + 1
        end
    end
    Hints.state = state
    Hints.metrics.installed = Hints.metrics.installed + 1
    local prior = window.render
    window.render = function(self)
        prior(self)
        Hints.tick(self)
    end
    return #state.entries
end

function Hints.dispose()
    local state = Hints.state
    Hints.state = nil
    if state == nil or state.panel == nil then return end
    state.shown = false
    state.panel:setVisible(false)
    if state.added == true then state.panel:removeFromUIManager() end
end

function Ux.installHints(window)
    Hints.install(window)
end

Hints.priorClose = Creator.close

function Creator.close(...)
    local result = Hints.priorClose(...)
    if Creator.window == nil then pcall(Hints.dispose) end
    return result
end

local stages = Ux.stages
table.insert(stages, #stages, "installHints")

return Hints
