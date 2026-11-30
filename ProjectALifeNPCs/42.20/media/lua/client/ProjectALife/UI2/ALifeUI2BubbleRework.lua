require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeSpeechBubbleLayout"
require "ProjectALife/Talk/ALifeSpeechBubbles"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Bubble"
require "ProjectALife/UI2/ALifeUI2TalkAnim"
require "ProjectALife/UI2/ALifeUI2BubbleArrow"
require "ProjectALife/UI2/ALifeUI2Subtitles"
require "ProjectALife/UI2/ALifeUI2Talk3Lines"
require "ProjectALife/UI2/ALifeUI2Talk4"

ProjectALife = ProjectALife or {}

local R = {
    cap = 2, queueMax = 3, queueMs = 7000, minDwellMs = 1800,
    ambientRange = 20, rangeSlack = 4, facingDot = 0.26,
    dedupeMs = 8000, dedupeHardMs = 1200,
    holdBaseMs = 300, holdPerCharMs = 60, holdMinMs = 1500, holdMaxMs = 7000,
    followKeep = 0.6, snapPx = 90, areaW = 340, areaH = 240,
    padX = 7, padY = 5, tailPx = 7, tailHalf = 4, glyphR = 8, maxLines = 3,
    widths = { 240, 270, 300 },
    fillAlpha = 0.8, borderAlpha = 0.9,
    seen = {}, seenCount = 0, seenMax = 64,
    tags = {}, tagCount = 0, tagMax = 48,
    words = { COMPANY = "CO", COMPANION = "COMP", DEPARTMENT = "DEPT", SURVIVORS = "SURV", MILITARY = "MIL", SECURITY = "SEC", ASSOCIATION = "ASSN", BROTHERHOOD = "BROS", FEDERAL = "FED", EMERGENCY = "EMERG" },
    metrics = { queued = 0, dropped = 0, deduped = 0, far = 0, early = 0, refit = 0, failed = 0 },
}
ProjectALife.UI2BubbleRework = R

local Layout = ProjectALife.SpeechBubbleLayout
local Bubbles = ProjectALife.SpeechBubbles
local Bub = ProjectALife.UI2Bubble
local Kit = ProjectALife.UI2Kit
local Chrome = ProjectALife.UI2Chrome
local Arrow = ProjectALife.UI2BubbleArrow

if type(Bubbles) ~= "table" or type(Bubbles.build) ~= "function" or type(Layout) ~= "table" then return R end

function R.on()
    local x = ProjectALife.Experiments
    return x ~= nil and x.enabled("bubbles_rework") == true
end

function R.holdMs(chars)
    local count = math.max(0, tonumber(chars) or 0)
    local ms = R.holdBaseMs + count * R.holdPerCharMs
    return math.floor(math.max(R.holdMinMs, math.min(R.holdMaxMs, ms)))
end

function R.tagText(role, faction)
    local text = role
    if type(text) ~= "string" or string.find(text, "%S") == nil then text = faction end
    if type(text) ~= "string" or string.find(text, "%S") == nil then return nil end
    local trimmed = string.gsub(text, "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    text = string.upper(trimmed)
    if #text > 40 then text = string.sub(text, 1, 40) end
    return text
end

function R.abbreviate(text)
    local out = {}
    for word in string.gmatch(text, "%S+") do out[#out + 1] = R.words[word] or word end
    return table.concat(out, " ")
end

function R.measureTag(str)
    return R.mgr:MeasureStringX(R.mfont, str)
end

function R.fitTag(text, maxW, measure)
    if text == nil or text == "" or maxW <= 0 then return nil end
    if measure(text) <= maxW then return text end
    local short = R.abbreviate(text)
    if short ~= text and measure(short) <= maxW then return short end
    local words = {}
    for word in string.gmatch(short, "%S+") do words[#words + 1] = word end
    for count = #words - 1, 1, -1 do
        local candidate = table.concat(words, " ", 1, count) .. ".."
        if measure(candidate) <= maxW then return candidate end
    end
    return nil
end

function R.tagFor(uid, player)
    local key = tostring(uid or "")
    if key == "" then return nil end
    local now = Kit.now()
    local hit = R.tags[key]
    if hit ~= nil and now - hit.at < 5000 then return hit.text end
    local text = nil
    local record = Bubbles.recordOf(key)
    local menu = ProjectALife.TalkMenu
    if record ~= nil and menu ~= nil and type(menu.describe) == "function" then
        local speech = ProjectALife.Speech
        local playerKey = nil
        if speech ~= nil and type(speech.playerKey) == "function" then playerKey = speech.playerKey(player) end
        local ok, _, _, faction, role = pcall(menu.describe, record, playerKey, 1)
        if ok then text = R.tagText(role, faction) end
        local identity = ProjectALife.Identity
        if text == nil and identity ~= nil and identity.hide() then text = identity.stateTag(record) end
    end
    if hit == nil then
        if R.tagCount >= R.tagMax then R.tags, R.tagCount = {}, 0 end
        hit = {}
        R.tags[key] = hit
        R.tagCount = R.tagCount + 1
    end
    hit.at, hit.text = now, text
    return text
end

function R.urgent(kind)
    return kind == "pain" or kind == "final"
end

function R.addressed(shell, player, uid, kind, tone)
    if R.urgent(kind) or tone == "companion" then return true end
    if shell == nil or player == nil or type(shell.getForwardDirection) ~= "function" then return false end
    local forward = shell:getForwardDirection()
    if forward == nil then return false end
    local fx, fy = forward:getX(), forward:getY()
    local dx, dy = player:getX() - shell:getX(), player:getY() - shell:getY()
    local length = math.sqrt(dx * dx + dy * dy)
    local flen = math.sqrt(fx * fx + fy * fy)
    if length < 0.01 or flen < 0.01 then return true end
    return (fx * dx + fy * dy) / (length * flen) >= R.facingDot
end

function R.distanceTo(shell, player)
    local x, y = Bubbles.position(shell)
    local px, py = Bubbles.position(player)
    if x == nil or px == nil then return nil end
    local dx, dy = x - px, y - py
    return math.sqrt(dx * dx + dy * dy)
end

function R.gate(shell, text, kind, uid, player, now, num)
    local urgent = R.urgent(kind)
    if not urgent then
        local distance = R.distanceTo(shell, player)
        if distance ~= nil and distance > R.ambientRange then
            local tone = Bub.toneOf(uid, Bubbles.recordOf(tostring(uid or "")), player)
            if not R.addressed(shell, player, uid, kind, tone) then
                R.metrics.far = R.metrics.far + 1
                return false
            end
        end
    end
    local key = tostring(uid or "")
    if key == "" then key = tostring(shell) end
    key = key .. ":" .. tostring(num)
    local seen = R.seen[key]
    local window = urgent and R.dedupeHardMs or R.dedupeMs
    if seen ~= nil and seen.text == text and now - seen.at < window then
        R.metrics.deduped = R.metrics.deduped + 1
        return false
    end
    if seen == nil then
        if R.seenCount >= R.seenMax then R.seen, R.seenCount = {}, 0 end
        seen = {}
        R.seen[key] = seen
        R.seenCount = R.seenCount + 1
    end
    seen.text, seen.at = text, now
    return true
end

R.previousOffer = Bubbles.offer

function Bubbles.offer(shell, text, color, kind, uid, player, num, now)
    if R.on() and R.gate(shell, text, kind, uid, player, now, num) == false then return true end
    return R.previousOffer(shell, text, color, kind, uid, player, num, now)
end

R.previousHold = Layout.holdMs

function Layout.holdMs(chars)
    if R.on() then return R.holdMs(chars) end
    return R.previousHold(chars)
end

function R.refit(e, text, kind, uid, player)
    local manager = Bubbles.manager
    if manager == nil or e.textFont == nil or e.nameFont == nil then return false end
    local f = e.factor or 1
    local px = Layout.px
    local _, _, vw, vh = Bubbles.screenRect(Bubbles.playerNumber(player, 0))
    if vw == nil then return false end
    local padX, padY = px(R.padX, f), px(R.padY, f)
    local accent, gap = px(2, f), px(6, f)
    local lineGap, nameGap = px(2, f), px(2, f)
    local base = R.widths[e.speechSize or 2] or R.widths[2]
    local cap = ProjectALife.TalkUi.px(base * math.max(1, math.min(2, vh / 1080)))
    cap = math.max(80, math.min(cap, math.floor(vw * 0.3)))
    Bubbles.manager, Bubbles.font = manager, e.textFont
    local lines = Bub.lines(text, e.textFont, cap, Bubbles.measureCurrent)
    local pages = Layout.paginate(lines, math.min(e.pageLimit or R.maxLines, R.maxLines))
    local durations = {}
    local textW, maxLines, total = 0, 1, 0
    for index = 1, #pages do
        local page = pages[index]
        local chars = 0
        for row = 1, #page do
            local width = manager:MeasureStringX(e.textFont, page[row])
            if width > textW then textW = width end
            chars = chars + #page[row]
        end
        if #page > maxLines then maxLines = #page end
        durations[index] = R.holdMs(chars)
        total = total + durations[index]
    end
    local tags, pageTagW = nil, 0
    if #pages > 1 then
        tags = {}
        for index = 1, #pages do tags[index] = tostring(index) .. "/" .. tostring(#pages) end
        pageTagW = manager:MeasureStringX(e.nameFont, tags[#pages])
    end
    R.mgr, R.mfont = manager, e.nameFont
    local tag = nil
    if e.ambient ~= true then
        local room = cap - e.nameW - gap
        if pageTagW > 0 then room = room - pageTagW - gap end
        tag = R.fitTag(R.tagFor(uid, player), room, R.measureTag)
    end
    local tagW = 0
    if tag ~= nil then tagW = manager:MeasureStringX(e.nameFont, tag) end
    local head = e.nameW
    if tagW > 0 then head = head + gap + tagW end
    if pageTagW > 0 then head = head + gap + pageTagW end
    local distW = manager:MeasureStringX(e.nameFont, Bubbles.tilesText(99))
    local glyph = px(R.glyphR, f)
    local gutter = 0
    if Arrow.on() and e.ambient ~= true then gutter = glyph * 2 + gap end
    local pinHead = head + gap + distW
    e.padX, e.padY, e.accentW, e.gap, e.nameGap = padX, padY, accent, gap, nameGap
    e.inner = accent + padX
    e.lineH = manager:getFontHeight(e.textFont) + lineGap
    e.wHead = e.inner + math.max(textW, head) + padX
    e.wPin = e.inner + gutter + math.max(textW, pinHead) + padX
    if e.ambient then e.wPin = e.wHead end
    e.w = e.wHead
    e.h = padY * 2 + e.nameH + nameGap + maxLines * e.lineH - lineGap
    e.tail, e.rwTail, e.rwHalf = px(R.tailPx, f), px(R.tailPx, f), px(R.tailHalf, f)
    e.pages, e.pageCount, e.pageMs, e.tags, e.page = pages, #pages, durations, tags, 1
    e.rightText = nil
    if tags ~= nil then e.rightText = tags[1] end
    e.totalMs = total
    e.endMs = e.startMs + total
    e.fadeInMs, e.fadeOutMs = R.fadeIn(), R.fadeOut()
    e.rwTag, e.rwGutter, e.rwGlyph = tag, gutter, glyph
    e.typedUpTo, e.textPages, e.pageTexts = 0, nil, nil
    return true
end

function R.fadeIn()
    local anim = ProjectALife.UI2TalkAnim
    return math.max(60, anim.ms("slideMs"))
end

function R.fadeOut()
    local anim = ProjectALife.UI2TalkAnim
    return math.max(100, anim.ms("rowMs"))
end

R.previousBuild = Bubbles.build

function Bubbles.build(shell, text, color, kind, uid, player, now)
    local e = R.previousBuild(shell, text, color, kind, uid, player, now)
    if e == nil or not R.on() then return e end
    e.addressed = R.addressed(shell, player, uid, kind, e.tone)
    if e.shout ~= nil then
        e.rw, e.rwUrgent, e.addressed = true, true, true
        e.tail = Layout.px(R.tailPx, e.factor or 1)
        e.rwTail, e.rwHalf = e.tail, Layout.px(R.tailHalf, e.factor or 1)
        return e
    end
    local ok, done = pcall(R.refit, e, text, kind, uid, player)
    if ok and done == true then
        e.rw = true
        e.rwUrgent = R.urgent(kind)
        R.metrics.refit = R.metrics.refit + 1
    else
        R.metrics.failed = R.metrics.failed + 1
    end
    return e
end

function R.crowd(list, count, e)
    local n = 0
    local w, h = R.areaW * (e.factor or 1), R.areaH * (e.factor or 1)
    for i = 1, count do
        local o = list[i]
        if o ~= e and o.rwShown == true and o.fading ~= true and o.rwSkip ~= true
                and math.abs(o.ax - e.ax) < w and math.abs(o.ay - e.ay) < h then
            n = n + 1
        end
    end
    return n
end

function R.admit(e, now)
    e.rwShown, e.rwQueued = true, false
end

function R.hold(e, now)
    if e.qAt == nil then e.qAt = now end
    e.startMs, e.endMs = now, now + e.totalMs
    e.alpha = 0
    if e.rwQueued ~= true then R.metrics.queued = R.metrics.queued + 1 end
    e.rwQueued = true
    if now - e.qAt > R.queueMs then
        e.endMs = now
        e.rwQueued = false
        R.metrics.dropped = R.metrics.dropped + 1
    end
end

function R.oldestIn(list, count, q, now)
    local pick = nil
    local w, h = R.areaW * (q.factor or 1), R.areaH * (q.factor or 1)
    for i = 1, count do
        local o = list[i]
        if o.rwShown == true and o.fading ~= true and o.rwUrgent ~= true and o.rwSkip ~= true
                and now - o.startMs >= R.minDwellMs
                and math.abs(o.ax - q.ax) < w and math.abs(o.ay - q.ay) < h
                and (pick == nil or o.startMs < pick.startMs) then
            pick = o
        end
    end
    return pick
end

function R.hits(list, placed, x, y, w, h, gap)
    for j = 1, placed do
        local o = list[j]
        if x < o.tx + o.w + gap and o.tx < x + w + gap and y < o.ty + o.h + gap and o.ty < y + h + gap then return true end
    end
    return false
end

function R.try(e, list, placed, view, x0, y0, cx, cy)
    local pad = e.pad
    local maxX, maxY = view.w - pad - e.w, view.h - pad - e.h
    if cx > maxX then cx = maxX end
    if cx < pad then cx = pad end
    if cy > maxY then cy = maxY end
    if cy < pad then cy = pad end
    if R.hits(list, placed, cx, cy, e.w, e.h, e.stackGap) then return end
    local cost = math.abs(cx - x0) * 0.6 + math.abs(cy - y0)
    if cy > y0 then cost = cost + 12 end
    if cost < R.bc then R.bc, R.bx, R.by = cost, cx, cy end
end

function R.place(e, list, placed, view)
    local x0, y0 = math.floor(e.x + 0.5), math.floor(e.y + 0.5)
    local gap = e.stackGap
    R.bc, R.bx, R.by = 1e9, x0, y0
    R.try(e, list, placed, view, x0, y0, x0, y0)
    if R.bc >= 1e9 then
        for j = 1, placed do
            local o = list[j]
            R.try(e, list, placed, view, x0, y0, x0, o.ty - e.h - gap)
            R.try(e, list, placed, view, x0, y0, x0, o.ty + o.h + gap)
            R.try(e, list, placed, view, x0, y0, o.tx + o.w + gap, y0)
            R.try(e, list, placed, view, x0, y0, o.tx - e.w - gap, y0)
        end
    end
    if R.bc >= 1e9 then
        R.bx = math.max(e.pad, math.min(x0, view.w - e.pad - e.w))
        R.by = math.max(e.pad, math.min(y0, view.h - e.pad - e.h))
    end
    e.tx, e.ty = R.bx, R.by
end

function R.mixed(list, count)
    for i = 1, count do
        local e = list[i]
        if e.rw ~= true or e.viewpointHud == true then return true end
    end
    return false
end

function R.classify(list, count, now)
    for i = 1, count do
        local e = list[i]
        e.rwSkip = false
        if e.mode == Layout.PIN then e.ax, e.ay = e.x, e.y else e.ax, e.ay = e.tipX, e.tipY end
        if e.fading ~= true and e.rwUrgent ~= true and e.addressed ~= true and (e.distance or 0) > R.ambientRange + R.rangeSlack then
            Bubbles.fadeOut(e, now)
            R.metrics.far = R.metrics.far + 1
        end
        if e.mode == Layout.PIN and e.addressed ~= true then e.rwSkip = true end
        if e.rwShown ~= true and e.fading == true then e.rwSkip = true end
    end
end

function R.admitAll(list, count, now)
    for pass = 1, 2 do
        for i = 1, count do
            local e = list[i]
            if e.rwShown ~= true and e.rwSkip ~= true then
                local first = e.rwUrgent == true or e.addressed == true
                if (pass == 1) == first then
                    if e.rwUrgent == true or R.crowd(list, count, e) < R.cap then R.admit(e, now) else R.hold(e, now) end
                end
            end
        end
    end
    for i = 1, count do
        local q = list[i]
        if q.rwQueued == true and q.rwShown ~= true then
            if R.crowd(list, count, q) >= R.cap then
                local old = R.oldestIn(list, count, q, now)
                if old ~= nil then
                    Bubbles.fadeOut(old, now)
                    R.metrics.early = R.metrics.early + 1
                end
            end
            local later = 0
            for j = i + 1, count do
                local o = list[j]
                if o.rwQueued == true and o.rwShown ~= true and math.abs(o.ax - q.ax) < R.areaW * (q.factor or 1) then later = later + 1 end
            end
            if later >= R.queueMax then
                q.endMs = now
                q.rwQueued = false
                R.metrics.dropped = R.metrics.dropped + 1
            end
        end
    end
end

function R.later(a, b)
    local ua, ub = a.rwUrgent == true, b.rwUrgent == true
    if ua ~= ub then return ub end
    return a.startMs > b.startMs
end

function R.layout(list, count, view, now)
    local dt = 16
    if R.lastAt ~= nil then dt = math.min(100, math.max(0, now - R.lastAt)) end
    R.lastAt = now
    R.classify(list, count, now)
    R.admitAll(list, count, now)
    local placed = 0
    for i = 1, count do
        local e = list[i]
        if e.rwShown == true and e.rwSkip ~= true and e.rwQueued ~= true then
            placed = placed + 1
            list[i], list[placed] = list[placed], e
        else
            e.alpha = 0
            e.fx, e.fy = nil, nil
        end
    end
    for i = 2, placed do
        local e = list[i]
        local j = i - 1
        while j >= 1 and R.later(list[j], e) do
            list[j + 1] = list[j]
            j = j - 1
        end
        list[j + 1] = e
    end
    local calm = Bub.calm()
    for i = 1, placed do
        local e = list[i]
        R.place(e, list, i - 1, view)
        local far = R.snapPx * (e.factor or 1)
        if e.fx == nil or calm or math.abs(e.fx - e.tx) > far or math.abs(e.fy - e.ty) > far then
            e.fx, e.fy = e.tx, e.ty
        else
            e.fx, e.fy = Kit.ease(e.fx, e.tx, R.followKeep, dt), Kit.ease(e.fy, e.ty, R.followKeep, dt)
        end
        e.x, e.y = math.floor(e.fx + 0.5), math.floor(e.fy + 0.5)
    end
end

R.previousStack = Layout.stack

function Layout.stack(list, count, view)
    if not R.on() or count == 0 or R.mixed(list, count) then return R.previousStack(list, count, view) end
    local now = Bubbles.now()
    if now == nil then return R.previousStack(list, count, view) end
    R.layout(list, count, view, now)
end

R.previousFinishTail = Layout.finishTail

function Layout.finishTail(e)
    if e.rw ~= true or e.shout ~= nil or not R.on() then return R.previousFinishTail(e) end
    local half = e.rwHalf
    local low, high = e.x + half + 1, e.x + e.w - half - 2
    local tip = math.floor(e.tipX + 0.5)
    local bx = math.max(low, math.min(high, tip))
    if e.y + e.h * 0.5 <= e.tipY then
        e.baseY, e.tailDir = e.y + e.h, 1
        e.tailLength = e.tipY - e.baseY
    else
        e.baseY, e.tailDir = e.y, -1
        e.tailLength = e.baseY - e.tipY
    end
    e.baseX = bx
    e.tailShow = math.floor(math.min(e.tailLength, e.rwTail))
    e.tailLean = math.max(-half, math.min(half, tip - bx))
    e.tailVisible = e.tailShow >= 3
end

function R.tailDraw(layer, e, a)
    local K = ProjectALife.UI2Theme.skin("talk")
    local show, half, dir = e.tailShow, e.rwHalf, e.tailDir
    local fill, edge = a * R.fillAlpha, a * R.borderAlpha
    for i = 0, show - 1 do
        local reach = math.floor(half * (1 - i / show) + 0.5)
        local cx = e.baseX + math.floor(e.tailLean * i / show + 0.5)
        local y = e.baseY - i - 1
        if dir == 1 then y = e.baseY + i end
        if reach <= 0 then
            Kit.rect(layer, cx, y, 1, 1, K.line, edge)
        else
            Kit.rect(layer, cx - reach, y, 1, 1, K.line, edge)
            Kit.rect(layer, cx + reach, y, 1, 1, K.line, edge)
            if reach > 1 then Kit.rect(layer, cx - reach + 1, y, reach * 2 - 1, 1, K.panel, fill) end
        end
    end
end

R.previousPaintLink = Bubbles.paintLink

function Bubbles.paintLink(layer, e)
    if e.rw ~= true or not R.on() then return R.previousPaintLink(layer, e) end
    if e.viewpointHud == true or e.shout ~= nil then return end
    local alpha = e.alpha
    if alpha <= 0.01 then return end
    if e.mode == Layout.HEAD then
        if e.tailVisible then R.tailDraw(layer, e, alpha * layer.shade) end
        return
    end
    if not Arrow.on() then return R.previousPaintLink(layer, e) end
end

function R.box(layer, e)
    local K = ProjectALife.UI2Theme.skin("talk")
    local a = e.alpha * layer.shade
    local x, y, w, h = e.x, e.y, e.w, e.h
    Kit.rect(layer, x, y, w, h, K.panel, a * R.fillAlpha)
    Kit.frame(layer, x, y, w, h, K.line, a * R.borderAlpha)
    local accent = K.optSelect
    if e.tone == "hostile" then accent = K.optRisky end
    Kit.rect(layer, x, y, e.accentW, h, accent, a)
    local left, top = x + e.inner, y + e.padY
    if e.mode == Layout.PIN and e.rwGutter > 0 and Arrow.on() then
        local sector = Arrow.sector(Arrow.screenAngle(e.dirX or 0, e.dirY or 0))
        Arrow.glyph(layer, left + e.rwGlyph, y + math.floor(h / 2), sector, e.rwGlyph, K.optSelect, a)
        left = left + e.rwGutter
    end
    Chrome.boldText(layer, e.nameShown, left, top, K.text, a, e.nameBase, nil)
    if e.rwTag ~= nil then
        layer:drawText(e.rwTag, left + e.nameW + e.gap, top, K.faint.r, K.faint.g, K.faint.b, a * 0.95, e.nameFont)
    end
    if e.rightText ~= nil then
        layer:drawTextRight(e.rightText, x + w - e.padX, top, K.faint.r, K.faint.g, K.faint.b, a * 0.95, e.nameFont)
    end
    local page = e.pages[e.page]
    if page == nil then return end
    local lineY = top + e.nameH + e.nameGap
    local typed = Bub.reveal(e)
    local c = K.text
    for row = 1, #page do
        local str = page[row]
        if typed ~= nil then
            if typed <= 0 then break end
            if typed < #str then
                str, typed = Kit.cut(str, typed), 0
            else
                typed = typed - #str - 1
            end
        end
        layer:drawText(str, left + 1, lineY + 1, 0, 0, 0, a * 0.55, e.textFont)
        layer:drawText(str, left, lineY, c.r, c.g, c.b, a, e.textFont)
        lineY = lineY + e.lineH
    end
end

R.previousPaintBox = Bubbles.paintBox

function Bubbles.paintBox(layer, e)
    if e.rw ~= true or e.viewpointHud == true or e.shout ~= nil or not R.on() then return R.previousPaintBox(layer, e) end
    if e.alpha <= 0.01 then return end
    if Bubbles.blankEntry(e) then return end
    R.box(layer, e)
end

function R.qaLine()
    local m = R.metrics
    return "[ALIFE-QA] BubblesRework: refit=" .. tostring(m.refit) .. " queued=" .. tostring(m.queued) .. " dropped=" .. tostring(m.dropped)
        .. " early=" .. tostring(m.early) .. " deduped=" .. tostring(m.deduped) .. " far=" .. tostring(m.far) .. " failed=" .. tostring(m.failed)
end

return R
