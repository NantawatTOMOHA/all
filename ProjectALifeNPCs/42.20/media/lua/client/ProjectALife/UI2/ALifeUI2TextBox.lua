require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local TB = { inMs = 240, outMs = 520, dropPx = 10, edge = 0.2, strips = 7, metrics = { boxes = 0 } }
ProjectALife.TextBox = TB

function TB.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_text") == true
end

function TB.moving()
    local prefs, kit = ProjectALife.UI2Prefs, ProjectALife.UI2Kit
    return prefs.calm() ~= true and kit.animated() == true
end

function TB.ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local k = 1 - t
    return 1 - k * k * k
end

function TB.fade(age, holdMs, inMs, outMs)
    inMs, outMs = inMs or TB.inMs, outMs or TB.outMs
    if not TB.moving() then
        inMs, outMs = math.min(inMs, 120), math.min(outMs, 160)
    end
    local alpha, lift = 1, 0
    if age < inMs then
        local e = TB.ease(age / inMs)
        alpha, lift = e, 1 - e
    end
    if age > holdMs then
        local e = TB.ease((age - holdMs) / outMs)
        alpha = math.min(alpha, 1 - e)
        lift = lift - e * 0.5
    end
    if alpha < 0 then alpha = 0 end
    return alpha, lift
end

function TB.drop(lift)
    if not TB.moving() then return 0 end
    return math.floor(lift * ProjectALife.TalkUi.px(TB.dropPx))
end

function TB.band(el, x, y, w, h, strength, a)
    if w <= 0 or h <= 0 or strength <= 0 or a <= 0 then return end
    local edge = math.max(4, math.min(math.floor(w * TB.edge), ProjectALife.TalkUi.px(40)))
    local n = TB.strips
    local step = math.max(1, math.floor(edge / n))
    for index = 0, n - 1 do
        local t = (index + 0.5) / n
        local k = strength * a * (0.5 - 0.5 * math.cos(t * math.pi))
        local off = index * step
        el:drawRect(x + off, y, step, h, k, 0, 0, 0)
        el:drawRect(x + w - off - step, y, step, h, k, 0, 0, 0)
    end
    local inner = w - 2 * step * n
    if inner > 0 then el:drawRect(x + step * n, y, inner, h, strength * a, 0, 0, 0) end
    local soft = math.max(1, math.floor(h * 0.12))
    el:drawRect(x + step * n, y, math.max(0, inner), soft, strength * a * 0.3, 0, 0, 0)
    el:drawRect(x + step * n, y + h - soft, math.max(0, inner), soft, strength * a * 0.3, 0, 0, 0)
end

function TB.accent(el, x, y, w, h, r, g, b, a)
    if h <= 0 or a <= 0 then return end
    local cap = math.max(1, math.floor(h * 0.18))
    el:drawRect(x, y + cap, 2, h - cap * 2, a * 0.95, r, g, b)
    el:drawRect(x, y, 2, cap, a * 0.45, r, g, b)
    el:drawRect(x, y + h - cap, 2, cap, a * 0.45, r, g, b)
    local run = math.max(0, math.min(w, math.floor(w * 0.5)))
    if run > 0 then
        el:drawRect(x + 2, y + h - 1, run, 1, a * 0.4, r, g, b)
        el:drawRect(x + 2 + run, y + h - 1, math.floor(run / 2), 1, a * 0.16, r, g, b)
    end
end

function TB.box(el, x, y, w, h, r, g, b, strength, a)
    TB.metrics.boxes = TB.metrics.boxes + 1
    local pad = ProjectALife.TalkUi.px(10)
    TB.band(el, x - pad, y, w + pad * 2, h, strength, a)
    TB.accent(el, x - pad, y + 2, w, h - 4, r, g, b, a)
end

function TB.maxWidth(sw, fraction, floorPx)
    local px = ProjectALife.TalkUi.px
    local want = math.max(math.floor(sw * fraction), px(floorPx or 280))
    return math.max(120, math.min(want, sw - px(48)))
end

return TB
