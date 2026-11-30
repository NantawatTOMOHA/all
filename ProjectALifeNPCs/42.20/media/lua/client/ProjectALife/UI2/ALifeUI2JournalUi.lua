require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Missions"
require "ProjectALife/UI2/ALifeUI2Contacts"

ProjectALife = ProjectALife or {}

local J = { tabIds = { "active", "contacts", "companions", "reputation", "log" } }
ProjectALife.JournalUi = J

function J.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name or "journalui_journal") == true
end

function J.settingsOn()
    return J.on("journalui_settings")
end

function J.px(value)
    return ProjectALife.TalkUi.px(value)
end

function J.margin()
    return math.max(20, J.px(12) + 4)
end

function J.clamp(v, lo, hi)
    if hi < lo then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function J.size(sw, sh)
    local m = J.margin()
    local w = J.clamp(J.px(math.min(1000, math.floor(sw * 0.62))), math.min(J.px(640), sw - m * 2), sw - m * 2)
    local h = J.clamp(J.px(math.min(660, math.floor(sh * 0.72))), math.min(J.px(440), sh - m * 2), sh - m * 2)
    return w, h
end

function J.resizeOn()
    return J.on("journal_resize")
end

function J.minSize(sw, sh)
    local Ch, Kit = ProjectALife.UI2Chrome, ProjectALife.UI2Kit
    local m = J.margin()
    local pad, gap = Ch.px(22), Ch.px(6)
    local tabH = math.max(Ch.px(28), Kit.fontH(UIFont.Small) + 8)
    local tabsW = Ch.tabsWidth(J.tabs(), UIFont.Small, 3, gap) + (tabH + gap) * 2 + pad * 2
    local w, h = math.max(J.px(560), tabsW), J.px(380)
    return math.min(w, math.max(sw - m * 2, 1)), math.min(h, math.max(sh - m * 2, 1))
end

function J.maxSize(sw, sh, x, y)
    local m = J.margin()
    local minW, minH = J.minSize(sw, sh)
    local w = math.min(sw - m * 2, sw - math.max(x or 0, 0))
    local h = math.min(sh - m * 2, sh - math.max(y or 0, 0))
    return math.max(minW, w), math.max(minH, h)
end

function J.clampSize(w, h, sw, sh, x, y)
    local minW, minH = J.minSize(sw, sh)
    local maxW, maxH = J.maxSize(sw, sh, x, y)
    return J.clamp(math.floor(w + 0.5), minW, maxW), J.clamp(math.floor(h + 0.5), minH, maxH)
end

function J.initialSize(sw, sh)
    local pos = ProjectALife.UIPos
    if pos == nil or type(pos.sizeFor) ~= "function" then return nil end
    local w, h = pos.sizeFor("journal", sw, sh)
    if w == nil then return nil end
    return J.clampSize(w, h, sw, sh, 0, 0)
end

function J.grip(win)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local K = ProjectALife.UI2Theme.skin("journal")
    local rh = type(win.resizeWidgetHeight) == "function" and win:resizeWidgetHeight() or Ch.px(14)
    local hot = J.hover(win, win.width - rh, win.height - rh, rh, rh)
    local d = math.max(2, Ch.px(2))
    local ox, oy = win.width - Ch.px(8), win.height - Ch.px(8)
    for i = 0, 2 do
        for j = 0, 2 - i do
            Kit.rect(win, ox - i * d * 2 - d, oy - j * d * 2 - d, d, d, K.faint, hot and 1 or 0.55)
        end
    end
end

function J.box(sw, sh, w, h, fx, fy, margin)
    margin = margin or J.margin()
    w = math.min(w, sw - margin * 2)
    h = math.min(h, sh - margin * 2)
    local x = J.clamp(math.floor(sw * fx - w * fx), margin, sw - margin - w)
    local y = J.clamp(math.floor(sh * fy - h * fy), margin, sh - margin - h)
    return x, y, w, h
end

function J.tabs()
    local M = ProjectALife.UI2Missions
    local list = { { id = "active", label = ProjectALife.Text.ui("Tasks") }, { id = "contacts", label = ProjectALife.Text.ui("Contacts") } }
    if M.companionTabOn() then list[#list + 1] = { id = "companions", label = ProjectALife.Text.ui("Companions") } end
    if M.repTabOn() then list[#list + 1] = { id = "reputation", label = ProjectALife.Text.ui("Reputation") } end
    if M.logTabOn() then list[#list + 1] = { id = "log", label = ProjectALife.Text.ui("Log") } end
    if not J.settingsOn() then list[#list + 1] = { id = "settings", label = ProjectALife.Text.ui("Settings") } end
    return list
end

function J.isTracked(mission)
    local tracked = ProjectALife.UI2Missions.tracked()
    return tracked ~= nil and tracked.id == mission.id
end

function J.taskRows(state, trackedId, showDone, out)
    out = out or {}
    for index = #out, 1, -1 do out[index] = nil end
    local open, done = {}, {}
    for _, mission in pairs(state ~= nil and state.missions or {}) do
        if mission.state == "active" or mission.state == "lost" then open[#open + 1] = mission else done[#done + 1] = mission end
    end
    local function order(a, b)
        local ta, tb = a.id == trackedId, b.id == trackedId
        if ta ~= tb then return ta end
        return tostring(a.title) < tostring(b.title)
    end
    table.sort(open, order)
    table.sort(done, order)
    if #open > 0 then
        out[#out + 1] = { kind = "head", id = "open", count = #open }
        for _, mission in ipairs(open) do out[#out + 1] = { kind = "mission", mission = mission } end
    end
    if #done > 0 then
        out[#out + 1] = { kind = "head", id = "done", count = #done, folded = not showDone }
        if showDone then
            for _, mission in ipairs(done) do out[#out + 1] = { kind = "mission", mission = mission } end
        end
    end
    return out
end

function J.rowHeights(win)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    return med + u + Ch.px(18), u + Ch.px(16), Ch.px(4)
end

function J.maxFirst(rows, room, rowH, headH, gap)
    local used, first = 0, #rows + 1
    for index = #rows, 1, -1 do
        local h = (rows[index].kind == "head" and headH or rowH) + gap
        if used + h - gap > room then break end
        used = used + h
        first = index
    end
    return math.min(first, math.max(1, #rows))
end

function J.empty(win, x, y, w, h, a, head, hint)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local u, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Large)
    local cy = y + math.floor(h * 0.3)
    local size = Ch.px(34)
    local cx = x + math.floor(w / 2)
    Kit.frame(win, cx - math.floor(size / 2), cy, size, size, K.faint, 0.8 * a)
    Kit.rect(win, cx - 2, cy + Ch.px(8), 4, Ch.px(12), K.faint, 0.9 * a)
    Kit.rect(win, cx - 2, cy + Ch.px(23), 4, 4, K.faint, 0.9 * a)
    head = ProjectALife.Text.ui(head)
    hint = ProjectALife.Text.ui(hint)
    Kit.text(win, head, cx - math.floor(Kit.measure(UIFont.Large, head) / 2), cy + size + Ch.px(14), K.text, a, UIFont.Large)
    Kit.text(win, hint, cx - math.floor(Kit.measure(UIFont.Small, hint) / 2), cy + size + Ch.px(18) + large, K.dim, a)
end

function J.hover(win, x, y, w, h)
    local mx, my = win:getMouseX(), win:getMouseY()
    return mx >= x and mx <= x + w and my >= y and my <= y + h
end

function J.header(win, a, page)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local M = ProjectALife.UI2Missions
    local u = Kit.fontH(UIFont.Small)
    local pad = Ch.px(22)
    local _, headH = Ch.heading(win, pad, pad, M.text(page == "settings" and "Settings" or "Journal"), a, UIFont.Medium)
    local keyH = u + Ch.px(8)
    local ky = pad + math.floor((headH - keyH) / 2)
    local closeX, closeW = Ch.closeKey(win, win.width - pad, ky, keyH, "Esc", a)
    win.hit.close = { x = closeX, y = pad, w = closeW, h = headH }
    if page == "settings" or J.settingsOn() then
        local label = page == "settings" and ProjectALife.Text.ui("Back") or ProjectALife.Text.ui("Settings")
        local bw = Ch.buttonWidth(label, UIFont.Small, Ch.px(30))
        local bx = closeX - Ch.px(12) - bw
        Ch.button(win, bx, ky, bw, keyH, label, nil, J.hover(win, bx, ky, bw, keyH), a, UIFont.Small)
        win.hit.gear = { x = bx, y = ky, w = bw, h = keyH }
    end
    return pad, headH
end

function J.draw(win)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local M = ProjectALife.UI2Missions
    Kit.tick(win.ui)
    local w, h = win.width, win.height
    local a = ProjectALife.TalkUi.opacity() * Kit.anim(win.ui, "intro", 1, 0.8, 0)
    win.hit = { tabs = {}, rows = {} }
    win.writeTyping = false
    if win.tab == "settings" and J.settingsOn() then win.page, win.tab = "settings", "active" end
    local page = win.page == "settings" and J.settingsOn() and "settings" or "main"
    Ch.window(win, 0, 0, w, h, a)
    if win.alifeResizeOn == true then J.grip(win) end
    local pad, headH = J.header(win, a, page)
    local bottom = h - pad
    if page == "settings" then
        local top = pad + headH + Ch.px(18)
        Ch.divider(win, pad, top - Ch.px(8), w - pad * 2, a)
        local settings = ProjectALife.JournalSettings
        if settings ~= nil then settings.draw(win, pad, top, w - pad * 2, bottom - top, a) end
        return
    end
    local ty = pad + headH + Ch.px(14)
    local tabH = Ch.tabs(win, pad, ty, w - pad * 2, J.tabs(), win.tab, a, win.hit.tabs)
    local lineY = ty + tabH + Ch.px(8)
    Ch.divider(win, pad, lineY, w - pad * 2, a)
    local top = lineY + Ch.px(16)
    local bw, bh = w - pad * 2, bottom - top
    local tab = win.tab
    if tab == "settings" then M.drawSettings(win, pad, top, bw, bh, a)
    elseif tab == "log" and M.logTabOn() then ProjectALife.UI2Notify.drawTab(win, pad, top, bw, bh, a)
    elseif tab == "reputation" and M.repTabOn() then ProjectALife.UI2RepBar.drawTab(win, pad, top, bw, bh, a)
    elseif tab == "companions" and M.companionTabOn() then ProjectALife.CompanionSheetUi.drawTab(win, pad, top, bw, bh, a)
    elseif tab == "contacts" then J.drawContacts(win, pad, top, bw, bh, a)
    else J.drawTasks(win, pad, top, bw, bh, a) end
end


function J.drawTasks(win, x, y, w, h, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M = ProjectALife.UI2Missions
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local listW = math.floor(w * 0.34)
    Kit.rect(win, x + listW + Ch.px(12), y, 1, h, K.line, 0.6 * a)
    local tracked = M.tracked()
    local trackedId = tracked ~= nil and tracked.id or nil
    local showDone = win.showDone == true or win.tab == "done"
    local jl = win.jl
    if jl == nil then jl = { rows = {} }; win.jl = jl end
    if jl.state ~= M.state or jl.tracked ~= trackedId or jl.showDone ~= showDone then
        jl.state, jl.tracked, jl.showDone = M.state, trackedId, showDone
        J.taskRows(M.state, trackedId, showDone, jl.rows)
    end
    local rows = jl.rows
    local rowH, headH, gap = J.rowHeights(win)
    if win.selected == nil or M.mission(win.selected) == nil then
        win.selected = nil
        for _, row in ipairs(rows) do
            if row.kind == "mission" then win.selected = row.mission.id; break end
        end
    end
    local firstMax = J.maxFirst(rows, h, rowH, headH, gap)
    win.listFirst = J.clamp(win.listFirst or 1, 1, firstMax)
    local mx, my = win:getMouseX(), win:getMouseY()
    local ry = y
    local shown = 0
    local gold = K.optImportant
    for index = win.listFirst, #rows do
        local row = rows[index]
        local rh = row.kind == "head" and headH or rowH
        if ry + rh > y + h then break end
        shown = shown + 1
        if row.kind == "head" then
            local label = M.text(row.id == "open" and "Active" or "Finished")
            local text = ProjectALife.UI2Theme.caseText(label) .. "  " .. tostring(row.count)
            local hot = row.id == "done" and mx >= x and mx <= x + listW and my >= ry and my <= ry + rh
            Ch.boldText(win, text, x + Ch.px(4), ry + Ch.px(6), hot and K.optLight or K.dim, a, UIFont.Small)
            if row.id == "done" then
                local mark = row.folded and "+" or "-"
                Ch.boldText(win, mark, x + listW - Ch.px(14), ry + Ch.px(6), hot and K.optLight or K.dim, a, UIFont.Small)
                win.hit.rows[#win.hit.rows + 1] = { x = x, y = ry, w = listW, h = rh, fold = true }
            end
            Kit.rect(win, x, ry + rh - Ch.px(4), listW, 1, K.line, 0.5 * a)
        else
            local mission = row.mission
            local on = mission.id == win.selected
            local hover = not on and mx >= x and mx <= x + listW and my >= ry and my <= ry + rh
            local lost = mission.state == "lost"
            local finished = not (mission.state == "active" or lost)
            local title, sub
            if on then
                Ch.rowSoft(win, x, ry, listW, rh, 2, a)
                title, sub = K.text, K.optCyan
            else
                title, sub = Ch.row(win, x, ry, listW, rh, hover and 1 or 0, a, lost and "important" or "normal")
            end
            local tx = x + Ch.px(16)
            local word = ProjectALife.UI2Theme.caseText(M.text(M.stateWords[mission.state] or ""))
            local wordC = on and sub or T.skin("journal")[M.stateTone[mission.state] or "faint"]
            local room = listW - Ch.px(32) - (mission.id == trackedId and Ch.px(18) or 0)
            Kit.text(win, Kit.fit(UIFont.Medium, M.text(mission.title), room), tx, ry + Ch.px(7), finished and not on and K.dim or title, a, UIFont.Medium)
            Ch.boldText(win, word, tx, ry + Ch.px(9) + med, wordC, a, UIFont.Small)
            if ProjectALife.TaskGlyph ~= nil then
                ProjectALife.TaskGlyph.paint(win, mission.glyph, x + listW - Ch.px(28), ry + rh - Ch.px(26), Ch.px(18), wordC, a)
            end
            if mission.id == trackedId then
                Kit.diamond(win, x + listW - Ch.px(14), ry + Ch.px(14), Ch.px(5), gold, a)
            end
            win.hit.rows[#win.hit.rows + 1] = { x = x, y = ry, w = listW, h = rh, id = mission.id }
        end
        ry = ry + rh + gap
    end
    win.listFits = shown
    Ch.scroll(win, x + listW + Ch.px(5), y, ry - y - gap, #rows, win.listFirst, math.max(1, shown), a)
    local dx = x + listW + Ch.px(30)
    local mission = win.selected ~= nil and M.mission(win.selected) or nil
    if mission == nil then
        J.empty(win, dx, y, w - (dx - x), h, a, "No tasks right now", "Talk to people. A task starts from a conversation.")
        return
    end
    J.drawDetail(win, mission, dx, y, w - (dx - x), h, a)
end

function J.compass(dx, dy)
    local tracker = ProjectALife.UI2Tracker
    if tracker == nil then return "" end
    return tracker.compass(dx, dy)
end

function J.drawGoal(win, mission, x, y, w, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M, tracker = ProjectALife.UI2Missions, ProjectALife.UI2Tracker
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local info = M.trackerText(mission)
    local player = getSpecificPlayer(0)
    local target = mission.target
    local widget = (target ~= nil and player ~= nil and tracker ~= nil) and Ch.px(76) or 0
    local pad = Ch.px(12)
    local textW = w - pad * 2 - (widget > 0 and widget + Ch.px(10) or 0)
    local objective = M.capLines(UIFont.Medium, tracker ~= nil and tracker.clean(info.objective) or info.objective, textW, 2)
    local hint = M.capLines(UIFont.Small, tracker ~= nil and tracker.clean(info.detail) or info.detail, textW, 2)
    if info.objective == "" then return 0 end
    local textH = #objective * (med + 2) + (#hint > 0 and #hint[1] > 0 and (#hint * (u + 2) + 4) or 0)
    local h = math.max(textH, widget) + pad * 2
    Kit.rect(win, x, y, w, h, K.ink, 0.9 * a)
    Kit.frame(win, x, y, w, h, K.line, 0.8 * a)
    Kit.rect(win, x, y, 3, h, K.optImportant, a)
    local ty = y + pad
    for _, line in ipairs(objective) do
        Kit.shadow(win, line, x + pad + Ch.px(6), ty, K.optCream, a, UIFont.Medium)
        ty = ty + med + 2
    end
    for index, line in ipairs(hint) do
        if line ~= "" then Kit.text(win, line, x + pad + Ch.px(6), ty + 4 + (index - 1) * (u + 2), K.dim, a, UIFont.Small) end
    end
    if widget > 0 then
        local dx, dy = target.x - player:getX(), target.y - player:getY()
        local distance = math.sqrt(dx * dx + dy * dy)
        local cx = x + w - pad - math.floor(widget / 2)
        local cy = y + math.floor(h / 2) - math.floor(u / 2)
        local size = Ch.px(40)
        local value, unit = tracker.parts(distance)
        if value ~= nil then
            tracker.arrow(win, cx, cy, size, tracker.screenAngle(dx, dy), K.optImportant, a, M.now())
            local label = value .. " " .. unit
            Kit.shadowCentre(win, label, cx, cy + math.floor(size / 2) + 2, K.optCream, a, UIFont.Small)
            local compass = J.compass(dx, dy)
            Kit.textRight(win, compass, x + w - pad, y + pad - 4, K.dim, a, UIFont.Small)
        else
            Kit.shadowCentre(win, ProjectALife.UI2Theme.caseText(ProjectALife.Text.ui("Here")), cx, cy - math.floor(u / 2), K.optImportant, a, UIFont.Medium)
        end
    end
    return h
end

function J.drawDetail(win, mission, x, y, w, h, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M = ProjectALife.UI2Missions
    local u, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local budget = M.writeBudget(win, mission, M.now())
    local left, total = budget, 0
    local function typed(line)
        total = total + #line
        local shown = line
        if left < #line then shown = Kit.cut(line, math.max(0, left)) end
        left = left - #line
        return shown
    end
    local bottom = y + h
    local open = mission.state == "active" or mission.state == "lost"
    local btnH = u + Ch.px(14)
    local limit = open and (bottom - btnH - Ch.px(14)) or bottom
    local glyphW = ProjectALife.TaskGlyph ~= nil and ProjectALife.TaskGlyph.reserve(mission.glyph, Ch.px(36)) or 0
    if glyphW > 0 then ProjectALife.TaskGlyph.paint(win, mission.glyph, x + w - Ch.px(30), y + 2, Ch.px(28), K.optCyan, a) end
    for _, line in ipairs(M.capLines(UIFont.Large, M.text(mission.title), w - glyphW, 2)) do
        Ch.softText(win, line, x, y, K.text, a, UIFont.Large)
        y = y + large + 2
    end
    if mission.subtitle ~= nil then
        Kit.text(win, M.text(mission.subtitle), x, y, T.skin("journal").dim, a)
        y = y + u + 2
    end
    y = y + Ch.px(4)
    local stateC = T.skin("journal")[M.stateTone[mission.state] or "faint"]
    local badgeH = u + Ch.px(8)
    local bw = Ch.badge(win, x, y, badgeH, M.text(M.stateWords[mission.state] or ""), stateC, a, UIFont.Small)
    local tracked = open and J.isTracked(mission)
    if tracked then Ch.badge(win, x + bw + Ch.px(8), y, badgeH, ProjectALife.Text.ui("Tracked"), K.optImportant, a, UIFont.Small) end
    y = y + badgeH + Ch.px(12)
    if open then y = y + J.drawGoal(win, mission, x, y, w, a) + Ch.px(12) end
    for _, line in ipairs(M.capLines(UIFont.Small, M.text(mission.summary or ""), w, 3)) do
        if y + u > limit then break end
        Kit.text(win, typed(line), x, y, K.dim, a)
        y = y + u + 2
    end
    y = y + Ch.px(8)
    local stages = mission.stages or {}
    local function stageLines(stage) return M.capLines(UIFont.Medium, M.text(stage.text), w - Ch.px(26), 2) end
    local function stageHeight(stage)
        local extra = (stage.current and stage.detail ~= nil and stage.detail ~= "") and (u + 4) or 0
        return #stageLines(stage) * (med + 2) + extra + Ch.px(6)
    end
    local need = 0
    local shownLast = #stages
    if type(M.hideFuture) == "function" then shownLast = M.hideFuture(stages, shownLast) end
    for index = 1, shownLast do need = need + stageHeight(stages[index]) end
    local first = 1
    while first < shownLast and stages[first].done and y + need + 8 + 2 * u + 15 > limit do
        need = need - stageHeight(stages[first])
        first = first + 1
    end
    local mark = math.max(Ch.px(12), math.floor(med * 0.7))
    for index = first, shownLast do
        local stage = stages[index]
        local lines = stageLines(stage)
        if y + stageHeight(stage) - Ch.px(6) > limit then break end
        local c = stage.done and K.dim or (stage.current and K.optCream or K.faint)
        M.marker(win, x, y + math.floor((med - mark) / 2) + 1, mark, stage, a)
        for _, line in ipairs(lines) do
            local shown = typed(line)
            Kit.text(win, shown, x + Ch.px(26), y, c, stage.done and 0.5 * a or a, UIFont.Medium)
            if stage.done then Kit.rect(win, x + Ch.px(26), y + math.floor(med / 2), Kit.measure(UIFont.Medium, shown), 1, c, 0.5 * a) end
            y = y + med + 2
        end
        if stage.current and stage.detail ~= nil and stage.detail ~= "" then
            Kit.text(win, typed(Kit.fit(UIFont.Small, M.text(stage.detail), w - Ch.px(26))), x + Ch.px(26), y, K.dim, a)
            y = y + u + 4
        end
        y = y + Ch.px(6)
    end
    y = y + Ch.px(6)
    local log = mission.log or {}
    if y + u > limit then
        log = {}
    else
        y = y + Ch.section(win, x, y, w, ProjectALife.Text.ui("LOG"), a, UIFont.Small)
    end
    for index = math.max(1, #log - 5), #log do
        if y + u > limit then break end
        Kit.text(win, typed(Kit.fit(UIFont.Small, "- " .. M.text(log[index]), w)), x, y, K.dim, a)
        y = y + u + 3
    end
    win.writeTyping = budget ~= math.huge and total > budget
    if open then J.drawButtons(win, mission, tracked, x, bottom - btnH, w, btnH, a) end
end

function J.drawButtons(win, mission, tracked, x, by, w, btnH, a)
    local Ch, M = ProjectALife.UI2Chrome, ProjectALife.UI2Missions
    local label = tracked and ProjectALife.Text.ui("Stop tracking") or ProjectALife.Text.ui("Track")
    local btnW = Ch.buttonWidth(label, UIFont.Small, Ch.px(34))
    local bx = x + w - btnW
    local kind = nil
    if not tracked then kind = "primary" end
    Ch.button(win, bx, by, btnW, btnH, label, kind, J.hover(win, bx, by, btnW, btnH), a, UIFont.Small)
    win.hit.track = { x = bx, y = by, w = btnW, h = btnH, id = tracked and "none" or mission.id }
    local arrow = ProjectALife.TaskArrow
    if arrow ~= nil and mission.target ~= nil and arrow.rowOn() then
        local prefs = ProjectALife.UI2Prefs
        local state = prefs.get("taskArrow") == "off" and ProjectALife.Text.ui("Off") or ProjectALife.Text.ui("On")
        local text = ProjectALife.Text.ui("Task arrow") .. ": " .. state
        local aw = Ch.buttonWidth(text, UIFont.Small, Ch.px(34))
        local ax = bx - Ch.px(10) - aw
        Ch.button(win, ax, by, aw, btnH, text, nil, J.hover(win, ax, by, aw, btnH), a, UIFont.Small)
        win.hit.arrowPref = { x = ax, y = by, w = aw, h = btnH }
    end
end


function J.drawContacts(win, x, y, w, h, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M, C = ProjectALife.UI2Missions, ProjectALife.UI2Contacts
    local u, med, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local listW = math.floor(w * 0.34)
    Kit.rect(win, x + listW + Ch.px(12), y, 1, h, K.line, 0.6 * a)
    local rows = C.rows()
    local dx = x + listW + Ch.px(30)
    if #rows == 0 then
        J.empty(win, dx, y, w - (dx - x), h, a, ProjectALife.Text.ui("Nobody yet"), ProjectALife.Text.ui("People you talk to show up here"))
        return
    end
    local selected
    for _, row in ipairs(rows) do if row.uid == win.contact then selected = row end end
    if selected == nil then selected = rows[1]; win.contact = selected.uid end
    local rowH, gap = med + u + Ch.px(18), Ch.px(4)
    local fits = math.max(1, math.min(#rows, math.floor((h + gap) / (rowH + gap))))
    win.contactFirst = J.clamp(win.contactFirst or 1, 1, math.max(1, #rows - fits + 1))
    win.contactFits = fits
    local ry = y
    for index = win.contactFirst, math.min(#rows, win.contactFirst + fits - 1) do
        local row = rows[index]
        local on = row.uid == win.contact
        local hover = not on and J.hover(win, x, ry, listW, rowH)
        local title, sub
        if on then
            Ch.rowSoft(win, x, ry, listW, rowH, 2, a)
            title, sub = K.text, K.optCyan
        else
            title, sub = Ch.row(win, x, ry, listW, rowH, hover and 1 or 0, a, "normal")
        end
        local tx = x + Ch.px(16)
        Kit.text(win, Kit.fit(UIFont.Medium, row.name, listW - Ch.px(32)), tx, ry + Ch.px(7), title, a, UIFont.Medium)
        local shownFaction = ProjectALife.Identity ~= nil and ProjectALife.Identity.factionText(row.faction) or row.faction
        local faction = shownFaction ~= nil and shownFaction ~= "" and shownFaction or ProjectALife.Text.ui("Stranger")
        Ch.boldText(win, Kit.fit(UIFont.Small, ProjectALife.UI2Theme.caseText(faction), listW - Ch.px(32)), tx, ry + Ch.px(9) + med, on and sub or K.faint, a, UIFont.Small)
        win.hit.rows[#win.hit.rows + 1] = { x = x, y = ry, w = listW, h = rowH, contact = row.uid }
        ry = ry + rowH + gap
    end
    Ch.scroll(win, x + listW + Ch.px(5), y, ry - y - gap, #rows, win.contactFirst, fits, a)
    local width = w - (dx - x)
    local cy = y
    Ch.softText(win, Kit.fit(UIFont.Large, selected.name, width), dx, cy, K.text, a, UIFont.Large)
    cy = cy + large + Ch.px(8)
    local badgeH = u + Ch.px(8)
    local selectedFaction = ProjectALife.Identity ~= nil and ProjectALife.Identity.factionText(selected.faction) or selected.faction
    if selectedFaction ~= nil and selectedFaction ~= "" then
        Ch.badge(win, dx, cy, badgeH, selectedFaction, K.optCyan, a, UIFont.Small)
        cy = cy + badgeH + Ch.px(12)
    end
    Kit.text(win, ProjectALife.Text.ui("Last seen: day {n}", { n = C.day(selected) }), dx, cy, K.dim, a)
    cy = cy + u + Ch.px(4)
    if selected.talks ~= nil then
        Kit.text(win, ProjectALife.Text.ui("Talked {n} times", { n = selected.talks }), dx, cy, K.dim, a)
        cy = cy + u + Ch.px(4)
    end
    cy = cy + Ch.px(10)
    if type(selected.lines) == "table" then
        for _, line in ipairs(selected.lines) do
            if cy + u > y + h then break end
            Kit.text(win, Kit.fit(UIFont.Small, tostring(line.label or ""), math.floor(width * 0.34)), dx, cy, K.faint, a)
            Kit.text(win, Kit.fit(UIFont.Small, tostring(line.text or ""), math.floor(width * 0.62)), dx + math.floor(width * 0.36), cy, K.text, a)
            cy = cy + u + Ch.px(3)
        end
    end
    win.hit.mark = nil
    if selected.canMark == true then
        local label = ProjectALife.Text.ui("Mark home")
        local btnH = u + Ch.px(14)
        local btnW = Ch.buttonWidth(label, UIFont.Small, Ch.px(34))
        local by = y + h - btnH
        local bx = dx + width - btnW
        Ch.button(win, bx, by, btnW, btnH, label, "primary", J.hover(win, bx, by, btnW, btnH), a, UIFont.Small)
        win.hit.mark = { x = bx, y = by, w = btnW, h = btnH, row = selected }
        if win.contactMsg ~= nil and M.now() - (win.contactMsgAt or 0) < 5000 then
            Kit.text(win, win.contactMsg, dx, by + math.floor((btnH - u) / 2), K.optCream, a)
        end
    end
end


function J.inside(r, x, y)
    return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h
end

function J.click(win, x, y)
    local M = ProjectALife.UI2Missions
    local hit = win.hit or {}
    if J.inside(hit.gear, x, y) then
        win.page = win.page == "settings" and "main" or "settings"
        if win.tab == "settings" then win.tab = "active" end
        return true
    end
    if win.page == "settings" and J.settingsOn() then
        local settings = ProjectALife.JournalSettings
        if J.inside(hit.close, x, y) then win:close(); return true end
        return settings ~= nil and settings.click(win, x, y) or false
    end
    for _, row in ipairs(hit.rows or {}) do
        if J.inside(row, x, y) then
            if type(row.press) == "function" then row.press(win, row)
            elseif row.fold then win.showDone = not (win.showDone == true or win.tab == "done"); win.tab = "active"
            elseif row.contact ~= nil then win.contact = row.contact
            else win.selected = row.id end
            return true
        end
    end
    if J.inside(hit.mark, x, y) then
        win.contactMsg, win.contactMsgAt = ProjectALife.UI2Contacts.markHome(hit.mark.row), M.now()
        return true
    end
    if J.inside(hit.arrowPref, x, y) then
        ProjectALife.UI2Prefs.cycle("taskArrow")
        return true
    end
    return false
end

function J.wheel(win, delta)
    local step = delta > 0 and 1 or -1
    if win.page == "settings" and J.settingsOn() then
        local settings = ProjectALife.JournalSettings
        return settings ~= nil and settings.wheel(win, step) or true
    end
    if win.tab == "contacts" then
        win.contactFirst = math.max(1, (win.contactFirst or 1) + step)
        return true
    end
    return false
end

function J.escape(win)
    if win.page == "settings" then
        win.page = "main"
        return true
    end
    return false
end

return J
