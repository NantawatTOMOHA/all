-- The My people window's size (docs/ui-rework.md "How the frame works"): what it opens at (W.plan: today's size from the
-- People section's wants, at most W.screenShare of the screen, never under its minimum), its minimum (W.minSize: the
-- smallest size every section's fit check passes, W.fitAt), the fit for the self-test (W.fit), and moving and resizing:
-- a new size lays every section out again once the drag is over (W.watch / W.relayout: the window is built again at the
-- new size, on the same section, with the same people picked), and each player's place and size is kept
-- (Services/WindowGeom.lua, window "my_people"). FactionWindow.lua builds the window with these.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/WindowGeom"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Features/Residents/FactionHome"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Features/Residents/FactionSchedule"
require "ProjectALifeJimmy/Features/Residents/FactionBases"
require "ProjectALifeJimmy/Features/Residents/FactionMissions"
require "ProjectALifeJimmy/Features/Residents/FactionReputation"
require "ProjectALifeJimmy/Features/Residents/FactionNews"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav
local H = J.FactionHome
local P = J.FactionPeople
local S = J.FactionSchedule
local Bs = J.FactionBases
local Ms = J.FactionMissions
local Rp = J.FactionReputation
local Nw = J.FactionNews
local Geo = J.WindowGeom

local W = J.FactionWindow or {}   -- (loaded before FactionWindow.lua: alphabetical order)
J.FactionWindow = W

W.screenShare = 0.8         -- the window opens at most this share of the screen each way (unless its minimum needs more)
W.geomId = "my_people"      -- its line in the saved places' file
W.minFromW, W.minFromH = 400, 300   -- the minimum size is searched from here up

local textW = F.textW

local function player() return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil end

-- The tallest sheet anyone in the report has at that width (P.sheetLayout), with two wound chips when nobody has any (the
-- portrait column's room); a sheet for nobody when the report has no one.
function W.tallestSheet(report, m, width)
    local best
    for _, b in ipairs(type(report) == "table" and type(report.bases) == "table" and report.bases or {}) do
        for _, q in ipairs(type(b.people) == "table" and b.people or {}) do
            if type(q) == "table" then
                local model = P.sheet(q, b, report, {})
                if #model.chips == 0 then model.chips = { { text = J.t("IGUI_ALJ_People_Bleeding") }, { text = J.t("IGUI_ALJ_People_Bleeding") } } end
                local lay = P.sheetLayout(m, width, 10000, model)
                if best == nil or lay.contentH > best.contentH then best = lay end
            end
        end
    end
    return best or P.sheetLayout(m, width, 10000, P.sheet({ uid = "?", name = "?" }, nil, report, {}))
end

-- The tallest sheet at a width, kept while the minimum size is searched (W.sheetMemo: the same report and font, many
-- heights at one width).
local function tallestAt(report, m, width)
    local memo = W.sheetMemo
    if memo == nil or memo.report ~= report or memo.small ~= m.small then return W.tallestSheet(report, m, width) end
    local hit = memo.byW[width]
    if hit == nil then
        hit = W.tallestSheet(report, m, width)
        memo.byW[width] = hit
    end
    return hit
end

-- Would the window fit winW x h at these metrics? { w (the content area's width), h, winW, navW, problems (empty when
-- every section's boxes lie inside it and none is over another: People's search box, selects, list and sheet with its
-- portrait column and TODAY tiles; Schedule's top row, banner, grid and foot; Bases' list, tabs, toolbar, plan and parts
-- and its Overview's tiles and stores; Missions, Reputation, News, Home; the side menu), and what each section shows
-- (sheetH, sheetWants, portraitW / portraitH, listRows, gridRows..., basesRows..., missionsRows, repRows, newsRows,
-- homeRows) }. filters: the People section's two selects (P.filterItems).
function W.fitAt(m, winW, h, report, filters)
    filters = filters or P.filterItems(report)
    local navW = N.width()
    local w = winW - navW
    local inner = h - m.chrome
    local lay = P.layout(m, w, inner, filters, F.scheduleWorld(report))
    local out = { w = w, h = h, winW = winW, navW = navW, problems = P.problems(m, lay, w, inner), sheetH = lay.sheet.h,
        listRows = math.floor(lay.list.h / P.rowH(m)) }
    local function add(text) out.problems[#out.problems + 1] = text end
    local tallest = tallestAt(report, m, lay.sheet.w)
    local sheet = P.sheetLayout(m, lay.sheet.w, lay.sheet.h, tallest.model)
    out.sheetWants, out.portraitW, out.portraitH = sheet.contentH, sheet.portrait.w, sheet.portrait.h
    if sheet.columnH > lay.sheet.h + 0.5 then add("portrait column too tall") end
    if sheet.rw < 160 then add("sheet too narrow") end
    if sheet.today ~= nil and sheet.today.tiles[1].w < sheet.today.need then add("TODAY tiles too narrow") end
    if sheet.actions.x < sheet.rx + 40 then add("Actions over the name") end
    -- Schedule (FactionSchedule.lua, S15a): rows the grid shows at once (with the banner at two lines), the rows the
    -- biggest base needs (people, the Posts heading, a row per post, the summary), a shift column's width and whether
    -- "Work  <the longest job>" fits it at this font, whether the rows had to go compact; every box inside the section and
    -- none over another, the top row's controls side by side (gridTopFits: Shifts by keeps its long title).
    local glay = S.layout(m, w, inner, { withRole = true, lines = 2 })
    out.gridRows, out.gridRowsNeeded, out.gridCompact = glay.rows, 0, glay.compact
    for _, b in ipairs(type(report) == "table" and type(report.bases) == "table" and report.bases or {}) do
        out.gridRowsNeeded = math.max(out.gridRowsNeeded, #(b.people or {}) + 2 + (tonumber(b.posts) or 0))
    end
    local shiftW, longest = 0, ""
    for _, c in ipairs(glay.cols) do if c.id == "day" then shiftW = c.w end end
    for _, job in ipairs(type(report) == "table" and type(report.jobs) == "table" and report.jobs or {}) do
        local name = J.shown(job.name) or ""
        if #name > #longest then longest = name end
    end
    out.gridShiftW = shiftW
    out.gridCellFits = textW(UIFont.Small, J.t("IGUI_ALJ_Roster_CellWork", longest ~= "" and longest or "Woodcutter")) <= shiftW - 2 * glay.inset
    local top = S.topRow(m, w, report)
    out.gridTopFits = not top.modeShort
    for _, p in ipairs(S.problems(m, glay, top, w, inner)) do add(p) end
    if top.modeX + top.modeW + F.gap > top.autoX then add("schedule top row crowded") end
    -- Bases: the Bases section (BaseAreas/Manager.lua answers the "basesFit" event: its base list, tabs, toolbar, plan and
    -- parts inside it and none over another) and its Overview's tiles and stores whole for the base that needs the most
    -- room; with bases unused (nobody answers), the select and the counts on their own
    local bask = { w = w, h = inner }
    J.emit("basesFit", bask)
    local blay, bproblems = Bs.fit(m, w, inner, report, bask.overview)
    out.basesRows, out.basesCompact, out.basesTilesPer = blay.shown, blay.compact, blay.rows[1] and blay.rows[1].per or nil
    if type(bask.fit) == "table" then
        out.basesPlan, out.basesPartRows, out.basesToolRows, out.basesShort = bask.fit.plan, bask.fit.partRows, bask.fit.toolRows, bask.fit.compact
        for _, p in ipairs(bask.problems or {}) do add("bases: " .. p) end
    end
    for _, p in ipairs(bproblems) do add(p) end
    -- Missions (FactionMissions.lua): the party cards, the kind cards, Who goes / Every day / Send side by side, and the
    -- lower list (every day, recent) with at least a row
    local mlay, mproblems = Ms.fit(m, w, inner, report)
    out.missionsRows, out.missionsCompact, out.missionsKindsPer = mlay.listRows, mlay.compact, mlay.per
    for _, p in ipairs(mproblems) do add(p) end
    -- Reputation (FactionReputation.lua): the search, the counts, the table with at least two rows, the admin bar and Reset
    -- standing... at the foot (the most room it takes)
    local rlay, rproblems = Rp.fit(m, w, inner, report)
    out.repRows, out.repCompact, out.repCountsBelow = rlay.listRows, rlay.compact, rlay.counts.below == true
    for _, p in ipairs(rproblems) do add(p) end
    -- News (FactionNews.lua): the kind buttons (wrapped when they must) and the feed with at least two items
    local nlay, nproblems = Nw.fit(m, w, inner, report)
    out.newsRows, out.newsCompact = nlay.listRows, nlay.compact
    for _, p in ipairs(nproblems) do add(p) end
    -- Home (FactionHome.lua): the attention box at its cap, the tiles and the news lines it keeps inside the section
    local home = H.layout(m, w, inner, H.modelOf(report), false)
    local lastTile = home.tiles[#home.tiles]
    out.homeNews, out.homeRows = #home.news, #home.box.rows
    if lastTile ~= nil and (lastTile.y + lastTile.h > inner or lastTile.x + lastTile.w > w) then add("home tiles outside") end
    if #home.news > 0 and home.news[#home.news].y + m.small > inner then add("home news outside") end
    -- the side menu: every item and the safety item at its foot, inside the window's height under the header
    local nav = N.layout(m, h - m.title - m.header - m.foot)
    if nav.footer.y + nav.footer.h > h - m.title - m.header - m.foot then add("side menu too tall") end
    return out
end

-- The report's shape, for the minimum size's cache: what changes what the sections need.
local function shapeKey(m, report, screenW, screenH)
    local parts = { m.small, m.medium, m.large, textW(UIFont.Small, "Mm"), screenW, screenH, W.dutySignature(report) }
    local r = type(report) == "table" and report or {}
    parts[#parts + 1] = r.admin and "a" or "-"
    for _, key in ipairs({ "standing", "missions", "jobs" }) do parts[#parts + 1] = type(r[key]) == "table" and #r[key] or 0 end
    for _, b in ipairs(type(r.bases) == "table" and r.bases or {}) do
        parts[#parts + 1] = tostring(b.id) .. ":" .. #(type(b.people) == "table" and b.people or {}) .. ":" .. tostring(b.posts) .. ":" .. #tostring(b.name)
    end
    return table.concat(parts, "|")
end

-- The smallest window (winW, h) with nothing wrong at these metrics for this report (W.fitAt), on a screen that big: at
-- most the screen less the margins (then something is wrong even there). Kept per font and report shape.
function W.minSize(m, report, filters, screenW, screenH)
    screenW, screenH = tonumber(screenW) or 1280, tonumber(screenH) or 720
    local key = shapeKey(m, report, screenW, screenH)
    local c = W.minCache
    if c ~= nil and c.key == key then return c.w, c.h end
    filters = filters or P.filterItems(report)
    local roomW, roomH = screenW - F.marginW, screenH - F.marginH
    local fromW = math.min(roomW, math.max(W.minFromW, N.width() + 200))
    local function ok(w, h) return #W.fitAt(m, w, h, report, filters).problems == 0 end
    W.sheetMemo = { report = report, small = m.small, byW = {} }
    local okS, w, h = pcall(Geo.minSize, ok, fromW, roomW, math.min(roomH, W.minFromH), roomH)
    W.sheetMemo = nil
    if not okS then w, h = fromW, math.min(roomH, W.minFromH) end
    W.minCache = { key = key, w = w, h = h }
    return w, h
end

-- The window for a screen, with the fonts in use: { m (the sizes), w (the content area's width), h, navW (the side
-- menu's), winW (the window's: the menu plus the content), filters (the People section's two selects), minW, minH,
-- todayW, todayH }. Today's size: the content area as wide as the old tab panel (F.size, 960 at most) with the menu beside
-- it, as tall as the People section asks (the tallest person's sheet in full with Apply and Undo under it, or a list row
-- for everyone in the report under the search box and the selects). It opens at that, at most W.screenShare of the
-- screen each way, never under the minimum, never over the screen less its margins.
function W.plan(screenW, screenH, report)
    screenW, screenH = tonumber(screenW) or 1280, tonumber(screenH) or 720
    local m = F.metrics()
    local count = 0
    for _, b in ipairs(type(report) == "table" and type(report.bases) == "table" and report.bases or {}) do count = count + #(b.people or {}) end
    local filters = P.filterItems(report)
    local navW = N.width()
    local roomW, roomH = screenW - F.marginW, screenH - F.marginH
    local todayW = math.floor(math.min(roomW, F.size(screenW, screenH, 0) + navW))
    local lay = P.layout(m, todayW - navW, 10000, filters, F.scheduleWorld(report))
    local listWants = lay.list.y + count * P.rowH(m) + F.pad
    local below = lay.apply ~= nil and (m.btn + F.gap) or 0
    local sheetWants = lay.sheet.y + W.tallestSheet(report, m, lay.sheet.w).contentH + below + F.pad
    local _, todayH = F.size(screenW, screenH, m.chrome + math.max(listWants, sheetWants))
    local minW, minH = W.minSize(m, report, filters, screenW, screenH)
    local winW = math.floor(math.min(roomW, math.max(minW, math.min(todayW, screenW * W.screenShare))))
    local h = math.floor(math.min(roomH, math.max(minH, math.min(todayH, screenH * W.screenShare))))
    return { m = m, w = winW - navW, h = h, navW = navW, winW = winW, filters = filters, minW = minW, minH = minH, todayW = todayW, todayH = todayH }
end

-- Would the window fit that screen? W.fitAt at the size it opens at (W.plan), with its minimum (minW, minH) and what is
-- wrong at the minimum (minProblems). For the self-test ("faction window fits") and the offline fit tests; W.build lays
-- the real window out with the same functions.
function W.fit(screenW, screenH, report)
    local plan = W.plan(screenW, screenH, report)
    local out = W.fitAt(plan.m, plan.winW, plan.h, report, plan.filters)
    out.minW, out.minH = plan.minW, plan.minH
    out.minProblems = W.fitAt(plan.m, plan.minW, plan.minH, report, plan.filters).problems
    return out
end

-- ---------------------------------------------------------------- place and size
-- Where the window opens: the player's saved place made to fit this screen and the minimum, else nil.
function W.savedPlace(plan, screenW, screenH)
    return Geo.restore(Geo.read(W.geomId, player()), plan.minW, plan.minH, screenW, screenH)
end

-- Keep where the window is for the player (not while W.noSave: the full test's sizes). True when it wrote.
function W.saveGeom(window)
    local g = Geo.geometry(window or W.window)
    if g == nil or W.noSave then return false end
    local sig = Geo.sig(g)
    if sig == W.geomSaved then return false end
    W.geomSaved = sig
    return Geo.save(W.geomId, player(), g)
end

-- Once a frame: a new size is laid out again once the drag is over (on the next tick, W.resizeTo: the window is built
-- again, and this frame is still its own); a new place or size is saved once the drag is over.
function W.watch(window)
    if window == nil or window ~= W.window then return nil end
    local g = Geo.geometry(window)
    if g == nil or Geo.dragging(window) then return nil end
    if g.w ~= W.winW or g.h ~= W.h then
        W.resizeTo = { x = g.x, y = g.y, w = g.w, h = g.h }
        return "resize"
    end
    if W.saveGeom(window) then return "saved" end
    return nil
end

-- Build the window again where it is (geom: at that place and size): the same section, the same people picked on the
-- People list and the Schedule grid, the selects and searches kept (they live in W), then filled from the last report.
function W.relayout(geom)
    local win = W.window
    if win == nil or W.report == nil then return false end
    local g = geom or Geo.geometry(win)
    if g == nil then return false end
    local active = W.section
    local keptGrid, keptList = W.selectedUid(W.grid), W.selectedUid(W.list)
    P.dropPortrait()
    W.dropWindow(win)
    W.build(g)
    if not W.showSection(active) then W.showSection("home") end
    W.fillAll(W.report, keptGrid, keptList)
    return true
end

-- Resize the window (the full test's and the offline tests' way; a player drags an edge or the corner): never under the
-- minimum; laid out again at once. Returns W.fitAt at the new size.
function W.resize(w, h)
    local win = W.window
    if win == nil then return nil end
    local g = Geo.geometry(win) or { x = 0, y = 0 }
    g.w, g.h = math.max(W.minW or 0, math.floor(w)), math.max(W.minH or 0, math.floor(h))
    J.call(win, "setWidth", g.w)
    J.call(win, "setHeight", g.h)
    W.relayout(g)
    W.saveGeom(W.window)
    return W.fitAt(W.m, g.w, g.h, W.report)
end

-- A size asked by W.watch, laid out on the next tick (OnTickEvenPaused: a drag while the game is paused too). Dropped
-- when the window was closed meanwhile (closing only hides it): building it again would show it.
function W.resizeTick()
    local r = W.resizeTo
    if r == nil then return false end
    W.resizeTo = nil
    local _, visible = J.call(W.window, "isVisible")
    if visible ~= true then return false end
    W.relayout(r)
    W.saveGeom(W.window)
    return true
end

-- A-Life 1.5's text scale changed: the window is built again where it is with the new sizes, grown to the new minimum
-- and kept on the screen (as A-Life lays its own windows out again). False when it isn't showing.
function W.onTextScale()
    local win = W.window
    if win == nil or W.report == nil then return false end
    local _, visible = J.call(win, "isVisible")
    if visible ~= true then return false end
    local g = Geo.geometry(win)
    if g == nil then return false end
    if win.jimmyEmbedded == true then return W.relayout(g) end   -- (in the journal: its box, which the journal sets; JournalTab.lua)
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local plan = W.plan(screenW, screenH, W.report)
    g.w = math.min(screenW, math.max(g.w, plan.minW))
    g.h = math.min(screenH, math.max(g.h, plan.minH))
    g.x, g.y = math.max(0, math.min(g.x, screenW - g.w)), math.max(0, math.min(g.y, screenH - g.h))
    return W.relayout(g)
end
J.Chrome15.onScale("faction", function() return (J.FactionWindow or W).onTextScale() end)

if Events ~= nil and Events.OnTickEvenPaused then Events.OnTickEvenPaused.Add(function() pcall(W.resizeTick) end) end

return W
