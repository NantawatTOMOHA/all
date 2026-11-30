require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local Paint = { openMs = 320, rowMs = 280, staggerMs = 40, lift = 10, textures = {} }
ProjectALife.UI2StartPickPaint = Paint

function Paint.px(value)
    return ProjectALife.UI2Chrome.px(value)
end

function Paint.texture(path)
    local cached = Paint.textures[path]
    if cached == nil and type(getTexture) == "function" then
        cached = getTexture(path) or false
        Paint.textures[path] = cached
    end
    return cached or nil
end

function Paint.quoteLines(entry, card, inner)
    local Kit = ProjectALife.UI2Kit
    entry.quote = Kit.wrap(UIFont.Small, "\"" .. card.quote .. "\"", inner)
    entry.by = Kit.fit(UIFont.Small, card.by or "", inner)
end

function Paint.centered(el, str, x, w, y, c, a, font)
    local Kit = ProjectALife.UI2Kit
    Kit.text(el, str, x + math.floor((w - Kit.measure(font, str)) / 2), y, c, a, font)
end

function Paint.layout(sw, sh, step, labels, safe)
    local Kit, Ch, px = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, Paint.px
    local T = ProjectALife.UI2Theme
    local K = T.skin("startpick")
    local L = { sw = sw, sh = sh, step = step, labels = labels, cards = {}, safe = safe or { l = 0, t = 0, r = 0, b = 0 } }
    local wide = safe ~= nil and safe.on == true
    local small, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local margin, gap = px(48), px(16)
    if wide then margin = math.max(margin, math.floor(sw * 0.04)) end
    local marginL, marginR = margin + L.safe.l, margin + L.safe.r
    L.small, L.med, L.large, L.pad = small, med, large, px(14)
    L.eyebrowY = math.max(math.floor(sh * 0.055), wide and L.safe.t + px(24) or 0)
    L.titleY = L.eyebrowY + small + px(6)
    L.subY = L.titleY + large + px(4)
    local top = L.subY + med + px(16)
    L.btnH = math.max(px(30), small + px(14))
    L.footY = sh - px(34) - L.btnH - L.safe.b
    L.hintY = L.footY - ((labels.hint ~= nil and labels.hint ~= "") and small + px(12) or px(10))
    local avail = L.hintY - top - px(14) - px(Paint.lift)
    if wide then avail = math.max(avail, px(180)) end
    local content = sw - marginL - marginR
    local cw = math.floor((content - gap * 3) / 4)
    local ch = math.floor(cw * 1.5)
    if ch > avail then ch = avail; cw = math.floor(ch / 1.5) end
    L.cw, L.ch, L.gap, L.margin, L.marginR = cw, ch, gap, marginL, marginR
    local total = cw * 4 + gap * 3
    L.cardX = marginL + math.floor((content - total) / 2)
    L.cardY = top + px(Paint.lift) + math.floor((avail - ch) / 2)
    local inner = cw - L.pad * 2
    L.inner = inner
    local textH = 0
    for index, card in ipairs(step.cards) do
        local tag = card.tag ~= nil and Kit.wrap(UIFont.Small, card.tag, inner) or {}
        local desc = Kit.wrap(UIFont.Small, card.desc, inner)
        local entry = { x = L.cardX + (index - 1) * (cw + gap), y = L.cardY, tag = tag, desc = desc, bullets = {} }
        if card.quote ~= nil then Paint.quoteLines(entry, card, inner) end
        for b, line in ipairs(card.bullets) do entry.bullets[b] = Kit.fit(UIFont.Small, line, inner - px(14)) end
        entry.name = Ch.capsFit(UIFont.Medium, card.name, Ch.track(1), inner - px(8))
        entry.title = card.danger > 0 and T.mix(K.text, K.red, card.danger * 0.75) or K.text
        local h = med + px(6) + #tag * (small + 2) + px(6) + #desc * (small + 2) + px(8) + #entry.bullets * (small + px(5))
        if entry.quote ~= nil then h = h + px(16) + (#entry.quote + 1) * (small + 2) end
        if card.raid ~= nil then entry.raid = Kit.fit(UIFont.Small, card.raid, inner); h = h + px(10) + small + 2 end
        if h > textH then textH = h end
        L.cards[index] = entry
    end
    L.textH = textH
    L.plateY = ch - textH - L.pad * 2
    L.back = { w = Ch.buttonWidth(labels.back, UIFont.Small, L.btnH), h = L.btnH, y = L.footY, x = marginL }
    L.skip = { w = Ch.buttonWidth(labels.skip, UIFont.Small, L.btnH), h = L.btnH, y = L.footY }
    L.next = { w = Ch.buttonWidth(labels.next, UIFont.Small, L.btnH) + px(24), h = L.btnH, y = L.footY }
    L.next.x = sw - marginR - L.next.w
    L.skip.x = L.next.x - px(14) - L.skip.w
    return L
end

function Paint.inside(box, x, y)
    return box ~= nil and x >= box.x and x <= box.x + box.w and y >= box.y and y <= box.y + box.h
end

function Paint.hit(L, x, y)
    if L == nil or x == nil then return nil end
    for index, entry in ipairs(L.cards) do
        if x >= entry.x and x <= entry.x + L.cw and y >= entry.y - Paint.px(Paint.lift) and y <= entry.y + L.ch then return "card", index end
    end
    if Paint.inside(L.back, x, y) then return "back" end
    if Paint.inside(L.skip, x, y) then return "skip" end
    if Paint.inside(L.next, x, y) then return "next" end
    return nil
end

function Paint.fade(st, now, order)
    if ProjectALife.UI2Prefs.calm() then return 1 end
    local t = (now - st.openedAt - order * Paint.staggerMs) / Paint.rowMs
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t
end

function Paint.centeredBody(el, L, entry, card, x, ty, on, textA)
    local Kit, Ch, px = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, Paint.px
    local K = ProjectALife.UI2Theme.skin("startpick")
    local w = L.cw
    local nameW = Ch.boldWidth(UIFont.Medium, entry.name, Ch.track(1))
    Ch.boldText(el, entry.name, x + math.floor((w - nameW) / 2), ty, entry.title, textA, UIFont.Medium, Ch.track(1), 0.5)
    ty = ty + L.med + px(8)
    for _, line in ipairs(entry.desc) do
        Paint.centered(el, line, x, w, ty, K.text, 0.9 * textA, UIFont.Small)
        ty = ty + L.small + 2
    end
    ty = ty + px(8)
    Kit.diamond(el, x + math.floor(w / 2), ty, 2, on and K.optSelect or K.faint, textA)
    ty = ty + px(8)
    for _, line in ipairs(entry.quote) do
        Paint.centered(el, line, x, w, ty, K.dim, 0.85 * textA, UIFont.Small)
        ty = ty + L.small + 2
    end
    Paint.centered(el, entry.by, x, w, ty, K.faint, textA, UIFont.Small)
    if entry.raid ~= nil then
        ty = ty + L.small + px(10)
        Paint.centered(el, entry.raid, x, w, ty, on and K.optSelect or K.dim, textA, UIFont.Small)
    end
end

function Paint.plainBody(el, L, entry, x, ty, on, textA)
    local Kit, Ch, px = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, Paint.px
    local K = ProjectALife.UI2Theme.skin("startpick")
    local pad = L.pad
    Ch.boldText(el, entry.name, x + pad, ty, entry.title, textA, UIFont.Medium, Ch.track(1), 0.5)
    ty = ty + L.med + px(6)
    for _, line in ipairs(entry.tag) do
        Kit.text(el, line, x + pad, ty, on and K.optCyan or K.dim, textA, UIFont.Small)
        ty = ty + L.small + 2
    end
    ty = ty + px(6)
    for _, line in ipairs(entry.desc) do
        Kit.text(el, line, x + pad, ty, K.text, 0.85 * textA, UIFont.Small)
        ty = ty + L.small + 2
    end
    ty = ty + px(8)
    for _, line in ipairs(entry.bullets) do
        Kit.diamond(el, x + pad + 2, ty + math.floor(L.small / 2), 2, on and K.optSelect or K.faint, textA)
        Kit.text(el, line, x + pad + px(12), ty, K.dim, textA, UIFont.Small)
        ty = ty + L.small + px(5)
    end
end

function Paint.card(el, L, st, index, a)
    local Kit, Ch, px = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, Paint.px
    local T = ProjectALife.UI2Theme
    local K = T.skin("startpick")
    local card, entry = L.step.cards[index], L.cards[index]
    local on = st.index == index
    local anim = st.anim
    local lift = Kit.anim(anim, "lift" .. index, on and px(Paint.lift) or 0, 0.8)
    local dim = Kit.anim(anim, "dim" .. index, on and 1 or 0.5, 0.82)
    local x, y, w, h = entry.x, entry.y - math.floor(lift), L.cw, L.ch
    local texture = Paint.texture(card.image)
    if on then Ch.halo(el, x, y, w, h, px(14), a) end
    Kit.rect(el, x, y, w, h, K.black, 0.9 * a)
    if texture ~= nil then el:drawTextureScaled(texture, x, y, w, h, a, dim, dim, dim) end
    local pad, plate = L.pad, y + L.plateY
    for band = 1, 4 do
        Kit.rect(el, x, plate - band * px(5), w, px(5), K.black, (0.16 * (5 - band)) * a)
    end
    Kit.rect(el, x, plate, w, h - L.plateY, K.black, (on and 0.78 or 0.84) * a)
    local ty = plate + pad
    local textA = (on and 1 or 0.7) * a
    if card.centered then
        Paint.centeredBody(el, L, entry, card, x, ty, on, textA)
    else
        Paint.plainBody(el, L, entry, x, ty, on, textA)
    end
    for pip = 1, 4 do
        local filled = pip <= card.tier
        Kit.diamond(el, x + w - pad - (4 - pip) * px(12) - 3, y + pad + 4, 3,
            filled and (on and K.optSelect or K.dim) or K.faint, (filled and 0.95 or 0.4) * a)
    end
    if card.default then Ch.badge(el, x + pad, y + pad - 2, L.small + px(6), L.step.defaultLabel, K.optCyan, a, UIFont.Small) end
    if on then
        Ch.frameBR(el, x, y, w, h, px(10), K.optSelect, a)
        Ch.frameBR(el, x + 1, y + 1, w - 2, h - 2, px(10), K.optSelect, 0.7 * a)
    else
        Ch.frameBR(el, x, y, w, h, px(10), K.line, 0.7 * a)
    end
end

function Paint.draw(self)
    local st = ProjectALife.UI2StartPick.state
    local L = st ~= nil and st.layout or nil
    if st == nil or L == nil then return end
    local Kit, Ch, px = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, Paint.px
    local T = ProjectALife.UI2Theme
    local K = T.skin("startpick")
    local _, now = Kit.tick(st.anim)
    local a = Paint.fade(st, now, 0)
    local sw, sh = L.sw, L.sh
    Kit.rect(self, 0, 0, sw, sh, K.optPlate, 0.96)
    for index, card in ipairs(L.step.cards) do
        local texture = Paint.texture(card.image)
        local weight = Kit.anim(st.anim, "bg" .. index, st.index == index and 1 or 0, 0.9)
        if texture ~= nil and weight > 0.01 then self:drawTextureScaled(texture, 0, 0, sw, sh, 0.2 * weight * a, 1, 1, 1) end
    end
    Kit.rect(self, 0, 0, sw, sh, K.black, 0.45)
    Kit.vignette(self, sw, sh, K.black, 1)
    Ch.boldText(self, string.upper(L.step.eyebrow), L.margin, L.eyebrowY, K.optCyan, a, UIFont.Small, Ch.track(1))
    Kit.rect(self, L.margin, L.eyebrowY - px(8), px(64), 2, K.optSelect, a)
    Ch.softText(self, string.upper(L.step.title), L.margin, L.titleY, K.optLight, a, UIFont.Large)
    Kit.text(self, L.step.sub, L.margin, L.subY, K.dim, a, UIFont.Medium)
    for index = 1, 2 do
        local current = index == st.stepIndex
        Ch.cutBR(self, sw - L.marginR - (3 - index) * px(34), L.eyebrowY, px(28), 4, 2, current and K.optSelect or K.faint, current and a or 0.5 * a)
    end
    for index = 1, 4 do
        local ca = a * Paint.fade(st, now, index)
        if ca > 0.01 then Paint.card(self, L, st, index, ca) end
    end
    local labels = L.labels
    local hot = st.hot
    Ch.button(self, L.back.x, L.back.y, L.back.w, L.back.h, labels.back, nil, hot == "back", a, UIFont.Small)
    Ch.button(self, L.skip.x, L.skip.y, L.skip.w, L.skip.h, labels.skip, nil, hot == "skip", a, UIFont.Small)
    Ch.button(self, L.next.x, L.next.y, L.next.w, L.next.h, labels.next, "primary", hot == "next", a, UIFont.Small)
    if labels.hint ~= nil and labels.hint ~= "" then Kit.text(self, labels.hint, L.margin, L.hintY, K.faint, a, UIFont.Small) end
end

function Paint.size(self)
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local moved = ProjectALife.UI2StartPick.lab("spstart3_safe_layout") and (self.x ~= 0 or self.y ~= 0)
    if self.width ~= sw or self.height ~= sh or moved then
        self:setX(0); self:setY(0); self:setWidth(sw); self:setHeight(sh)
    end
    return sw, sh
end

return Paint
