-- A-Life 1.5's Journal resizes (docs/tuning.md, "The Journal resizes and holds My people"). Its window
-- (UI2Missions.Journal) is made fixed-size and re-centred at A-Life's size whenever the text scale or the screen changes;
-- with Jeem it gets the game's resize handles (the corner and the bottom edge, with a small grip drawn in the corner), a
-- minimum (A-Life's own smallest journal, or what a tab of ours asks for: JS.want), and the size and place the player
-- leaves it at are kept for them (Services/WindowGeom.lua, window "journal") and put back when it opens, after A-Life's
-- own re-size, made to fit the screen. A-Life's tabs draw from the window's width and height every frame, so they follow.
-- A tab of ours that holds the game's own controls asks for the journal to be drawn under its children (JS.drawUnder):
-- A-Life draws everything in render, which the game runs after the children, so it would paint over them.
-- On A-Life 1.4.6 (no Journal window) nothing is installed.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/WindowGeom"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local Geo = J.WindowGeom

local JS = J.JournalSize or {}
J.JournalSize = JS

JS.geomId = "journal"          -- its line in the saved places' file
JS.alifeMinW, JS.alifeMinH = 640, 440   -- A-Life's smallest journal (JournalUi.size's floor), scaled by its text scale
JS.chromeButtons = { "closeButton", "collapseButton", "pinButton", "infoButton" }
JS.wants = JS.wants or {}      -- id -> fn(win, sw, sh): w, h the journal must be at least
JS.under = JS.under or {}      -- id -> fn(win): true while the journal must be drawn under its children

local function alife() return type(ProjectALife) == "table" and ProjectALife or nil end

-- A-Life's journal module (UI2Missions) when it has the Journal window, else nil.
function JS.missions()
    local A = alife()
    local M = A and A.UI2Missions or nil
    if type(M) ~= "table" or type(M.Journal) ~= "table" then return nil end
    return M
end

-- The screen as A-Life measures it (UI2Hud.screen), else the game's.
function JS.screen()
    local A = alife()
    local hud = A and A.UI2Hud or nil
    if type(hud) == "table" and type(hud.screen) == "function" then
        local ok, sw, sh = pcall(hud.screen)
        if ok and tonumber(sw) and tonumber(sh) then return tonumber(sw), tonumber(sh) end
    end
    local core = getCore()
    return core:getScreenWidth(), core:getScreenHeight()
end

local function journalUi()
    local A = alife()
    local ui = A and A.JournalUi or nil
    return type(ui) == "table" and ui or nil
end

-- A size at A-Life's text scale (JournalUi.px).
function JS.px(v)
    local ui = journalUi()
    if ui ~= nil and type(ui.px) == "function" then
        local ok, out = pcall(ui.px, v)
        if ok and tonumber(out) then return tonumber(out) end
    end
    return J.Chrome15.px(v)
end

-- The gap A-Life keeps between its journal and the screen's edges (JournalUi.margin).
function JS.margin()
    local ui = journalUi()
    if ui ~= nil and type(ui.margin) == "function" then
        local ok, out = pcall(ui.margin)
        if ok and tonumber(out) then return tonumber(out) end
    end
    return 20
end

-- A tab of ours asks for a bigger minimum: fn(win, sw, sh) returns w, h (nil: nothing asked). fn nil takes it back.
function JS.want(id, fn) JS.wants[id] = type(fn) == "function" and fn or nil end

-- A tab of ours draws children inside the journal: fn(win) says when the journal must be drawn under them.
function JS.drawUnder(id, fn) JS.under[id] = type(fn) == "function" and fn or nil end

function JS.isUnder(win)
    for _, fn in pairs(JS.under) do
        local ok, yes = pcall(fn, win)
        if ok and yes == true then return true end
    end
    return false
end

-- The smallest the journal may be on this screen: A-Life's own floor and every tab's ask, never past the screen less
-- A-Life's margins.
function JS.minFor(win, sw, sh)
    if sw == nil then sw, sh = JS.screen() end
    local m = JS.margin()
    local roomW, roomH = math.max(1, sw - 2 * m), math.max(1, sh - 2 * m)
    local w, h = math.min(JS.px(JS.alifeMinW), roomW), math.min(JS.px(JS.alifeMinH), roomH)
    for _, fn in pairs(JS.wants) do
        local ok, ww, wh = pcall(fn, win, sw, sh)
        if ok then
            w = math.max(w, tonumber(ww) or 0)
            h = math.max(h, tonumber(wh) or 0)
        end
    end
    return math.floor(math.min(w, roomW)), math.floor(math.min(h, roomH))
end

function JS.applyMin(win, sw, sh)
    local w, h = JS.minFor(win, sw, sh)
    win.minimumWidth, win.minimumHeight = w, h
    return w, h
end

local function set(win, g)
    J.call(win, "setWidth", g.w)
    J.call(win, "setHeight", g.h)
    J.call(win, "setX", g.x)
    J.call(win, "setY", g.y)
end

local function player() return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil end

-- Where the journal goes: the player's saved place and size made to fit this screen and the minimum; with none, where
-- A-Life put it, grown to the minimum and kept on the screen. Returns the geometry it set.
function JS.place(win, sw, sh)
    if sw == nil then sw, sh = JS.screen() end
    local minW, minH = JS.applyMin(win, sw, sh)
    local g = Geo.restore(Geo.read(JS.geomId, player()), minW, minH, sw, sh)
    if g == nil then
        g = Geo.geometry(win)
        if g == nil then return nil end
        local grow = g.w < minW or g.h < minH
        g.w, g.h = math.max(g.w, minW), math.max(g.h, minH)
        if grow then g.x, g.y = math.floor((sw - g.w) / 2), math.floor((sh - g.h) / 2) end
        g = Geo.restore(g, minW, minH, sw, sh)
    end
    set(win, g)
    return g
end

-- Keep the journal's place and size for the player (not while JS.noSave: the tests' and the full test's sizes).
function JS.save(win)
    local g = Geo.geometry(win)
    if g == nil or JS.noSave then return false end
    return Geo.save(JS.geomId, player(), g)
end

local function same(a, b)
    return a ~= nil and b ~= nil and a.x == b.x and a.y == b.y and a.w == b.w and a.h == b.h
end

-- After A-Life's update each frame: just opened, A-Life re-sized it (text scale, screen), or it's under its minimum (a tab
-- of ours asks for more room than it has): the player's size goes back on (JS.place); otherwise a size or place the player
-- gave it (a drag of a handle or the window) is kept once the drag is over. Returns what it did ("placed", "dragging",
-- "saved") or nil.
function JS.after(win, before)
    local sw, sh = JS.screen()
    local minW, minH = JS.applyMin(win, sw, sh)
    local now = Geo.geometry(win)
    if now == nil then return nil end
    local small = (now.w < minW or now.h < minH) and not Geo.dragging(win)
    if win.jimmySeen == nil or not same(before, now) or small then
        JS.place(win, sw, sh)
        win.jimmySeen = Geo.geometry(win)
        return "placed"
    end
    if Geo.dragging(win) then return "dragging" end
    if not same(win.jimmySeen, now) then
        win.jimmySeen = now
        JS.save(win)
        return "saved"
    end
    return nil
end

-- A small grip in the corner the journal is dragged by (Chrome15's, as our own windows have).
function JS.grip(win)
    if win.resizable ~= true then return false end
    J.Chrome15.grip(win)
    return true
end

-- ---------------------------------------------------------------- hooks
function JS.createChildrenWrap(original)
    return function(self, ...)
        local r = original(self, ...)
        pcall(function()
            self:setResizable(true)
            -- (the game's title-bar buttons: A-Life paints its own header over them, so they were never seen, only clicked)
            for _, name in ipairs(JS.chromeButtons) do
                local b = self[name]
                if type(b) == "table" then J.call(b, "setVisible", false) end
            end
            JS.applyMin(self)
        end)
        return r
    end
end

function JS.updateWrap(original)
    return function(self, ...)
        local before = Geo.geometry(self)
        local r = original(self, ...)
        local ok, err = pcall(JS.after, self, before)
        if not ok and not JS.failed then
            JS.failed = true
            J.log("journal size failed: " .. tostring(err))
        end
        return r
    end
end

function JS.drawJournal(win)
    local M = JS.missions()
    if M == nil or type(M.drawJournal) ~= "function" then return false end
    local ok, err = pcall(M.drawJournal, win)
    if not ok and not JS.drawFailed then
        JS.drawFailed = true
        J.log("journal drawn under its children failed: " .. tostring(err))
    end
    return ok
end

-- The decision is made once a frame, at prerender, and kept for render (win.jimmyUnder): drawing can change what isUnder
-- answers (our tab takes its panel off the journal for People), and the journal must be drawn once, its animations
-- (Kit.tick) stepped once.
function JS.prerenderWrap(original)
    return function(self, ...)
        local r = original(self, ...)
        local under = JS.isUnder(self)
        self.jimmyUnder = under
        if under then JS.drawJournal(self) end
        return r
    end
end

function JS.renderWrap(original)
    return function(self, ...)
        local r
        local under = self.jimmyUnder
        self.jimmyUnder = nil
        if under == nil then under = JS.isUnder(self) end
        if not under then r = original(self, ...) end
        pcall(JS.grip, self)
        return r
    end
end

function JS.install()
    local M = JS.missions()
    if M == nil then return J.NOTHING_TO_INSTALL end
    local Win = M.Journal
    for _, fn in ipairs({ "createChildren", "update", "prerender", "render" }) do
        if type(Win[fn]) ~= "function" then return J.NOTHING_TO_INSTALL end
    end
    J.wrap("journal_size", "ProjectALife.UI2Missions.Journal", "createChildren", JS.createChildrenWrap)
    J.wrap("journal_size", "ProjectALife.UI2Missions.Journal", "update", JS.updateWrap)
    J.wrap("journal_size", "ProjectALife.UI2Missions.Journal", "prerender", JS.prerenderWrap)
    J.wrap("journal_size", "ProjectALife.UI2Missions.Journal", "render", JS.renderWrap)
    return true
end

J.addInstaller("journal_size", function() return JS.install() end)

return JS
