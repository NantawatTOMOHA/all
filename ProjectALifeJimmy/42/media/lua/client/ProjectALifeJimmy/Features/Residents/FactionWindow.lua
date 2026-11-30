-- Faction window: right-click > [A-Life Jimmy] > Faction: <name> (or My people).
-- A header with summary chips, then a side menu of sections (FactionNav.lua; docs/ui-rework.md): Home (FactionHome.lua:
-- the base and the shift, what needs attention with a link to where it's fixed, three tiles, the latest news), People
-- (FactionPeople.lua: a searchable list - name, role and post, status - with the who and base filters, and the person
-- sheet: a live portrait while their body is near, health and wounds, today's three shifts as tiles that open the cell
-- menu, detail rows that open their menus - Weapon..., Role..., Room..., Train..., and Guard post... / Job... / Shift...
-- at a base by tiredness - the rows read off the report, and one Actions menu for missions, every day, move, lock /
-- unlock, the presets and send away), Schedule (FactionSchedule.lua draws it in the design's look; S15a: one grid of the
-- base's people by shift with their role, the Posts table saying who the engine has on each post, the summary, and the gap
-- line with the people needed in a banner; S15b: a click on a
-- cell - in the grid or on a TODAY tile - opens the cell menu, edits are a draft per base until Apply (n), one command,
-- with Undo changes and a confirm on closing with a draft; S15c: the Auto-schedule switch and Deal again / Fill the gaps
-- on the top row, the Role menu from a Role cell or the sheet's Role row, Lock / Unlock, No schedule and the presets from
-- a right-click on a name or the Actions menu),
-- Bases (the Bases window that was, built by the BaseAreas feature in this section - FactionBasesSection.lua: the base
-- list, Base..., the Plan tab's toolbar, plan and parts - with the Overview tab's counts drawn here, FactionBases.lua: four
-- tiles - people, beds, guard posts, supplies - the stores by kind, ammo by calibre and the base's notes),
-- Missions (FactionMissions.lua: the parties out with Call back, six kind cards with Who goes, Every day and Send, the
-- routines and the recent results), Reputation (FactionReputation.lua: the factions you know, searchable, the counts,
-- each standing in its colour with a bar toward the next step and what last moved it, Reset standing...; admins get a bar
-- to set standing with any faction or add and take points), News (FactionNews.lua: the whole feed by kind and by day, new
-- items marked). The server builds the report
-- (FactionPage.lua, Schedule.lua); this only draws it. What the cards say, and every size, is FactionCards.lua
-- (docs/schedule.md §3.1-3.4): the window is sized from the screen and its rows from the font, and moves and resizes
-- (FactionFrame.lua: its minimum from every section's fit, each player's place kept). Its look is Project
-- A-Life's (Services/Style.lua: the palette, and the game's own buttons, selects and tick boxes tinted with it).

require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTickBox"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Services/Style"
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
local St = J.FactionStyle
local H = J.FactionHome
local P = J.FactionPeople
local S = J.FactionSchedule
local Bs = J.FactionBases
local Ms = J.FactionMissions
local Rp = J.FactionReputation
local Nw = J.FactionNews
local C15 = J.Chrome15

-- The game loads client files in alphabetical order, so FactionBasesSection.lua and FactionFrame.lua run before this file
-- and may have made the table already: keep what they put on it.
local W = J.FactionWindow or {}
J.FactionWindow = W
W.window, W.report = nil, nil
W.filter = { base = nil, who = "all", query = "" }
W.draft = {}   -- [baseId][uid] = { row, from, moving, err }: unsent schedule edits (FactionCards.lua, "editing"; S15b)

local PAD = F.pad
local C = F.colors

local fontH, textW = F.fontH, F.textW

-- The sizes in use: worked out from the fonts when the window is built (W.build), or on first need.
local function met()
    if W.m == nil then W.m = F.metrics() end
    return W.m
end

-- Drawing helpers (el = any UI element).
local function pill(el, x, y, text, color, font)
    font = font or UIFont.Small
    color = St.tone(color)
    local w, h = textW(font, text) + 12, fontH(font) + 2
    local bw = C15.badge(el, x, y, h, text, color)   -- (A-Life 1.5: its caps badge)
    if bw then return tonumber(bw) or w end
    el:drawRect(x, y, w, h, 0.28, color[1], color[2], color[3])
    el:drawRectBorder(x, y, w, h, 0.8, color[1], color[2], color[3])
    el:drawText(text, x + 6, y + 1, color[1], color[2], color[3], 1, font)
    return w
end

local function write(el, text, x, y, color, font, alpha)
    local c = color or N.colors.text
    el:drawText(tostring(text), x, y, c[1], c[2], c[3], alpha or 1, font or UIFont.Small)
end

-- A button's width for its text.
local function buttonW(text) return C15.buttonW(text, math.max(60, textW(UIFont.Small, text) + 16)) end

-- A button's title (the field, and the game's setter).
local function setTitle(btn, text)
    if btn == nil then return end
    btn.title = text
    J.call(btn, "setTitle", text)
end

local function tooltip(option, text)
    local tip = ISToolTip:new()
    tip:initialise()
    tip.description = text
    option.toolTip = tip
end

-- A person's status pill: text, colour (from the report's state code; FactionCards.lua).
function W.status(p) return F.status(p) end

local function request(command, args)
    local player = getSpecificPlayer(0)
    if player == nil then return end
    J.Menu.run(player, command, args)
end

-- My people, opened by the player (the right-click entry, the sidebar button, a link from another window): A-Life 1.5's
-- Journal on its My people tab when it has one (JournalTab.lua), else this window once the report comes.
function W.open()
    local JT = J.JournalTab
    if JT ~= nil and type(JT.open) == "function" and JT.open(W.openSection) then return end
    W.ask()
end

-- Ask for the report that shows the window (or the Journal's tab: W.host).
function W.ask()
    W.openAsked = true   -- (the player asked: the report shows the window even while a placing tool has it hidden)
    request("factionReport")
end

-- A fresh report for the window as it is (after an edit, a pulse that found someone gone, Refresh): never shows a hidden window.
function W.refresh() request("factionReport") end

-- ---------------------------------------------------------------- lists
-- The watches' names (clock watches: the watch a person stands, p.watch).
W.watchKeys = F.watchKeys

function W.weaponName(fullType)
    local name = W.names and W.names[fullType]
    return name or (tostring(fullType):gsub("^Base%.", ""))
end

-- The item of a list of rows with their own heights under a y (the list's own coordinates), and its index; nil past the end.
function W.rowAtY(list, y)
    local y0 = 0
    for i, it in ipairs(type(list.items) == "table" and list.items or {}) do
        local h = tonumber(it.height) or list.itemheight or 0
        if y >= y0 and y < y0 + h then return it.item, i end
        y0 = y0 + h
    end
    return nil
end

W.bedsText = F.bedsText
W.storesLine = F.storesLine

-- ---------------------------------------------------------------- routines (Schedule.lua; FactionMissions.lua says them)
W.routineKinds = Ms.routineNames
W.everyKeys = { "IGUI_ALJ_Routine_MenuEvery1", "IGUI_ALJ_Routine_MenuEvery2", "IGUI_ALJ_Routine_MenuEvery3" }
W.hourBlocks = { { "IGUI_ALJ_Routine_BlockNight", 0 }, { "IGUI_ALJ_Routine_BlockMorning", 6 },
    { "IGUI_ALJ_Routine_BlockAfternoon", 12 }, { "IGUI_ALJ_Routine_BlockEvening", 18 } }

W.routineKindName = Ms.routineKindName
W.routineWhat = Ms.routineWhat

-- The routine's pill: text, colour.
function W.routinePill(m) return Ms.routinePill(m, W.report, J.worldHours()) end

W.bedsLine = F.bedsLine

-- ---------------------------------------------------------------- the Schedule section (FactionCards.lua F.scheduleRows; FactionSchedule.lua; docs/schedule.md §3.2, S15a)
-- One list holds the people (name, the three shifts' cells, the Role column), the Posts table's heading row, one row per
-- guard post saying who the engine has on it each shift (Roster.coverage) and the summary row (asleep / free per shift);
-- the panel draws "Base" before the combo, the banner (the gap line with the shift on and the clock at its right, the
-- other sentences under it), the column header - over the list's width less the scrollbar, which the rows leave free
-- too, so the columns line up whether or not the list scrolls - and the hint at the foot. FactionSchedule.lua lays it out
-- and draws it in the design's look. A click selects a person's row and remembers the column (W.gridHit), a
-- double-click opens them on People; the sheet's TODAY row opens this section on them (W.openSchedule). The mode is per
-- base (revision 4): the Shifts by button after the base combo switches this base (W.onModeSwitch, one command); at a
-- base by tiredness there is no Role column, one Duty cell per person where the shifts go and a Now column, no Posts
-- rows, and the banner holds the Watch line and how tiredness shifts work.
W.scheduleBase = nil   -- the base the tab shows (its id); nil: the report's first

function W.scheduleBaseRow()
    local r = W.report
    if r == nil or type(r.bases) ~= "table" then return nil end
    for _, b in ipairs(r.bases) do if b.id == W.scheduleBase then return b end end
    return r.bases[1]
end

-- One row of the grid (the list's own coordinates): FactionSchedule.lua draws it in the design's look.
local function drawGridRow(el, top, row, width, selected, last, full)
    return S.drawRow(el, top, row, width, { lay = W.gridLayout, now = W.gridNow, selected = selected, last = last, full = full, m = met() })
end

-- The header text of a column ("06-14 Day · now" for the shift on).
function W.gridHead(id) return S.head(id, W.gridNow) end

-- The section's top row laid out for a content area that wide (FactionSchedule.lua S.topRow): "Base" and the select,
-- Shifts by after it, the Auto-schedule switch and Deal again / Fill the gaps at the right.
function W.scheduleTopRow(w, report) return S.topRow(met(), w, report) end

-- The panel around the list: "Base", the banner, the column header, the hint at the foot (S.draw).
local function drawSchedule(panel) return S.draw(panel, W) end

-- The grid's rows: the design's (S.drawRow), the Posts table's heading row taller (the gap between the tables).
local function newGrid(parent, lay)
    local list = ISScrollingListBox:new(lay.list.x, lay.list.y, lay.list.w, lay.list.h)
    list:initialise()
    list:instantiate()
    list.itemheight = lay.rowH
    list.font = UIFont.Small
    St.list(list)
    list.doDrawItem = function(self, top, item)
        local height = tonumber(item.height) or self.itemheight
        if (top + self:getYScroll() + height < 0) or (top + self:getYScroll() >= self.height) then return top + height end
        local full = self:getWidth()
        local width = full - (self.vscroll and self.vscroll:getWidth() or 0)
        if type(item.item) == "table" then
            pcall(drawGridRow, self, top, item.item, width, self.selected == item.index, item.index == #self.items, full)
        else
            write(self, item.text, F.pad, top + (height - fontH(UIFont.Small)) / 2, N.colors.muted)
        end
        return top + height
    end
    parent:addChild(list)
    return list
end

-- Fill the grid for the base the tab shows, keeping the selection by uid (keepUid, else the row selected now).
function W.fillSchedule(keepUid)
    if W.grid == nil or W.report == nil or W.gridLayout == nil then return end
    local b = W.scheduleBaseRow()
    W.scheduleBase = b and b.id or nil
    if keepUid == nil then
        local row = W.grid.items and W.grid.items[W.grid.selected] or nil
        keepUid = row and type(row.item) == "table" and row.item.uid or nil
    end
    local withRole = b ~= nil and b.mode == "schedule"
    W.gridLines = b ~= nil and F.scheduleLines(b, W.report) or nil
    W.placeGrid(withRole, b ~= nil and not withRole, (W.gridLines ~= nil and W.gridLines.second ~= nil) and 2 or 1)
    W.gridNow = withRole and F.shiftNow(b, J.timeOfDay()) or nil
    W.grid:clear()
    local rows = b ~= nil and F.scheduleRows(b, W.report, W.draft[b.id]) or {}   -- (the draft laid back over the rows, §3.2)
    for _, row in ipairs(rows) do
        local it = W.grid:addItem(row.k, row)
        if type(it) == "table" and row.k == "divider" then it.height = S.rowHeight(W.gridLayout, row) end
    end
    if #rows == 0 then W.grid:addItem(J.t("IGUI_ALJ_Faction_Empty_People"), nil) end
    W.grid.selected = 0
    for i, it in ipairs(W.grid.items) do
        if type(it.item) == "table" and it.item.k == "person" and it.item.uid == keepUid then W.grid.selected = i end
    end
    W.updateDraftButtons()
    W.updateAutoButtons()
    W.updateModeButton()
end

-- The section laid out again for the base shown (S.layout): its columns (the Role column on the schedule; Duty and Now at
-- a base by tiredness) and the banner's lines (one, or two with the other sentences), the list moved to stay under it.
function W.placeGrid(withRole, duty, lines)
    local a = W.area
    if a == nil or W.grid == nil then return end
    local lay = S.layout(met(), a.w, a.h, { withRole = withRole, duty = duty, lines = lines })
    W.gridLayout = lay
    W.grid.itemheight = lay.rowH
    J.call(W.grid, "setY", lay.list.y)
    J.call(W.grid, "setHeight", lay.list.h)
    if type(W.grid.vscroll) == "table" then J.call(W.grid.vscroll, "setHeight", lay.list.h) end
end

-- The Shifts by button for the base the tab shows (revision 4): "Shifts by: The schedule" / "Shifts by: Tiredness"; hidden
-- with the master switch off (the mode decides nothing then) or no base.
function W.updateModeButton()
    if W.modeBtn == nil then return end
    local title = F.modeTitle(W.scheduleBaseRow(), W.scheduleTop ~= nil and W.scheduleTop.modeShort)
    if title ~= nil then setTitle(W.modeBtn, title) end
    W.modeBtn:setVisible(title ~= nil)
end

-- Shifts by was clicked: the other mode for this base, one command (the server converts the base at once, docs/schedule.md §4.2).
function W.onModeSwitch()
    local b = W.scheduleBaseRow()
    if b == nil or F.modeTitle(b) == nil then return false end
    request("factionAction", { op = "shiftMode", baseId = b.id, mode = b.mode == "schedule" and 1 or 2 })
    return true
end

-- The switch and Deal again / Fill the gaps for the base the tab shows (S15c): the Auto-schedule tick box ticked while
-- it is on (its tooltip "Auto-schedule: On / Off"), and "Deal again" while it is on, "Fill the gaps" while it is off;
-- hidden in a tiredness world.
function W.updateAutoButtons()
    if W.autoTick == nil then return end
    local b = W.scheduleBaseRow()
    local on = b ~= nil and b.mode == "schedule"
    local auto = on and F.autoOn(b)
    W.autoTick.selected[1] = auto == true
    W.autoTick.tooltip = J.t(auto and "IGUI_ALJ_Roster_HeadAutoOn" or "IGUI_ALJ_Roster_HeadAutoOff")
    setTitle(W.dealBtn, J.t(auto and "IGUI_ALJ_Roster_BtnDeal" or "IGUI_ALJ_Roster_BtnFill"))
    W.autoTick:setVisible(on)
    if W.dealBtn ~= nil then W.dealBtn:setVisible(on) end
end

-- The tick box was clicked (the game has ticked or unticked it): the switch's command; nothing sent, it shows the base's
-- state again. The next report confirms it either way.
function W.onAutoTick()
    local sent = W.onAutoSwitch()
    if not sent then W.updateAutoButtons() end
    return sent
end

-- The switch was clicked: the other way, one command (§3.2: on, one frozen run; off, nothing changes).
function W.onAutoSwitch()
    local b = W.scheduleBaseRow()
    if b == nil or b.mode ~= "schedule" then return false end
    request("factionAction", { op = "autoRoster", baseId = b.id, on = not F.autoOn(b) })
    return true
end

-- Deal again (the switch on) or Fill the gaps (off): one command, the server tells them apart (§3.2).
function W.onDeal()
    local b = W.scheduleBaseRow()
    if b == nil or b.mode ~= "schedule" then return false end
    request("factionAction", { op = "deal", baseId = b.id })
    return true
end

-- The base combo was picked.
function W.onScheduleBase()
    if W.scheduleCombo == nil then return end
    W.scheduleBase = W.scheduleCombo:getOptionData(W.scheduleCombo.selected)
    W.fillSchedule()
    if W.grid then W.grid.smoothScrollTargetY, W.grid.smoothScrollY = nil, nil W.grid:setYScroll(0) end
end

-- A click in the grid: a person's row is selected and the column remembered; on a shift's cell the cell menu opens for
-- that shift, on the Role cell the Role menu (schedule mode, S15c); the divider, a post row and the summary are not
-- selectable.
function W.onGridClick(list, x, y)
    local item, i = W.rowAtY(list, y)
    if type(item) == "table" and item.k == "person" then
        list.selected = i
        W.gridHit = { uid = item.uid, col = F.columnAt(W.gridLayout and W.gridLayout.cols or {}, x) }
        if F.shiftKeys[W.gridHit.col] ~= nil and item.cells[W.gridHit.col] ~= nil and item.cells[W.gridHit.col].kind ~= "none" then
            W.cellMenu(item.uid, W.gridHit.col)
        elseif W.gridHit.col == "role" then
            W.roleMenu(item.uid)
        end
    else
        list.selected = 0
        W.gridHit = nil
    end
end

-- The right button on a cell: Free there; on a name: Lock / Unlock, No schedule, the presets (§3.2, S15c).
function W.onGridRightClick(list, x, y)
    local item = W.rowAtY(list, y)
    local col = F.columnAt(W.gridLayout and W.gridLayout.cols or {}, x)
    if type(item) ~= "table" or item.k ~= "person" then return end
    if F.shiftKeys[col] ~= nil and item.cells[col] ~= nil and item.cells[col].kind ~= "none" then
        W.editCell(item.uid, col, { k = "free" })
    elseif col == "person" then
        W.nameMenu(item.uid)
    end
end

-- A double-click on a person's row opens them on the People tab.
function W.onGridDouble(_, item)
    if type(item) == "table" and item.k == "person" then W.openPerson(item.uid) end
end

-- The hover: the Role column's "!" says why, a drafted row's name says what is unsent (mid-move, changed meanwhile,
-- refused), else - on the schedule, which has no Now column - what they are doing now and, on a mission, where they are
-- and when they are due back (S17b); a refused cell its reason; at a base by tiredness the Now column the mission's
-- (the list's own tooltip, set on the row under the mouse for that column).
function W.gridHover(list)
    local row = list.items and list.items[list.mouseoverselected or -1] or nil
    for _, it in ipairs(list.items or {}) do it.tooltip = nil end
    if row == nil or type(row.item) ~= "table" or row.item.k ~= "person" then return end
    local _, mx = J.call(list, "getMouseX")
    local col = F.columnAt(W.gridLayout and W.gridLayout.cols or {}, tonumber(mx) or -1)
    if col == "role" and row.item.role ~= nil and row.item.role.bang then row.tooltip = row.item.role.why
    elseif col == "person" then   -- (on the schedule there is no Now column: the name says what they are doing now)
        if S.col(W.gridLayout.cols, "now") ~= nil then row.tooltip = row.item.draft ~= nil and row.item.draft.why or nil
        else row.tooltip = S.nameTip(row.item) end
    elseif F.shiftKeys[col] ~= nil and row.item.cells[col] ~= nil and row.item.cells[col].why ~= nil then row.tooltip = row.item.cells[col].why
    elseif col == "now" and row.item.now ~= nil and row.item.now.why ~= nil then row.tooltip = row.item.now.why end
end

-- The search box emptied, with the query it filters by (a jump to someone it hides).
function W.clearSearch()
    W.filter.query = ""
    J.call(W.search, "setText", "")
end

-- Show someone on the People section (from the grid's double-click): the filters and the search that hide them are cleared.
function W.openPerson(uid)
    if W.sections == nil or W.list == nil then return end
    if W.rowOf(uid) == nil then
        W.filter.base, W.filter.who = nil, "all"
        W.clearSearch()
        if W.baseFilter then W.baseFilter.selected = 1 end
        if W.whoFilter then W.whoFilter.selected = 1 end
        W.fillPeople(uid, 1)
    end
    W.list.selected = W.rowOf(uid) or W.list.selected
    W.updateButtons()
    W.showPerson()
    W.showSection("people")
end

-- Show someone's row on the Schedule section (from the person panel's TODAY row).
function W.openSchedule(uid)
    if W.sections == nil or W.grid == nil or W.report == nil then return end
    for i, b in ipairs(W.report.bases or {}) do
        for _, p in ipairs(type(b.people) == "table" and b.people or {}) do
            if p.uid == uid then
                W.scheduleBase = b.id
                if W.scheduleCombo then W.scheduleCombo.selected = i end
            end
        end
    end
    W.fillSchedule(uid)
    if W.grid.selected > 0 then J.call(W.grid, "ensureVisible", W.grid.selected) end
    W.showSection("schedule")
end

-- A base on the Schedule section (Home's "Fix on Schedule").
function W.openScheduleBase(baseId)
    if W.sections == nil or W.report == nil then return end
    for i, b in ipairs(W.report.bases or {}) do
        if b.id == baseId then
            W.scheduleBase = b.id
            if W.scheduleCombo then W.scheduleCombo.selected = i end
        end
    end
    if W.grid ~= nil then W.fillSchedule() end
    W.showSection("schedule")
end

-- The People list under a "who" filter (F.filters; Home's "Show them" opens it on "attention"), every base, no search.
function W.openPeopleFilter(who)
    if W.sections == nil or W.list == nil then return end
    W.filter.base, W.filter.who = nil, who
    W.clearSearch()
    if W.baseFilter then W.baseFilter.selected = 1 end
    if W.whoFilter then
        for i, id in ipairs(F.filters) do if id == who then W.whoFilter.selected = i end end
    end
    W.fillPeople(nil, 1)
    W.updateButtons()
    W.showPerson()
    W.showSection("people")
end

-- ---------------------------------------------------------------- editing: the cell menu, drafts, Apply (docs/schedule.md §2.5, §3.2, §3.3; S15b)
-- A click on a cell - a shift column of the grid, or a TODAY cell on the person panel - opens the cell menu for that
-- shift (FactionCards.lua F.menuRows: Sleep / Guard > the posts / Work > the jobs / Train / Free / the trips, S17a: Scavenge
-- and Patrol > every day / 2nd / 3rd, Patrol an area > the base's areas or one drawn). A pick edits a draft, W.draft[baseId][uid] = { row, from, moving, err }, kept outside the list items and laid back
-- over the grid and the panel after every W.show and pulse (both refill from the report). The draft survives switching
-- tabs and bases; the header counts the unsent rows, the base combo marks a base that has some. Apply (n) sends the shown
-- base's rows as one command ({ op = "roster" }); the reply (report.rosterReply) drops the rows written, keeps those found
-- mid-move for a second Apply, and marks the cells a refused Apply named. Undo changes drops the base's draft; closing the
-- window with a draft asks first. A role, a lock and the switch (S15c) are not drafted.
function W.personOf(uid)
    for _, b in ipairs(W.report and type(W.report.bases) == "table" and W.report.bases or {}) do
        for _, p in ipairs(type(b.people) == "table" and b.people or {}) do
            if p.uid == uid then return p, b end
        end
    end
    return nil
end

-- Unsent rows over every base.
function W.draftTotal()
    local n = 0
    for _, drafts in pairs(W.draft) do for _ in pairs(drafts) do n = n + 1 end end
    return n
end

-- A menu at the mouse from rows of data (FactionCards.lua: { label, pick, why, tip, sub }): a row with a pick calls
-- run(pick) when clicked; one with neither a pick nor a submenu is greyed, with its reason or tip as the tooltip.
local function buildMenu(rows, run)
    local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
    local function build(into, list)
        for _, r in ipairs(list) do
            local fn
            if r.pick ~= nil then fn = function() run(r.pick) end end
            local option = into:addOption(r.label, nil, fn)
            if fn == nil and r.sub == nil then option.notAvailable = true end
            if r.why ~= nil and r.why ~= "" then tooltip(option, r.why) elseif r.tip ~= nil then tooltip(option, r.tip) end
            if r.sub ~= nil then
                local sub = ISContextMenu:getNew(into)
                into:addSubMenu(option, sub)
                build(sub, r.sub)
            end
        end
    end
    build(menu, rows)
    W.raiseLater(menu)
    return menu
end

-- The game moves raised windows to the top once a frame, as one batch that keeps their order. A click in this window
-- raises it (its onFocus), so a menu opened by the same click lands in the same batch and stays under the window
-- whenever the window was above it before. The menu and its submenus are raised again on their own a couple of frames
-- later, once the click's batch is done.
W.raiseFrames = 2
function W.raiseLater(menu)
    W.menuRaise = { menu = menu, frames = W.raiseFrames }
end

function W.raiseTick()
    local r = W.menuRaise
    if r == nil then return false end
    r.frames = r.frames - 1
    if r.frames > 0 then return false end
    W.menuRaise = nil
    local _, visible = J.call(r.menu, "getIsVisible")
    if visible ~= true then return false end
    J.call(r.menu, "bringToTop")
    for _, sub in ipairs(type(r.menu.instanceMap) == "table" and r.menu.instanceMap or {}) do J.call(sub, "bringToTop") end
    return true
end

-- The cell menu at the mouse for that person's shift; nil when nothing can be edited (no report, a tiredness world).
function W.cellMenu(uid, shift)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" or not F.shiftKeys[shift] then return nil end
    local d = W.draft[base.id] and W.draft[base.id][uid] or nil
    local rows = F.menuRows(p, base, W.report, shift, d and d.row or nil, W.draft[base.id])
    return buildMenu(rows, function(pick)
        if pick.draw then return W.drawTripArea(uid, shift, pick.cell, pick.two) end
        W.editCell(uid, shift, pick.cell, pick.two)
    end)
end

-- "Draw an area..." of an area-patrol trip (S17a): the base select tool, as the routines' area patrol uses it; the rectangle
-- becomes the cell's area and the pick goes into the draft like any other (the server checks the area on Apply).
function W.drawTripArea(uid, shift, cell, two)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or J.BaseSelectTool == nil then return false end
    J.BaseSelectTool.open(player, "patrol", nil, function(_, rect)
        if type(rect) ~= "table" then return end
        local c = F.copyCell(cell)
        c.area = { x1 = rect.x1, y1 = rect.y1, x2 = rect.x2, y2 = rect.y2 }
        W.editCell(uid, shift, c, two)
    end)
    return true
end

-- Put `cell` in that person's shift (and the next too when `two`) in their draft, starting from the draft's row or the
-- server's (F.draftCells keeps one Sleep). A draft that comes back to the server's own row is dropped. Returns the draft's
-- row, or nil, why.
function W.editCell(uid, shift, cell, two)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return nil, "no_person" end
    local d = W.draft[base.id] and W.draft[base.id][uid] or nil
    local row, why = F.draftCells(d and d.row or F.rowCells(p.roster), shift, cell, two)
    if row == nil then return nil, why end
    return W.setDraftRow(uid, row)
end

-- Their draft becomes `row` (a whole row: a cell edit's result, or a preset). A draft that comes back to the server's own
-- row is dropped. Returns the row, or nil, why.
function W.setDraftRow(uid, row)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return nil, "no_person" end
    local drafts = W.draft[base.id] or {}
    W.draft[base.id] = drafts
    local d = drafts[uid]
    if type(p.roster) == "table" and J.RosterRules.sameRow(row, p.roster) and not (d and d.moving) then
        drafts[uid] = nil
    else
        if d == nil then
            d = { from = type(p.roster) == "table" and F.rowCells(p.roster) or false }
            drafts[uid] = d
        end
        d.row, d.err = row, nil
    end
    W.draftChanged(uid)
    return row
end

-- ---------------------------------------------------------------- the auto-schedule: roles, locks, the presets (docs/schedule.md §2A.7, §3.2, §3.3; S15c)
-- A role, a lock and the switch are one command each with their own reply, never drafted (§3.2): the server deals around
-- them at once and answers with a full report, over which the drafts are laid back (a drafted row the deal changed shows
-- the clash mark, as one another player edited). The Role menu opens from the grid's Role cell and the panel's Role...
-- link; the name menu from a right-click on a name in the grid. A preset writes a locked row into the draft.
function W.roleMenu(uid)
    local p, base = W.personOf(uid)
    local rows = p ~= nil and base ~= nil and F.roleMenuRows(p, base, W.report) or nil
    if rows == nil then return nil end
    return buildMenu(rows, function(pick)
        if pick.lock ~= nil then W.setLock(uid, pick.lock == true) else W.setRole(uid, pick.role, pick.job, pick.unlock) end
    end)
end

function W.nameMenu(uid)
    local p, base = W.personOf(uid)
    local rows = p ~= nil and base ~= nil and F.nameMenuRows(p, base, W.report) or nil
    if rows == nil then return nil end
    return buildMenu(rows, function(pick)
        if pick.lock ~= nil then W.setLock(uid, pick.lock == true)
        elseif pick.clear then W.clearRow(uid)
        elseif pick.preset ~= nil then W.preset(uid, pick.preset, pick.job) end
    end)
end

-- { op = "role", uid, role, job, unlock }: role "all" (or nil) is the All-rounder; unlock hands a locked row back to the
-- assigner in the same command.
function W.setRole(uid, role, job, unlock)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return false end
    request("factionAction", { op = "role", uid = uid, role = (role ~= nil and role ~= "all") and role or nil, job = role == "worker" and job or nil,
        unlock = unlock == true or nil })
    return true
end

-- { op = "lock", uid, on }
function W.setLock(uid, on)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return false end
    request("factionAction", { op = "lock", uid = uid, on = on == true })
    return true
end

-- No schedule (the switch off): the row cleared at once, as one Apply of that row alone; their draft goes with it.
function W.clearRow(uid)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return false end
    if W.draft[base.id] ~= nil then W.draft[base.id][uid] = nil end
    W.applied = { baseId = base.id, uids = { uid } }
    request("factionAction", { op = "roster", baseId = base.id, rows = { [uid] = false } })
    W.draftChanged()
    return true
end

-- A preset into their draft (F.presetRow, from the draft's row or the server's for the post they keep).
function W.preset(uid, preset, job)
    local p, base = W.personOf(uid)
    if p == nil or base == nil or base.mode ~= "schedule" then return nil, "no_person" end
    local d = W.draft[base.id] and W.draft[base.id][uid] or nil
    local row = F.presetRow(preset, job, d and d.row or p.roster)
    if row == nil then return nil, "unknown_preset" end
    return W.setDraftRow(uid, row)
end

-- After a draft changed: the grid and the panel again (the draft laid over them), the combo's marks, the buttons.
function W.draftChanged(uid)
    for baseId, drafts in pairs(W.draft) do
        if J.isEmpty(drafts) then W.draft[baseId] = nil end
    end
    W.fillSchedule(uid or nil)
    W.markBases()
    W.updateDraftButtons()
    W.showPerson(true)
end

-- The base combo marks a base with a draft ("Camp *").
function W.baseLabel(b)
    if W.draft[b.id] ~= nil and not J.isEmpty(W.draft[b.id]) then return J.t("IGUI_ALJ_Roster_CellBaseMark", tostring(b.name)) end
    return tostring(b.name)
end

function W.markBases()
    if W.scheduleCombo == nil or W.report == nil then return end
    for _, o in ipairs(type(W.scheduleCombo.options) == "table" and W.scheduleCombo.options or {}) do
        for _, b in ipairs(W.report.bases or {}) do if b.id == o.data then o.text = W.baseLabel(b) end end
    end
end

-- The base the People tab's Apply acts on: the selected person's, else the base filter's, else the one base with a draft.
function W.peopleDraftBase()
    local row = W.list and W.list.items and W.list.items[W.list.selected]
    local p = row and type(row.item) == "table" and row.item or nil
    if p ~= nil and p.baseId ~= nil then return p.baseId end
    if W.filter.base ~= nil then return W.filter.base end
    local only, n = nil, 0
    for baseId in pairs(W.draft) do only, n = baseId, n + 1 end
    return n == 1 and only or nil
end

-- Apply (n) and Undo changes, on both tabs: the count of the base each acts on, enabled while it has a draft; hidden in a
-- tiredness world.
function W.updateDraftButtons()
    local function set(apply, undo, baseId)
        if apply == nil then return end
        local b = baseId ~= nil and W.baseById and W.baseById[baseId] or nil
        local n = F.draftCount(W.draft[baseId], b)
        local on = b ~= nil and b.mode == "schedule"
        setTitle(apply, J.t("IGUI_ALJ_Roster_BtnApply", n))
        apply:setVisible(on)
        apply:setEnable(n > 0)
        if undo ~= nil then undo:setVisible(on) undo:setEnable(n > 0) end
    end
    set(W.applyBtn, W.undoBtn, W.scheduleBase)
    set(W.applyBtnP, W.undoBtnP, W.peopleDraftBase())
end

-- A yes / no question (ISModalDialog); the tests replace it.
function W.confirm(text, onYes)
    if type(ISModalDialog) ~= "table" then onYes() return end
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local dialog = ISModalDialog:new(sw / 2 - 190, sh / 2 - 60, 380, 130, text, true, nil,
        function(_, button) if button.internal == "YES" then onYes() end end)
    dialog:initialise()
    dialog:addToUIManager()
end

-- Apply: the base's draft as one command. When the server's row of a drafted person changed since the edit (another
-- player, or the base's deal), it asks first.
function W.onApply(baseId)
    local b = baseId ~= nil and W.baseById and W.baseById[baseId] or nil
    local n, clashes = F.draftCount(W.draft[baseId], b)
    if b == nil or n == 0 then return false end
    local function send()
        local rows = F.draftPayload(W.draft[baseId])
        local uids = {}
        for uid in pairs(rows) do uids[#uids + 1] = uid end
        W.applied = { baseId = baseId, uids = uids }
        request("factionAction", { op = "roster", baseId = baseId, rows = rows })
    end
    if clashes > 0 then
        W.confirm(clashes == 1 and J.t("IGUI_ALJ_Roster_HintClashApply1") or J.t("IGUI_ALJ_Roster_HintClashApply", clashes), send)
    else send() end
    return true
end

function W.onUndo(baseId)
    if baseId == nil or W.draft[baseId] == nil then return false end
    W.draft[baseId] = nil
    W.draftChanged()
    return true
end

-- The reply to an Apply (report.rosterReply = { baseId, ok, why, errors = { [uid] = "moving" | { slot, k, a } }, n }):
-- written rows leave the draft; a row found mid-move stays, marked, for a second Apply that sends only what is left; a
-- refused Apply (nothing written) marks the cells it named and keeps the whole draft; any other refusal keeps it as it was.
function W.onRosterReply(reply)
    if type(reply) ~= "table" or reply.baseId == nil then return end
    local drafts = W.draft[reply.baseId]
    local sent = W.applied ~= nil and W.applied.baseId == reply.baseId and W.applied.uids or nil
    W.applied = nil
    if drafts == nil then return end
    local errors = type(reply.errors) == "table" and reply.errors or {}
    if reply.ok == true then
        for _, uid in ipairs(sent or {}) do
            local d = drafts[uid]
            if d ~= nil then
                if errors[uid] == "moving" then d.moving = true else drafts[uid] = nil end
            end
        end
    elseif reply.why == "roster_invalid" then
        for uid, err in pairs(errors) do
            if drafts[uid] ~= nil and type(err) == "table" then drafts[uid].err = { slot = err.slot, k = err.k, a = err.a } end
        end
    end
    if J.isEmpty(drafts) then W.draft[reply.baseId] = nil end
end

-- A draft whose row the server now holds (an Apply whose reply was missed, or the same edit made from another window) is
-- done with: dropped on each report, unless it is waiting to be sent again. So is a draft for someone no longer of that
-- base (dead, sent away, moved before Apply) and a base's drafts once the base is gone: the row is drawn nowhere, and
-- Manage.setRoster would refuse the whole Apply over it ("not_resident"). And a base's drafts once the base goes by
-- tiredness: its rows are parked, the grid draws no draft there and Apply / Undo are hidden, so an unsent count the
-- player could neither see nor undo would be left behind (a flip back brings the server's rows, not the draft).
function W.settleDrafts()
    for baseId, drafts in pairs(W.draft) do
        local b = W.baseById ~= nil and W.baseById[baseId] or nil
        if b == nil or b.mode ~= "schedule" then
            W.draft[baseId] = nil
        else
            for uid, d in pairs(drafts) do
                local p, b = W.personOf(uid)
                if p == nil or (b ~= nil and b.id ~= baseId) then drafts[uid] = nil
                elseif d.moving ~= true and type(p.roster) == "table" and J.RosterRules.sameRow(d.row, p.roster) then drafts[uid] = nil end
            end
            if J.isEmpty(drafts) then W.draft[baseId] = nil end
        end
    end
end

-- Closing the window with unsent rows asks first; yes drops them.
function W.confirmClose(window)
    local function close()
        W.draft = {}
        W.resizeTo = nil   -- (a size from a drag just before isn't laid out: that would show the window again)
        P.releasePortrait()
        pcall(W.saveGeom, window)   -- (where it was, even when a drag flag got stuck)
        local base = ISCollapsableWindow.close
        if type(base) == "function" then base(window) else J.call(window, "setVisible", false) end
    end
    local n = W.draftTotal()
    if n == 0 then close() return false end
    W.confirm(n == 1 and J.t("IGUI_ALJ_Roster_HintClose1") or J.t("IGUI_ALJ_Roster_HintClose", n), close)
    return true
end

-- ---------------------------------------------------------------- window
local function header(window)
    local r = W.report
    if r == nil then return end
    local m = met()
    local top = window:titleBarHeight()
    local NC = N.colors
    local title = r.scope.kind == "faction" and tostring(r.scope.name) or J.t("IGUI_ALJ_Faction_YourPeople")
    local x
    if C15.on() then   -- A-Life 1.5: the name as its caps tag, a divider under the strip (no fill: the plate shows)
        local hh = C15.headingH()
        local hw = C15.heading(window, PAD, top + math.floor((m.header - hh) / 2), title)
        C15.divider(window, PAD, top + m.header - 1, window:getWidth() - 2 * PAD)
        x = PAD + (tonumber(hw) or textW(UIFont.Large, title)) + 12
    else
        window:drawRect(0, top, window:getWidth(), m.header, St.alpha.panel, NC.panel[1], NC.panel[2], NC.panel[3])
        window:drawRect(0, top + m.header - 1, window:getWidth(), 1, 1, NC.panelEdge[1], NC.panelEdge[2], NC.panelEdge[3])
        write(window, title, PAD, top + math.floor((m.header - m.large) / 2), NC.name, UIFont.Large)
        x = PAD + textW(UIFont.Large, title) + 16
    end
    local y = top + math.floor((m.header - m.small - 2) / 2)
    x = x + pill(window, x, y, #r.bases == 1 and J.t("IGUI_ALJ_Faction_Pill_Base", #r.bases) or J.t("IGUI_ALJ_Faction_Pill_Bases", #r.bases), C.grey) + 6
    x = x + pill(window, x, y, J.t("IGUI_ALJ_Faction_Pill_Here", (r.people or 0) - (r.away or 0)), C.green) + 6
    if (r.away or 0) > 0 then x = x + pill(window, x, y, J.t("IGUI_ALJ_Faction_Pill_Away", r.away), C.blue) + 6 end
    local toCheck = #H.model(r, J.worldHours(), J.timeOfDay()).items   -- (Home's "Needs attention", the same count)
    if toCheck > 0 then x = x + pill(window, x, y, J.t("IGUI_ALJ_Faction_Pill_ToCheck", toCheck), C.orange) + 6 end
    local unsent = W.draftTotal()   -- (schedule edits not yet applied, S15b)
    if unsent > 0 then pill(window, x, y, unsent == 1 and J.t("IGUI_ALJ_Roster_HeadUnsent1") or J.t("IGUI_ALJ_Roster_HeadUnsent", unsent), C.orange) end
end


-- The last action's answer, in the strip left of Refresh: good when it worked, warn when it was refused;
-- cut to fit.
function W.clip(text, font, maxW)
    text = tostring(text or "")
    if textW(font, text) <= maxW then return text end
    local n = #text
    while n > 0 and textW(font, string.sub(text, 1, n) .. "...") > maxW do n = n - 1 end
    return string.sub(text, 1, n) .. "..."
end

function W.drawNote(window, w, h)
    local r = W.report
    if r == nil or r.note == nil or r.note == "" then return end
    local left = W.navW or 0   -- (under the content area, right of the side menu; w: the content's width)
    local maxW = w - (W.refreshW or 110) - PAD * 3
    local cut = W.noteCut
    if cut == nil or cut.note ~= r.note or cut.maxW ~= maxW then   -- measured once, not every frame
        cut = { note = r.note, maxW = maxW, text = W.clip(J.shown(r.note) or "", UIFont.Small, maxW) }   -- (the server sends keys)
        W.noteCut = cut
    end
    write(window, cut.text, left + PAD, h - met().btn - met().foot + 4, r.noteBad and N.colors.warn or N.colors.good)
end

-- Exposed for the offline tests (they draw every row on a fake canvas).
W.draw = { person = function(el, top, p, width)
        return P.drawRow(el, top, p, width, false, met(), W.baseById and W.baseById[p.baseId] or nil, W.report)
    end, sheet = function(el) return P.draw(el, W) end, base = function(el, top, b, width)
        return Bs.drawAll(el, top, Bs.layout(met(), width + 2 * PAD + F.scrollW, 100000, Bs.model(b, W.report)), width, met())
    end, bases = function(el) return Bs.draw(el, W) end, basesRow = function(el, top, row, width)
        return Bs.drawRow(el, top, row, width, { lay = W.basesLayout, m = met() })
    end, standing = function(el, top, row, width)   -- (a row of the Reputation table)
        return Rp.drawRow(el, top, type(row) == "table" and row or { empty = true, text = "" }, width,
            { lay = W.repLayout or Rp.layout(met(), width + 2 * PAD + F.scrollW, 100000, nil), m = met() })
    end, reputation = function(el) return Rp.draw(el, W) end, newsRow = function(el, top, row, width)   -- (a row of the News feed)
        return Nw.drawRow(el, top, row, width, { lay = W.newsLayout or Nw.layout(met(), width + 2 * PAD + F.scrollW, 100000, nil), m = met() })
    end, news = function(el) return Nw.draw(el, W) end, mission = function(el, top, card, width)   -- (a party out: its card)
        return Ms.drawCard(el, top, card, width, { lay = W.missionsLayout or Ms.layout(met(), width + 2 * PAD, 100000, nil), m = met() })
    end, missionsRow = function(el, top, row, width)   -- (a row of the lower list: every day, recent)
        return Ms.drawRow(el, top, row, width, { lay = W.missionsLayout or Ms.layout(met(), width + 2 * PAD, 100000, nil), m = met() })
    end, missions = function(el) return Ms.draw(el, W) end,
    home = function(el) return H.draw(el, W) end, header = function(window) return header(window) end, grid = drawGridRow, schedule = drawSchedule }

W.missionPicks = P.missionKinds

-- Which duty controls the People section needs for this report: "s" some base on the schedule (Apply / Undo for the
-- TODAY tiles' draft), "t" some by tiredness. The window is built again when a report changes it.
function W.dutySignature(report)
    return (F.scheduleWorld(report) and "s" or "") .. ((F.tirednessBase(report) or not F.scheduleWorld(report)) and "t" or "")
end

-- Move a control to a box of the layout (the sections' fill functions; FactionBasesSection.lua too).
local function place(el, box)
    if el == nil or box == nil then return end
    J.call(el, "setX", box.x)
    J.call(el, "setY", box.y)
    J.call(el, "setWidth", box.w)
    J.call(el, "setHeight", math.max(1, box.h))
    if type(el.vscroll) == "table" then J.call(el.vscroll, "setHeight", math.max(1, box.h)) end
end
W.place = place

-- ---------------------------------------------------------------- the Missions section (FactionMissions.lua)
-- OUT NOW: a list of the parties out, a card each (a click on Call back calls them back, elsewhere opens the first of
-- them on People); SEND A MISSION: the kind cards drawn on the panel (a click picks one), Who goes (a menu of the people
-- free, up to four from one base), Every day (a tick box: Send opens the routine menu instead) and Send (primary); under
-- them one list that scrolls: EVERY DAY (the routines; a click runs, pauses, resumes or stops one) and RECENT.
W.missionKind = "scavenge"   -- the kind card picked
W.missionEvery = false       -- Every day ticked
W.missionParty = nil         -- who goes: { baseId, uids } (Ms.party keeps it across reports)

-- A list for the section: no border, no background, rows of their own heights.
local function missionsList(panel, box, draw)
    local list = ISScrollingListBox:new(box.x, box.y, box.w, math.max(1, box.h))
    list:initialise()
    list:instantiate()
    list.itemheight = 24
    list.font = UIFont.Small
    St.list(list)
    list.doDrawItem = function(self, y, item)
        local height = tonumber(item.height) or self.itemheight
        if (y + self:getYScroll() + height < 0) or (y + self:getYScroll() >= self.height) then return y + height end
        local width = self:getWidth() - F.scrollW
        if type(item.item) == "table" then pcall(draw, self, y, item.item, width)
        else write(self, item.text, 0, y + (height - fontH(UIFont.Small)) / 2, N.colors.muted) end
        return y + height
    end
    panel:addChild(list)
    return list
end

-- The section's controls (W.build): the party list, Who goes, Every day, Send, the lower list.
function W.buildMissions(m, w, inner)
    local panel = W.sectionPanel("missions", function(el) Ms.draw(el, W) end)
    W.missionsPanel = panel
    local lay = Ms.layout(m, w, inner, Ms.model(W.report))
    W.missionsLayout = lay
    panel.onMouseDown = function(self, mx, my) pcall(W.onMissionsClick, mx, my) return true end
    W.missionsOut = missionsList(panel, lay.out, function(el, y, card, width)
        Ms.drawCard(el, y, card, width, { lay = W.missionsLayout, m = met() })
    end)
    W.missionsOut.onMouseDown = function(self, mx, my) W.onOutClick(self, mx, my) end
    W.whoBtn = ISButton:new(lay.who.x, lay.who.y, lay.who.w, lay.who.h, J.t("IGUI_ALJ_Missions_WhoNobody"), W, W.whoMenu)
    W.whoBtn:initialise()
    St.button(W.whoBtn)
    panel:addChild(W.whoBtn)
    W.everyTick = St.tickBox(lay.every.x, lay.every.y, lay.every.w, lay.every.h, S.boxSize(m), J.t("IGUI_ALJ_Missions_EveryDay"), W, W.onEveryTick)
    panel:addChild(W.everyTick)
    W.sendBtn = ISButton:new(lay.send.x, lay.send.y, lay.send.w, lay.send.h, J.t("IGUI_ALJ_Missions_Send"), W, W.onSendMission)
    W.sendBtn:initialise()
    St.button(W.sendBtn, true)
    panel:addChild(W.sendBtn)
    W.missions = missionsList(panel, lay.list, function(el, y, row, width)
        Ms.drawRow(el, y, row, width, { lay = W.missionsLayout, m = met() })
    end)
    W.missions:setOnMouseDownFunction(W, W.onMissionRow)
end

-- The section filled from the report: laid out again for its parties (the list shows one or two), the cards, the
-- party kept (Ms.party), the lower list's rows.
function W.fillMissions()
    if W.missionsOut == nil or W.area == nil then return end
    local model = Ms.model(W.report)
    local lay = Ms.layout(met(), W.area.w, W.area.h, model)
    W.missionsLayout, W.missionsModel = lay, model
    place(W.missionsOut, lay.out)
    place(W.whoBtn, lay.who)
    St.placeTick(W.everyTick, lay.every, S.boxSize(met()))
    place(W.sendBtn, lay.send)
    place(W.missions, lay.list)
    W.missionsOut:clear()
    for _, card in ipairs(model.out) do
        local it = W.missionsOut:addItem(card.kind, card)
        if type(it) == "table" then it.height = lay.out.itemH end
    end
    if #model.out == 0 then
        local it = W.missionsOut:addItem(J.t("IGUI_ALJ_Missions_NobodyOut"), nil)
        if type(it) == "table" then it.height = lay.out.h end
    end
    W.missions:clear()
    for _, row in ipairs(lay.rows) do
        local it = W.missions:addItem(row.k, row)
        if type(it) == "table" then it.height = row.h end
    end
    W.missionParty = Ms.party(W.report, W.missionParty)
    W.updateMissionControls()
end

-- Who goes' text (cut to the button), Send enabled only when it can go (its tooltip says why not), Every day ticked only
-- for a kind that can be every day (greyed otherwise, its tooltip says why).
function W.updateMissionControls()
    if W.whoBtn == nil then return end
    setTitle(W.whoBtn, F.clip(Ms.whoText(W.report, W.missionParty), UIFont.Small, math.max(20, (tonumber(W.whoBtn.width) or 0) - 16)))
    local ok, why = Ms.canSend(W.report, W.missionParty, W.missionKind)
    J.call(W.sendBtn, "setEnable", ok == true)
    J.call(W.sendBtn, "setTooltip", ok and nil or why)
    local everyWhy = (not Ms.everyOk(W.report, W.missionKind))
        and (W.report and W.report.routinesOn == false and J.t("IGUI_ALJ_Routine_Off") or J.t("IGUI_ALJ_Routine_MenuNotThisTip")) or nil
    if W.everyTick ~= nil then
        local ok = Ms.everyOk(W.report, W.missionKind)
        W.everyTick.selected[1] = W.missionEvery and ok
        W.everyTick.enable = ok
        W.everyTick.tooltip = everyWhy
    end
end

-- A click on the panel: a kind card picks that kind.
function W.onMissionsClick(x, y)
    local id = Ms.kindAt(W.missionsLayout, x, y)
    if id == nil then return false end
    W.missionKind = id
    W.updateMissionControls()
    return true
end

-- Every day was clicked: ticked or not (only for a kind that can be every day, with routines on).
function W.onEveryDay()
    if not Ms.everyOk(W.report, W.missionKind) then return false end
    W.missionEvery = not W.missionEvery
    W.updateMissionControls()
    return true
end

-- The tick box was clicked (the game has flipped it): Every day follows it, or it goes back unticked for a kind that
-- can't be every day.
function W.onEveryTick(_, _, on)
    if Ms.everyOk(W.report, W.missionKind) then W.missionEvery = on == true end
    W.updateMissionControls()
    return W.missionEvery
end

-- Who goes: the people free, by base (Ms.whoRows); a pick puts someone in or takes them out.
function W.whoMenu()
    if W.report == nil then return nil end
    return buildMenu(Ms.whoRows(W.report, W.missionParty), function(pick)
        if pick.op ~= "who" then return end
        W.missionParty = Ms.pick(W.missionParty, pick.uid, pick.baseId)
        W.updateMissionControls()
    end)
end

-- A click on a party's card: Call back calls them back; elsewhere the first of them opens on People.
function W.onOutClick(list, x, y)
    local card, i = W.rowAtY(list, y)
    if type(card) ~= "table" then return false end
    local lay = W.missionsLayout
    local width = lay.out.w - F.scrollW   -- (as the cards are drawn: the list's width less the scrollbar)
    if Ms.onCallBack(met(), width, lay.z, x, y - (i - 1) * lay.out.itemH) then return W.onCallBack(card.id) end
    if card.uids ~= nil and card.uids[1] ~= nil then W.openPerson(card.uids[1]) return true end
    return false
end

-- Call back a party (the old Call back on the person, for the whole party at once).
function W.onCallBack(id)
    if id == nil then return false end
    request("missionRecall", { id = id })
    return true
end

-- Send: the mission now (W.sendMission: a hunt's target, the trade posts or the area are asked first), or with Every day
-- ticked the routine menu (W.routineMenu: the first picked goes first, the server picks the rest when it runs).
function W.onSendMission()
    local r = W.report
    local party = W.missionParty
    local kind = W.missionKind
    if not Ms.canSend(r, party, kind) then return nil end
    local lead = W.personOf(party.uids[1])
    if lead == nil then return nil end
    local result
    if W.missionEvery and Ms.everyOk(r, kind) then result = W.routineMenu(kind, lead, #party.uids)
    else result = W.sendMission(kind, party.uids, party.baseId) end
    if type(result) == "table" then W.raiseLater(result) end
    return result
end

-- ---------------------------------------------------------------- sections (the side menu, FactionNav.lua)
-- Each section is a panel in the content area, right of the menu; one shows at a time. W.section is the one showing.
function W.sectionPanel(id, draw)
    local a = W.area
    local panel = ISPanel:new(a.x, a.y, a.w, a.h)
    panel:initialise()
    panel.background = false
    if draw ~= nil then
        local base = panel.prerender
        panel.prerender = function(self) base(self) pcall(draw, self) end
    end
    a.window:addChild(panel)
    panel:setVisible(false)
    W.sections[#W.sections + 1] = { id = id, panel = panel }
    return panel
end

-- Show one section (an id of N.sections); false for an id the window doesn't have. News: everything listed is seen now.
function W.showSection(id)
    local found = false
    for _, s in ipairs(W.sections or {}) do if s.id == id then found = true end end
    if not found then return false end
    for _, s in ipairs(W.sections) do s.panel:setVisible(s.id == id) end
    W.section = id
    if id == "people" and not W.inJournal() then   -- (the portrait only while People shows: a
        -- hidden model still holds the body; in the journal the person view draws its own, JournalPeople.syncPortrait)
        local row = W.list and W.list.items and W.list.items[W.list.selected]
        P.portraitFor(W, row and type(row.item) == "table" and row.item or nil)
    else
        P.releasePortrait()
        if J.JournalPeople ~= nil and id ~= "people" then pcall(J.JournalPeople.releasePortrait) end
    end
    if id == "news" and W.report ~= nil then
        W.newsSince = N.seen(W.report)   -- (what came in since the last look stays marked new while the section shows)
        W.fillNews()
        N.markSeen(W.report)
        W.badges = N.badges(W.report, N.seen(W.report))
    end
    return true
end

-- The panel of a section (nil if the window has none).
function W.sectionPanelOf(id)
    for _, s in ipairs(W.sections or {}) do if s.id == id then return s.panel end end
    return nil
end

-- My people inside A-Life 1.5's Journal (JournalTab.lua): W.host = { parent = the journal, box = { x, y, w, h } } makes
-- W.build put the sections in a plain panel at that box of the journal (no title bar, header or side menu: the journal's
-- own tabs and our row of section tabs take their place), added to the journal rather than the screen. The panel is
-- W.window as the window is otherwise; it is detached from the journal while another tab shows and hidden when the
-- journal closes, so a report fills it as it does the window, and the next open builds it again, as closing the window does.
function W.newHost(g)
    local panel = ISPanel:new(g.x, g.y, g.w, g.h)
    panel:initialise()
    panel.background = false
    panel.jimmyEmbedded = true
    panel.titleBarHeight = function() return 0 end
    panel.setTitle = function() end
    local basePrerender = panel.prerender
    panel.prerender = function(self)
        if type(basePrerender) == "function" then basePrerender(self) end
        pcall(W.drawNote, self, W.w, W.h)
        pcall(W.keepGlow)
        pcall(W.pulseTick)
    end
    panel.close = function() W.closeWindow() end
    return panel
end

-- The game's window for My people (W.build without a host).
function W.newWindow(g, plan, report)
    local window = ISCollapsableWindow:new(g.x, g.y, g.w, g.h)
    window:initialise()
    window:setResizable(true)
    window.minimumWidth, window.minimumHeight = plan.minW, plan.minH
    local kind = type(report) == "table" and type(report.scope) == "table" and report.scope.kind or nil
    window.title = J.t(kind == "faction" and "IGUI_ALJ_Faction_WindowTitleFaction" or "IGUI_ALJ_Faction_WindowTitle")   -- (the game's title bar, as A-Life's)
    St.window(window)
    local basePrerender = window.prerender
    window.prerender = function(self)
        basePrerender(self)
        pcall(header, self)
        pcall(W.drawNote, self, W.w, W.h)
        pcall(W.keepGlow)
        pcall(W.pulseTick)
        pcall(W.watch, self)
    end
    window.close = function(self) W.confirmClose(self) end   -- (a draft asks first, S15b)
    return window
end

-- The sections' smallest room inside the journal: the window's minimum less its side menu, title bar and header.
function W.contentMin(plan)
    local m = plan.m
    return math.max(1, plan.minW - plan.navW), math.max(1, plan.minH - m.title - m.header)
end

-- Take a built window (or the journal's panel) off the screen.
function W.dropWindow(win)
    if win == nil then return end
    if win.jimmyEmbedded == true then
        local parent = win.jimmyAttached
        win.jimmyAttached = nil
        if parent ~= nil then pcall(function() parent:removeChild(win) end) end
        return
    end
    pcall(function() win:removeFromUIManager() end)
end

-- The window the player sees My people in: the journal holding it, else its own.
function W.topWindow()
    local win = W.window
    if win ~= nil and win.jimmyEmbedded == true then return W.embedded end
    return win
end

-- My people is built into A-Life's Journal (JournalTab.lua), not a window of its own.
function W.inJournal() return W.window ~= nil and W.window.jimmyEmbedded == true end

-- Is My people showing (its window, or the journal on its tab: the panel is off the journal on People, drawn there)?
function W.isOpen()
    local win = W.window
    if win == nil then return false end
    local _, visible = J.call(win, "isVisible")
    if visible ~= true then return false end
    if win.jimmyEmbedded ~= true then return true end
    local top, JT = W.embedded, J.JournalTab
    local _, shown = J.call(top, "isVisible")
    return shown == true and JT ~= nil and JT.showing(top) == true
end

-- The journal's panel is built and not closed with the journal (it may be off on another tab).
function W.isOpenIn()
    local _, visible = J.call(W.window, "isVisible")
    return visible == true
end

-- Close My people: the journal holding it (its close asks first with a draft), else the window as the sidebar button does.
function W.closeWindow()
    local win = W.window
    if win == nil then return false end
    if win.jimmyEmbedded == true then
        local top = W.embedded
        if top ~= nil and type(top.close) == "function" then pcall(top.close, top) end
        return true
    end
    P.releasePortrait()
    J.call(win, "setVisible", false)
    W.dropWindow(win)
    W.window = nil
    return true
end

-- Build the window: at geom ({ x, y, w, h }: W.relayout, a new size) when given, else where the player last left it (made to
-- fit this screen; FactionFrame.lua), else at the size W.plan opens it at, in the middle of the screen. It moves and
-- resizes, down to its minimum (W.minSize); the sections fill the content area right of the side menu. With W.host it is
-- the journal's panel at the host's box instead (W.newHost).
function W.build(geom)
    St.refresh()   -- (A-Life 1.4: the theme picked in its menu)
    local report = W.report
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local plan = W.plan(screenW, screenH, report)
    W.m = plan.m
    local m = W.m
    local BTN = m.btn
    local host = type(W.host) == "table" and W.host.parent ~= nil and W.host or nil
    local g
    if host ~= nil then
        g = geom or host.box
    else
        g = geom or W.savedPlace(plan, screenW, screenH)
            or { w = plan.winW, h = plan.h, x = math.floor(math.max(0, (screenW - plan.winW) / 2)), y = math.floor(math.max(0, (screenH - plan.h) / 2)) }
        if geom == nil then W.geomSaved = J.WindowGeom.sig(g) end   -- (a new size from a drag is saved once it is laid out)
    end
    local navW = host and 0 or plan.navW
    local winW, h = g.w, g.h
    local w = winW - navW
    local minW, minH = plan.minW, plan.minH
    if host ~= nil then minW, minH = W.contentMin(plan) end
    W.w, W.h, W.winW, W.navW, W.minW, W.minH = w, h, winW, navW, minW, minH
    local window = host and W.newHost(g) or W.newWindow(g, plan, report)
    local top = host and 0 or (window:titleBarHeight() + m.header)
    W.nav = (not host) and N.build(W, window, 0, top, navW, h - top - m.foot) or nil
    local inner = h - top - BTN - PAD - m.foot
    W.sections, W.section = {}, nil
    W.area = { window = window, x = navW, y = top, w = w, h = inner }

    -- Home (FactionHome.lua): drawn from the report; a click on a link jumps to the section that fixes it
    local homePanel = W.sectionPanel("home", function(panel) H.draw(panel, W) end)
    homePanel.onMouseDown = function(self, mx, my)
        pcall(H.click, W, self, mx, my)
        return true
    end

    -- People (FactionPeople.lua): the search box and the selects over the list, the person sheet, Apply / Undo under it
    local people = W.sectionPanel("people")
    W.peoplePanel = people   -- (the pulse runs only while this section shows)
    P.build(W, people, { m = m, w = w, inner = inner })
    W.dutySig = W.dutySignature(report)

    -- Schedule (FactionSchedule.lua): "Base" and the combo, Shifts by, the Auto-schedule switch and Deal again / Fill the
    -- gaps on the top row, the banner, one list (the people's rows, the Posts table, the summary), the hint with Undo and
    -- Apply (n) at the foot (docs/schedule.md §3.2, S15a-c); the panel draws the rest (S.draw)
    local schedule = W.sectionPanel("schedule", drawSchedule)
    W.schedulePanel = schedule
    local glay = S.layout(m, w, inner, { withRole = true, lines = 2 })
    W.gridLayout = glay
    local top = W.scheduleTopRow(w, report)
    W.scheduleTop = top
    W.scheduleCombo = ISComboBox:new(top.comboX, glay.top.y, top.combo, BTN, W, W.onScheduleBase)
    W.scheduleCombo:initialise()
    St.combo(W.scheduleCombo)
    schedule:addChild(W.scheduleCombo)
    -- Shifts by after the combo (revision 4; the title by W.updateModeButton, the tooltip says what each mode does)
    W.modeBtn = ISButton:new(top.modeX, glay.top.y, top.modeW, BTN, J.t("IGUI_ALJ_Roster_HeadModeSchedule"), W, W.onModeSwitch)
    W.modeBtn:initialise()
    St.button(W.modeBtn)
    J.call(W.modeBtn, "setTooltip", J.t("IGUI_ALJ_Roster_ModeTip"))
    schedule:addChild(W.modeBtn)
    -- the Auto-schedule switch (a tick box) and Deal again / Fill the gaps at the right of the top row (S15c; titles by
    -- W.updateAutoButtons)
    W.dealBtn = ISButton:new(top.dealX, glay.top.y, top.dealW, BTN, J.t("IGUI_ALJ_Roster_BtnDeal"), W, W.onDeal)
    W.dealBtn:initialise()
    St.button(W.dealBtn)
    schedule:addChild(W.dealBtn)
    W.autoTick = St.tickBox(top.autoX, glay.top.y, top.autoW, BTN, S.boxSize(m), J.t("IGUI_ALJ_Schedule_Auto"), W, W.onAutoTick)
    schedule:addChild(W.autoTick)
    W.grid = newGrid(schedule, glay)
    W.grid.onMouseDown = function(self, gx, gy) W.onGridClick(self, gx, gy) end
    W.grid.onRightMouseUp = function(self, gx, gy) W.onGridRightClick(self, gx, gy) end
    J.call(W.grid, "setOnMouseDoubleClick", W, W.onGridDouble)
    -- Undo changes and Apply (n) at the right of the foot, Apply the primary button (the tan edge)
    local foot = S.footButtons(w)
    W.applyBtn = ISButton:new(foot.apply.x, glay.foot.y, foot.apply.w, BTN, J.t("IGUI_ALJ_Roster_BtnApply", 0), W, function() W.onApply(W.scheduleBase) end)
    W.applyBtn:initialise()
    St.button(W.applyBtn, true)
    schedule:addChild(W.applyBtn)
    W.undoBtn = ISButton:new(foot.undo.x, glay.foot.y, foot.undo.w, BTN, J.t("IGUI_ALJ_Roster_BtnUndo"), W, function() W.onUndo(W.scheduleBase) end)
    W.undoBtn:initialise()
    St.button(W.undoBtn)
    schedule:addChild(W.undoBtn)
    local baseMove = ISScrollingListBox.onMouseMove
    W.grid.onMouseMove = function(self, dx, dy)
        if type(baseMove) == "function" then baseMove(self, dx, dy) end
        W.gridHover(self)
    end

    -- Bases, Missions, Reputation, News: their own files lay them out and draw them, in the menu's order
    W.buildBases(m, w, inner)
    W.buildMissions(m, w, inner)
    W.buildReputation(m, w, inner)
    W.buildNews(m, w, inner)

    W.refreshW = math.max(110, buttonW(J.t("IGUI_ALJ_Faction_Btn_Refresh")))
    W.refreshBtn = ISButton:new(winW - W.refreshW - PAD, h - BTN - m.foot, W.refreshW, BTN, J.t("IGUI_ALJ_Faction_Btn_Refresh"), W, W.refresh)
    W.refreshBtn:initialise()
    St.button(W.refreshBtn)
    window:addChild(W.refreshBtn)
    if host ~= nil then
        host.parent:addChild(window)
        window.jimmyAttached = host.parent
    else
        window:addToUIManager()
    end
    W.window, W.embedded = window, host and host.parent or nil
    return window
end

-- Does the People list show them (the two selects and the search)?
function W.passes(p, baseId)
    if W.filter.base ~= nil and W.filter.base ~= baseId then return false end
    if not F.passes(p, W.filter.who) then return false end
    if W.filter.query == nil or W.filter.query == "" then return true end
    local base = W.baseById and W.baseById[baseId] or nil
    local probe = {}
    for k, v in pairs(p) do probe[k] = v end
    probe.baseName = base and base.name or nil
    return P.matches(probe, W.filter.query, base, W.report)
end

-- Fill the People list from the report, through the filters. The selection follows the person (keepUid), not the row:
-- after a move, a death or someone back from a mission the same row number is somebody else (and the buttons acted on
-- them). With them gone or filtered out: the row number as before, inside the list - after the player's own action.
-- strict (the pulse filled it, nobody clicked): nobody is selected then; the panel says to pick someone and no button
-- acts, where the row number would have put somebody else under the buttons between two clicks.
function W.fillPeople(keepUid, keep, strict)
    local report = W.report
    W.list:clear()
    for _, b in ipairs(report.bases) do
        for _, p in ipairs(b.people) do
            if W.passes(p, b.id) then
                -- every field the server sends (a hand-picked list here once dropped bitten, room and position)
                local item = {}
                for k, v in pairs(p) do item[k] = v end
                item.baseId, item.baseName = b.id, b.name
                W.list:addItem(p.name, item)
            end
        end
    end
    if #W.list.items == 0 then
        local filtered = (report.people or 0) > 0 and (W.filter.base ~= nil or W.filter.who ~= "all" or (W.filter.query or "") ~= "")
        W.list:addItem(J.t(filtered and "IGUI_ALJ_Faction_Empty_Filter" or "IGUI_ALJ_Faction_Empty_People"), nil)
    end
    W.list.selected = W.rowOf(keepUid) or (strict and 0) or math.min(math.max(1, keep or 1), #W.list.items)
end

-- A filter was picked: the list again, keeping the selected person if they still show.
function W.onFilter()
    if W.report == nil or W.list == nil then return end
    local keep = W.list.selected
    local row = W.list.items[keep]
    local uid = row and type(row.item) == "table" and row.item.uid or nil
    local base = W.baseFilter and W.baseFilter:getOptionData(W.baseFilter.selected) or nil
    W.filter.base = base ~= "*" and base or nil
    W.filter.who = W.whoFilter and W.whoFilter:getOptionData(W.whoFilter.selected) or "all"
    W.fillPeople(uid, keep)
    W.updateButtons()
    W.showPerson()
end

-- The search box changed: the list again by the new text, keeping the selected person if they still show.
function W.onSearch()
    if W.report == nil or W.list == nil then return end
    local _, text = J.call(W.search, "getText")
    W.filter.query = type(text) == "string" and text or ""
    local keep = W.list.selected
    W.fillPeople(W.selectedUid(W.list), keep)
    W.updateButtons()
    W.showPerson()
end

-- The sheet for the selected person (FactionPeople.lua P.sheet), and their portrait while their body is near. keep: a
-- pulse refreshed the same person, so the sheet stays where it was scrolled.
function W.showPerson(keep)
    if W.sheet == nil then return end
    local row = W.list and W.list.items and W.list.items[W.list.selected]
    local p = row and type(row.item) == "table" and row.item or nil
    local base = p and W.baseById and W.baseById[p.baseId] or nil
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local d = p and W.draft[p.baseId] and W.draft[p.baseId][p.uid] or nil
    W.sheetModel = P.sheet(p, base, W.report, { px = px, py = py, draft = d })
    local uid = p and p.uid or nil
    if not keep or uid ~= W.panelUid then P.scroll = 0 end
    W.panelUid = uid
    if W.section == "people" and not W.inJournal() then P.portraitFor(W, p) end   -- (the journal's person view draws its own)
end

-- What the sheet says now, a line each (the full test reads it).
function W.sheetTexts() return P.texts(W.sheetModel) end

-- A nameless person's row comes with the "Someone" key as their name (FactionPage.lua, Missions.awayPeople): worded here,
-- in this player's language.
function W.wordNames(rows)
    for _, p in ipairs(type(rows) == "table" and rows or {}) do
        if type(p) == "table" and type(p.name) == "string" then p.name = J.shown(p.name) end
    end
end

function W.show(report)
    if type(report) ~= "table" or type(report.scope) ~= "table" then return end
    if report.loadFailed == true and not report.loadNoted then   -- (part of the server's report broke: say so in the note strip)
        report.loadNoted = true
        report.note = report.note == nil and W.loadFailedKey or { report.note, " ", W.loadFailedKey }
        report.noteBad = true
    end
    for _, b in ipairs(type(report.bases) == "table" and report.bases or {}) do if type(b) == "table" then W.wordNames(b.people) end end
    W.report = report
    if type(report.rosterReply) == "table" then W.onRosterReply(report.rosterReply) end   -- (an Apply's answer, S15b)
    -- (hidden while a placing tool is out: a report nobody asked for only updates what the Bases section reads)
    if W.hiddenForPlacing ~= nil and not W.openAsked then return end
    -- (the journal that held it closed: a late report doesn't bring My people back as a window; the next open builds it)
    if W.window ~= nil and W.window.jimmyEmbedded == true and not W.openAsked and not W.isOpenIn() then return end
    W.openAsked = nil
    W.askRepPeople()   -- (the open factions' people again: only the lists that changed come back)
    if W.window == nil or not W.window:isVisible() then
        P.dropPortrait()
        W.dropWindow(W.window)
        W.hiddenForPlacing = nil
        W.basesFresh = true   -- (the Bases section starts on its Plan, on the floor you stand on)
        W.build()
        if not W.showSection(W.openSection or "home") then W.showSection("home") end
        W.openSection = nil
    elseif W.dutySig ~= W.dutySignature(report) then
        -- (a base changed mode while the window was open: the People section's duty buttons are laid out again, on the same
        -- section, where the player had put the window, with the same person selected on the grid and the list)
        W.relayout()
        return
    end
    W.fillAll(report)
end

-- Fill every section from the report (W.show, and W.relayout after building the window again: keptGrid / keptList, the
-- people picked on the grid and the list before).
function W.fillAll(report, keptGrid, keptList)
    W.window:setTitle(report.scope.kind == "faction" and J.t("IGUI_ALJ_Faction_Title", tostring(report.scope.name)) or J.t("IGUI_ALJ_Faction_MyPeople"))
    local keep = W.list.selected
    local keepUid = W.selectedUid(W.list) or keptList
    W.names, W.baseById = {}, {}
    for _, b in ipairs(report.bases) do
        W.baseById[b.id] = b
        for _, wpn in ipairs(type(b.stock) == "table" and b.stock.weapons or {}) do W.names[wpn.t] = wpn.name end
    end
    if W.filter.base ~= nil and W.baseById[W.filter.base] == nil then W.filter.base = nil end   -- (that base is gone)
    W.settleDrafts()
    W.baseFilter:clear()
    W.baseFilter:addOptionWithData(J.t("IGUI_ALJ_Faction_Filter_AllBases"), "*")
    W.baseFilter.selected = 1
    for i, b in ipairs(report.bases) do
        W.baseFilter:addOptionWithData(b.name, b.id)
        if b.id == W.filter.base then W.baseFilter.selected = i + 1 end
    end
    W.fillBasesCombo(report)   -- (bases unused: the Bases section's select)
    W.fillBases()
    -- the Schedule tab's base: the one shown before when it is still there, else the first
    if W.scheduleCombo then
        W.scheduleCombo:clear()
        W.scheduleCombo.selected = 1
        for i, b in ipairs(report.bases) do
            W.scheduleCombo:addOptionWithData(W.baseLabel(b), b.id)
            if b.id == W.scheduleBase then W.scheduleCombo.selected = i end
        end
    end
    W.fillSchedule(keptGrid)
    -- (a report the pulse asked for is no click either: the selection never moves to somebody else by itself; and with
    -- nobody selected - a pulse took the selection off someone no longer listed - nobody is until the player picks)
    local byPulse = W.pulseAsked == true or keep == 0
    W.pulseAsked = nil
    W.fillPeople(keepUid, keep, byPulse)
    W.pulseAt = J.nowMs() + W.pulseMs   -- (a full report is as fresh as a pulse)
    W.fillReputation()
    W.fillMissions()
    W.fillNews()
    if W.section == "news" then N.markSeen(report) end   -- (News open: what came in is seen as it arrives)
    W.badges = N.badges(report, N.seen(report))
    W.updateButtons()
    W.showPerson(true)
end

-- The uid of the person selected in a list (the People list or the Schedule grid), or nil.
function W.selectedUid(list)
    local row = list ~= nil and type(list.items) == "table" and list.items[list.selected] or nil
    return row and type(row.item) == "table" and row.item.uid or nil
end

-- The People row showing uid, or nil.
function W.rowOf(uid)
    if uid == nil or W.list == nil then return nil end
    for i, row in ipairs(W.list.items or {}) do
        if type(row.item) == "table" and row.item.uid == uid then return i end
    end
    return nil
end

-- ---------------------------------------------------------------- the pulse (docs/schedule.md §3.5, step S12c)
-- While the window shows the People tab, every W.pulseMs it asks the server for one base again - the base the list is
-- filtered to, else the selected person's - light (FactionPage.lua P.pulse: the people only; no beds, stores, own
-- weapons or rooms), and lays the answer over the rows it has: the panel's needs, task and rounds stay current without
-- a Refresh. The lists aren't rebuilt, so the selection, the scroll position and an open menu stay as they are (under a
-- "who" filter the list is filled again: who passes may have changed; if the selected person no longer passes, nobody
-- is selected). If the people themselves changed (someone new, dead or moved - the uids differ - or someone who left on
-- a mission or came home, whose uid stays: the away mark or the mission differs), one full report follows: the header,
-- the Overview, the Missions tab and the base's food and rounds count the crew at home. With nobody selected and no
-- base filter the base asked for is the first listed person's, else the report's first with people.
W.pulseMs = 10000
W.pulseKeep = { "own", "room", "roomName", "wear" }   -- (what a light row leaves out: kept from the full report; kit.own see W.pulse)

function W.onPeopleTab()
    return W.peoplePanel ~= nil and W.section == "people"
end

-- The Schedule section shows (the pulse runs there too, for the base it shows: its Now column and cells stay current).
function W.onScheduleTab()
    return W.schedulePanel ~= nil and W.section == "schedule"
end

function W.pulseTick(now)
    now = now or J.nowMs()
    if W.report == nil or W.list == nil or now < (W.pulseAt or 0) then return false end
    W.pulseAt = now + W.pulseMs
    local schedule = W.onScheduleTab()
    if not schedule and not W.onPeopleTab() then return false end
    local row = W.list.items and W.list.items[W.list.selected]
    local baseId = (schedule and W.scheduleBase) or W.filter.base or (row and type(row.item) == "table" and row.item.baseId) or nil
    if baseId == nil then
        for _, r in ipairs(W.list.items or {}) do
            if baseId == nil and type(r.item) == "table" then baseId = r.item.baseId end
        end
    end
    if baseId == nil then
        for _, b in ipairs(type(W.report.bases) == "table" and W.report.bases or {}) do
            if baseId == nil and type(b.people) == "table" and #b.people > 0 then baseId = b.id end
        end
    end
    if baseId == nil then return false end
    request("factionPulse", { baseId = baseId })
    return true
end

-- Lay a pulse over the report and the People rows. Returns how many rows it refreshed.
function W.pulse(pulse)
    if W.hiddenForPlacing ~= nil then return 0 end   -- (hidden: nothing to refresh, and its report request would wait anyway)
    local r = W.report
    if type(pulse) ~= "table" or type(pulse.people) ~= "table" or pulse.baseId == nil or type(r) ~= "table" or W.list == nil then return 0 end
    local base
    for _, b in ipairs(type(r.bases) == "table" and r.bases or {}) do if b.id == pulse.baseId then base = b end end
    if base == nil or type(base.people) ~= "table" then return 0 end
    W.wordNames(pulse.people)
    -- (the shift that is on, from the engine: the last full report's cover.now went stale across a shift edge, and the
    -- header, the "> Day" column and the TODAY frame kept the old shift until something brought a full report)
    if pulse.now ~= nil and type(base.cover) == "table" then base.cover.now, base.cover.h = pulse.now, pulse.h end
    local fresh, count = {}, 0
    for _, p in ipairs(pulse.people) do
        if type(p) == "table" and p.uid ~= nil then fresh[p.uid] = p count = count + 1 end
    end
    -- (what they carry besides: a light row has none (kit.light), and the full report's is kept only while the weapon in
    -- their hands is the same; a new one in hand changes that list too, so a full report is asked for)
    local handMoved = false
    local function merged(old)
        local p = fresh[old.uid]
        if p == nil then return nil end
        local new = {}
        for k, v in pairs(p) do new[k] = v end
        for _, k in ipairs(W.pulseKeep) do new[k] = old[k] end
        local nk, ok = type(new.kit) == "table" and new.kit or nil, type(old.kit) == "table" and old.kit or nil
        if nk and ok and nk.hand ~= ok.hand then handMoved = true end
        if nk and nk.own == nil and (nk.light == true or nk.light == nil) and ok and ok.own ~= nil and nk.hand == ok.hand then
            local kit = {}
            for k, v in pairs(nk) do kit[k] = v end
            kit.own, kit.ownSrc = ok.own, ok.ownSrc
            new.kit = kit
        end
        return new
    end
    local n, same = 0, count == #base.people
    for i, old in ipairs(base.people) do
        local new = merged(old)
        if new ~= nil then
            -- (out on a mission or home again under the same uid, or a mission begun or ended: more than their row changed)
            if (old.away == true) ~= (new.away == true) or old.missionId ~= new.missionId then same = false end
            base.people[i] = new
        else same = false end
    end
    for _, row in ipairs(W.list.items or {}) do
        local item = row.item
        if type(item) == "table" and item.baseId == pulse.baseId then
            local new = merged(item)
            if new ~= nil then
                new.baseId, new.baseName = item.baseId, item.baseName
                row.item = new
                n = n + 1
            end
        end
    end
    if handMoved then same = false end
    if not same then
        W.pulseAsked = true
        W.refresh()
    else
        if W.filter.who ~= "all" then
            local keep = W.list.selected
            local row = W.list.items[keep]
            W.fillPeople(row and type(row.item) == "table" and row.item.uid or nil, keep, true)
        end
        W.updateButtons()
        W.showPerson(true)
        if pulse.baseId == W.scheduleBase then W.fillSchedule() end   -- (the grid's rows are the base's people: their cells and Now)
    end
    return n
end

-- ---------------------------------------------------------------- the Reputation section (FactionReputation.lua)
-- "Search factions" and its box, the counts, the table (a list of the factions through the search, drawn by Rp.drawRow),
-- the note and Reset standing... at the foot; admins get the bar above the foot: pick any faction (or click its row), then
-- set a level or add / take points. Rp.layout places it all for what the report shows (W.fillReputation).
W.pointSteps = Rp.pointSteps
W.levels = Rp.levels
W.repQuery = ""   -- the search, kept across reports

-- The section's controls (W.build): the search box, the table, Reset standing..., the admin bar (hidden until a report
-- says admin).
function W.buildReputation(m, w, inner)
    local panel = W.sectionPanel("reputation", function(el) Rp.draw(el, W) end)
    W.repPanel = panel
    local lay = Rp.layout(m, w, inner, Rp.model(W.report, W.repQuery), { admin = true, reset = true, hostile = true })
    W.repLayout = lay
    if type(ISTextEntryBox) == "table" then
        local entry = ISTextEntryBox:new(W.repQuery or "", lay.search.x, lay.search.y, lay.search.w, lay.search.h)
        entry:initialise()
        entry:instantiate()
        J.call(entry, "setPlaceholderText", J.t("IGUI_ALJ_Rep_SearchHint"))
        St.entry(entry)
        entry.target, entry.onTextChangeFunction = W, W.onRepSearch   -- (ISTextEntryBox:onTextChange calls it with the target)
        panel:addChild(entry)
        W.repSearch = entry
    end
    local list = ISScrollingListBox:new(lay.list.x, lay.list.y, lay.list.w, math.max(1, lay.list.h))
    list:initialise()
    list:instantiate()
    list.itemheight = lay.rowH
    list.font = UIFont.Small
    St.list(list)
    list.doDrawItem = function(self, y, item)
        local height = self.itemheight
        if (y + self:getYScroll() + height < 0) or (y + self:getYScroll() >= self.height) then return y + height end
        local width = self:getWidth() - F.scrollW
        local row = type(item.item) == "table" and item.item or { empty = true, text = item.text }
        pcall(Rp.drawRow, self, y, row, width, { lay = W.repLayout, m = met(), selected = self.selected == item.index and item.item ~= nil })
        return y + height
    end
    list.onMouseDown = function(self, x, y)   -- (where the click was: on a faction's arrow or name it opens and closes)
        self.clickX = x
        return ISScrollingListBox.onMouseDown(self, x, y)
    end
    list.onRightMouseUp = function(self, x, y) pcall(W.onStandingRightClick, self, x, y) return true end   -- (an admin's person menu)
    panel:addChild(list)
    W.standing = list
    W.standing:setOnMouseDownFunction(W, W.onStandingRow)
    W.resetStandingBtn = ISButton:new(lay.reset.x, lay.reset.y, lay.reset.w, lay.reset.h, J.t("IGUI_ALJ_Rep_Reset"), W, W.onResetStanding)
    W.resetStandingBtn:initialise()
    St.button(W.resetStandingBtn)
    W.resetStandingBtn.tooltip = J.t("IGUI_ALJ_Rep_ResetTip")
    W.resetStandingBtn:setVisible(false)
    panel:addChild(W.resetStandingBtn)
    -- "Our people treat other players as hostile" (HostileFaction; hidden until a multiplayer report has it)
    W.hostileTick = St.tickBox(lay.hostile.x, lay.hostile.y, lay.hostile.w, lay.hostile.h, S.boxSize(m), J.t("IGUI_ALJ_Hostile_Switch"), W, W.onHostileTick)
    W.hostileTick:setVisible(false)
    panel:addChild(W.hostileTick)
    -- the admin bar: the faction and the level, Set my standing, the point buttons
    local spots, BTN = lay.bar.spots, m.btn
    W.standingBar = {}
    W.factionCombo = ISComboBox:new(spots.factionCombo.x, spots.factionCombo.y, spots.factionCombo.w, BTN, W, W.highlightPicked)
    W.factionCombo:initialise()
    St.combo(W.factionCombo)
    W.levelCombo = ISComboBox:new(spots.levelCombo.x, spots.levelCombo.y, spots.levelCombo.w, BTN)
    W.levelCombo:initialise()
    St.combo(W.levelCombo)
    for _, level in ipairs(W.levels) do W.levelCombo:addOptionWithData(J.t(level[2]), level[1]) end
    W.levelCombo.selected = 3
    W.setStandingBtn = ISButton:new(spots.setStandingBtn.x, spots.setStandingBtn.y, spots.setStandingBtn.w, BTN,
        J.t("IGUI_ALJ_Faction_Btn_SetStanding"), W, W.onSetStanding)
    W.setStandingBtn:initialise()
    St.button(W.setStandingBtn)
    local bar = { W.factionCombo, W.levelCombo, W.setStandingBtn }
    W.pointButtons = {}
    for i, delta in ipairs(W.pointSteps) do
        local at = spots["points" .. i]
        local btn = ISButton:new(at.x, at.y, at.w, BTN, string.format("%+d", delta), W, W.onAddPoints)
        btn:initialise()
        St.button(btn)
        btn.points = delta
        btn.spot = "points" .. i
        W.pointButtons[#W.pointButtons + 1] = btn
        bar[#bar + 1] = btn
    end
    local at = spots.clearOpinionsBtn
    W.clearOpinionsBtn = ISButton:new(at.x, at.y, at.w, BTN, J.t("IGUI_ALJ_Faction_Btn_ClearOpinions"), W, W.onClearOpinions)
    W.clearOpinionsBtn:initialise()
    St.button(W.clearOpinionsBtn)
    W.clearOpinionsBtn.tooltip = J.t("IGUI_ALJ_Faction_ClearOpinionsTip")
    W.clearOpinionsBtn.spot = "clearOpinionsBtn"
    bar[#bar + 1] = W.clearOpinionsBtn
    at = spots.resetAlifeBtn
    W.resetAlifeBtn = ISButton:new(at.x, at.y, at.w, BTN, J.t("IGUI_ALJ_Faction_Btn_ResetAlife"), W, W.onResetAlife)
    W.resetAlifeBtn:initialise()
    St.button(W.resetAlifeBtn)
    W.resetAlifeBtn.tooltip = J.t("IGUI_ALJ_Faction_ResetAlifeTip")
    W.resetAlifeBtn.spot = "resetAlifeBtn"
    bar[#bar + 1] = W.resetAlifeBtn
    W.factionCombo.spot, W.levelCombo.spot, W.setStandingBtn.spot = "factionCombo", "levelCombo", "setStandingBtn"
    for _, el in ipairs(bar) do
        panel:addChild(el)
        W.standingBar[#W.standingBar + 1] = el
        el:setVisible(false)
    end
end

-- The section filled from the report: laid out for what its foot holds (the admin bar for an admin, Reset standing...
-- when they may reset), the table's rows through the search, the admin's faction picker kept on the faction picked.
function W.fillReputation()
    local report = W.report
    if W.standing == nil or W.area == nil or report == nil then return end
    local admin = report.admin == true and type(report.factions) == "table" and #report.factions > 0
    local reset = type(report.standingResetKey) == "string"
    W.standingKey = reset and report.standingResetKey or nil
    local hostility = type(report.hostility) == "table" and report.hostility or nil
    local model = Rp.model(report, W.repQuery)
    local lay = Rp.layout(met(), W.area.w, W.area.h, model, { admin = admin, reset = reset, hostile = hostility ~= nil })
    W.repModel, W.repLayout = model, lay
    W.standing.itemheight = lay.rowH
    place(W.standing, lay.list)
    if lay.reset then place(W.resetStandingBtn, lay.reset) end
    J.call(W.resetStandingBtn, "setVisible", reset)
    W.fillHostile(hostility, lay)
    for _, el in ipairs(W.standingBar or {}) do
        if lay.bar and lay.bar.spots[el.spot] then
            local at = lay.bar.spots[el.spot]
            J.call(el, "setX", at.x)
            J.call(el, "setY", at.y)
        end
        el:setVisible(admin and (el ~= W.clearOpinionsBtn or report.repPeople == true) and (el ~= W.resetAlifeBtn or report.alifeReset == true))
    end
    W.standing:clear()
    for _, row in ipairs(model.rows) do W.standing:addItem(row.name, row) end
    if #model.rows == 0 then W.standing:addItem(model.empty or "", nil) end
    if admin and W.factionCombo ~= nil then
        local keep = W.factionCombo:getOptionData(W.factionCombo.selected)
        W.factionCombo:clear()
        W.factionCombo.selected = 1
        for i, f in ipairs(report.factions) do
            W.factionCombo:addOptionWithData(tostring(f.name), f.id)
            if f.id == keep then W.factionCombo.selected = i end
        end
    end
    W.highlightPicked()
end

-- The hostile switch from the report's hostility { on, may, why, pvpOff } (nil: single player, hidden): ticked as the server
-- has it, greyed out with the reason beside it when this player may not flip it, the PvP warning when the server has PvP off.
function W.fillHostile(hostility, lay)
    local tick = W.hostileTick
    if tick == nil then return end
    W.hostility = hostility
    J.call(tick, "setVisible", hostility ~= nil)
    if hostility == nil then W.hostileNote = nil return end
    if lay.hostile then St.placeTick(tick, lay.hostile, S.boxSize(met())) end
    tick.selected[1] = hostility.on == true
    tick.enable = hostility.may == true
    W.hostileNote = (hostility.why and J.t(hostility.why)) or (hostility.pvpOff and J.t("IGUI_ALJ_Hostile_WhyPvp")) or nil
    tick.tooltip = J.t("IGUI_ALJ_Hostile_Tip") .. (W.hostileNote and (" " .. W.hostileNote) or "")
end

-- The switch was clicked: it shows the server's state until the fresh report (turning it on asks first), then the
-- HostileFaction command and a fresh report.
function W.onHostileTick(_, _, on)
    local hs = W.hostility
    if W.hostileTick ~= nil then W.hostileTick.selected[1] = hs ~= nil and hs.on == true end
    if hs == nil or hs.may ~= true or (on == true) == (hs.on == true) then return false end
    local function send()
        request("hostileFactionSet", { on = on == true })
        W.refresh()
    end
    if on == true then W.confirm(J.t("IGUI_ALJ_Hostile_ConfirmOn"), send) else send() end
    return true
end

-- The search box changed: the table again through the new text.
function W.onRepSearch()
    local _, text = J.call(W.repSearch, "getText")
    W.repQuery = type(text) == "string" and text or ""
    W.fillReputation()
end

-- Ask the server for the open factions' people (only: one faction just opened), with the lists held, so only what changed
-- comes back (FactionPage repPeople).
function W.askRepPeople(only)
    local ask = Rp.peopleAsk(W.report, only)
    if ask == nil then return false end
    request("repPeople", ask)
    return true
end

-- The server's answer: the section again when a list changed.
function W.repPeople(reply)
    if Rp.takePeople(reply) > 0 then W.fillReputation() end
end

-- Keep the picked faction's row highlighted (the list is rebuilt, and re-sorted, on every refresh).
function W.highlightPicked()
    local picked = W.factionCombo and W.factionCombo:getOptionData(W.factionCombo.selected)
    if W.standing == nil then return end
    W.standing.selected = 0
    for i, row in ipairs(W.standing.items) do
        if picked ~= nil and row.item and row.item.id == picked then W.standing.selected = i end
    end
end

-- Clicking a standing row picks that faction in the admin bar; a click on its arrow or name (A-Life 1.4) opens it to the
-- people you've dealt with, or closes it.
function W.onStandingRow()
    local row = W.standing.items[W.standing.selected]
    local id = row and row.item and row.item.id
    local _, listW = J.call(W.standing, "getWidth")
    if id ~= nil and Rp.onToggle(row.item, W.standing.clickX, (tonumber(listW) or 0) - F.scrollW) then
        W.standing.clickX = nil
        if Rp.toggle(id) then W.askRepPeople(id) end
        W.fillReputation()
    end
    if id == nil or W.factionCombo == nil then return end
    for i, option in ipairs(W.factionCombo.options) do
        if option.data == id then W.factionCombo.selected = i end
    end
end

-- The Standing feature's own admin command, then a fresh report to show the new level.
function W.onSetStanding()
    local factionId = W.factionCombo and W.factionCombo:getOptionData(W.factionCombo.selected)
    local label = W.levelCombo and W.levelCombo:getOptionData(W.levelCombo.selected)
    if factionId == nil or label == nil then return end
    request("standingSet", { factionId = factionId, label = label })
    W.refresh()
end

-- A points button: the Standing feature's own admin command, then a fresh report.
function W.onAddPoints(_, button)
    local factionId = W.factionCombo and W.factionCombo:getOptionData(W.factionCombo.selected)
    local points = button and tonumber(button.points)
    if factionId == nil or points == nil then return end
    request("standingAdd", { factionId = factionId, points = points })
    W.refresh()
end

-- Clear opinions (A-Life 1.4): the picked faction's people go back to what A-Life thinks of you by default, then a fresh report.
function W.onClearOpinions()
    local factionId = W.factionCombo and W.factionCombo:getOptionData(W.factionCombo.selected)
    if factionId == nil then return end
    request("standingClearOpinions", { factionId = factionId })
    W.refresh()
end

-- Reset A-Life reputation (an admin, A-Life 1.4): asks first, then the command for the page's player (A-Life's own
-- reputation, faction standing and people's opinions; our standing stays) and a fresh report.
function W.onResetAlife()
    if W.report == nil or W.report.alifeReset ~= true then return false end
    local key = W.standingKey
    local who = key or J.playerKey(getSpecificPlayer(0)) or "?"
    W.confirm(J.t("IGUI_ALJ_Faction_ResetAlifeConfirm", tostring(who)), function()
        request("standingResetAlife", { key = key })
        Rp.people = {}   -- (every opinion changed: the open factions' lists come again with the report)
        W.refresh()
    end)
    return true
end

-- An admin's right-click on a person under an open faction (A-Life 1.4): Rp.personMenuRows at the mouse (opened on the
-- release, as the game's own menus are).
function W.onStandingRightClick(list, x, y)
    local row = W.rowAtY(list, y)
    local rows = Rp.personMenuRows(row, W.report)
    if rows == nil then return nil end
    return buildMenu(rows, function(pick) W.onPersonPick(row, pick) end)
end

-- A pick from the person menu: the command for that person and the page's player, then their faction's list again.
-- Forget asks first.
function W.onPersonPick(row, pick)
    if type(row) ~= "table" or row.uid == nil or type(pick) ~= "table" then return false end
    local function send()
        request("repPersonOpinion", { uid = row.uid, rank = pick.rank, forget = pick.forget == true or nil, key = W.standingKey })
        W.askRepPeople(row.factionId)
    end
    if pick.forget == true then W.confirm(J.t("IGUI_ALJ_Rep_PersonForgetConfirm", tostring(row.name or "?")), send) else send() end
    return true
end

-- Reset standing: asks first, then the Standing feature's command for the page's player and a fresh report.
function W.onResetStanding()
    local key = W.standingKey
    if key == nil then return end
    W.confirm(J.t("IGUI_ALJ_Faction_ResetStandingConfirm", key), function()
        request("standingReset", { key = key })
        W.refresh()
    end)
end

-- ---------------------------------------------------------------- the News section (FactionNews.lua)
-- "Show" and a button per kind (the one picked the primary button), then the feed by day in one list that scrolls (Nw.layout's rows,
-- each its own height). What came in since the player last opened News (W.newsSince, read when the section opens, before
-- it is all marked seen) stays marked new while the section shows.
W.newsFilter = "all"   -- the kind shown, kept across reports
W.newsSince = nil      -- the newest hour seen before News was opened (nil: never opened, everything is new)

-- The section's controls (W.build): the kind buttons and the feed.
function W.buildNews(m, w, inner)
    local panel = W.sectionPanel("news", function(el) Nw.draw(el, W) end)
    W.newsPanel = panel
    local lay = Nw.layout(m, w, inner, Nw.model(W.report, W.newsFilter, W.newsSince))
    W.newsLayout = lay
    W.newsButtons = {}
    for _, id in ipairs(Nw.filters) do
        local box = lay.filters[id]
        local btn = ISButton:new(box.x, box.y, box.w, box.h, Nw.categoryText(id), W, function() W.onNewsFilter(id) end)
        btn:initialise()
        btn.filter = id
        if not C15.tab(btn, id == W.newsFilter) then St.button(btn, id == W.newsFilter) end   -- (A-Life 1.5: its tabs)
        panel:addChild(btn)
        W.newsButtons[#W.newsButtons + 1] = btn
    end
    local list = ISScrollingListBox:new(lay.list.x, lay.list.y, lay.list.w, math.max(1, lay.list.h))
    list:initialise()
    list:instantiate()
    list.itemheight = lay.itemH
    list.font = UIFont.Small
    St.list(list)
    list.doDrawItem = function(self, y, item)
        local height = tonumber(item.height) or self.itemheight
        if (y + self:getYScroll() + height < 0) or (y + self:getYScroll() >= self.height) then return y + height end
        if type(item.item) == "table" then pcall(Nw.drawRow, self, y, item.item, self:getWidth() - F.scrollW, { lay = W.newsLayout, m = met() }) end
        return y + height
    end
    panel:addChild(list)
    W.news = list
end

-- The feed for the report and the kind picked (Nw.model / Nw.layout): its rows and their heights, the buttons placed.
function W.fillNews()
    if W.news == nil or W.area == nil then return end
    local model = Nw.model(W.report, W.newsFilter, W.newsSince, J.worldHours(), J.timeOfDay())
    local lay = Nw.layout(met(), W.area.w, W.area.h, model)
    W.newsModel, W.newsLayout = model, lay
    place(W.news, lay.list)
    for _, btn in ipairs(W.newsButtons or {}) do
        place(btn, lay.filters[btn.filter])
        if not C15.tab(btn, btn.filter == W.newsFilter) then St.button(btn, btn.filter == W.newsFilter) end
    end
    W.news.itemheight = lay.itemH
    W.news:clear()
    for _, row in ipairs(lay.rows) do
        local it = W.news:addItem(row.k, row)
        if type(it) == "table" then it.height = row.h end
    end
end

-- A kind button: the feed shows only that kind (Everything: all of it), from the top.
function W.onNewsFilter(id)
    if Nw.filterKeys[id] == nil then return false end
    W.newsFilter = id
    W.fillNews()
    J.call(W.news, "setYScroll", 0)
    return true
end

local function selected()
    local row = W.list and W.list.items and W.list.items[W.list.selected]
    return row and row.item or nil
end

-- ---------------------------------------------------------------- where are they?
-- Clicking someone outlines them in the world for a few seconds (if they're loaded near you); when they're not in
-- sight (not loaded, off screen, indoors or behind walls) a note says where they are and how far.
W.glow = { ms = 10000, color = { 1, 0.85, 0.2, 1 }, minAlpha = 0.05 }

local function findShell(uid)
    if uid == nil then return nil end
    local okCell, cell = pcall(getCell)
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local z = list:get(i)
        local _, data = J.call(z, "getModData")
        if type(data) == "table" and data.ProjectALifeUID == uid then return z end
    end
    return nil
end

W.findShell = findShell

local function outline(shell, on)
    local c = W.glow.color
    if not J.call(shell, "setOutlineHighlight", 0, on) then J.call(shell, "setOutlineHighlight", on) end
    if on and not J.call(shell, "setOutlineHighlightCol", 0, c[1], c[2], c[3], c[4]) then
        J.call(shell, "setOutlineHighlightCol", c[1], c[2], c[3], c[4])
    end
end

-- The game draws an outline only while it draws the character: on screen and seen by you (alpha 0 inside a building
-- you're outside of, or behind walls). Residents wake at home now, so a loaded body is often out of sight.
function W.inSight(shell)
    local _, onScreen = J.call(shell, "isOnScreen")
    local _, alpha = J.call(shell, "getAlpha", 0)
    return onScreen == true and (tonumber(alpha) or 0) > W.glow.minAlpha
end

-- W.shown: what the last click showed ({ outline, inSight, note }: the halo note's text or nil), for the scenario test.
-- The where line also goes in the window's own strip: the window sits over the middle of the screen, where you and
-- anyone near you stand, and the game draws both the outline and the halo note under it.
function W.highlight(p)
    if W.glowing then outline(W.glowing.shell, false) W.glowing = nil end
    W.shown = nil
    if p == nil or p.away then return end
    local shell = findShell(p.uid)
    local player = getSpecificPlayer(0)
    local x, y = p.x, p.y
    local seen = false
    if shell ~= nil then
        outline(shell, true)
        W.glowing = { shell = shell, untilMs = J.nowMs() + W.glow.ms }
        seen = W.inSight(shell)
        local _, sx = J.call(shell, "getX")   -- (the note says where the body really is)
        local _, sy = J.call(shell, "getY")
        if tonumber(sx) and tonumber(sy) then x, y = math.floor(sx), math.floor(sy) end
    end
    W.shown = { outline = shell ~= nil, inSight = seen }
    if tonumber(x) and tonumber(y) and player then
        local dx, dy = x - player:getX(), y - player:getY()
        local text = J.t("IGUI_ALJ_Faction_WhereIs", tostring(p.name), x, y, math.floor(math.sqrt(dx * dx + dy * dy)))
        if W.report then W.report.note, W.report.noteBad = text, false end
        if not seen then
            J.call(player, "setHaloNote", text, 220, 210, 120, 300)
            W.shown.note = text
        end
    end
end

-- Keep the outline on until time's up: the game clears it after every frame it draws. From each tick and from the
-- window's own frame (UI render time, which the game honours, and which still runs while the game is paused: no OnTick).
function W.keepGlow()
    local g = W.glowing
    if g == nil then return end
    if J.nowMs() >= g.untilMs then outline(g.shell, false) W.glowing = nil else outline(g.shell, true) end
end

function W.onPersonClick()
    W.updateButtons()
    W.showPerson()
    W.highlight(selected())
end

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() W.keepGlow() end)
end
-- (every frame, paused or not: the menus open while the game is paused too)
if Events ~= nil and Events.OnPostUIDraw then
    Events.OnPostUIDraw.Add(function() W.raiseTick() end)
end

-- After the selection or the report changed: Apply / Undo follow the base the People section acts on. (The sheet's
-- rows and the Actions menu grey what can't be done for the person shown: FactionPeople.lua.)
function W.updateButtons()
    W.updateDraftButtons()
end

-- ---------------------------------------------------------------- the sheet's menus (FactionPeople.lua)
-- A detail row's click: the menu its old button opened, for the person shown.
W.rowMenus = { weapon = "onWeapon", clothes = "onClothes", room = "onRoom", train = "onTrain", post = "onPost", job = "onJob", shift = "onShift" }
function W.rowMenu(action)
    local p = selected()
    if p == nil then return nil end
    if action == "role" then return W.roleMenu(p.uid) end
    local name = W.rowMenus[action]
    if name == nil then return nil end
    local menu = W[name]()
    if menu ~= nil then W.raiseLater(menu) end
    return menu
end

-- The Actions button: everything else for the person shown (P.actionRows), each pick run for them by uid.
function W.actionsMenu()
    local p = selected()
    if p == nil then return nil end
    local rows = P.actionRows(p, W.baseById and W.baseById[p.baseId] or nil, W.report)
    if rows == nil then return nil end
    local uid = p.uid
    return buildMenu(rows, function(pick) W.runAction(uid, pick) end)
end

-- A menu of Actions rows (P.actionRows, or one row's sub-rows) at the mouse, each pick run for uid (the journal's Orders).
function W.pickMenu(rows, uid)
    if type(rows) ~= "table" or uid == nil then return nil end
    return buildMenu(rows, function(pick) W.runAction(uid, pick) end)
end

-- Run an Actions pick for uid (selected again first: a pulse may have moved the list since the menu opened).
function W.runAction(uid, pick)
    local at = W.rowOf(uid)
    if at == nil or type(pick) ~= "table" then return false end
    W.list.selected = at
    if pick.op == "mission" then W.onMission(pick.kind, pick.size)
    elseif pick.op == "recall" then W.onRecall()
    elseif pick.op == "routine" then W.onRoutine(pick.kind, pick.size)
    elseif pick.op == "move" then W.onMove(pick.baseId)
    elseif pick.op == "schedule" then W.openSchedule(uid)
    elseif pick.op == "leave" then W.onLeave()
    elseif pick.op == "bringHome" then W.onBringHome()
    elseif pick.lock ~= nil then W.setLock(uid, pick.lock == true)
    elseif pick.clear then W.clearRow(uid)
    elseif pick.preset ~= nil then W.preset(uid, pick.preset, pick.job)
    else return false end
    return true
end

-- A little menu of choices at the mouse: rows of { label, fn } (fn nil: a greyed-out note).
function W.choices(rows)
    local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
    for _, row in ipairs(rows) do
        local option = menu:addOption(row[1], nil, row[2])
        if row[2] == nil then option.notAvailable = true end
        if row[3] then tooltip(option, row[3]) end
    end
    return menu
end

function W.onPost()
    local p = selected()
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or b == nil then return end
    local rows = { { J.t("IGUI_ALJ_Faction_AnyPost") .. (p.pin == nil and J.t("IGUI_ALJ_Faction_Now") or ""), function() request("factionAction", { op = "pin", uid = p.uid }) end } }
    for i = 1, tonumber(b.posts) or 0 do
        local label = type(b.postLabels) == "table" and J.shown(b.postLabels[i]) or J.t("IGUI_ALJ_Faction_GuardPostN", i)
        rows[#rows + 1] = { label .. (p.pin == i and J.t("IGUI_ALJ_Faction_Now") or ""), function()
            request("factionAction", { op = "pin", uid = p.uid, post = i }) end }
    end
    if (tonumber(b.posts) or 0) == 0 then rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_NoPosts") } end
    return W.choices(rows)
end

-- " (.308 Rounds: 140 rds)" after a gun in the Weapon... menu: the rounds of its calibre in the base's stores ("?" not
-- counted yet); "" for a melee weapon, or a calibre the base's card has no row for.
function W.gunRounds(b, wpn)
    if wpn.kind ~= "gun" or J.GiftWorth == nil then return "" end
    local ammo = J.GiftWorth.ammoOf(wpn.t)
    local row = ammo and F.calRow(b, ammo.key) or nil
    if row == nil or (tonumber(b.ammoStores) or 0) == 0 then return "" end
    return J.t("IGUI_ALJ_Faction_InStoreRounds", F.itemName(row.t, row.name), row.stores ~= nil and tostring(row.stores) or "?")
end

function W.onWeapon()
    local p = selected()
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or b == nil then return end
    if (b.weaponStores or 0) == 0 and b.quartersStores ~= true then
        return W.choices({ { J.t("IGUI_ALJ_Faction_NoWeaponStore", tostring(b.name)) },
            { J.t("IGUI_ALJ_Faction_NoWeaponStoreHow") } })
    end
    local rows = { { J.t("IGUI_ALJ_Faction_BestInStore") .. (p.loadout == nil and J.t("IGUI_ALJ_Faction_Now") or ""), function() request("factionAction", { op = "arm", uid = p.uid }) end } }
    local stock = type(b.stock) == "table" and b.stock or nil
    for _, wpn in ipairs(stock and stock.weapons or {}) do
        rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_InStore", tostring(wpn.name), tonumber(wpn.n) or 0, p.loadout == wpn.t and J.t("IGUI_ALJ_Faction_Now") or "")
            .. W.gunRounds(b, wpn),
            function() request("factionAction", { op = "arm", uid = p.uid, weapon = wpn.t }) end }
    end
    if stock == nil then rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_StoreUnchecked") }
    elseif #stock.weapons == 0 then rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_StoreEmpty") } end
    return W.choices(rows)
end

-- Clothes from the base's Clothing store, by body slot (FactionPeople.lua P.clothesMenu; Residents/Dress.lua).
function W.onClothes()
    local p = selected()
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or b == nil then return end
    local rows = P.clothesMenu(p, b)
    if rows == nil then return end
    return buildMenu(rows, function(pick) request("factionAction", pick) end)
end

-- Which quarters area (room or building) they sleep in. A full one can't be picked.
function W.onRoom()
    local p = selected()
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or b == nil then return end
    local rows = { { J.t("IGUI_ALJ_Faction_AnyRoom"), function() request("factionAction", { op = "room", uid = p.uid }) end } }
    for _, room in ipairs(type(b.rooms) == "table" and b.rooms or {}) do
        local here = p.room == room.id
        local full = not here and (room.people or 0) >= (room.beds or 0)
        rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_RoomUse", tostring(room.name), room.people or 0, room.beds or 0) .. (here and J.t("IGUI_ALJ_Faction_Now") or "")
            .. (full and J.t("IGUI_ALJ_Faction_RoomFullSuffix") or ""),
            not full and function() request("factionAction", { op = "room", uid = p.uid, room = room.id }) end or nil }
    end
    if #(b.rooms or {}) == 0 then rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_NoQuarters") } end
    return W.choices(rows)
end

function W.onJob()
    local p = selected()
    local r = W.report
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or r == nil or b == nil then return end
    -- (the jobs that can run here: the report's jobsOk, else the materials store as before)
    local function runs(id)
        if type(b.jobsOk) == "table" then return b.jobsOk[id] == true end
        return b.materialStore == true
    end
    local any = false
    for _, job in ipairs(r.jobs or {}) do if runs(job.id) then any = true end end
    if not any then
        return W.choices({ { J.t("IGUI_ALJ_Faction_NoMaterialsStore", tostring(b.name)) },
            { J.t("IGUI_ALJ_Faction_NoMaterialsStoreHow") } })
    end
    local rows = { { J.t("IGUI_ALJ_Faction_GuardDuty") .. (p.job == nil and J.t("IGUI_ALJ_Faction_Now") or ""), function() request("factionAction", { op = "job", uid = p.uid }) end } }
    for _, job in ipairs(r.jobs or {}) do
        if runs(job.id) then rows[#rows + 1] = { (J.shown(job.name) or "") .. (p.job == job.id and J.t("IGUI_ALJ_Faction_Now") or ""), function()
            request("factionAction", { op = "job", uid = p.uid, job = job.id }) end, J.FactionCards and J.FactionCards.jobTip(b, job) or J.shown(job.help) } end
    end
    return W.choices(rows)
end

-- ---------------------------------------------------------------- watches (clock watches: Residents/Shifts.lua)
-- "Day 06-14" (the hours as the watch's own, so a 12-hour day reads 06-18).
function W.watchLabel(w)
    return J.t("IGUI_ALJ_Faction_ShiftWatch", J.t(w.nameKey), string.format("%02d", tonumber(w.from) or 0), string.format("%02d", tonumber(w.to) or 0))
end

-- "People on each watch, for 3 post(s): Day 2, Evening 1, Night 3".
function W.coverageLine(shifts)
    if type(shifts) ~= "table" or type(shifts.watches) ~= "table" then return nil end
    local parts = {}
    for _, w in ipairs(shifts.watches) do
        parts[#parts + 1] = J.t("IGUI_ALJ_Faction_ShiftCount", J.t(w.nameKey), tonumber(w.people) or 0)
    end
    return J.t("IGUI_ALJ_Faction_ShiftCoverage", table.concat(parts, ", "), tonumber(shifts.posts) or 0)
end

-- Their watch: auto (dealt one) or a watch of their own, with the coverage on top.
function W.onShift()
    local p = selected()
    local b = p and W.baseById and W.baseById[p.baseId]
    if p == nil or b == nil then return end
    local shifts = type(b.shifts) == "table" and b.shifts or nil
    local rows = {}
    local cover = W.coverageLine(shifts)
    if cover then rows[#rows + 1] = { cover } end
    if shifts and not shifts.clock then
        rows[#rows + 1] = { J.t((shifts.posts or 0) == 0 and "IGUI_ALJ_Faction_ShiftNoPosts" or "IGUI_ALJ_Faction_ShiftOff") }
    end
    local dealt
    for _, w in ipairs(shifts and shifts.watches or {}) do if w.id == p.watch then dealt = w end end
    rows[#rows + 1] = { J.t("IGUI_ALJ_Faction_ShiftAuto") .. (dealt and J.t("IGUI_ALJ_Faction_ShiftDealt", J.t(dealt.nameKey)) or "")
        .. ((p.shift == nil or p.shift == "auto") and J.t("IGUI_ALJ_Faction_Now") or ""),
        function() request("factionAction", { op = "shift", uid = p.uid, shift = "auto" }) end, J.t("IGUI_ALJ_Faction_ShiftAutoTip") }
    for _, w in ipairs(shifts and shifts.watches or {}) do
        rows[#rows + 1] = { W.watchLabel(w) .. (p.shift == w.id and J.t("IGUI_ALJ_Faction_Now") or ""),
            function() request("factionAction", { op = "shift", uid = p.uid, shift = w.id }) end }
    end
    return W.choices(rows)
end

-- On the schedule "Train..." asks which shift a locked row trains in (docs/schedule.md §2.11; the server's Manage.trainPlace
-- puts an auto row's Train shift where the assigner says, and gives someone with no row the simple row): the shifts of
-- their row that aren't Sleep, { { id, label } } - "Day (06-14) (now Guard)" - or nil when nothing is asked (a tiredness
-- world, an auto row, no row).
function W.trainShiftRows(p, b)
    local shifts = type(b) == "table" and type(b.shifts) == "table" and b.shifts or nil
    if shifts == nil or shifts.clock ~= true or p.locked ~= true or type(p.roster) ~= "table" then return nil end
    local out = {}
    for _, w in ipairs(shifts.watches or {}) do
        local c = p.roster[w.id]
        local k = type(c) == "table" and c.k or nil
        if k ~= "sleep" then
            out[#out + 1] = { id = w.id, label = J.t("IGUI_ALJ_Faction_TrainInShift", W.watchLabel(w), J.t("IGUI_ALJ_Roster_Kind_" .. tostring(k or "free"))) }
        end
    end
    return out
end

function W.onTrain()
    local p = selected()
    local r = W.report
    if p == nil or r == nil then return end
    local b = W.baseById and W.baseById[p.baseId] or nil
    local t = r.training or { cost = 3, days = 5, teacherDays = 3 }
    local ask = (not p.training) and W.trainShiftRows(p, b) or nil
    local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
    if p.training then
        menu:addOption(J.t("IGUI_ALJ_Faction_StopTraining"), nil, function() request("factionAction", { op = "train", uid = p.uid }) end)
    end
    for _, sp in ipairs(r.specialties or {}) do
        if sp.id ~= p.specialty then
            local label = sp.short and J.t("IGUI_ALJ_Faction_TrainAsShort", J.shown(sp.name), J.shown(sp.short)) or J.t("IGUI_ALJ_Faction_TrainAs", J.shown(sp.name))
            local tip = J.t("IGUI_ALJ_Faction_TrainTip", J.shown(sp.summary or sp.name), t.days, t.teacherDays, t.cost)
            if ask ~= nil and #ask > 0 then
                -- (the shift in the same menu: nobody pays and then never trains, §2.11)
                local option = menu:addOption(label)
                local sub = ISContextMenu:getNew(menu)
                menu:addSubMenu(option, sub)
                sub:addOption(J.t("IGUI_ALJ_Faction_TrainWhichShift")).notAvailable = true
                for _, row in ipairs(ask) do
                    sub:addOption(row.label, nil, function() request("factionAction", { op = "train", uid = p.uid, conduct = sp.id, shift = row.id }) end)
                end
                tooltip(option, tip)
            else
                tooltip(menu:addOption(label, nil, function() request("factionAction", { op = "train", uid = p.uid, conduct = sp.id }) end), tip)
            end
        end
    end
    return menu
end

function W.onLeave()
    local p = selected()
    if p == nil or p.away then return end
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 60, 350, 120,
        J.t("IGUI_ALJ_Faction_LeaveConfirm", tostring(p.name)), true, nil,
        function(_, button) if button.internal == "YES" then request("factionAction", { op = "leave", uid = p.uid }) end end)
    dialog:initialise()
    dialog:addToUIManager()
end

-- Bring them home (Lost.lua): asks first; the server answers with a note either way.
function W.onBringHome()
    local p = selected()
    if p == nil or p.away then return false end
    local uid = p.uid
    W.confirm(J.t("IGUI_ALJ_Faction_BringHomeConfirm", tostring(p.name)), function() request("factionAction", { op = "bringHome", uid = uid }) end)
    return true
end

function W.onMove(baseId)
    local p = selected()
    if p and baseId then request("factionAction", { op = "move", uid = p.uid, baseId = baseId }) end
end

-- The selected person plus up to (party - 1) others free at the same base, in the report's order (not the list's: a
-- filter may hide them).
function W.party(p, size)
    local uids = { p.uid }
    local base = W.baseById and W.baseById[p.baseId] or nil
    for _, o in ipairs(base and type(base.people) == "table" and base.people or {}) do
        if #uids >= (size or 1) then break end
        if o.uid ~= p.uid and not o.away and o.missionId == nil and o.training == nil then
            uids[#uids + 1] = o.uid
        end
    end
    return uids
end

-- Send them on a mission of that kind with up to (size - 1) others (the hunt, the trade and the area patrol ask for
-- their target first).
function W.onMission(kind, size)
    local p = selected()
    if not (p and not p.away and p.missionId == nil and kind) then return end
    return W.sendMission(kind, W.party(p, tonumber(size) or 1), p.baseId)
end

-- Send these people (from baseId) on a mission of that kind: a hunt asks which crew, a trade which post and what for, an
-- area patrol for the area drawn; the rest go at once. Returns the menu it opened, or true.
function W.sendMission(kind, uids, baseId)
    if kind == nil or type(uids) ~= "table" or #uids == 0 then return nil end
    local r = W.report or {}
    if kind == "hunt" then
        local rows = {}
        for _, crew in ipairs(r.grudges or {}) do
            rows[#rows + 1] = { string.format("%s (%s, %d)", tostring(crew.name), tostring(crew.faction), tonumber(crew.count) or 0), function()
                request("missionStart", { kind = "hunt", uids = uids, target = crew.id }) end,
                J.t("IGUI_ALJ_Faction_HuntTip") }
        end
        if #rows == 0 then rows[1] = { J.t("IGUI_ALJ_Faction_NoGrudges") } end
        return W.choices(rows)
    elseif kind == "trade" then
        local b = W.baseById and W.baseById[baseId]
        local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
        local posts = b and b.tradePosts or {}
        if #posts == 0 then menu:addOption(J.t("IGUI_ALJ_Faction_NoTradePosts")).notAvailable = true end
        for _, post in ipairs(posts) do
            local option = menu:addOption(J.t("IGUI_ALJ_Faction_TradePost", tostring(post.name), Rp.labelText(post.label), tonumber(post.distance) or 0))
            local sub = ISContextMenu:getNew(menu)
            menu:addSubMenu(option, sub)
            local cost = r.tradeCost or 10
            for _, goods in ipairs({ { "ammo", "IGUI_ALJ_Faction_Goods_Ammo" }, { "gun", "IGUI_ALJ_Faction_Goods_Gun" }, { "goodwill", "IGUI_ALJ_Faction_Goods_Goodwill" } }) do
                sub:addOption(J.t("IGUI_ALJ_Faction_GoodsFor", J.t(goods[2]), cost), nil, function()
                    request("missionStart", { kind = "trade", uids = uids, siteId = post.siteId, goods = goods[1] }) end)
            end
        end
        return menu
    elseif kind == "patrolArea" then
        local player = getSpecificPlayer(0)
        if player and J.BaseSelectTool then
            J.BaseSelectTool.open(player, "patrol", nil, function(_, rect)
                request("missionStart", { kind = "patrolArea", uids = uids, area = rect })
            end)
        end
        return true
    end
    request("missionStart", { kind = kind, uids = uids })
    return true
end

function W.onRecall()
    local p = selected()
    if p and p.missionId then request("missionRecall", { id = p.missionId, uid = p.uid }) end
end

-- ---------------------------------------------------------------- routines

-- Under option: Night / Morning / Afternoon / Evening, each with its six hours; picking one calls onPick(hour).
function W.hourMenu(menu, option, onPick)
    local blocks = ISContextMenu:getNew(menu)
    menu:addSubMenu(option, blocks)
    for _, b in ipairs(W.hourBlocks) do
        local blockOption = blocks:addOption(J.t(b[1], string.format("%02d", b[2]), string.format("%02d", b[2] + 5)))
        local hours = ISContextMenu:getNew(blocks)
        blocks:addSubMenu(blockOption, hours)
        for h = b[2], b[2] + 5 do
            hours:addOption(string.format("%02d:00", h), nil, function() onPick(h) end)
        end
    end
    return blocks
end

-- Every day...: the mission picked (and how many) at an hour, every 1-3 days; or a clean-up duty for the selected
-- person (kind nil: that alone, the Actions menu's Clean-up duty...). The server picks the rest of the party when it runs; the selected person goes first if they're free.
function W.onRoutine(kind, size)
    return W.routineMenu(kind, selected(), size)
end

-- The routine menu for p going first (the Actions menu's Every day..., Missions' Send with Every day ticked).
function W.routineMenu(kind, p, size)
    local r = W.report or {}
    if p == nil or p.away then return end
    if r.routinesOn == false then return W.choices({ { J.t("IGUI_ALJ_Routine_Off") } }) end
    size = tonumber(size) or 1
    local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
    local function send(args)
        args.op, args.uid = "add", p.uid
        args.party = args.party or size
        request("residentRoutine", args)
    end
    local who = size == 1 and J.t("IGUI_ALJ_Routine_OnePerson", tostring(p.name)) or J.t("IGUI_ALJ_Routine_People", size)
    if kind == "scavenge" or kind == "patrol" then
        for every, key in ipairs(W.everyKeys) do
            local option = menu:addOption(J.t(key, W.routineKindName(kind), who))
            W.hourMenu(menu, option, function(hour) send({ kind = kind, hour = hour, every = every }) end)
        end
    elseif kind == "patrolArea" then
        for _, hours in ipairs({ 4, 8, 12 }) do
            local option = menu:addOption(J.t("IGUI_ALJ_Routine_MenuArea", hours, who))
            W.hourMenu(menu, option, function(hour)
                local player = getSpecificPlayer(0)
                if player and J.BaseSelectTool then
                    J.BaseSelectTool.open(player, "patrol", nil, function(_, rect)
                        send({ kind = "patrolArea", hour = hour, every = 1, hours = hours, area = rect })
                    end)
                end
            end)
        end
    elseif kind ~= nil then   -- escort, hunt, trade: each needs you there or a target picked at the time
        local names = { escort = "IGUI_ALJ_Faction_Mission_Escort", hunt = "IGUI_ALJ_Faction_Mission_Hunt", trade = "IGUI_ALJ_Faction_Mission_Trade" }
        local option = menu:addOption(J.t("IGUI_ALJ_Routine_MenuNotThis", names[kind] and J.t(names[kind]) or tostring(kind)))
        option.notAvailable = true
        tooltip(option, J.t("IGUI_ALJ_Routine_MenuNotThisTip"))
    end
    local cleanup = menu:addOption(J.t("IGUI_ALJ_Routine_MenuCleanup", tostring(p.name)))
    if J.opt("Residents_ClearBodies", true) ~= true then
        cleanup.notAvailable = true
        tooltip(cleanup, J.t("IGUI_ALJ_Routine_WhyCleanupOff"))
    else
        tooltip(cleanup, J.t("IGUI_ALJ_Routine_MenuCleanupTip"))
        W.hourMenu(menu, cleanup, function(hour) send({ kind = "cleanup", hour = hour, every = 1, party = 1 }) end)
    end
    local here = 0
    for _, rt in ipairs(r.routines or {}) do if rt.baseId == p.baseId then here = here + 1 end end
    menu:addOption(J.t("IGUI_ALJ_Routine_MenuFooter", here, tonumber(r.routineMax) or 6)).notAvailable = true
    return menu
end

-- Clicking a routine on the Missions section: run it now, pause or resume it, or stop it.
function W.onMissionRow()
    local row = W.missions and W.missions.items and W.missions.items[W.missions.selected]
    local it = row and row.item
    if type(it) ~= "table" or it.k ~= "routine" then return nil end
    local m = it.row.r
    local function op(name) return function() request("residentRoutine", { op = name, id = m.id }) end end
    local rows = { { J.t("IGUI_ALJ_Routine_RunNow"), op("run") } }
    if m.paused then rows[#rows + 1] = { J.t("IGUI_ALJ_Routine_Resume"), op("resume") }
    else rows[#rows + 1] = { J.t("IGUI_ALJ_Routine_Pause"), op("pause") } end
    rows[#rows + 1] = { J.t("IGUI_ALJ_Routine_Stop"), op("stop") }
    local menu = W.choices(rows)
    W.raiseLater(menu)   -- (opened by a click in this window)
    return menu
end

-- ---------------------------------------------------------------- menu + replies
function W.fill(playerNum, context)
    local player = getSpecificPlayer(playerNum)
    if player == nil or not (J.enabled("residents") or J.enabled("standing")) then return end
    local faction = J.BaseAreas and J.BaseAreas.factionName(player)
    context:addOption(faction and J.t("ContextMenu_ALJ_Faction_Open", faction) or J.t("ContextMenu_ALJ_Faction_MyPeople"), player, W.open)
end

-- A report reaching the client (the server's reply, or the same call in single player). If the window fails to build or
-- fill with it, the error goes to the log and the player is told: an open window keeps what it shows and gets the notice
-- in its note strip; a closed one opens on an empty report carrying the notice; if even that fails, the notice shows over
-- the player's head. A click on My people never ends in nothing.
W.loadFailedKey = "IGUI_ALJ_Faction_LoadFailed"
function W.receive(report)
    local asked = W.openAsked
    local _, wasOpen = J.call(W.window, "isVisible")
    local ok, err = pcall(W.show, report)
    if ok then return true end
    J.log("faction window failed: " .. tostring(err))
    if wasOpen == true and W.window ~= nil and type(W.report) == "table" then
        W.report.note, W.report.noteBad = W.loadFailedKey, true
        return false
    end
    if W.window ~= nil then
        J.call(W.window, "setVisible", false)
        W.dropWindow(W.window)
        W.window = nil
    end
    local scope = type(report) == "table" and type(report.scope) == "table" and report.scope or { kind = "player", name = "?" }
    W.openAsked = asked
    local okEmpty, errEmpty = pcall(W.show, { scope = scope, bases = {}, standing = {}, warnings = {}, missions = {}, people = 0,
        loadFailed = true })
    if okEmpty then return false end
    J.log("faction window failed: (empty) " .. tostring(errEmpty))
    W.openAsked = nil
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    J.call(player, "setHaloNote", J.t(W.loadFailedKey), 230, 120, 90, 400)
    return false
end

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module == J.MODULE and command == "factionReport" then
            W.receive(args)
        elseif module == J.MODULE and command == "factionPulse" then
            local ok, err = pcall(W.pulse, args)
            if not ok then J.log("faction window pulse failed: " .. tostring(err)) end
        elseif module == J.MODULE and command == "repPeople" then
            local ok, err = pcall(W.repPeople, args)
            if not ok then J.log("faction window people failed: " .. tostring(err)) end
        end
    end)
end

J.Menu.provide(20, function(ctx)
    local parent = ctx.menu
    if parent then W.fill(ctx.playerNum, parent) end
end)

-- The window's size, its minimum, moving and resizing (FactionFrame.lua), and the Bases section (FactionBasesSection.lua):
-- they add to W.
require "ProjectALifeJimmy/Features/Residents/FactionFrame"
require "ProjectALifeJimmy/Features/Residents/FactionBasesSection"

return W
