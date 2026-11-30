-- My people's Bases section (docs/base-manager.md, docs/ui-rework.md): the Bases window that was, inside this window.
-- The BaseAreas feature builds the section (BaseAreas/Manager.lua: the base list, the header with Base..., the Plan tab's
-- toolbar, plan and parts) in the panel this hands it through the "basesSection" event; this window draws the Overview
-- tab's counts (FactionBases.lua: tiles, stores, ammo by calibre, notes) for the base and in the box the manager sends
-- with "basesView". Features never call each other: everything goes through events.
--   basesSection  (this -> BaseAreas) build the section in this panel, w x h; ask.mounted when it did
--   basesView     (BaseAreas -> this) { baseId, tab, box }: what the Overview shows and where
--   basesShow     (this -> BaseAreas) { baseId, tab }: Home's links open a base on a tab
--   basesFit      (this -> BaseAreas) { w, h } -> fit, problems, overview: for this window's fit and minimum size
--   baseInfo      (BaseAreas -> this) what the last report knows about a base (people, who stands each post, beds)
--   basesPlacing  (BaseAreas -> this) a placing tool opened: this window hides (ask.hid)
--   basesPlaced   (BaseAreas -> this) it closed: this window comes back on Bases (or opens on Bases if it wasn't open)
--   basesEdited   (BaseAreas -> this) a base edit was sent: a fresh report once the frame's edits are out (W.reportTick)
--   openBasesManager (anyone -> this) right-click > Bases > Base manager and the like: open on Bases
-- With bases unused (nobody builds the section) it shows "Base", a select and the counts, as before the merge.

require "ISUI/ISScrollingListBox"
require "ISUI/ISComboBox"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionBases"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local Bs = J.FactionBases
local P = J.FactionPeople
local St = J.FactionStyle

local W = J.FactionWindow or {}   -- (loaded before FactionWindow.lua: alphabetical order)
J.FactionWindow = W

W.basesBase = nil   -- with bases unused: the base the select shows (its id); nil: the report's first
W.basesView = nil   -- the Bases section's Overview: { baseId, tab, box } (the "basesView" event)

local function met()
    if W.m == nil then W.m = F.metrics() end
    return W.m
end

local function request(command, args)
    local p = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if p == nil then return end
    J.Menu.run(p, command, args)
end

-- The counts' list (no border, no background, rows of their own heights) in a panel.
local function countsList(panel, box)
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
        if type(item.item) == "table" then pcall(Bs.drawRow, self, y, item.item, width, { lay = W.basesLayout, m = met() }) end
        return y + height
    end
    panel:addChild(list)
    return list
end

-- The section's controls (W.build): the Bases section built by the BaseAreas feature in this panel, and the Overview's
-- list (hidden until its tab shows); with bases unused, "Base", the select and the list.
function W.buildBases(m, w, inner)
    local panel = W.sectionPanel("bases", function(el) if not W.basesMounted then Bs.draw(el, W) end end)
    W.basesPanel = panel
    W.basesCombo, W.basesTop = nil, nil
    local ask = { panel = panel, w = w, h = inner, fresh = W.basesFresh == true }
    W.basesFresh = nil
    J.emit("basesSection", ask)
    W.basesMounted = ask.mounted == true
    if W.basesMounted then
        local view = W.basesView
        local box = view and view.box or { x = 0, y = 0, w = w, h = inner }
        W.basesLayout = Bs.listLayout(m, box, nil)
        W.basesList = countsList(panel, box)
        J.call(W.basesList, "setVisible", view ~= nil and view.tab == "overview")
        return
    end
    local top = Bs.topRow(m, w, W.report)
    W.basesTop = top
    W.basesLayout = Bs.layout(m, w, inner, nil)
    W.basesCombo = ISComboBox:new(top.comboX, W.basesLayout.top.y, top.combo, m.btn, W, W.onBasesBase)
    W.basesCombo:initialise()
    St.combo(W.basesCombo)
    panel:addChild(W.basesCombo)
    W.basesList = countsList(panel, W.basesLayout.list)
end

-- The report's row for the base the counts are for (the Bases section's chosen base; with bases unused, the select's),
-- or nil.
function W.basesBaseRow()
    local r = W.report
    if r == nil or type(r.bases) ~= "table" then return nil end
    local want = W.basesMounted and (W.basesView and W.basesView.baseId) or W.basesBase
    for _, b in ipairs(r.bases) do if b.id == want then return b end end
    if W.basesMounted then return nil end
    return r.bases[1]
end

-- The counts for the base shown (Bs.listLayout: its rows and their heights), in the Overview's box (or under the select).
function W.fillBases()
    if W.basesList == nil or W.area == nil then return end
    local b = W.basesBaseRow()
    local lay
    if W.basesMounted then
        local view = W.basesView
        local box = view and view.box or { x = 0, y = 0, w = W.area.w, h = W.area.h }
        local model = b and Bs.model(b, W.report) or nil
        if model == nil and view ~= nil and view.baseId ~= nil then model = { emptyText = J.t("IGUI_ALJ_BaseManager_NoCounts") } end
        lay = Bs.listLayout(met(), box, model)
        J.call(W.basesList, "setVisible", view ~= nil and view.tab == "overview")
    else
        W.basesBase = b and b.id or nil
        lay = Bs.layout(met(), W.area.w, W.area.h, b and Bs.model(b, W.report) or nil)
        if W.basesCombo ~= nil then
            for i, o in ipairs(W.basesCombo.options or {}) do if o.data == W.basesBase then W.basesCombo.selected = i end end
        end
    end
    W.basesLayout = lay
    W.place(W.basesList, lay.list)   -- (the base's own layout can go compact: the list starts higher and is taller)
    W.basesList.itemheight = lay.rowH
    W.basesList:clear()
    for _, row in ipairs(lay.rows) do
        local it = W.basesList:addItem(row.k, row)
        if type(it) == "table" then it.height = row.h end
    end
end

-- The select's bases from the report (bases unused): the one shown before when it is still there, else the first.
function W.fillBasesCombo(report)
    if W.basesCombo == nil then return end
    W.basesCombo:clear()
    W.basesCombo.selected = 1
    for i, b in ipairs(report.bases) do
        W.basesCombo:addOptionWithData(b.name, b.id)
        if b.id == W.basesBase then W.basesCombo.selected = i end
    end
end

-- The select picked a base (bases unused): the counts for it, from the top.
function W.onBasesBase()
    if W.basesCombo == nil then return end
    local id = W.basesCombo:getOptionData(W.basesCombo.selected)
    if id ~= nil then W.basesBase = id end
    W.fillBases()
    J.call(W.basesList, "setYScroll", 0)
end

-- The Bases section says what its Overview shows and where (the "basesView" event): the counts follow, from the top
-- when the base changed.
function W.onBasesView(view)
    if type(view) ~= "table" then return end
    local before = W.basesView and W.basesView.baseId
    W.basesView = view
    if W.basesList == nil or not W.basesMounted then return end
    W.fillBases()
    if view.baseId ~= before then J.call(W.basesList, "setYScroll", 0) end
end

-- A base on the Bases section (Home's "Open stores" / "Open base"): its Overview (tab, else Overview), from the top.
function W.openBase(baseId, tab)
    if W.sections == nil or W.basesList == nil then return end
    if W.basesMounted then
        J.emit("basesShow", { baseId = baseId, tab = tab or "overview" })
    elseif W.baseById ~= nil and W.baseById[baseId] ~= nil then
        W.basesBase = baseId
    end
    W.fillBases()
    J.call(W.basesList, "setYScroll", 0)
    W.showSection("bases")
end

-- Open the window on a section (right-click > Bases > Base manager, the "openBasesManager" event): showing, it goes to
-- that section and comes to the top; hidden for a placing tool, it comes back there when the tool closes; closed, it
-- opens there once the report comes.
function W.openOn(id)
    local win = W.window
    local _, visible = J.call(win, "isVisible")
    if win ~= nil and win.jimmyEmbedded == true and W.hiddenForPlacing == nil then   -- (in A-Life 1.5's Journal: it opens on our tab)
        W.openSection = id
        W.open()
        return true
    end
    if win ~= nil and visible == true then
        W.showSection(id)
        J.call(win, "bringToTop")
        return true
    end
    if W.hiddenForPlacing ~= nil and win ~= nil then
        W.hiddenForPlacing.section = id
        return true
    end
    W.openSection = id
    W.open()
    return true
end

function W.openOnBases() return W.openOn("bases") end
J.on("openBasesManager", W.openOnBases)

-- A placing tool from the Bases section opened (the "basesPlacing" event): the window hides while you click in the world
-- (ask.hid: the bar then says Esc or Done brings it back), remembering it should come back on Bases.
function W.onBasesPlacing(ask)
    local win = W.window
    local _, visible = J.call(win, "isVisible")
    if win == nil or visible ~= true or W.hiddenForPlacing ~= nil then return false end
    W.hiddenForPlacing = { section = "bases" }
    W.openAsked = nil   -- (a request left from before isn't the player opening this now)
    P.releasePortrait()
    J.call(W.topWindow(), "setVisible", false)   -- (in the journal: the journal goes)
    if type(ask) == "table" then ask.hid = true end
    return true
end

-- The tool closed (Done, Esc, a right-click; the "basesPlaced" event): the window comes back on Bases with a fresh report
-- on the next tick (the bases may have changed); one that wasn't open (New base asked from elsewhere) opens on Bases.
function W.onBasesPlaced()
    local hidden = W.hiddenForPlacing
    W.hiddenForPlacing = nil
    local win = W.window
    if hidden ~= nil and win ~= nil and win.jimmyEmbedded == true then
        -- (in A-Life 1.5's Journal: back in the journal that was hidden; one closed meanwhile - J pressed while placing -
        -- or replaced by another: My people opens again on that section)
        local JS = J.JournalSize
        local M = JS and JS.missions() or nil
        if W.embedded == nil or M == nil or W.embedded ~= M.journal then
            W.openSection = hidden.section or "bases"
            W.open()
            W.reportDue = true
            return true
        end
    end
    if hidden ~= nil and win ~= nil then
        J.call(W.topWindow(), "setVisible", true)
        W.showSection(hidden.section or "bases")
        W.reportDue = true   -- (on the next tick: a one-click tool sends its edit after it closes)
        return true
    end
    local _, visible = J.call(win, "isVisible")
    if win ~= nil and visible == true then return false end
    return W.openOn("bases")
end

-- A base edit was sent (the "basesEdited" event: the section's menus and tools, the right-click menus): My people's
-- counts, beds and schedule come from its report, so it asks for a fresh one on the next tick (W.reportTick), once
-- for every edit sent in between, and after them (a one-click tool closes, which brings the window back, before it
-- sends its edit).
function W.onBasesEdited() W.reportDue = true end

-- The fresh report asked for by an edit or a tool closing (W.reportDue), on the next tick, paused or not: only while the
-- window shows, is hidden for a placing tool, or is about to open (W.open's report not back yet). A closed window stays
-- closed (a report shows the window when it isn't).
function W.reportTick()
    if not W.reportDue then return false end
    W.reportDue = nil
    local _, visible = J.call(W.window, "isVisible")
    if not (visible == true or W.hiddenForPlacing ~= nil or W.openAsked == true) then return false end
    request("factionReport")
    return true
end

J.on("basesEdited", W.onBasesEdited)
if Events ~= nil and Events.OnTickEvenPaused then Events.OnTickEvenPaused.Add(function() pcall(W.reportTick) end) end

J.on("basesView", W.onBasesView)
J.on("basesPlacing", W.onBasesPlacing)
J.on("basesPlaced", W.onBasesPlaced)

-- The Bases section asks what the last report knows about a base (the "baseInfo" event): how many people live there,
-- who stands each post in the shift on now (by the post's tile, "x,y,z", as the report's postTiles have it: post numbers
-- move when one is removed; false: nobody; none where the schedule doesn't run), and the beds of each quarters area. The
-- shift is the one on by the clock when the report's is from before a shift edge (F.shiftNow), its planned cover then.
-- Nothing without a report, or for a base it doesn't list.
function W.baseInfo(ask)
    if type(ask) ~= "table" or type(W.report) ~= "table" then return end
    for _, b in ipairs(type(W.report.bases) == "table" and W.report.bases or {}) do
        if b.id == ask.baseId then
            ask.people = type(b.people) == "table" and #b.people or nil
            local names = {}
            for _, p in ipairs(type(b.people) == "table" and b.people or {}) do if p.uid then names[p.uid] = p.name end end
            local cover = type(b.cover) == "table" and b.cover[F.shiftNow(b, J.timeOfDay())] or nil
            if type(cover) == "table" and type(cover.posts) == "table" and type(b.postTiles) == "table" then
                ask.posts = {}
                for i, tile in ipairs(b.postTiles) do
                    local key = J.RosterRules.postKey(tile)
                    local cell = cover.posts[i]
                    if key then ask.posts[key] = type(cell) == "table" and { name = names[cell.uid] or tostring(cell.uid) } or false end
                end
            end
            ask.rooms = {}
            for _, r in ipairs(type(b.rooms) == "table" and b.rooms or {}) do if r.id then ask.rooms[r.id] = r.beds end end
            return
        end
    end
end
J.on("baseInfo", W.baseInfo)

return W
