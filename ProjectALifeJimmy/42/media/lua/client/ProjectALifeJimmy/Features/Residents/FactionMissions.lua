-- The faction window's Missions section in the design's look (docs/ui-rework.md, milestone 2): OUT NOW, a card per party
-- out (the kind and who, the base, where they came from and when they left, a bar to the hour they are due back, Call
-- back); SEND A MISSION, six kind cards (scavenge, patrol, escort me, patrol an area, hunt, trade) with Who goes (up to
-- four, picked from a menu), Every day (a tick box: the routine menu instead of sending now) and Send; then one list that
-- scrolls with EVERY DAY (the routines, a click runs, pauses or stops one) and RECENT (what came back, from the news).
-- This file says what is shown (M.model, from the report) and where (M.layout: compact when the design's spacing would
-- leave the lower list too short, as at a doubled font on 1280 x 720), and draws it (M.draw for the panel, M.drawCard for
-- a party out, M.drawRow for the lower list). FactionWindow.lua builds the controls and runs the commands.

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

local M = {}
J.FactionMissions = M

M.kinds = { "scavenge", "patrol", "escort", "patrolArea", "hunt", "trade" }   -- the kind cards, in the design's order
M.routineKinds = P.routineKinds   -- the kinds that can be every day (the others need you there, or a target picked then)
M.partyMax = P.partyMax           -- who goes: up to four
M.outShown = 2                    -- party cards the out-now list shows before it scrolls (one when compact)
M.minRows = 2                     -- rows the lower list shows at least at the design's spacing; fewer and it goes compact
M.minRowsCompact = 1              -- and at least this many when compact, or the layout has a problem
M.recentMax = 6                   -- results under RECENT
M.kindsPer = { 3, 2, 1 }          -- kind cards on a row: three where every name fits, else two, else one
-- The news that says how a mission ended, and its tone under RECENT.
M.recentTone = { IGUI_ALJ_News_MissionBack = "good", IGUI_ALJ_News_MissionLost = "bad", IGUI_ALJ_News_MissionNeverBack = "bad",
    IGUI_ALJ_News_MissionBackLate = "good", IGUI_ALJ_Roster_TripMissed = "bad",
    IGUI_ALJ_Roster_TripSkipped = "warn" }

-- The design's colours are the window's (the menu's, Home's, People's, Schedule's): no palette of its own.
M.colors = { card = H.colors.tileBg, edge = S.colors.edge, picked = N.colors.selected, track = P.colors.rule, dim = P.colors.dim,
    good = P.colors.green, bad = P.colors.red, field = P.colors.field, button = N.colors.button, buttonEdge = N.colors.buttonEdge }

local function list(t) return type(t) == "table" and t or {} end
local function sep() return J.t("IGUI_ALJ_Home_Sep") end

-- ---------------------------------------------------------------- names
M.kindNames = { scavenge = "IGUI_ALJ_Faction_Mission_Scavenge", patrol = "IGUI_ALJ_Faction_Mission_Patrol",
    patrolArea = "IGUI_ALJ_Faction_Mission_PatrolArea", hunt = "IGUI_ALJ_Faction_Mission_Hunt", trade = "IGUI_ALJ_Faction_Mission_Trade",
    escort = "IGUI_ALJ_Faction_Mission_Escort", cleanup = "IGUI_ALJ_Routine_KindCleanup" }

-- A mission's kind as a word ("Scavenge", "Area patrol").
function M.kindName(kind)
    local key = M.kindNames[kind]
    if key ~= nil then return J.t(key) end
    return (string.gsub(tostring(kind), "^%l", string.upper))
end

-- The routines' kinds (Schedule.lua) and their names.
M.routineNames = { scavenge = "IGUI_ALJ_Faction_Mission_Scavenge", patrol = "IGUI_ALJ_Faction_Mission_Patrol",
    patrolArea = "IGUI_ALJ_Faction_Mission_PatrolArea", cleanup = "IGUI_ALJ_Routine_KindCleanup" }
function M.routineKindName(kind) return M.routineNames[kind] and J.t(M.routineNames[kind]) or tostring(kind) end

-- "Scavenge, 3" / "Area patrol, 2, 8 h" / "Clean-up, Ann".
function M.routineWhat(m)
    local name = M.routineKindName(m.kind)
    if m.kind == "cleanup" then return J.t("IGUI_ALJ_Routine_What", name, m.cleaner and tostring(m.cleaner) or J.t("IGUI_ALJ_Routine_Anyone")) end
    if m.kind == "patrolArea" then return J.t("IGUI_ALJ_Routine_WhatArea", name, tonumber(m.party) or 1, tonumber(m.hours) or 12) end
    return J.t("IGUI_ALJ_Routine_What", name, tonumber(m.party) or 1)
end

-- A routine's state: text, colour (FactionCards' colours; S.tone gives the design's).
function M.routinePill(m, report, now)
    local C = F.colors
    now = tonumber(now) or J.worldHours()
    if type(report) == "table" and report.routinesOn == false then return J.t("IGUI_ALJ_Routine_PillOff"), C.grey end
    if m.paused then return J.t("IGUI_ALJ_Routine_PillPaused"), C.grey end
    if m.onDutyUntil and tonumber(m.onDutyUntil) > now then return J.t("IGUI_ALJ_Routine_PillOnDuty"), C.purple end
    if m.wait then return J.t("IGUI_ALJ_Routine_PillWaiting"), C.yellow end
    local nextH = tonumber(m.nextH)
    if nextH == nil then return J.t("IGUI_ALJ_Routine_PillIn", "?"), C.blue end
    if nextH <= now then return J.t("IGUI_ALJ_Routine_PillDue"), C.green end
    return J.t("IGUI_ALJ_Routine_PillIn", math.max(1, math.ceil(nextH - now))), C.blue
end

-- ---------------------------------------------------------------- what is shown
-- The people of the report out with that mission (their rows carry its id).
function M.members(report, id)
    local out = {}
    if id == nil then return out end
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
        for _, p in ipairs(list(b.people)) do
            if type(p) == "table" and p.missionId == id then out[#out + 1] = p end
        end
    end
    return out
end

-- Where a party is, in a word or two: heading out, out (heading for the target), escorting you, patrolling.
function M.phaseText(mi)
    if mi.phase == "out" and mi.target ~= nil then return J.t("IGUI_ALJ_Missions_HeadingFor", tostring(mi.target)) end
    local key = "IGUI_ALJ_Missions_Phase_" .. tostring(mi.phase)
    local known = { leaving = true, out = true, escort = true, patrolling = true }
    return known[mi.phase] and J.t(key) or tostring(mi.phase or "")
end

-- A party out, as its card: { id, kind, uids, title ("Scavenge · Cy, Dee"), sub (the base, where it came from, when it
-- left, where it is), frac (the bar: from leaving to the hour due back; nil without one), left / right (over the bar) }.
function M.outCard(mi, report)
    local people = M.members(report, mi.id)
    local names, uids = {}, {}
    for _, p in ipairs(people) do
        names[#names + 1] = tostring(p.name or "?")
        uids[#uids + 1] = p.uid
    end
    local count = tonumber(mi.count) or #people
    local who = #names > 0 and table.concat(names, ", ")
        or J.t("IGUI_ALJ_Faction_MissionCount", count, count == 1 and J.t("IGUI_ALJ_Faction_Person") or J.t("IGUI_ALJ_Faction_People"), "")
    local card = { id = mi.id, kind = mi.kind, uids = uids, title = M.kindName(mi.kind) .. sep() .. who }
    local parts = { tostring(mi.base or "?") }
    if mi.from == "schedule" then parts[#parts + 1] = J.t("IGUI_ALJ_Missions_FromSchedule")
    elseif mi.from == "routine" then parts[#parts + 1] = J.t("IGUI_ALJ_Missions_FromRoutine") end
    if mi.leftAt ~= nil then parts[#parts + 1] = J.t("IGUI_ALJ_Missions_LeftAt", tostring(mi.leftAt)) end
    parts[#parts + 1] = M.phaseText(mi)
    card.sub = table.concat(parts, sep())
    local eta, total = tonumber(mi.eta), tonumber(mi.total)
    if eta ~= nil and total ~= nil and total > 0 then
        card.frac = math.max(0, math.min(1, 1 - eta / total))
        card.left = eta > 0 and J.t("IGUI_ALJ_Faction_BackIn", eta) or J.t("IGUI_ALJ_Faction_OnTheWay")
        if mi.due ~= nil then card.right = J.t("IGUI_ALJ_Missions_Due", tostring(mi.due)) end
    elseif mi.phase == "patrolling" and tonumber(mi.left) ~= nil then
        card.left = J.t("IGUI_ALJ_Faction_BackIn", tonumber(mi.left))
    end
    return card
end

-- The kind cards: { id, name, desc, every (can be every day) }.
function M.kindCards()
    local out = {}
    for _, id in ipairs(M.kinds) do
        out[#out + 1] = { id = id, name = J.t("IGUI_ALJ_Missions_Card_" .. id), desc = J.t("IGUI_ALJ_Missions_CardTip_" .. id),
            every = M.routineKinds[id] == true }
    end
    return out
end

-- How long ago a news item was ("just now", "3 h ago").
local function ago(h, now)
    local n = math.max(0, math.floor((tonumber(now) or 0) - (tonumber(h) or 0)))
    return n < 1 and J.t("IGUI_ALJ_Faction_NewsNow") or J.t("IGUI_ALJ_Faction_NewsAgo", n)
end

-- RECENT: how the latest missions ended, from the news (newest first, M.recentMax at most): { text, tone, right (when and
-- where) }. A report with none of that news: each base's last result line (the old card's "Latest").
function M.recent(report, now)
    local out = {}
    for _, n in ipairs(list(type(report) == "table" and report.news or nil)) do
        local tone = type(n) == "table" and M.recentTone[n.k] or nil
        if tone ~= nil and #out < M.recentMax then
            out[#out + 1] = { text = J.t(n.k, unpack(J.noticeArgs(list(n.a)))), tone = tone, right = ago(n.h, now) .. sep() .. tostring(n.base or "") }
        end
    end
    if #out == 0 then
        for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
            if b.lastMission ~= nil and #out < M.recentMax then out[#out + 1] = { text = J.shown(b.lastMission), tone = "plain", right = tostring(b.name) } end
        end
    end
    return out
end

-- A routine as a row of the lower list: { r, title, pill, color, line }.
function M.routineRow(rt, report, now)
    local every = tonumber(rt.every) or 1
    local hour = string.format("%02d:00", tonumber(rt.hour) or 0)
    local what = M.routineWhat(rt)
    local title = every > 1 and J.t("IGUI_ALJ_Routine_RowTitleN", every, hour, what, tostring(rt.base))
        or J.t("IGUI_ALJ_Routine_RowTitle", hour, what, tostring(rt.base))
    local pill, color = M.routinePill(rt, report, now)
    local last = type(rt.last) == "table" and rt.last.k and J.t(rt.last.k, unpack(J.noticeArgs(list(rt.last.a)))) or J.t("IGUI_ALJ_Routine_RowNever")
    return { r = rt, title = title, pill = pill, color = color, line = last .. "  |  " .. J.t("IGUI_ALJ_Routine_RowBy", tostring(rt.by or "?")) }
end

-- What the section shows: { out (cards), kinds, routines (rows), recent }.
function M.model(report, now)
    now = tonumber(now) or J.worldHours()
    local out, routines = {}, {}
    for _, mi in ipairs(list(type(report) == "table" and report.missions or nil)) do
        if type(mi) == "table" then out[#out + 1] = M.outCard(mi, report) end
    end
    for _, rt in ipairs(list(type(report) == "table" and report.routines or nil)) do
        if type(rt) == "table" then routines[#routines + 1] = M.routineRow(rt, report, now) end
    end
    return { out = out, kinds = M.kindCards(), routines = routines, recent = M.recent(report, now) }
end

-- ---------------------------------------------------------------- who goes
-- Free to go: at home, on no mission, not training (as W.party picks a party from the People section).
function M.isFree(p) return type(p) == "table" and not p.away and p.missionId == nil and p.training == nil end

-- Each base with someone free: { { base, people } }, in the report's order.
function M.freeByBase(report)
    local out = {}
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
        local free = {}
        for _, p in ipairs(list(b.people)) do if M.isFree(p) then free[#free + 1] = p end end
        if #free > 0 then out[#out + 1] = { base = b, people = free } end
    end
    return out
end

-- The party kept across a report: { baseId, uids }, the people no longer free taken off. Nobody picked yet, or everyone
-- picked gone (the party just sent left): the first free person. Emptied by the player: stays empty.
function M.party(report, party)
    local groups = M.freeByBase(report)
    local function first()
        local g = groups[1]
        return g and { baseId = g.base.id, uids = { g.people[1].uid } } or { baseId = nil, uids = {} }
    end
    if type(party) ~= "table" then return first() end
    local had = #list(party.uids)
    local free = {}
    for _, g in ipairs(groups) do
        if g.base.id == party.baseId then for _, p in ipairs(g.people) do free[p.uid] = true end end
    end
    local uids = {}
    for _, uid in ipairs(list(party.uids)) do
        if free[uid] and #uids < M.partyMax then uids[#uids + 1] = uid end
    end
    if #uids == 0 and had > 0 then return first() end
    return { baseId = #uids > 0 and party.baseId or nil, uids = uids }
end

-- A pick in the Who goes menu: someone at the party's base goes or stays (four at most); someone at another base starts a
-- party there.
function M.pick(party, uid, baseId)
    party = type(party) == "table" and party or { uids = {} }
    if party.baseId ~= baseId or #list(party.uids) == 0 then return { baseId = baseId, uids = { uid } } end
    local uids, found = {}, false
    for _, u in ipairs(list(party.uids)) do
        if u == uid then found = true else uids[#uids + 1] = u end
    end
    if not found and #uids < M.partyMax then uids[#uids + 1] = uid end
    return { baseId = #uids > 0 and baseId or nil, uids = uids }
end

-- The Who goes menu as rows (FactionWindow.lua buildMenu): each base with someone free, greyed, then its free people, a
-- pick each ({ op = "who", uid, baseId }); those going read "(going)"; past four, the rest greyed with why.
function M.whoRows(report, party)
    party = type(party) == "table" and party or { uids = {} }
    local going = {}
    for _, uid in ipairs(list(party.uids)) do going[uid] = true end
    local rows, partyBase = {}, ""
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
        if b.id == party.baseId then partyBase = tostring(b.name) end
    end
    for _, g in ipairs(M.freeByBase(report)) do
        rows[#rows + 1] = { label = tostring(g.base.name) }
        for _, p in ipairs(g.people) do
            local row = { label = going[p.uid] and J.t("IGUI_ALJ_Missions_WhoGoing", tostring(p.name)) or tostring(p.name),
                pick = { op = "who", uid = p.uid, baseId = g.base.id } }
            if g.base.id ~= party.baseId and #list(party.uids) > 0 then row.tip = J.t("IGUI_ALJ_Missions_WhoOtherBase", partyBase) end
            if g.base.id == party.baseId and not going[p.uid] and #list(party.uids) >= M.partyMax then
                row.pick, row.why = nil, J.t("IGUI_ALJ_Missions_WhyFull", M.partyMax)
            end
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then rows[1] = { label = J.t("IGUI_ALJ_Missions_NobodyFree") } end
    return rows
end

-- What the Who goes select says: the names going, or that nobody is picked.
function M.whoText(report, party)
    local names = {}
    for _, uid in ipairs(list(type(party) == "table" and party.uids or nil)) do
        for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
            for _, p in ipairs(list(b.people)) do if type(p) == "table" and p.uid == uid then names[#names + 1] = tostring(p.name or "?") end end
        end
    end
    return #names > 0 and table.concat(names, ", ") or J.t("IGUI_ALJ_Missions_WhoNobody")
end

-- Can this kind be every day here (a routine kind, routines on)?
function M.everyOk(report, kind)
    return M.routineKinds[kind] == true and not (type(report) == "table" and report.routinesOn == false)
end

-- Can Send go: true, or false and why.
function M.canSend(report, party, kind)
    if type(report) ~= "table" then return false, "" end
    if kind == nil then return false, J.t("IGUI_ALJ_Missions_WhyKind") end
    if type(party) ~= "table" or #list(party.uids) == 0 then return false, J.t("IGUI_ALJ_Missions_WhyNobody") end
    return true
end

-- ---------------------------------------------------------------- layout
-- The sizes at the design's spacing, or compact (kind cards without their line under the name, smaller gaps).
function M.sizes(m, compact)
    if compact then
        return { gap = F.gap, cellGap = 4, cardPad = 6, kindPad = 6, titleH = m.small + 4, rowH = m.small + 6, routineH = 2 * m.small + 6,
            labelGap = 2, sendGap = F.gap, desc = false }
    end
    return { gap = 18, cellGap = 8, cardPad = math.max(10, math.floor(m.small * 0.75)), kindPad = math.max(10, math.floor(m.small * 0.7)),
        titleH = m.small + 10, rowH = m.small + 10, routineH = 2 * m.small + 12, labelGap = 4, sendGap = 10, desc = true }
end

-- A party card's height: the title (medium) over the line under it, or Call back, whichever is taller.
function M.cardH(m, z) return math.max(2 * z.cardPad + m.medium + 4 + m.small, m.btn + 2 * z.cardPad) end

-- Inside a card that wide (its own coordinates): the texts at the left, the bar and its labels, Call back at the right.
-- { textX, textW, barX, barW, btnX, btnY, btnW, btnH }.
function M.cardParts(m, width, z)
    local cardH = M.cardH(m, z)
    local btnW = S.buttonW(J.t("IGUI_ALJ_Faction_Btn_Recall"))
    local btnX = width - z.cardPad - btnW
    local barW = math.max(100, math.min(240, math.floor(width * 0.28)))
    local barX = btnX - 16 - barW
    return { textX = z.cardPad, textW = math.max(40, barX - 16 - z.cardPad), barX = barX, barW = barW,
        btnX = btnX, btnY = math.floor((cardH - m.btn) / 2), btnW = btnW, btnH = m.btn }
end

-- How many go on a row of that width (options: most first) when each needs `need` px and they are `gap` apart.
local function perRow(options, width, gap, need)
    for _, per in ipairs(options) do
        if per == 1 or math.floor((width - (per - 1) * gap) / per) >= need then return per end
    end
    return 1
end

-- The lower list's rows for a model: EVERY DAY and its routines (or a line saying how to set one), RECENT and its
-- results (or a line saying nothing is back yet), each with its height.
function M.lowerRows(model, z)
    local rows = {}
    local function add(row) rows[#rows + 1] = row return row end
    add({ k = "title", text = J.t("IGUI_ALJ_Missions_EveryDayTitle"), h = z.titleH })
    if #model.routines == 0 then add({ k = "empty", text = J.t("IGUI_ALJ_Missions_NoRoutines"), h = z.rowH }) end
    for _, rt in ipairs(model.routines) do add({ k = "routine", row = rt, h = z.routineH }) end
    rows[#rows].h = rows[#rows].h + z.cellGap
    add({ k = "title", text = J.t("IGUI_ALJ_Missions_Recent"), h = z.titleH })
    if #model.recent == 0 then add({ k = "empty", text = J.t("IGUI_ALJ_Missions_NoRecent"), h = z.rowH }) end
    for _, r in ipairs(model.recent) do add({ k = "recent", row = r, h = z.rowH }) end
    return rows
end

-- The section laid out in w x h for a model: { outTitle, out (the party list: x, y, w, h, itemH, shown), sendTitle, kinds
-- (a box each: id, x, y, w, h), per, label (Who goes' label), who, every, send (the controls' boxes), list (the lower
-- list), rows (its rows), listRows (rows of the usual height it shows), compact, z }. When the design's spacing would leave
-- the lower list fewer than M.minRows rows, the spacing goes compact.
function M.layout(m, w, h, model, compact)
    model = model or M.model(nil)
    local z = M.sizes(m, compact)
    local pad = F.pad
    local innerW = w - 2 * pad
    local out = { compact = compact == true, z = z, rowH = z.rowH }
    local y = pad
    out.outTitle = { x = pad, y = y, h = z.titleH }
    y = y + z.titleH
    local cardH = M.cardH(m, z)
    local n = #model.out
    local shown = math.max(1, math.min(n, compact and 1 or M.outShown))
    out.cardH = cardH
    out.out = { x = pad, y = y, w = innerW, itemH = cardH + z.cellGap, shown = n == 0 and 0 or shown,
        h = n == 0 and z.rowH or (shown * (cardH + z.cellGap) - z.cellGap) }
    y = y + out.out.h + z.gap
    out.sendTitle = { x = pad, y = y, h = z.titleH }
    y = y + z.titleH
    local need = 0
    for _, k in ipairs(model.kinds) do need = math.max(need, F.textW(UIFont.Medium, k.name)) end
    local per = perRow(M.kindsPer, innerW, z.cellGap, need + 2 * z.kindPad)
    local kw = math.floor((innerW - (per - 1) * z.cellGap) / per)
    local kh = 2 * z.kindPad + m.medium + (z.desc and (2 + m.small) or 0)
    out.per, out.kinds = per, {}
    for i, k in ipairs(model.kinds) do
        local col, row = (i - 1) % per, math.floor((i - 1) / per)
        out.kinds[i] = { id = k.id, card = k, x = pad + col * (kw + z.cellGap), y = y + row * (kh + z.cellGap), w = kw, h = kh }
    end
    local rows = math.ceil(#model.kinds / per)
    y = y + rows * kh + (rows - 1) * z.cellGap + z.sendGap
    out.label = { x = pad, y = y }
    local ctrlY = y + m.small + z.labelGap
    local sendW = S.buttonW(J.t("IGUI_ALJ_Missions_Send")) + 12
    local everyW = S.boxSize(m) + 8 + F.textW(UIFont.Small, J.t("IGUI_ALJ_Missions_EveryDay")) + 4
    out.send = { x = w - pad - sendW, y = ctrlY, w = sendW, h = m.btn }
    out.every = { x = out.send.x - 12 - everyW, y = ctrlY, w = everyW, h = m.btn }
    out.who = { x = pad, y = ctrlY, w = math.max(80, out.every.x - 12 - pad), h = m.btn }
    y = ctrlY + m.btn + z.gap
    out.list = { x = pad, y = y, w = innerW, h = h - pad - y }
    out.rows = M.lowerRows(model, z)
    out.listRows = math.floor(math.max(0, out.list.h) / z.rowH)
    if not compact and out.listRows < M.minRows then return M.layout(m, w, h, model, true) end
    return out
end

-- What is wrong with a layout (empty: it fits): a box outside the section or over another, the lower list too short.
function M.problems(m, lay, w, h)
    local out = {}
    local boxes = {
        { id = "out now", x = lay.out.x, y = lay.out.y, w = lay.out.w, h = lay.out.h },
        { id = "who goes", x = lay.who.x, y = lay.who.y, w = lay.who.w, h = lay.who.h },
        { id = "every day", x = lay.every.x, y = lay.every.y, w = lay.every.w, h = lay.every.h },
        { id = "send", x = lay.send.x, y = lay.send.y, w = lay.send.w, h = lay.send.h },
        { id = "missions list", x = lay.list.x, y = lay.list.y, w = lay.list.w, h = math.max(0, lay.list.h) },
    }
    for _, k in ipairs(lay.kinds) do boxes[#boxes + 1] = { id = "kind " .. k.id, x = k.x, y = k.y, w = k.w, h = k.h } end
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    if lay.listRows < M.minRowsCompact then out[#out + 1] = "missions list too short" end
    if lay.who.w < 120 then out[#out + 1] = "who goes too narrow" end
    return out
end

-- The fit for a report (W.fit): laid out with as many party cards as the list shows (the most room it takes).
function M.fit(m, w, h, report)
    local model = M.model(report)
    while #model.out < M.outShown do model.out[#model.out + 1] = { title = "", sub = "", uids = {} } end
    local lay = M.layout(m, w, h, model)
    return lay, M.problems(m, lay, w, h)
end

-- Which kind card is under (x, y) in the section (nil: none).
function M.kindAt(lay, x, y)
    for _, k in ipairs(type(lay) == "table" and lay.kinds or {}) do
        if x >= k.x and x < k.x + k.w and y >= k.y and y < k.y + k.h then return k.id end
    end
    return nil
end

-- Is (x, y) - a card's own coordinates - on its Call back?
function M.onCallBack(m, width, z, x, y)
    local c = M.cardParts(m, width, z)
    return x >= c.btnX and x < c.btnX + c.btnW and y >= c.btnY and y < c.btnY + c.btnH
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function rect(el, x, y, w, h, c, a) el:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end
local function border(el, x, y, w, h, c) el:drawRectBorder(x, y, w, h, 1, c[1], c[2], c[3]) end
local function frame(el, x, y, w, h, fill, edge)
    if J.Style and J.Style.frame(el, x, y, w, h, fill, edge) then return end   -- (A-Life 1.5: its well)
    rect(el, x, y, w, h, fill or M.colors.card, 0.9)
    border(el, x, y, w, h, edge or M.colors.edge)
end

-- A tone of the lower list in the design's colours.
local function toneColor(tone)
    if tone == "good" then return M.colors.good end
    if tone == "bad" then return M.colors.bad end
    if tone == "warn" then return N.colors.warn end
    return N.colors.text
end

-- A party out (its own coordinates; width: the card's). ctx = { lay, m }.
function M.drawCard(el, top, card, width, ctx)
    local lay, NC = ctx.lay, N.colors
    local m = ctx.m or F.metrics()
    local z = lay.z or M.sizes(m, lay.compact)
    local h = lay.cardH or M.cardH(m, z)
    local c = M.cardParts(m, width, z)
    frame(el, 0, top, width, h)
    local ty = top + math.floor((h - m.medium - 4 - m.small) / 2)
    write(el, clip(card.title, UIFont.Medium, c.textW), c.textX, ty, NC.text, UIFont.Medium)
    write(el, clip(card.sub, UIFont.Small, c.textW), c.textX, ty + m.medium + 4, NC.muted)
    if card.left ~= nil or card.right ~= nil then
        local barH = math.max(6, math.floor(m.small / 2))
        local ly = top + math.floor((h - m.small - 4 - barH) / 2)
        -- the clock due at the right only when both texts fit whole side by side (a larger font): else the left one (how
        -- long, or on the way home) alone, cut to the bar, so the two never draw over each other
        local right = card.right ~= nil and tostring(card.right) or nil
        if right ~= nil and card.left ~= nil
            and F.textW(UIFont.Small, card.left) + F.gap + F.textW(UIFont.Small, right) > c.barW then right = nil end
        if right ~= nil then
            el:drawTextRight(clip(right, UIFont.Small, c.barW), c.barX + c.barW, ly, NC.muted[1], NC.muted[2], NC.muted[3], 1, UIFont.Small)
        end
        if card.left ~= nil then write(el, clip(card.left, UIFont.Small, c.barW), c.barX, ly, NC.muted) end
        if card.frac ~= nil then
            local by = ly + m.small + 4
            rect(el, c.barX, by, c.barW, barH, M.colors.track)
            if card.frac > 0 then rect(el, c.barX, by, math.max(1, math.floor(c.barW * card.frac)), barH, NC.accent) end
        end
    end
    -- Call back: drawn as the game's button looks in this palette (it is part of the card's row, which scrolls)
    rect(el, c.btnX, top + c.btnY, c.btnW, c.btnH, M.colors.button, 0.95)
    border(el, c.btnX, top + c.btnY, c.btnW, c.btnH, M.colors.buttonEdge)
    local label = J.t("IGUI_ALJ_Faction_Btn_Recall")
    write(el, label, c.btnX + math.floor((c.btnW - F.textW(UIFont.Small, label)) / 2), top + c.btnY + math.floor((c.btnH - m.small) / 2), NC.text)
end

-- One row of the lower list (its own coordinates; width: the rows' width, less the scrollbar). ctx = { lay, m }.
function M.drawRow(el, top, row, width, ctx)
    local lay, NC = ctx.lay, N.colors
    local m = ctx.m or F.metrics()
    local z = lay.z or M.sizes(m, lay.compact)
    if row.k == "title" then
        write(el, clip(row.text, UIFont.Small, width), 0, top + math.floor((z.titleH - m.small) / 2), NC.muted)
    elseif row.k == "routine" then
        local r = row.row
        local pillW = F.textW(UIFont.Small, r.pill) + 12
        local y = top + math.floor((z.routineH - 2 * m.small - 2) / 2)
        rect(el, 0, top, width, 1, P.colors.rule)
        write(el, clip(r.title, UIFont.Small, math.max(40, width - pillW - 12)), 0, y, NC.text)
        local tone = S.tone(r.color)
        el:drawTextRight(tostring(r.pill), width, y, tone[1], tone[2], tone[3], 1, UIFont.Small)
        write(el, clip(r.line, UIFont.Small, width), 0, y + m.small + 2, M.colors.dim)
    elseif row.k == "recent" then
        local r = row.row
        local y = top + math.floor((z.rowH - m.small) / 2)
        local rightW = r.right and (F.textW(UIFont.Small, r.right) + 16) or 0
        if rightW > width / 2 then rightW = 0 end
        write(el, clip(r.text, UIFont.Small, math.max(40, width - rightW)), 0, y, toneColor(r.tone))
        if rightW > 0 then el:drawTextRight(tostring(r.right), width, y, M.colors.dim[1], M.colors.dim[2], M.colors.dim[3], 1, UIFont.Small) end
    else   -- empty
        write(el, clip(row.text, UIFont.Small, width), 0, top + math.floor((z.rowH - m.small) / 2), NC.muted)
    end
end

-- Every lower row drawn one under another from `top` (the offline tests); returns the height used.
function M.drawAll(el, top, lay, width, m)
    local y = top
    for _, row in ipairs(lay.rows) do
        M.drawRow(el, y, row, width, { lay = lay, m = m })
        y = y + row.h
    end
    return y - top
end

-- The kind cards (the one picked in the selection green with the tan edge), the titles and Who goes' label, on the section's panel. W: the
-- window (its layout and the kind picked).
function M.draw(el, W)
    local lay = W.missionsLayout
    if lay == nil then return end
    local m = W.m or F.metrics()
    local NC, z = N.colors, lay.z
    write(el, J.t("IGUI_ALJ_Missions_OutNow"), lay.outTitle.x, lay.outTitle.y + math.floor((z.titleH - m.small) / 2), NC.muted)
    write(el, J.t("IGUI_ALJ_Missions_SendTitle"), lay.sendTitle.x, lay.sendTitle.y + math.floor((z.titleH - m.small) / 2), NC.muted)
    for _, k in ipairs(lay.kinds) do
        local picked = k.id == W.missionKind
        frame(el, k.x, k.y, k.w, k.h, picked and M.colors.picked or M.colors.card, picked and NC.accent or M.colors.edge)
        local inner = k.w - 2 * z.kindPad
        write(el, clip(k.card.name, UIFont.Medium, inner), k.x + z.kindPad, k.y + z.kindPad, NC.text, UIFont.Medium)
        if z.desc then write(el, clip(k.card.desc, UIFont.Small, inner), k.x + z.kindPad, k.y + z.kindPad + m.medium + 2, NC.muted) end
    end
    write(el, J.t("IGUI_ALJ_Missions_WhoLabel", M.partyMax), lay.label.x, lay.label.y, NC.muted)
end

return M
