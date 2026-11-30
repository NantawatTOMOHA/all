require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local Bub = {
    cache = {}, cacheCount = 0, cacheMax = 48,
    memo = {}, memoCount = 0, memoMax = 64, memoMs = 1500,
    popMs = 120, popGrow = 0.04, popRoom = 0.2,
    fadeInMs = 150, fadeOutMs = 250,
    cps = 75,
    shout = { maxChars = 32, popMs = 100, popGrow = 0.2, fadeInMs = 100, fadeOutMs = 200, holdBaseMs = 900, holdPerCharMs = 55, holdMinMs = 1600, holdMaxMs = 3200, thick = 2 },
    stances = { friendly = "friendly", allied = "friendly", careful = "wary", hostile = "hostile", neutral = "neutral" },
    panicWords = { "help", "please", "no no", "don't shoot", "dont shoot", "oh god", "aah", "argh", "run" },
}
ProjectALife.UI2Bubble = Bub

local Kit, Chrome = ProjectALife.UI2Kit, ProjectALife.UI2Chrome

function Bub.tone(name)
    local c = ProjectALife.UI2Theme.skin("talk")
    if name == "friendly" then return c.optSelect end
    if name == "wary" then return c.amber end
    if name == "hostile" then return c.optRisky end
    if name == "companion" then return c.optTeal end
    if name == "neutral" then return c.optCream end
    return nil
end

function Bub.readTone(record, player)
    if type(record) ~= "table" then return nil end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.entry) == "function" then
        local ok, entry = pcall(companions.entry, record)
        if ok and entry ~= nil then return "companion" end
    end
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return nil end
    local ok, stance = pcall(relations.playerStance, record, player)
    if ok and type(stance) == "string" then return Bub.stances[stance] end
    return nil
end

function Bub.toneOf(uid, record, player)
    local key = tostring(uid or "")
    if key == "" then return nil end
    local now = Kit.now()
    local memo = Bub.memo[key]
    if memo ~= nil and now - memo.at < Bub.memoMs then return memo.tone end
    local tone = Bub.readTone(record, player)
    if memo == nil then
        if Bub.memoCount >= Bub.memoMax then Bub.memo, Bub.memoCount = {}, 0 end
        memo = {}
        Bub.memo[key] = memo
        Bub.memoCount = Bub.memoCount + 1
    end
    memo.at, memo.tone = now, tone
    return tone
end

function Bub.lift(r, g, b, amount)
    return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

function Bub.fonts(size, height, ambient)
    local ladder = { UIFont.Small, UIFont.Medium, UIFont.Large, UIFont.Massive or UIFont.Large }
    local step = height >= 1750 and 1 or 0
    local text = math.min(3, size + 1 + step)
    local name = math.min(3, (size >= 2 and 2 or 1) + step)
    if ambient then text = math.max(1, text - 1) end
    return ladder[name], ladder[text], ladder[math.min(4, text + 1)]
end

function Bub.lines(text, font, width, measure)
    local key = tostring(font) .. "|" .. tostring(width) .. "|" .. text
    local cached = Bub.cache[key]
    if cached ~= nil then return cached end
    local lines = ProjectALife.SpeechBubbleLayout.balanced(text, width, measure)
    if Bub.cacheCount >= Bub.cacheMax then Bub.cache, Bub.cacheCount = {}, 0 end
    Bub.cache[key] = lines
    Bub.cacheCount = Bub.cacheCount + 1
    return lines
end

function Bub.isShout(text, kind)
    if kind == "ambient" or type(text) ~= "string" then return false end
    if #text < 2 or #text > Bub.shout.maxChars then return false end
    if string.find(text, "%l") ~= nil then return false end
    return string.find(text, "%u%u") ~= nil
end

function Bub.intent(text, kind, tone)
    if kind == "pain" then return "panic" end
    local low = string.lower(text)
    for index = 1, #Bub.panicWords do
        if string.find(low, Bub.panicWords[index], 1, true) ~= nil then return "panic" end
    end
    if tone == "hostile" then return "threat" end
    if tone == "friendly" or tone == "companion" then return "call" end
    return "warning"
end

function Bub.intentColor(intent)
    local c = ProjectALife.UI2Theme.skin("talk")
    if intent == "threat" then return c.optRisky end
    if intent == "call" then return c.optSelect end
    if intent == "panic" then return c.optPanic end
    return c.amber
end

function Bub.shape(e, manager, font, intent)
    local s = Bub.shout
    local color = Bub.intentColor(intent)
    local text = string.upper(e.text)
    local thick = e.factor >= 1.6 and s.thick + 1 or s.thick
    e.shout, e.shoutText, e.shoutFont, e.shoutThick = intent, text, font, thick
    e.shoutColor = { r = color.r, g = color.g, b = color.b }
    e.shoutW = manager:MeasureStringX(font, text) + 1
    e.shoutH = manager:getFontHeight(font)
    e.w = e.shoutW + thick * 2
    e.wHead, e.wPin = e.w, e.w
    e.h = e.shoutH + thick * 2
    e.tail = math.max(1, math.floor(6 * e.factor + 0.5))
    local hold = math.max(s.holdMinMs, math.min(s.holdMaxMs, s.holdBaseMs + #text * s.holdPerCharMs))
    e.pageMs = { hold }
    e.totalMs = hold
    e.endMs = e.startMs + hold
    e.fadeInMs, e.fadeOutMs = s.fadeInMs, s.fadeOutMs
    e.popMs, e.popGrow = s.popMs, s.popGrow
end

function Bub.calm()
    local prefs = ProjectALife.UI2Prefs
    return prefs ~= nil and type(prefs.calm) == "function" and prefs.calm() == true
end

function Bub.popAt(e, now)
    local ms = e.popMs or Bub.popMs
    local age = now - e.startMs
    if age >= ms or age < 0 or Bub.calm() then return 1 end
    local anim = ProjectALife.UI2TalkAnim
    local p = age / ms
    if anim ~= nil and type(anim.easeOut) == "function" then p = anim.easeOut(p) end
    return 1 + (e.popGrow or Bub.popGrow) * (1 - p)
end

function Bub.typingCps()
    if not Kit.animated() then return nil end
    local anim = ProjectALife.UI2TalkAnim
    local speed = 1
    if anim ~= nil and type(anim.speed) == "function" then speed = math.max(0.25, anim.speed()) end
    return Bub.cps / speed
end

function Bub.reveal(e)
    local page = e.page
    if (e.typedUpTo or 0) >= page then return nil end
    local cps = Bub.typingCps()
    if cps == nil then return nil end
    if e.textPages ~= e.pages then e.textPages, e.pageTexts, e.typedUpTo = e.pages, {}, 0 end
    local full = e.pageTexts[page]
    if full == nil then
        full = table.concat(e.pages[page], " ")
        e.pageTexts[page] = full
    end
    local at = e.startMs
    for index = 1, page - 1 do at = at + e.pageMs[index] end
    local count, done = Kit.typed(full, at, cps)
    if done then
        e.typedUpTo = page
        return nil
    end
    return count
end

function Bub.box(e)
    local x, y, w, h = e.x, e.y, e.w, e.h
    local pop = e.pop or 1
    if pop == 1 or e.mode ~= 1 then return x, y, w, h end
    local ax = x + w * 0.5
    if e.tipX ~= nil then ax = math.max(x, math.min(x + w, e.tipX)) end
    local nw, nh = math.floor(w * pop + 0.5), math.floor(h * pop + 0.5)
    return math.floor(ax - (ax - x) * pop), math.floor(y + h - nh), nw, nh
end

function Bub.cutOf(e)
    return math.min(8, e.radius)
end

function Bub.fill(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, h - 2, w - 2))
    if cut < 3 then
        Kit.rect(el, x, y, w, h, c, a)
        return
    end
    local step = math.floor(cut / 2)
    Kit.rect(el, x + cut, y, w - cut, step, c, a)
    Kit.rect(el, x + step, y + step, w - step, cut - step, c, a)
    Kit.rect(el, x, y + cut, w, h - cut, c, a)
end

function Bub.edge(el, x, y, w, h, cut, c, a)
    cut = math.max(0, math.min(cut, h - 2, w - 2))
    Kit.rect(el, x + cut, y, w - cut, 1, c, a)
    Kit.rect(el, x + w - 1, y + 1, 1, h - 1, c, a)
    Kit.rect(el, x, y + h - 1, w - 1, 1, c, a)
    Kit.rect(el, x, y + cut, 1, h - cut - 1, c, a)
end

function Bub.tailDraw(el, e, c, a)
    local length = e.tailLength
    if length == nil or length < 3 then return end
    local dir = e.baseY > e.y and 1 or -1
    local rows = math.min(length, math.max(e.tail, 6))
    local half = e.tailHalf
    local step = 2
    local i = 0
    while i < rows do
        local slice = math.min(step, rows - i)
        local reach = math.floor(half * (1 - i / rows) + 0.5)
        local top = dir == 1 and (e.baseY + i) or (e.baseY - i - slice)
        Kit.rect(el, e.baseX - reach, top, reach * 2 + 1, slice, c, a)
        i = i + step
    end
    if length - rows >= 2 then
        local top = dir == 1 and (e.baseY + rows) or (e.baseY - length)
        Kit.rect(el, e.baseX, top, 1, length - rows, c, a * 0.7)
    end
end

function Bub.nameDraw(el, e, x, y, alpha, hud)
    Chrome.boldText(el, hud and e.hudName or e.nameShown, x, y, e.nameColor, alpha, e.nameBase, nil)
end

function Bub.glyph(el, zoomed, str, x, y, zoom, r, g, b, a, font)
    if zoomed then
        el:drawTextZoomed(str, x, y, zoom, r, g, b, a, font)
    else
        el:drawText(str, x, y, r, g, b, a, font)
    end
end

function Bub.shoutDraw(el, e)
    local alpha = e.alpha
    if alpha <= 0.01 then return end
    local pop = e.pop or 1
    local zoomed = pop > 1.005 and type(el.drawTextZoomed) == "function"
    local zoom = zoomed and pop or 1
    local font, str, color = e.shoutFont, e.shoutText, e.shoutColor
    local t = e.shoutThick * zoom
    local tw, th = e.shoutW * zoom, e.shoutH * zoom
    local x = e.x + e.w * 0.5 - tw * 0.5
    local y = e.y + e.h - e.shoutThick - th
    local dark = alpha * 0.9
    Bub.glyph(el, zoomed, str, x - t, y - t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x, y - t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x + t, y - t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x - t, y, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x + t, y, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x - t, y + t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x, y + t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x + t, y + t, zoom, 0, 0, 0, dark, font)
    Bub.glyph(el, zoomed, str, x, y, zoom, color.r, color.g, color.b, alpha, font)
    Bub.glyph(el, zoomed, str, x + 1, y, zoom, color.r, color.g, color.b, alpha, font)
end

return Bub
