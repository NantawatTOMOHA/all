require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2RepProgress"
require "ProjectALife/UI2/ALifeUI2RepBar"
require "ProjectALife/UI2/ALifeUI2RepBar2"
require "ProjectALife/UI2/ALifeUI2RepTabModel"
require "ProjectALife/Interface/ALifeRepView"

ProjectALife = ProjectALife or {}

local Tab = {
    built = nil, builds = 0, paints = 0, rulesOpen = nil, picked = nil, factionShare = 0.45, factionMax = 6, logKeep = 5, cardLines = 7,
    pullAt = -1000000, pullGapMs = 4000, drawnAt = -1000000, staleMs = 1500, pulledCount = -1, want = true, pulls = 0,
}
ProjectALife.UI2RepTab = Tab

function Tab.on()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("reptab_v2") == true
end

function Tab.mouse(win)
    if win == nil or type(win.getMouseX) ~= "function" or type(win.getMouseY) ~= "function" then return nil, nil end
    return win:getMouseX(), win:getMouseY()
end

function Tab.pull(now)
    local count = #ProjectALife.RepProgress.history
    if now - Tab.drawnAt > Tab.staleMs or count ~= Tab.pulledCount then Tab.want = true end
    Tab.drawnAt = now
    if not Tab.want or now - Tab.pullAt < Tab.pullGapMs then return false end
    Tab.want, Tab.pullAt, Tab.pulledCount = false, now, count
    local store = ProjectALife.StatusStore
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if store == nil or type(store.request) ~= "function" or player == nil then return false end
    Tab.pulls = Tab.pulls + 1
    return pcall(store.request, player)
end

function Tab.key(view, w, h, focus)
    local Bar, Ch, Kit, Progress = ProjectALife.UI2RepBar, ProjectALife.UI2Chrome, ProjectALife.UI2Kit, ProjectALife.RepProgress
    local rep = Bar.rep
    local personal = type(rep) == "table" and rep.personal or nil
    local list = Progress.history
    return { w = w, h = h, score = view.score, levelId = view.id, rep = rep, personal = personal,
        relations = type(rep) == "table" and rep.relations or nil, log = type(personal) == "table" and personal.log or nil,
        histLast = list[#list], histCount = #list, px100 = Ch.px(100), fontS = Kit.fontH(UIFont.Small),
        reasons = Progress.showReasons(), rulesOpen = Tab.rulesOpen, focus = focus }
end

Tab.keyNames = { "w", "h", "score", "levelId", "rep", "personal", "relations", "log", "histLast", "histCount", "px100", "fontS", "reasons", "rulesOpen", "focus" }

function Tab.same(C, K)
    if C == nil or C.key == nil then return false end
    for _, name in ipairs(Tab.keyNames) do
        if C.key[name] ~= K[name] then return false end
    end
    return true
end

function Tab.arrow(el, cx, y, size, up, c, a)
    local Kit = ProjectALife.UI2Kit
    for i = 0, size - 1 do
        local half = up and i or (size - 1 - i)
        Kit.rect(el, cx - half, y + i, half * 2 + 1, 1, c, a)
    end
end

function Tab.segmentAt(C, x, y, mx, my)
    if C == nil or C.segs == nil or mx == nil then return nil end
    local top, bottom = y + C.barY - C.px6, y + C.barY + C.barH + C.px6
    if my < top or my > bottom then return nil end
    for _, seg in ipairs(C.segs) do
        if mx >= x + seg.x and mx < x + seg.x + seg.w then return seg.index end
    end
    return nil
end

function Tab.build(view, w, h, K)
    local Kit, Ch, M, Progress = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepTabModel, ProjectALife.RepProgress
    local px = Ch.px
    local u = Kit.fontH(UIFont.Small)
    local C = { key = K, u = u, med = Kit.fontH(UIFont.Medium), large = Kit.fontH(UIFont.Large), px6 = px(6), focus = K.focus }
    C.logRows, C.serverLog = M.logRows(K.rep, Progress.recent(), K.reasons)
    C.wide = w >= px(600)
    C.gutter = px(28)
    C.leftW = C.wide and (math.floor(w * 0.5) - math.floor(C.gutter / 2)) or w
    local ly = Tab.buildHeader(C, view, C.leftW)
    ly = Tab.buildBar(C, view, C.leftW, ly)
    local cardRegion = px(26) + C.med + Tab.cardLines * (u + 2)
    local open = Tab.rulesOpen
    if open == nil then
        open = false
        if C.wide then
            Tab.buildRules(C, C.leftW, h, true)
            open = ly + cardRegion + px(12) + C.rules.h <= h
        end
    end
    Tab.buildRules(C, C.leftW, h, open)
    C.ladder = nil
    if C.wide then
        C.rules.y = h - C.rules.h
        local room = math.min(cardRegion, C.rules.y - px(12) - ly)
        Tab.buildCard(C, view, 0, ly, C.leftW, room, true)
        local top = ly + room + px(12)
        Tab.buildLadder(C, view, 0, top, C.leftW, C.rules.y - px(10) - top)
        Tab.buildRight(C, C.leftW + C.gutter, 0, w - C.leftW - C.gutter, h)
    else
        local room = math.min(u * 4 + C.med + px(30), h - ly - C.rules.h - px(12) - (u * 3 + px(30)))
        local card = Tab.buildCard(C, view, 0, ly, w, room, false)
        if card ~= nil then ly = ly + card.h + px(12) end
        C.rules.y = h - C.rules.h
        Tab.buildRight(C, 0, ly, w, C.rules.y - px(10) - ly)
    end
    return C
end

function Tab.lastChange(C)
    for _, row in ipairs(C.logRows) do
        if row.delta ~= nil and row.delta ~= 0 then return row end
    end
    return nil
end

function Tab.buildHeader(C, view, W)
    local Kit, Ch, Icons = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepIcons
    local px, u, large = Ch.px, C.u, C.large
    C.iconSize = large + u + px(2)
    local tx = C.iconSize + px(12)
    C.textX = tx
    if view.score ~= nil then
        C.scoreText = Icons.signed(view.score)
        C.scoreW = Kit.measure(UIFont.Large, C.scoreText)
    else
        C.scoreText, C.scoreW = nil, 0
    end
    local titleX = tx + (C.scoreW > 0 and (C.scoreW + px(12)) or 0)
    C.titleX = titleX
    C.title = Kit.fit(UIFont.Medium, view.title or "", math.max(30, W - titleX))
    local last = Tab.lastChange(C)
    local subY = large + px(2)
    C.subY = subY
    if last ~= nil then
        C.subLabel = ProjectALife.Text.ui("Last change")
        C.subLabelW = Kit.measure(UIFont.Small, C.subLabel)
        C.subAmount, C.subTone = last.amount, last.amountTone
        C.subAmountW = Ch.boldWidth(UIFont.Small, C.subAmount, 0)
        C.subWhen = Kit.fit(UIFont.Small, last.when or "", math.max(20, W - tx - C.subLabelW - C.subAmountW - px(16)))
    elseif view.score == nil then
        C.subText = Kit.fit(UIFont.Small, ProjectALife.Text.ui("The score is hidden on this server"), W - tx)
    else
        C.subText = Kit.fit(UIFont.Small, ProjectALife.Text.ui("No changes yet"), W - tx)
    end
    return C.iconSize + px(10)
end

function Tab.buildBar(C, view, W, y)
    local Kit, Ch, Levels, View, Bar2 = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepLevels, ProjectALife.RepView, ProjectALife.UI2RepBar2
    local px, u = Ch.px, C.u
    y = y + px(12)
    C.barY, C.barH, C.barW = y, px(14), W
    C.segs = {}
    local rows, neutral = Levels.rows, Levels.neutralIndex()
    local shown = view.score ~= nil
    local zeroX = View.posOf(0, 0, W)
    local scoreX = shown and View.posOf(view.score, 0, W) or zeroX
    C.zeroX, C.scoreX, C.shown = zeroX, scoreX, shown
    local lo, hi = math.min(zeroX, scoreX), math.max(zeroX, scoreX)
    for index = 1, #rows do
        local from = View.posOf(rows[index].min, 0, W)
        local to = index == #rows and W or View.posOf(rows[index + 1].min, 0, W)
        local seg = { index = index, x = from, w = math.max(1, to - from), tone = Bar2.toneOf(index - neutral), current = index == view.index }
        local a, b = math.max(from, lo), math.min(to, hi)
        if shown and b > a then seg.fx, seg.fw = a, b - a end
        C.segs[index] = seg
    end
    y = y + C.barH + px(5)
    if shown then
        C.labels = Bar2.labelsFor(W)
        C.labelY = y
        y = y + u + px(8)
        C.reach = {}
        for _, line in ipairs(Bar2.reach(view)) do
            C.reach[#C.reach + 1] = { up = line.up, text = Kit.fit(UIFont.Small, line.text, W - px(18)) }
        end
        C.reachY = y
        y = y + #C.reach * (u + px(5))
    else
        y = y + px(6)
    end
    return y + px(4)
end

function Tab.buildCard(C, view, x, y, W, room, roomy)
    local Kit, Ch, M = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepTabModel
    local px, u, med = Ch.px, C.u, C.med
    local pad = px(10)
    local base = pad + med + px(6) + pad
    local step = u + 2
    if room == nil or room < base + step then
        C.card = nil
        return nil
    end
    local index = C.focus or view.index
    local info = M.levelInfo(index, view.index, ProjectALife.UI2RepBar.rep, view.score ~= nil)
    if info == nil then
        C.card = nil
        return nil
    end
    local inner = W - pad * 2
    local card = { x = x, y = y, w = W, pad = pad, info = info, lines = {}, current = info.current, known = info.known }
    if info.current then
        card.chip = ProjectALife.Text.ui("Your level")
        card.chipW = Ch.badgeWidth(card.chip, UIFont.Small)
    end
    card.rangeW = 0
    if info.range ~= nil then
        card.range = info.range
        card.rangeW = Kit.measure(UIFont.Small, card.range)
    end
    local chipRoom = (card.chipW or 0) + (card.chipW ~= nil and px(8) or 0)
    card.name = Kit.fit(UIFont.Medium, info.name or "", math.max(30, inner - chipRoom - card.rangeW - px(12)))
    local left = math.floor((room - base) / step)
    local wantFooter = C.focus == nil and left >= 2
    if wantFooter then left = left - 1 end
    if info.known then
        if info.blurb ~= nil and left > 0 then
            local wrapped = Kit.wrap(UIFont.Small, info.blurb, inner)
            local keep = math.min(#wrapped, roomy and 3 or 2, math.max(0, left - 1))
            if keep == 0 and left > 0 then keep = 1 end
            for i = 1, keep do
                local text = wrapped[i]
                if i == keep and keep < #wrapped then text = Kit.fit(UIFont.Small, table.concat(wrapped, " ", i), inner) end
                card.lines[#card.lines + 1] = { kind = "blurb", text = text, tone = "dim" }
            end
            left = left - keep
        end
        for _, effect in ipairs(info.effects or {}) do
            if left <= 0 then break end
            card.lines[#card.lines + 1] = { kind = "effect", text = Kit.fit(UIFont.Small, effect.text, inner - px(14)), tone = effect.tone or "text" }
            left = left - 1
        end
    elseif left > 0 then
        card.lines[#card.lines + 1] = { kind = "hint", text = Kit.fit(UIFont.Small, info.hint, inner), tone = "faint" }
        left = left - 1
    end
    if wantFooter then
        card.lines[#card.lines + 1] = { kind = "footer", text = Kit.fit(UIFont.Small, ProjectALife.Text.ui("Hover or click a level to see what it means"), inner), tone = "faint" }
    end
    card.h = base + #card.lines * step
    C.card = card
    return card
end

function Tab.buildLadder(C, view, x, y, W, H)
    local Kit, Ch, M, Levels, Icons, Bar2 = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepTabModel, ProjectALife.RepLevels, ProjectALife.RepIcons, ProjectALife.UI2RepBar2
    local px, u = Ch.px, C.u
    local head = u + px(8)
    local step = u + px(4)
    local rows = Levels.rows
    local count = math.floor((H - head) / step)
    if count < 3 then return nil end
    local n = math.min(#rows, count)
    local start = math.max(1, math.min(#rows - n + 1, view.index - math.floor(n / 2)))
    local lo, hi = M.reach(ProjectALife.UI2RepBar.rep, view.index)
    local neutral = Levels.neutralIndex()
    local ladder = { x = x, y = y, w = W, head = ProjectALife.Text.ui("LEVELS"), rows = {} }
    local cy = y + head
    for index = start + n - 1, start, -1 do
        local known = M.settings.revealLocked == true or (index >= lo and index <= hi)
        local name = known and Levels.name(rows[index].id) or ProjectALife.Text.ui("Unknown level")
        local range = C.shown and Icons.rangeText(index) or ""
        local rangeW = Kit.measure(UIFont.Small, range)
        local entry = { index = index, y = cy, h = step, known = known, current = index == view.index, tone = Bar2.toneOf(index - neutral), range = range, rangeW = rangeW }
        entry.name = Kit.fit(UIFont.Small, name or "", math.max(20, W - rangeW - px(44)))
        ladder.rows[#ladder.rows + 1] = entry
        cy = cy + step
    end
    C.ladder = ladder
    return ladder
end

function Tab.ladderAt(C, x, y, mx, my)
    local ladder = C ~= nil and C.ladder or nil
    if ladder == nil or mx == nil or mx < x + ladder.x or mx > x + ladder.x + ladder.w then return nil end
    for _, entry in ipairs(ladder.rows) do
        if my >= y + entry.y and my < y + entry.y + entry.h then return entry.index end
    end
    return nil
end

function Tab.paintLadder(win, C, x, top, a)
    local ladder = C.ladder
    if ladder == nil then return end
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local px, u = Ch.px, C.u
    local lx = x + ladder.x
    Tab.heading(win, ladder.head, lx, top + ladder.y, ladder.w, a)
    for _, entry in ipairs(ladder.rows) do
        local ry = top + entry.y
        local tone = Tab.tone(entry.tone)
        if entry.current then Kit.rect(win, lx, ry, ladder.w, entry.h - 1, Tab.tone("optLight"), 0.08 * a) end
        if entry.index == C.focus then Kit.frame(win, lx, ry, ladder.w, entry.h - 1, Tab.tone("optImportant"), 0.9 * a) end
        local ty = ry + math.floor((entry.h - u) / 2)
        Kit.rect(win, lx + px(8), ty + math.floor(u / 2) - 3, 6, 6, tone, (entry.known and 0.9 or 0.35) * a)
        if entry.current then Kit.diamond(win, lx + ladder.w - px(10), ty + math.floor(u / 2), 3, Tab.tone("optLight"), a) end
        Kit.text(win, entry.name, lx + px(22), ty, entry.known and Tab.tone("text") or Tab.tone("faint"), a)
        if entry.range ~= "" then Kit.text(win, entry.range, lx + ladder.w - entry.rangeW - px(20), ty, Tab.tone("faint"), a) end
    end
end

function Tab.buildRules(C, W, h, open)
    local Kit, Ch, M = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepTabModel
    local px, u = Ch.px, C.u
    local rules = { w = W, headH = u + px(12), open = open == true, items = {} }
    rules.label = ProjectALife.Text.ui("HOW REPUTATION WORKS")
    rules.hint = rules.open and ProjectALife.Text.ui("Hide") or ProjectALife.Text.ui("Show")
    rules.hintW = Kit.measure(UIFont.Small, rules.hint)
    rules.label = Kit.fit(UIFont.Small, rules.label, math.max(30, W - rules.hintW - px(40)))
    rules.h = rules.headH
    if rules.open then
        local cap = math.max(u * 3, math.floor(h * 0.6))
        local used = px(8)
        for _, rule in ipairs(M.rules()) do
            local lines = Kit.wrap(UIFont.Small, rule.text, W - px(30))
            local need = #lines * (u + 2) + px(4)
            if used + need > cap then break end
            rules.items[#rules.items + 1] = { tone = rule.tone, lines = lines, y = used }
            used = used + need
        end
        rules.h = rules.headH + used + px(4)
    end
    C.rules = rules
end

function Tab.buildRight(C, x, y, W, H)
    local Kit, Ch, M = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepTabModel
    local px, u = Ch.px, C.u
    local head = u + px(8)
    local right = { x = x, y = y, w = W, h = H }
    C.right = right
    if H < head + u then return end
    local all = M.factionRows(ProjectALife.UI2RepBar.rep, C.key.reasons)
    local factions, met = {}, {}
    for _, row in ipairs(all) do
        if row.touched then factions[#factions + 1] = row else met[#met + 1] = row.name end
    end
    local rowH = u * 2 + px(10)
    local step = rowH + px(3)
    right.facHead = { text = ProjectALife.Text.ui("FACTION STANDINGS"), y = y }
    local cursor = y + head
    right.fac = {}
    if #factions == 0 and #met == 0 then
        right.facEmpty = { y = cursor, text = ProjectALife.Text.ui("No factions yet"), hint = Kit.fit(UIFont.Small, ProjectALife.Text.ui("Groups you meet or deal with show up here"), W) }
        cursor = cursor + u * 2 + px(10)
    elseif #factions > 0 then
        local logNeed = head + px(10) + math.max(1, math.min(#C.logRows, Tab.logKeep)) * (u * 2 + px(13))
        local room = math.max(math.floor(H * Tab.factionShare), H - logNeed - px(14)) - head
        local fits = math.max(1, math.min(#factions, Tab.factionMax, math.floor((room + px(3)) / step)))
        if fits < #factions and fits > 1 and (fits * step + u) > room then fits = fits - 1 end
        for index = 1, fits do
            local row = factions[index]
            local chip = string.upper(row.word)
            local chipW = Ch.badgeWidth(chip, UIFont.Small)
            local trendW = row.netText ~= "" and (Ch.boldWidth(UIFont.Small, row.netText, 0) + px(16)) or 0
            local whenW = row.when ~= "" and Kit.measure(UIFont.Small, row.when) or 0
            right.fac[index] = {
                y = cursor, h = rowH, chip = chip, chipW = chipW, status = row.status, trend = row.trend, netText = row.netText, trendW = trendW,
                name = Kit.fit(UIFont.Small, row.name, math.max(20, W - chipW - trendW - px(30))),
                last = Kit.fit(UIFont.Small, row.last or "", math.max(20, W - whenW - px(30))), when = row.when, whenW = whenW,
                changed = row.changed,
            }
            cursor = cursor + step
        end
        if fits < #factions then
            right.facMore = { y = cursor, text = ProjectALife.Text.ui("{count} more", { count = tostring(#factions - fits) }) }
            cursor = cursor + u + px(4)
        end
    end
    if #met > 0 and right.facMore == nil then
        right.facMore = { y = cursor, text = Kit.fit(UIFont.Small, ProjectALife.Text.ui("Also met: {names}", { names = table.concat(met, ", ") }), W - px(12)) }
        cursor = cursor + u + px(4)
    end
    cursor = cursor + px(10)
    right.logHead = { text = ProjectALife.Text.ui("RECENT CHANGES"), y = cursor }
    cursor = cursor + head
    right.log = {}
    local bottom = y + H
    if #C.logRows == 0 then
        right.logEmpty = { y = cursor, text = ProjectALife.Text.ui("Nothing has changed yet"), hint = Kit.fit(UIFont.Small, ProjectALife.Text.ui("Helping, robbing and killing move this score"), W) }
        return
    end
    local whenW = 0
    for _, row in ipairs(C.logRows) do whenW = math.max(whenW, Kit.measure(UIFont.Small, row.when or "")) end
    whenW = math.min(whenW, math.floor(W * 0.3))
    right.whenW = whenW
    local textX = px(12) + (whenW > 0 and (whenW + px(12)) or 0)
    right.textX = textX
    for _, row in ipairs(C.logRows) do
        local amountW = Ch.boldWidth(UIFont.Small, row.amount, 0)
        local room = math.max(30, W - textX - amountW - px(16))
        local lines = 1
        if row.note ~= nil and row.note ~= "" then lines = 2 end
        local h = lines * u + px(10)
        if cursor + h > bottom then
            if #right.log < #C.logRows then right.logMore = true end
            break
        end
        right.log[#right.log + 1] = {
            y = cursor, h = h, amount = row.amount, amountW = amountW, amountTone = row.amountTone,
            when = Kit.fit(UIFont.Small, row.when or "", whenW), text = Kit.fit(UIFont.Small, row.text or "", room),
            note = lines == 2 and Kit.fit(UIFont.Small, row.note, math.max(30, W - textX - px(10))) or nil, noteTone = row.noteTone or "dim",
            self = row.self, relation = row.relation,
        }
        cursor = cursor + h + px(3)
    end
end

function Tab.heading(win, text, x, y, w, a)
    local Ch = ProjectALife.UI2Chrome
    Ch.section(win, x, y, w, text, a, UIFont.Small)
end

function Tab.tone(name)
    return ProjectALife.UI2RepBar.color(name)
end

function Tab.paintHeader(win, C, x, y, a)
    local Kit, Ch, Icons = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.RepIcons
    local px, u = Ch.px, C.u
    local view = ProjectALife.UI2RepBar.view
    local size = C.iconSize
    local texture = view ~= nil and Icons.texture(view.id) or nil
    Kit.rect(win, x, y, size, size, Tab.tone("black"), 0.35 * a)
    if texture ~= nil and type(win.drawTextureScaled) == "function" then
        win:drawTextureScaled(texture, x + 2, y + 2, size - 4, size - 4, a, 1, 1, 1)
    else
        Kit.diamond(win, x + math.floor(size / 2), y + math.floor(size / 2), math.floor(size / 4), Icons.color(view ~= nil and view.index or 6), a)
    end
    Kit.frame(win, x, y, size, size, Tab.tone("line"), 0.8 * a)
    local tone = Tab.tone(C.segs ~= nil and view ~= nil and C.segs[view.index] ~= nil and C.segs[view.index].tone or "text")
    if C.scoreText ~= nil then Ch.softText(win, C.scoreText, x + C.textX, y, tone, a, UIFont.Large) end
    Kit.text(win, C.title, x + C.titleX, y + math.floor((C.large - C.med) / 2) + 2, Tab.tone("text"), a, UIFont.Medium)
    local sy = y + C.subY
    if C.subLabel ~= nil then
        Kit.text(win, C.subLabel, x + C.textX, sy, Tab.tone("faint"), a)
        local ax = x + C.textX + C.subLabelW + px(8)
        Ch.boldText(win, C.subAmount, ax, sy, Tab.tone(C.subTone), a, UIFont.Small, 0)
        Kit.text(win, C.subWhen, ax + C.subAmountW + px(8), sy, Tab.tone("faint"), a)
    elseif C.subText ~= nil then
        Kit.text(win, C.subText, x + C.textX, sy, Tab.tone("faint"), a)
    end
end

function Tab.paintBar(win, C, x, top, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local px = Ch.px
    local y, h, w = top + C.barY, C.barH, C.barW
    Kit.rect(win, x, y, w, h, Tab.tone("black"), 0.8 * a)
    local segs = C.segs
    for _, seg in ipairs(segs) do
        local tone = Tab.tone(seg.tone)
        Kit.rect(win, x + seg.x, y, seg.w, h, tone, (seg.index == C.focus and 0.4 or 0.2) * a)
        if seg.fw ~= nil then Kit.rect(win, x + seg.fx, y, seg.fw, h, tone, 0.85 * a) end
    end
    for index = 2, #segs do Kit.rect(win, x + segs[index].x, y, 1, h, Tab.tone("black"), 0.7 * a) end
    Kit.rect(win, x + C.zeroX, y - px(3), 1, h + px(6), Tab.tone("hair"), 0.9 * a)
    Kit.frame(win, x, y, w, h, Tab.tone("line"), 0.8 * a)
    for _, seg in ipairs(segs) do
        if seg.current then Kit.frame(win, x + seg.x, y - 1, seg.w + 1, h + 2, Tab.tone("optLight"), 0.9 * a) end
        if seg.index == C.focus and not seg.current then Kit.frame(win, x + seg.x, y - 2, seg.w + 1, h + 4, Tab.tone("optImportant"), a) end
    end
    if C.shown then
        Kit.rect(win, x + C.scoreX - 1, y - px(4), 2, h + px(8), Tab.tone("optLight"), a)
        Kit.diamond(win, x + C.scoreX, y - px(9), 4, Tab.tone("optLight"), a)
        for _, item in ipairs(C.labels or {}) do Kit.text(win, item.text, x + item.x, top + C.labelY, Tab.tone("faint"), a) end
        local u = C.u
        for index, line in ipairs(C.reach or {}) do
            local ry = top + C.reachY + (index - 1) * (u + px(5))
            Kit.chevron(win, x, ry + math.floor(u / 2) - 3, 4, line.up and "right" or "left", line.up and Tab.tone("optCyan") or Tab.tone("amber"), a)
            Kit.text(win, line.text, x + px(16), ry, Tab.tone("text"), a)
        end
    end
end

function Tab.paintCard(win, C, x, top, a)
    local card = C.card
    if card == nil then return end
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local px, u, med = Ch.px, C.u, C.med
    local cx, cy = x + card.x, top + card.y
    local edge = card.current and Tab.tone("optLight") or (card.known and Tab.tone("optImportant") or Tab.tone("line"))
    Kit.rect(win, cx, cy, card.w, card.h, Tab.tone("black"), 0.28 * a)
    Kit.frame(win, cx, cy, card.w, card.h, Tab.tone("line"), 0.8 * a)
    Kit.rect(win, cx, cy, 3, card.h, edge, 0.9 * a)
    local pad = card.pad
    local ny = cy + pad
    Kit.text(win, card.name, cx + pad, ny, card.known and Tab.tone("text") or Tab.tone("dim"), a, UIFont.Medium)
    local rx = cx + card.w - pad
    if card.chip ~= nil then
        rx = rx - card.chipW
        Ch.badge(win, rx, ny + math.floor((med - (u + px(6))) / 2), u + px(6), card.chip, Tab.tone("optLight"), a, UIFont.Small)
        rx = rx - px(8)
    end
    if card.range ~= nil then Kit.text(win, card.range, rx - card.rangeW, ny + math.floor((med - u) / 2), Tab.tone("faint"), a) end
    local ly = ny + med + px(6)
    for _, line in ipairs(card.lines) do
        if line.kind == "effect" then
            Kit.diamond(win, cx + pad + 4, ly + math.floor(u / 2), 3, Tab.tone(line.tone), a)
            Kit.text(win, line.text, cx + pad + px(14), ly, Tab.tone("text"), a)
        else
            Kit.text(win, line.text, cx + pad, ly, Tab.tone(line.tone), a)
        end
        ly = ly + u + 2
    end
end

function Tab.paintRules(win, C, x, top, a)
    local rules = C.rules
    if rules == nil then return end
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local px, u = Ch.px, C.u
    local ry = top + rules.y
    Kit.rect(win, x, ry, rules.w, rules.h, Tab.tone("black"), 0.22 * a)
    Kit.frame(win, x, ry, rules.w, rules.h, Tab.tone("line"), 0.7 * a)
    local hot = C.rulesHot == true
    if hot then Kit.rect(win, x, ry, rules.w, rules.headH, Tab.tone("optLight"), 0.08 * a) end
    local ty = ry + math.floor((rules.headH - u) / 2)
    if rules.open then
        Tab.arrow(win, x + px(12), ty + math.floor(u / 2) - 2, 4, false, Tab.tone("optCyan"), a)
    else
        Kit.chevron(win, x + px(10), ty + math.floor(u / 2) - 3, 4, "right", Tab.tone("optCyan"), a)
    end
    Ch.boldText(win, rules.label, x + px(24), ty, Tab.tone("dim"), a, UIFont.Small, 0)
    Kit.text(win, rules.hint, x + rules.w - rules.hintW - px(10), ty, hot and Tab.tone("text") or Tab.tone("faint"), a)
    if not rules.open then return end
    local by = ry + rules.headH
    for _, item in ipairs(rules.items) do
        local iy = by + item.y
        Kit.rect(win, x + px(12), iy + 2, 2, #item.lines * (u + 2) - 4, Tab.tone(item.tone), 0.8 * a)
        for index, line in ipairs(item.lines) do Kit.text(win, line, x + px(22), iy + (index - 1) * (u + 2), Tab.tone("text"), a) end
    end
end

function Tab.paintRight(win, C, x, top, a)
    local right = C.right
    if right == nil or right.facHead == nil then return end
    local Kit, Ch, Theme = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2Theme
    local px, u = Ch.px, C.u
    local rx = x + right.x
    local W = right.w
    Tab.heading(win, right.facHead.text, rx, top + right.facHead.y, W, a)
    if right.facEmpty ~= nil then
        Kit.text(win, right.facEmpty.text, rx, top + right.facEmpty.y, Tab.tone("faint"), a)
        Kit.text(win, right.facEmpty.hint, rx, top + right.facEmpty.y + u + px(4), Tab.tone("dim"), a)
    end
    for _, row in ipairs(right.fac) do
        local ry = top + row.y
        local tone = Theme.stanceColor(row.status)
        Kit.rect(win, rx, ry, W, row.h, tone, 0.05 * a)
        Kit.rect(win, rx, ry, 2, row.h, tone, 0.7 * a)
        local chipH = u + px(4)
        local chipX = rx + W - row.chipW - px(4)
        Ch.badge(win, chipX, ry + px(4), chipH, row.chip, tone, a, UIFont.Small)
        if row.netText ~= "" then
            local nw = Ch.boldWidth(UIFont.Small, row.netText, 0)
            local nx = chipX - px(8) - nw
            local ntone = row.trend > 0 and Tab.tone("optCyan") or Tab.tone("red")
            Ch.boldText(win, row.netText, nx, ry + px(5), ntone, a, UIFont.Small, 0)
            Tab.arrow(win, nx - px(8), ry + px(5) + math.floor(u / 2) - 2, 4, row.trend > 0, ntone, a)
        end
        Kit.text(win, row.name, rx + px(12), ry + px(5), Tab.tone("text"), a)
        Kit.text(win, row.last, rx + px(12), ry + px(5) + u, Tab.tone("dim"), a)
        if row.when ~= "" then Kit.text(win, row.when, rx + W - row.whenW - px(8), ry + px(5) + u, Tab.tone("faint"), a) end
    end
    if right.facMore ~= nil then Kit.text(win, right.facMore.text, rx + px(12), top + right.facMore.y, Tab.tone("faint"), a) end
    if right.logHead == nil then return end
    Tab.heading(win, right.logHead.text, rx, top + right.logHead.y, W, a)
    if right.logEmpty ~= nil then
        Kit.text(win, right.logEmpty.text, rx, top + right.logEmpty.y, Tab.tone("faint"), a)
        Kit.text(win, right.logEmpty.hint, rx, top + right.logEmpty.y + u + px(6), Tab.tone("dim"), a)
        return
    end
    for _, row in ipairs(right.log) do
        local ry = top + row.y
        local tone = Tab.tone(row.amountTone)
        Kit.rect(win, rx, ry, W, row.h, tone, 0.05 * a)
        Kit.rect(win, rx, ry, 2, row.h, row.self and Tab.tone("optCyan") or tone, 0.7 * a)
        local ty = ry + px(5)
        if row.when ~= "" then Kit.text(win, row.when, rx + px(12), ty, Tab.tone("faint"), a) end
        Kit.text(win, row.text, rx + right.textX, ty, Tab.tone("text"), a)
        Ch.boldText(win, row.amount, rx + W - row.amountW - px(8), ty, tone, a, UIFont.Small, 0)
        if row.note ~= nil then Kit.text(win, row.note, rx + right.textX, ty + u, Tab.tone(row.noteTone), a) end
    end
end

function Tab.press(win, row)
    if type(row) ~= "table" then return false end
    if row.what == "rules" then
        local C = Tab.built
        local shown = C ~= nil and C.rules ~= nil and C.rules.open == true
        Tab.rulesOpen = not shown
        return true
    end
    if row.what == "level" then
        if Tab.picked == row.index then Tab.picked = nil else Tab.picked = row.index end
        return true
    end
    return false
end

function Tab.hits(win, C, x, y)
    local hit = type(win) == "table" and win.hit or nil
    if type(hit) ~= "table" or type(hit.rows) ~= "table" then return end
    for _, seg in ipairs(C.segs or {}) do
        hit.rows[#hit.rows + 1] = { x = x + seg.x, y = y + C.barY - C.px6, w = seg.w, h = C.barH + C.px6 * 2, press = Tab.press, what = "level", index = seg.index }
    end
    for _, entry in ipairs(C.ladder ~= nil and C.ladder.rows or {}) do
        hit.rows[#hit.rows + 1] = { x = x + C.ladder.x, y = y + entry.y, w = C.ladder.w, h = entry.h, press = Tab.press, what = "level", index = entry.index }
    end
    if C.rules ~= nil then
        hit.rows[#hit.rows + 1] = { x = x, y = y + C.rules.y, w = C.rules.w, h = C.rules.headH, press = Tab.press, what = "rules" }
    end
end

function Tab.draw(win, x, y, w, h, a)
    local Kit, Bar = ProjectALife.UI2Kit, ProjectALife.UI2RepBar
    local now = Bar.now()
    local view = Bar.snapshot(now)
    if view == nil then
        Bar.requestSync(now)
        Kit.text(win, ProjectALife.Text.ui("Waiting for the server"), x + 4, y + 4, Bar.color("faint"), a)
        return
    end
    Tab.pull(now)
    local C = Tab.built
    local mx, my = Tab.mouse(win)
    local hover = Tab.segmentAt(C, x, y, mx, my) or Tab.ladderAt(C, x, y, mx, my)
    local K = Tab.key(view, w, h, hover or Tab.picked)
    if not Tab.same(C, K) then
        C = Tab.build(view, w, h, K)
        Tab.built = C
        Tab.builds = Tab.builds + 1
    end
    C.rulesHot = mx ~= nil and C.rules ~= nil and mx >= x and mx <= x + C.rules.w and my >= y + C.rules.y and my <= y + C.rules.y + C.rules.headH
    Tab.paints = Tab.paints + 1
    Tab.paintHeader(win, C, x, y, a)
    Tab.paintBar(win, C, x, y, a)
    Tab.paintCard(win, C, x, y, a)
    Tab.paintLadder(win, C, x, y, a)
    Tab.paintRules(win, C, x, y, a)
    if C.wide then Kit.rect(win, x + C.leftW + math.floor(C.gutter / 2), y, 1, h, Bar.color("line"), 0.6 * a) end
    Tab.paintRight(win, C, x, y, a)
    Tab.hits(win, C, x, y)
end

function Tab.reset()
    Tab.built, Tab.picked, Tab.want, Tab.pulledCount = nil, nil, true, -1
    local M = ProjectALife.RepTabModel
    if M ~= nil then M.reset() end
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Tab.reset) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Tab.reset)) end
end

return Tab
