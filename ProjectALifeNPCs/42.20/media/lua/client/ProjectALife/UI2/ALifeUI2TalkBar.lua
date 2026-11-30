require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2TalkLook"

ProjectALife = ProjectALife or {}

local Bar = { widthShare = 0.206, height = 13, gap = 16, outline = 2, lastShare = 0.25, pulseHz = 2, pulseLow = 0.75, steps = 12 }
ProjectALife.UI2TalkBar = Bar

function Bar.enabled()
    local prefs = ProjectALife.UI2Prefs
    if prefs == nil or type(prefs.get) ~= "function" then return true end
    return prefs.get("talkBar") ~= "off"
end

function Bar.animated()
    local prefs = ProjectALife.UI2Prefs
    if prefs == nil or type(prefs.get) ~= "function" then return true end
    return prefs.get("textMode") ~= "static" and prefs.get("motion") ~= "reduced"
end

function Bar.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Bar.span(ask)
    if type(ask) ~= "table" then return nil end
    local startMs, endMs = tonumber(ask.at), tonumber(ask.untilMs)
    if startMs == nil or endMs == nil or endMs <= startMs then return nil end
    return { startMs = startMs, endMs = endMs }
end

function Bar.share(span, now)
    if span == nil then return 0 end
    local left = (span.endMs - now) / (span.endMs - span.startMs)
    if left < 0 then return 0 end
    if left > 1 then return 1 end
    return left
end

function Bar.pulse(share, now, animated)
    if animated == false or share > Bar.lastShare then return 1 end
    local wave = 0.5 + 0.5 * math.sin(now / 1000 * math.pi * 2 * Bar.pulseHz)
    return Bar.pulseLow + (1 - Bar.pulseLow) * wave
end

function Bar.seconds(span, now)
    return math.max(0, math.ceil((span.endMs - now) / 1000))
end

function Bar.size(sw, k)
    local Look = ProjectALife.UI2TalkLook
    return math.max(Look.s(180, k), math.floor(sw * Bar.widthShare)), Look.s(Bar.height, k), Look.s(Bar.gap, k)
end

function Bar.draw(el, ask, x, y, sw, k, a, font, now)
    if not Bar.enabled() then return false end
    local span = Bar.span(ask)
    if span == nil then return false end
    now = now or Bar.now()
    local share = Bar.share(span, now)
    if share <= 0 then return false end
    local Kit, Look, T = ProjectALife.UI2Kit, ProjectALife.UI2TalkLook, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local w, h, gap = Bar.size(sw, k)
    local top = y - gap - h
    local pulse = Bar.pulse(share, now, Bar.animated())
    local c1, c2 = K.optTimerA, K.optTimerB
    local line = math.max(1, Look.s(Bar.outline, k))
    local pad = line + 1
    local fillW = math.floor((w - pad * 2) * share)
    Kit.rect(el, x - 7, top - 7, w + 14, h + 14, c2, 0.05 * a)
    Kit.rect(el, x - 3, top - 3, w + 6, h + 6, c1, 0.09 * a)
    Kit.rect(el, x, top, w, h, K.black, 0.62 * a)
    for i = 0, Bar.steps - 1 do
        local x0 = math.floor((w - pad * 2) * i / Bar.steps)
        local x1 = math.min(fillW, math.floor((w - pad * 2) * (i + 1) / Bar.steps))
        if x1 > x0 then
            local mix = Look.mix(c1, c2, i / (Bar.steps - 1))
            Kit.rect(el, x + pad + x0, top + pad, x1 - x0, h - pad * 2, mix, 0.95 * a * pulse)
        end
    end
    local edge = c1
    Kit.rect(el, x, top, w, line, edge, a * pulse)
    Kit.rect(el, x, top + h - line, w, line, edge, a * pulse)
    Kit.rect(el, x, top, line, h, edge, a * pulse)
    Kit.rect(el, x + w - line, top, line, h, edge, a * pulse)
    local text = tostring(Bar.seconds(span, now))
    Kit.text(el, text, x + 1, top - Kit.fontH(font) - 1, K.dim, 0.7 * a, font)
    return true
end
