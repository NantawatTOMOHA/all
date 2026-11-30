require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2RepProgress"
require "ProjectALife/Interface/ALifeRepView"

ProjectALife = ProjectALife or {}

local Levels = ProjectALife.RepLevels
local Icons = ProjectALife.RepIcons
local Progress = ProjectALife.RepProgress
local View = ProjectALife.RepView
local Bar = {
    known = {},
    burst = nil,
    pop = nil,
    shownUntil = 0,
    fadeInMs = 250,
    fadeOutMs = 450,
    animMs = 320,
    maxReasons = 2,
    flashMs = 900,
    cacheMs = 250,
    viewAt = -1000000,
    view = nil,
    rep = nil,
    lastDirection = "none",
    requestAt = -1000000,
    requestGapMs = 4000,
    anim = {},
    metrics = { reads = 0, popups = 0, notes = 0, painted = 0, requests = 0 },
}
ProjectALife.UI2RepBar = Bar

function Bar.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Bar.color(name)
    return ProjectALife.UI2Theme.color(name)
end

function Bar.available()
    if ProjectALife.Features ~= nil and not ProjectALife.Features.on("Reputation") then return false end
    if type(isServer) == "function" and isServer() == true then
        if type(isClient) ~= "function" or isClient() ~= true then return false end
    end
    return true
end

function Bar.takesOver()
    if not Bar.available() then return false end
    if not Progress.hudOn() then return false end
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("uiRepBar") then return false end
    local prefs = ProjectALife.UI2Prefs
    if prefs ~= nil and (prefs.get("talkWindow") == "classic" or prefs.get("uiStyle") == "classic") then return false end
    return true
end

function Bar.tabOn()
    return Bar.available() and Progress.trackingOn()
end

function Bar.reset()
    Bar.known = {}
    Bar.burst = nil
    Bar.pop = nil
    Bar.shownUntil = 0
    Bar.view = nil
    Bar.viewAt = -1000000
    Bar.lastDirection = "none"
    Progress.reset()
end

function Bar.personal()
    local store = ProjectALife.StatusStore
    local reputation = store ~= nil and store.reputation or nil
    local personal = type(reputation) == "table" and reputation.personal or nil
    if type(personal) ~= "table" or Levels.indexOf(personal.level) == nil then return nil, reputation end
    return personal, reputation
end

function Bar.sync(personal)
    if type(personal) ~= "table" or not Bar.available() or Levels.indexOf(personal.level) == nil then return false end
    local known = Bar.known
    local before = known.level
    local view = Progress.view(personal.score, personal.level)
    local oldView = nil
    if before ~= nil then oldView = Progress.view(known.score, before) end
    local oldScore = known.score
    known.level = personal.level
    if tonumber(personal.score) ~= nil then known.score = tonumber(personal.score) end
    if Bar.burst == nil and oldView ~= nil and view ~= nil and oldView.level ~= view.level and Bar.takesOver() then
        Bar.levelPop(Progress.view(oldScore, before), view)
    end
    return true
end

function Bar.quiet()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("react_rep_quiet") == true
end

function Bar.cardW()
    if Bar.quiet() then return 240 end
    return 320
end

function Bar.bigFont()
    if Bar.quiet() then return UIFont.Medium end
    return UIFont.Large
end

function Bar.titleFont()
    if Bar.quiet() then return UIFont.Small end
    return UIFont.Medium
end

function Bar.popupMs()
    local seconds = Progress.popupSeconds()
    if Bar.quiet() then seconds = math.min(seconds, 3) end
    return seconds * 1000
end

function Bar.levelPop(old, new)
    local now = Bar.now()
    local kind = Progress.transition(old.level, new.level)
    local direction = "backward"
    if kind == "advance" then direction = "forward" end
    Bar.pop = { start = now, animAt = now, reasonAt = now, delta = nil, cause = "", reason = nil, reasons = {}, old = old, new = new, transition = kind, direction = direction }
    Bar.lastDirection = direction
    Bar.shownUntil = now + Bar.popupMs()
    Bar.viewAt = -1000000
    Bar.metrics.popups = Bar.metrics.popups + 1
    return true
end

function Bar.onPayload(payload)
    if type(payload) ~= "table" or not Bar.available() then return false end
    local known = Bar.known
    local score = tonumber(payload.score)
    local delta = tonumber(payload.delta)
    if Bar.burst == nil then
        local oldScore = known.score
        if oldScore == nil and score ~= nil and delta ~= nil then oldScore = Levels.clamp(score - delta) end
        local oldLevel = known.level
        if oldLevel == nil and Levels.indexOf(payload.from) ~= nil then oldLevel = payload.from end
        if oldLevel == nil and oldScore ~= nil then oldLevel = Levels.at(oldScore).id end
        Bar.burst = { oldScore = oldScore, oldLevel = oldLevel }
    end
    if score ~= nil then known.score = score end
    if Levels.indexOf(payload.level) ~= nil then known.level = payload.level end
    return true
end

function Bar.flush(delta, cause, enabled)
    local amount = tonumber(delta)
    local burst = Bar.burst
    Bar.burst = nil
    if amount == nil or amount == 0 then return false end
    local known = Bar.known
    if Progress.note(amount, cause, known.level, Progress.clock()) then Bar.metrics.notes = Bar.metrics.notes + 1 end
    if enabled == false or not Bar.takesOver() then return false end
    local new = Progress.view(known.score, known.level)
    if new == nil then return false end
    local old = nil
    if burst ~= nil then old = Progress.view(burst.oldScore, burst.oldLevel) end
    local now = Bar.now()
    local reason = nil
    if Progress.showReasons() then reason = Progress.humanReason(cause) end
    local prev = Bar.pop
    local start, total, reasons, reasonAt = now, amount, {}, now
    if reason ~= nil then reasons[1] = reason end
    if prev ~= nil and prev.delta ~= nil and now < Bar.shownUntil then
        start, total, old = prev.start, prev.delta + amount, prev.old
        reasons = Bar.mergeReasons(prev.reasons, reason)
        reasonAt = prev.reasonAt
        if reason ~= nil and reason ~= (prev.reasons or {})[1] then reasonAt = now end
    end
    local direction = Progress.direction(new.level, total, known.score)
    Bar.pop = {
        start = start, animAt = now, reasonAt = reasonAt, delta = total, cause = tostring(cause or ""), reason = reason, reasons = reasons,
        old = old, new = new, transition = Progress.transition(old ~= nil and old.level or nil, new.level), direction = direction,
    }
    Bar.lastDirection = direction
    Bar.shownUntil = now + Bar.popupMs()
    Bar.viewAt = -1000000
    Bar.metrics.popups = Bar.metrics.popups + 1
    return true
end

function Bar.mergeReasons(previous, reason)
    local list = {}
    if reason ~= nil then list[1] = reason end
    for _, text in ipairs(previous or {}) do
        if #list >= Bar.maxReasons then break end
        if text ~= reason then list[#list + 1] = text end
    end
    return list
end

function Bar.snapshot(now)
    if now >= Bar.viewAt and now - Bar.viewAt < Bar.cacheMs then return Bar.view end
    Bar.viewAt = now
    Bar.metrics.reads = Bar.metrics.reads + 1
    local personal, reputation = Bar.personal()
    Bar.rep = reputation
    if personal == nil then
        Bar.view = nil
        return nil
    end
    Bar.view = Progress.view(personal.score, personal.level)
    return Bar.view
end

function Bar.visible(now)
    return Bar.pop ~= nil and now < Bar.shownUntil
end

function Bar.alpha(now)
    local pop = Bar.pop
    if pop == nil then return 0 end
    local alpha = 1
    local age = now - pop.start
    if age < Bar.fadeInMs then alpha = math.max(0, age / Bar.fadeInMs) end
    local left = Bar.shownUntil - now
    if left < Bar.fadeOutMs then alpha = math.min(alpha, math.max(0, left / Bar.fadeOutMs)) end
    return alpha
end

function Bar.progressAt(now)
    local pop = Bar.pop
    if pop == nil then return nil, nil end
    local prefs = ProjectALife.UI2Prefs
    local t = (now - (pop.animAt or pop.start)) / Bar.animMs
    if prefs ~= nil and prefs.calm() then t = 1 end
    if t > 1 then t = 1 end
    return Progress.frame(pop.old, pop.new, t)
end

function Bar.snap(value)
    return math.ceil(value / 8) * 8
end

function Bar.avoidRect()
    local missions = ProjectALife.UI2Missions
    local prefs = ProjectALife.UI2Prefs
    if missions == nil or type(missions.layout) ~= "table" or type(missions.tracked) ~= "function" then return nil end
    if prefs ~= nil and prefs.get("tracker") == "off" then return nil end
    if missions.tracked() == nil then return nil end
    local tracker = missions.layout
    return { x = tracker.x, y = tracker.y, w = tracker.w, h = tracker.H or tracker.h }
end

function Bar.layout(sw, sh, lines, avoid)
    local Kit = ProjectALife.UI2Kit
    local px = ProjectALife.TalkUi.px
    local L = { pad = 16, label = Bar.snap(Kit.fontH(UIFont.Small)), row = Bar.snap(Kit.fontH(Bar.bigFont())), barH = 8 }
    if Bar.quiet() then L.pad, L.barH = 10, 6 end
    L.lines = lines or 0
    L.w = math.min(Bar.snap(px(Bar.cardW())), Bar.snap(sw - 48) - 8)
    L.h = L.pad + L.label + 4 + L.row + 8 + L.barH + 4 + L.label + L.pad
    if L.lines > 0 then L.h = L.h + 8 + L.lines * L.label end
    local place = Progress.position()
    L.y = Bar.snap(px(16))
    if place == "centre" then
        L.x = Bar.snap(math.floor((sw - L.w) / 2))
    elseif place == "left" then
        L.x = Bar.snap(px(96))
    else
        L.x = Bar.snap(sw - L.w - px(24))
        L.y = Bar.snap(px(112))
    end
    if avoid ~= nil and L.x < avoid.x + avoid.w and L.x + L.w > avoid.x and L.y < avoid.y + avoid.h and L.y + L.h > avoid.y then
        local above = avoid.y - L.h - 8
        if above >= Bar.snap(px(16)) then
            L.y = Bar.snap(above)
        else
            L.y = Bar.snap(avoid.y + avoid.h + 8)
        end
    end
    if L.y + L.h > sh - 8 then L.y = math.max(0, sh - 8 - L.h) end
    return L
end

function Bar.toneName(pop, view)
    if pop ~= nil and pop.delta ~= nil then
        if pop.delta > 0 then return "optSelect" end
        if pop.delta < 0 then return "optRisky" end
    end
    if view ~= nil and view.level < 0 then return "optRisky" end
    return "optSelect"
end

function Bar.animT(pop, now)
    local prefs = ProjectALife.UI2Prefs
    if prefs ~= nil and prefs.calm() then return 1 end
    return Progress.ease((now - (pop.animAt or pop.start)) / Bar.animMs)
end

function Bar.span(pop, final, t)
    local to = final.score
    if to == nil then return nil, nil end
    local from = to
    if pop.old ~= nil and pop.old.score ~= nil then
        from = pop.old.score
    elseif pop.delta ~= nil then
        from = Levels.clamp(to - pop.delta)
    end
    return from, from + (to - from) * t
end

function Bar.drawBar(el, x, y, w, h, from, shown, tone, a)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x, y, w, h, Bar.color("black"), 0.8 * a)
    local zero = View.posOf(0, x, w)
    if shown ~= nil then
        local at = View.posOf(shown, x, w)
        local side = Bar.color("optSelect")
        if shown < 0 then side = Bar.color("optRisky") end
        Kit.rect(el, math.min(zero, at), y, math.abs(at - zero), h, side, 0.3 * a)
        if from ~= nil and from ~= shown then
            local fromAt = View.posOf(from, x, w)
            local left, width = math.min(fromAt, at), math.max(2, math.abs(at - fromAt))
            Kit.rect(el, left, y, width, h, tone, 0.95 * a)
            Kit.rect(el, left, y, width, math.max(1, math.floor(h / 3)), Bar.color("optLight"), 0.25 * a)
        end
    end
    for index = 2, #Levels.rows do
        Kit.rect(el, View.posOf(Levels.rows[index].min, x, w), y, 1, h, Bar.color("black"), 0.55 * a)
    end
    Kit.rect(el, zero, y - 2, 1, h + 4, Bar.color("hair"), 0.9 * a)
    Kit.frame(el, x, y, w, h, Bar.color("line"), 0.8 * a)
    if shown ~= nil then
        Kit.rect(el, View.posOf(shown, x, w) - 1, y - 3, 2, h + 6, Bar.color("optLight"), a)
    end
end

function Bar.drawScale(el, x, y, w, a)
    local Kit = ProjectALife.UI2Kit
    local faint = Bar.color("faint")
    Kit.text(el, Icons.signed(Levels.scoreMin), x, y, faint, a)
    Kit.textRight(el, Icons.signed(Levels.scoreMax), x + w, y, faint, a)
    Kit.text(el, "0", View.posOf(0, x, w) - math.floor(Kit.measure(UIFont.Small, "0") / 2), y, faint, a)
end

function Bar.reasonLines(pop, width)
    local Kit = ProjectALife.UI2Kit
    local list = pop.reasons
    local lines = {}
    if type(list) ~= "table" or #list == 0 then return lines end
    if #list == 1 then
        local wrapped = Kit.wrap(UIFont.Small, list[1], width)
        lines[1] = Kit.fit(UIFont.Small, wrapped[1] or "", width)
        if #wrapped > 1 then lines[2] = Kit.fit(UIFont.Small, table.concat(wrapped, " ", 2), width) end
        return lines
    end
    for index = 1, math.min(#list, Bar.maxReasons) do lines[index] = Kit.fit(UIFont.Small, list[index], width) end
    return lines
end

function Bar.popLines(pop)
    return #Bar.reasonLines(pop, Bar.snap(ProjectALife.TalkUi.px(Bar.cardW())) - 36)
end

function Bar.typedCount(pop, lines)
    local Kit = ProjectALife.UI2Kit
    local joined = table.concat(lines, "")
    local prefs = ProjectALife.UI2Prefs
    if not Kit.animated() or (prefs ~= nil and prefs.calm()) then return #joined end
    local count = Kit.typed(joined, pop.reasonAt or pop.start, 90)
    return count
end

function Bar.paintCard(layer, L, view, fraction, direction, pop, a, now, final)
    local Kit = ProjectALife.UI2Kit
    local x, y, w, pad = L.x, L.y, L.w, L.pad
    local accent = Bar.color(view.accent)
    Kit.rect(layer, x, y, w, L.h, Bar.color("ink"), a)
    Kit.frame(layer, x, y, w, L.h, Bar.color("frame"), a)
    Kit.rect(layer, x, y, 4, L.h, accent, a)
    local tone = Bar.color(Bar.toneName(pop, final))
    local cx, inner, top = x + pad + 4, w - pad * 2 - 4, y + pad
    local changed = pop.transition ~= nil
    local heading, headTone = ProjectALife.Text.ui("REPUTATION"), Bar.color("dim")
    if changed then heading, headTone = ProjectALife.Text.ui("NEW STANDING"), Bar.color("optImportant") end
    Kit.text(layer, heading, cx, top, headTone, a)
    if final.score ~= nil then
        Kit.textRight(layer, ProjectALife.Text.ui("Score {score}", { score = Icons.signed(final.score) }), x + w - pad, top, Bar.color("dim"), a)
    end
    local ry = top + L.label + 4
    local numberW = 0
    if pop.delta ~= nil then
        local amount = Icons.deltaText(pop.delta)
        Kit.shadow(layer, amount, cx, ry, tone, a, Bar.bigFont())
        numberW = Kit.measure(Bar.bigFont(), amount) + 12
    end
    local titleTone = Bar.color("text")
    if changed then titleTone = Bar.color("optImportant") end
    local titleFont = Bar.titleFont()
    Kit.text(layer, Kit.fit(titleFont, final.title or "", inner - numberW - 24), cx + numberW,
        ry + math.floor((L.row - Kit.fontH(titleFont)) / 2), titleTone, a, titleFont)
    if pop.delta ~= nil and pop.delta ~= 0 then
        local side = "right"
        if pop.delta < 0 then side = "left" end
        Kit.chevron(layer, x + w - pad - 8, ry + math.floor(L.row / 2) - 4, 5, side, tone, a)
    end
    local by = ry + L.row + 8
    local from, shown = Bar.span(pop, final, Bar.animT(pop, now))
    Bar.drawBar(layer, cx, by, inner, L.barH, from, shown, tone, a)
    Bar.drawScale(layer, cx, by + L.barH + 4, inner, a)
    if L.lines > 0 then
        local lines = Bar.reasonLines(pop, inner)
        local left = Bar.typedCount(pop, lines)
        local py = by + L.barH + 4 + L.label + 8
        for index = 1, math.min(#lines, L.lines) do
            local take = math.min(#lines[index], left)
            left = left - take
            if take > 0 then
                local c = Bar.color("text")
                if index > 1 then c = Bar.color("dim") end
                Kit.text(layer, Kit.cut(lines[index], take), cx, py + (index - 1) * L.label, c, a)
            end
        end
    end
    if changed then
        local age = now - pop.start
        if age < Bar.flashMs then
            Kit.rect(layer, x, y, w, L.h, Bar.color("optImportant"), 0.3 * a * (1 - age / Bar.flashMs))
        end
    end
end

function Bar.paint(layer, sw, sh, dt, now)
    if now >= Bar.shownUntil then return end
    if not Bar.takesOver() then return end
    local pop = Bar.pop
    if pop == nil then return end
    local fraction, view = Bar.progressAt(now)
    if view == nil then return end
    local a = Bar.alpha(now) * ProjectALife.TalkUi.opacity()
    if a <= 0.01 then return end
    Bar.metrics.painted = Bar.metrics.painted + 1
    local base = Bar.layout(sw, sh, 0, nil)
    local lines = Bar.reasonLines(pop, base.w - base.pad * 2 - 4)
    local L = Bar.layout(sw, sh, #lines, Bar.avoidRect())
    Bar.paintCard(layer, L, view, fraction, pop.direction, pop, a, now, pop.new)
end

function Bar.requestSync(now)
    if Bar.rep ~= nil then return false end
    if now - Bar.requestAt < Bar.requestGapMs then return false end
    Bar.requestAt = now
    local store = ProjectALife.StatusStore
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if store == nil or type(store.request) ~= "function" or player == nil then return false end
    Bar.metrics.requests = Bar.metrics.requests + 1
    return pcall(store.request, player)
end

function Bar.statusWord(status)
    if status == "hostile" then return ProjectALife.Text.ui("Hostile") end
    if status == "careful" then return ProjectALife.Text.ui("Careful") end
    if status == "friendly" then return ProjectALife.Text.ui("Friendly") end
    return ProjectALife.Text.ui("Neutral")
end

function Bar.factionRows()
    local reputation = Bar.rep
    local list = {}
    local relations = type(reputation) == "table" and reputation.relations or nil
    if type(relations) ~= "table" then return list end
    for _, entry in ipairs(relations) do
        if type(entry) == "table" and type(entry.status) == "string" and entry.status ~= "" then
            local name = entry.factionName or entry.factionId
            if name ~= nil and tostring(name) ~= "" then list[#list + 1] = { name = tostring(name), status = entry.status } end
        end
    end
    return list
end

function Bar.historyLine(entry)
    local reason = Progress.reason(entry.cause)
    if reason == nil or not Progress.showReasons() then reason = ProjectALife.Text.ui("Reputation changed") end
    return reason
end

function Bar.drawHistory(win, x, y, w, h, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local u = Kit.fontH(UIFont.Small)
    local top = y
    y = y + Ch.section(win, x, y, w, ProjectALife.Text.ui("RECENT CHANGES"), a, UIFont.Small) + Ch.px(4)
    local list = Progress.recent()
    if #list == 0 then
        Kit.text(win, ProjectALife.Text.ui("Nothing has changed yet"), x, y, Bar.color("faint"), a)
        Kit.text(win, Kit.fit(UIFont.Small, ProjectALife.Text.ui("Helping, robbing and killing move this score."), w), x, y + u + Ch.px(6), Bar.color("dim"), a)
        return
    end
    local rowH = u + Ch.px(12)
    local step = rowH + Ch.px(3)
    local fits = math.max(1, math.min(#list, math.floor((h - (y - top) + Ch.px(3)) / step)))
    for index = 1, fits do
        local entry = list[index]
        local tone = entry.delta > 0 and Bar.color("green") or Bar.color("red")
        local amount = Icons.deltaText(entry.delta)
        local amountW = Ch.boldWidth(UIFont.Small, amount)
        local clock = Progress.clockText(entry.clock)
        local clockW = Kit.measure(UIFont.Small, clock)
        local ty = y + math.floor((rowH - u) / 2)
        Kit.rect(win, x, y, w, rowH, tone, 0.05 * a)
        Kit.rect(win, x, y, 2, rowH, tone, 0.6 * a)
        Kit.text(win, clock, x + Ch.px(12), ty, Bar.color("faint"), a)
        Ch.boldText(win, amount, x + w - amountW - Ch.px(10), ty, tone, a, UIFont.Small)
        Kit.text(win, Kit.fit(UIFont.Small, Bar.historyLine(entry), math.max(20, w - amountW - clockW - Ch.px(46))),
            x + Ch.px(12) + clockW + Ch.px(12), ty, Bar.color("text"), a)
        y = y + step
    end
end

function Bar.drawFactions(win, x, y, w, h, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local rows = Bar.factionRows()
    if #rows == 0 then return y end
    local u = Kit.fontH(UIFont.Small)
    local top = y
    y = y + Ch.section(win, x, y, w, ProjectALife.Text.ui("FACTION STANDING"), a, UIFont.Small) + Ch.px(4)
    local rowH = u + Ch.px(12)
    local step = rowH + Ch.px(3)
    local fits = math.max(0, math.floor((h - (y - top) + Ch.px(3)) / step))
    local theme = ProjectALife.UI2Theme
    for index = 1, math.min(#rows, fits) do
        local row = rows[index]
        local word = Bar.statusWord(row.status)
        local tone = theme.stanceColor(row.status)
        local bw = Ch.badgeWidth(word, UIFont.Small)
        Kit.rect(win, x, y, 2, rowH, tone, 0.6 * a)
        Ch.badge(win, x + w - bw - Ch.px(4), y + Ch.px(3), rowH - Ch.px(6), word, tone, a, UIFont.Small)
        Kit.text(win, Kit.fit(UIFont.Small, row.name, math.max(20, w - bw - Ch.px(32))), x + Ch.px(12), y + math.floor((rowH - u) / 2), Bar.color("text"), a)
        y = y + step
    end
    return y
end

function Bar.ladder(win, x, y, w, view, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local u = Kit.fontH(UIFont.Small)
    local rows = Levels.rows
    local count = #rows
    local gap = Ch.px(3)
    local cell = math.floor((w - gap * (count - 1)) / count)
    local cellH = Ch.px(16)
    local neutral = Levels.neutralIndex()
    local red, cyan, hair = Bar.color("red"), Bar.color("optCyan"), Bar.color("hair")
    for index = 1, count do
        local cx = x + (index - 1) * (cell + gap)
        local level = index - neutral
        local tone = hair
        if level > 0 then tone = cyan elseif level < 0 then tone = red end
        local reached = (level == 0) or (view.level > 0 and level > 0 and level <= view.level) or (view.level < 0 and level < 0 and level >= view.level)
        Kit.rect(win, cx, y, cell, cellH, tone, (reached and 0.85 or 0.16) * a)
        if index == view.index then
            Kit.frame(win, cx - 2, y - 2, cell + 4, cellH + 4, Bar.color("optLight"), a)
            Kit.diamond(win, cx + math.floor(cell / 2), y - Ch.px(10), 4, Bar.color("optImportant"), a)
        end
        local label = Progress.levelText(level)
        Kit.text(win, label, cx + math.floor((cell - Kit.measure(UIFont.Small, label)) / 2), y + cellH + Ch.px(5), index == view.index and Bar.color("text") or Bar.color("faint"), a)
    end
    return cellH + u + Ch.px(12)
end

function Bar.reach(view)
    local lines = {}
    if view.score == nil then return lines end
    local personal = type(Bar.rep) == "table" and Bar.rep.personal or nil
    local lo, hi = view.index, view.index
    if type(personal) == "table" then
        if tonumber(personal.reachedMin) ~= nil then lo = math.min(lo, tonumber(personal.reachedMin)) end
        if tonumber(personal.reachedMax) ~= nil then hi = math.max(hi, tonumber(personal.reachedMax)) end
    end
    local up, down = View.reach(view.index, view.score, lo, hi)
    if up ~= nil then lines[#lines + 1] = { up = true, text = up } end
    if down ~= nil then lines[#lines + 1] = { up = false, text = down } end
    return lines
end

function Bar.drawTab(win, x, y, w, h, a)
    local second = ProjectALife.UI2RepBar2
    if second ~= nil and second.on() then return second.draw(win, x, y, w, h, a) end
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local now = Bar.now()
    local u, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local view = Bar.snapshot(now)
    if view == nil then
        Bar.requestSync(now)
        Kit.text(win, ProjectALife.Text.ui("Waiting for the server"), x + 4, y + 4, Bar.color("faint"), a)
        return
    end
    local wide = w >= Ch.px(560)
    local gutter = Ch.px(28)
    local leftW = wide and math.floor(w * 0.5) - math.floor(gutter / 2) or w
    local accent = Bar.color(view.accent)
    local gold = Bar.color("optImportant")
    local ly = y + Ch.section(win, x, y, leftW, ProjectALife.Text.ui("REPUTATION"), a, UIFont.Small) + Ch.px(6)
    Ch.softText(win, view.text, x, ly, gold, a, UIFont.Large)
    local numberW = Kit.measure(UIFont.Large, view.text)
    Kit.text(win, Kit.fit(UIFont.Medium, view.title or "", leftW - numberW - Ch.px(50)), x + numberW + Ch.px(14),
        ly + math.floor((large - med) / 2) + 2, Bar.color("text"), a, UIFont.Medium)
    local side = Progress.arrow(Bar.lastDirection)
    if side ~= nil then Kit.chevron(win, x + leftW - Ch.px(12), ly + math.floor(large / 2) - 4, 5, side, accent, a) end
    ly = ly + large + Ch.px(12)
    if view.fraction ~= nil then
        ly = ly + Ch.px(20) + Bar.ladder(win, x, ly + Ch.px(20), leftW, view, a)
        for _, line in ipairs(Bar.reach(view)) do
            local c = line.up and Bar.color("optCyan") or Bar.color("red")
            Kit.chevron(win, x, ly + math.floor(u / 2) - 3, 3, line.up and "right" or "left", c, a)
            Kit.text(win, Kit.fit(UIFont.Small, line.text, leftW - Ch.px(16)), x + Ch.px(14), ly, Bar.color("text"), a)
            ly = ly + u + Ch.px(6)
        end
        Kit.text(win, Kit.fit(UIFont.Small, View.unitNote(), leftW), x, ly, Bar.color("faint"), a)
        ly = ly + u + Ch.px(10)
    else
        Kit.text(win, ProjectALife.Text.ui("The score is hidden on this server"), x, ly, Bar.color("faint"), a)
        ly = ly + u + Ch.px(6)
    end
    local blurb = Levels.blurb(view.id)
    if blurb ~= nil then
        ly = ly + Ch.section(win, x, ly, leftW, ProjectALife.Text.ui("WHAT THIS MEANS"), a, UIFont.Small) + Ch.px(4)
        local lines = Kit.wrap(UIFont.Small, ProjectALife.Text.ui(blurb), leftW)
        for index = 1, math.min(#lines, 3) do
            Kit.text(win, lines[index], x, ly, Bar.color("dim"), a)
            ly = ly + u + 2
        end
        ly = ly + Ch.px(14)
    end
    if wide then
        local rx = x + leftW + gutter
        local rw = w - leftW - gutter
        Kit.rect(win, rx - math.floor(gutter / 2), y, 1, h, Bar.color("line"), 0.6 * a)
        Bar.drawHistory(win, rx, y, rw, h, a)
        Bar.drawFactions(win, x, ly, leftW, y + h - ly, a)
    else
        local hy = Bar.drawFactions(win, x, ly, w, y + h - ly, a)
        Bar.drawHistory(win, x, hy + Ch.px(8), w, y + h - hy - Ch.px(8), a)
    end
end

function Bar.onStart()
    Bar.reset()
end

ProjectALife.UI2Hud.register("repBar", 45, Bar.paint)

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Bar.onStart)) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(ProjectALife.TalkUi.guarded(Bar.reset))) end
end

return Bar
