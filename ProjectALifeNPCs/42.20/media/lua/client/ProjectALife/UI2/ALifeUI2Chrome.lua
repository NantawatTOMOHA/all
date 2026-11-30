require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local Chrome = { widths = {}, widthCount = 0 }
ProjectALife.UI2Chrome = Chrome

local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme

Chrome.tones = {
    normal = { fill = "optSelect", on = "optOnSelect", idle = "optSelect" },
    important = { fill = "optImportant", on = "optOnImportant", idle = "optCream" },
    risky = { fill = "optRisky", on = "optOnRisky", idle = "optRiskyText" },
}

function Chrome.px(value)
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.px) == "function" then return ui.px(value) end
    return value
end


function Chrome.track(k)
    return math.max(1, math.floor(k * 1.4 + 0.5))
end

function Chrome.boldWidth(font, str, track)
    str = tostring(str or "")
    if track == nil or track <= 0 or #str < 2 then return Kit.measure(font, str) + 1 end
    local key = tostring(font) .. "|" .. tostring(track) .. "|" .. str
    local cached = Chrome.widths[key]
    if cached ~= nil then return cached end
    local w = 0
    for i = 1, #str do w = w + Kit.measure(font, string.sub(str, i, i)) end
    w = w + track * (#str - 1) + 1
    if Chrome.widthCount > 1500 then Chrome.widths, Chrome.widthCount = {}, 0 end
    Chrome.widths[key], Chrome.widthCount = w, Chrome.widthCount + 1
    return w
end

function Chrome.boldText(el, str, x, y, c, a, font, track, shade)
    local f = Kit.f(font)
    str = tostring(str or "")
    local pass = T.drawBoldPass()
    local ink = T.inkAlpha(a)
    if shade ~= nil then shade = T.shadeAlpha(shade) end
    if track == nil or track <= 0 or #str < 2 then
        if shade ~= nil then
            el:drawText(str, x + 1, y + 1, 0, 0, 0, shade * a, f)
            if pass then el:drawText(str, x + 2, y + 1, 0, 0, 0, shade * a, f) end
        end
        el:drawText(str, x, y, c.r, c.g, c.b, ink, f)
        if pass then el:drawText(str, x + 1, y, c.r, c.g, c.b, a, f) end
        return
    end
    local cx = x
    for i = 1, #str do
        local ch = string.sub(str, i, i)
        if shade ~= nil then el:drawText(ch, cx + 1, y + 1, 0, 0, 0, shade * a, f) end
        el:drawText(ch, cx, y, c.r, c.g, c.b, ink, f)
        if pass then el:drawText(ch, cx + 1, y, c.r, c.g, c.b, a, f) end
        cx = cx + Kit.measure(font, ch) + track
    end
end

function Chrome.softText(el, str, x, y, c, a, font)
    local f = Kit.f(font)
    if T.weightRow().soft then
        el:drawText(str, x + 1, y + 1, 0, 0, 0, 0.55 * a, f)
        el:drawText(str, x, y + 1, 0, 0, 0, 0.3 * a, f)
        el:drawText(str, x + 1, y, 0, 0, 0, 0.3 * a, f)
    else
        el:drawText(str, x + 1, y + 1, 0, 0, 0, T.shadeAlpha(0.55 * a), f)
    end
    el:drawText(str, x, y, c.r, c.g, c.b, T.inkAlpha(a), f)
end

function Chrome.capsWidth(font, str, track)
    return Chrome.boldWidth(font, T.caseText(tostring(str or "")), track)
end

function Chrome.caps(el, str, x, y, c, a, font, track, shade)
    Chrome.boldText(el, T.caseText(tostring(str or "")), x, y, c, a, font, track, shade)
end

function Chrome.capsFit(font, str, track, maxW)
    str = T.caseText(tostring(str or ""))
    if Chrome.boldWidth(font, str, track) <= maxW then return str end
    local count = #str
    while count > 1 and Chrome.boldWidth(font, string.sub(str, 1, count) .. "..", track) > maxW do count = count - 1 end
    return string.sub(str, 1, count) .. ".."
end


function Chrome.cutBR(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, h - 1, w - 1))
    Kit.rect(el, x, y, w, h - cut, c, a)
    for i = 0, cut - 1 do Kit.rect(el, x, y + h - cut + i, w - (i + 1), 1, c, a) end
end

function Chrome.tagFrame(el, x, y, w, h, cut, edge, fill, a)
    cut = math.max(0, math.min(cut, h - 2, w - 2))
    local th = math.max(1, math.floor(h / 17))
    Kit.rect(el, x, y, w, h - cut, fill, 0.88 * a)
    for i = 0, cut - 1, 2 do Kit.rect(el, x + (i + 1), y + h - cut + i, w - (i + 1), math.min(2, cut - i), fill, 0.88 * a) end
    Kit.rect(el, x, y, w, th, edge, a)
    Kit.rect(el, x + w - th, y, th, h, edge, a)
    Kit.rect(el, x, y, th, h - cut, edge, a)
    Kit.rect(el, x + cut, y + h - th, w - cut, th, edge, a)
    for i = 0, cut - 1, 2 do Kit.rect(el, x + i, y + h - cut + i, th + 1, math.min(2, cut - i), edge, a) end
end

function Chrome.frameBR(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, h - 2, w - 2))
    Kit.rect(el, x, y, w, 1, c, a)
    Kit.rect(el, x, y, 1, h, c, a)
    Kit.rect(el, x + w - 1, y, 1, h - cut, c, a)
    Kit.rect(el, x, y + h - 1, w - cut, 1, c, a)
    for i = 0, cut - 1 do Kit.rect(el, x + w - cut + i, y + h - 1 - i, 1, 1, c, a) end
end

function Chrome.keyChip(el, x, y, size, label, a, font, quiet)
    local K = T.skin("chrome")
    local edge = quiet and K.hair or K.optSelect
    local th = math.max(1, math.floor(size / 17))
    local r = size >= 24 and 2 or 1
    Kit.rect(el, x + r, y, size - r * 2, size, K.optKeyFill, 0.9 * a)
    Kit.rect(el, x, y + r, size, size - r * 2, K.optKeyFill, 0.9 * a)
    Kit.rect(el, x + r, y, size - r * 2, th, edge, a)
    Kit.rect(el, x + r, y + size - th, size - r * 2, th, edge, a)
    Kit.rect(el, x, y + r, th, size - r * 2, edge, a)
    Kit.rect(el, x + size - th, y + r, th, size - r * 2, edge, a)
    Chrome.boldText(el, label, x + math.floor((size - Chrome.boldWidth(font, label)) / 2), y + math.floor((size - Kit.fontH(font)) / 2), edge, a, font)
end

function Chrome.pip(el, x, y, w, c, a)
    local h = math.max(2, math.floor(w / 2))
    for i = 0, h - 1, 2 do Kit.rect(el, x + i, y + i, w - i * 2, math.min(2, h - i), c, a) end
end

function Chrome.halo(el, x, y, w, h, spread, a)
    local K = T.skin("chrome")
    local rings = 6
    local step = math.max(1, math.floor(spread / rings))
    for i = 0, rings - 1 do
        local inset = i * step
        local grow = spread - inset
        Kit.rect(el, x - grow, y - math.floor(grow / 2), w + grow * 2, h + grow + math.floor(grow / 2), K.black, 0.07 * a)
    end
end


function Chrome.plateAlpha()
    local experiments = ProjectALife.Experiments
    if experiments ~= nil and type(experiments.enabled) == "function" and not experiments.enabled("ghsync_solid_plate") then
        return 0.95
    end
    return 1
end

function Chrome.window(el, x, y, w, h, a, o)
    local K = T.skin("chrome")
    local cut = o ~= nil and o.cut or Chrome.px(14)
    local accent = o ~= nil and o.accent or K.optSelect
    Chrome.halo(el, x, y, w, h, Chrome.px(12), a)
    Kit.cutFill(el, x, y, w, h, cut, K.optPlate, Chrome.plateAlpha() * a)
    Kit.rect(el, x + 1, y + 1, w - cut - 2, 1, K.optLight, 0.05 * a)
    Kit.cutFrame(el, x, y, w, h, cut, K.line, a)
    Kit.rect(el, x, y, Chrome.px(96), 2, accent, a)
    Kit.rect(el, x, y, 2, Chrome.px(24), accent, a)
    Kit.rect(el, x + Chrome.px(96), y, math.max(0, w - cut - Chrome.px(96)), 1, accent, 0.28 * a)
end

function Chrome.heading(el, x, y, label, a, font, edge)
    local K = T.skin("chrome")
    font = font or UIFont.Medium
    edge = edge or K.optKeyEdge
    local track = 0
    local text = T.caseText(label)
    local h = math.max(Chrome.px(30), Kit.fontH(font) + Chrome.px(10))
    local w = Chrome.boldWidth(font, text, track) + Chrome.px(26)
    Chrome.tagFrame(el, x, y, w, h, Chrome.px(10), edge, K.optTagFill, a)
    Chrome.boldText(el, text, x + Chrome.px(13), y + math.floor((h - Kit.fontH(font)) / 2), K.optLight, a, font, track, 0.5)
    return w, h
end

function Chrome.closeKey(el, x, y, h, label, a)
    local K = T.skin("chrome")
    local font = UIFont.Small
    local w = math.max(h, Chrome.boldWidth(font, label) + Chrome.px(14))
    local fx = x - w
    Kit.rect(el, fx, y, w, h, K.optKeyFill, 0.9 * a)
    Kit.frame(el, fx, y, w, h, K.optKeyEdge, a)
    Chrome.boldText(el, label, fx + math.floor((w - Chrome.boldWidth(font, label)) / 2), y + math.floor((h - Kit.fontH(font)) / 2), K.optKeyEdge, a, font)
    return fx, w
end


function Chrome.tab(el, x, y, w, h, label, on, a, font)
    local K = T.skin("chrome")
    Kit.rect(el, x, y, w, h, K.black, 0.82 * a)
    local c = K.text
    Chrome.boldText(el, label, x + math.floor((w - Chrome.boldWidth(font, label)) / 2), y + math.floor((h - Kit.fontH(font)) / 2), c, on and a or 0.55 * a, font)
    Kit.rect(el, x, y, w, 1, K.optLight, on and 0.14 * a or 0.06 * a)
    if on then Kit.rect(el, x, y + h - 2, w, 2, K.optKeyEdge, a) end
end

function Chrome.tabsWidth(tabs, font, pad, gap)
    local total = 0
    for index, tab in ipairs(tabs) do
        total = total + Chrome.capsWidth(font, tab.label, 0) + pad * 2 + (index > 1 and gap or 0)
    end
    return total
end

function Chrome.tabs(el, x, y, w, tabs, active, a, hit, font)
    font = font or UIFont.Small
    local h = math.max(Chrome.px(28), Kit.fontH(font) + 8)
    local gap = Chrome.px(6)
    local pad = Chrome.px(14)
    local avail = w - (h + gap) * 2
    if Chrome.tabsWidth(tabs, font, pad, gap) > avail then pad = Chrome.px(7) end
    if Chrome.tabsWidth(tabs, font, pad, gap) > avail then pad = 3 end
    Chrome.keyChip(el, x, y, h, "Q", a, font, true)
    hit.prev = { x = x, y = y, w = h, h = h }
    local at = x + h + gap
    for _, tab in ipairs(tabs) do
        local label = T.caseText(tab.label)
        local tw = Chrome.boldWidth(font, label, 0) + pad * 2
        Chrome.tab(el, at, y, tw, h, label, tab.id == active, a, font)
        hit[#hit + 1] = { x = at, y = y, w = tw, h = h, id = tab.id }
        at = at + tw + gap
    end
    Chrome.keyChip(el, at, y, h, "E", a, font, true)
    hit.next = { x = at, y = y, w = h, h = h }
    return h
end

function Chrome.cycle(tabs, active, step)
    for index, tab in ipairs(tabs) do
        if tab.id == active then
            local at = ((index - 1 + step + #tabs) % #tabs) + 1
            return tabs[at].id
        end
    end
    return tabs[1] ~= nil and tabs[1].id or nil
end


Chrome.kinds = {
    primary = { fill = "optSelect", on = "optOnSelect" },
    warm = { fill = "optImportant", on = "optOnImportant" },
    danger = { fill = "optRisky", on = "optOnRisky" },
}

function Chrome.buttonWidth(label, font, h)
    font = font or UIFont.Small
    return Chrome.capsWidth(font, label, 0) + (h or Chrome.px(28))
end

function Chrome.zoomText(el, str, x, y, c, a, font, zoom)
    if zoom ~= nil and zoom > 1 and type(el.drawTextZoomed) == "function" then
        local f = Kit.f(font)
        el:drawTextZoomed(str, x, y, zoom, c.r, c.g, c.b, a, f)
        el:drawTextZoomed(str, x + 1, y, zoom, c.r, c.g, c.b, a, f)
        return
    end
    Chrome.boldText(el, str, x, y, c, a, font)
end

function Chrome.button(el, x, y, w, h, label, kind, hot, a, font, off, zoom)
    local K = T.skin("chrome")
    font = font or UIFont.Small
    local text = T.caseText(label)
    local z = zoom ~= nil and zoom > 1 and zoom or 1
    local ty = y + math.floor((h - Kit.fontH(font) * z) / 2)
    local tx = x + math.floor((w - Chrome.boldWidth(font, text, 0) * z) / 2)
    local spec = Chrome.kinds[kind]
    if off then a = a * 0.45 end
    if spec == nil then
        local edge = K.optKeyEdge
        Kit.rect(el, x, y, w, h, hot and K.optKeyFill or K.black, (hot and 0.9 or 0.5) * a)
        Kit.frame(el, x, y, w, h, edge, (hot and 1 or 0.6) * a)
        if text ~= "" then Chrome.zoomText(el, text, tx, ty, hot and K.optLight or K.optCyan, a, font, z) end
        return
    end
    local fill = K[spec.fill]
    local cut = math.max(3, math.min(Chrome.px(8), math.floor(h / 3)))
    if hot then
        for i = 1, 3 do Kit.rect(el, x - i, y - i, w + i * 2, h - cut + i, K[spec.fill], (0.09 - 0.025 * i) * a) end
    end
    Chrome.cutBR(el, x, y, w, h, cut, fill, 0.97 * a)
    if hot then Chrome.cutBR(el, x, y, w, h, cut, K.optLight, 0.16 * a) end
    Kit.rect(el, x, y, w, 1, K.optLight, 0.22 * a)
    if text ~= "" then Chrome.zoomText(el, text, tx, ty, K[spec.on], a, font, z) end
end

function Chrome.styleButton(button, accent)
    local States = ProjectALife.UIStates
    if States ~= nil and States.active() then return States.button(button, accent and "primary" or "secondary") end
    local K = T.skin("chrome")
    local c = K
    if accent then
        button.backgroundColor = { r = c.optSelect.r, g = c.optSelect.g, b = c.optSelect.b, a = 1 }
        button.backgroundColorMouseOver = { r = math.min(1, c.optSelect.r + 0.14), g = math.min(1, c.optSelect.g + 0.14), b = 1, a = 1 }
        button.borderColor = { r = c.optSelect.r, g = c.optSelect.g, b = c.optSelect.b, a = 1 }
        button.textColor = { r = c.optOnSelect.r, g = c.optOnSelect.g, b = c.optOnSelect.b, a = 1 }
    else
        button.backgroundColor = { r = c.optKeyFill.r, g = c.optKeyFill.g, b = c.optKeyFill.b, a = 0.9 }
        button.backgroundColorMouseOver = { r = c.optKeyFill.r + 0.05, g = c.optKeyFill.g + 0.08, b = c.optKeyFill.b + 0.09, a = 1 }
        button.borderColor = { r = c.optKeyEdge.r, g = c.optKeyEdge.g, b = c.optKeyEdge.b, a = 0.55 }
        button.textColor = { r = c.optCyan.r, g = c.optCyan.g, b = c.optCyan.b, a = 1 }
    end
    return button
end

function Chrome.styleWindow(window)
    local K = T.skin("chrome")
    local c = K
    window.backgroundColor = { r = c.optPlate.r, g = c.optPlate.g, b = c.optPlate.b, a = 0.97 }
    window.borderColor = { r = c.line.r, g = c.line.g, b = c.line.b, a = 1 }
    return window
end


function Chrome.row(el, x, y, w, h, state, a, tone)
    local K = T.skin("chrome")
    local spec = Chrome.tones[tone or "normal"] or Chrome.tones.normal
    local idle = K[spec.idle]
    if state >= 2 then
        local cut = math.max(4, math.min(Chrome.px(10), math.floor(h / 3)))
        local fill = K[spec.fill]
        for i = 1, 3 do Kit.rect(el, x - i, y - i, w + i * 2, h - cut + i, fill, (0.09 - 0.025 * i) * a) end
        Chrome.cutBR(el, x, y, w, h, cut, fill, a)
        Kit.rect(el, x, y, w, 1, K.optLight, 0.22 * a)
        Kit.rect(el, x, y + h - 1, math.max(0, w - cut), 1, K.black, 0.22 * a)
        return K[spec.on], K[spec.on]
    end
    if state == 1 then Kit.rect(el, x, y, w, h, idle, 0.07 * a) end
    Kit.rect(el, x, y, 2, h, idle, (state == 1 and 0.7 or 0.38) * a)
    return idle, K.faint
end

function Chrome.rowSoft(el, x, y, w, h, state, a)
    local K = T.skin("chrome")
    local fill = K.optSelect
    if state >= 2 then
        local cut = math.max(3, math.min(Chrome.px(8), math.floor(h / 3)))
        Chrome.cutBR(el, x, y, w, h, cut, fill, 0.24 * a)
        Kit.rect(el, x, y, 3, h, fill, a)
        Kit.rect(el, x + 3, y, w - 3, 1, fill, 0.45 * a)
        return
    end
    if state == 1 then Kit.rect(el, x, y, w, h, fill, 0.1 * a) end
    Kit.rect(el, x, y, 2, h, fill, (state == 1 and 0.7 or 0.28) * a)
end

function Chrome.badgeWidth(label, font)
    return Chrome.capsWidth(font or UIFont.Small, label, 0) + Chrome.px(18)
end

function Chrome.badge(el, x, y, h, label, c, a, font)
    local K = T.skin("chrome")
    font = font or UIFont.Small
    local text = T.caseText(label)
    local w = Chrome.boldWidth(font, text, 0) + Chrome.px(18)
    Chrome.tagFrame(el, x, y, w, h, math.max(3, math.floor(h / 3)), c, K.optTagFill, a)
    Chrome.boldText(el, text, x + math.floor((w - Chrome.boldWidth(font, text, 0)) / 2), y + math.floor((h - Kit.fontH(font)) / 2), c, a, font)
    return w
end


function Chrome.bar(el, x, y, w, h, value, c, a, track)
    local K = T.skin("chrome")
    value = math.max(0, math.min(1, tonumber(value) or 0))
    Kit.rect(el, x, y, w, h, track or K.black, 0.7 * a)
    local fill = math.floor((w - 2) * value)
    if fill > 0 then
        Kit.rect(el, x + 1, y + 1, fill, h - 2, c, a)
        Kit.rect(el, x + 1, y + 1, fill, math.max(1, math.floor((h - 2) / 3)), K.optLight, 0.28 * a)
        Kit.rect(el, x + 1, y + h - 2, fill, 1, K.black, 0.3 * a)
    end
    Kit.frame(el, x, y, w, h, c, 0.55 * a)
end

function Chrome.scroll(el, x, y, h, total, first, fits, a)
    local K = T.skin("chrome")
    if total <= fits then return end
    Kit.rect(el, x, y, 2, h, K.line, 0.5 * a)
    local size = math.max(Chrome.px(14), math.floor(h * fits / total))
    local at = math.floor((h - size) * (first - 1) / math.max(1, total - fits))
    Kit.rect(el, x - 1, y + at, 4, size, K.optKeyEdge, a)
end


function Chrome.divider(el, x, y, w, a)
    local K = T.skin("chrome")
    Kit.rect(el, x, y, w, 1, K.line, 0.6 * a)
    Kit.rect(el, x, y, math.min(w, Chrome.px(28)), 1, K.optKeyEdge, 0.9 * a)
end

function Chrome.section(el, x, y, w, label, a, font, c)
    local K = T.skin("chrome")
    font = font or UIFont.Small
    local text = T.caseText(label)
    local track = 0
    Chrome.boldText(el, text, x, y, c or K.dim, a, font, track)
    local lw = Chrome.boldWidth(font, text, track) + Chrome.px(10)
    local mid = y + math.floor(Kit.fontH(font) / 2)
    if lw < w then Kit.rect(el, x + lw, mid, w - lw, 1, K.line, 0.6 * a) end
    return Kit.fontH(font) + Chrome.px(6)
end


function Chrome.tip(el, x, y, w, lines, a, font)
    local K = T.skin("chrome")
    font = font or UIFont.Small
    local lh = Kit.fontH(font) + 2
    local pad = Chrome.px(10)
    local h = #lines * lh + pad * 2 - 2
    local cut = Chrome.px(8)
    Kit.rect(el, x - 2, y - 2, w + 4, h + 4, K.black, 0.25 * a)
    Chrome.cutBR(el, x, y, w, h, cut, K.optPlate, 0.97 * a)
    Kit.rect(el, x, y, 2, h - cut, K.optKeyEdge, a)
    Kit.rect(el, x + 2, y, w - 2, 1, K.line, 0.8 * a)
    for index, line in ipairs(lines) do Kit.text(el, line, x + pad, y + pad - 1 + (index - 1) * lh, K.text, a, font) end
    return h
end

function Chrome.input(el, x, y, w, h, focus, a)
    local K = T.skin("chrome")
    local edge = focus and K.optKeyEdge or K.hair
    Kit.rect(el, x, y, w, h, K.black, 0.55 * a)
    Kit.rect(el, x, y + h - 1, w, 1, edge, (focus and 1 or 0.6) * a)
    Kit.rect(el, x, y, 1, h, edge, (focus and 0.8 or 0.35) * a)
    Kit.rect(el, x + w - 1, y, 1, h, edge, (focus and 0.8 or 0.35) * a)
    Kit.rect(el, x, y, math.min(w, Chrome.px(10)), 1, edge, (focus and 1 or 0.5) * a)
end

return Chrome
