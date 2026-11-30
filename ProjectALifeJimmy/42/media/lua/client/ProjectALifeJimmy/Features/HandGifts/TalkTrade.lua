-- Trading in A-Life's conversation (client). "Let's trade." (ASK_TRADE, HandGifts/Choice.lua) and, at a door, our
-- traders' "Let's trade." (JIMMY_DOOR_TRADE, Traders) are answered by the server with tradeOpen (HandGifts.lua); the
-- grid then opens where the conversation is (X.open):
--   Cinematic  (A-Life 1.4) over the talk window's right column, the transcript and the rows (X.dock): no title, no
--              portrait of ours (the window shows theirs), Back where Close was. While it's there the rows and topic tabs
--              stay hidden (the refreshChoices wraps), the keys A-Life takes for its rows (1-9, Space, Tab, arrows) are
--              left to the game, Esc goes Back, and closing the conversation takes the grid with it. Too small a column
--              (G.problems of its layout), or a player on a joypad (the talk window keeps the joypad's focus), and it
--              opens beside the window instead.
--   Classic    the Trade window beside the talk window (X.beside: to its right if it fits, else its left, else as near
--              as the screen allows), not on top of it; it closes with the conversation.
--   1.5        A-Life 1.5's own talk window (UI2Talk): beside it, as Classic; Esc goes Back (X.ui2KeyRelease).
--   none       the Trade window as before.
-- Back to talk (the grid's footer button wherever it is, X.backTo): docked, the grid goes and the rows come back; beside the
-- talk window or on its own, the window closes and the conversation comes to the front, or opens again with them when it
-- had closed and A-Life lets you talk to them (X.reopen); else it just closes.
-- In both 1.4 talk windows a quick button beside Leave (X.syncQuick) reads Equip for your own people and followers, Trade
-- for anyone you could trade with, and says that choice for you (so the server answers or refuses as for the row).
-- The prompt under an NPC (A-Life 1.4's TalkPrompt) stays A-Life's (Talk to <name>, at the door too); under a trader a
-- second button, Trade, sits beside it while a trade can happen (ours: away from a door, let in, or face to face at it with
-- the door open; A-Life's own trader visitor at the door or window), and opens the conversation straight on the trade
-- (ours: the grid; at the door the trade choice is the first thing said). Our traders bring the prompt up when they
-- speak (the note wrap).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/HandGifts/Choice"
require "ProjectALifeJimmy/Features/HandGifts/GiftWindow"
local J = ProjectALifeJimmy
local C = J.HandGiftsChoice

local X = J.TradeTalk or {}
J.TradeTalk = X
X.ids = { ASK_TRADE = true, JIMMY_DOOR_TRADE = true }
X.gap = 8                              -- between the talk window and the Trade window beside it
X.backKey = "IGUI_ALJ_Trade_Back"    -- the grid's Back to talk (docked, beside the talk window, or on its own)
X.firstChoice = { ours = "JIMMY_DOOR_TRADE", alife = "DOOR_TRADE" }   -- said first when the Trade button opens a door talk

local function menu()
    local m = ProjectALife and ProjectALife.TalkMenu
    return type(m) == "table" and m or nil
end

local function visible(panel)
    if type(panel) ~= "table" then return false end
    if type(panel.isVisible) ~= "function" then return true end
    local ok, shown = pcall(panel.isVisible, panel)
    return ok and shown == true
end

-- A-Life's talk window open on uid, or nil.
function X.talkPanel(uid)
    local m = menu()
    local panel = m and m.instance or nil
    if panel == nil or uid == nil or tostring(panel.uid) ~= tostring(uid) or not visible(panel) then return nil end
    return panel
end

-- The grid should move into (or beside) the conversation: a talk window is open on uid and it isn't there yet.
function X.wantsMove(uid)
    local G = J.GiftWindow
    return X.talkPanel(uid) ~= nil and not G.embedded and G.besideOf == nil
end

-- ---------------------------------------------------------------- where it goes
-- Beside a talk window at talk = { x, y, w, h }: the side with room for w (its right first), narrowed down to minW where
-- the room is less; neither side with minW of room, the side with more, kept on screen (over the talk window).
-- Returns { x, y, w, side = "right" | "left" | "clamped" }.
function X.beside(talk, w, h, minW, screenW, screenH, gap)
    gap = gap or X.gap
    minW = math.min(minW or w, w)
    local right = screenW - (talk.x + talk.w + gap)
    local left = talk.x - gap
    local out = { y = math.max(0, math.min(talk.y, screenH - h)) }
    if right >= w then out.x, out.w, out.side = talk.x + talk.w + gap, w, "right"
    elseif left >= w then out.x, out.w, out.side = talk.x - gap - w, w, "left"
    elseif right >= minW and right >= left then out.x, out.w, out.side = talk.x + talk.w + gap, right, "right"
    elseif left >= minW then out.x, out.w, out.side = 0, left, "left"
    else
        out.w, out.side = w, "clamped"
        if right >= left then out.x = math.max(0, screenW - w) else out.x = 0 end
    end
    out.x, out.w = math.floor(out.x), math.floor(out.w)
    return out
end

-- The Cinematic window's right column (W:layoutMetrics): { x, y, w, h } in the window, from its top pad to its bottom pad.
function X.column(panel)
    local m = type(panel.m) == "table" and panel.m or nil
    if m == nil and type(panel.layoutMetrics) == "function" then
        local ok, got = pcall(panel.layoutMetrics, panel)
        m = ok and type(got) == "table" and got or nil
    end
    if m == nil or tonumber(m.rx) == nil or tonumber(m.rw) == nil then return nil end
    local pad = tonumber(m.pad) or 10
    local h = tonumber(panel.height) or (type(panel.getHeight) == "function" and panel:getHeight()) or 0
    return { x = m.rx, y = pad, w = m.rw, h = h - 2 * pad }
end

-- The grid docked in that column for mode ("trade", "equip": its footer has Return kit too): { ok, box, lay, problems }; ok
-- only when its layout has nothing wrong there.
function X.dockPlan(panel, mode)
    local G = J.GiftWindow
    local box = X.column(panel)
    if box == nil then return { ok = false, problems = { "no column" } } end
    local m = G.metrics()
    m.title = 0
    local lay = G.layout(m, box.w, box.h, nil, G.layoutOpts(mode or "trade", { portrait = false, closeKey = X.backKey }))
    local problems = G.problems(lay)
    return { ok = #problems == 0, box = box, lay = lay, problems = problems }
end

-- ---------------------------------------------------------------- the grid in the conversation
function X.dockedOn(panel)
    return X.docked ~= nil and panel ~= nil and X.docked.panel == panel
end

-- The rows, the More button and the topic tabs out of the way while the grid is over them.
function X.hideRows(panel)
    for _, row in ipairs(type(panel.rows) == "table" and panel.rows or {}) do J.call(row, "setVisible", false) end
    if panel.more ~= nil then J.call(panel.more, "setVisible", false) end
    for _, tab in ipairs(type(panel.tabs) == "table" and panel.tabs or {}) do J.call(tab, "setVisible", false) end
    local quick = rawget(panel, "jimmyQuick")
    if quick ~= nil then X.quickPlace(panel, quick, false) end
end

-- Take the grid out of the talk window: its tabs back, the rows back (refreshChoices). A visitor's tabs follow its groups,
-- which a visitorMenu or talkResult may change while the grid is up: A-Life sets them again (VisitorPanel.syncTabs);
-- anyone else's tabs are as they were.
function X.undock(host)
    local d = X.docked
    if d == nil or (host ~= nil and d.host ~= host) then return false end
    X.docked = nil
    pcall(function() d.panel:removeChild(d.host) end)
    local visitors = ProjectALife and ProjectALife.VisitorPanel
    local synced = false
    if d.panel.visitor ~= nil and type(visitors) == "table" and type(visitors.syncTabs) == "function" then
        local ok, done = pcall(visitors.syncTabs, d.panel)
        synced = ok and done == true
    end
    if not synced then for tab, was in pairs(d.tabs) do J.call(tab, "setVisible", was) end end
    if visible(d.panel) and type(d.panel.refreshChoices) == "function" then pcall(d.panel.refreshChoices, d.panel) end
    return true
end

-- Back to the conversation (the grid's Back, Esc).
function X.back()
    local G = J.GiftWindow
    if X.docked ~= nil and G.window == X.docked.host then G.close(G.window) return true end
    return X.undock()
end

function X.dock(panel, player, target)
    local G = J.GiftWindow
    local plan = X.dockPlan(panel, type(target) == "table" and target.mode or nil)
    if not plan.ok or ISPanel == nil then return nil, plan.problems end
    if G.window then G.close(G.window) end
    local b = plan.box
    local host = ISPanel:new(b.x, b.y, b.w, b.h)
    host:initialise()
    host.background = false
    host.jimmyRemove = function(self) X.undock(self) end
    local tabs = {}
    for _, tab in ipairs(type(panel.tabs) == "table" and panel.tabs or {}) do tabs[tab] = visible(tab) end
    panel:addChild(host)
    X.docked = { panel = panel, host = host, tabs = tabs }
    X.hideRows(panel)
    local St = J.Style
    local ok, err = pcall(G.openIn, host, b.w, b.h, player, target, { title = 0, portrait = false, closeKey = X.backKey,
        onClose = function() X.back() end,
        background = function(self)
            local c, a = St.colors, tonumber(St.alpha and St.alpha.window) or 0.97
            self:drawRect(0, 0, self.width, self.height, a, c.window[1], c.window[2], c.window[3])
            self:drawRectBorder(0, 0, self.width, self.height, 1, c.windowEdge[1], c.windowEdge[2], c.windowEdge[3])
        end })
    if not ok then
        J.log("trade in conversation: the grid wouldn't open in the talk window: " .. tostring(err))
        if G.window == host then G.window, G.embedded = nil, nil end
        X.undock(host)
        return nil, { tostring(err) }
    end
    return host
end

-- The Trade window beside the talk window (Classic, a joypad, a column too small).
function X.openBeside(panel, player, target)
    local G = J.GiftWindow
    local function place(g, plan, screenW, screenH)
        local _, px = J.call(panel, "getX")
        local _, py = J.call(panel, "getY")
        local _, pw = J.call(panel, "getWidth")
        local talk = { x = tonumber(px) or tonumber(panel.x) or 0, y = tonumber(py) or tonumber(panel.y) or 0,
            w = tonumber(pw) or tonumber(panel.width) or 0 }
        local spot = X.beside(talk, g.w, g.h, plan.minW, screenW, screenH)
        return { x = spot.x, y = spot.y, w = spot.w, h = g.h }
    end
    return G.open(player, target, { place = place, besideOf = panel, closeKey = X.backKey,
        onClose = function() X.backTo(player, target and target.uid) end })
end

-- tradeOpen (and the prompt): the grid where the conversation with target is, else the Trade window as before.
function X.open(player, target)
    local G = J.GiftWindow
    local panel = target and X.talkPanel(target.uid) or nil
    if panel == nil then return G.open(player, target) end
    if panel.isCinema == true and panel.joypadData == nil then
        local host = X.dock(panel, player, target)
        if host ~= nil then return host end
    end
    return X.openBeside(panel, player, target)
end

-- The prompt opened a talk with one of our traders: straight to the grid.
function X.openFor(num, uid)
    local G = J.GiftWindow
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(num or 0) or nil
    if player == nil or uid == nil then return nil end
    return X.open(player, G.named({ uid = uid, name = "?" }, player))
end

-- Gone with the conversation: a talk window closed, or replaced by another.
function X.watch()
    local G = J.GiftWindow
    local m = menu()
    local current = m and m.instance or nil
    local d = X.docked
    if d ~= nil and (current ~= d.panel or not visible(d.panel)) then
        if G.window == d.host then G.close(G.window) else X.undock() end
        return "docked"
    end
    local beside = G.besideOf
    if beside ~= nil and G.window ~= nil and (current ~= beside or not visible(beside)) then
        G.close(G.window)
        return "beside"
    end
    return nil
end

-- ---------------------------------------------------------------- the prompt under a trader
-- The prompt's candidate as a trader: "ours", "alife" or nil.
function X.candidateTrader(candidate)
    if type(candidate) ~= "table" or not J.enabled("hand_gifts") then return nil end
    return C.traderKind(X.candidateRecord(candidate))
end

function X.candidateRecord(candidate)
    local record = candidate.record
    local m = menu()
    if record == nil and m and type(m.recordFor) == "function" and candidate.uid ~= nil then
        local ok, r = pcall(m.recordFor, candidate.uid)
        record = ok and r or nil
    end
    return record
end

local function point(object)
    local _, x = J.call(object, "getX")
    local _, y = J.call(object, "getY")
    local _, z = J.call(object, "getZ")
    return tonumber(x), tonumber(y), tonumber(z) or 0
end

local function square(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(z or 0))
    return sq
end

-- Face to face with one of ours knocking at the door, as this machine sees it (the server's TraderStock.doorShut decides;
-- this only says when to offer the Trade button): within X.reach of them, and either outside the house (stepped out to
-- them) or inside with the front door between open (A-Life's knock for this player carries the door: x1..y2 the house,
-- sx/sy outside, ix/iy inside; a window never opens for this).
X.reach = 3.5                          -- A-Life's search reach (SafehouseVisit.reachSq 12.25)
function X.faceToFace(num, player, uid, record)
    local client = ProjectALife and ProjectALife.SafehouseClient
    local saved = client and type(client.knocks) == "table" and client.knocks[num or 0] or nil
    local door = type(saved) == "table" and saved.door or nil
    local visit = type(record) == "table" and type(record.memory) == "table" and record.memory.visit or nil
    if type(door) ~= "table" or type(visit) ~= "table" or visit.pendingId ~= saved.pendingId then return false end
    local px, py, pz = point(player)
    local vx, vy, vz = point(J.shellOf(uid))
    if vx == nil then vx, vy = J.xy(record.worldPosition) vz = type(record.worldPosition) == "table" and tonumber(record.worldPosition.z) or 0 end
    if px == nil or vx == nil or math.floor(pz) ~= math.floor(vz or 0) then return false end
    if (px - vx) ^ 2 + (py - vy) ^ 2 > X.reach * X.reach then return false end
    local x1, y1, x2, y2 = tonumber(door.x1), tonumber(door.y1), tonumber(door.x2), tonumber(door.y2)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return false end
    if not (px >= x1 and px < x2 and py >= y1 and py < y2) then return true end
    if door.kind == "window" or tonumber(door.sx) == nil or tonumber(door.ix) == nil then return false end
    local outside, inside = square(door.sx, door.sy, door.z), square(door.ix, door.iy, door.z)
    if outside == nil or inside == nil then return false end
    local _, object = J.call(outside, "getDoorTo", inside)
    local _, open = J.call(object, "IsOpen")
    return open == true
end

-- ---------------------------------------------------------------- Back to talk
local function playerNum(player)
    local ok, n = J.call(player, "getPlayerNum")
    return ok and tonumber(n) or 0
end

local function recordOf(uid)
    local m = menu()
    if m == nil or type(m.recordFor) ~= "function" or uid == nil then return nil end
    local ok, record = pcall(m.recordFor, uid)
    return ok and type(record) == "table" and record or nil
end

-- The talk window to the front, the keyboard and a joypad back on it.
function X.focusTalk(panel)
    J.call(panel, "bringToTop")
    if panel.joypadData ~= nil and type(setJoypadFocus) == "function" then pcall(setJoypadFocus, panel.playerNum, panel) end
    return true
end

-- The conversation with uid opened again the way A-Life's right-click Talk opens it (TalkMenu.open, with what its describe
-- says; without one, a name only): only someone A-Life lets you talk to (TalkMenu.canTalk), within its reach on your floor. true when
-- a talk window is open on them after.
X.talkReach = 6                        -- A-Life's talk reach (TalkMenu.fill, Window:update: 36 squared)

-- Could X.reopen open the conversation with uid now? Their record and shell, else nil.
function X.canReopen(player, uid)
    local m = menu()
    if m == nil or type(m.open) ~= "function" or uid == nil or player == nil then return nil end
    local record, shell = recordOf(uid), J.shellOf(uid)
    if record == nil or shell == nil then return nil end
    if type(m.canTalk) == "function" then
        local ok, can = pcall(m.canTalk, shell, record)
        if not ok or can ~= true then return nil end
    end
    local px, py, pz = point(player)
    local sx, sy, sz = point(shell)
    if px == nil or sx == nil or math.floor(pz) ~= math.floor(sz) or (px - sx) ^ 2 + (py - sy) ^ 2 > X.talkReach * X.talkReach then return nil end
    return record, shell
end

function X.reopen(player, uid)
    local record, shell = X.canReopen(player, uid)
    if record == nil then return false end
    local m = menu()
    local num, opened = playerNum(player), false
    if type(m.describe) == "function" then
        local speech = ProjectALife and ProjectALife.Speech
        local key = speech and type(speech.playerKey) == "function" and speech.playerKey(player) or J.playerKey(player)
        local okD, _, name, faction, role, known = pcall(m.describe, record, key, 1)
        if not okD then return false end
        opened = pcall(m.open, num, uid, shell, name, faction, role, known)
    else
        opened = pcall(m.open, num, uid, shell, J.nameOf(record, J.t("IGUI_ALJ_Common_Someone")), nil)
    end
    return opened and X.talkPanel(uid) ~= nil
end

-- Back to talk from the grid: docked, out of the talk window (X.back); beside it or on its own, the window closes and the
-- conversation comes to the front, or opens again when it had closed (X.reopen). Returns "docked", "front", "reopened" or
-- "closed" (no talk to go back to: just closed).
function X.backTo(player, uid)
    local G = J.GiftWindow
    if X.docked ~= nil and G.window == X.docked.host then X.back() return "docked" end
    if G.window ~= nil then G.close(G.window) end
    local panel = X.talkPanel(uid)
    if panel ~= nil then X.focusTalk(panel) return "front" end
    if X.reopen(player, uid) then return "reopened" end
    return "closed"
end

-- The Trade window on its own (right-click, or no talk window open): Back to talk where Close was, while there's a
-- conversation with them to go back to: a talk window open on them, or one X.reopen could open now (G.open asks for
-- these). nil: Close as before.
function X.standaloneOpts(player, target)
    if type(target) ~= "table" or target.uid == nil then return nil end
    local uid = target.uid
    if X.talkPanel(uid) == nil and X.canReopen(player, uid) == nil then return nil end
    return { closeKey = X.backKey, onClose = function() X.backTo(player, uid) end }
end

-- ---------------------------------------------------------------- the quick Equip / Trade button in the talk window
-- Beside Leave in both of A-Life 1.4's talk windows (Leave keeps the rest of its row): Equip for your own people and
-- anyone following you (EquipKit.eligible), else Trade where "Let's trade." would be offered (C.showTrade; ours at a door
-- only face to face, X.faceToFace), else hidden. It says the choice for you (Window:choose: the server answers with the
-- grid, or refuses as it would the row), or for a trader of ours let in as a guest (A-Life's visitor talk has no trade row)
-- opens the grid at once (the server's quote decides). Hidden while the grid is docked (its Back to talk is there).
X.quickGap = 6
X.quickMinW = 70
X.quickShare = 0.45                    -- of Leave's row at most

local function textW(text)
    local ok, w = pcall(function() return getTextManager():MeasureStringX(UIFont.Small, text) end)
    return ok and tonumber(w) or #tostring(text) * 7
end

local function panelPlayer(panel)
    if panel.player ~= nil then return panel.player end
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(tonumber(panel.playerNum) or 0) or nil
end

local function choiceById(id)
    local intents = ProjectALife and ProjectALife.TalkIntents
    for _, c in ipairs(intents and type(intents.choices) == "table" and intents.choices or {}) do
        if c.id == id then return c end
    end
    return nil
end

-- What the quick button would do in this talk window: { kind = "equip" | "trade", choice = the choice's id, or nil to open
-- the grid at once }, or nil (hidden).
function X.quickPlan(panel)
    if type(panel) ~= "table" or panel.uid == nil then return nil end
    local record, player = recordOf(panel.uid), panelPlayer(panel)
    if panel.doorPeer == true or panel.visitor ~= nil then
        if not J.enabled("hand_gifts") or C.traderKind(record) ~= "ours" then return nil end
        if panel.doorPeer ~= true then return { kind = "trade" } end
        local offered = type(panel.doorChoices) ~= "table" or panel.doorChoices[X.firstChoice.ours] == true
        if not offered or choiceById(X.firstChoice.ours) == nil
                or not X.faceToFace(tonumber(panel.playerNum) or 0, player, panel.uid, record) then return nil end
        return { kind = "trade", choice = X.firstChoice.ours }
    end
    local EK = J.EquipKit
    if J.enabled("equip") and EK ~= nil and record ~= nil then
        local ok, how = EK.eligible(record, player)
        local id = how == "resident" and EK.homeChoice.id or EK.choice.id
        if ok and choiceById(id) ~= nil then return { kind = "equip", choice = id } end
    end
    if not J.enabled("hand_gifts") or choiceById(C.trade.id) == nil then return nil end
    local view
    if type(panel.view) == "function" then
        local ok, got = pcall(panel.view, panel)
        view = ok and type(got) == "table" and got or nil
    end
    view = view or { stance = panel.stance, record = record }
    if not C.showTrade(view) then return nil end
    return { kind = "trade", choice = C.trade.id }
end

-- Leave's row shared with the quick button (its right part), or all Leave's again (shown = false).
function X.quickPlace(panel, button, shown)
    local leave = panel.leave
    if leave == nil then return false end
    if rawget(panel, "jimmyLeaveW") == nil then panel.jimmyLeaveW = leave.width end
    local full = panel.jimmyLeaveW
    if not shown then
        J.call(leave, "setWidth", full)
        J.call(button, "setVisible", false)
        return false
    end
    local w = math.min(math.floor(full * X.quickShare), math.max(X.quickMinW, textW(button.title or "") + 24))
    J.call(leave, "setWidth", full - w - X.quickGap)
    J.call(button, "setX", leave.x + full - w)
    J.call(button, "setY", leave.y)
    J.call(button, "setWidth", w)
    J.call(button, "setHeight", leave.height)
    J.call(button, "setVisible", true)
    return true
end

-- The button, made once per talk window: the Cinematic window's own tab class (its look in either theme, centred like
-- More), the game's button in the Classic window (as its Leave is). Clicked on mouse-up (ISButton).
function X.quickButton(panel)
    local made = rawget(panel, "jimmyQuick")
    if made ~= nil then return made end
    local leave = panel.leave
    if leave == nil or ISButton == nil then return nil end
    local cinema = ProjectALife and ProjectALife.TalkCinema
    local class = panel.isCinema == true and type(cinema) == "table" and type(cinema.Tab) == "table" and cinema.Tab or ISButton
    local button = class:new(leave.x, leave.y, X.quickMinW, leave.height, "", panel, X.quickClick)
    button:initialise()
    if class ~= ISButton then button.owner, button.kind = panel, "more" end
    panel:addChild(button)
    panel.jimmyQuick = button
    return button
end

-- After each refreshChoices: shown, labelled and placed for what applies now, enabled while no reply is awaited.
function X.syncQuick(panel)
    if type(panel) ~= "table" or panel.leave == nil then return nil end
    local plan = not X.dockedOn(panel) and X.quickPlan(panel) or nil
    local button = plan ~= nil and X.quickButton(panel) or rawget(panel, "jimmyQuick")
    if button == nil then return nil end
    if plan == nil then
        button.jimmyKind = nil
        X.quickPlace(panel, button, false)
        return nil
    end
    local key = plan.kind == "equip" and "IGUI_ALJ_Trade_QuickEquip" or "IGUI_ALJ_Trade_QuickTrade"
    J.call(button, "setTitle", J.t(key))
    if button.title == nil then button.title = J.t(key) end
    button.tooltip = J.t(key .. "Tip")
    button.jimmyKind = plan.kind
    J.call(button, "setEnable", panel.waitingAt == nil and not panel.interrupted)
    X.quickPlace(panel, button, true)
    return plan.kind
end

-- Clicked: what applies now (it may have changed since the last refresh), said as the choice, or the grid opened.
function X.quickClick(panel)
    if type(panel) ~= "table" or X.dockedOn(panel) or panel.waitingAt ~= nil or panel.interrupted then return false end
    local plan = X.quickPlan(panel)
    if plan == nil then
        pcall(X.syncQuick, panel)
        return false
    end
    if plan.choice == nil then
        local player = panelPlayer(panel)
        return X.open(player, J.GiftWindow.named({ uid = panel.uid, name = panel.npcName or "?" }, player)) ~= nil
    end
    local choice = choiceById(plan.choice)
    if choice == nil or type(panel.choose) ~= "function" then return false end
    local intents = ProjectALife.TalkIntents
    local label = choice.text
    if type(intents.choiceLabel) == "function" then
        local ok, said = pcall(intents.choiceLabel, choice, panel.turn)
        if ok and type(said) == "string" then label = said end
    end
    panel:choose({ choice = choice, spokenText = label })
    return true
end

-- What the prompt's Trade button would trade with, or nil (no Trade button): ours where a trade can happen now (away from
-- a door, let in, or face to face at it: X.faceToFace); A-Life's own trader only at the door or window, where its
-- DOOR_TRADE is offered (a guest's choices and a visitor person's talk have no trade in them; its door trade is A-Life's
-- own, through the door, and left as it is).
function X.tradeKind(num, candidate, player)
    local kind = X.candidateTrader(candidate)
    local atDoor = candidate ~= nil and (candidate.kind == "door" or candidate.kind == "window")
    if kind == "alife" then return atDoor and kind or nil end
    if kind ~= "ours" then return nil end
    if candidate.kind == "guest" then return kind end
    local record = X.candidateRecord(candidate)
    local info = C.traderInfo(record)
    local knocking = type(info) == "table" and info.alife == true and info.phase == "waiting"
    if atDoor or knocking then return X.faceToFace(num, player, candidate.uid, record) and kind or nil end
    return kind
end

-- A-Life's prompt opened through our Trade button (X.trading = the player's number): straight to the trade. Ours at the
-- door: the door talk on our "Let's trade"; ours elsewhere: the talk, and the grid in it at once; A-Life's trader at the
-- door: its own trade first. Its own button (Talk to <name>) is A-Life's as it was.
function X.promptOpen(original, num, candidate, ...)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(num or 0) or nil
    local kind = (X.trading ~= nil and X.trading == num) and X.tradeKind(num, candidate, player) or nil
    if kind == nil then return original(num, candidate, ...) end
    if candidate.kind == "door" or candidate.kind == "window" then
        local client = ProjectALife and ProjectALife.SafehouseClient
        local saved = client and type(client.doorVisit) == "function" and client.doorVisit(num) or nil
        if saved ~= nil and saved.uid == candidate.uid and type(client.openDoor) == "function"
                and client.openDoor(num, saved, X.firstChoice[kind]) ~= false then
            return true
        end
        return original(num, candidate, ...)
    end
    local result = original(num, candidate, ...)
    if result == true and kind == "ours" then
        local ok, err = pcall(X.openFor, num, candidate.uid)
        if not ok then J.log("trade in conversation: opening the grid failed: " .. tostring(err)) end
    end
    return result
end

-- ---------------------------------------------------------------- the Trade button beside the prompt
-- One button per local player, made from A-Life's prompt button class (its look, its fade, its aiming rule, its click on
-- mouse-up; the plain button when its style fell back), beside A-Life's prompt for the same candidate: shown with it when
-- X.tradeKind says so (checked on each of its scans, the apply wrap), gone the moment A-Life's is (each frame). A player
-- on a joypad gets none (the prompt's own button talks).
X.tradeSlots = {}
X.tradeGap = 6                         -- between A-Life's prompt and ours

local function prompt()
    local p = ProjectALife and ProjectALife.TalkPrompt
    return type(p) == "table" and p or nil
end

local function promptSlot(num)
    local P = prompt()
    local slot = P and type(P.slots) == "table" and P.slots[num] or nil
    if type(slot) ~= "table" or type(slot.button) ~= "table" or slot.button.removed == true then return nil end
    return slot
end

function X.joypad(num)
    return type(JoypadState) == "table" and type(JoypadState.players) == "table" and JoypadState.players[(num or 0) + 1] ~= nil
end

-- Where the Trade button goes beside A-Life's prompt at talk = { x, y, w, h }: its right, or its left when the right runs
-- off the screen rect (screen = { x, y, w, h }, nil: no limit). Returns x, y.
function X.tradeSpot(talk, w, screen, gap)
    gap = gap or X.tradeGap
    local x = talk.x + talk.w + gap
    if screen ~= nil and x + w > screen.x + screen.w then
        local left = talk.x - gap - w
        if left >= screen.x then x = left else x = math.max(screen.x, screen.x + screen.w - w) end
    end
    return math.floor(x), math.floor(talk.y)
end

-- Each frame: follow A-Life's prompt (its spot, fade, tint, aiming), or hide with it.
function X.tradeFrame(button)
    local slot = button.slot
    local talk = promptSlot(slot.num)
    local shown = talk ~= nil and talk.candidate ~= nil and talk.candidate == slot.candidate and talk.button:isVisible()
    if not shown then
        slot.candidate = nil
        button:setVisible(false)
        return false
    end
    local tb = talk.button
    slot.alpha, slot.passive = talk.alpha, talk.passive
    slot.ar, slot.ag, slot.ab, slot.nr, slot.ng, slot.nb = talk.ar, talk.ag, talk.ab, talk.nr, talk.ng, talk.nb
    button.arrow = 0
    local P = prompt()
    local screen
    if type(P.screenRect) == "function" then
        local left, top, width, height = P.screenRect(slot.num)
        if left ~= nil then screen = { x = left, y = top, w = width, h = height } end
    end
    local x, y = X.tradeSpot({ x = tb:getX(), y = tb:getY(), w = tb.width, h = tb.height }, button.width, screen)
    button:setX(x)
    button:setY(y)
    if slot.passive ~= true and type(button.updateTooltip) == "function" then button:updateTooltip() end
    return true
end

function X.tradePrerender(self)
    local ok, err = pcall(X.tradeFrame, self)
    if not ok then
        self:setVisible(false)
        if not X.tradeFault then X.tradeFault = true J.log("trade in conversation: the Trade button failed: " .. tostring(err)) end
        return
    end
    local P = prompt()
    if P ~= nil and P.plain == true and ISButton ~= nil and type(ISButton.prerender) == "function" then ISButton.prerender(self) end
end

-- Clicked (on mouse-up, A-Life's class): A-Life's own click for its candidate, as the trade (X.promptOpen).
function X.tradeClick(slot, button)
    local candidate = slot.candidate
    slot.candidate = nil
    button:setVisible(false)
    local P, talk = prompt(), promptSlot(slot.num)
    if candidate == nil or talk == nil or talk.candidate ~= candidate or type(P.click) ~= "function" then return false end
    X.trading = slot.num
    local ok, err = pcall(P.click, talk, talk.button)
    X.trading = nil
    if not ok then J.log("trade in conversation: the Trade button's click failed: " .. tostring(err)) end
    return ok
end

function X.tradeSlot(num)
    local slot = X.tradeSlots[num]
    if slot ~= nil and slot.button.removed ~= true then return slot end
    local P = prompt()
    local class = P and type(P.buttonClass) == "function" and P.buttonClass() or nil
    if class == nil or UIFont == nil then return nil end
    slot = { num = num, alpha = 0, target = 1 }
    local button = class:new(0, 0, 80, 26, "", slot, X.tradeClick)
    button:initialise()
    button.slot = slot
    button.font = UIFont.Small
    button.prerender = X.tradePrerender
    if type(button.setWantMouseEvents) == "function" then button:setWantMouseEvents(false) end
    if type(button.enableAcceptColor) == "function" then button:enableAcceptColor() end
    button:addToUIManager()
    button:setVisible(false)
    slot.button = button
    X.tradeSlots[num] = slot
    return slot
end

-- After each of A-Life's prompt updates for a player: our Trade button shown for its candidate when a trade can happen
-- (X.tradeKind), else hidden.
function X.syncTrade(num, player, candidate)
    local talk = promptSlot(num)
    local kind = nil
    if candidate ~= nil and talk ~= nil and talk.candidate == candidate and not X.joypad(num) then
        kind = X.tradeKind(num, candidate, player)
    end
    local slot = X.tradeSlots[num]
    if kind == nil then
        if slot ~= nil then
            slot.candidate = nil
            slot.button:setVisible(false)
        end
        return false
    end
    slot = X.tradeSlot(num)
    if slot == nil then return false end
    slot.candidate, slot.kind = candidate, kind
    local P = prompt()
    local label = J.t("IGUI_ALJ_Trade_PromptTrade")
    if slot.label ~= label or slot.plain ~= (P.plain == true) then
        slot.label, slot.plain = label, P.plain == true
        slot.button:setTitle(label)
        slot.button.tooltip = J.t("IGUI_ALJ_Trade_PromptTip")
        if type(P.fit) == "function" then P.fit(slot, label, nil, nil, nil) end
    end
    if not slot.button:isVisible() then
        slot.button:setVisible(true)
        slot.button:bringToTop()
    end
    return true
end

-- ---------------------------------------------------------------- hooks (A-Life 1.4)
local function hide(original)
    return function(self, ...)
        local a, b = original(self, ...)
        if X.dockedOn(self) then X.hideRows(self) end
        local ok, err = pcall(X.syncQuick, self)
        if not ok and not X.quickFault then X.quickFault = true J.log("trade in conversation: the quick button failed: " .. tostring(err)) end
        return a, b
    end
end

-- The talk windows' side of the grid and the quick button: Trade (hand_gifts) and Equip (equip) both open the grid in the
-- conversation and both read the quick button, so either one on installs these.
J.addInstaller("talk_grid", function()
    if not (J.enabled("hand_gifts") or J.enabled("equip")) then return J.NOTHING_TO_INSTALL end
    J.wrap("talk_grid", "ProjectALife.TalkCinema.Window", "refreshChoices", hide)
    J.wrap("talk_grid", "ProjectALife.TalkMenu.Window", "refreshChoices", hide)
    -- (its tabs call TalkMenu.Window.selectTopic and its Leave button TalkMenu.Window.close, read when the window is made)
    J.wrap("talk_grid", "ProjectALife.TalkMenu.Window", "selectTopic", function(original)
        return function(self, ...)
            if X.dockedOn(self) then X.back() end
            return original(self, ...)
        end
    end)
    J.wrap("talk_grid", "ProjectALife.TalkMenu.Window", "close", function(original)
        return function(self, ...)
            local G = J.GiftWindow
            if X.dockedOn(self) or (G.besideOf == self and G.window ~= nil) then pcall(G.close, G.window) end
            return original(self, ...)
        end
    end)
    J.wrap("talk_grid", "ProjectALife.TalkCinema.Window", "isKeyConsumed", function(original)
        return function(self, key, ...)
            if X.dockedOn(self) then return Keyboard ~= nil and key == Keyboard.KEY_ESCAPE end
            return original(self, key, ...)
        end
    end)
    J.wrap("talk_grid", "ProjectALife.TalkCinema.Window", "onKeyPress", function(original)
        return function(self, key, ...)
            if X.dockedOn(self) then return end
            return original(self, key, ...)
        end
    end)
    J.wrap("talk_grid", "ProjectALife.TalkCinema.Window", "onKeyRelease", function(original)
        return function(self, key, ...)
            if X.dockedOn(self) then
                if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then X.back() end
                return
            end
            return original(self, key, ...)
        end
    end)
    -- A-Life 1.5's talk window (UI2Talk.Window, its default) derives from TalkMenu.Window and has its own refreshChoices,
    -- selectTopic and keys, so the wraps above don't reach those. They needn't: it draws its rows itself (no Leave button to
    -- share, no column to dock in: X.open puts the grid beside it, and there's no quick button), and its close goes through
    -- TalkMenu.Window.close (wrapped above). What it lacks is Esc: it takes Esc to close the conversation, so while the grid
    -- is beside it Esc goes back to the talk instead, as the grid's Back does. Its own override only, so nothing runs twice.
    local ui2 = J.resolve("ProjectALife.UI2Talk.Window")
    if type(ui2) == "table" and type(rawget(ui2, "onKeyRelease")) == "function" then
        J.wrap("talk_grid", "ProjectALife.UI2Talk.Window", "onKeyRelease", X.ui2KeyRelease)
    end
end)

-- The Trade window beside this talk window.
function X.besideOn(panel)
    local G = J.GiftWindow
    return panel ~= nil and G.besideOf == panel and G.window ~= nil
end

function X.ui2KeyRelease(original)
    return function(self, key, ...)
        if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE and X.besideOn(self) then
            X.backTo(panelPlayer(self), self.uid)
            return
        end
        return original(self, key, ...)
    end
end

-- Trade's own: A-Life's Trade chip on our trade choices, and the prompt under a trader.
J.addInstaller("hand_gifts_talk", function()
    if not J.enabled("hand_gifts") then return J.NOTHING_TO_INSTALL end
    local cinema = ProjectALife.TalkCinema
    if type(cinema) == "table" and type(cinema.barterIds) == "table" then
        for id in pairs(X.ids) do cinema.barterIds[id] = true end
        if type(cinema.chipCache) == "table" then for id in pairs(X.ids) do cinema.chipCache[id] = nil end end
    end
    J.wrap("hand_gifts_talk", "ProjectALife.TalkPrompt", "apply", function(original)
        return function(num, player, candidate, ...)
            local shown = original(num, player, candidate, ...)
            local ok, err = pcall(X.syncTrade, num, player, candidate)
            if not ok and not X.tradeFault then X.tradeFault = true J.log("trade in conversation: the Trade button failed: " .. tostring(err)) end
            return shown
        end
    end)
    J.wrap("hand_gifts_talk", "ProjectALife.TalkPrompt", "open", function(original)
        return function(num, candidate, ...) return X.promptOpen(original, num, candidate, ...) end
    end)
    -- Our traders' lines bring the prompt up as a question would (A-Life notes only lines ending in "?").
    J.wrap("hand_gifts_talk", "ProjectALife.TalkPrompt", "note", function(original)
        return function(shell, text, kind, uid, ...)
            if kind ~= "ambient" and type(text) == "string" and J.enabled("hand_gifts") then
                local id = uid
                if (id == nil or tostring(id) == "") and shell ~= nil then id = J.shellUid(shell) end
                if id ~= nil and X.candidateTrader({ uid = tostring(id) }) == "ours" then text = "?" end
            end
            return original(shell, text, kind, uid, ...)
        end
    end)
end)

if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if X.docked == nil and J.GiftWindow.besideOf == nil then return end
        pcall(X.watch)
    end)
end

return X
