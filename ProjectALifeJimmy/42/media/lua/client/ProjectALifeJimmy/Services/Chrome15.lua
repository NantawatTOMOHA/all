-- Project A-Life 1.5's window chrome for our windows (docs/tuning.md, "A-Life 1.5: our windows wear its chrome").
-- A-Life 1.5 draws its own windows with UI2Chrome (a solid plate with a cut corner, a caps title, chip close buttons,
-- caps buttons, wells, section rules), coloured by UI2Theme's skins (three themes, its UI_Theme option), faded by its talk
-- opacity and sized by its text scale (TalkUi). Where all of that is there, our windows wear the same; where it isn't
-- (A-Life 1.4.6) every function here answers false or hands back what it was given, so the windows keep their old look.
-- Nothing of A-Life's is copied: every call goes to its own functions, looked up when it's made.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local C = J.Chrome15 or {}
J.Chrome15 = C

local function alife() return type(ProjectALife) == "table" and ProjectALife or nil end

-- A-Life's chrome, theme and drawing kit, or nil where one of them (or a function we call on it) is missing.
function C.parts()
    local A = alife()
    if A == nil then return nil end
    local Ch, T, K = A.UI2Chrome, A.UI2Theme, A.UI2Kit
    if type(Ch) ~= "table" or type(T) ~= "table" or type(K) ~= "table" then return nil end
    if type(Ch.skinWindow) ~= "function" or type(Ch.framePre) ~= "function" or type(Ch.framePost) ~= "function"
            or type(Ch.skinButton) ~= "function" or type(T.skin) ~= "function" or type(K.rect) ~= "function" then
        return nil
    end
    return Ch, T, K
end

-- Is A-Life 1.5's chrome there?
function C.on() return C.parts() ~= nil end

-- A skin of its theme ("chrome": its window colours, "ui": the roles text, accent, danger, ...), or nil.
function C.skin(surface)
    local _, T = C.parts()
    if T == nil then return nil end
    local ok, skin = pcall(T.skin, surface)
    return ok and type(skin) == "table" and skin or nil
end

local function talkUi()
    local A = alife()
    local ui = A and A.TalkUi or nil
    return type(ui) == "table" and ui or nil
end

-- Its talk opacity (0.4 .. 1); 1 without the chrome.
function C.opacity()
    if not C.on() then return 1 end
    local ui = talkUi()
    if ui == nil or type(ui.opacity) ~= "function" then return 1 end
    local ok, v = pcall(ui.opacity)
    v = ok and tonumber(v) or nil
    return v and math.max(0.2, math.min(1, v)) or 1
end

-- A size scaled by its text scale (Chrome.px); v without the chrome.
function C.px(v)
    local Ch = C.parts()
    if Ch == nil or type(Ch.px) ~= "function" then return v end
    local ok, out = pcall(Ch.px, v)
    return ok and tonumber(out) or v
end

-- Its text scale (1, 1.25, 1.5 or 2); 1 without the chrome.
function C.scale()
    local ui = talkUi()
    if not C.on() or ui == nil or type(ui.textScale) ~= "function" then return 1 end
    local ok, v = pcall(ui.textScale)
    return ok and tonumber(v) or 1
end

-- The font A-Life draws for font at its text scale (TalkUi.font); font itself without the chrome or at scale 1. Kept per
-- font until its text scale changes (C.scaled empties it): every UIFont read of a window file comes here, each frame.
C.fontCache = C.fontCache or {}
function C.font(font)
    if font == nil then return font end
    local ui = talkUi()
    if ui == nil or type(ui.font) ~= "function" then return font end
    local hit = C.fontCache[font]
    if hit ~= nil then return hit end
    if not C.on() then return font end
    local ok, out = pcall(ui.font, font)
    out = ok and out or font
    C.fontCache[font] = out
    return out
end

-- The game's fonts through C.font: a window file says `local UIFont = J.Chrome15.fonts`, so every font it draws or
-- measures follows A-Life's text scale on 1.5, and is the game's own on 1.4.6. (Fonts handed to A-Life's chrome must be
-- the game's own: it scales them itself; the wrappers below never take one.)
C.fonts = C.fonts or setmetatable({}, { __index = function(_, key)
    local fonts = UIFont
    return C.font(type(fonts) ~= "nil" and fonts[key] or nil)
end })

local function game(name) return type(UIFont) ~= "nil" and UIFont[name] or nil end

-- A font's height as it is (pass a font from C.fonts, or C.font(...): this doesn't scale it again).
function C.fontH(font)
    local ok, h = pcall(function() return getTextManager():getFontHeight(font) end)
    return ok and tonumber(h) or 16
end

-- One of our colours ({ r, g, b } as a list, Style's) as A-Life's colour table, for the call it's handed to: one of a few
-- scratch tables taken in turn, so nothing is kept per colour (the hover tag's lines bring new ones twice a second) and a
-- call given two colours still gets two tables.
C.rgbScratch = { {}, {}, {}, {} }
C.rgbNext = 0
function C.rgb(c)
    if type(c) ~= "table" then return nil end
    if c.r ~= nil then return c end
    C.rgbNext = C.rgbNext % #C.rgbScratch + 1
    local out = C.rgbScratch[C.rgbNext]
    out.r, out.g, out.b, out.a = c[1] or 1, c[2] or 1, c[3] or 1, 1
    return out
end

-- ---------------------------------------------------------------- windows
-- The window as A-Life 1.5 draws its own (Pattern B, its Field Radio window): the title bar's close / collapse / pin /
-- info buttons as its chips (Chrome.skinWindow, own: we draw the frame), its plate and caps title under everything
-- (C.windowPre, Chrome.framePre) and its focus edge over it (C.windowPost). A window that still has the game's
-- prerender / render gets ours; one with its own calls C.windowPre / C.windowPost in place of the game's. The title bar
-- is as tall as the scaled title font. The chips are made with the window's children, so a window not yet on screen is
-- skinned when they are. False (nothing done) without the chrome.
function C.window(window)
    if window == nil then return false end
    local Ch = C.parts()
    if Ch == nil then return false end
    window.jimmyChrome = true
    window.titleFontHgt = C.fontH(C.font(game("Small")))
    local Win = ISCollapsableWindow
    if Win ~= nil then
        if window.prerender == Win.prerender then window.prerender = C.windowPre end
        if window.render == Win.render then window.render = C.windowPost end
    end
    if window.closeButton ~= nil then
        pcall(Ch.skinWindow, window, true)
    elseif rawget(window, "createChildren") == nil then
        window.createChildren = function(self)
            if Win ~= nil and type(Win.createChildren) == "function" then Win.createChildren(self) end
            local chrome = C.parts()
            if chrome ~= nil then pcall(chrome.skinWindow, self, true) end
        end
    end
    C.hookScale()
    return true
end

-- Skin the chips again (after a text-scale change: their size follows the title bar).
function C.reskin(window)
    local Ch = C.parts()
    if Ch == nil or window == nil or window.jimmyChrome ~= true then return false end
    window.titleFontHgt = C.fontH(C.font(game("Small")))
    if window.closeButton ~= nil then pcall(Ch.skinWindow, window, true) end
    return true
end

-- In place of ISCollapsableWindow.prerender: A-Life's plate and title on a chromed window, the game's frame otherwise.
function C.windowPre(self)
    local Ch = self.jimmyChrome == true and C.parts() or nil
    if Ch == nil then
        local Win = ISCollapsableWindow
        if Win ~= nil and type(Win.prerender) == "function" then Win.prerender(self) end
        return false
    end
    local St = J.Style
    if St ~= nil and type(St.sync15) == "function" then St.sync15() end   -- (its theme changed while the window is open)
    pcall(Ch.framePre, self)
    return true
end

-- In place of ISCollapsableWindow.render: A-Life's focus edge, and a small grip in the corner a resizable window is
-- dragged by (A-Life's own windows don't resize; the game's grip would sit on the plate).
function C.windowPost(self)
    local Ch = self.jimmyChrome == true and C.parts() or nil
    if Ch == nil then
        local Win = ISCollapsableWindow
        if Win ~= nil and type(Win.render) == "function" then Win.render(self) end
        return false
    end
    pcall(Ch.framePost, self)
    if self.resizable == true and self.isCollapsed ~= true then pcall(C.grip, self) end
    return true
end

function C.grip(self)
    local K = C.skin("chrome")
    local _, _, Kit = C.parts()
    if K == nil or Kit == nil then return end
    local a, s = C.opacity(), C.px(10)
    local x, y = self.width - s - 4, self.height - s - 4
    for i = 0, 2 do
        local step = math.floor(s * i / 3)
        Kit.rect(self, x + step, y + s - 1, s - step, 1, K.optKeyEdge, 0.6 * a)
        Kit.rect(self, x + s - 1, y + step, 1, s - step, K.optKeyEdge, 0.6 * a)
    end
end

-- ---------------------------------------------------------------- controls
-- An ISButton drawn as A-Life's (Chrome.skinButton: caps, kind "primary" / "warm" / "danger" / nil). False without the
-- chrome, or for a button with an image (A-Life leaves those alone).
function C.button(btn, kind)
    local Ch = C.parts()
    if Ch == nil or btn == nil or (btn.image ~= nil and btn.image ~= false) then return false end
    local ok = pcall(Ch.skinButton, btn, kind)
    return ok and rawget(btn, "prerender") ~= nil
end

-- An ISButton drawn as one of A-Life's tabs (Chrome.skinTab); picked marks the one showing.
function C.tab(btn, picked)
    local Ch = C.parts()
    if Ch == nil or btn == nil or type(Ch.skinTab) ~= "function" then return false end
    pcall(Ch.skinTab, btn)
    btn.chromeOn = picked == true
    return true
end

-- A button's width for its text drawn in A-Life's caps (Chrome.buttonWidth), never under old; old without the chrome.
function C.buttonW(text, old)
    local Ch = C.parts()
    if Ch == nil or type(Ch.buttonWidth) ~= "function" then return old end
    local ok, w = pcall(Ch.buttonWidth, tostring(text or ""), game("Small"))
    return math.max(tonumber(old) or 0, ok and tonumber(w) or 0)
end

-- ---------------------------------------------------------------- drawing (each answers false without the chrome)
local function call(name, ...)
    local Ch = C.parts()
    if Ch == nil or type(Ch[name]) ~= "function" then return false end
    local ok, a, b = pcall(Ch[name], ...)
    if not ok then return false end
    return a == nil and true or a, b
end

-- An inset box (Chrome.well).
function C.well(el, x, y, w, h) return call("well", el, x, y, w, h, C.opacity()) end

-- A caps section heading with its rule to w (Chrome.section); returns the height it takes.
function C.section(el, x, y, w, label, color)
    local K = C.skin("chrome")
    return call("section", el, x, y, w, tostring(label or ""), C.opacity(), game("Small"), color and C.rgb(color) or (K and K.dim))
end

-- A rule with its accent at the left (Chrome.divider).
function C.divider(el, x, y, w) return call("divider", el, x, y, w, C.opacity()) end

-- A caps name tag (Chrome.heading, the medium font); returns its width and height.
function C.heading(el, x, y, label) return call("heading", el, x, y, tostring(label or ""), C.opacity(), game("Medium")) end

-- The height C.heading draws at (Chrome.heading's: 30 scaled, or the scaled medium font and 10).
function C.headingH() return math.max(C.px(30), C.fontH(C.font(game("Medium"))) + C.px(10)) end

-- A list row's highlight (Chrome.rowSoft): state 0 idle, 1 under the mouse, 2 picked.
function C.rowSoft(el, x, y, w, h, state) return call("rowSoft", el, x, y, w, h, state or 0, C.opacity()) end

-- A caps badge in a colour of ours (Chrome.badge); returns its width.
function C.badge(el, x, y, h, label, color) return call("badge", el, x, y, h, tostring(label or ""), C.rgb(color), C.opacity(), game("Small")) end

function C.badgeW(label)
    local Ch = C.parts()
    if Ch == nil or type(Ch.badgeWidth) ~= "function" then return nil end
    local ok, w = pcall(Ch.badgeWidth, tostring(label or ""), game("Small"))
    return ok and tonumber(w) or nil
end

-- A value bar in a colour of ours (Chrome.bar).
function C.bar(el, x, y, w, h, value, color) return call("bar", el, x, y, w, h, value, C.rgb(color), C.opacity()) end

-- A plate of its own (Chrome.window): for a panel that is a window to the player (the land tool's bar).
function C.plate(el, x, y, w, h) return call("window", el, x, y, w, h, C.opacity(), { cut = C.px(10) }) end

-- A key chip ending at x (Chrome.closeKey: "Esc"); returns its left edge and width.
function C.closeKey(el, x, y, h, label) return call("closeKey", el, x, y, h, tostring(label or ""), C.opacity()) end

-- ---------------------------------------------------------------- text scale
-- Our windows lay themselves out again when A-Life's text scale changes, as its own do: C.onScale(id, fn) keeps one
-- function per window (fn(scale), in a pcall); one listener of A-Life's (TalkUi.onTextScale) runs them all.
C.scaleListeners = C.scaleListeners or {}

function C.onScale(id, fn)
    if id == nil then return false end
    C.scaleListeners[id] = type(fn) == "function" and fn or nil
    C.hookScale()
    return true
end

function C.scaled(scale)
    C.fontCache = {}
    local n = 0
    for id, fn in pairs(C.scaleListeners) do
        local ok, err = pcall(fn, scale)
        if ok then n = n + 1 else J.log("window " .. tostring(id) .. " could not take the new text size: " .. tostring(err)) end
    end
    return n
end

function C.hookScale()
    if C.hooked then return true end
    local ui = talkUi()
    if not C.on() or ui == nil or type(ui.onTextScale) ~= "function" then return false end
    local ok = pcall(ui.onTextScale, C.scaled)
    C.hooked = ok
    C.fontCache = {}
    return ok
end

if Events ~= nil and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(C.hookScale) end) end

return C
