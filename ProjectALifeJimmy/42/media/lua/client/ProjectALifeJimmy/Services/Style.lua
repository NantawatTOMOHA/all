-- The mod's palette and how its windows' controls are tinted (docs/ui-rework.md, "Style"). The colours are
-- Project A-Life's own windows' (its talk window: dark green-black glass, grey-green edges, tan for the stance; on 1.4
-- the theme the player picked there, St.refresh), so our windows (My people, Trade) sit beside them; the controls are
-- the game's (ISButton, ISComboBox, ISTickBox, ISTextEntryBox, ISScrollingListBox) with their colour fields set, never
-- drawn by us, so they keep the game's hover, click sounds and focus. Every window reads St.colors (FactionNav.colors
-- is the same table); none keeps colours of its own. J.Style, also J.FactionStyle (the name the My people window's
-- files use).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local C15 = J.Chrome15

local St = {}
J.Style = St
J.FactionStyle = St

-- { r, g, b } each, 0..1. Alphas are the drawing's (St.alphas). Two palettes with the same names: "green", A-Life's
-- "Classic" talk-window theme, and "alife", its default "A-Life" theme (blue-slate glass). The
-- warm marks (tan accent, attention, the now column) stay warm in both, so they still stand out (docs/tuning.md,
-- "A-Life 1.4: our windows follow its theme").
St.palettes = {
    green = {
        -- surfaces (A-Life's talk window)
        window = { 0.035, 0.042, 0.038 }, windowEdge = { 0.34, 0.39, 0.31 },
        panel = { 0.015, 0.02, 0.017 }, panelEdge = { 0.2, 0.25, 0.2 },
        button = { 0.055, 0.068, 0.054 }, buttonEdge = { 0.22, 0.28, 0.2 }, buttonOver = { 0.09, 0.11, 0.085 },
        primary = { 0.075, 0.088, 0.065 }, primaryOver = { 0.12, 0.13, 0.09 },
        -- text
        text = { 0.88, 0.88, 0.82 }, muted = { 0.55, 0.61, 0.54 }, dim = { 0.40, 0.45, 0.40 }, name = { 0.81, 0.86, 0.67 },
        accent = { 0.66, 0.59, 0.39 }, accentHover = { 0.80, 0.72, 0.50 }, you = { 0.82, 0.68, 0.40 },
        -- status, muted to sit with the rest
        good = { 0.56, 0.70, 0.45 }, warn = { 0.78, 0.62, 0.32 }, bad = { 0.80, 0.42, 0.35 }, info = { 0.45, 0.60, 0.75 },
        -- schedule kinds besides good (guard), info (sleep) and accent (work)
        train = { 0.62, 0.53, 0.72 }, trip = { 0.76, 0.55, 0.38 },
        -- fills inside panels
        selected = { 0.18, 0.23, 0.16 }, head = { 0.045, 0.055, 0.047 }, tile = { 0.03, 0.038, 0.033 }, rule = { 0.11, 0.135, 0.11 },
        nowHead = { 0.10, 0.10, 0.065 }, attnBg = { 0.085, 0.072, 0.04 }, attnEdge = { 0.42, 0.35, 0.20 },
        chipBad = { 0.16, 0.07, 0.055 }, chipBadEdge = { 0.48, 0.24, 0.19 }, nowTile = { 0.06, 0.09, 0.055 }, nowEdge = { 0.30, 0.40, 0.24 },
        portrait = { 0.02, 0.026, 0.022 }, figure = { 0.30, 0.34, 0.29 }, over = { 0.55, 0.61, 0.54 },
    },
    alife = {
        -- surfaces: 1.4's "A-Life" theme (window, list box, rows, the tab picked)
        window = { 0.070, 0.086, 0.094 }, windowEdge = { 0.24, 0.33, 0.36 },
        panel = { 0.050, 0.062, 0.068 }, panelEdge = { 0.20, 0.28, 0.31 },
        button = { 0.100, 0.122, 0.132 }, buttonEdge = { 0.24, 0.33, 0.36 }, buttonOver = { 0.14, 0.17, 0.18 },
        primary = { 0.12, 0.15, 0.16 }, primaryOver = { 0.17, 0.21, 0.22 },
        -- text: its name, sub and transcript text; you its own line colour
        text = { 0.90, 0.92, 0.90 }, muted = { 0.58, 0.65, 0.65 }, dim = { 0.42, 0.48, 0.49 }, name = { 0.96, 0.98, 0.97 },
        accent = { 0.70, 0.63, 0.45 }, accentHover = { 0.84, 0.76, 0.56 }, you = { 0.52, 0.74, 0.79 },
        good = { 0.54, 0.74, 0.56 }, warn = { 0.80, 0.64, 0.36 }, bad = { 0.82, 0.44, 0.40 }, info = { 0.48, 0.60, 0.84 },
        train = { 0.64, 0.56, 0.76 }, trip = { 0.78, 0.58, 0.42 },
        selected = { 0.17, 0.25, 0.28 }, head = { 0.060, 0.074, 0.080 }, tile = { 0.056, 0.068, 0.075 }, rule = { 0.13, 0.16, 0.17 },
        nowHead = { 0.12, 0.12, 0.09 }, attnBg = { 0.09, 0.08, 0.05 }, attnEdge = { 0.44, 0.37, 0.22 },
        chipBad = { 0.17, 0.075, 0.07 }, chipBadEdge = { 0.50, 0.26, 0.22 }, nowTile = { 0.06, 0.095, 0.09 }, nowEdge = { 0.28, 0.42, 0.40 },
        portrait = { 0.025, 0.032, 0.036 }, figure = { 0.30, 0.36, 0.38 }, over = { 0.58, 0.65, 0.65 },
    },
}
St.alphas = {
    green = { window = 0.97, panel = 0.85, button = 0.95, over = 0.10 },
    alife = { window = 0.97, panel = 0.88, button = 0.95, over = 0.10 },
}

-- The palette in use. Every window and section keeps references to these tables (N.colors, H.colors.tileBg, ...), so a
-- theme change writes the new values into them; they are never replaced.
St.colors, St.alpha = {}, {}
St.theme = "green"
local function use(name)
    for key, v in pairs(St.palettes[name]) do
        local c = St.colors[key]
        if c == nil then c = {}; St.colors[key] = c end
        c[1], c[2], c[3] = v[1], v[2], v[3]
    end
    for key, a in pairs(St.alphas[name]) do St.alpha[key] = a end
    St.theme = name
end
use("green")

-- The theme the player picked in A-Life's menu (MenuPrefs.talkTheme(), "Classic" or its default "A-Life"); green where
-- its menu prefs aren't loaded.
function St.themeName()
    local prefs = ProjectALife and ProjectALife.MenuPrefs
    if type(prefs) ~= "table" or type(prefs.talkTheme) ~= "function" then return "green" end
    if prefs.talkTheme() == "Classic" then return "green" end
    return "alife"
end

-- A-Life 1.5: every name of ours from its theme's skins (UI2Theme.skin "ui" roles, "chrome" for the window and the
-- controls), so the three themes of its UI_Theme option colour our windows too, and each alpha times its talk opacity.
-- The schedule's train and trip have no role there: they keep the "alife" palette's. False without its chrome.
St.roles15 = {
    window = { "chrome", "optPlate" }, windowEdge = { "chrome", "line" },
    panel = { "chrome", "black" }, panelEdge = { "chrome", "line" },
    button = { "chrome", "black" }, buttonEdge = { "chrome", "optKeyEdge" }, buttonOver = { "chrome", "optKeyFill" },
    primary = { "chrome", "optKeyFill" }, primaryOver = { "chrome", "optKeyFill" },
    text = { "ui", "text" }, muted = { "ui", "textDim" }, dim = { "ui", "textMuted" }, name = { "chrome", "optLight" },
    accent = { "ui", "accent" }, accentHover = { "ui", "focus" }, you = { "ui", "accent" },
    good = { "ui", "success" }, warn = { "ui", "important" }, bad = { "ui", "danger" }, info = { "ui", "accentDim" },
    selected = { "ui", "accentSoft" }, head = { "ui", "raised" }, tile = { "ui", "panel" }, rule = { "ui", "divider" },
    nowHead = { "ui", "importantSoft" }, attnBg = { "ui", "importantSoft" }, attnEdge = { "ui", "important" },
    chipBad = { "ui", "dangerSoft" }, chipBadEdge = { "ui", "danger" }, nowTile = { "ui", "accentSoft" }, nowEdge = { "ui", "accent" },
    portrait = { "ui", "ink" }, figure = { "ui", "frame" }, over = { "ui", "textDim" },
}
-- (window 1: A-Life's plate is solid; panel 0.4 and button 0.5: its wells and idle buttons)
St.alphas15 = { window = 1, panel = 0.4, button = 0.5, over = 0.10 }

function St.use15()
    local skins = { ui = C15.skin("ui"), chrome = C15.skin("chrome") }
    if skins.ui == nil or skins.chrome == nil then return false end
    use("alife")
    for key, role in pairs(St.roles15) do
        local v, c = skins[role[1]][role[2]], St.colors[key]
        if type(v) == "table" and tonumber(v.r) ~= nil and c ~= nil then c[1], c[2], c[3] = v.r, v.g, v.b end
    end
    local a = C15.opacity()
    for key, alpha in pairs(St.alphas15) do St.alpha[key] = alpha * a end
    St.theme = "a15"
    St.synced15 = St.key15()
    return true
end

-- What the palette was last filled from on A-Life 1.5: its theme's id, whether its unified skins are on, its opacity.
function St.key15()
    local T = ProjectALife and ProjectALife.UI2Theme
    if type(T) ~= "table" then return nil end
    local unified = type(T.unified) == "function" and T.unified("chrome") or false
    return tostring(T.id) .. "|" .. tostring(unified) .. "|" .. tostring(C15.opacity())
end

-- Fill the palette again when that changed (a chromed window asks once a frame: a theme picked while it's open shows at
-- once, and nothing is looked up from the skins until it does).
function St.sync15()
    if not C15.on() then return false end
    local key = St.key15()
    if key == St.synced15 and St.theme == "a15" then return false end
    St.synced15 = key
    return St.use15()
end

-- Read the theme again (each window calls it as it opens, so a change in A-Life's menu shows on the next one).
function St.refresh()
    if C15.on() and St.use15() then return "a15" end
    local name = St.themeName()
    if name ~= St.theme then use(name) end
    return name
end

-- A palette colour as the game's colour table (a fresh table each time: the game may change a widget's in place).
function St.rgba(c, a)
    c = type(c) == "table" and c or St.colors.text
    return { r = c[1], g = c[2], b = c[3], a = a or 1 }
end

function St.clear() return { r = 0, g = 0, b = 0, a = 0 } end

-- The window: A-Life's background and edge. Its title bar and close button stay the game's.
function St.window(window)
    if window == nil then return end
    if C15.window(window) then return end   -- (A-Life 1.5: its plate, title and chips)
    local c = St.colors
    window.backgroundColor = St.rgba(c.window, St.alpha.window)
    window.borderColor = St.rgba(c.windowEdge, 1)
end

-- A button as A-Life's: a dark green fill and a grey-green edge. primary (Apply, Send, Manage bases..., the kind picked):
-- a slightly lighter fill and the tan edge, never a bright fill. ISButton draws it (its hover and click sounds stay).
function St.button(btn, primary)
    if btn == nil then return end
    if C15.button(btn, primary and "primary" or nil) then   -- (A-Life 1.5: its caps buttons, primary its accent fill)
        btn.jimmyPrimary = primary == true
        return
    end
    local c = St.colors
    btn.displayBackground = true
    btn.backgroundColor = St.rgba(primary and c.primary or c.button, St.alpha.button)
    btn.backgroundColorMouseOver = St.rgba(primary and c.primaryOver or c.buttonOver, 1)
    btn.borderColor = St.rgba(primary and c.accent or c.buttonEdge, 1)
    btn.textColor = St.rgba(primary and c.name or c.text, 1)
    btn.jimmyPrimary = primary == true
end

-- A select (ISComboBox): the button's fill and edge; its list's hover row in the selection green.
function St.combo(combo)
    if combo == nil then return end
    local c = St.colors
    combo.backgroundColor = St.rgba(c.button, St.alpha.button)
    combo.borderColor = St.rgba(c.buttonEdge, 1)
    combo.backgroundColorMouseOver = St.rgba(c.selected, 1)
    combo.textColor = St.rgba(c.text, 1)
    if C15.on() then combo.font = C15.font(UIFont.Small) end
end

-- A text box (ISTextEntryBox): an inner panel's fill and edge.
function St.entry(entry)
    if entry == nil then return end
    local c = St.colors
    entry.backgroundColor = St.rgba(c.panel, St.alpha.panel)
    entry.borderColor = St.rgba(c.buttonEdge, 1)
    if C15.on() then entry.font = C15.font(UIFont.Small) end
end

-- A tick box (ISTickBox): its box edge and its label in the palette; the game draws the box, the tick and the hover.
function St.tick(tick)
    if tick == nil then return end
    local c = St.colors
    tick.borderColor = St.rgba(c.muted, 1)
    tick.backgroundColor = St.clear()
    tick.choicesColor = St.rgba(c.text, 1)
    tick.background = false
end

-- The tick box's height in a row: the game makes it as tall as its box or the font, whichever is taller.
local function tickH(size)
    local F = J.FactionCards
    return math.max(size, F and F.fontH(UIFont.Small) or size)
end

-- A tick box with one option (label) in a row rowH tall at x, y, w wide, centred in the row (the game hit-tests from
-- its own top, so it is placed, not stretched). onChange(target, index, ticked) as ISTickBox calls it.
function St.tickBox(x, y, w, rowH, size, label, target, onChange)
    local t = ISTickBox:new(x, y + math.floor((rowH - tickH(size)) / 2), w, size, "", target, onChange)
    t:initialise()
    if C15.on() then t.font = C15.font(UIFont.Small) end
    t:addOption(label)
    St.tick(t)
    return t
end

-- Move a tick box to a row's box (as St.tickBox placed it).
function St.placeTick(t, box, size)
    if t == nil or box == nil then return end
    J.call(t, "setX", box.x)
    J.call(t, "setY", box.y + math.floor((box.h - tickH(size)) / 2))
    J.call(t, "setWidth", box.w)
end

-- A list (ISScrollingListBox) whose rows we draw: no fill of its own (the section's panel shows through), no border.
function St.list(list)
    if list == nil then return end
    list.backgroundColor = St.clear()
    list.borderColor = St.rgba(St.colors.panelEdge, 1)
    list.drawBorder = false
end

-- A-Life 1.5: an inset well (Chrome.well) drawn under el's own prerender, which then draws no fill or edge of its own.
-- A list scrolls its drawing, so the well is put back at its top (as the list draws its background).
function St.well(el)
    if el == nil or not C15.on() then return false end
    el.backgroundColor, el.borderColor = St.clear(), St.clear()
    if el.jimmyWell == true then return true end
    el.jimmyWell = true
    local base = el.prerender
    el.prerender = function(self)
        local ys = 0
        if type(self.getYScroll) == "function" then
            local ok, v = pcall(self.getYScroll, self)
            ys = ok and tonumber(v) or 0
        end
        C15.well(self, 0, -ys, self.width, self.height)
        if type(base) == "function" then base(self) end
    end
    return true
end

-- A-Life 1.5: a box the sections draw (a tile, a card, a panel) as its well; a box marked by its own edge (attention, the
-- shift on now, a picked card) keeps that edge, and its fill as a tint. False without the chrome (the caller draws its
-- own box).
function St.frame(el, x, y, w, h, fill, edge)
    if not C15.on() or el == nil then return false end
    C15.well(el, x, y, w, h)
    local c = St.colors
    if type(edge) == "table" and edge ~= c.panelEdge and edge ~= c.rule and edge ~= c.windowEdge and edge ~= c.buttonEdge then
        local a = C15.opacity()
        if type(fill) == "table" and fill ~= c.panel and fill ~= c.tile and fill ~= c.head then
            el:drawRect(x, y, w, h, 0.5 * a, fill[1], fill[2], fill[3])
        end
        el:drawRectBorder(x, y, w, h, 0.8 * a, edge[1], edge[2], edge[3])
    end
    return true
end

-- An inner panel (ISPanel) as A-Life's transcript box (A-Life 1.5: its well).
function St.panel(panel)
    if panel == nil then return end
    if St.well(panel) then return end
    local c = St.colors
    panel.backgroundColor = St.rgba(c.panel, St.alpha.panel)
    panel.borderColor = St.rgba(c.panelEdge, 1)
end

-- One of FactionCards' report colours (F.colors: a status, a pill) in the palette.
function St.tone(color)
    local F = J.FactionCards
    local C, c = F and F.colors or {}, St.colors
    if color == nil then return c.muted end
    if color == C.green then return c.good end
    if color == C.red then return c.bad end
    if color == C.orange or color == C.yellow then return c.warn end
    if color == C.blue then return c.info end
    if color == C.purple then return c.train end
    if color == C.dim then return c.dim end
    if color == C.text then return c.text end
    return c.muted
end

return St
