-- My people as a tab of A-Life 1.5's Journal (docs/tuning.md, "The Journal resizes and holds My people"). After A-Life's
-- own tabs the journal lists "My people" (JournalUi.tabs) while the Residents or Standing feature is on. On it, the
-- journal's content area holds a row of section tabs in its tab look (Home, People, Schedule, Bases, Missions,
-- Reputation, News, with the side menu's badges; NPC safety as a button at the row's end, the header's chips beside it) and
-- under them the section: the same panels the My people window has (FactionWindow.lua builds them into a panel of the
-- journal, W.host), or for People a person view drawn in the Companions tab's look (JournalPeople.lua). The panel is
-- detached while another tab shows (its state stays) and goes with the journal when it closes (a schedule draft asks
-- first, as closing the window does); a new size of the journal lays it out again once the drag is over.
-- Opening My people anywhere (the right-click entry, the sidebar button, Base manager) opens the journal on this tab
-- (W.open -> JT.open). Where the journal or any function hooked here is missing (A-Life 1.4.6), nothing is installed and
-- My people stays its own window.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/WindowGeom"
require "ProjectALifeJimmy/Services/JournalSize"
require "ProjectALifeJimmy/Features/Residents/FactionWindow"
require "ProjectALifeJimmy/Features/Residents/JournalPeople"
local J = ProjectALifeJimmy
local Geo = J.WindowGeom

local JT = J.JournalTab or {}
J.JournalTab = JT

JT.TAB = "jimmyPeople"   -- our tab's id in the journal's tab list
JT.askEveryMs = 3000     -- while the tab waits for its first report, it asks again this often
JT.hits = JT.hits or {}

local function alife() return type(ProjectALife) == "table" and ProjectALife or nil end
local function FW() return J.FactionWindow end

function JT.ui()
    local A = alife()
    local ui = A and A.JournalUi or nil
    return type(ui) == "table" and ui or nil
end

function JT.missions() return J.JournalSize.missions() end

function JT.chrome()
    local A = alife()
    if A == nil then return nil end
    local Ch, Kit = A.UI2Chrome, A.UI2Kit
    if type(Ch) ~= "table" or type(Kit) ~= "table" then return nil end
    return Ch, Kit, A.UI2Theme
end

function JT.featureOn() return J.enabled("residents") or J.enabled("standing") end

-- The tab can be used now: the hooks are in, the feature is on and A-Life draws its tabbed journal (JournalUi.on: its
-- journalui_journal experiment; off, A-Life draws its old journal, which has no tab list to join).
function JT.available()
    if JT.ready ~= true or not JT.featureOn() then return false end
    local ui, M = JT.ui(), JT.missions()
    if ui == nil or M == nil or type(M.toggleJournal) ~= "function" or type(ui.on) ~= "function" then return false end
    local ok, on = pcall(ui.on)
    return ok and on == true
end

-- The journal shows our tab (not A-Life's settings page over it).
function JT.showing(win)
    return type(win) == "table" and win.tab == JT.TAB and win.page ~= "settings" and JT.available()
end

-- The journal holds My people's panel.
function JT.holds(win)
    local W = FW()
    local host = W and W.window or nil
    return host ~= nil and host.jimmyEmbedded == true and W.embedded == win
end

-- The journal is drawn under its children while our panel is in it (JournalSize.lua), and while People's header holds a
-- portrait (JournalPeople.syncPortrait: a child model the journal's render, drawn after children, would cover).
function JT.under(win)
    local W = FW()
    if not JT.showing(win) then return false end
    if JT.holds(win) and W.window.jimmyAttached == win then return true end
    local JP = J.JournalPeople
    return W.section == "people" and JP ~= nil and JP.portraitShowing(win)
end

-- ---------------------------------------------------------------- the panel in the journal
-- Our tab is drawn: My people's panel for this journal, or a request for the report that builds it (W.host tells W.build
-- where). True when the panel is there.
function JT.ensure(win, box)
    local W = FW()
    local host = W.window
    if host ~= nil and host.jimmyEmbedded == true and W.embedded == win then
        local _, visible = J.call(host, "isVisible")
        if visible == true then
            if type(W.host) == "table" and W.host.parent == win then W.host.box = box else W.host = { parent = win, box = box } end
            return true
        end
    elseif host ~= nil and host.jimmyEmbedded == true then   -- (built for a journal closed since: gone with it)
        J.call(host, "setVisible", false)
        W.dropWindow(host)
    elseif host ~= nil then   -- (the window from before: the journal takes over)
        W.closeWindow()
    end
    W.host = { parent = win, box = box }
    local now = J.nowMs()
    if JT.askedAt == nil or now - JT.askedAt > JT.askEveryMs then
        JT.askedAt = now
        W.ask()
    end
    return false
end

-- The panel in the journal at box: added when it isn't, laid out again at a new size (once a drag of the journal is
-- over), moved to a new place.
function JT.place(win, box)
    local W = FW()
    local host = W.window
    if host.jimmyAttached ~= win then
        win:addChild(host)
        host.jimmyAttached = win
    end
    local g = Geo.geometry(host)
    if g == nil then return false end
    if (g.w ~= box.w or g.h ~= box.h) and not Geo.dragging(win) then
        W.relayout({ x = box.x, y = box.y, w = box.w, h = box.h })
        return "relayout"
    end
    if g.x ~= box.x then J.call(host, "setX", box.x) end
    if g.y ~= box.y then J.call(host, "setY", box.y) end
    return true
end

-- Off our tab (another tab, the settings page): the panel leaves the journal, keeping everything it shows.
function JT.leave(win)
    local W = FW()
    local host = W and W.window or nil
    if host == nil or host.jimmyEmbedded ~= true or host.jimmyAttached ~= win then return false end
    JT.unfocus()   -- (a box off the screen must not keep the keyboard)
    W.dropWindow(host)
    return true
end

-- The journal closes: the panel goes with it and is built again on the next open (as closing the window does).
function JT.release(win)
    local W = FW()
    if not JT.holds(win) then return false end
    if J.FactionPeople ~= nil then pcall(J.FactionPeople.releasePortrait) end
    if J.JournalPeople ~= nil then pcall(J.JournalPeople.releasePortrait) end
    JT.unfocus()
    J.call(W.window, "setVisible", false)
    W.dropWindow(W.window)
    W.host, W.embedded = nil, nil
    JT.askedAt = nil
    return true
end

-- Open My people: the journal (opened if it isn't) on our tab, on that section when one is given. False where the tab
-- can't be used (the caller opens the window).
function JT.open(section)
    if not JT.available() then return false end
    local M = JT.missions()
    if M.journal == nil then
        local ok, err = pcall(M.toggleJournal)
        if not ok then J.log("journal failed to open: " .. tostring(err)) end
    end
    local win = M.journal
    if type(win) ~= "table" then return false end
    win.tab, win.page = JT.TAB, "main"
    J.call(win, "bringToTop")
    local W = FW()
    if JT.holds(win) and W.sections ~= nil then
        if section ~= nil then W.showSection(section) end
        W.openSection = nil
        W.refresh()
    else
        W.openSection = section or W.openSection
    end
    return true
end

-- ---------------------------------------------------------------- the section row
-- The sections as tabs: { id, label } with the side menu's badges after the name.
function JT.sectionTabs()
    local N, W = J.FactionNav, FW()
    local out, badges = {}, W.badges or {}
    for _, s in ipairs(N.sections) do
        local label = J.t(s.key)
        local b = badges[s.id]
        if b ~= nil and b.text ~= nil and b.text ~= "" then label = label .. "  " .. tostring(b.text) end
        out[#out + 1] = { id = s.id, label = label }
    end
    return out
end

-- The header's chips (bases, here, away, to check, unsent), the most wanted first: { text, color }.
function JT.pills(report)
    local W, F, H = FW(), J.FactionCards, J.FactionHome
    local out = {}
    if type(report) ~= "table" or type(report.bases) ~= "table" then return out end
    local C = F.colors
    local unsent = W.draftTotal()
    if unsent > 0 then out[#out + 1] = { text = unsent == 1 and J.t("IGUI_ALJ_Roster_HeadUnsent1") or J.t("IGUI_ALJ_Roster_HeadUnsent", unsent), color = C.orange } end
    local okH, model = pcall(H.model, report, J.worldHours(), J.timeOfDay())
    local toCheck = okH and type(model) == "table" and #(model.items or {}) or 0
    if toCheck > 0 then out[#out + 1] = { text = J.t("IGUI_ALJ_Faction_Pill_ToCheck", toCheck), color = C.orange } end
    if (report.away or 0) > 0 then out[#out + 1] = { text = J.t("IGUI_ALJ_Faction_Pill_Away", report.away), color = C.blue } end
    out[#out + 1] = { text = J.t("IGUI_ALJ_Faction_Pill_Here", (report.people or 0) - (report.away or 0)), color = C.green }
    out[#out + 1] = { text = #report.bases == 1 and J.t("IGUI_ALJ_Faction_Pill_Base", #report.bases) or J.t("IGUI_ALJ_Faction_Pill_Bases", #report.bases), color = C.grey }
    return out
end

local function over(win, r)
    local _, mx = J.call(win, "getMouseX")
    local _, my = J.call(win, "getMouseY")
    mx, my = tonumber(mx) or -1, tonumber(my) or -1
    return mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
end

-- The row of section tabs at x, y (A-Life's tab look and sizes: UI2Chrome.tab, as its Chrome.tabs lays them out, without
-- its Q / E chips, which step the journal's own tabs), NPC safety at its right end, the chips between. Returns its height.
function JT.drawSections(win, x, y, w, a)
    local Ch, Kit = JT.chrome()
    local W, N = FW(), J.FactionNav
    local font = UIFont.Small   -- (the game's font: A-Life's chrome scales it)
    local th = math.max(Ch.px(28), Kit.fontH(font) + 8)
    local gap, pad = Ch.px(6), Ch.px(14)
    local hits = {}
    JT.hits = hits
    local right = x + w
    local st = N.safety()
    if st.shown then
        local label = J.t(st.on and "IGUI_ALJ_Faction_Nav_SafetyOn" or "IGUI_ALJ_Faction_Nav_SafetyOff")
        local bw = Ch.buttonWidth(label, font, th)
        local r = { x = right - bw, y = y, w = bw, h = th, safety = true }
        Ch.button(win, r.x, y, bw, th, label, st.on and "primary" or nil, over(win, r), a, font)
        hits[#hits + 1] = r
        right = r.x - gap
    end
    local tabs = JT.sectionTabs()
    local function total(p)
        local sum = 0
        for i, t in ipairs(tabs) do sum = sum + Ch.boldWidth(font, string.upper(t.label), 0) + 2 * p + (i > 1 and gap or 0) end
        return sum
    end
    if total(pad) > right - x then pad = Ch.px(7) end
    if total(pad) > right - x then pad = 3 end
    local current = W.section or W.openSection or "home"
    local at = x
    for _, t in ipairs(tabs) do
        local label = string.upper(t.label)
        local tw = Ch.boldWidth(font, label, 0) + 2 * pad
        local r = { x = at, y = y, w = tw, h = th, id = t.id }
        Ch.tab(win, at, y, tw, th, label, t.id == current or over(win, r), a, font)
        hits[#hits + 1] = r
        at = at + tw + gap
    end
    -- the chips that fit between the tabs and the right end, right-aligned
    local bh = Kit.fontH(font) + 6
    local by = y + math.floor((th - bh) / 2)
    local px = right
    for _, pill in ipairs(JT.pills(W.report)) do
        local pw = (tonumber(Ch.badgeWidth(pill.text, font)) or 0)
        if px - pw < at then break end
        px = px - pw
        Ch.badge(win, px, by, bh, pill.text, J.Chrome15.rgb(pill.color), a, font)
        px = px - gap
    end
    return th
end

-- While the first report is on its way.
function JT.drawWaiting(win, box, a)
    local _, Kit, T = JT.chrome()
    local c = T and type(T.color) == "function" and T.color("faint") or nil
    Kit.text(win, J.t("IGUI_ALJ_Journal_Loading"), box.x, box.y + 4, c, a, UIFont.Small)
end

-- Our tab's content (JournalUi.drawTasks, which A-Life's draw falls through to for a tab it doesn't know): the section
-- row, then the section in the room under it. The journal's room around the content (JT.room) is kept for the minimum.
function JT.drawContent(win, x, y, w, h, a)
    local Ch = JT.chrome()
    local W = FW()
    local rowH = JT.drawSections(win, x, y, w, a) + Ch.px(12)
    local box = { x = x, y = y + rowH, w = w, h = math.max(1, h - rowH) }
    JT.box = box
    JT.room = { w = (tonumber(win.width) or w) - box.w, h = (tonumber(win.height) or h) - box.h }
    local P = J.JournalPeople
    local peopleView = W.section == "people" and P.can()
    if not peopleView then P.releasePortrait() end   -- (now, not after the stale time: our panel draws over where it stood)
    if not JT.ensure(win, box) then
        JT.drawWaiting(win, box, a)
        return "waiting"
    end
    if peopleView then
        JT.leave(win)
        pcall(W.pulseTick)
        P.draw(win, box.x, box.y, box.w, box.h, a)
        return "people"
    end
    JT.place(win, box)
    return "panel"
end

-- A click on our tab (JournalUi.click, before A-Life's own: the close key and its tabs are A-Life's): a section tab, NPC
-- safety, the person view. True when it was ours.
function JT.click(win, x, y)
    for _, r in ipairs(JT.hits or {}) do
        if x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h then
            if r.safety then J.emit("npcSafetyToggle")
            else JT.showSection(r.id) end
            return true
        end
    end
    local W = FW()
    if W.section == "people" and JT.holds(win) and J.JournalPeople.can() then return J.JournalPeople.click(win, x, y) end
    return false
end

function JT.showSection(id)
    local W = FW()
    if W.sections ~= nil and W.showSection(id) then return true end
    W.openSection = id
    return false
end

-- The list each section scrolls with the wheel off its own controls and with a controller's d-pad (A-Life's journal
-- turns the d-pad into its wheel): People's list (its own panel), the Schedule grid, the Missions lower list, the
-- Reputation table, the News feed, the Bases counts (on its Overview). Home has none.
JT.sectionLists = { people = "list", schedule = "grid", missions = "missions", reputation = "standing", news = "news", bases = "basesList" }

function JT.wheel(win, delta)
    local W = FW()
    if not JT.holds(win) then return true end
    if W.section == "people" and J.JournalPeople.can() then
        J.JournalPeople.wheel(win, delta)
        return true
    end
    local name = JT.sectionLists[W.section or ""]
    local list = name and W[name] or nil
    local _, shown = J.call(list, "isReallyVisible")
    if shown == nil then _, shown = J.call(list, "isVisible") end
    if type(list) == "table" and shown == true and type(list.onMouseWheel) == "function" then pcall(list.onMouseWheel, list, delta) end
    return true
end

-- A text box of the panel has the keyboard (the People search, Reputation's, a base's name): Q / E type there and Esc
-- leaves the box rather than the journal.
function JT.focusedEntry()
    local W = FW()
    local function walk(el, depth)
        if type(el) ~= "table" or depth > 8 then return nil end
        if el.Type == "ISTextEntryBox" then
            local _, focused = J.call(el, "isFocused")
            if focused == true then return el end
        end
        for _, child in pairs(type(el.children) == "table" and el.children or {}) do
            local hit = walk(child, depth + 1)
            if hit ~= nil then return hit end
        end
        return nil
    end
    local host = W and W.window or nil
    if host == nil or host.jimmyEmbedded ~= true or host.jimmyAttached == nil then return nil end
    return walk(host, 0)
end

-- Every text box of the panel lets go of the keyboard (the panel leaves the journal, or closes with it).
function JT.unfocus()
    local W = FW()
    local host = W and W.window or nil
    if host == nil or host.jimmyEmbedded ~= true then return 0 end
    local n = 0
    local function walk(el, depth)
        if type(el) ~= "table" or depth > 8 then return end
        if el.Type == "ISTextEntryBox" then
            local _, focused = J.call(el, "isFocused")
            if focused == true then
                J.call(el, "unfocus")
                n = n + 1
            end
        end
        for _, child in pairs(type(el.children) == "table" and el.children or {}) do walk(child, depth + 1) end
    end
    walk(host, 0)
    return n
end

-- A key is pressed on our tab (the game asks the window isKeyConsumed then): whether a text box has the keyboard at that
-- moment is kept for its release. A box can let go of the keyboard on the press (Esc does), and the release must still
-- count as typing.
function JT.notePress(win, key)
    if key == nil or not JT.showing(win) then return end
    win.jimmyTyping = win.jimmyTyping or {}
    win.jimmyTyping[key] = JT.focusedEntry() ~= nil or nil
end

-- At a key's release: was it typed into a text box (at its press, or now)? The press's note is used once.
function JT.typed(win, key)
    local keys = win.jimmyTyping
    local atPress = keys ~= nil and keys[key] == true
    if keys ~= nil then keys[key] = nil end
    return atPress or JT.focusedEntry() ~= nil
end

-- ---------------------------------------------------------------- the minimum
-- The journal's smallest size with our tab: the sections' smallest room (W.contentMin of the window's minimum) plus the
-- journal's own room around it (measured when the tab was last drawn; until then about A-Life's header, tab row and
-- padding, and our section row). Kept per report, screen and text scale.
function JT.wants(win, sw, sh)
    if not JT.available() then return nil end
    local W, F, N = FW(), J.FactionCards, J.FactionNav
    local Ch = JT.chrome()
    local room = JT.room or { w = 2 * Ch.px(22), h = 2 * Ch.px(22) + Ch.px(30) + Ch.px(14) + Ch.px(28) + Ch.px(24) + Ch.px(28) + Ch.px(12) }
    local scale = J.Chrome15.scale()
    local c = JT.wantCache
    if c == nil or c.report ~= W.report or c.sw ~= sw or c.sh ~= sh or c.scale ~= scale or c.rw ~= room.w or c.rh ~= room.h then
        local m = F.metrics()
        local minW, minH = W.minSize(m, W.report, nil, sw, sh)
        local plan = { m = m, minW = minW, minH = minH, navW = N.width() }
        local cw, ch = W.contentMin(plan)
        c = { report = W.report, sw = sw, sh = sh, scale = scale, rw = room.w, rh = room.h, w = cw + room.w, h = ch + room.h }
        JT.wantCache = c
    end
    return c.w, c.h
end

-- ---------------------------------------------------------------- hooks
function JT.tabsWrap(original)
    return function(...)
        local list = original(...)
        if type(list) == "table" and JT.available() then
            list[#list + 1] = { id = JT.TAB, label = J.t("IGUI_ALJ_Faction_MyPeople") }
        end
        return list
    end
end

function JT.drawWrap(original)
    return function(win, ...)
        if not JT.showing(win) then pcall(JT.leave, win) end
        return original(win, ...)
    end
end

function JT.drawTasksWrap(original)
    return function(win, x, y, w, h, a, ...)
        if not JT.showing(win) then return original(win, x, y, w, h, a, ...) end
        local ok, err = pcall(JT.drawContent, win, x, y, w, h, a)
        if not ok and not JT.drawFailed then
            JT.drawFailed = true
            J.log("journal My people tab failed: " .. tostring(err))
        end
    end
end

function JT.clickWrap(original)
    return function(win, x, y, ...)
        if JT.showing(win) then
            local ok, hit = pcall(JT.click, win, x, y)
            if ok and hit then return true end
        end
        return original(win, x, y, ...)
    end
end

function JT.wheelWrap(original)
    return function(win, delta, ...)
        if JT.showing(win) then
            pcall(JT.wheel, win, delta)
            return true
        end
        return original(win, delta, ...)
    end
end

function JT.escapeWrap(original)
    return function(win, ...)
        if JT.showing(win) then
            local entry = JT.focusedEntry()
            if entry ~= nil then
                J.call(entry, "unfocus")
                return true
            end
        end
        return original(win, ...)
    end
end

function JT.consumeWrap(original)
    return function(self, key, ...)
        pcall(JT.notePress, self, key)
        return original(self, key, ...)
    end
end

-- Q / E and Esc typed into a text box of the panel aren't the journal's (no tab step; Esc leaves the box, not the journal).
function JT.keyWrap(original)
    return function(self, key, ...)
        local K = Keyboard
        if K ~= nil and (key == K.KEY_Q or key == K.KEY_E or key == K.KEY_ESCAPE) and JT.showing(self) and JT.typed(self, key) then
            if key == K.KEY_ESCAPE then JT.unfocus() end
            return
        end
        return original(self, key, ...)
    end
end

function JT.closeWrap(original)
    return function(self, ...)
        local W = FW()
        if JT.holds(self) and self.jimmyClosing ~= true and W.draftTotal() > 0 then
            local n = W.draftTotal()
            local args = { ... }
            W.confirm(n == 1 and J.t("IGUI_ALJ_Roster_HintClose1") or J.t("IGUI_ALJ_Roster_HintClose", n), function()
                W.draft = {}
                self.jimmyClosing = true
                JT.release(self)
                original(self, unpack(args))
            end)
            return
        end
        pcall(JT.release, self)
        return original(self, ...)
    end
end

-- Every function hooked here must be there, or nothing is (A-Life 1.4.6 has none of them: nothing marked missing).
JT.uiHooks = { tabs = "tabsWrap", draw = "drawWrap", drawTasks = "drawTasksWrap", click = "clickWrap", wheel = "wheelWrap", escape = "escapeWrap" }
JT.windowHooks = { close = "closeWrap", onKeyRelease = "keyWrap", isKeyConsumed = "consumeWrap" }

function JT.install()
    if not JT.featureOn() then return J.NOTHING_TO_INSTALL end
    local ui, M = JT.ui(), JT.missions()
    if ui == nil or M == nil or type(M.toggleJournal) ~= "function" or type(M.drawJournal) ~= "function" or type(ui.on) ~= "function" then
        return J.NOTHING_TO_INSTALL
    end
    if JT.chrome() == nil then return J.NOTHING_TO_INSTALL end
    for fn in pairs(JT.uiHooks) do if type(ui[fn]) ~= "function" then return J.NOTHING_TO_INSTALL end end
    for fn in pairs(JT.windowHooks) do if type(M.Journal[fn]) ~= "function" then return J.NOTHING_TO_INSTALL end end
    local all = true
    for fn, make in pairs(JT.uiHooks) do all = J.wrap("residents_journal", "ProjectALife.JournalUi", fn, JT[make]) and all end
    for fn, make in pairs(JT.windowHooks) do all = J.wrap("residents_journal", "ProjectALife.UI2Missions.Journal", fn, JT[make]) and all end
    J.JournalSize.drawUnder("my_people", JT.under)
    J.JournalSize.want("my_people", JT.wants)
    JT.ready = all
    return all
end

J.addInstaller("residents_journal", function() return JT.install() end)

return JT
