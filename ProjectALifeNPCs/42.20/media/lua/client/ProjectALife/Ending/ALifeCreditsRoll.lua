require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeCreditsData"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

if ProjectALife.CreditsRoll ~= nil then return ProjectALife.CreditsRoll end

local Roll = {
    settings = {
        speeds = { normal = 40, slow = 26, fast = 64 },
        holdFactor = 5,
        tapMs = 250,
        introFadeMs = 1200,
        introHoldMs = 2600,
        outroHoldMs = 4500,
        closeMs = 900,
        skipCloseMs = 450,
        maxStepMs = 100,
        edgeShare = 0.16,
        introGapShare = 0.6,
        outroGapShare = 0.6,
        backgroundAlpha = 0.97,
        preview = true,
        noteGapShare = 0.32,
        dividerGapShare = 0.2,
        columns = { from = 20, threeFrom = 900, width = 280 },
        tiers = {
            platinum = { from = "text", to = "accent", t = 0.3 },
            diamond = { from = "accent", to = "text", t = 0.2 },
            gold = { from = "important", to = "text", t = 0.1 },
            silver = { from = "dim", to = "text", t = 0.45 },
        },
        space = { name = 8, role = 10, headingTop = 20, headingBottom = 12, gap = 30, kicker = 8, sideMargin = 48, hintBottom = 18 },
        tight = { name = 2, role = 6, headingTop = 10, headingBottom = 4, tierBottom = 0, gap = 18, kicker = 8, sideMargin = 48, hintBottom = 18,
            notePx = 40, dividerPx = 48 },
    },
    state = nil,
    panel = nil,
    metrics = { opened = 0, finished = 0, skipped = 0, held = 0, closed = 0 },
}
ProjectALife.CreditsRoll = Roll

Roll.speedRow = { key = "creditsSpeed", label = "Credits speed", values = { "normal", "slow", "fast" },
    names = { normal = "Normal", slow = "Slow", fast = "Fast" }, tip = "How fast the credits roll after the ending" }
if ProjectALife.UI2Prefs ~= nil and type(ProjectALife.UI2Prefs.addRow) == "function" then ProjectALife.UI2Prefs.addRow(Roll.speedRow) end

function Roll.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ending_credits") == true
end

function Roll.tightOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("credits_layout") == true
end

function Roll.spacing()
    if Roll.tightOn() then return Roll.settings.tight end
    return Roll.settings.space
end

function Roll.lead(kind, h)
    local cfg = Roll.settings
    if Roll.tightOn() then
        if kind == "note" then return Roll.px(cfg.tight.notePx) end
        return Roll.px(cfg.tight.dividerPx)
    end
    if kind == "note" then return math.floor(h * cfg.noteGapShare) end
    return math.floor(h * cfg.dividerGapShare)
end

function Roll.backAlpha()
    if Roll.tightOn() then return 1 end
    return Roll.settings.backgroundAlpha
end

function Roll.wanted(show)
    if not Roll.on() or ProjectALife.CreditsData == nil then return false end
    if type(show) == "table" and show.preview == true and Roll.settings.preview ~= true then return false end
    return true
end

function Roll.px(value)
    local chrome = ProjectALife.UI2Chrome
    if chrome ~= nil and type(chrome.px) == "function" then return chrome.px(value) end
    return value
end

function Roll.speed()
    local prefs = ProjectALife.UI2Prefs
    local pick = prefs ~= nil and type(prefs.get) == "function" and prefs.get("creditsSpeed") or "normal"
    local base = Roll.settings.speeds[pick] or Roll.settings.speeds.normal
    return Roll.px(base)
end

function Roll.fonts()
    return { kicker = UIFont.Small, title = UIFont.Cred1 or UIFont.Large, tier = UIFont.Large, heading = UIFont.Medium,
        role = UIFont.Small, name = UIFont.Medium, note = UIFont.Large, closing = UIFont.Large, hint = UIFont.Small }
end

function Roll.item(layout, kind, text, font, y, color)
    local kit = ProjectALife.UI2Kit
    local wrapped = kit.wrap(font, text, layout.textW)
    if #wrapped == 0 then wrapped = { text } end
    local lineH = kit.fontH(font)
    local item = { kind = kind, text = text, texts = { text }, lines = wrapped, font = font, y = y, h = lineH * #wrapped, lineH = lineH, color = color }
    layout.items[#layout.items + 1] = item
    return item
end

function Roll.runOfNames(rows, from)
    local count = 0
    while rows[from + count] ~= nil and rows[from + count].name ~= nil do count = count + 1 end
    return count
end

function Roll.grid(layout, rows, from, count, y, font)
    local kit, px, cfg = ProjectALife.UI2Kit, Roll.px, Roll.settings
    local cols = 2
    if layout.w >= px(cfg.columns.threeFrom) then cols = 3 end
    local colW = math.min(px(cfg.columns.width), math.floor(layout.textW / cols))
    local left = -math.floor(colW * cols / 2)
    local lineH = kit.fontH(font)
    local index, last = from, from + count - 1
    while index <= last do
        local cells, tall = {}, 1
        while #cells < cols and index <= last do
            local name = rows[index].name
            local lines = kit.wrap(font, name, colW - px(12))
            if #lines == 0 then lines = { name } end
            if #lines > tall then tall = #lines end
            cells[#cells + 1] = { text = name, lines = lines, dx = left + math.floor(colW * (#cells + 0.5)) }
            index = index + 1
        end
        local shift = math.floor((cols - #cells) * colW / 2)
        local item = { kind = "grid", cells = cells, texts = {}, font = font, y = y, h = lineH * tall, lineH = lineH, color = "text" }
        for _, cell in ipairs(cells) do
            cell.dx = cell.dx + shift
            item.texts[#item.texts + 1] = cell.text
        end
        layout.items[#layout.items + 1] = item
        y = y + item.h + px(Roll.spacing().name)
    end
    return y
end

function Roll.role(layout, text, fonts, y)
    local kit = ProjectALife.UI2Kit
    local item = Roll.item(layout, "role", text, fonts.name, y, "text")
    local cut = string.find(text, ": ", 1, true)
    item.label, item.name = "", text
    if cut ~= nil then item.label, item.name = string.sub(text, 1, cut - 1), string.sub(text, cut + 2) end
    item.labelFont, item.labelH = fonts.role, kit.fontH(fonts.role)
    item.h = item.labelH + Roll.px(2) + kit.fontH(fonts.name)
    return item
end

function Roll.pair(layout, text, fonts, y)
    local item = Roll.item(layout, "pair", text, fonts.name, y, "text")
    local cut = string.find(text, " - ", 1, true)
    item.left, item.right = "", text
    if cut ~= nil then item.left, item.right = string.sub(text, 1, cut - 1), string.sub(text, cut + 3) end
    item.h = item.lineH
    return item
end

function Roll.layout(w, h)
    local cached = Roll.cache
    local scale = Roll.px(100)
    local tight = Roll.tightOn()
    if cached ~= nil and cached.w == w and cached.h == h and cached.scale == scale and cached.tight == tight then return cached end
    local kit, px, s = ProjectALife.UI2Kit, Roll.px, Roll.spacing()
    local rows = ProjectALife.CreditsData.rows
    local fonts = Roll.fonts()
    local layout = { w = w, h = h, scale = scale, tight = tight, items = {}, textW = math.max(px(120), w - px(s.sideMargin) * 2) }
    local kickerText, titleText = "", ""
    for index = 1, math.min(2, #rows) do
        if rows[index].kicker ~= nil then kickerText = rows[index].kicker end
        if rows[index].title ~= nil then titleText = rows[index].title end
    end
    local blockH = kit.fontH(fonts.kicker) + px(s.kicker) + kit.fontH(fonts.title)
    local y = math.floor((h - blockH) / 2)
    Roll.item(layout, "kicker", kickerText, fonts.kicker, y, "accent")
    Roll.item(layout, "title", titleText, fonts.title, y + kit.fontH(fonts.kicker) + px(s.kicker), "text")
    y = y + math.max(px(80), math.floor(h * Roll.settings.introGapShare))
    local cfg, index = Roll.settings, 1
    while index <= #rows do
        local row, step = rows[index], 1
        if row.gap then
            y = y + px(s.gap)
        elseif row.note ~= nil then
            y = y + Roll.lead("note", h)
            local item = Roll.item(layout, "note", row.note, fonts.note, y, "text")
            y = y + item.h + Roll.lead("note", h)
        elseif row.divider ~= nil then
            y = y + Roll.lead("divider", h)
            local item = Roll.item(layout, "divider", row.divider, fonts.title, y, "text")
            y = y + item.h + px(s.headingBottom) * 2
        elseif row.heading ~= nil and row.tier ~= nil then
            y = y + px(s.headingTop)
            local item = Roll.item(layout, "tier", row.heading, fonts.tier, y, "accent")
            item.tier = row.tier
            y = y + item.h + px(s.headingBottom) + px(s.tierBottom or 6)
        elseif row.heading ~= nil then
            y = y + px(s.headingTop)
            local item = Roll.item(layout, "heading", row.heading, fonts.heading, y, "accent")
            y = y + item.h + px(s.headingBottom)
            local count = Roll.runOfNames(rows, index + 1)
            if count >= cfg.columns.from then
                y = Roll.grid(layout, rows, index + 1, count, y, fonts.name)
                step = step + count
            end
        elseif row.role ~= nil then
            local item = Roll.role(layout, row.role, fonts, y)
            y = y + item.h + px(s.role)
        elseif row.pair ~= nil then
            local item = Roll.pair(layout, row.pair, fonts, y)
            y = y + item.h + px(s.name)
        elseif row.name ~= nil then
            local item = Roll.item(layout, "name", row.name, fonts.name, y, "text")
            y = y + item.h + px(s.name)
        end
        index = index + step
    end
    y = y + math.max(px(80), math.floor(h * cfg.outroGapShare))
    local final = Roll.item(layout, "final", ProjectALife.CreditsData.closing or titleText, fonts.closing, y, "text")
    layout.maxOffset = math.max(0, math.floor(final.y + final.h / 2 - h / 2))
    Roll.cache = layout
    return layout
end

function Roll.newState(now, opts)
    opts = type(opts) == "table" and opts or {}
    return { phase = "intro", clock = 0, lastMs = now, offset = 0, downAt = nil, held = false,
        closeAt = nil, closeMs = Roll.settings.closeMs, source = opts.source or "menu", onDone = opts.onDone }
end

function Roll.press(state, now)
    if state == nil or state.phase == "done" or state.downAt ~= nil then return false end
    state.downAt, state.held = now, false
    return true
end

function Roll.release(state, now)
    if state == nil or state.downAt == nil then return false end
    local tapped = not state.held and (now - state.downAt) < Roll.settings.tapMs
    state.downAt, state.held = nil, false
    if tapped then return Roll.skip(state, now) end
    return false
end

function Roll.skip(state, now)
    if state == nil or state.phase == "closing" or state.phase == "done" then return false end
    state.phase, state.closeAt, state.closeMs = "closing", now, Roll.settings.skipCloseMs
    state.downAt, state.held = nil, false
    Roll.metrics.skipped = Roll.metrics.skipped + 1
    return true
end

function Roll.step(state, now, maxOffset, speed)
    if state == nil or state.phase == "done" then return state end
    local cfg = Roll.settings
    local dt = math.max(0, math.min(cfg.maxStepMs, now - (state.lastMs or now)))
    state.lastMs = now
    if state.downAt ~= nil and not state.held and now - state.downAt >= cfg.tapMs then
        state.held = true
        Roll.metrics.held = Roll.metrics.held + 1
    end
    if state.phase == "closing" then
        if now - state.closeAt >= state.closeMs then state.phase = "done" end
        return state
    end
    local virtual = dt
    if state.held then virtual = dt * cfg.holdFactor end
    state.clock = state.clock + virtual
    if state.phase == "intro" then
        if state.clock >= cfg.introFadeMs + cfg.introHoldMs then state.phase, state.clock = "roll", 0 end
    elseif state.phase == "roll" then
        state.offset = math.min(maxOffset, state.offset + speed * virtual / 1000)
        if state.offset >= maxOffset then state.phase, state.clock = "outro", 0 end
    elseif state.phase == "outro" then
        if state.clock >= cfg.outroHoldMs then
            state.phase, state.closeAt, state.closeMs = "closing", now, cfg.closeMs
            Roll.metrics.finished = Roll.metrics.finished + 1
        end
    end
    return state
end

function Roll.alpha(state, now)
    if state == nil or state.phase == "done" then return 0 end
    if state.phase == "intro" then return math.min(1, state.clock / math.max(1, Roll.settings.introFadeMs)) end
    if state.phase == "closing" then return math.max(0, 1 - (now - state.closeAt) / math.max(1, state.closeMs)) end
    return 1
end

function Roll.edge(y, itemH, h)
    local edge = math.max(1, h * Roll.settings.edgeShare)
    local top = y / edge
    local bottom = (h - y - itemH) / edge
    return math.max(0, math.min(1, top, bottom))
end

Roll.translated = { heading = true, tier = true, divider = true, kicker = true, note = true, final = true }

function Roll.label(item)
    local Text = ProjectALife.Text
    if Roll.translated[item.kind] == true then return Text.ui(item.text) end
    return item.text
end

function Roll.tierColor(tier, K)
    local spec = Roll.settings.tiers[tier]
    if spec == nil then return K.accent end
    local a, b = K[spec.from] or K.text, K[spec.to] or K.text
    local T = ProjectALife.UI2Theme
    if T == nil or type(T.mix) ~= "function" then return a end
    return T.mix(a, b, spec.t)
end

function Roll.capsCentre(el, text, cx, y, c, a, font, shade)
    local ch = ProjectALife.UI2Chrome
    local track = ch.track(1)
    local w = ch.capsWidth(font, text, track)
    ch.caps(el, text, cx - math.floor(w / 2), y, c, a, font, track, shade)
    return w
end

function Roll.drawLines(el, item, label, cx, sy, c, a, width)
    local kit = ProjectALife.UI2Kit
    local lines = item.lines
    if label ~= item.text then lines = kit.wrap(item.font, label, width) end
    for index, line in ipairs(lines) do kit.shadowCentre(el, line, cx, sy + (index - 1) * item.lineH, c, a, item.font) end
end

function Roll.drawItem(el, item, cx, sy, K, a, layout)
    local kit, px, kind = ProjectALife.UI2Kit, Roll.px, item.kind
    if kind == "grid" then
        for _, cell in ipairs(item.cells) do
            for index, line in ipairs(cell.lines) do kit.shadowCentre(el, line, cx + cell.dx, sy + (index - 1) * item.lineH, K.text, a, item.font) end
        end
    elseif kind == "role" then
        if item.label ~= "" then Roll.capsCentre(el, item.label, cx, sy, K.dim, a, item.labelFont) end
        kit.shadowCentre(el, item.name, cx, sy + item.labelH + px(2), K.text, a, item.font)
    elseif kind == "pair" then
        local gap = px(14)
        kit.shadow(el, item.left, cx - gap - kit.measure(item.font, item.left), sy, K.dim, a, item.font)
        kit.diamond(el, cx, sy + math.floor(item.lineH / 2), px(2), K.accent, a * 0.8)
        kit.shadow(el, item.right, cx + gap, sy, K.text, a, item.font)
    elseif kind == "heading" then
        Roll.capsCentre(el, Roll.label(item), cx, sy, K.accent, a, item.font, 0.6)
        kit.rect(el, cx - px(20), sy + item.h + px(5), px(40), 1, K.accent, a * 0.6)
    elseif kind == "tier" then
        local color = Roll.tierColor(item.tier, K)
        local label = Roll.label(item)
        local half = math.floor(kit.measure(item.font, label) / 2)
        local mid = sy + math.floor(item.lineH / 2)
        kit.shadowCentre(el, label, cx, sy, color, a, item.font)
        kit.diamond(el, cx - half - px(18), mid, px(4), color, a)
        kit.diamond(el, cx + half + px(18), mid, px(4), color, a)
        kit.rect(el, cx - px(70), sy + item.h + px(6), px(140), 1, color, a * 0.5)
    elseif kind == "divider" then
        local label = Roll.label(item)
        local half = math.floor(kit.measure(item.font, label) / 2)
        local mid = sy + math.floor(item.lineH / 2)
        kit.shadowCentre(el, label, cx, sy, K.text, a, item.font)
        kit.rect(el, cx - half - px(110), mid, px(80), 1, K.accent, a * 0.7)
        kit.rect(el, cx + half + px(30), mid, px(80), 1, K.accent, a * 0.7)
        kit.diamond(el, cx - half - px(22), mid, px(4), K.accent, a)
        kit.diamond(el, cx + half + px(22), mid, px(4), K.accent, a)
    elseif kind == "note" or kind == "final" then
        Roll.drawLines(el, item, Roll.label(item), cx, sy, K.text, a, layout.textW)
        kit.diamond(el, cx, sy - px(18), px(4), K.accent, a)
        kit.diamond(el, cx, sy + item.h + px(18), px(4), K.accent, a)
    elseif kind == "kicker" then
        Roll.capsCentre(el, Roll.label(item), cx, sy, K.accent, a, item.font)
    else
        Roll.drawLines(el, item, Roll.label(item), cx, sy, K[item.color] or K.text, a, layout.textW)
    end
end

function Roll.paint(el, w, h, state, now)
    local kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("ending")
    local layout = Roll.layout(w, h)
    local a = Roll.alpha(state, now)
    local back = 1
    if state.phase == "closing" then back = a end
    kit.rect(el, 0, 0, w, h, K.black, Roll.backAlpha() * back)
    if a <= 0 then return end
    local cx, offset = math.floor(w / 2), state.offset
    for _, item in ipairs(layout.items) do
        local sy = item.y - offset
        if sy + item.h >= 0 and sy <= h then
            local ia = a
            if item.kind ~= "kicker" and item.kind ~= "title" then ia = a * Roll.edge(sy, item.h, h) end
            if item.kind == "title" or item.kind == "kicker" then ia = a * math.max(0, math.min(1, 1 - (offset - layout.h * 0.25) / math.max(1, layout.h * 0.25))) end
            if ia > 0.01 then Roll.drawItem(el, item, cx, sy, K, ia, layout) end
        end
    end
    if state.phase ~= "closing" then
        local hint = ProjectALife.Text.ui("Left click / Space to skip")
        local hy = h - kit.fontH(UIFont.Small) - Roll.px(Roll.settings.space.hintBottom)
        kit.shadowCentre(el, hint, cx, hy, K.faint, a * (state.held and 0.35 or 0.7), UIFont.Small)
    end
end

function Roll.render(self)
    local state = Roll.state
    if state == nil then return Roll.close() end
    local core = getCore()
    local w, h = core:getScreenWidth(), core:getScreenHeight()
    if self.width ~= w or self.height ~= h then self:setWidth(w); self:setHeight(h) end
    local now = ProjectALife.UI2Kit.now()
    local layout = Roll.layout(w, h)
    Roll.step(state, now, layout.maxOffset, Roll.speed())
    if state.phase == "done" then return Roll.close() end
    Roll.paint(self, w, h, state, now)
end

function Roll.onMouseDown(self, x, y)
    Roll.press(Roll.state, ProjectALife.UI2Kit.now())
    return true
end

function Roll.onMouseUp(self, x, y)
    Roll.release(Roll.state, ProjectALife.UI2Kit.now())
    return true
end

function Roll.onMouseUpOutside(self, x, y)
    local state = Roll.state
    if state ~= nil then state.downAt, state.held = nil, false end
    return true
end

function Roll.onRightMouseDown() return true end

function Roll.isKey(key, name)
    return Keyboard ~= nil and Keyboard[name] ~= nil and key == Keyboard[name]
end

function Roll.isKeyConsumed(self, key)
    return Roll.isKey(key, "KEY_SPACE") or Roll.isKey(key, "KEY_ESCAPE")
end

function Roll.onKeyPress(self, key)
    if Roll.isKey(key, "KEY_SPACE") then Roll.press(Roll.state, ProjectALife.UI2Kit.now()) end
end

function Roll.onKeyRelease(self, key)
    local now = ProjectALife.UI2Kit.now()
    if Roll.isKey(key, "KEY_SPACE") then Roll.release(Roll.state, now)
    elseif Roll.isKey(key, "KEY_ESCAPE") then Roll.skip(Roll.state, now) end
end

function Roll.class()
    if Roll.Panel ~= nil then return Roll.Panel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeCreditsRoll")
    class.render = Roll.render
    class.onMouseDown, class.onMouseUp, class.onMouseUpOutside = Roll.onMouseDown, Roll.onMouseUp, Roll.onMouseUpOutside
    class.onRightMouseDown = Roll.onRightMouseDown
    class.isKeyConsumed, class.onKeyPress, class.onKeyRelease = Roll.isKeyConsumed, Roll.onKeyPress, Roll.onKeyRelease
    Roll.Panel = class
    return class
end

function Roll.open(opts)
    if not Roll.on() or ProjectALife.CreditsData == nil then return false end
    if Roll.state ~= nil and Roll.panel ~= nil then return false end
    local class = Roll.class()
    if class == nil or type(getCore) ~= "function" then return false end
    local core = getCore()
    local panel = class:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    if type(panel.setWantKeyEvents) == "function" then panel:setWantKeyEvents(true) end
    panel:addToUIManager()
    panel:setVisible(true)
    if type(panel.bringToTop) == "function" then panel:bringToTop() end
    Roll.panel = panel
    Roll.cache = nil
    Roll.state = Roll.newState(ProjectALife.UI2Kit.now(), opts)
    Roll.metrics.opened = Roll.metrics.opened + 1
    return true
end

function Roll.close()
    local panel, state = Roll.panel, Roll.state
    Roll.panel, Roll.state = nil, nil
    if panel ~= nil then
        Roll.metrics.closed = Roll.metrics.closed + 1
        pcall(function() panel:removeFromUIManager() end)
    end
    if state ~= nil and type(state.onDone) == "function" then pcall(state.onDone, state.source) end
    return true
end

function Roll.isOpen()
    return Roll.state ~= nil
end

return Roll
