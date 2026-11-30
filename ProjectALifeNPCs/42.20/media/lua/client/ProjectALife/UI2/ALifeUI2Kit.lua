require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/Core/ALifeHandlers"

ProjectALife = ProjectALife or {}

local Kit = { widths = {}, widthCount = 0, fontHeights = {} }
ProjectALife.UI2Kit = Kit
Kit.T = ProjectALife.UI2Theme

function Kit.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Kit.ease(current, target, rate, dtMs)
    if current == nil then return target end
    local keep = math.max(0, math.min(1, rate or 0.85)) ^ (math.max(0, dtMs or 16) / 16)
    local value = target + (current - target) * keep
    if math.abs(value - target) < 0.0005 then return target end
    return value
end

function Kit.tick(store)
    local now = Kit.now()
    local dt = store.lastMs ~= nil and math.min(100, now - store.lastMs) or 16
    store.lastMs = now
    store.dt = dt
    return dt, now
end

function Kit.anim(store, key, target, rate, from)
    if store[key] == nil and from ~= nil then store[key] = from end
    local value = Kit.ease(store[key], target, rate, store.dt or 16)
    store[key] = value
    return value
end

function Kit.f(font)
    font = font or UIFont.Small
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.font) == "function" then return ui.font(font) end
    return font
end

function Kit.fontH(font)
    font = Kit.f(font)
    local cached = Kit.fontHeights[font]
    if cached == nil then
        cached = getTextManager():getFontHeight(font)
        Kit.fontHeights[font] = cached
    end
    return cached
end

function Kit.measure(font, str)
    if str == nil or str == "" then return 0 end
    font = Kit.f(font)
    local key = tostring(font) .. "|" .. str
    local width = Kit.widths[key]
    if width == nil then
        width = getTextManager():MeasureStringX(font, str)
        if Kit.widthCount > 2000 then Kit.widths, Kit.widthCount = {}, 0 end
        Kit.widths[key], Kit.widthCount = width, Kit.widthCount + 1
    end
    return width
end

function Kit.wrap(font, str, maxWidth)
    local lines, current = {}, ""
    for word in string.gmatch(tostring(str or ""), "%S+") do
        local candidate = current == "" and word or (current .. " " .. word)
        if current ~= "" and Kit.measure(font, candidate) > maxWidth then
            lines[#lines + 1] = current
            current = word
        else
            current = candidate
        end
    end
    if current ~= "" then lines[#lines + 1] = current end
    return lines
end

function Kit.fit(font, str, maxWidth)
    str = tostring(str or "")
    if Kit.measure(font, str) <= maxWidth then return str end
    local count = #str
    while count > 1 and Kit.measure(font, string.sub(str, 1, count) .. "...") > maxWidth do count = count - 1 end
    return string.sub(str, 1, count) .. "..."
end

function Kit.rect(el, x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    el:drawRect(x, y, w, h, a, c.r, c.g, c.b)
end

function Kit.frame(el, x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    el:drawRectBorder(x, y, w, h, a, c.r, c.g, c.b)
end

function Kit.text(el, str, x, y, c, a, font)
    el:drawText(str, x, y, c.r, c.g, c.b, a, Kit.f(font))
end

function Kit.shadow(el, str, x, y, c, a, font)
    font = Kit.f(font)
    el:drawText(str, x + 1, y + 1, 0, 0, 0, Kit.T.shadeAlpha(a * 0.85), font)
    el:drawText(str, x, y, c.r, c.g, c.b, a, font)
end

function Kit.shadowCentre(el, str, x, y, c, a, font)
    font = Kit.f(font)
    el:drawTextCentre(str, x + 1, y + 1, 0, 0, 0, Kit.T.shadeAlpha(a * 0.85), font)
    el:drawTextCentre(str, x, y, c.r, c.g, c.b, a, font)
end

function Kit.textRight(el, str, x, y, c, a, font)
    el:drawTextRight(str, x, y, c.r, c.g, c.b, a, Kit.f(font))
end

function Kit.glass(el, x, y, w, h, alpha, edge)
    local T = Kit.T
    T.refresh()
    local K = T.skin("chrome")
    alpha = alpha or T.alpha.panel
    Kit.rect(el, x, y, w, h, K.ink, alpha)
    Kit.frame(el, x, y, w, h, edge or K.line, math.min(1, alpha * 1.1))
end

function Kit.corners(el, x, y, w, h, len, c, a)
    local t = 1
    Kit.rect(el, x, y, len, t, c, a); Kit.rect(el, x, y, t, len, c, a)
    Kit.rect(el, x + w - len, y, len, t, c, a); Kit.rect(el, x + w - t, y, t, len, c, a)
    Kit.rect(el, x, y + h - t, len, t, c, a); Kit.rect(el, x, y + h - len, t, len, c, a)
    Kit.rect(el, x + w - len, y + h - t, len, t, c, a); Kit.rect(el, x + w - t, y + h - len, t, len, c, a)
end

function Kit.bar(el, store, key, x, y, w, h, value, c, opts)
    local T = Kit.T
    local K = T.skin("chrome")
    opts = opts or {}
    value = math.max(0, math.min(1, tonumber(value) or 0))
    local shown = Kit.anim(store, key, value, opts.rate or 0.82)
    local ghostKey = key .. ":g"
    local ghost = store[ghostKey] or shown
    if shown >= ghost then ghost = shown else ghost = Kit.ease(ghost, shown, 0.95, store.dt or 16) end
    store[ghostKey] = ghost
    Kit.rect(el, x, y, w, h, K.black, 0.55)
    if ghost > shown then
        Kit.rect(el, x + math.floor(w * shown), y, math.floor(w * (ghost - shown)), h, K.text, 0.35)
    end
    local fill = math.floor(w * shown)
    Kit.rect(el, x, y, fill, h, c, 0.92)
    if opts.sweep == true and fill > 6 then
        local phase = (Kit.now() % 2400) / 2400
        local sx = x + math.floor(fill * phase)
        Kit.rect(el, sx, y, math.min(6, x + fill - sx), h, K.text, 0.22)
    end
    if opts.ticks then
        for index = 1, opts.ticks - 1 do Kit.rect(el, x + math.floor(w * index / opts.ticks), y, 1, h, K.black, 0.6) end
    end
    Kit.frame(el, x, y, w, h, K.line, 0.7)
    return shown
end

function Kit.bipolar(el, store, key, x, y, w, h, value, opts)
    local T = Kit.T
    local K = T.skin("chrome")
    value = math.max(-100, math.min(100, tonumber(value) or 0))
    local shown = Kit.anim(store, key, value, (opts and opts.rate) or 0.86)
    Kit.rect(el, x, y, w, h, K.black, 0.55)
    local half = math.floor(w / 2)
    local size = math.floor(half * math.abs(shown) / 100)
    local c = shown >= 0 and T.mix(K.hair, K.green, shown / 60) or T.mix(K.hair, K.red, -shown / 60)
    if shown >= 0 then Kit.rect(el, x + half, y, size, h, c, 0.92) else Kit.rect(el, x + half - size, y, size, h, c, 0.92) end
    Kit.rect(el, x + half, y - 2, 1, h + 4, K.text, 0.85)
    Kit.frame(el, x, y, w, h, K.line, 0.7)
    return shown, c
end

function Kit.chipWidth(label, font)
    return Kit.measure(font or UIFont.Small, label) + 12
end

function Kit.chip(el, x, y, h, label, c, font, alpha)
    font = font or UIFont.Small
    alpha = alpha or 1
    local w = Kit.chipWidth(label, font)
    Kit.rect(el, x, y, w, h, c, 0.14 * alpha)
    Kit.frame(el, x, y, w, h, c, 0.75 * alpha)
    Kit.text(el, label, x + 6, y + math.floor((h - Kit.fontH(font)) / 2), c, alpha, font)
    return w
end

function Kit.keycap(el, x, y, label, c, alpha)
    local T = Kit.T
    local K = T.skin("chrome")
    local font = UIFont.Small
    local h = Kit.fontH(font) + 4
    local w = math.max(h, Kit.measure(font, label) + 10)
    Kit.rect(el, x, y, w, h, K.ink, 0.8 * (alpha or 1))
    Kit.frame(el, x, y, w, h, c or K.accent, 0.9 * (alpha or 1))
    el:drawTextCentre(label, x + math.floor(w / 2), y + 2, (c or K.accent).r, (c or K.accent).g, (c or K.accent).b, alpha or 1, Kit.f(font))
    return w, h
end

Kit.vignetteBands = 6

function Kit.vignette(el, w, h, c, strength)
    if strength <= 0.01 then return end
    local bands = Kit.vignetteBands
    local step = math.max(1, math.floor(math.min(w, h) * 0.16 / bands))
    for index = 0, bands - 1 do
        local a = strength * 0.24 * ((bands - index) / bands) ^ 2
        local o = index * step
        Kit.rect(el, o, o, w - o * 2, step, c, a)
        Kit.rect(el, o, h - o - step, w - o * 2, step, c, a)
        Kit.rect(el, o, o + step, step, h - o * 2 - step * 2, c, a)
        Kit.rect(el, w - o - step, o + step, step, h - o * 2 - step * 2, c, a)
    end
end

function Kit.pulse(periodMs)
    local prefs = ProjectALife.UI2Prefs
    if prefs ~= nil and prefs.calm() then return 0.75 end
    return 0.5 + 0.5 * math.sin((Kit.now() % periodMs) / periodMs * math.pi * 2)
end

Kit.insetCache = {}

function Kit.insets(r)
    local cached = Kit.insetCache[r]
    if cached ~= nil then return cached end
    cached = {}
    for row = 1, r do
        local dy = r - row + 0.5
        cached[row] = r - math.floor(math.sqrt(math.max(0, r * r - dy * dy)) + 0.5)
    end
    Kit.insetCache[r] = cached
    return cached
end

function Kit.roundFill(el, x, y, w, h, r, c, a)
    r = math.min(r, Kit.T.radius, math.floor(h / 2), math.floor(w / 2))
    if r <= 1 then Kit.rect(el, x, y, w, h, c, a); return end
    local ins = Kit.insets(r)
    for row = 1, r do
        local i = ins[row]
        Kit.rect(el, x + i, y + row - 1, w - i * 2, 1, c, a)
        Kit.rect(el, x + i, y + h - row, w - i * 2, 1, c, a)
    end
    Kit.rect(el, x, y + r, w, h - r * 2, c, a)
end

function Kit.roundFrame(el, x, y, w, h, r, c, a)
    r = math.min(r, Kit.T.radius, math.floor(h / 2), math.floor(w / 2))
    if r <= 1 then Kit.frame(el, x, y, w, h, c, a); return end
    local ins = Kit.insets(r)
    Kit.rect(el, x + ins[1], y, w - ins[1] * 2, 1, c, a)
    Kit.rect(el, x + ins[1], y + h - 1, w - ins[1] * 2, 1, c, a)
    for row = 2, r do
        local i = ins[row]
        local run = math.max(1, ins[row - 1] - i)
        Kit.rect(el, x + i, y + row - 1, run, 1, c, a)
        Kit.rect(el, x + w - i - run, y + row - 1, run, 1, c, a)
        Kit.rect(el, x + i, y + h - row, run, 1, c, a)
        Kit.rect(el, x + w - i - run, y + h - row, run, 1, c, a)
    end
    Kit.rect(el, x, y + r, 1, h - r * 2, c, a)
    Kit.rect(el, x + w - 1, y + r, 1, h - r * 2, c, a)
end

function Kit.tagWidth(label)
    return Kit.measure(UIFont.Small, ProjectALife.UI2Theme.caseText(label)) + 12
end

function Kit.tag(el, x, y, h, label, c, a)
    local text = ProjectALife.UI2Theme.caseText(label)
    local w = Kit.tagWidth(label)
    Kit.rect(el, x, y, w, h, c, 0.12 * a)
    Kit.frame(el, x, y, w, h, c, 0.7 * a)
    el:drawTextCentre(text, x + math.floor(w / 2), y + math.floor((h - Kit.fontH(UIFont.Small)) / 2), c.r, c.g, c.b, a, Kit.f(UIFont.Small))
    return w
end

function Kit.cutFill(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, math.floor(h / 2), math.floor(w / 2)))
    if cut == 0 then Kit.rect(el, x, y, w, h, c, a); return end
    for i = 0, cut - 1 do
        Kit.rect(el, x, y + i, w - (cut - i), 1, c, a)
        Kit.rect(el, x + (cut - i), y + h - 1 - i, w - (cut - i), 1, c, a)
    end
    Kit.rect(el, x, y + cut, w, h - cut * 2, c, a)
end

function Kit.cutFrame(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, math.floor(h / 2), math.floor(w / 2)))
    if cut == 0 then Kit.frame(el, x, y, w, h, c, a); return end
    Kit.rect(el, x, y, w - cut, 1, c, a)
    Kit.rect(el, x + w - 1, y + cut, 1, h - cut, c, a)
    Kit.rect(el, x + cut, y + h - 1, w - cut, 1, c, a)
    Kit.rect(el, x, y, 1, h - cut, c, a)
    for i = 0, cut - 1 do
        Kit.rect(el, x + w - cut + i, y + i, 1, 1, c, a)
        Kit.rect(el, x + i, y + h - cut + i, 1, 1, c, a)
    end
end

function Kit.diamond(el, cx, cy, r, c, a)
    for dy = -r, r do
        local half = r - math.abs(dy)
        Kit.rect(el, cx - half, cy + dy, half * 2 + 1, 1, c, a)
    end
end

function Kit.chevron(el, x, y, size, dir, c, a)
    for i = 0, size - 1 do
        local at = dir == "left" and (size - 1 - i) or i
        Kit.rect(el, x + at, y + i, 2, 1, c, a)
        Kit.rect(el, x + at, y + 2 * (size - 1) - i, 2, 1, c, a)
    end
    return size + 1, 2 * size - 1
end

function Kit.rule(el, x, y, w, c, a)
    Kit.rect(el, x, y, w, 1, c, a)
end

Kit.utf16Units = pcall(string.char, 256)

function Kit.isContinuation(str, at)
    local byte = string.byte(str, at)
    if byte == nil then return false end
    if Kit.utf16Units then return byte >= 56320 and byte <= 57343 end
    return byte >= 128 and byte < 192
end

function Kit.cut(str, count)
    if count >= #str then return str end
    while count > 0 and Kit.isContinuation(str, count + 1) do count = count - 1 end
    return string.sub(str, 1, count)
end

function Kit.typed(text, startMs, cps)
    local elapsed = Kit.now() - (startMs or 0)
    local budget = elapsed * (cps or 60) / 1000
    local count, cost = 0, 0
    local len = #text
    while count < len do
        local ch = string.sub(text, count + 1, count + 1)
        local step = 1
        if ch == "," then step = 4 elseif ch == "." or ch == "!" or ch == "?" then step = 8 end
        if cost + step > budget then break end
        cost = cost + step
        count = count + 1
    end
    return count, count >= len
end

function Kit.animated()
    local menu = ProjectALife.MenuPrefs
    if menu ~= nil and type(menu.textAnimated) == "function" then return menu.textAnimated() end
    return true
end

function Kit.hurt(store, player)
    if player == nil or type(player.getBodyDamage) ~= "function" then return false end
    local damage = player:getBodyDamage()
    if damage == nil or type(damage.getOverallBodyHealth) ~= "function" then return false end
    local health = damage:getOverallBodyHealth()
    if type(health) ~= "number" then return false end
    local last = store.health
    store.health = health
    store.drop = last ~= nil and last - health or 0
    return last ~= nil and health < last - 0.05
end

Kit.drain = { at = nil, kind = "" }
Kit.passive = { POISON = true, HUNGRY = true, SICK = true, BLEEDING = true, THIRST = true, INFECTION = true }
Kit.passiveMs, Kit.passiveFloor = 600, 0.3
Kit.hurtMetrics = { closed = 0, ignored = 0 }

function Kit.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Kit.hurtFilterOn()
    return Kit.rowOn("talk_hurt_filter")
end

function Kit.playerNum(character)
    if character ~= nil and type(character.getPlayerNum) == "function" then return character:getPlayerNum() end
    return nil
end

function Kit.noteDrain(character, kind)
    if not Kit.hurtFilterOn() and not Kit.rowOn("talk_close_why") then return end
    Kit.drain.at, Kit.drain.kind, Kit.drain.who = Kit.now(), tostring(kind or ""), Kit.playerNum(character)
end

function Kit.hurtNow(store, player)
    if not Kit.hurt(store, player) then return false end
    local drain = Kit.drain
    local mine = drain.who == nil or Kit.playerNum(player) == nil or drain.who == Kit.playerNum(player)
    if Kit.hurtFilterOn() and mine and drain.at ~= nil and Kit.passive[drain.kind] == true
            and Kit.now() - drain.at <= Kit.passiveMs and (store.drop or 0) < Kit.passiveFloor then
        Kit.hurtMetrics.ignored = Kit.hurtMetrics.ignored + 1
        store.ignored = drain.kind
        return false
    end
    Kit.hurtMetrics.closed = Kit.hurtMetrics.closed + 1
    return true
end

function Kit.hurtWhy(store)
    local drop = math.floor((tonumber(store.drop) or 0) * 100 + 0.5) / 100
    local age = Kit.drain.at ~= nil and (Kit.now() - Kit.drain.at) or -1
    return "hurt drop=" .. tostring(drop) .. " drain=" .. tostring(Kit.drain.kind) .. " drainAgeMs=" .. tostring(age)
end

if ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
    ProjectALife.Handlers.add("OnPlayerGetDamage", "ALifeUI2Kit.noteDrain", Kit.noteDrain)
elseif type(Events) == "table" and Events.OnPlayerGetDamage ~= nil and type(Events.OnPlayerGetDamage.Add) == "function" then
    Events.OnPlayerGetDamage.Add(Kit.noteDrain)
end

return Kit
