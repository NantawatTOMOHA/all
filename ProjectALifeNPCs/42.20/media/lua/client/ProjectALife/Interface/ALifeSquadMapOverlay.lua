ProjectALife = ProjectALife or {}

require "ISUI/ISPanel"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Interface/ALifeMenuPrefs"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/Admin/ALifeSquadMapGeometry"
require "ProjectALife/Interface/ALifeSquadMapGlyphs"
require "ProjectALife/Interface/ALifeSquadMapLayout"
require "ProjectALife/Interface/ALifeSquadMapRoutes"
require "ProjectALife/Interface/ALifeSquadMapIcons"
require "ProjectALife/Interface/ALifeSquadMapView"
require "ProjectALife/Interface/ALifeSquadMapTooltip"
require "ProjectALife/Interface/ALifeSquadMapMarks"

local Overlay = ISPanel:derive("ALifeSquadMapOverlay")
ProjectALife.SquadMapOverlay = Overlay
Overlay.instance = nil

Overlay.hoverRadius = 14
Overlay.hitPad = 4

Overlay.groupOrder = { "civilian", "military", "law", "medical", "crime", "elite", "unknown" }
Overlay.stateOrder = { "live", "offline", "place", "outpost" }
Overlay.blocGroups = {
    civilian = "civilian", family = "civilian", worker = "civilian", federation = "civilian",
    military = "military",
    law = "law",
    rescue = "medical", medical = "medical",
    crime = "crime", club = "crime", gang = "crime", raider = "crime", prison = "crime",
    elite = "elite",
}
Overlay.palette = {
    civilian = { 0.35, 0.72, 0.95 },
    military = { 0.28, 0.68, 0.25 },
    law = { 0.18, 0.32, 0.92 },
    medical = { 0.96, 0.52, 0.78 },
    crime = { 0.90, 0.20, 0.16 },
    elite = { 1.00, 0.84, 0.16 },
    unknown = { 0.62, 0.62, 0.62 },
}
Overlay.toneNames = { "ink", "panel", "raised", "line", "hair", "text", "dim", "faint", "accent", "amber", "red", "green", "black", "optPlate", "optCyan" }
Overlay.tone = {}
for _, name in ipairs(Overlay.toneNames) do Overlay.tone[name] = { 0, 0, 0 } end
Overlay.ringLive = Overlay.tone.text
Overlay.ringOffline = Overlay.tone.ink
Overlay.shapes = {}
Overlay.factionBlocs = {}
Overlay.legendOpen = false
Overlay.labelWidths = {}
Overlay.labelWidthCount = 0
Overlay.pulseMs = 900
Overlay.shadowAlpha = 0.3
Overlay.leaderAlpha = 0.55
Overlay.clickSlop = 4

function Overlay.refreshTones()
    local theme = ProjectALife.UI2Theme
    local grey = Overlay.palette.unknown
    for _, name in ipairs(Overlay.toneNames) do
        local slot = Overlay.tone[name]
        local source = theme ~= nil and type(theme.color) == "function" and theme.color(name) or nil
        if type(source) == "table" then
            slot[1], slot[2], slot[3] = source.r, source.g, source.b
        else
            slot[1], slot[2], slot[3] = grey[1], grey[2], grey[3]
        end
    end
    ProjectALife.SquadMapMarks.refresh()
    return Overlay.tone
end
Overlay.refreshTones()

function Overlay.clockMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Overlay.pulse(now)
    local phase = (tonumber(now) or 0) % Overlay.pulseMs / Overlay.pulseMs
    return 0.5 + 0.5 * math.sin(phase * 6.2832)
end

function Overlay.debugOn()
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
end

function Overlay.attach(worldMap, provider, caption)
    if worldMap == nil then return nil end
    local existing = Overlay.instance
    if existing ~= nil and existing.parent == worldMap then
        existing.provider = provider
        existing.caption = caption
        existing:setVisible(true)
        return existing
    end
    local panel = Overlay:new(0, 0, worldMap.width, worldMap.height)
    panel.provider = provider
    panel.caption = caption
    panel.worldMap = worldMap
    panel:initialise()
    panel:setAnchorRight(true)
    panel:setAnchorBottom(true)
    panel.background = false
    worldMap:addChild(panel)
    pcall(Overlay.makeSearch, panel)

    pcall(function()
        if panel.javaObject ~= nil then panel.javaObject:setConsumeMouseEvents(false) end
    end)
    Overlay.instance = panel
    return panel
end

function Overlay.detach()
    local panel = Overlay.instance
    if panel == nil then return end
    pcall(function()
        if panel.parent ~= nil then panel.parent:removeChild(panel) end
    end)
    Overlay.instance = nil
end

function Overlay.controlAt(self, x, y)
    local controls = self.controls
    if type(controls) ~= "table" or tonumber(x) == nil or tonumber(y) == nil then return nil end
    for name, rect in pairs(controls) do
        if x >= rect[1] and x <= rect[1] + rect[3] and y >= rect[2] and y <= rect[2] + rect[4] then return name end
    end
    return nil
end

function Overlay:onMouseDown(x, y)
    self.downX, self.downY = x, y
    return Overlay.controlAt(self, x, y) ~= nil
end

function Overlay.toggleRoutes()
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.setSquadRoutes) ~= "function" then return false end
    prefs.setSquadRoutes(not Overlay.routesOn())
    return true
end

function Overlay.routesOn()
    local routes = ProjectALife.SquadMapRoutes
    return routes ~= nil and routes.enabled() == true
end

function Overlay:onMouseUp(x, y)
    local control = Overlay.controlAt(self, x, y)
    if control == "legend" then
        Overlay.legendOpen = not Overlay.legendOpen
        return true
    end
    if control == "routes" then
        Overlay.toggleRoutes()
        return true
    end
    if control == "labels" then
        ProjectALife.SquadMapView.cycleLabels()
        self.layoutSig = nil
        return true
    end
    if control == "search" then return true end
    local chip = control ~= nil and string.match(control, "^chip_(%a+)$") or nil
    if chip ~= nil then
        ProjectALife.SquadMapView.toggleChip(chip)
        self.layoutSig = nil
        return true
    end
    local moved = math.abs((tonumber(x) or 0) - (tonumber(self.downX) or 0)) + math.abs((tonumber(y) or 0) - (tonumber(self.downY) or 0))
    if moved <= Overlay.clickSlop then
        local key = nil
        if self.hovered ~= nil and self.hoveredKey ~= self.selectedKey then key = self.hoveredKey end
        self.selectedKey = key
    end
    return false
end

function Overlay.menuOn()
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.rightClickOn) == "function" and prefs.rightClickOn() == true
end

function Overlay:onRightMouseDown() return Overlay.menuOn() and self.hovered ~= nil end

function Overlay.menuEntries(row)
    if type(row) ~= "table" then return {} end
    local entries = {}
    if row.outpost == true then
        entries[#entries + 1] = { label = "Send a squad out now", action = "spawnNow" }
        entries[#entries + 1] = { label = "Delay next squad by 1 hour", action = "delay", value = 1 }
        entries[#entries + 1] = { label = "Delay next squad by 24 hours", action = "delay", value = 24 }
        entries[#entries + 1] = { label = "Delay next squad by 7 days", action = "delay", value = 24 * 7 }
        entries[#entries + 1] = { label = "Delay next squad by 30 days", action = "delay", value = 24 * 30 }
        entries[#entries + 1] = { label = "Max squads +1", action = "cap", value = 1 }
        entries[#entries + 1] = { label = "Max squads -1", action = "cap", value = -1 }
    elseif row.groupId ~= nil then
        local members = tonumber(row.members) or 0
        entries[#entries + 1] = { label = "Delete this squad (" .. tostring(members)
            .. (members == 1 and " person)" or " people)"), action = "delete" }
    end
    return entries
end

function Overlay:onRightMouseUp(x, y)
    if not Overlay.menuOn() then return false end
    local row = self.hovered
    local entries = Overlay.menuEntries(row)
    if #entries == 0 then return false end
    local squadMap = ProjectALife.SquadMap
    if squadMap == nil or type(squadMap.act) ~= "function"
            or type(ISContextMenu) ~= "table" or type(ISContextMenu.get) ~= "function" then
        return false
    end

    if type(getPlayerContextMenu) ~= "function" then return false end
    local playerMenu = getPlayerContextMenu(squadMap.playerNum or 0)
    if type(playerMenu) ~= "table" or type(playerMenu.hideAndChildren) ~= "function" then
        return false
    end
    local opened = pcall(function()
        local menu = ISContextMenu.get(squadMap.playerNum or 0,
            self:getAbsoluteX() + x, self:getAbsoluteY() + y)
        for _, entry in ipairs(entries) do
            menu:addOption(entry.label, row, function(target, action, value)
                squadMap.act(action, target, value)
            end, entry.action, entry.value)
        end
    end)
    return opened == true
end
function Overlay:onMouseWheel() return false end

function Overlay.passMoves()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("mapclick_fix") == true
end

function Overlay:onMouseMove(dx, dy)
    if Overlay.passMoves() then return false end
    return ISPanel.onMouseMove(self, dx, dy)
end

function Overlay:onMouseMoveOutside(dx, dy)
    if Overlay.passMoves() then return false end
    return ISPanel.onMouseMoveOutside(self, dx, dy)
end

function Overlay:onMouseUpOutside(x, y)
    if Overlay.passMoves() then return false end
    return ISPanel.onMouseUpOutside(self, x, y)
end

function Overlay.formatHours(hours)
    return ProjectALife.SquadMapTooltip.formatHours(hours)
end

function Overlay.tooltipLines(squad, diagnostics)
    if diagnostics == nil then diagnostics = Overlay.debugOn() end
    local lines = ProjectALife.SquadMapTooltip.lines(squad, diagnostics == true, nil, Overlay.rowBloc(squad))
    if type(Overlay.menuEntries) == "function" and #Overlay.menuEntries(squad) > 0 then
        lines[#lines + 1] = ProjectALife.SquadMapTooltip.lex().words.hint
    end
    return lines
end

function Overlay.measureWidth(font, text)
    return getTextManager():MeasureStringX(font, text)
end

function Overlay.measureHeight(font)
    return getTextManager():getFontHeight(font) + 2
end

local function textWidth(font, text)
    local width = #text * 7
    local ok, measured = pcall(Overlay.measureWidth, font, text)
    if ok then width = measured end
    return width
end

local function lineHeight(font)
    local height = 14
    local ok, measured = pcall(Overlay.measureHeight, font)
    if ok then height = measured end
    return height
end

function Overlay.tooltipIcon(row, squad)
    local glyphs = ProjectALife.SquadMapGlyphs
    if row.icon == "vehicle" then
        return glyphs.vehicleSprite(type(squad) == "table" and squad.veh or nil) or "foot"
    end
    return row.icon
end

Overlay.paint = { r = 0, g = 0, b = 0 }

function Overlay.rgb(c)
    local p = Overlay.paint
    p.r, p.g, p.b = c[1], c[2], c[3]
    return p
end

function Overlay.plate(self, x, y, w, h, on, hover)
    local Ch, c = ProjectALife.UI2Chrome, ProjectALife.UI2Theme.skin("misc")
    local Kit = ProjectALife.UI2Kit
    local tail = ProjectALife.SquadMapIcons.texture(Overlay.plateTail)
    if tail ~= nil and type(self.drawTextureScaled) == "function" then
        local edge = on and c.optKeyEdge or (hover and c.hair or c.line)
        local fill = c.optPlate
        local alpha = hover and 1 or 0.92
        self:drawRect(x + 2, y + 3, w, h, 0.28, 0, 0, 0)
        self:drawRect(x, y, w, h - 4, alpha, fill.r, fill.g, fill.b)
        self:drawTextureScaled(tail, x, y + h - 4, w, 4, alpha, fill.r, fill.g, fill.b)
        self:drawRect(x, y, w, 1, 1, edge.r, edge.g, edge.b)
        self:drawRect(x, y, 1, h - 3, 1, edge.r, edge.g, edge.b)
        if on then self:drawRect(x + 6, y + h - 2, w - 6, 2, 0.9, edge.r, edge.g, edge.b) end
        return
    end
    Kit.rect(self, x + 2, y + 3, w, h, c.black, 0.28)
    Ch.tagFrame(self, x, y, w, h, math.min(6, math.floor(h / 3)), on and c.optKeyEdge or (hover and c.hair or c.line), c.optPlate, hover and 1 or 0.92)
    if on then Kit.rect(self, x + 6, y + h - 2, w - 6, 2, c.optKeyEdge, 0.9) end
end

function Overlay.within(rect, mx, my)
    return mx >= rect[1] and mx <= rect[1] + rect[3] and my >= rect[2] and my <= rect[2] + rect[4]
end

function Overlay:drawTooltip(squad, mx, my)
    local Tip = ProjectALife.SquadMapTooltip
    local View = ProjectALife.SquadMapView
    local font = UIFont.Small
    local lineH = lineHeight(font)
    local tone = Overlay.tone
    local pad, iconW, gap = 8, 12, 4
    local diag = Overlay.debugOn()
    local expanded = diag and self.selectedKey ~= nil and self.selectedKey == self.hoveredKey
    local cached = self.tipCache
    local relation = View.relationOf(squad)
    local built, body, width, boxW, boxH, titleH
    if cached ~= nil and cached.squad == squad and cached.diag == diag and cached.expanded == expanded then
        built, body, width, boxW, boxH, titleH = cached.built, cached.body, cached.width, cached.boxW, cached.boxH, cached.titleH
    else
        built, body, width, boxW, boxH, titleH = Overlay.tipLayout(self, squad, diag, expanded, relation, font, lineH, pad, iconW, gap)
        if built == nil then return end
        self.tipCache = { squad = squad, diag = diag, expanded = expanded, built = built, body = body, width = width, boxW = boxW, boxH = boxH, titleH = titleH }
    end
    Overlay.drawTipBox(self, built, body, boxW, boxH, titleH, relation, mx, my, font, lineH, pad, iconW, gap)
end

function Overlay.tipLayout(self, squad, diag, expanded, relation, font, lineH, pad, iconW, gap)
    local Tip = ProjectALife.SquadMapTooltip
    local bloc = Overlay.rowBloc(squad)
    local built = Tip.build(squad, diag, relation, bloc)
    if built == nil then return nil end
    local diskW = built.saved ~= nil and 11 or 0
    local width = textWidth(font, built.title) + diskW
    local body = {}
    for index = 1, #built.rows do
        local row = built.rows[index]
        local lead = row.key .. ": "
        body[#body + 1] = { icon = Overlay.tooltipIcon(row, squad), lead = lead, text = row.text, leadW = textWidth(font, lead) }
        width = math.max(width, iconW + body[#body].leadW + textWidth(font, row.text))
    end
    if #built.debug > 0 then
        local head = Tip.lex().keys.debug .. ": " .. (expanded and "" or ("+" .. tostring(#built.debug) .. " " .. Tip.lex().words.more))
        body[#body + 1] = { icon = "census", lead = head, text = "", leadW = textWidth(font, head), debug = true }
        width = math.max(width, iconW + body[#body].leadW)
        if expanded then
            for index = 1, #built.debug do
                body[#body + 1] = { lead = built.debug[index], text = "", leadW = textWidth(font, built.debug[index]), debug = true }
                width = math.max(width, iconW + body[#body].leadW)
            end
        end
    end
    local menuHint = type(Overlay.menuEntries) == "function" and #Overlay.menuEntries(squad) > 0 and built.hint or nil
    if menuHint ~= nil then
        body[#body + 1] = { lead = menuHint, text = "", leadW = textWidth(font, menuHint), hint = true }
        width = math.max(width, iconW + body[#body].leadW)
    end
    local titleH = lineH + 8
    return built, body, width, width + pad * 2, titleH + #body * (lineH + gap) + pad, titleH
end

function Overlay.drawTipBox(self, built, body, boxW, boxH, titleH, relation, mx, my, font, lineH, pad, iconW, gap)
    local View = ProjectALife.SquadMapView
    local tone = Overlay.tone
    local x, y = mx + 16, my + 12
    if x + boxW > self.width then x = math.max(0, mx - boxW - 8) end
    if y + boxH > self.height then y = math.max(0, my - boxH - 8) end
    local accent = View.titleTone(relation, tone)
    local Ch, theme = ProjectALife.UI2Chrome, ProjectALife.UI2Theme.skin("misc")
    self:drawRect(x + 2, y + 3, boxW, boxH, 0.3, tone.black[1], tone.black[2], tone.black[3])
    Ch.cutBR(self, x, y, boxW, boxH, 8, theme.optPlate, 0.96)
    self:drawRect(x, y, boxW, titleH, 0.96, accent[1], accent[2], accent[3])
    Ch.frameBR(self, x, y, boxW, boxH, 8, theme.line, 0.9)
    local luminance = accent[1] * 0.3 + accent[2] * 0.59 + accent[3] * 0.11
    local ink = luminance > 0.55 and tone.ink or tone.text
    self:drawText(built.title, x + pad, y + 4, ink[1], ink[2], ink[3], 1, font)
    if built.saved ~= nil then
        ProjectALife.SquadMapGlyphs.sprite(self, "disk", x + boxW - pad - 7, y + math.floor((titleH - 7) / 2),
            ink, accent, built.saved and 1 or 0.4)
    end
    local rowY = y + titleH + gap
    for index = 1, #body do
        local item = body[index]
        local textX = x + pad + iconW
        if item.icon ~= nil then
            local _, iconH = ProjectALife.SquadMapGlyphs.size(item.icon)
            ProjectALife.SquadMapGlyphs.sprite(self, item.icon, x + pad, rowY + math.floor((lineH - iconH) / 2),
                tone.hair, tone.ink, 1)
        end
        if item.debug or item.hint then
            self:drawText(item.lead, textX, rowY, tone.faint[1], tone.faint[2], tone.faint[3], 1, font)
        else
            self:drawText(item.lead, textX, rowY, tone.dim[1], tone.dim[2], tone.dim[3], 1, font)
            self:drawText(item.text, textX + item.leadW, rowY, tone.text[1], tone.text[2], tone.text[3], 1, font)
        end
        rowY = rowY + lineH + gap
    end
end

function Overlay:drawCaption()
    local text = self.caption
    if type(text) == "function" then text = text() end
    if type(text) ~= "string" or text == "" then return end
    local tone = Overlay.tone
    local w = textWidth(UIFont.Small, text)
    local x, y = 12, 12
    local c = ProjectALife.UI2Theme.skin("misc")
    ProjectALife.UI2Chrome.tagFrame(self, x - 6, y - 4, w + 20, 24, 8, c.optKeyEdge, c.optPlate, 0.95)
    self:drawText(text, x + 2, y, tone.text[1], tone.text[2], tone.text[3], 1, UIFont.Small)
end

function Overlay.rowHalf(radius, dy, form)
    if dy < -radius or dy > radius then return nil end
    if form == "circle" then return math.floor(math.sqrt(radius * radius + radius - dy * dy)) end
    if form == "diamond" then return radius - math.abs(dy) end
    return radius
end

function Overlay.addRects(rects, y, height, half, hole)
    if hole == nil then
        rects[#rects + 1] = { -half, y, half * 2 + 1, height }
    elseif half > hole then
        local width = half - hole
        rects[#rects + 1] = { -half, y, width, height }
        rects[#rects + 1] = { hole + 1, y, width, height }
    end
end

function Overlay.buildShape(outer, inner, form)
    local rects = {}
    local runY, runHalf, runHole
    for dy = -outer, outer + 1 do
        local half, hole
        if dy <= outer then
            half = Overlay.rowHalf(outer, dy, form)
            if inner ~= nil then hole = Overlay.rowHalf(inner, dy, form) end
        end
        if runY ~= nil and (half ~= runHalf or hole ~= runHole) then
            Overlay.addRects(rects, runY, dy - runY, runHalf, runHole)
            runY = nil
        end
        if half ~= nil and runY == nil then runY, runHalf, runHole = dy, half, hole end
    end
    return rects
end

function Overlay.shape(outer, inner, form)
    local byForm = Overlay.shapes[form or "square"]
    if byForm == nil then
        byForm = {}
        Overlay.shapes[form or "square"] = byForm
    end
    local byOuter = byForm[outer]
    if byOuter == nil then
        byOuter = {}
        byForm[outer] = byOuter
    end
    local key = inner or -1
    local rects = byOuter[key]
    if rects == nil then
        rects = Overlay.buildShape(outer, inner, form)
        byOuter[key] = rects
    end
    return rects
end

function Overlay.hitRadius(radius)
    return math.max(Overlay.hoverRadius, (tonumber(radius) or 0) + Overlay.hitPad)
end

function Overlay.hitDistance(dx, dy, radius)
    local d = dx * dx + dy * dy
    if math.abs(dx) <= radius and math.abs(dy) <= radius then return d end
    return nil
end

function Overlay.blocGroup(bloc)
    if type(bloc) ~= "string" then return "unknown" end
    local group = Overlay.blocGroups[bloc]
    if group == nil then group = Overlay.blocGroups[string.lower(bloc)] end
    if group == nil then return "unknown" end
    return group
end

function Overlay.rowBloc(row)
    local bloc = row.bloc
    if type(bloc) == "string" and bloc ~= "" then return bloc end
    local id = row.factionId
    if type(id) ~= "string" or id == "" then return nil end
    bloc = Overlay.factionBlocs[id]
    if bloc ~= nil then return bloc end
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if catalog == nil or type(catalog.faction) ~= "function" then return nil end
    if rules == nil or type(rules.blocOf) ~= "function" then return nil end
    local faction = catalog.faction(id)
    if type(faction) ~= "table" then return nil end
    bloc = rules.blocOf(faction)
    if type(bloc) ~= "string" or bloc == "" then return nil end
    Overlay.factionBlocs[id] = bloc
    return bloc
end

function Overlay.colorOf(group)
    local color = Overlay.palette[group]
    if color == nil then return Overlay.palette.unknown end
    return color
end

function Overlay.markerKind(row)
    if row.outpost == true then return "outpost" end
    if row.place == true then return "place" end
    if row.encounter == true then return "encounter" end
    if row.offline == true then return "offline" end
    return "live"
end

function Overlay.markerRadius(kind, members)
    if kind == "outpost" then return 4 end
    if kind == "place" then return 2 end
    if kind == "encounter" then return 3 end
    if (tonumber(members) or 1) >= 3 then return 3 end
    return 2
end

function Overlay.markerExtent(kind, radius)
    if kind == "outpost" then return radius + 3 end
    if kind == "live" then return radius + 2 end
    return radius + 1
end

function Overlay:drawShape(cx, cy, outer, inner, color, alpha)
    local rects = Overlay.shape(outer, inner, self.form)
    local r, g, b = color[1], color[2], color[3]
    for index = 1, #rects do
        local rect = rects[index]
        self:drawRect(cx + rect[1], cy + rect[2], rect[3], rect[4], alpha, r, g, b)
    end
end

function Overlay:drawMarker(kind, color, radius, cx, cy)
    if kind == "place" or kind == "encounter" then
        self:drawShape(cx, cy, radius + 1, radius, Overlay.ringOffline, 0.95)
        self:drawShape(cx, cy, radius, radius - 2, color, 0.95)
    elseif kind == "outpost" then
        self:drawShape(cx, cy, radius + 3, nil, Overlay.ringOffline, 0.95)
        self:drawShape(cx, cy, radius + 2, nil, Overlay.ringLive, 0.95)
        self:drawShape(cx, cy, radius + 1, nil, Overlay.ringOffline, 0.95)
        self:drawShape(cx, cy, radius, nil, color, 0.95)
    elseif kind == "live" then
        self:drawShape(cx, cy, radius + 2, nil, Overlay.ringOffline, 0.95)
        self:drawShape(cx, cy, radius + 1, nil, Overlay.ringLive, 0.95)
        self:drawShape(cx, cy, radius, nil, color, 0.95)
    else
        self:drawShape(cx, cy, radius + 1, nil, Overlay.ringOffline, 0.95)
        self:drawShape(cx, cy, radius, nil, color, 0.95)
    end
end

Overlay.entryKeys = { "squad", "index", "sx", "sy", "kind", "radius", "extent", "group", "key", "size", "glyph", "dir", "vehicle",
    "iconCx", "iconCy", "iconW", "iconH", "iconX", "iconY", "link", "want", "match", "placed", "w", "h", "lx", "ly", "leader",
    "cluster", "priority", "text", "role", "color", "mark", "forced", "pinned", "name", "count", "live", "chipW", "interest",
    "carHalf", "carReach", "carWX", "carWY", "carSize", "hit", "chipText", "nameW", "visible" }

function Overlay.resetEntry(entry)
    local keys = Overlay.entryKeys
    for i = 1, #keys do entry[keys[i]] = nil end
    return entry
end

function Overlay.transform(self, api)
    local xf = self.xf
    if xf == nil then
        xf = {}
        self.xf = xf
    end
    local x0, x1, x2 = api:worldToUIX(0, 0), api:worldToUIX(1000, 0), api:worldToUIX(0, 1000)
    local y0, y1, y2 = api:worldToUIY(0, 0), api:worldToUIY(1000, 0), api:worldToUIY(0, 1000)
    xf.ax, xf.bx, xf.cx = (x1 - x0) / 1000, (x2 - x0) / 1000, x0
    xf.ay, xf.by, xf.cy = (y1 - y0) / 1000, (y2 - y0) / 1000, y0
    return xf
end

function Overlay.place(entry, xf)
    local squad = entry.squad
    local sx = math.floor(xf.ax * squad.x + xf.bx * squad.y + xf.cx + 0.5)
    local sy = math.floor(xf.ay * squad.x + xf.by * squad.y + xf.cy + 0.5)
    entry.sx, entry.sy = sx, sy
    if entry.vehicle ~= nil then
        local reach = entry.carReach
        local cx, cy = sx + reach, sy
        entry.link = nil
        if entry.carWX ~= nil then
            local ux = xf.ax * entry.carWX + xf.bx * entry.carWY + xf.cx
            local uy = xf.ay * entry.carWX + xf.by * entry.carWY + xf.cy
            local ox, oy = ux - sx, uy - sy
            if ox * ox + oy * oy > reach * reach then
                cx, cy = math.floor(ux + 0.5), math.floor(uy + 0.5)
                entry.link = true
            end
        end
        entry.iconCx, entry.iconCy = cx, cy
        entry.iconX, entry.iconY = cx - entry.carHalf, cy - entry.carHalf
    end
end

function Overlay.build(self, squad, index, slot, xf)
    local Marks = ProjectALife.SquadMapMarks
    local kind = Overlay.markerKind(squad)
    local group = Overlay.blocGroup(Overlay.rowBloc(squad))
    local role = Marks.roleFor(squad, group)
    local entry = Overlay.resetEntry(slot or {})
    entry.squad, entry.index, entry.kind = squad, index, kind
    entry.group, entry.role, entry.live = group, role, kind == "live"
    entry.key = ProjectALife.SquadMapRoutes.keyOf(squad, index)
    entry.color = Marks.colorFor(squad, role, ProjectALife.SquadMapView.relationOf(squad))
    entry.interest = role == "companion"
    if kind == "place" or kind == "encounter" then
        entry.radius = Overlay.markerRadius(kind, squad.members)
        entry.extent = Overlay.markerExtent(kind, entry.radius)
    else
        entry.mark = true
        entry.size = Marks.sizeFor(self.scale, squad.members)
        entry.radius = Overlay.markerRadius(kind, squad.members)
        entry.extent = Marks.extent(entry.size)
    end
    local state = self.showVehicles ~= false and squad.veh or nil
    if state ~= nil then
        local icons = ProjectALife.SquadMapIcons
        local size = icons.pixelSize(self.scale)
        entry.size = size
        if state == "car" or state == "heli" then
            entry.mark = nil
            entry.glyph, entry.dir = state, icons.heading(squad)
            entry.extent = icons.extent(size)
        elseif state == "parked" then
            entry.vehicle = state
            entry.size = Marks.sizeFor(self.scale, squad.members)
            local half = math.floor(size / 2)
            entry.carSize, entry.carHalf = size, half
            entry.carReach = entry.extent + half + 2
            local vx, vy = tonumber(squad.vx), tonumber(squad.vy)
            if vx ~= nil and vy ~= nil then entry.carWX, entry.carWY = vx, vy end
            entry.iconW, entry.iconH = size, size
        end
    end
    if xf ~= nil then Overlay.place(entry, xf) end
    return entry
end

function Overlay.entry(self, api, squad, index, slot)
    local xf = Overlay.transform(self, api)
    local sx = xf.ax * squad.x + xf.bx * squad.y + xf.cx
    local sy = xf.ay * squad.x + xf.by * squad.y + xf.cy
    if sx < -40 or sy < -40 or sx > self.width + 40 or sy > self.height + 40 then return nil end
    return Overlay.build(self, squad, index, slot, xf)
end

function Overlay.drawShadow(self, cx, cy, extent)
    local black = Overlay.tone.black
    self:drawRect(cx - extent + 1, cy - extent + 3, extent * 2 + 1, extent * 2 - 1, Overlay.shadowAlpha, black[1], black[2], black[3])
    self:drawRect(cx - extent + 2, cy - extent + 2, extent * 2 - 1, extent * 2 + 1, Overlay.shadowAlpha, black[1], black[2], black[3])
end

function Overlay.ring(self, cx, cy, outer, color, alpha)
    local icons = ProjectALife.SquadMapIcons
    local tex = icons.texture("cluster_r")
    if tex ~= nil and type(self.drawTextureScaled) == "function" then
        local w = math.floor(30 * outer / 10.3 + 0.5)
        self:drawTextureScaled(tex, cx - math.floor(w / 2), cy - math.floor(w / 2), w, w, alpha, color[1], color[2], color[3])
    else
        self:drawShape(cx, cy, outer, outer - 1, color, alpha)
    end
end

function Overlay.drawPing(self, entry, progress)
    local tone = Overlay.tone
    local grow = math.floor(progress * 8)
    self:drawShape(entry.sx, entry.sy, entry.extent + 2 + grow, entry.extent + 1 + grow, tone.text, 1 - progress)
end

function Overlay.drawEntry(self, entry)
    local squad, cx, cy = entry.squad, entry.sx, entry.sy
    local tone = Overlay.tone
    local icons = ProjectALife.SquadMapIcons
    local color = entry.color
    self.form = "circle"
    if entry.key ~= nil and entry.key == self.hoveredKey then
        Overlay.ring(self, cx, cy, entry.extent + 5, tone.text, 0.7)
    end
    if entry.glyph ~= nil then
        icons.draw(self, entry.glyph, entry.size, entry.dir, cx, cy, color, tone, 1)
    elseif entry.mark then
        ProjectALife.SquadMapMarks.draw(self, entry.role, entry.size, cx, cy, color, entry.live, tone, 1)
    else
        self.form = ProjectALife.SquadMapGlyphs.formOf(entry.group)
        Overlay.drawShadow(self, cx, cy, entry.extent)
        self:drawMarker(entry.kind, color, entry.radius, cx, cy)
        self.form = "circle"
    end
    if squad.fight == true then
        local beat = Overlay.pulse(self.nowMs or Overlay.clockMs())
        Overlay.ring(self, cx, cy, entry.extent + 4, tone.red, 0.2 + 0.5 * beat)
    end
    if entry.key ~= nil and entry.key == self.selectedKey then
        Overlay.ring(self, cx, cy, entry.extent + 6, tone.accent, 0.95)
    end
    if entry.key ~= nil and entry.key == self.firstMatchKey then
        Overlay.ring(self, cx, cy, entry.extent + 8, tone.amber, 0.95)
    end
    local View = ProjectALife.SquadMapView
    if View.pingCount > 0 then
        local ping = View.pingAge(entry.key, self.nowMs or Overlay.clockMs())
        if ping ~= nil then Overlay.drawPing(self, entry, ping) end
    end
    self.form = nil
    if entry.vehicle ~= nil then
        if entry.link and type(self.drawLine2) == "function" then
            self:drawLine2(cx, cy, entry.iconCx, entry.iconCy, Overlay.leaderAlpha, tone.dim[1], tone.dim[2], tone.dim[3])
        end
        icons.draw(self, "car", entry.carSize or entry.size, nil, entry.iconCx, entry.iconCy, tone.dim, tone, 0.9)
    end
end

function Overlay.labelName(squad)
    return ProjectALife.SquadMapTooltip.nameOf(tostring(squad.label or "squad"))
end

function Overlay.labelCount(squad)
    local members = tonumber(squad.members) or 1
    if members > 1 then return members end
    return nil
end

function Overlay.labelText(squad)
    local label = Overlay.labelName(squad)
    if (tonumber(squad.members) or 1) > 1 then
        label = label .. "  (" .. tostring(squad.members) .. ")"
    end
    return label
end

function Overlay.drawRow(self, api, squad, mx, my)
    local entry = Overlay.entry(self, api, squad, 0)
    if entry == nil then return nil end
    Overlay.drawEntry(self, entry)
    if entry.kind ~= "place" then
        local tone = Overlay.tone
        self:drawText(Overlay.labelText(squad), entry.sx + entry.extent + 4, entry.sy - 7,
            tone.text[1], tone.text[2], tone.text[3], 1, UIFont.Small)
    end
    return Overlay.hitDistance(mx - entry.sx, my - entry.sy, Overlay.hitRadius(entry.extent))
end

function Overlay.collectAbandoned(self, xf)
    local cars = self.abandoned
    if cars == nil then
        cars = { count = 0 }
        self.abandoned = cars
    end
    cars.count = 0
    local rows = self.abandonRows
    if not self.showVehicles or rows == nil then return cars end
    local size = ProjectALife.SquadMapIcons.pixelSize(self.scale)
    for i = 1, #rows do
        local squad = rows[i]
        local sx = xf.ax * squad.vx + xf.bx * squad.vy + xf.cx
        local sy = xf.ay * squad.vx + xf.by * squad.vy + xf.cy
        if sx >= -20 and sy >= -20 and sx <= self.width + 20 and sy <= self.height + 20 then
            local n = cars.count + 1
            local car = cars[n]
            if car == nil then
                car = {}
                cars[n] = car
            end
            car.cx, car.cy, car.size = math.floor(sx + 0.5), math.floor(sy + 0.5), size
            cars.count = n
        end
    end
    return cars
end

function Overlay.drawAbandoned(self)
    local cars = self.abandoned
    if cars == nil then return end
    local icons, tone = ProjectALife.SquadMapIcons, Overlay.tone
    for index = 1, cars.count do
        local car = cars[index]
        icons.draw(self, "car", car.size, nil, car.cx, car.cy, tone.faint, tone, 0.7)
        icons.cross(self, car.cx, car.cy, math.max(2, math.floor(car.size / 4)), tone.red, tone.ink)
    end
end

function Overlay.rowColor(row)
    local Marks = ProjectALife.SquadMapMarks
    local role = Marks.roleFor(row, Overlay.blocGroup(Overlay.rowBloc(row)))
    return Marks.colorFor(row, role, ProjectALife.SquadMapView.relationOf(row))
end

function Overlay.labelFont()
    if type(UIFont) == "table" and UIFont.NewSmall ~= nil then return UIFont.NewSmall end
    return UIFont.Small
end

function Overlay.labelWidth(text)
    local width = Overlay.labelWidths[text]
    if width == nil then
        if Overlay.labelWidthCount >= 512 then
            Overlay.labelWidths, Overlay.labelWidthCount = {}, 0
        end
        width = ProjectALife.UI2Kit.measure(Overlay.labelFont(), text)
        Overlay.labelWidths[text] = width
        Overlay.labelWidthCount = Overlay.labelWidthCount + 1
    end
    return width
end

function Overlay.priority(entry)
    local squad = entry.squad
    local value = tonumber(squad.members) or 1
    if squad.fight == true then value = value + 50 end
    if entry.kind == "outpost" then value = value + 30 end
    if entry.kind == "live" then value = value + 10 end
    if entry.interest then value = value + 20 end
    return value
end

function Overlay.scaleRatio(api)
    return (api:worldToUIX(1000, 0) - api:worldToUIX(0, 0)) / 1000
end

function Overlay.scaleOf(api)
    local scale = 1
    local ok, measured = pcall(Overlay.scaleRatio, api)
    if ok then scale = measured end
    return scale
end

function Overlay.mapApiOf(self)
    return self.worldMap.mapAPI
end

function Overlay.mouseOf(self)
    return self:getMouseX(), self:getMouseY()
end

function Overlay.consumeMouse(self, over)
    self.javaObject:setConsumeMouseEvents(over)
end

function Overlay.labelPlate(lineH)
    return lineH + 4
end

function Overlay.labelBox(entry, lineH)
    local squad = entry.squad
    if entry.name == nil then
        local name = Overlay.labelName(squad)
        entry.name = name
        entry.nameW = Overlay.labelWidth(name)
        local count = Overlay.labelCount(squad)
        entry.count = count
        if count ~= nil then
            entry.chipText = "x" .. tostring(count)
            entry.chipW = Overlay.labelWidth(entry.chipText) + 7
        end
    end
    local w = 2 + 5 + entry.nameW + 1 + 6
    if entry.count ~= nil then w = w + entry.chipW + 3 end
    return w, Overlay.labelPlate(lineH)
end

Overlay.layoutGapMs = 250

function Overlay.layoutLabels(self, entries, scale, lineH, clusters)
    local Layout = ProjectALife.SquadMapLayout
    local reserved = self.reservedRects
    if reserved == nil then
        reserved = {}
        self.reservedRects = reserved
    end
    local used = 0
    local forcedSig = 0
    for index = 1, #entries do
        local entry = entries[index]
        entry.placed, entry.w, entry.h = false, nil, lineH
        entry.forced = entry.key ~= nil and (entry.key == self.hoveredKey or entry.key == self.selectedKey
            or entry.key == self.firstMatchKey or entry.squad.fight == true) or nil
        if entry.forced then forcedSig = (forcedSig * 31 + entry.index) % 1000003 end
        if entry.kind ~= "place" and entry.cluster == nil and entry.want == true then
            entry.w, entry.h = Overlay.labelBox(entry, lineH)
        end
        if entry.vehicle ~= nil then
            used = used + 1
            local rect = reserved[used]
            if rect == nil then rect = {} reserved[used] = rect end
            rect[1], rect[2], rect[3], rect[4] = entry.iconX - 1, entry.iconY - 1, entry.iconW + 2, entry.iconH + 2
        end
    end
    for index = 1, #clusters do
        used = used + 1
        local rect = reserved[used]
        if rect == nil then rect = {} reserved[used] = rect end
        local reach = Overlay.clusterRadius(clusters[index]) + 3
        rect[1], rect[2], rect[3], rect[4] = math.floor(clusters[index].cx) - reach, math.floor(clusters[index].cy) - reach, reach * 2 + 1, reach * 2 + 1
    end
    local cars = self.abandoned
    for index = 1, cars ~= nil and cars.count or 0 do
        local car = cars[index]
        used = used + 1
        local rect = reserved[used]
        if rect == nil then rect = {} reserved[used] = rect end
        local half = math.floor(car.size / 2) + 2
        rect[1], rect[2], rect[3], rect[4] = car.cx - half, car.cy - half, half * 2, half * 2
    end
    for index = #reserved, used + 1, -1 do reserved[index] = nil end
    local signature = Layout.signature(entries, scale)
    local now = self.nowMs or 0
    local stale = self.layoutSig ~= signature or type(self.layoutOffsets) ~= "table"
    local urgent = stale and (type(self.layoutOffsets) ~= "table" or self.layoutDirty or self.layoutForced ~= forcedSig
        or self.layoutScale ~= scale or now - (self.layoutAt or 0) >= Overlay.layoutGapMs)
    if urgent then
        Layout.place(entries, self.width, self.height, reserved)
        local offsets = {}
        for _, entry in ipairs(entries) do
            if entry.placed then offsets[entry.index] = { entry.lx - entry.sx, entry.ly - entry.sy, entry.leader } end
        end
        self.layoutSig, self.layoutOffsets, self.layoutAt, self.layoutForced, self.layoutScale = signature, offsets, now, forcedSig, scale
        self.layoutDirty = nil
    else
        Layout.metrics.reused = Layout.metrics.reused + 1
        for index = 1, #entries do
            local entry = entries[index]
            local offset = entry.w ~= nil and self.layoutOffsets[entry.index] or nil
            if offset ~= nil then
                entry.placed, entry.lx, entry.ly, entry.leader = true, entry.sx + offset[1], entry.sy + offset[2], offset[3]
            end
        end
    end
    return clusters
end

Overlay.plateTail = "plate_tail"

function Overlay.drawLabel(self, entry, text, x, y, w, h, leader)
    local tone = Overlay.tone
    if leader and type(self.drawLine2) == "function" then
        local nearX = math.max(x, math.min(entry.sx, x + w))
        local nearY = math.max(y, math.min(entry.sy, y + h))
        self:drawLine2(entry.sx, entry.sy, nearX, nearY, Overlay.leaderAlpha, tone.dim[1], tone.dim[2], tone.dim[3])
    end
    local plate = tone.optPlate
    local color = entry.color or Overlay.colorOf(entry.group)
    local font = Overlay.labelFont()
    local lit = entry.key ~= nil and (entry.key == self.hoveredKey or entry.key == self.selectedKey)
    local alpha = lit and 0.95 or 0.84
    local tail = ProjectALife.SquadMapIcons.texture(Overlay.plateTail)
    if tail ~= nil and type(self.drawTextureScaled) == "function" then
        self:drawRect(x, y, w, h - 4, alpha, plate[1], plate[2], plate[3])
        self:drawTextureScaled(tail, x, y + h - 4, w, 4, alpha, plate[1], plate[2], plate[3])
    else
        ProjectALife.UI2Chrome.cutBR(self, x, y, w, h, 3, ProjectALife.UI2Theme.skin("misc").optPlate, alpha)
    end
    self:drawRect(x, y, 2, h, 1, color[1], color[2], color[3])
    local ty = y + math.floor((h - ProjectALife.UI2Kit.fontH(font)) / 2)
    local text1 = entry.name or text
    local f = ProjectALife.UI2Kit.f(font)
    self:drawText(text1, x + 8, ty, tone.text[1], tone.text[2], tone.text[3], 1, f)
    self:drawText(text1, x + 7, ty, tone.text[1], tone.text[2], tone.text[3], 0.9, f)
    if entry.count ~= nil then
        local chipW = entry.chipW or 14
        local cx = x + w - chipW - 3
        self:drawRect(cx, y + 3, chipW, h - 6, 0.95, color[1], color[2], color[3])
        self:drawText(entry.chipText or ("x" .. tostring(entry.count)), cx + 4, ty, tone.ink[1], tone.ink[2], tone.ink[3], 1, f)
    end
end

function Overlay.clusterRadius(cluster)
    if #cluster >= 10 then return 13 end
    return 11
end

function Overlay.clusterColor(cluster)
    local best, bestCount = nil, 0
    local scratch = Overlay.clusterScratch
    if scratch == nil then
        scratch = {}
        Overlay.clusterScratch = scratch
    end
    for i = #scratch, 1, -1 do scratch[i] = nil end
    for i = 1, #cluster do
        local c = cluster[i].color
        local seen = 0
        for j = 1, #scratch, 2 do
            if scratch[j] == c then
                scratch[j + 1] = scratch[j + 1] + 1
                seen = scratch[j + 1]
            end
        end
        if seen == 0 then
            scratch[#scratch + 1] = c
            scratch[#scratch + 1] = 1
            seen = 1
        end
        if seen > bestCount then best, bestCount = c, seen end
    end
    return best or Overlay.tone.dim
end

function Overlay.clusterFighting(cluster)
    for i = 1, #cluster do
        if cluster[i].squad.fight == true then return true end
    end
    return false
end

function Overlay.drawBadge(self, cluster, lineH)
    local tone = Overlay.tone
    local count = #cluster
    local cx, cy = math.floor(cluster.cx + 0.5), math.floor(cluster.cy + 0.5)
    local radius = Overlay.clusterRadius(cluster)
    local color = Overlay.clusterColor(cluster)
    local font = Overlay.labelFont()
    local icons = ProjectALife.SquadMapIcons
    local ring, dark, shade = icons.texture("cluster_r"), icons.texture("cluster_d"), icons.texture("cluster_o")
    local textured = ring ~= nil and dark ~= nil and shade ~= nil and type(self.drawTextureScaled) == "function"
    self.form = "circle"
    if Overlay.clusterFighting(cluster) then
        local beat = Overlay.pulse(self.nowMs or Overlay.clockMs())
        self:drawShape(cx, cy, radius + 4, radius + 3, tone.red, 0.12 + 0.34 * beat)
    end
    if textured then
        local w = math.floor((radius * 2 + 2) * 30 / 24 + 0.5)
        local x, y = cx - math.floor(w / 2), cy - math.floor(w / 2)
        if cluster == self.hoveredCluster then
            local g = w + 8
            self:drawTextureScaled(ring, cx - math.floor(g / 2), cy - math.floor(g / 2), g, g, 0.45, color[1], color[2], color[3])
        end
        self:drawTextureScaled(shade, x, y, w, w, 0.96, tone.ink[1], tone.ink[2], tone.ink[3])
        self:drawTextureScaled(dark, x, y, w, w, 0.97, tone.optPlate[1], tone.optPlate[2], tone.optPlate[3])
        self:drawTextureScaled(ring, x, y, w, w, 1, color[1], color[2], color[3])
    else
        self:drawShape(cx + 1, cy + 2, radius + 1, nil, tone.black, 0.3)
        if cluster == self.hoveredCluster then self:drawShape(cx, cy, radius + 3, radius + 1, color, 0.35) end
        self:drawShape(cx, cy, radius + 1, nil, tone.ink, 0.96)
        self:drawShape(cx, cy, radius, nil, color, 1)
        self:drawShape(cx, cy, radius - 2, nil, tone.optPlate, 0.96)
    end
    self.form = nil
    local text = cluster.text
    if text == nil or cluster.textCount ~= count then
        text = tostring(count)
        cluster.text, cluster.textCount = text, count
    end
    local textW = Overlay.labelWidth(text)
    local textH = ProjectALife.UI2Kit.fontH(font)
    local f = ProjectALife.UI2Kit.f(font)
    local x = cx - math.floor(textW / 2)
    local y = cy - math.floor(textH / 2)
    self:drawText(text, x + 1, y, tone.text[1], tone.text[2], tone.text[3], 1, f)
    self:drawText(text, x, y, tone.text[1], tone.text[2], tone.text[3], 1, f)
end

function Overlay.drawLabels(self, entries, clusters, lineH)
    for index = 1, #entries do
        local entry = entries[index]
        if entry.placed and entry.w ~= nil then
            Overlay.drawLabel(self, entry, entry.name, entry.lx, entry.ly, entry.w, entry.h, entry.leader)
        end
    end
    for index = 1, #entries do
        local entry = entries[index]
        local lit = entry.key ~= nil and (entry.squad == self.hovered or entry.key == self.selectedKey)
        if lit and entry.kind ~= "place" and not entry.placed and entry.cluster == nil then
            local w, h = Overlay.labelBox(entry, lineH)
            local x = math.max(0, math.min(entry.sx + entry.extent + 4, self.width - w))
            local y = math.max(0, math.min(entry.sy - math.floor(h / 2), self.height - h))
            Overlay.drawLabel(self, entry, entry.name, x, y, w, h, false)
        end
    end
end

function Overlay.legendNames()
    local names = Overlay.legendText
    if names ~= nil then return names end
    local ready = ProjectALife.Text ~= nil and type(ProjectALife.Text.ui) == "function"
    names = {}
    names.heading = ready and ProjectALife.Text.ui("Squad key") or "Squad key"
    names.civilian = ready and ProjectALife.Text.ui("Civilian") or "Civilian"
    names.military = ready and ProjectALife.Text.ui("Military") or "Military"
    names.law = ready and ProjectALife.Text.ui("Law") or "Law"
    names.medical = ready and ProjectALife.Text.ui("Medical") or "Medical"
    names.crime = ready and ProjectALife.Text.ui("Crime") or "Crime"
    names.elite = ready and ProjectALife.Text.ui("Elite") or "Elite"
    names.unknown = ready and ProjectALife.Text.ui("Unknown") or "Unknown"
    names.live = ready and ProjectALife.Text.ui("Live") or "Live"
    names.offline = ready and ProjectALife.Text.ui("Offline") or "Offline"
    names.place = ready and ProjectALife.Text.ui("Place") or "Place"
    names.outpost = ready and ProjectALife.Text.ui("Outpost") or "Outpost"
    names.car = ready and ProjectALife.Text.ui("In car") or "In car"
    names.parked = ready and ProjectALife.Text.ui("Parked") or "Parked"
    names.abandoned = ready and ProjectALife.Text.ui("Left behind") or "Left behind"
    names.heli = ready and ProjectALife.Text.ui("Heli") or "Heli"
    names.moving = ready and ProjectALife.Text.ui("Moving") or "Moving"
    names.planned = ready and ProjectALife.Text.ui("Planned") or "Planned"
    names.fighting = ready and ProjectALife.Text.ui("Fighting") or "Fighting"
    names.routesOn = ready and ProjectALife.Text.ui("Routes: on") or "Routes: on"
    names.routesOff = ready and ProjectALife.Text.ui("Routes: off") or "Routes: off"
    names.pinged = ready and ProjectALife.Text.ui("Just got out") or "Just got out"
    names.saved = ready and ProjectALife.Text.ui("Saved") or "Saved"
    names.session = ready and ProjectALife.Text.ui("Session only") or "Session only"
    names.labelsSmart = ready and ProjectALife.Text.ui("Labels: smart") or "Labels: smart"
    names.labelsAll = ready and ProjectALife.Text.ui("Labels: all") or "Labels: all"
    names.labelsNone = ready and ProjectALife.Text.ui("Labels: none") or "Labels: none"
    names.Friendly = ready and ProjectALife.Text.ui("Friendly") or "Friendly"
    names.Neutral = ready and ProjectALife.Text.ui("Neutral") or "Neutral"
    names.Hostile = ready and ProjectALife.Text.ui("Hostile") or "Hostile"
    names.Vehicles = ready and ProjectALife.Text.ui("Vehicles") or "Vehicles"
    names.Outposts = ready and ProjectALife.Text.ui("Outposts") or "Outposts"
    names.search = ready and ProjectALife.Text.ui("Search squads") or "Search squads"
    Overlay.legendText = names
    return names
end

Overlay.vehicleOrder = { "car", "parked", "abandoned", "heli" }
Overlay.routeOrder = { "moving", "planned" }
Overlay.noteOrder = { "pinged", "saved", "session" }

function Overlay:legendOrigin(boxW, boxH)
    local key = self.worldMap ~= nil and self.worldMap.keyUI or nil
    if type(key) == "table" and type(key.isVisible) == "function" and key:isVisible() == true then
        local left, top = tonumber(key.x) or 10, tonumber(key.y) or 10
        local below = top + (tonumber(key.height) or 0) + 8
        if below + boxH <= self.height - 8 then return left, below end
        return left + (tonumber(key.width) or 0) + 10, 42
    end
    return 10, 42
end

function Overlay.legendTextWidth(names, font)
    local textW = Overlay.legendWidth
    if textW ~= nil then return textW end
    textW = textWidth(font, names.heading) + 16
    local lists = { Overlay.groupOrder, Overlay.stateOrder, Overlay.vehicleOrder, Overlay.routeOrder, Overlay.noteOrder, { "fighting" } }
    for _, list in ipairs(lists) do
        for _, id in ipairs(list) do textW = math.max(textW, textWidth(font, names[id])) end
    end
    Overlay.legendWidth = textW
    return textW
end

function Overlay:drawLegend()
    local names = Overlay.legendNames()
    local tone = Overlay.tone
    local font = UIFont.Small
    local lineH = lineHeight(font)
    local rowH = math.max(lineH, 14)
    local textW = Overlay.legendTextWidth(names, font)
    local pad, sampleX, textX = 6, 16, 32
    local outpostH = math.max(rowH, 2 * Overlay.markerExtent("outpost", Overlay.markerRadius("outpost")) + 4)
    local boxW = textX + textW + pad
    local boxH = pad * 2 + rowH
    local open = Overlay.legendOpen == true
    if open then
        boxH = pad * 2 + rowH * (#Overlay.groupOrder + #Overlay.stateOrder + #Overlay.vehicleOrder + #Overlay.routeOrder
            + #Overlay.noteOrder + 1) + 18 + outpostH
    end
    local x, y = self:legendOrigin(boxW, boxH)
    local Ch, theme = ProjectALife.UI2Chrome, ProjectALife.UI2Theme.skin("misc")
    self:drawRect(x + 2, y + 3, boxW, boxH, 0.28, tone.black[1], tone.black[2], tone.black[3])
    Ch.cutBR(self, x, y, boxW, boxH, 8, theme.optPlate, 0.94)
    Ch.frameBR(self, x, y, boxW, boxH, 8, theme.line, 0.9)
    ProjectALife.UI2Kit.rect(self, x, y, math.min(boxW, 48), 2, theme.optKeyEdge, 0.95)
    self.controls = self.controls or {}
    self.controls.legend = { x, y, boxW, open and (pad + rowH) or boxH }
    local top = y + pad
    self:drawText(names.heading, x + pad, top, theme.optCyan.r, theme.optCyan.g, theme.optCyan.b, 1, font)
    self:drawText(open and "-" or "+", x + boxW - pad - 6, top, tone.accent[1], tone.accent[2], tone.accent[3], 1, font)
    if not open then return end
    top = top + rowH
    local glyphs = ProjectALife.SquadMapGlyphs
    local Marks = ProjectALife.SquadMapMarks
    for index = 1, #Overlay.groupOrder do
        local id = Overlay.groupOrder[index]
        local mid = top + math.floor(rowH / 2)
        Marks.draw(self, Marks.groupRoles[id] or "unknown", 12, x + sampleX, mid, Marks.groupColor(id), true, tone, 1)
        self:drawText(names[id], x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
        top = top + rowH
    end
    self:drawRect(x + pad, top + 2, boxW - pad * 2, 1, 0.8, tone.hair[1], tone.hair[2], tone.hair[3])
    top = top + 6
    self.form = glyphs.formOf("unknown")
    for index = 1, #Overlay.stateOrder do
        local id = Overlay.stateOrder[index]
        local height = rowH
        if id == "outpost" then height = outpostH end
        local mid = top + math.floor(height / 2)
        if id == "place" then
            self.form = "circle"
            self:drawMarker(id, Marks.colors.unknown, Overlay.markerRadius(id), x + sampleX, mid)
            self.form = nil
        elseif id == "outpost" then
            Marks.draw(self, "outpost", 14, x + sampleX, mid, Marks.colors.steel, true, tone, 1)
        else
            Marks.draw(self, "settler", 12, x + sampleX, mid, Marks.colors.friendly, id == "live", tone, 1)
        end
        self:drawText(names[id], x + textX, top + math.floor((height - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
        top = top + height
    end
    self.form = nil
    self:drawRect(x + pad, top + 2, boxW - pad * 2, 1, 0.8, tone.hair[1], tone.hair[2], tone.hair[3])
    top = top + 6
    local icons = ProjectALife.SquadMapIcons
    for index = 1, #Overlay.vehicleOrder do
        local id = Overlay.vehicleOrder[index]
        local mid = top + math.floor(rowH / 2)
        local size = icons.minPx + 2
        if id == "heli" then
            icons.draw(self, "heli", size, nil, x + sampleX, mid, tone.accent, tone, 1)
        elseif id == "car" then
            icons.draw(self, "car", size, nil, x + sampleX, mid, tone.amber, tone, 1)
        elseif id == "parked" then
            icons.draw(self, "car", size, nil, x + sampleX, mid, tone.dim, tone, 0.9)
        else
            icons.draw(self, "car", size, nil, x + sampleX, mid, tone.faint, tone, 0.7)
            icons.cross(self, x + sampleX, mid, 2, tone.red, tone.ink)
        end
        self:drawText(names[id], x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
        top = top + rowH
    end
    local routes = ProjectALife.SquadMapRoutes
    local hasLines = type(self.drawLine2) == "function"
    for index = 1, #Overlay.routeOrder do
        local id = Overlay.routeOrder[index]
        local mid = top + math.floor(rowH / 2)
        if hasLines then
            routes.line(self, x + sampleX - 9, mid, x + sampleX + 7, mid, 0.9, tone.accent, id == "planned", 3)
            routes.arrowhead(self, x + sampleX + 9, mid, x + sampleX + 2, mid, 0.9, tone.accent)
        end
        self:drawText(names[id], x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
        top = top + rowH
    end
    self:drawShape(x + sampleX, top + math.floor(rowH / 2), 5, 4, tone.red, 0.85)
    self:drawText(names.fighting, x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
    top = top + rowH
    self.form = "circle"
    self:drawShape(x + sampleX, top + math.floor(rowH / 2), 6, 5, tone.text, 0.7)
    self.form = nil
    self:drawText(names.pinged, x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
    top = top + rowH
    for index = 2, 3 do
        local id = Overlay.noteOrder[index]
        glyphs.sprite(self, "disk", x + sampleX - 3, top + math.floor((rowH - 7) / 2), tone.text, tone.ink, index == 2 and 1 or 0.4)
        self:drawText(names[id], x + textX, top + math.floor((rowH - lineH) / 2), tone.text[1], tone.text[2], tone.text[3], 1, font)
        top = top + rowH
    end
end

function Overlay:drawRouteButton(mx, my)
    local tone = Overlay.tone
    local names = Overlay.legendNames()
    local w, h = 28, 22
    local x, y = self.width - w - 12, 40
    local on = Overlay.routesOn()
    Overlay.plate(self, x, y, w, h, on, mx >= x and mx <= x + w and my >= y and my <= y + h)
    local main = on and tone.accent or tone.faint
    ProjectALife.SquadMapGlyphs.sprite(self, "route", x + 10, y + 8, main, tone.ink, 1)
    if not on then self:drawRect(x + 5, y + 10, w - 10, 1, 0.9, tone.red[1], tone.red[2], tone.red[3]) end
    self.controls = self.controls or {}
    self.controls.routes = { x, y, w, h }
    if mx >= x and mx <= x + w and my >= y and my <= y + h then
        local text = on and names.routesOn or names.routesOff
        local textW = textWidth(UIFont.Small, text)
        local lineH = lineHeight(UIFont.Small)
        local bx = math.max(0, x + w - textW - 10)
        ProjectALife.UI2Chrome.cutBR(self, bx, y + h + 4, textW + 10, lineH + 2, 4, ProjectALife.UI2Theme.skin("misc").optPlate, 0.96)
        self:drawText(text, bx + 5, y + h + 5, tone.text[1], tone.text[2], tone.text[3], 1, UIFont.Small)
    end
end

function Overlay.headerRects(self)
    local names = Overlay.legendNames()
    local View = ProjectALife.SquadMapView
    local font = UIFont.Small
    local h, y, gap = 22, 40, 5
    local rects = {}
    local right = self.width - 28 - 12 - gap
    local mode = View.labelMode()
    local text = mode == "all" and names.labelsAll or (mode == "none" and names.labelsNone or names.labelsSmart)
    local w = Overlay.labelWidth(text) + 16
    rects.labels = { right - w, y, w, h, text }
    right = right - w - gap
    for index = #View.chips, 1, -1 do
        local id = View.chips[index]
        local label = names[id]
        w = Overlay.labelWidth(label) + 34
        rects["chip_" .. id] = { right - w, y, w, h, label, id }
        right = right - w - gap
    end
    rects.search = { math.max(12, right - 140), y, 140, h }
    return rects
end

function Overlay:drawHeader(mx, my)
    local tone = Overlay.tone
    local View = ProjectALife.SquadMapView
    local Ch = ProjectALife.UI2Chrome
    local rects = Overlay.headerRects(self)
    self.controls = self.controls or {}
    local labels = rects.labels
    Overlay.plate(self, labels[1], labels[2], labels[3], labels[4], View.labelMode() ~= "none", Overlay.within(labels, mx, my))
    self:drawText(labels[5], labels[1] + 8, labels[2] + 3, tone.text[1], tone.text[2], tone.text[3], 1, Overlay.labelFont())
    self.controls.labels = { labels[1], labels[2], labels[3], labels[4] }
    local Marks = ProjectALife.SquadMapMarks
    local colors = Marks.colors
    local chipRole = { Friendly = "settler", Neutral = "unknown", Hostile = "raider", Outposts = "outpost" }
    local chipColor = { Friendly = colors.friendly, Neutral = colors.neutral, Hostile = colors.hostile, Outposts = colors.steel }
    for index = 1, #View.chips do
        local id = View.chips[index]
        local rect = rects["chip_" .. id]
        local on = View.chipOn(id)
        Overlay.plate(self, rect[1], rect[2], rect[3], rect[4], on, Overlay.within(rect, mx, my))
        local gx, gy = rect[1] + 14, rect[2] + math.floor(rect[4] / 2)
        if id == "Vehicles" then
            ProjectALife.SquadMapIcons.draw(self, "car", 12, nil, gx, gy, tone.dim, tone, on and 1 or 0.4)
        else
            Marks.draw(self, chipRole[id], 12, gx, gy, chipColor[id], on, tone, on and 1 or 0.4)
        end
        local ink = on and tone.text or tone.faint
        self:drawText(rect[5], rect[1] + 26, rect[2] + 3, ink[1], ink[2], ink[3], 1, Overlay.labelFont())
        self.controls["chip_" .. id] = { rect[1], rect[2], rect[3], rect[4] }
    end
    Overlay.placeSearch(self, rects.search)
end

function Overlay.makeSearch(self, rect)
    self.searchTried = true
    if type(ISTextEntryBox) ~= "table" or type(ISTextEntryBox.new) ~= "function" then return nil end
    local View = ProjectALife.SquadMapView
    rect = rect or { 12, 40, 140, 22 }
    pcall(function()
        local made = ISTextEntryBox:new(View.searchText(), rect[1], rect[2], rect[3], rect[4])
        made:initialise()
        made:instantiate()
        local c = ProjectALife.UI2Theme.skin("misc")
        made.backgroundColor = { r = c.black.r, g = c.black.g, b = c.black.b, a = 0.7 }
        made.borderColor = { r = c.optKeyEdge.r, g = c.optKeyEdge.g, b = c.optKeyEdge.b, a = 0.6 }
        if type(made.setPlaceholderText) == "function" then made:setPlaceholderText(Overlay.legendNames().search) end
        self:addChild(made)
        self.searchBox = made
    end)
    return self.searchBox
end

function Overlay.placeSearch(self, rect)
    local View = ProjectALife.SquadMapView
    local tone = Overlay.tone
    self.controls.search = { rect[1], rect[2], rect[3], rect[4] }
    if self.searchBox == nil and not self.searchTried then Overlay.makeSearch(self, rect) end
    local box = self.searchBox
    if box ~= nil then
        if self.searchX ~= rect[1] or self.searchW ~= rect[3] then
            self.searchX, self.searchW = rect[1], rect[3]
            pcall(function() box:setX(rect[1]) box:setY(rect[2]) box:setWidth(rect[3]) end)
        end
        return
    end
    ProjectALife.UI2Chrome.input(self, rect[1], rect[2], rect[3], rect[4], false, 1)
    local text = View.searchText()
    local shown = text ~= "" and text or Overlay.legendNames().search
    local ink = text ~= "" and tone.text or tone.faint
    self:drawText(shown, rect[1] + 6, rect[2] + 3, ink[1], ink[2], ink[3], 1, Overlay.labelFont())
end

function Overlay.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Overlay.pollSearch(self)
    local box = self.searchBox
    if box == nil then return end
    local View = ProjectALife.SquadMapView
    local ok, text = pcall(box.getText, box)
    if not ok or type(text) ~= "string" then return end
    local clean = string.sub((string.gsub(text, "[^%w ]", "")), 1, 24)
    if clean ~= text and Overlay.coreOn("core_map_search_poll") then
        if type(box.setText) == "function" then pcall(box.setText, box, clean) end
        text = clean
    end
    if text ~= View.searchText() then
        View.setSearch(text)
        self.layoutSig = nil
    end
end

function Overlay.centreOnMatch(self, api, squads, needle)
    local View = ProjectALife.SquadMapView
    if View.centredOn == needle then return end
    View.centredOn = needle
    if needle == "" then return end
    for _, squad in ipairs(squads) do
        if View.matches(squad, needle) then
            pcall(api.centerOn, api, squad.x, squad.y)
            return
        end
    end
end

function Overlay.hoverCluster(clusters, mx, my)
    local best, bestDistance = nil, math.huge
    for index = 1, #clusters do
        local cluster = clusters[index]
        local reach = Overlay.clusterRadius(cluster) + 3
        local dx, dy = mx - cluster.cx, my - cluster.cy
        local d = dx * dx + dy * dy
        if d <= reach * reach and d < bestDistance then best, bestDistance = cluster, d end
    end
    return best
end

function Overlay:drawClusterTip(cluster, mx, my)
    local tone = Overlay.tone
    local Ch, theme = ProjectALife.UI2Chrome, ProjectALife.UI2Theme.skin("misc")
    local Kit = ProjectALife.UI2Kit
    local font = UIFont.Small
    local lineH = lineHeight(font)
    local count = #cluster
    local shown = math.min(count, 8)
    local title = tostring(count) .. " " .. ProjectALife.SquadMapTooltip.lex().words.squads
    local width = Overlay.labelWidth(title) + 16
    for i = 1, shown do
        local entry = cluster[i]
        local name = Overlay.labelName(entry.squad)
        width = math.max(width, Overlay.labelWidth(name) + 34)
    end
    local pad, gap = 8, 3
    local boxW = width + pad
    local boxH = lineH + 10 + shown * (lineH + gap) + (count > shown and (lineH + gap) or 0) + pad - 2
    local x, y = mx + 16, my + 12
    if x + boxW > self.width then x = math.max(0, mx - boxW - 8) end
    if y + boxH > self.height then y = math.max(0, my - boxH - 8) end
    self:drawRect(x + 2, y + 3, boxW, boxH, 0.3, tone.black[1], tone.black[2], tone.black[3])
    Ch.cutBR(self, x, y, boxW, boxH, 8, theme.optPlate, 0.96)
    Ch.frameBR(self, x, y, boxW, boxH, 8, theme.line, 0.9)
    local color = Overlay.clusterColor(cluster)
    self:drawRect(x, y, boxW - 8, 2, 1, color[1], color[2], color[3])
    self:drawText(title, x + pad, y + 5, theme.optCyan.r, theme.optCyan.g, theme.optCyan.b, 1, font)
    local rowY = y + lineH + 10
    for i = 1, shown do
        local entry = cluster[i]
        local c = entry.color
        self:drawRect(x + pad, rowY + 3, 3, lineH - 6, 1, c[1], c[2], c[3])
        local count = Overlay.labelCount(entry.squad)
        local text = Overlay.labelName(entry.squad)
        if count ~= nil then text = text .. "  x" .. tostring(count) end
        self:drawText(text, x + pad + 10, rowY, tone.text[1], tone.text[2], tone.text[3], 1, font)
        rowY = rowY + lineH + gap
    end
    if count > shown then
        self:drawText("+" .. tostring(count - shown) .. " " .. ProjectALife.SquadMapTooltip.lex().words.moreSquads, x + pad + 10, rowY, tone.faint[1], tone.faint[2], tone.faint[3], 1, font)
    end
end

Overlay.rebuildGapMs = 0
Overlay.metrics = { rebuilds = 0 }

function Overlay.rebuild(self, squads, filter, filtering, xf, View)
    Overlay.metrics.rebuilds = Overlay.metrics.rebuilds + 1
    local pool, all = self.entryPool, self.entryAll
    if pool == nil then
        pool, all = {}, {}
        self.entryPool, self.entryAll = pool, all
    end
    local rows = squads
    if filtering then rows = {} end
    local abandon = self.abandonRows
    if abandon == nil then
        abandon = {}
        self.abandonRows = abandon
    end
    for i = #abandon, 1, -1 do abandon[i] = nil end
    local used = 0
    local firstMatch
    local needle = filter.needle
    for index, squad in ipairs(squads) do
        if not filtering or View.visible(squad, filter) then
            if filtering then rows[#rows + 1] = squad end
            local slot = pool[used + 1]
            if slot == nil then
                slot = {}
                pool[used + 1] = slot
            end
            local ok, entry = pcall(Overlay.build, self, squad, index, slot, xf)
            if not ok then
                Overlay.skipped = (Overlay.skipped or 0) + 1
            else
                used = used + 1
                all[used] = entry
                entry.priority = Overlay.priority(entry)
                View.observe(entry.key, squad.veh, self.nowMs)
                entry.hit = needle ~= "" and View.matches(squad, needle) or nil
                if firstMatch == nil and entry.hit then firstMatch = entry.key end
                if squad.veh == "abandoned" and tonumber(squad.vx) ~= nil and tonumber(squad.vy) ~= nil then abandon[#abandon + 1] = squad end
            end
        end
    end
    for index = #all, used + 1, -1 do all[index] = nil end
    self.firstMatchKey = firstMatch
    self.rows = rows
    for index = 1, used do
        local entry = all[index]
        entry.pinned = (entry.key ~= nil and (entry.key == self.selectedKey or entry.key == firstMatch) or entry.squad.fight == true) or nil
    end
    local markSize = ProjectALife.SquadMapMarks.sizeFor(self.scale, 1)
    local clusters = ProjectALife.SquadMapLayout.clusters(all, markSize + 4)
    for index = 1, #clusters do
        local cluster = clusters[index]
        local wx, wy = 0, 0
        for member = 1, #cluster do
            wx, wy = wx + cluster[member].squad.x, wy + cluster[member].squad.y
        end
        cluster.wx, cluster.wy = wx / #cluster, wy / #cluster
    end
    self.clusters = clusters
    return all
end

function Overlay:render()
    local squads = type(self.provider) == "function" and self.provider() or nil
    Overlay.refreshTones()
    if type(squads) ~= "table" or #squads == 0 then
        self.hovered, self.hoveredKey, self.hoveredCluster, self.controls = nil, nil, nil, nil
        self.cacheSquads = nil
        self:drawCaption()
        return
    end
    local api
    local apiOk, found = pcall(Overlay.mapApiOf, self)
    if apiOk then api = found end
    if api == nil then return end
    self:setWidth(self.worldMap.width)
    self:setHeight(self.worldMap.height)
    self.nowMs = Overlay.clockMs()

    local mx, my = -100000, -100000
    local mouseOk, px, py = pcall(Overlay.mouseOf, self)
    if mouseOk then mx, my = px, py end
    local over = Overlay.controlAt(self, mx, my) ~= nil
    if over ~= self.consuming then
        self.consuming = over
        pcall(Overlay.consumeMouse, self, over)
    end
    self.controls = {}
    local lineH = lineHeight(Overlay.labelFont())

    local View = ProjectALife.SquadMapView
    Overlay.pollSearch(self)
    local filter = View.filterState()
    local filtering = not (filter.all and filter.needle == "")
    self.showVehicles = filter.show.Vehicles
    local xf = Overlay.transform(self, api)
    self.scale = xf.ax
    if filter.needle ~= "" then pcall(Overlay.centreOnMatch, self, api, squads, filter.needle) end

    local scaleKey = math.floor(math.log(math.max(xf.ax, 0.001)) * 6)
    if self.cacheSquads ~= squads or self.cacheCount ~= #squads or self.cacheStamp ~= View.filterStamp or self.cacheBits ~= filter.bits
            or self.cacheNeedle ~= filter.needle or self.cacheVeh ~= self.showVehicles or self.cacheScale ~= scaleKey
            or self.cacheSelected ~= self.selectedKey then
        self.cacheSquads, self.cacheCount, self.cacheStamp, self.cacheBits = squads, #squads, View.filterStamp, filter.bits
        self.cacheNeedle, self.cacheVeh, self.cacheScale, self.cacheSelected = filter.needle, self.showVehicles, scaleKey, self.selectedKey
        Overlay.rebuild(self, squads, filter, filtering, xf, View)
        self.layoutSig, self.layoutDirty = nil, true
    end

    local all, visible = self.entryAll, self.entryList
    if visible == nil then
        visible = {}
        self.entryList = visible
    end
    local width, height = self.width, self.height
    local count = 0
    local ax, bx, cx0, ay, by, cy0 = xf.ax, xf.bx, xf.cx, xf.ay, xf.by, xf.cy
    for index = 1, #all do
        local entry = all[index]
        local squad = entry.squad
        local fx = ax * squad.x + bx * squad.y + cx0
        local fy = ay * squad.x + by * squad.y + cy0
        if fx >= -40 and fy >= -40 and fx <= width + 40 and fy <= height + 40 then
            entry.sx, entry.sy = math.floor(fx + 0.5), math.floor(fy + 0.5)
            if entry.vehicle ~= nil then Overlay.place(entry, xf) end
            count = count + 1
            visible[count] = entry
        end
    end
    for index = #visible, count + 1, -1 do visible[index] = nil end
    local Marks = ProjectALife.SquadMapMarks
    Marks.lite = count > Marks.liteAbove

    local allClusters, clusters = self.clusters, self.visClusters
    if clusters == nil then
        clusters = {}
        self.visClusters = clusters
    end
    local clusterCount = 0
    for index = 1, #allClusters do
        local cluster = allClusters[index]
        cluster.cx = xf.ax * cluster.wx + xf.bx * cluster.wy + xf.cx
        cluster.cy = xf.ay * cluster.wx + xf.by * cluster.wy + xf.cy
        if cluster.cx >= -30 and cluster.cy >= -30 and cluster.cx <= width + 30 and cluster.cy <= height + 30 then
            clusterCount = clusterCount + 1
            clusters[clusterCount] = cluster
        end
    end
    for index = #clusters, clusterCount + 1, -1 do clusters[index] = nil end

    local hovered, hoveredEntry, hoveredDistance = nil, nil, math.huge
    local hoveredCluster
    if not over then
        hoveredCluster = Overlay.hoverCluster(clusters, mx, my)
        if hoveredCluster == nil then
            for index = 1, count do
                local entry = visible[index]
                if entry.cluster == nil then
                    local hit = Overlay.hitDistance(mx - entry.sx, my - entry.sy, Overlay.hitRadius(entry.extent))
                    if hit ~= nil and hit < hoveredDistance then
                        hovered, hoveredEntry, hoveredDistance = entry.squad, entry, hit
                    end
                end
            end
        end
    end
    self.hovered = hovered
    self.hoveredCluster = hoveredCluster
    self.hoveredKey = hoveredEntry ~= nil and hoveredEntry.key or nil

    local choose = self.chooseView
    if choose == nil then
        choose = {}
        self.chooseView = choose
    end
    choose.scale, choose.cx, choose.cy, choose.mx, choose.my = self.scale, width / 2, height / 2, mx, my
    choose.hoveredKey, choose.selectedKey, choose.needle = self.hoveredKey, self.selectedKey, filter.needle
    View.choose(visible, choose)

    if ProjectALife.SquadMapRoutes.enabled() then
        local routeView = self.routeView
        if routeView == nil then
            routeView = { colorOf = Overlay.rowColor }
            self.routeView = routeView
        end
        routeView.width, routeView.height, routeView.mx, routeView.my = width, height, mx, my
        routeView.hoverKey, routeView.selectedKey = self.hoveredKey, self.selectedKey
        pcall(ProjectALife.SquadMapRoutes.frame, self, api, self.rows, routeView)
    end
    Overlay.collectAbandoned(self, xf)
    local laid = pcall(Overlay.layoutLabels, self, visible, self.scale, lineH, clusters)
    Overlay.drawAbandoned(self)
    for index = 1, #clusters do pcall(Overlay.drawBadge, self, clusters[index], lineH) end
    for index = 1, count do
        local entry = visible[index]
        if entry.cluster == nil then
            local ok = pcall(Overlay.drawEntry, self, entry)
            if not ok then Overlay.skipped = (Overlay.skipped or 0) + 1 end
        end
    end
    if laid then
        pcall(Overlay.drawLabels, self, visible, clusters, lineH)
    end
    pcall(self.drawLegend, self)
    pcall(self.drawRouteButton, self, mx, my)
    pcall(self.drawHeader, self, mx, my)
    if hovered ~= nil then
        pcall(self.drawTooltip, self, hovered, mx, my)
    elseif hoveredCluster ~= nil then
        pcall(self.drawClusterTip, self, hoveredCluster, mx, my)
    end
    self:drawCaption()
end

return Overlay
