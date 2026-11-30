require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2RepProgress"
require "ProjectALife/UI2/ALifeUI2RepBar"
require "ProjectALife/Interface/ALifeRepView"

ProjectALife = ProjectALife or {}

local Tab = { built = nil, builds = 0, paints = 0 }
ProjectALife.UI2RepBar2 = Tab

function Tab.on()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("journalbtn_repbar") == true
end

function Tab.toneOf(level)
    if level > 0 then return "optCyan" end
    if level == 0 then return "hair" end
    if level >= -2 then return "amber" end
    return "red"
end

function Tab.whole(raw)
    return math.max(1, math.floor(math.abs(raw) / 10 + 0.5))
end

function Tab.reach(view)
    local Levels, Icons, Bar = ProjectALife.RepLevels, ProjectALife.RepIcons, ProjectALife.UI2RepBar
    local rows, lines = Levels.rows, {}
    local personal = type(Bar.rep) == "table" and Bar.rep.personal or nil
    local lo, hi = view.index, view.index
    if type(personal) == "table" then
        if tonumber(personal.reachedMin) ~= nil then lo = math.min(lo, tonumber(personal.reachedMin)) end
        if tonumber(personal.reachedMax) ~= nil then hi = math.max(hi, tonumber(personal.reachedMax)) end
    end
    local text = ProjectALife.Text
    if rows[view.index + 1] ~= nil then
        local target = rows[view.index + 1].min
        local lens = ProjectALife.RepView
        if lens ~= nil and type(lens.upAt) == "function" then target = lens.upAt(view.index) or target end
        local vars = { score = Icons.signed(target), left = tostring(Tab.whole(target - view.score)) }
        if view.index + 1 <= hi then
            vars.name = Levels.name(rows[view.index + 1].id)
            lines[#lines + 1] = { up = true, text = text.ui("Up: {name} at {score}, {left} to go", vars) }
        else
            lines[#lines + 1] = { up = true, text = text.ui("Up: a new level at {score}, {left} to go", vars) }
        end
    end
    if view.index > 1 then
        local target = rows[view.index].min
        local lens = ProjectALife.RepView
        if lens ~= nil and type(lens.downAt) == "function" then target = lens.downAt(view.index) or target end
        local vars = { score = Icons.signed(target), left = tostring(Tab.whole(view.score - target + 1)) }
        if view.index - 1 >= lo then
            vars.name = Levels.name(rows[view.index - 1].id)
            lines[#lines + 1] = { up = false, text = text.ui("Down: {name} below {score}, {left} to go", vars) }
        else
            lines[#lines + 1] = { up = false, text = text.ui("Down: a lower level below {score}, {left} to go", vars) }
        end
    end
    return lines
end

function Tab.lastOf()
    local list = ProjectALife.RepProgress.history
    return list[#list], #list
end

function Tab.same(C, view, w, h)
    if C == nil or C.w ~= w or C.h ~= h or C.score ~= view.score or C.levelId ~= view.id then return false end
    local Bar, Ch, Kit = ProjectALife.UI2RepBar, ProjectALife.UI2Chrome, ProjectALife.UI2Kit
    local rep = Bar.rep
    local relations = type(rep) == "table" and rep.relations or nil
    local last, count = Tab.lastOf()
    if C.rep ~= rep or C.relations ~= relations or C.histLast ~= last or C.histCount ~= count then return false end
    if C.px100 ~= Ch.px(100) or C.fontS ~= Kit.fontH(UIFont.Small) or C.reasons ~= ProjectALife.RepProgress.showReasons() then return false end
    return true
end

function Tab.labelsFor(barW)
    local Kit, Levels, Icons, View, Ch = ProjectALife.UI2Kit, ProjectALife.RepLevels, ProjectALife.RepIcons, ProjectALife.RepView, ProjectALife.UI2Chrome
    local list = {}
    local function add(score, priority)
        local text = Icons.signed(score)
        local width = Kit.measure(UIFont.Small, text)
        local at = View.posOf(score, 0, barW)
        local left = math.max(0, math.min(barW - width, at - math.floor(width / 2)))
        list[#list + 1] = { text = text, x = left, w = width, priority = priority }
    end
    add(Levels.scoreMin, 1)
    add(Levels.scoreMax, 1)
    for index = 2, #Levels.rows do add(Levels.rows[index].min, 2) end
    add(0, 3)
    local gap = Ch.px(5)
    local kept = {}
    for priority = 1, 3 do
        for _, item in ipairs(list) do
            if item.priority == priority then
                local clear = true
                for _, other in ipairs(kept) do
                    if item.x < other.x + other.w + gap and other.x < item.x + item.w + gap then clear = false break end
                end
                if clear then kept[#kept + 1] = item end
            end
        end
    end
    return kept
end

function Tab.build(view, w, h)
    local Kit, Ch, Bar = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2RepBar
    local Levels, Icons, Progress, View = ProjectALife.RepLevels, ProjectALife.RepIcons, ProjectALife.RepProgress, ProjectALife.RepView
    local px = Ch.px
    local u, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local last, count = Tab.lastOf()
    local rep = Bar.rep
    local C = { w = w, h = h, score = view.score, levelId = view.id, rep = rep, relations = type(rep) == "table" and rep.relations or nil,
        histLast = last, histCount = count, px100 = px(100), fontS = u, reasons = Progress.showReasons(), u = u }
    local wide = w >= px(560)
    local gutter = px(28)
    local leftW = wide and (math.floor(w * 0.5) - math.floor(gutter / 2)) or w
    C.wide, C.leftW, C.gutter = wide, leftW, gutter
    C.tone = Tab.toneOf(view.level)
    C.title = Kit.fit(UIFont.Large, view.title or "", leftW)
    local headText = ProjectALife.Text.ui("YOUR REPUTATION")
    C.head = { text = headText, w = Ch.boldWidth(UIFont.Small, headText, 0) + px(10) }
    local ly = u + px(8)
    if view.score ~= nil then
        C.scoreText = Icons.signed(view.score)
        C.scoreW = Kit.measure(UIFont.Large, C.scoreText)
        C.title = Kit.fit(UIFont.Medium, view.title or "", math.max(30, leftW - C.scoreW - px(18)))
        C.scoreY = ly
        ly = ly + large + px(4)
        local entry = last
        if entry ~= nil then
            C.lastLabel = ProjectALife.Text.ui("Last change")
            C.lastLabelW = Kit.measure(UIFont.Small, C.lastLabel)
            C.lastAmount = Icons.deltaText(entry.delta)
            C.lastAmountW = Ch.boldWidth(UIFont.Small, C.lastAmount, 0)
            C.lastTone = entry.delta > 0 and "optCyan" or "red"
            C.lastWhen = Progress.clockText(entry.clock)
            C.lastY = ly
            ly = ly + u + px(6)
        end
        ly = ly + px(14)
        C.barY, C.barH, C.barW = ly + px(8), px(14), leftW
        C.zeroX = View.posOf(0, 0, leftW)
        C.scoreX = View.posOf(view.score, 0, leftW)
        C.segs = {}
        local rows, neutral = Levels.rows, Levels.neutralIndex()
        local lo, hi = math.min(C.zeroX, C.scoreX), math.max(C.zeroX, C.scoreX)
        for index = 1, #rows do
            local from = View.posOf(rows[index].min, 0, leftW)
            local to = index == #rows and leftW or View.posOf(rows[index + 1].min, 0, leftW)
            local seg = { x = from, w = math.max(1, to - from), tone = Tab.toneOf(index - neutral), current = index == view.index }
            local a, b = math.max(from, lo), math.min(to, hi)
            if b > a then seg.fx, seg.fw = a, b - a end
            C.segs[index] = seg
        end
        C.labels = Tab.labelsFor(leftW)
        C.labelY = C.barY + C.barH + px(6)
        ly = C.labelY + u + px(12)
        C.reach = {}
        for _, line in ipairs(Tab.reach(view)) do
            C.reach[#C.reach + 1] = { up = line.up, text = Kit.fit(UIFont.Small, line.text, leftW - px(18)) }
        end
        C.reachY = ly
        ly = ly + #C.reach * (u + px(6))
        C.note = Kit.wrap(UIFont.Small, View.unitNote(), leftW)
        while #C.note > 2 do table.remove(C.note) end
        C.noteY = ly
        ly = ly + #C.note * (u + 2) + px(10)
    else
        C.hidden = ProjectALife.Text.ui("The score is hidden on this server")
        C.scoreY = ly
        ly = ly + large + px(8)
        C.hiddenY = ly
        ly = ly + u + px(10)
    end
    local blurb = Levels.blurb(view.id)
    if blurb ~= nil and ly + u * 2 + px(24) <= h then
        local text = ProjectALife.Text.ui("WHAT THIS MEANS")
        C.blurbHead = { text = text, w = Ch.boldWidth(UIFont.Small, text, 0) + px(10), y = ly }
        ly = ly + u + px(8)
        C.blurb = Kit.wrap(UIFont.Small, ProjectALife.Text.ui(blurb), leftW)
        local room = math.max(1, math.floor((h - ly) / (u + 2)))
        while #C.blurb > math.min(3, room) do table.remove(C.blurb) end
        C.blurbY = ly
        ly = ly + #C.blurb * (u + 2) + px(14)
    end
    local factions = Bar.factionRows()
    local fx, fy, fw = 0, ly, leftW
    local hx, hy, hw, hh = 0, 0, w, 0
    if #factions > 0 and fy + u + px(12) + u + px(12) <= h then
        local text = ProjectALife.Text.ui("FACTION STANDING")
        C.facHead = { text = text, w = Ch.boldWidth(UIFont.Small, text, 0) + px(10), y = fy }
        local rowH = u + px(12)
        local step = rowH + px(3)
        local top = fy + u + px(8)
        local fits = math.max(0, math.min(#factions, math.floor((h - top + px(3)) / step)))
        C.fac = {}
        for index = 1, fits do
            local row = factions[index]
            local word = string.upper(Bar.statusWord(row.status))
            local chipW = Kit.measure(UIFont.Small, word) + px(18)
            C.fac[index] = { y = top + (index - 1) * step, h = rowH, word = word, chipW = chipW,
                name = Kit.fit(UIFont.Small, row.name, math.max(20, fw - chipW - px(32))), tone = ProjectALife.UI2Theme.stanceColor(row.status) }
        end
        ly = top + fits * step + px(8)
    end
    if wide then
        hx, hy, hw, hh = leftW + gutter, 0, w - leftW - gutter, h
    else
        hx, hy, hw, hh = 0, ly + px(4), w, h - ly - px(4)
    end
    if hh >= u * 2 + px(24) then Tab.buildHistory(C, hx, hy, hw, hh) end
    return C
end

function Tab.buildHistory(C, x, y, w, h)
    local Kit, Ch, Icons, Progress = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepIcons, ProjectALife.RepProgress
    local px, u = Ch.px, C.u
    local text = ProjectALife.Text.ui("RECENT CHANGES")
    C.hist = { x = x, y = y, w = w, rows = {} }
    C.hist.headItem = { text = text, w = Ch.boldWidth(UIFont.Small, text, 0) + px(10) }
    local top = y + u + px(8)
    local list = Progress.recent()
    if #list == 0 then
        C.hist.empty = ProjectALife.Text.ui("Nothing has changed yet")
        C.hist.hint = Kit.fit(UIFont.Small, ProjectALife.Text.ui("Helping, robbing and killing move this score."), w)
        C.hist.emptyY = top
        return
    end
    local cursor = top
    local bar = ProjectALife.UI2RepBar
    for index = 1, #list do
        local entry = list[index]
        local amount = Icons.deltaText(entry.delta)
        local amountW = Ch.boldWidth(UIFont.Small, amount, 0)
        local clock = Progress.clockText(entry.clock)
        local clockW = Kit.measure(UIFont.Small, clock)
        local room = math.max(30, w - amountW - clockW - px(46))
        local lines = Kit.wrap(UIFont.Small, bar.historyLine(entry), room)
        while #lines > 2 do table.remove(lines) end
        if #lines == 2 then lines[2] = Kit.fit(UIFont.Small, lines[2], room) end
        lines[1] = Kit.fit(UIFont.Small, lines[1] or "", room)
        local rowH = #lines * u + px(12)
        if cursor + rowH > y + h then break end
        C.hist.rows[#C.hist.rows + 1] = { y = cursor, h = rowH, amount = amount, amountW = amountW, clock = clock, clockW = clockW,
            lines = lines, tone = entry.delta > 0 and "optCyan" or "red" }
        cursor = cursor + rowH + px(3)
    end
end

function Tab.heading(win, item, x, y, w, a)
    local Kit, Ch, Bar = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2RepBar
    Ch.boldText(win, item.text, x, y, Bar.color("dim"), a, UIFont.Small, 0)
    if item.w < w then Kit.rect(win, x + item.w, y + math.floor(ProjectALife.UI2Kit.fontH(UIFont.Small) / 2), w - item.w, 1, Bar.color("line"), 0.6 * a) end
end

function Tab.paintBar(win, C, x, top, a)
    local Kit, Bar = ProjectALife.UI2Kit, ProjectALife.UI2RepBar
    local y, h, w = top + C.barY, C.barH, C.barW
    Kit.rect(win, x, y, w, h, Bar.color("black"), 0.8 * a)
    local segs = C.segs
    for index = 1, #segs do
        local seg = segs[index]
        local tone = Bar.color(seg.tone)
        Kit.rect(win, x + seg.x, y, seg.w, h, tone, 0.2 * a)
        if seg.fw ~= nil then Kit.rect(win, x + seg.fx, y, seg.fw, h, tone, 0.85 * a) end
    end
    for index = 2, #segs do Kit.rect(win, x + segs[index].x, y, 1, h, Bar.color("black"), 0.7 * a) end
    local px = ProjectALife.UI2Chrome.px
    Kit.rect(win, x + C.zeroX, y - px(3), 1, h + px(6), Bar.color("hair"), 0.9 * a)
    Kit.frame(win, x, y, w, h, Bar.color("line"), 0.8 * a)
    for index = 1, #segs do
        local seg = segs[index]
        if seg.current then Kit.frame(win, x + seg.x, y - 1, seg.w + 1, h + 2, Bar.color("optLight"), 0.9 * a) end
    end
    Kit.rect(win, x + C.scoreX - 1, y - px(4), 2, h + px(8), Bar.color("optLight"), a)
    Kit.diamond(win, x + C.scoreX, y - px(9), 4, Bar.color("optLight"), a)
    local labels = C.labels
    for index = 1, #labels do
        local item = labels[index]
        Kit.text(win, item.text, x + item.x, top + C.labelY, Bar.color("faint"), a)
    end
end

function Tab.paintLeft(win, C, x, y, a)
    local Kit, Ch, Bar = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2RepBar
    local px, u = Ch.px, C.u
    local large, med = Kit.fontH(UIFont.Large), Kit.fontH(UIFont.Medium)
    local tone = Bar.color(C.tone == "hair" and "text" or C.tone)
    Tab.heading(win, C.head, x, y, C.leftW, a)
    if C.scoreText ~= nil then
        Ch.softText(win, C.scoreText, x, y + C.scoreY, tone, a, UIFont.Large)
        Kit.text(win, C.title, x + C.scoreW + px(14), y + C.scoreY + math.floor((large - med) / 2) + 2, Bar.color("text"), a, UIFont.Medium)
        if C.lastAmount ~= nil then
            local ty = y + C.lastY
            Kit.text(win, C.lastLabel, x, ty, Bar.color("faint"), a)
            local ax = x + C.lastLabelW + px(8)
            Ch.boldText(win, C.lastAmount, ax, ty, Bar.color(C.lastTone), a, UIFont.Small, 0)
            Kit.text(win, C.lastWhen, ax + C.lastAmountW + px(8), ty, Bar.color("faint"), a)
        end
        Tab.paintBar(win, C, x, y, a)
        for index = 1, #C.reach do
            local line = C.reach[index]
            local ry = y + C.reachY + (index - 1) * (u + px(6))
            local c = line.up and Bar.color("optCyan") or Bar.color("amber")
            Kit.chevron(win, x, ry + math.floor(u / 2) - 3, 4, line.up and "right" or "left", c, a)
            Kit.text(win, line.text, x + px(16), ry, Bar.color("text"), a)
        end
        for index = 1, #C.note do Kit.text(win, C.note[index], x, y + C.noteY + (index - 1) * (u + 2), Bar.color("faint"), a) end
    else
        Ch.softText(win, C.title, x, y + C.scoreY, Bar.color("text"), a, UIFont.Large)
        Kit.text(win, C.hidden, x, y + C.hiddenY, Bar.color("faint"), a)
    end
    if C.blurb ~= nil then
        Tab.heading(win, C.blurbHead, x, y + C.blurbHead.y, C.leftW, a)
        for index = 1, #C.blurb do Kit.text(win, C.blurb[index], x, y + C.blurbY + (index - 1) * (u + 2), Bar.color("dim"), a) end
    end
    if C.facHead ~= nil then
        Tab.heading(win, C.facHead, x, y + C.facHead.y, C.leftW, a)
        for _, row in ipairs(C.fac) do
            local ry = y + row.y
            Kit.rect(win, x, ry, 2, row.h, row.tone, 0.6 * a)
            local cx = x + C.leftW - row.chipW - px(4)
            Kit.rect(win, cx, ry + px(3), row.chipW, row.h - px(6), row.tone, 0.14 * a)
            Kit.frame(win, cx, ry + px(3), row.chipW, row.h - px(6), row.tone, 0.8 * a)
            Kit.text(win, row.word, cx + px(9), ry + math.floor((row.h - u) / 2), row.tone, a)
            Kit.text(win, row.name, x + px(12), ry + math.floor((row.h - u) / 2), Bar.color("text"), a)
        end
    end
end

function Tab.paintHistory(win, C, x, y, a)
    local Kit, Ch, Bar = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2RepBar
    local hist, px, u = C.hist, ProjectALife.UI2Chrome.px, C.u
    local hx = x + hist.x
    Tab.heading(win, hist.headItem, hx, y + hist.y, hist.w, a)
    if hist.empty ~= nil then
        Kit.text(win, hist.empty, hx, y + hist.emptyY, Bar.color("faint"), a)
        Kit.text(win, hist.hint, hx, y + hist.emptyY + u + px(6), Bar.color("dim"), a)
        return
    end
    for _, row in ipairs(hist.rows) do
        local ry = y + row.y
        local tone = Bar.color(row.tone)
        Kit.rect(win, hx, ry, hist.w, row.h, tone, 0.05 * a)
        Kit.rect(win, hx, ry, 2, row.h, tone, 0.6 * a)
        local ty = ry + px(6)
        Kit.text(win, row.clock, hx + px(12), ty, Bar.color("faint"), a)
        Ch.boldText(win, row.amount, hx + hist.w - row.amountW - px(10), ty, tone, a, UIFont.Small, 0)
        local tx = hx + px(12) + row.clockW + px(12)
        for index = 1, #row.lines do Kit.text(win, row.lines[index], tx, ty + (index - 1) * u, Bar.color("text"), a) end
    end
end

function Tab.draw(win, x, y, w, h, a)
    local v2 = ProjectALife.UI2RepTab
    if v2 ~= nil and type(v2.on) == "function" and v2.on() then return v2.draw(win, x, y, w, h, a) end
    local Kit, Bar = ProjectALife.UI2Kit, ProjectALife.UI2RepBar
    local now = Bar.now()
    local view = Bar.snapshot(now)
    if view == nil then
        Bar.requestSync(now)
        Kit.text(win, ProjectALife.Text.ui("Waiting for the server"), x + 4, y + 4, Bar.color("faint"), a)
        return
    end
    local C = Tab.built
    if not Tab.same(C, view, w, h) then
        C = Tab.build(view, w, h)
        Tab.built = C
        Tab.builds = Tab.builds + 1
    end
    Tab.paints = Tab.paints + 1
    Tab.paintLeft(win, C, x, y, a)
    if C.wide then
        local divider = C.leftW + math.floor(C.gutter / 2)
        Kit.rect(win, x + divider, y, 1, h, Bar.color("line"), 0.6 * a)
    end
    if C.hist ~= nil then Tab.paintHistory(win, C, x, y, a) end
end

function Tab.reset()
    Tab.built = nil
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Tab.reset) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Tab.reset)) end
end

return Tab
