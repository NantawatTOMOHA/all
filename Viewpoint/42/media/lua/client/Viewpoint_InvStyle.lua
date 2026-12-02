











ViewpointInvStyle = {}
local S = ViewpointInvStyle


local COLOURS = {
    panelEdge = { 0.86, 0.88, 0.92, 0.16 },
    headerHover = { 0.86, 0.88, 0.92, 0.1 },
    buttonFill = { 1.0, 1.0, 1.0, 0.07 },
    field = { 0.0, 0.0, 0.0, 0.28 },
    tile = { 1.0, 1.0, 1.0, 0.05 },
    tileHover = { 1.0, 1.0, 1.0, 0.1 },
    drop = { 0.55, 0.74, 0.58, 0.9 },
    refuse = { 0.85, 0.47, 0.42, 0.9 },
    job = { 0.55, 0.74, 0.58, 0.25 },
    bright = { 0.93, 0.93, 0.94, 1.0 },


    muted = { 0.76, 0.77, 0.79, 1.0 },
    dim = { 0.56, 0.57, 0.59, 1.0 },
    good = { 0.55, 0.74, 0.58, 1.0 },
    warn = { 0.86, 0.74, 0.45, 1.0 },
    bad = { 0.85, 0.47, 0.42, 1.0 },
    track = { 0.86, 0.88, 0.92, 0.13 },
    scrollBar = { 0.86, 0.88, 0.92, 0.4 },
}




local HAIRLINE = { 0.86, 0.88, 0.92, 0.1 }
local TILE_EDGE, TILE_HOVER_EDGE = { 0.86, 0.88, 0.92, 0.12 }, { 0.86, 0.88, 0.92, 0.5 }
local BUTTON_EDGE, BUTTON_HOVER_EDGE = { 0.86, 0.88, 0.92, 0.22 }, { 0.86, 0.88, 0.92, 0.55 }
local ACCENT_WASH, ACCENT_RING, HALO, HALO_REACH = 0.12, 0.5, 0.22, 6
local ON_ACCENT = { 0.06, 0.06, 0.06, 1.0 }


local ROUND, BUTTON_ROUND, MARK = 4, 2, 3


local FINE = 0.8

local BOX_EDGE = 0.8


local SHADOW, SHADE_FONT, SHADOW_UNDER = 0.65, 19, 0.6


local ART, SNAP = 32, 0.3



local REFERENCE_FONT = 38



for k, c in pairs(COLOURS) do S[k] = c end
S.backdrop = { 0.0, 0.0, 0.0, 0.18 }
S.panel = { 0.095, 0.1, 0.108, 0.8 }
S.wash = { 1.0, 1.0, 1.0, 0.2 }
S.selected = { 0.92, 0.92, 0.9, 1.0 }
S.accent = { 0.92, 0.92, 0.9, 1.0 }
S.amount = { 0.95, 0.95, 0.95, 0.85 }


local CONDITION_STOPS = { { 0.86, 0.2, 0.16 }, { 0.95, 0.52, 0.16 }, { 0.92, 0.84, 0.25 }, { 0.36, 0.78, 0.34 } }
local CONDITIONS = {}
for i = 0, 100 do
    local at = i / 100 * (#CONDITION_STOPS - 1)
    local k = math.min(math.floor(at), #CONDITION_STOPS - 2)
    local t, a, b = at - k, CONDITION_STOPS[k + 1], CONDITION_STOPS[k + 2]
    CONDITIONS[i] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, 1.0 }
end



S.ACCENTS = {
    { 0.88, 0.69, 0.33 }, { 0.98, 0.42, 0.06 }, { 0.84, 0.31, 0.26 }, { 0.46, 0.7, 0.37 }, { 0.36, 0.6, 0.9 },
    { 0.92, 0.92, 0.9 },
}

S.tints = true


local TYPE_COLOURS = {
    false, { 0.86, 0.27, 0.22 }, { 0.95, 0.55, 0.16 }, { 0.92, 0.8, 0.26 }, { 0.38, 0.76, 0.34 },
    { 0.2, 0.7, 0.68 }, { 0.32, 0.56, 0.95 }, { 0.63, 0.42, 0.9 }, { 0.92, 0.46, 0.7 }, { 0.62, 0.62, 0.6 },
    { 0.0, 0.0, 0.0 }, { 0.6, 0.42, 0.26 },
}


S.types = {}






function S.metrics(scale)
    local tm = getTextManager()
    local font = tm:getFontHeight(UIFont.Small)
    local m = { font = font }
    m.pad = math.max(4, S.px(m, 16))
    m.gap = math.max(3, math.floor(font * 0.16))
    m.mark = math.max(11, math.floor(font * 0.58))
    S.shade = math.max(1, math.floor(font / SHADE_FONT + 0.5))
    m.unit = math.floor(math.max(40, math.floor(font * 3.1)) * 0.75)
    m.tile = math.floor(m.unit * (scale or 1))
    m.icon = math.floor(m.tile * 0.64)
    m.header = font + m.pad * 2
    m.bar = math.max(3, math.floor(font * 0.25))
    m.title = tm:getFontHeight(UIFont.Medium) + m.pad * 2
    m.inset = 1
    local r, round = S.round, S.px(m, ROUND)
    r.panel, r.slot, r.row, r.cap = round, round, round, round
    r.button, r.mark, r.halo = S.px(m, BUTTON_ROUND), math.max(2, S.px(m, MARK)), S.px(m, HALO_REACH)
    return m
end



function S.px(m, n)
    if n == 0 then return 0 end
    return math.max(1, math.floor(n * m.font / REFERENCE_FONT + 0.5))
end


function S.useAccent(i)
    local c = S.ACCENTS[i + 1] or S.ACCENTS[1]
    for k = 1, 3 do S.accent[k], S.selected[k] = c[k], c[k] end
end

function S.rect(ui, x, y, w, h, c, a)
    ui.javaObject:DrawTextureScaledColor(nil, x, y, w, h, c[1], c[2], c[3], a or c[4])
end

function S.edge(ui, x, y, w, h, c, a)
    local o, alpha = ui.javaObject, a or c[4]
    o:DrawTextureScaledColor(nil, x, y, w, 1, c[1], c[2], c[3], alpha)
    o:DrawTextureScaledColor(nil, x, y + h - 1, w, 1, c[1], c[2], c[3], alpha)
    o:DrawTextureScaledColor(nil, x, y + 1, 1, h - 2, c[1], c[2], c[3], alpha)
    o:DrawTextureScaledColor(nil, x + w - 1, y + 1, 1, h - 2, c[1], c[2], c[3], alpha)
end


function S.bar(ui, x, y, w, h, fraction, c)
    local f = math.max(0, math.min(1, fraction or 0))
    S.rect(ui, x, y, w, h, S.track)
    if f > 0 then S.rect(ui, x, y, math.max(1, math.floor(w * f)), h, c) end
end



local function shapes()
    local v = Viewpoint and Viewpoint.Inventory
    return v and v.rounded and v or nil
end




function S.soft(ui, x, y, w, h, r, c, a)
    local o, alpha, j = ui.javaObject, a or c[4], shapes()
    if j then return j.rounded(o, x, y, w, h, r, c[1], c[2], c[3], alpha) end
    r = math.max(0, math.min(r, math.floor(h / 2), math.floor(w / 2)))
    if h - r * 2 > 0 then o:DrawTextureScaledColor(nil, x, y + r, w, h - r * 2, c[1], c[2], c[3], alpha) end
    for i = 0, r - 1 do
        local dy = r - i - 0.5
        local inset = r - math.floor(math.sqrt(r * r - dy * dy) + 0.5)
        o:DrawTextureScaledColor(nil, x + inset, y + i, w - inset * 2, 1, c[1], c[2], c[3], alpha)
        o:DrawTextureScaledColor(nil, x + inset, y + h - 1 - i, w - inset * 2, 1, c[1], c[2], c[3], alpha)
    end
end


function S.softEdge(ui, x, y, w, h, r, c, a)
    local j = shapes()
    if j then return j.outline(ui.javaObject, x, y, w, h, r, c[1], c[2], c[3], a or c[4]) end
    S.edge(ui, x, y, w, h, c, a)
end


local function halo(ui, x, y, w, h, r, c)
    local j = shapes()
    if j then j.glow(ui.javaObject, x, y, w, h, r, c[1], c[2], c[3], HALO, S.round.halo) end
end


S.round = { panel = 0, slot = 0, row = 0, cap = 0, button = 0, mark = 2, halo = 0 }



S.shade = 1
function S.shadowed() return S.panel[4] < SHADOW_UNDER end

function S.text(ui, str, x, y, c, a, font)
    local o, alpha = ui.javaObject, a or c[4]
    if S.shadowed() then o:DrawText(font or UIFont.Small, str, x + S.shade, y + S.shade, 0, 0, 0, alpha * SHADOW) end
    o:DrawText(font or UIFont.Small, str, x, y, c[1], c[2], c[3], alpha)
end

function S.textRight(ui, str, x, y, c, a, font)
    local o, alpha = ui.javaObject, a or c[4]
    if S.shadowed() then o:DrawTextRight(font or UIFont.Small, str, x + S.shade, y + S.shade, 0, 0, 0, alpha * SHADOW) end
    o:DrawTextRight(font or UIFont.Small, str, x, y, c[1], c[2], c[3], alpha)
end

function S.textCentre(ui, str, x, y, c, a, font)
    local o, alpha = ui.javaObject, a or c[4]
    if S.shadowed() then o:DrawTextCentre(font or UIFont.Small, str, x + S.shade, y + S.shade, 0, 0, 0, alpha * SHADOW) end
    o:DrawTextCentre(font or UIFont.Small, str, x, y, c[1], c[2], c[3], alpha)
end


function S.labelWidth(m, text)
    return getTextManager():MeasureStringX(UIFont.Small, text)
end


function S.icon(ui, texture, x, y, size, a, r, g, b)
    if texture then ui.javaObject:DrawTextureScaledAspect(texture, x, y, size, size, r or 1, g or 1, b or 1, a or 1) end
end




function S.iconSize(target, room)
    local best = 0
    local size = ART / 2
    while size <= room do
        if best == 0 or math.abs(size - target) < math.abs(best - target) then best = size end
        size = size < ART and ART or size + ART
    end
    if best > 0 and math.abs(best - target) <= target * SNAP then return best end
    return math.min(target, room)
end


function S.keyCapWidth(m, keys, words)
    local tm = getTextManager()
    return math.max(m.font + S.px(m, 4), tm:MeasureStringX(UIFont.Small, keys) + S.px(m, 8) * 2) + S.px(m, 8)
        + tm:MeasureStringX(UIFont.Small, words)
end



function S.keyCap(ui, m, x, y, h, keys, words, quiet)
    local tm = getTextManager()
    local cap = math.max(m.font + S.px(m, 4), tm:MeasureStringX(UIFont.Small, keys) + S.px(m, 8) * 2)
    local ty = y + math.floor((h - m.font) / 2)
    S.soft(ui, x, y, cap, h, S.round.cap, S.buttonFill)
    S.softEdge(ui, x, y, cap, h, S.round.cap, BUTTON_EDGE)
    S.textCentre(ui, keys, x + math.floor(cap / 2), ty, quiet and S.muted or S.bright)
    S.text(ui, words, x + cap + S.px(m, 8), ty, S.muted)
    return cap + S.px(m, 8) + tm:MeasureStringX(UIFont.Small, words)
end



function S.titleBand(ui, m, x, y, w, title, centred)
    local width = getTextManager():MeasureStringX(UIFont.Medium, title)
    local tx = centred and x + math.floor((w - width) / 2) or x + m.pad
    S.text(ui, title, tx, y + m.pad, S.bright, nil, UIFont.Medium)
    S.rect(ui, x + 1, y + m.title - 1, w - 2, 1, HAIRLINE)
end



function S.box(ui, x, y, w, h)
    local j = shapes()
    if j then return j.panel(ui.javaObject, x, y, w, h, S.round.panel, S.panel[4]) end
    S.rect(ui, x, y, w, h, S.panel)
    S.edge(ui, x, y, w, h, S.panelEdge)
end


function S.window(ui, m, x, y, w, h, title, centred)
    S.box(ui, x, y, w, h)
    S.titleBand(ui, m, x, y, w, title, centred)
end


function S.componentHeader(ui, x, y, w, h, over)
    S.rect(ui, x, y, w, 1, HAIRLINE)
    if over then S.rect(ui, x, y + 1, w, h - 1, S.headerHover) end
end




function S.slotBox(ui, x, y, w, h, hover, edge, selected, condition)
    local r = S.round.slot
    S.soft(ui, x, y, w, h, r, (hover and not selected) and S.tileHover or S.tile)
    if selected and not edge then
        halo(ui, x, y, w, h, r, S.selected)
        S.soft(ui, x, y, w, h, r, S.selected, ACCENT_WASH)
        S.softEdge(ui, x, y, w, h, r, S.selected, ACCENT_RING)
        return
    end
    S.softEdge(ui, x, y, w, h, r, edge or (hover and TILE_HOVER_EDGE or TILE_EDGE))
    if condition and not edge then S.rect(ui, x + r, y + 2, w - r * 2, S.round.mark, condition) end
end




function S.button(ui, m, x, y, w, h, label, over, off, strong)
    label = S.fit(label, w - m.pad * 2)
    local r, lit = S.round.button, over and not off
    local tx, ty = x + math.floor(w / 2), y + math.floor((h - m.font) / 2)
    if strong and lit then
        S.soft(ui, x, y, w, h, r, S.accent)
        S.textCentre(ui, label, tx, ty, ON_ACCENT)
        return
    end
    S.soft(ui, x, y, w, h, r, lit and S.headerHover or S.buttonFill)
    if strong then
        S.soft(ui, x, y, w, h, r, S.accent, ACCENT_WASH)
        S.softEdge(ui, x, y, w, h, r, S.accent, ACCENT_RING)
        S.textCentre(ui, label, tx, ty, S.accent)
        return
    end
    S.softEdge(ui, x, y, w, h, r, off and S.panelEdge or (lit and BUTTON_HOVER_EDGE or BUTTON_EDGE))
    S.textCentre(ui, label, tx, ty, off and S.dim or (lit and S.bright or S.muted))
end



function S.tab(ui, m, x, y, w, h, text, on, over)
    local tx, ty = x + math.floor(w / 2), y + math.floor((h - m.font) / 2)
    local px, pw, r = x + 2, w - 4, S.round.button
    if on then
        S.soft(ui, px, y, pw, h, r, S.accent, ACCENT_WASH)
        S.softEdge(ui, px, y, pw, h, r, S.accent, ACCENT_RING)
    elseif over then
        S.soft(ui, px, y, pw, h, r, S.headerHover)
    end
    S.textCentre(ui, text, tx, ty, (on or over) and S.bright or S.muted)
end


function S.selectionBox(ui, x, y, w, h)
    S.rect(ui, x, y, w, h, S.accent, ACCENT_WASH)
    S.edge(ui, x, y, w, h, S.accent, BOX_EDGE)
end



function S.focusRing(ui, x, y, w, h)
    S.edge(ui, x - 2, y - 2, w + 4, h + 4, S.accent)
    S.edge(ui, x - 1, y - 1, w + 2, h + 2, S.accent)
end



function S.popup(ui, x, y, w, h, edge)
    local r = S.round.row
    S.soft(ui, x, y, w, h, r, S.panel, 0.97)
    S.softEdge(ui, x, y, w, h, r, edge or S.panelEdge)
end


function S.rowHover(ui, x, y, w, h)
    S.rect(ui, x, y, w, h, S.headerHover)
end


function S.rowSelected(ui, x, y, w, h)
    S.soft(ui, x, y, w, h, S.round.row, S.selected, ACCENT_WASH)
end



function S.segment(ui, x, y, w, h, on, over)
    local r = S.round.cap
    S.soft(ui, x, y, w, h, r, on and S.headerHover or S.buttonFill)
    if over and not on then S.soft(ui, x, y, w, h, r, S.wash, 0.08) end
    S.softEdge(ui, x, y, w, h, r, BUTTON_EDGE)
end


function S.fullness(fraction)
    if fraction > 1.0 then return S.bad end
    if fraction > 0.75 then return S.warn end
    return S.good
end


function S.wholeness(fraction)
    if fraction < 0.25 then return S.bad end
    if fraction < 0.5 then return S.warn end
    return S.good
end





function S.condition(fraction, broken)
    if not S.tints then return nil end
    if broken then return CONDITIONS[0] end
    if not fraction or fraction >= FINE then return nil end
    return CONDITIONS[math.floor(math.max(0, math.min(1, fraction)) * 100 + 0.5)]
end



function S.useTypes(on, strength, colour, count)
    for i = 1, count do
        local c = on and TYPE_COLOURS[colour(i - 1) + 1]
        if c then
            local t = S.types[i] or {}
            t[1], t[2], t[3], t[4] = c[1], c[2], c[3], strength
            S.types[i] = t
        else
            S.types[i] = false
        end
    end
end


function S.typeTint(t)
    return t and S.types[t] or nil
end


function S.weight(value)
    return string.format("%.1f", math.floor((value or 0) * 10 + 0.5) / 10)
end



local fitted, fittedCount = {}, 0

function S.fit(str, width, font)
    font = font or UIFont.Small
    local key = str .. "\0" .. math.floor(width) .. "\0" .. tostring(font)
    if fitted[key] then return fitted[key] end
    local tm = getTextManager()
    local cut = str
    if tm:MeasureStringX(font, str) > width then
        while #cut > 1 and tm:MeasureStringX(font, cut .. "...") > width do
            cut = string.sub(cut, 1, #cut - 1)
        end
        cut = cut .. "..."
    end
    if fittedCount > 400 then fitted, fittedCount = {}, 0 end
    fitted[key], fittedCount = cut, fittedCount + 1
    return cut
end
