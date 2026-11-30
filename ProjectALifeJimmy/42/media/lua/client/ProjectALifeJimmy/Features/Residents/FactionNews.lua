-- The faction window's News section in the design's look (docs/ui-rework.md, milestone 2): "Show" and a button per kind
-- of news (Everything, People, Schedule, Fights, Missions, Reputation; the one picked the primary button), then the whole feed
-- grouped by day (TODAY · 3 NEW, YESTERDAY, 2 DAYS AGO...), each item its clock, its kind in the kind's colour and what
-- happened, wrapped to the width; the items that came in since the player last opened News in the design's semibold.
-- Each news key belongs to one kind (Nw.categoryOf). This file says what is shown (Nw.model, from the report) and where
-- (Nw.layout, compact when the design's spacing would leave the feed too few rows), and draws it (Nw.drawRow).
-- FactionWindow.lua builds the buttons and keeps what was seen (FactionNav.lua N.seen / N.markSeen).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Features/Residents/FactionHome"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Features/Residents/FactionSchedule"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav
local H = J.FactionHome
local P = J.FactionPeople
local S = J.FactionSchedule

local Nw = {}
J.FactionNews = Nw

Nw.filters = { "all", "people", "schedule", "fights", "missions", "reputation" }   -- the buttons, in the design's order
Nw.minRows = 4          -- one-line items the feed shows at least at the design's spacing; fewer and it goes compact
Nw.minRowsCompact = 2   -- and at least this many when compact, or the layout has a problem

-- Each news key's kind. Keys not listed go by their prefix (Nw.prefixes), else "other" (shown under Everything only).
Nw.categories = {
    IGUI_ALJ_News_MissionOut = "missions", IGUI_ALJ_News_MissionBack = "missions", IGUI_ALJ_News_MissionLost = "missions",
    IGUI_ALJ_News_MissionBackLate = "missions", IGUI_ALJ_News_MissionNeverBack = "missions",
    IGUI_ALJ_Roster_TripLeft = "missions", IGUI_ALJ_Roster_TripSkipped = "missions", IGUI_ALJ_Roster_TripMissed = "missions",
    IGUI_ALJ_News_Joined = "people", IGUI_ALJ_News_Left = "people", IGUI_ALJ_News_Evicted = "people", IGUI_ALJ_News_Hungry = "people",
    IGUI_ALJ_News_Trained = "people", IGUI_ALJ_News_TrainedFree = "people",
    IGUI_ALJ_News_Bitten = "fights", IGUI_ALJ_News_Died = "fights", IGUI_ALJ_News_RaidLost = "fights", IGUI_ALJ_News_RaidHeld = "fights",
    IGUI_ALJ_News_Alarm = "fights", IGUI_ALJ_News_TraderKilled = "fights", IGUI_ALJ_News_TraderAllDead = "fights", IGUI_ALJ_News_TraderFled = "fights",
    IGUI_ALJ_News_TraderArrived = "reputation", IGUI_ALJ_News_TraderLeft = "reputation",
    IGUI_ALJ_News_HostileOn = "reputation", IGUI_ALJ_News_HostileOff = "reputation", IGUI_ALJ_News_HostileBack = "reputation",
    IGUI_ALJ_News_ShiftsSchedule = "schedule", IGUI_ALJ_News_ShiftsTiredness = "schedule", IGUI_ALJ_Shifts_NoRelief = "schedule",
    IGUI_ALJ_Roster_Changed = "schedule", IGUI_ALJ_Roster_ChangedOne = "schedule", IGUI_ALJ_Roster_DealtIn = "schedule",
    IGUI_ALJ_Roster_DealtInOff = "schedule", IGUI_ALJ_Roster_NoScheduleYet = "schedule",
}
Nw.prefixes = { { "^IGUI_ALJ_Routine_", "missions" }, { "^IGUI_ALJ_Roster_Trip", "missions" }, { "^IGUI_ALJ_Roster_", "schedule" },
    { "^IGUI_ALJ_Shifts_", "schedule" }, { "^IGUI_ALJ_News_Trader", "reputation" } }   -- (Lua patterns, first match wins)

Nw.filterKeys = { all = "IGUI_ALJ_NewsFeed_All", people = "IGUI_ALJ_NewsFeed_People", schedule = "IGUI_ALJ_NewsFeed_Schedule",
    fights = "IGUI_ALJ_NewsFeed_Fights", missions = "IGUI_ALJ_NewsFeed_Missions", reputation = "IGUI_ALJ_NewsFeed_Reputation",
    other = "IGUI_ALJ_NewsFeed_Other" }

-- The kinds' colours: the window's (People's, Schedule's), as the design gives them.
Nw.colors = { missions = P.colors.mid, fights = P.colors.red, schedule = S.colors.sleep, people = P.colors.green, reputation = N.colors.muted,
    other = P.colors.dim, time = P.colors.dim, rule = P.colors.rule }

local function list(t) return type(t) == "table" and t or {} end

-- ---------------------------------------------------------------- what is shown
function Nw.categoryOf(key)
    key = tostring(key or "")
    local known = Nw.categories[key]
    if known ~= nil then return known end
    for _, p in ipairs(Nw.prefixes) do
        if string.find(key, p[1]) ~= nil then return p[2] end
    end
    return "other"
end

function Nw.categoryText(cat) return J.t(Nw.filterKeys[cat] or Nw.filterKeys.other) end

-- Which day an item is in: 0 today, 1 yesterday, n days ago (by the clock when it is known, else by 24 h blocks).
function Nw.dayOf(h, now, tod)
    local ago = math.max(0, (tonumber(now) or 0) - (tonumber(h) or 0))
    tod = tonumber(tod)
    if tod == nil then return math.floor(ago / 24) end
    if ago <= tod then return 0 end
    return math.floor((ago - tod) / 24) + 1
end

-- When it came in: its clock ("09:55"), or "3 h ago" without a clock.
function Nw.when(h, now, tod)
    tod = tonumber(tod)
    local ago = math.max(0, (tonumber(now) or 0) - (tonumber(h) or 0))
    if tod == nil then return ago < 1 and J.t("IGUI_ALJ_Faction_NewsNow") or J.t("IGUI_ALJ_Faction_NewsAgo", math.floor(ago)) end
    return H.clock(tod - ago)
end

-- A day's heading: TODAY, YESTERDAY, 3 DAYS AGO; with the new items in it counted ("TODAY · 3 NEW").
function Nw.dayText(day, new)
    local text = day == 0 and J.t("IGUI_ALJ_NewsFeed_Today") or day == 1 and J.t("IGUI_ALJ_NewsFeed_Yesterday") or J.t("IGUI_ALJ_NewsFeed_DaysAgo", day)
    if (new or 0) > 0 then text = J.t("IGUI_ALJ_NewsFeed_DayNew", text, new) end
    return text
end

-- What the section shows: { filter, days = { { day, text, new, items = { { when, cat, catText, color, text, base, new } } } },
-- counts (items per kind), total, empty (the line when nothing shows) }. since: the newest hour the player had seen when
-- they opened News (nil: never, so everything is new); multi: the report has more than one base (each item names its own).
function Nw.model(report, filter, since, now, tod)
    filter = Nw.filterKeys[filter] ~= nil and filter or "all"
    now = tonumber(now) or J.worldHours()
    local news = list(type(report) == "table" and report.news or nil)
    local multi = #list(type(report) == "table" and report.bases or nil) > 1
    local out = { filter = filter, days = {}, counts = {}, total = 0 }
    local byDay = {}
    for _, n in ipairs(news) do   -- (the report's news comes newest first)
        if type(n) == "table" and n.k ~= nil then
            local cat = Nw.categoryOf(n.k)
            out.counts[cat] = (out.counts[cat] or 0) + 1
            out.total = out.total + 1
            if filter == "all" or filter == cat then
                local day = Nw.dayOf(n.h, now, tod)
                local group = byDay[day]
                if group == nil then
                    group = { day = day, new = 0, items = {} }
                    byDay[day] = group
                    out.days[#out.days + 1] = group
                end
                local new = since == nil or (tonumber(n.h) or 0) > since
                if new then group.new = group.new + 1 end
                group.items[#group.items + 1] = { when = Nw.when(n.h, now, tod), cat = cat, catText = Nw.categoryText(cat), color = Nw.colors[cat] or Nw.colors.other,
                    text = J.t(n.k, unpack(J.noticeArgs(list(n.a)))), base = multi and n.base ~= nil and tostring(n.base) or nil, new = new }
            end
        end
    end
    for _, g in ipairs(out.days) do g.text = Nw.dayText(g.day, g.new) end
    if out.total == 0 then out.empty = J.t("IGUI_ALJ_Faction_NewsNone")
    elseif #out.days == 0 then out.empty = J.t("IGUI_ALJ_NewsFeed_NoneOfKind", Nw.categoryText(filter)) end
    return out
end

-- ---------------------------------------------------------------- layout
-- The sizes at the design's spacing, or compact.
function Nw.sizes(m, compact)
    if compact then return { gap = F.gap, itemPad = 3, lineGap = 1, dayH = m.small + 6, dayGap = 4, colGap = 8 } end
    return { gap = 14, itemPad = 9, lineGap = 2, dayH = m.small + 12, dayGap = 6, colGap = 12 }
end

-- The columns over rows that wide: the clock (as wide as the widest when shown), the kind (the widest kind's name), the text.
function Nw.columns(width, model, z)
    local timeW = F.textW(UIFont.Small, "00:00")
    for _, g in ipairs(model.days) do
        for _, it in ipairs(g.items) do timeW = math.max(timeW, F.textW(UIFont.Small, it.when)) end
    end
    local catW = 0
    for _, id in ipairs(Nw.filters) do if id ~= "all" then catW = math.max(catW, F.textW(UIFont.Small, Nw.categoryText(id))) end end
    catW = math.max(catW, F.textW(UIFont.Small, Nw.categoryText("other")))
    local textX = timeW + z.colGap + catW + z.colGap
    return { timeX = 0, timeW = timeW, catX = timeW + z.colGap, catW = catW, textX = textX, textW = math.max(60, width - textX) }
end

-- The feed's rows for rows that wide: a day's heading, then its items (each wrapped to the text column, the base's name -
-- with more than one base - at the right of its first line), each with its height. No item: one row saying why.
function Nw.rows(model, m, z, width)
    local rows = {}
    local cols = Nw.columns(width, model, z)
    local lineH = m.small + z.lineGap
    for i, g in ipairs(model.days) do
        rows[#rows + 1] = { k = "day", text = g.text, new = g.new > 0, h = z.dayH + (i > 1 and z.dayGap or 0) }
        for _, it in ipairs(g.items) do
            local baseW = it.base and (F.textW(UIFont.Small, it.base) + z.colGap) or 0
            if baseW > cols.textW / 3 then baseW = 0 end
            local lines = F.wrap(it.text, UIFont.Small, cols.textW - baseW)
            rows[#rows + 1] = { k = "item", item = it, lines = lines, baseW = baseW, h = #lines * lineH - z.lineGap + 2 * z.itemPad }
        end
    end
    if #rows == 0 then rows[1] = { k = "empty", text = model.empty or "", h = m.small + 2 * z.itemPad } end
    rows.cols = cols
    return rows
end

-- The section laid out in w x h: { show (the label: x, y, w), filters (a box per id), list, rows, cols, listRows (one-line
-- items it shows), compact, z }.
function Nw.layout(m, w, h, model, compact)
    model = model or Nw.model(nil)
    local z = Nw.sizes(m, compact)
    local pad = F.pad
    local innerW = w - 2 * pad
    local out = { compact = compact == true, z = z, filters = {} }
    local group = { { id = "show", w = F.textW(UIFont.Small, J.t("IGUI_ALJ_NewsFeed_Show")) + 4 } }
    for _, id in ipairs(Nw.filters) do group[#group + 1] = { id = id, w = S.buttonW(Nw.categoryText(id)) } end
    local placed, filtersH = F.flow({ group }, innerW, m.btn, 8)
    for _, c in ipairs(placed) do
        local box = { x = pad + c.x, y = pad + c.y, w = c.w, h = m.btn }
        if c.item.id == "show" then out.show = box else out.filters[c.item.id] = box end
    end
    local y = pad + filtersH + z.gap
    out.list = { x = pad, y = y, w = innerW, h = h - pad - y }
    out.rows = Nw.rows(model, m, z, innerW - F.scrollW)
    out.cols = out.rows.cols
    out.itemH = m.small + 2 * z.itemPad
    out.listRows = math.floor(math.max(0, out.list.h - z.dayH) / out.itemH)
    if not compact and out.listRows < Nw.minRows then return Nw.layout(m, w, h, model, true) end
    return out
end

-- What is wrong with a layout (empty: it fits): a button outside the section or over another, the feed too short.
function Nw.problems(m, lay, w, h)
    local out = {}
    local boxes = { { id = "news feed", x = lay.list.x, y = lay.list.y, w = lay.list.w, h = math.max(0, lay.list.h) } }
    for _, id in ipairs(Nw.filters) do
        local b = lay.filters[id]
        if b == nil then out[#out + 1] = "filter " .. id .. " missing" else boxes[#boxes + 1] = { id = "filter " .. id, x = b.x, y = b.y, w = b.w, h = b.h } end
    end
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    if lay.listRows < Nw.minRowsCompact then out[#out + 1] = "news feed too short" end
    return out
end

-- The fit for a report (W.fit).
function Nw.fit(m, w, h, report)
    local lay = Nw.layout(m, w, h, Nw.model(report, "all", nil, J.worldHours(), J.timeOfDay()))
    return lay, Nw.problems(m, lay, w, h)
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
local function write(el, text, x, y, c) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, UIFont.Small) end

-- One row of the feed (the list's own coordinates; width: the rows' width, less the scrollbar). ctx = { lay, m }.
function Nw.drawRow(el, top, row, width, ctx)
    local lay, NC = ctx.lay, N.colors
    local m = ctx.m or F.metrics()
    local z = lay.z or Nw.sizes(m, lay.compact)
    if row.k == "day" then
        write(el, clip(row.text, UIFont.Small, width), 0, top + row.h - z.dayH + math.floor((z.dayH - m.small) / 2), row.new and NC.accent or NC.muted)
        return
    end
    if row.k == "empty" then
        write(el, clip(row.text, UIFont.Small, width), 0, top + z.itemPad, NC.muted)
        return
    end
    local it, cols = row.item, lay.cols
    el:drawRect(0, top, width, 1, 1, Nw.colors.rule[1], Nw.colors.rule[2], Nw.colors.rule[3])
    local y = top + z.itemPad
    write(el, it.when, cols.timeX, y, Nw.colors.time)
    write(el, clip(it.catText, UIFont.Small, cols.catW), cols.catX, y, it.color)
    local lineH = m.small + z.lineGap
    for i, line in ipairs(row.lines) do
        local maxW = cols.textW - (i == 1 and row.baseW or 0)
        local text = clip(line, UIFont.Small, maxW)
        write(el, text, cols.textX, y + (i - 1) * lineH, NC.text)
        if it.new then write(el, text, cols.textX + 1, y + (i - 1) * lineH, NC.text) end   -- (the design's semibold)
    end
    if row.baseW > 0 then el:drawTextRight(it.base, width, y, Nw.colors.time[1], Nw.colors.time[2], Nw.colors.time[3], 1, UIFont.Small) end
end

-- Every row drawn one under another from `top` (the offline tests); returns the height used.
function Nw.drawAll(el, top, lay, m)
    local y = top
    for _, row in ipairs(lay.rows) do
        Nw.drawRow(el, y, row, lay.list.w - F.scrollW, { lay = lay, m = m })
        y = y + row.h
    end
    return y - top
end

-- The panel: "Show" before the buttons. W: the window.
function Nw.draw(el, W)
    local lay = W.newsLayout
    if lay == nil or lay.show == nil then return end
    local m = W.m or F.metrics()
    write(el, J.t("IGUI_ALJ_NewsFeed_Show"), lay.show.x, lay.show.y + math.floor((m.btn - m.small) / 2), N.colors.muted)
end

return Nw
