ProjectALife = ProjectALife or {}

require "ProjectALife/UI2/ALifeUI2Palette"

local Theme = {
    radius = 0,
    s = {},
    c = {},
    admin = {},
    index = 0,
    id = "",
    order = { "cyber", "classic", "amber" },
    palettes = {
        cyber = {
            title = "Cyber (cyan + amber)",
            c = {
                ink = { r = 0.043, g = 0.045, b = 0.052 },
                panel = { r = 0.078, g = 0.082, b = 0.090 },
                raised = { r = 0.122, g = 0.128, b = 0.140 },
                line = { r = 0.250, g = 0.262, b = 0.285 },
                hair = { r = 0.480, g = 0.500, b = 0.530 },
                text = { r = 0.940, g = 0.945, b = 0.950 },
                dim = { r = 0.680, g = 0.700, b = 0.725 },
                faint = { r = 0.525, g = 0.540, b = 0.565 },
                accent = { r = 0.20, g = 0.88, b = 0.95 },
                gold = { r = 0.20, g = 0.88, b = 0.95 },
                teal = { r = 0.52, g = 0.72, b = 0.74 },
                green = { r = 0.30, g = 0.90, b = 0.55 },
                amber = { r = 1.00, g = 0.72, b = 0.20 },
                red = { r = 1.00, g = 0.27, b = 0.35 },
                blood = { r = 0.55, g = 0.08, b = 0.07 },
                black = { r = 0, g = 0, b = 0 },
                optNormal = { r = 0.135, g = 0.140, b = 0.152 },
                optSelect = { r = 0.357, g = 0.878, b = 0.933 },
                optImportant = { r = 1.00, g = 0.851, b = 0.333 },
                optRisky = { r = 1.00, g = 0.353, b = 0.322 },
                optDark = { r = 0.045, g = 0.050, b = 0.060 },
                optLight = { r = 1.00, g = 1.00, b = 1.00 },
                optEdge = { r = 0.78, g = 0.94, b = 1.00 },
                optPick = { r = 0.30, g = 0.56, b = 1.00 },
                optSubBg = { r = 0.03, g = 0.07, b = 0.17 },
                optSubText = { r = 0.745, g = 0.973, b = 0.941 },
                optOnSelect = { r = 0.016, g = 0.070, b = 0.120 },
                optOnImportant = { r = 0.165, g = 0.090, b = 0.000 },
                optOnRisky = { r = 0.165, g = 0.020, b = 0.020 },
                optCream = { r = 1.00, g = 0.875, b = 0.576 },
                optRiskyText = { r = 1.00, g = 0.60, b = 0.56 },
                optName = { r = 0.89, g = 0.37, b = 0.365 },
                optTagFill = { r = 0.07, g = 0.024, b = 0.04 },
                optKeyEdge = { r = 0.56, g = 0.88, b = 0.88 },
                optKeyFill = { r = 0.04, g = 0.18, b = 0.21 },
                optBadge = { r = 0.50, g = 0.91, b = 0.94 },
                optCyan = { r = 0.647, g = 0.922, b = 0.941 },
                optPlate = { r = 0.02, g = 0.035, b = 0.07 },
                optTeal = { r = 0.25, g = 0.85, b = 0.75 },
                optPanic = { r = 1.00, g = 0.82, b = 0.90 },
                optTimerA = { r = 0.992, g = 0.416, b = 0.388 },
                optTimerB = { r = 0.671, g = 0.231, b = 0.216 },
                frame = { r = 0.360, g = 0.380, b = 0.420 },
                heading = { r = 1.00, g = 0.72, b = 0.20 },
            },
            admin = {
                accent = { r = 0.20, g = 0.88, b = 0.95, a = 1 },
                accentDark = { r = 0.050, g = 0.150, b = 0.170, a = 0.96 },
                panel = { r = 0.043, g = 0.045, b = 0.052, a = 0.97 },
                card = { r = 0.078, g = 0.082, b = 0.090, a = 0.98 },
                control = { r = 0.105, g = 0.110, b = 0.122, a = 0.96 },
                controlOver = { r = 0.170, g = 0.178, b = 0.195, a = 1 },
                border = { r = 0.250, g = 0.262, b = 0.285, a = 1 },
                text = { r = 0.940, g = 0.945, b = 0.950, a = 1 },
                muted = { r = 0.680, g = 0.700, b = 0.725, a = 1 },
                bad = { r = 1.00, g = 0.27, b = 0.35, a = 1 },
                good = { r = 0.30, g = 0.90, b = 0.55, a = 1 },
                warn = { r = 1.00, g = 0.72, b = 0.20, a = 1 },
                row = { r = 0.078, g = 0.082, b = 0.090, a = 0.90 },
                rowOn = { r = 0.060, g = 0.180, b = 0.205, a = 0.95 },
                rowHover = { r = 0.150, g = 0.158, b = 0.172, a = 0.95 },
                frame = { r = 0.360, g = 0.380, b = 0.420, a = 1 },
                heading = { r = 1.00, g = 0.72, b = 0.20, a = 1 },
            },
        },
        classic = {
            title = "Classic cyan",
            c = {
                ink = { r = 0.020, g = 0.030, b = 0.045 },
                panel = { r = 0.035, g = 0.050, b = 0.068 },
                raised = { r = 0.060, g = 0.085, b = 0.110 },
                line = { r = 0.13, g = 0.31, b = 0.37 },
                hair = { r = 0.40, g = 0.62, b = 0.68 },
                text = { r = 0.90, g = 0.96, b = 0.97 },
                dim = { r = 0.56, g = 0.68, b = 0.72 },
                faint = { r = 0.36, g = 0.46, b = 0.50 },
                accent = { r = 0.20, g = 0.88, b = 0.95 },
                gold = { r = 0.20, g = 0.88, b = 0.95 },
                teal = { r = 0.20, g = 0.88, b = 0.95 },
                green = { r = 0.30, g = 0.90, b = 0.55 },
                amber = { r = 1.00, g = 0.72, b = 0.20 },
                red = { r = 1.00, g = 0.27, b = 0.35 },
                blood = { r = 0.55, g = 0.08, b = 0.07 },
                black = { r = 0, g = 0, b = 0 },
                optNormal = { r = 0.135, g = 0.140, b = 0.152 },
                optSelect = { r = 0.357, g = 0.878, b = 0.933 },
                optImportant = { r = 1.00, g = 0.851, b = 0.333 },
                optRisky = { r = 1.00, g = 0.353, b = 0.322 },
                optDark = { r = 0.045, g = 0.050, b = 0.060 },
                optLight = { r = 1.00, g = 1.00, b = 1.00 },
                optEdge = { r = 0.78, g = 0.94, b = 1.00 },
                optPick = { r = 0.30, g = 0.56, b = 1.00 },
                optSubBg = { r = 0.03, g = 0.07, b = 0.17 },
                optSubText = { r = 0.745, g = 0.973, b = 0.941 },
                optOnSelect = { r = 0.016, g = 0.070, b = 0.120 },
                optOnImportant = { r = 0.165, g = 0.090, b = 0.000 },
                optOnRisky = { r = 0.165, g = 0.020, b = 0.020 },
                optCream = { r = 1.00, g = 0.875, b = 0.576 },
                optRiskyText = { r = 1.00, g = 0.60, b = 0.56 },
                optName = { r = 0.89, g = 0.37, b = 0.365 },
                optTagFill = { r = 0.07, g = 0.024, b = 0.04 },
                optKeyEdge = { r = 0.56, g = 0.88, b = 0.88 },
                optKeyFill = { r = 0.04, g = 0.18, b = 0.21 },
                optBadge = { r = 0.50, g = 0.91, b = 0.94 },
                optCyan = { r = 0.647, g = 0.922, b = 0.941 },
                optPlate = { r = 0.02, g = 0.035, b = 0.07 },
                optTeal = { r = 0.25, g = 0.85, b = 0.75 },
                optPanic = { r = 1.00, g = 0.82, b = 0.90 },
                optTimerA = { r = 0.992, g = 0.416, b = 0.388 },
                optTimerB = { r = 0.671, g = 0.231, b = 0.216 },
                frame = { r = 0.20, g = 0.88, b = 0.95 },
                heading = { r = 0.20, g = 0.88, b = 0.95 },
            },
            admin = {
                accent = { r = 0.20, g = 0.88, b = 0.95, a = 1 },
                accentDark = { r = 0.035, g = 0.16, b = 0.19, a = 0.96 },
                panel = { r = 0.020, g = 0.030, b = 0.045, a = 0.97 },
                card = { r = 0.035, g = 0.050, b = 0.068, a = 0.98 },
                control = { r = 0.045, g = 0.065, b = 0.085, a = 0.96 },
                controlOver = { r = 0.07, g = 0.15, b = 0.18, a = 1 },
                border = { r = 0.13, g = 0.31, b = 0.37, a = 1 },
                text = { r = 0.90, g = 0.96, b = 0.97, a = 1 },
                muted = { r = 0.56, g = 0.68, b = 0.72, a = 1 },
                bad = { r = 1.00, g = 0.27, b = 0.35, a = 1 },
                good = { r = 0.30, g = 0.90, b = 0.55, a = 1 },
                warn = { r = 1.00, g = 0.72, b = 0.20, a = 1 },
                row = { r = 0.035, g = 0.050, b = 0.068, a = 0.90 },
                rowOn = { r = 0.05, g = 0.19, b = 0.23, a = 0.95 },
                rowHover = { r = 0.06, g = 0.11, b = 0.14, a = 0.95 },
                frame = { r = 0.20, g = 0.88, b = 0.95, a = 1 },
                heading = { r = 0.20, g = 0.88, b = 0.95, a = 1 },
            },
        },
        amber = {
            title = "Amber",
            c = {
                ink = { r = 0.043, g = 0.045, b = 0.052 },
                panel = { r = 0.078, g = 0.082, b = 0.090 },
                raised = { r = 0.122, g = 0.128, b = 0.140 },
                line = { r = 0.250, g = 0.262, b = 0.285 },
                hair = { r = 0.480, g = 0.500, b = 0.530 },
                text = { r = 0.940, g = 0.945, b = 0.950 },
                dim = { r = 0.680, g = 0.700, b = 0.725 },
                faint = { r = 0.525, g = 0.540, b = 0.565 },
                accent = { r = 0.98, g = 0.78, b = 0.22 },
                gold = { r = 0.98, g = 0.78, b = 0.22 },
                teal = { r = 0.52, g = 0.72, b = 0.74 },
                green = { r = 0.30, g = 0.90, b = 0.55 },
                amber = { r = 1.00, g = 0.52, b = 0.14 },
                red = { r = 1.00, g = 0.27, b = 0.35 },
                blood = { r = 0.55, g = 0.08, b = 0.07 },
                black = { r = 0, g = 0, b = 0 },
                optNormal = { r = 0.135, g = 0.140, b = 0.152 },
                optSelect = { r = 0.357, g = 0.878, b = 0.933 },
                optImportant = { r = 1.00, g = 0.851, b = 0.333 },
                optRisky = { r = 1.00, g = 0.353, b = 0.322 },
                optDark = { r = 0.045, g = 0.050, b = 0.060 },
                optLight = { r = 1.00, g = 1.00, b = 1.00 },
                optEdge = { r = 0.78, g = 0.94, b = 1.00 },
                optPick = { r = 0.30, g = 0.56, b = 1.00 },
                optSubBg = { r = 0.03, g = 0.07, b = 0.17 },
                optSubText = { r = 0.745, g = 0.973, b = 0.941 },
                optOnSelect = { r = 0.016, g = 0.070, b = 0.120 },
                optOnImportant = { r = 0.165, g = 0.090, b = 0.000 },
                optOnRisky = { r = 0.165, g = 0.020, b = 0.020 },
                optCream = { r = 1.00, g = 0.875, b = 0.576 },
                optRiskyText = { r = 1.00, g = 0.60, b = 0.56 },
                optName = { r = 0.89, g = 0.37, b = 0.365 },
                optTagFill = { r = 0.07, g = 0.024, b = 0.04 },
                optKeyEdge = { r = 0.56, g = 0.88, b = 0.88 },
                optKeyFill = { r = 0.04, g = 0.18, b = 0.21 },
                optBadge = { r = 0.50, g = 0.91, b = 0.94 },
                optCyan = { r = 0.647, g = 0.922, b = 0.941 },
                optPlate = { r = 0.02, g = 0.035, b = 0.07 },
                optTeal = { r = 0.25, g = 0.85, b = 0.75 },
                optPanic = { r = 1.00, g = 0.82, b = 0.90 },
                optTimerA = { r = 0.992, g = 0.416, b = 0.388 },
                optTimerB = { r = 0.671, g = 0.231, b = 0.216 },
                frame = { r = 0.360, g = 0.380, b = 0.420 },
                heading = { r = 0.98, g = 0.78, b = 0.22 },
            },
            admin = {
                accent = { r = 0.98, g = 0.78, b = 0.22, a = 1 },
                accentDark = { r = 0.190, g = 0.140, b = 0.040, a = 0.96 },
                panel = { r = 0.043, g = 0.045, b = 0.052, a = 0.97 },
                card = { r = 0.078, g = 0.082, b = 0.090, a = 0.98 },
                control = { r = 0.105, g = 0.110, b = 0.122, a = 0.96 },
                controlOver = { r = 0.170, g = 0.178, b = 0.195, a = 1 },
                border = { r = 0.250, g = 0.262, b = 0.285, a = 1 },
                text = { r = 0.940, g = 0.945, b = 0.950, a = 1 },
                muted = { r = 0.680, g = 0.700, b = 0.725, a = 1 },
                bad = { r = 1.00, g = 0.27, b = 0.35, a = 1 },
                good = { r = 0.30, g = 0.90, b = 0.55, a = 1 },
                warn = { r = 1.00, g = 0.52, b = 0.14, a = 1 },
                row = { r = 0.078, g = 0.082, b = 0.090, a = 0.90 },
                rowOn = { r = 0.220, g = 0.170, b = 0.050, a = 0.95 },
                rowHover = { r = 0.150, g = 0.158, b = 0.172, a = 0.95 },
                frame = { r = 0.360, g = 0.380, b = 0.420, a = 1 },
                heading = { r = 0.98, g = 0.78, b = 0.22, a = 1 },
            },
        },
    },
    alpha = { panel = 0.82, row = 0.62, rowHot = 0.80, glass = 0.62 },
    chip = {
        order = "red", police = "teal", medic = "green", military = "amber", rep = "gold", trade = "teal",
        supply = "green", leave = "red", weather = "teal", reply = "dim", craft = "amber", door = "dim",
        new = "amber", risky = "amber", asked = "faint", task = "gold", calm = "green",
    },
}
ProjectALife.UI2Theme = Theme

function Theme.copyInto(target, source)
    for name, color in pairs(source) do
        local slot = target[name]
        if slot == nil then
            slot = {}
            target[name] = slot
        end
        slot.r, slot.g, slot.b, slot.a = color.r, color.g, color.b, color.a
    end
end

function Theme.apply(id)
    local palette = Theme.palettes[id]
    if palette == nil then return false end
    Theme.copyInto(Theme.c, palette.c)
    Theme.copyInto(Theme.admin, palette.admin)
    Theme.id = id
    if Theme.buildRoles ~= nil then Theme.buildRoles(id) end
    if Theme.overlayAdmin ~= nil and Theme.unified("admin") then Theme.overlayAdmin() end
    for position, name in ipairs(Theme.order) do
        if name == id then Theme.index = position end
    end
    return true
end

function Theme.optionValue()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = type(vars) == "table" and tonumber(vars.UI_Theme) or nil
    if value == nil then return 1 end
    return math.max(1, math.min(#Theme.order, math.floor(value)))
end

function Theme.refresh()
    local want = Theme.optionValue()
    if want ~= Theme.index then return Theme.apply(Theme.order[want]) end
    return false
end

function Theme.rgba(name, alpha)
    local c = Theme.c[name] or Theme.c.text
    return { r = c.r, g = c.g, b = c.b, a = alpha or 1 }
end

function Theme.color(name)
    local skins = ProjectALife.UI2Skins
    if skins ~= nil and Theme.unified("rep") then
        local role = skins.bridgeNew[name]
        if role ~= nil and Theme.s[role] ~= nil then return Theme.s[role] end
    end
    return Theme.c[name] or Theme.c.text
end

function Theme.mix(a, b, t)
    t = math.max(0, math.min(1, t or 0))
    return { r = a.r + (b.r - a.r) * t, g = a.g + (b.g - a.g) * t, b = a.b + (b.b - a.b) * t }
end

function Theme.mood(tension)
    local t = math.max(0, math.min(100, tonumber(tension) or 0))
    if t < 50 then return Theme.mix(Theme.c.accent, Theme.c.amber, t / 50) end
    return Theme.mix(Theme.c.amber, Theme.c.red, (t - 50) / 50)
end

function Theme.stanceColor(stance)
    if stance == "friendly" then return Theme.c.green end
    if stance == "careful" then return Theme.c.amber end
    if stance == "hostile" then return Theme.c.red end
    return Theme.c.hair
end

Theme.legend = {
    normal = { fill = "optNormal", text = "text", rule = "line", edge = "line", chip = "hair", chipText = "dim", alpha = 0.80 },
    nosy = { fill = "optNormal", text = "text", rule = "line", edge = "amber", chip = "amber", chipText = "dim", alpha = 0.80 },
    select = { fill = "optSelect", text = "optOnSelect", rule = "optLight", edge = "optEdge", bar = "optEdge", chip = "optLight", chipText = "optSelect", alpha = 0.97 },
    important = { fill = "optImportant", text = "optOnImportant", rule = "optDark", edge = "optEdge", bar = "optDark", chip = "optDark", chipText = "optImportant", alpha = 0.90 },
    risky = { fill = "optRisky", text = "optOnRisky", rule = "optLight", edge = "optEdge", bar = "optLight", chip = "optLight", chipText = "optRisky", alpha = 0.90 },
}

Theme.legendRoles = {
    normal = { fill = "raised", text = "text", rule = "border", edge = "border" },
    nosy = { fill = "raised", text = "text", rule = "border", edge = "important" },
    select = { fill = "accent", text = "onAccent", rule = "onAccent", edge = "focus" },
    important = { fill = "important", text = "onImportant", rule = "onImportant", edge = "focus" },
    risky = { fill = "danger", text = "onDanger", rule = "onDanger", edge = "focus" },
}

function Theme.tone(tone, selected)
    local key = tone
    if tone == "normal" or tone == nil then key = selected and "select" or "normal"
    elseif tone == "nosy" then key = selected and "select" or "nosy" end
    local row = Theme.legend[key] or Theme.legend.normal
    local c = Theme.c
    if Theme.unified("talk") then
        local role = Theme.legendRoles[key] or Theme.legendRoles.normal
        local s = Theme.s
        return { fill = s[role.fill], text = s[role.text], rule = s[role.rule], edge = s[role.edge], key = key, solid = key ~= "normal" and key ~= "nosy" }
    end
    return { fill = c[row.fill], text = c[row.text], rule = c[row.rule], edge = c[row.edge], key = key, solid = key ~= "normal" and key ~= "nosy" }
end

function Theme.chipColor(kind)
    return Theme.c[Theme.chip[kind or ""] or "dim"] or Theme.c.dim
end

Theme.textWeight = "light"
Theme.weights = {
    light = { pass = false, ink = 0.94, shade = 0.55, soft = false },
    regular = { pass = false, ink = 1, shade = 0.85, soft = false },
    bold = { pass = true, ink = 1, shade = 1, soft = true },
}

function Theme.weightRow()
    local ex = ProjectALife.Experiments
    if ex ~= nil and type(ex.features) == "table" and type(ex.features.uifont_light) == "table" and ex.features.uifont_light.enabled ~= true then
        return Theme.weights.bold
    end
    return Theme.weights[Theme.textWeight] or Theme.weights.light
end

function Theme.drawBoldPass()
    return Theme.weightRow().pass
end

function Theme.inkAlpha(a)
    return a * Theme.weightRow().ink
end

function Theme.shadeAlpha(a)
    return a * Theme.weightRow().shade
end

Theme.surfaces = {}
Theme.forced = nil
Theme.alphaSteps = { faint = 0.12, soft = 0.25, mid = 0.5, strong = 0.75, high = 0.9, full = 1 }
Theme.space = { xs = 4, s = 8, m = 12, l = 16, xl = 24 }
Theme.rule = { radius = 0, border = 1, edge = 2, bar = 3 }
Theme.type = { small = "Small", body = "Medium", title = "Large" }
Theme.motion = { openMs = 320, rowMs = 280, rowStaggerMs = 40, anticipateMs = 80, wipeMs = 480, glowMs = 200, slideMs = 160, collapseMs = 140, pulseMs = 1400, ease = "out" }
Theme.cache = { alpha = {}, mixed = {}, tags = {} }
Theme.hexDigits = "0123456789abcdef"

function Theme.parseHex(hex)
    if type(hex) ~= "string" or string.len(hex) ~= 7 or string.sub(hex, 1, 1) ~= "#" then return nil end
    local lower = string.lower(hex)
    local out = {}
    for part = 0, 2 do
        local hi = string.find(Theme.hexDigits, string.sub(lower, 2 + part * 2, 2 + part * 2), 1, true)
        local lo = string.find(Theme.hexDigits, string.sub(lower, 3 + part * 2, 3 + part * 2), 1, true)
        if hi == nil or lo == nil then return nil end
        out[part + 1] = ((hi - 1) * 16 + (lo - 1)) / 255
    end
    return out[1], out[2], out[3]
end

function Theme.buildRoles(id)
    local palette = ProjectALife.UI2Palette
    if type(palette) ~= "table" or type(palette.roles) ~= "table" then return false end
    local variant = type(palette.variants) == "table" and palette.variants[id] or nil
    for name, hex in pairs(palette.roles) do
        if type(variant) == "table" and variant[name] ~= nil then hex = variant[name] end
        if variant == nil and Theme.neutral() and Theme.humanRoles[name] ~= nil then hex = Theme.humanRoles[name] end
        local r, g, b = Theme.parseHex(hex)
        if r ~= nil then
            local slot = Theme.s[name]
            if slot == nil then
                slot = {}
                Theme.s[name] = slot
            end
            slot.r, slot.g, slot.b, slot.a = r, g, b, 1
        end
    end
    Theme.cache.alpha, Theme.cache.mixed, Theme.cache.tags = {}, {}, {}
    return true
end

Theme.adminRoles = {
    accent = { "accent", 1 }, accentDark = { "accentSoft", 0.96 }, panel = { "ink", 0.97 }, card = { "panel", 0.98 }, control = { "raised", 0.96 },
    controlOver = { "hover", 1 }, border = { "border", 1 }, text = { "text", 1 }, muted = { "textDim", 1 }, bad = { "danger", 1 }, good = { "success", 1 },
    warn = { "important", 1 }, row = { "panel", 0.9 }, rowOn = { "accentSoft", 0.95 }, rowHover = { "hover", 0.95 }, frame = { "frame", 1 }, heading = { "text", 1 },
}

function Theme.overlayAdmin()
    for key, spec in pairs(Theme.adminRoles) do
        local slot, c = Theme.admin[key], Theme.s[spec[1]]
        if slot ~= nil and c ~= nil then slot.r, slot.g, slot.b, slot.a = c.r, c.g, c.b, spec[2] end
    end
end

function Theme.unified(surface)
    if Theme.s.text == nil then return false end
    if Theme.forced ~= nil then return Theme.forced end
    local ex = ProjectALife.Experiments
    if ex ~= nil and type(ex.features) == "table" then
        local row = ex.features.uisystem_unify
        if type(row) == "table" and row.enabled ~= true then return false end
    end
    if surface ~= nil and Theme.surfaces[surface] == false then return false end
    return true
end

function Theme.role(name)
    return Theme.s[name] or Theme.c[name] or Theme.c.text
end

function Theme.alpha(name, step)
    local a = step
    if type(a) == "string" then a = Theme.alphaSteps[a] or 1 end
    local byName = Theme.cache.alpha[name]
    if byName == nil then
        byName = {}
        Theme.cache.alpha[name] = byName
    end
    local hit = byName[a]
    if hit == nil then
        local c = Theme.role(name)
        hit = { r = c.r, g = c.g, b = c.b, a = a }
        byName[a] = hit
    end
    return hit
end

function Theme.mixc(nameA, nameB, t)
    local q = math.floor(math.max(0, math.min(1, t or 0)) * 16 + 0.5)
    local byA = Theme.cache.mixed[nameA]
    if byA == nil then
        byA = {}
        Theme.cache.mixed[nameA] = byA
    end
    local byB = byA[nameB]
    if byB == nil then
        byB = {}
        byA[nameB] = byB
    end
    local hit = byB[q]
    if hit == nil then
        hit = Theme.mix(Theme.role(nameA), Theme.role(nameB), q / 16)
        hit.a = 1
        byB[q] = hit
    end
    return hit
end

function Theme.copyOf(name, a)
    local c = Theme.role(name)
    return { r = c.r, g = c.g, b = c.b, a = a or 1 }
end

function Theme.rgbTag(name)
    local tags = Theme.cache.tags
    if tags == nil then
        tags = {}
        Theme.cache.tags = tags
    end
    local c = Theme.role(name)
    local hit = tags[name]
    if hit == nil or hit.r ~= c.r or hit.g ~= c.g or hit.b ~= c.b then
        hit = { r = c.r, g = c.g, b = c.b, text = string.format("<RGB:%.2f,%.2f,%.2f>", c.r, c.g, c.b) }
        tags[name] = hit
    end
    return hit.text
end

function Theme.skin(surface)
    local skins = ProjectALife.UI2Skins
    if skins == nil then return Theme.fallbackSkin() end
    return skins.resolve(surface, Theme.unified(surface))
end

function Theme.fallbackSkin()
    local skin = Theme.fallback
    if skin == nil then
        skin = setmetatable({}, { __index = function(_, key) return Theme.c[key] or Theme.c.text end })
        Theme.fallback = skin
    end
    return skin
end

Theme.humanRoles = { accent = "#C8CCD2", accentDim = "#464A52", accentSoft = "#25272C", onAccent = "#101114", focus = "#E6E8EB", progress = "#C8CCD2" }
Theme.humanWords = { ["WHO IS THIS NPC?"] = "Identity" }
Theme.behaviorWords = { seek_destroy = "Roaming hostile", patrol = "Patrol", hunt = "Hunt", manhunt = "Manhunt", squad = "Squad", scavenger = "Scavenger", guard = "Guard", test_all = "Test" }

function Theme.rowOn(id)
    local ex = ProjectALife.Experiments
    if ex == nil or type(ex.features) ~= "table" then return false end
    local row = ex.features[id]
    return type(row) == "table" and row.enabled == true
end

function Theme.plainText()
    return Theme.rowOn("ui_plain_text")
end

function Theme.neutral()
    if not Theme.rowOn("ui_plain_theme") then return false end
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) == "table" and type(prefs.get) == "function" and prefs.get("uiColours") == "blue" then return false end
    return true
end

function Theme.caseText(str)
    str = tostring(str or "")
    if Theme.plainText() then
        local word = Theme.humanWords[str]
        if word ~= nil then return string.upper(word) end
    end
    return string.upper(str)
end

function Theme.humanLabel(label, button)
    if type(label) ~= "string" then return label end
    if button and Theme.plainText() then label = string.gsub(label, "^%+%s+", "") end
    return label
end

function Theme.behaviorWord(id)
    local text = tostring(id or "")
    if not Theme.plainText() then return text end
    local word = Theme.behaviorWords[text]
    if word ~= nil then return word end
    text = string.gsub(text, "_", " ")
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function Theme.behaviorCaps(id)
    if Theme.plainText() then return string.upper(Theme.behaviorWord(id)) end
    return string.upper(tostring(id or ""))
end

function Theme.hideIdRow(label)
    if label == nil or not Theme.plainText() then return label end
    if type(label.setVisible) == "function" then label:setVisible(false) end
    return label
end

Theme.apply(Theme.order[Theme.optionValue()])

require "ProjectALife/UI2/ALifeUI2Skins"

return Theme
