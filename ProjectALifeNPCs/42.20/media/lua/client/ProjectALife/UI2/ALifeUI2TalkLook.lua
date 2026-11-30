require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Rows"
require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local Look = { fillRate = 0.55, offAlpha = 0.45, glyphW = 14, cache = {}, subCps = 55 }
ProjectALife.UI2TalkLook = Look
Look.plateRing, Look.bandRing, Look.plateRings, Look.bandRings = 0.072, 0.11, 5, 6
Look.shadeCover, Look.guideAlpha, Look.guideW, Look.thumbAlpha = 0.6, 0.38, 2, 0.38

function Look.ceilTo(value, step)
    return math.ceil((tonumber(value) or 0) / step) * step
end

function Look.scale(sh, textScale)
    return math.max(0.5, (tonumber(sh) or 1080) / 1080) * (tonumber(textScale) or 1)
end

function Look.s(value, k)
    return math.max(1, math.floor(value * k + 0.5))
end

Look.fontCache = {}

function Look.fonts(sh)
    local set = Look.fontCache[sh]
    if set == nil then
        set = { small = UIFont.Small, row = sh >= 1000 and UIFont.Large or (sh >= 800 and UIFont.Medium or UIFont.Small),
            tag = sh >= 1000 and UIFont.Medium or UIFont.Small, sub = sh >= 1000 and UIFont.Large or (sh >= 800 and UIFont.Medium or UIFont.Small) }
        Look.fontCache[sh] = set
    end
    return set
end

function Look.metrics(sw, sh, textScale)
    local Kit = ProjectALife.UI2Kit
    local k = Look.scale(sh, textScale)
    local fonts = Look.fonts(sh)
    local fh, u, tagFh = Kit.fontH(fonts.row), Kit.fontH(fonts.small), Kit.fontH(fonts.tag)
    local pitch = math.max(Look.s(34, k), fh + Look.s(10, k))
    local gap = Look.s(2, k)
    local tagH = math.max(Look.s(35, k), tagFh + 8)
    return { k = k, sw = sw, sh = sh, fonts = fonts, fh = fh, u = u, med = fh, lineH = fh + 2, row = pitch - gap, gap = gap, tagH = tagH, tagFh = tagFh,
        cut = Look.s(10, k), tagCut = Look.s(12, k), padL = Look.s(18, k), padR = Look.s(14, k), badgeGap = Look.s(20, k), hgap = Look.s(12, k),
        iconW = Look.s(20, k), iconGap = Look.s(6, k), leadGap = Look.s(8, k), tabH = math.max(Look.s(28, k), u + 8) }
end

function Look.hasGlyph(tone)
    return tone == "risky" or tone == "nosy"
end

function Look.solidTone(tone)
    return tone == "important" or tone == "risky"
end

function Look.palette(tone, hot)
    local T = ProjectALife.UI2Theme
    local themeKey, toneKey = T.id or "_", tone or "_"
    local byTheme = Look.cache[themeKey]
    if byTheme == nil then
        byTheme = {}
        Look.cache[themeKey] = byTheme
    end
    local pair = byTheme[toneKey]
    if pair == nil then
        pair = {}
        byTheme[toneKey] = pair
    end
    local slot = hot and 2 or 1
    local cached = pair[slot]
    if cached ~= nil then return cached end
    local c = T.skin("talk")
    local look = T.tone(tone, hot)
    local idle = c.text
    if tone == "important" then idle = c.optCream elseif tone == "risky" then idle = c.optRiskyText elseif tone ~= "locked" then idle = c.optSelect end
    local p = { key = look.key, solid = look.solid, fill = look.fill, text = look.text, edge = look.edge, idle = idle }
    pair[slot] = p
    return p
end

function Look.relationColor(stance, fallback)
    local T = ProjectALife.UI2Theme
    local K = T.skin("talk")
    if stance == "hostile" then return K.optName end
    if stance == "careful" then return K.amber end
    if stance == "friendly" then return K.optKeyEdge end
    return fallback or K.optName
end

function Look.lift(r, g, b)
    local luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if luma >= 0.42 then return { r = r, g = g, b = b } end
    local k = math.min(1, (0.42 - luma) / math.max(0.05, 1 - luma))
    return { r = r + (1 - r) * k, g = g + (1 - g) * k, b = b + (1 - b) * k }
end

Look.tmp = { r = 0, g = 0, b = 0 }

function Look.mix(a, b, t)
    local c = Look.tmp
    c.r, c.g, c.b = a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t
    return c
end

Look.track, Look.boldWidth, Look.boldText, Look.softText = ProjectALife.UI2Chrome.track, ProjectALife.UI2Chrome.boldWidth, ProjectALife.UI2Chrome.boldText, ProjectALife.UI2Chrome.softText

function Look.actionGlyph(el, x, cy, size, c, a)
    local Kit = ProjectALife.UI2Kit
    local half = math.max(3, math.floor(size / 2) - 1)
    Kit.chevron(el, x, cy - half + 1, half, "right", c, a)
    Kit.chevron(el, x + math.floor(half * 0.9), cy - half + 1, half, "right", c, 0.6 * a)
end

function Look.disc(el, cx, cy, r, c, a)
    local Kit = ProjectALife.UI2Kit
    local runStart, runHalf = -r, -1
    for dy = -r, r + 1 do
        local half = dy <= r and math.floor(math.sqrt(math.max(0, r * r - dy * dy)) + 0.5) or -2
        if half ~= runHalf then
            if runHalf >= 0 then Kit.rect(el, cx - runHalf, cy + runStart, runHalf * 2 + 1, dy - runStart, c, a) end
            runStart, runHalf = dy, half
        end
    end
end

function Look.plate(el, x, y, w, h, spread, a)
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local step = math.max(1, math.floor(spread / Look.plateRings))
    for i = 0, Look.plateRings - 1 do
        local inset = i * step
        Kit.rect(el, x - spread + inset, y - math.floor(spread / 2) + math.floor(inset / 2), w + (spread - inset) * 2, h + (math.floor(spread / 2) - math.floor(inset / 2)) * 2,
            K.optDark, Look.plateRing * a)
    end
end

Look.cutBR, Look.tagFrame = ProjectALife.UI2Chrome.cutBR, ProjectALife.UI2Chrome.tagFrame

function Look.nameTag(el, x, y, w, h, label, c, a, cut, font, track)
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    Look.tagFrame(el, x, y, w, h, cut, c, Look.mix(K.optTagFill, c, 0.12), a)
    local tw = Look.boldWidth(font, label, track)
    Look.boldText(el, label, x + math.floor((w - tw) / 2), y + math.floor((h - Kit.fontH(font)) / 2), Look.mix(c, K.optLight, 0.1), a, font, track)
end

Look.keyChip, Look.pip = ProjectALife.UI2Chrome.keyChip, ProjectALife.UI2Chrome.pip

function Look.lock(el, cx, cy, c, a)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, cx - 4, cy - 1, 9, 6, c, a)
    Kit.rect(el, cx - 2, cy - 5, 5, 1, c, a)
    Kit.rect(el, cx - 2, cy - 4, 1, 3, c, a)
    Kit.rect(el, cx + 2, cy - 4, 1, 3, c, a)
end

function Look.triangle(el, cx, cy, c, a)
    local Kit = ProjectALife.UI2Kit
    for half = 0, 3 do Kit.rect(el, cx - half, cy - 4 + half * 2, half * 2 + 1, 2, c, a) end
    Kit.rect(el, cx - 4, cy + 4, 9, 1, c, a)
end

function Look.badge(el, cx, cy, size, icon, c, a)
    Look.disc(el, cx, cy, math.floor(size / 2) + 1, c, 0.14 * a)
    local checks = ProjectALife.TalkChecks
    if icon ~= nil and checks ~= nil and type(checks.texture) == "function" and type(el.drawTextureScaled) == "function" then
        local texture = checks.texture(icon)
        if texture ~= nil then
            el:drawTextureScaled(texture, cx - math.floor(size / 2), cy - math.floor(size / 2), size, size, a, c.r, c.g, c.b)
            return
        end
    end
    if icon == "lock" then Look.lock(el, cx, cy, c, a) else Look.ring(el, cx, cy, math.floor(size / 2), c, a) end
end

function Look.ring(el, cx, cy, r, c, a)
    local Kit = ProjectALife.UI2Kit
    for dy = -r, r do
        local half = math.floor(math.sqrt(math.max(0, r * r - dy * dy)) + 0.5)
        local inner = math.floor(math.sqrt(math.max(0, (r - 2) * (r - 2) - dy * dy)) + 0.5)
        if math.abs(dy) >= r - 1 then
            Kit.rect(el, cx - half, cy + dy, half * 2 + 1, 1, c, a)
        else
            Kit.rect(el, cx - half, cy + dy, math.max(1, half - inner), 1, c, a)
            Kit.rect(el, cx + inner + 1, cy + dy, math.max(1, half - inner), 1, c, a)
        end
    end
end

function Look.layout(items, o)
    local leadX = (o.tagW > 0 and (o.tagW + o.hgap) or 0) + o.keyW + o.hgap
    local rows, widest = {}, 0
    for index, item in ipairs(items) do
        local lead = 0
        if item.lead ~= nil and item.lead ~= "" then
            lead = o.boldMeasure(item.lead, 0) + o.leadGap
            if string.sub(item.lead, 1, 1) == "[" then lead = lead + o.actionW - math.floor(o.leadGap / 2) end
        end
        local check = item.check
        local chipLead, right = 0, 0
        if check ~= nil and check.value ~= nil then
            right = o.iconW + o.iconGap + o.measure(tostring(check.value))
        elseif check ~= nil and check.label ~= nil and check.label ~= "" then
            chipLead = o.iconW + o.iconGap + o.boldMeasure(string.upper(tostring(check.label)), o.labelTrack) + o.leadGap
        elseif item.glyph ~= nil then
            right = o.iconW
        end
        local extra = right > 0 and (o.badgeGap + right) or 0
        local wrapW = math.max(o.minText, o.maxW - o.padL - o.padR - lead - chipLead - extra)
        local lines = ProjectALife.UI2Rows.wrap({ measure = o.measure, maxLines = 2 }, item.text, wrapW)
        local textW = 0
        for _, line in ipairs(lines) do textW = math.max(textW, o.measure(line)) end
        local h = math.max(o.rowH, Look.ceilTo(#lines * o.lineH - 2 + o.vpad * 2, 2))
        local rowW = o.padL + chipLead + lead + textW + extra + o.padR
        rows[index] = { lines = lines, h = h, lead = lead, chipLead = chipLead, right = right, textW = textW, fillW = rowW,
            rightX = o.padL + chipLead + lead + textW + o.badgeGap }
        widest = math.max(widest, rowW)
    end
    local y = 0
    for _, row in ipairs(rows) do
        row.y = y
        y = y + row.h + o.gap
    end
    return { rows = rows, leadX = leadX, bodyW = widest, width = leadX + widest, rowsH = math.max(0, y - o.gap), o = o }
end

function Look.row(el, geo, row, s)
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local o = geo.o
    local tone = s.tone
    local idle, hotP = Look.palette(tone, false), Look.palette(tone, true)
    local a = s.alpha
    local x, y, h, t = s.x, s.y, row.h, s.sel or 0
    local textC = idle.idle
    if s.asked then textC = K.dim end
    if s.locked or not s.enable then textC = K.faint end
    local fillC = hotP.fill
    if s.asked then
        local soft = Look.mix(fillC, K.dim, 0.38)
        fillC = { r = soft.r, g = soft.g, b = soft.b }
    end
    local filled = t > 0.02 and not s.locked
    if s.wash ~= nil and s.wash > 0 and not s.locked then
        Look.cutBR(el, x, y, row.fillW, h, s.cut, fillC, 0.2 * s.wash * a)
        local lit = Look.mix(textC, K.optLight, 0.4 * s.wash)
        textC = { r = lit.r, g = lit.g, b = lit.b }
    end
    if filled then
        local reach = t >= 0.98 and row.fillW or math.max(s.cut + 2, math.floor(row.fillW * t))
        local fa = a * (s.asked and 0.85 or 1)
        local boost = 1 + 2.2 * (s.glow or 0)
        for i = 1, 3 do Kit.rect(el, x - i, y - i, reach + i * 2, h - s.cut + i, fillC, (0.09 - 0.025 * i) * fa * math.min(1, t * 1.5) * boost) end
        Look.cutBR(el, x, y, reach, h, s.cut, fillC, fa)
        Kit.rect(el, x, y, reach, 1, K.optLight, 0.22 * fa)
        Kit.rect(el, x, y + h - 1, math.max(0, reach - s.cut), 1, K.black, 0.22 * fa)
        if t > 0.5 then textC = hotP.text end
    end
    local onFill = filled and t > 0.5
    local ink = textC
    local ta = a
    if s.asked then ta = a * (onFill and 0.85 or 0.5) end
    local tx = x + o.padL
    local cy = y + math.floor(h / 2)
    local smallY = y + math.floor((h - s.fh) / 2)
    if row.chipLead > 0 and s.check ~= nil then
        local c = s.check
        Look.badge(el, tx + math.floor(o.iconW / 2), cy, o.iconW, c.icon, ink, ta)
        Look.boldText(el, string.upper(tostring(c.label)), tx + o.iconW + o.iconGap, smallY, ink, ta, s.font, o.labelTrack, (not onFill) and 0.55 or nil)
        tx = tx + row.chipLead
    end
    if row.lead > 0 then
        local at = tx
        if string.sub(s.lead, 1, 1) == "[" then
            Look.actionGlyph(el, tx, cy, o.actionW - o.leadGap, ink, ta)
            at = tx + o.actionW - math.floor(o.leadGap / 2)
        end
        Look.boldText(el, s.lead, at, smallY, ink, ta, s.font, 0, (not onFill) and 0.55 or nil)
        tx = tx + row.lead
    end
    local blockH = #row.lines * o.lineH - 2
    local ty = y + math.floor((h - blockH) / 2)
    for index, line in ipairs(row.lines) do
        if onFill then Kit.text(el, line, tx, ty + (index - 1) * o.lineH, ink, ta, s.font)
        else Look.shadeText(el, line, tx, ty + (index - 1) * o.lineH, ink, ta, s.font) end
    end
    local rx = x + row.rightX
    if s.check ~= nil and s.check.value ~= nil then
        local c = s.check
        local badge = onFill and hotP.text or (c.met == false and K.faint or K.optBadge)
        local r = math.floor(o.iconW / 2)
        Look.badge(el, rx + r, cy, o.iconW, c.met == false and "lock" or c.icon, badge, ta)
        if onFill then Kit.text(el, tostring(c.value), rx + o.iconW + o.iconGap, smallY, badge, ta, s.font)
        else Look.shadeText(el, tostring(c.value), rx + o.iconW + o.iconGap, smallY, badge, ta, s.font) end
    elseif s.glyph ~= nil then
        local c = s.glyph == "risky" and K.optRiskyText or K.amber
        if onFill then c = hotP.text end
        Look.triangle(el, rx + 5, cy, c, 0.95 * ta)
    end
    if s.hold ~= nil and s.hold > 0 then
        Kit.rect(el, x, y + h - 2, math.floor(row.fillW * math.min(1, s.hold)), 2, K.optLight, a)
    end
    if s.flash ~= nil and s.flash > 0 then Look.cutBR(el, x, y, row.fillW, h, s.cut, K.optLight, 0.35 * s.flash * a) end
end

function Look.guide(el, geo, x, y, a)
    local T = ProjectALife.UI2Theme
    local K = T.skin("talk")
    ProjectALife.UI2Kit.rect(el, x - Look.guideW, y, Look.guideW, geo.rowsH, K.optSelect, Look.guideAlpha * a)
end

function Look.thumb(el, geo, x, y, slots, total, first, a)
    local T = ProjectALife.UI2Theme
    local K = T.skin("talk")
    if total <= slots or Look.thumbAlpha <= Look.guideAlpha then return end
    local size = math.max(12, math.floor(geo.rowsH * slots / total))
    local at = math.floor((geo.rowsH - size) * (first - 1) / math.max(1, total - slots))
    ProjectALife.UI2Kit.rect(el, x - Look.guideW, y + at, Look.guideW, size, K.optSelect, Look.thumbAlpha * a)
end

function Look.shadeText(el, str, x, y, c, a, font)
    local f = ProjectALife.UI2Kit.f(font)
    el:drawText(str, x + 1, y + 1, 0, 0, 0, 0.7 * a, f)
    el:drawText(str, x, y, c.r, c.g, c.b, a, f)
end

Look.chip = ProjectALife.UI2Chrome.tab

function Look.subtitleSize(name, lines, font)
    local Kit = ProjectALife.UI2Kit
    local nameW = Look.boldWidth(font, (string.gsub(name, "%s+$", ""))) + math.max(8, math.floor(Kit.fontH(font) * 0.35))
    local widest = 0
    for _, line in ipairs(lines) do widest = math.max(widest, Kit.measure(font, line)) end
    local lineH = Kit.fontH(font) + 3
    return nameW + widest + 24, #lines * lineH + 10, nameW, lineH
end

function Look.subtitle(el, x, y, name, nameColor, lines, shown, alpha, font, bgAlpha)
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local w, h, nameW, lineH = Look.subtitleSize(name, lines, font)
    local spread = math.max(24, math.floor(Kit.fontH(font) * 2.2))
    for i = 0, Look.bandRings - 1 do
        local inset = math.floor(i * spread / Look.bandRings)
        Kit.rect(el, x - spread + inset, y - math.floor(spread / 3) + math.floor(inset / 2), w + (spread - inset) * 2, h + (math.floor(spread / 3) - math.floor(inset / 2)) * 2, K.black, Look.bandRing * alpha)
    end
    Kit.rect(el, x, y, w, h, K.optSubBg, bgAlpha * alpha)
    Look.boldText(el, (string.gsub(name, "%s+$", "")), x + 10, y + 5, nameColor, alpha, font, 0, 0.7)
    local remaining = shown
    for index, line in ipairs(lines) do
        if remaining <= 0 then break end
        Kit.shadow(el, Kit.cut(line, remaining), x + 10 + nameW, y + 5 + (index - 1) * lineH, K.optSubText, alpha, font)
        remaining = remaining - #line - 1
    end
    return w, h
end

return Look
