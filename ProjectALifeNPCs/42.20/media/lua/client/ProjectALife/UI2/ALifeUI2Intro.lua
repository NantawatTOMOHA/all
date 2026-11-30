require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Pos"

ProjectALife = ProjectALife or {}

local Intro = {
    count = 3, index = 1, card = nil, startAt = nil, delayMs = 7000, done = false,
    metrics = { shown = 0, finished = 0, skipped = 0 },
}
ProjectALife.UI2Intro = Intro

function Intro.px(value)
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.px) == "function" then return ui.px(value) end
    return value
end

function Intro.text(index)
    local Text = ProjectALife.Text
    if index == 1 then
        return Text.ui("Talk"), Text.ui("Click the Talk tag by a nearby NPC"), Text.ui("Right-click works too")
    elseif index == 2 then
        return Text.ui("Reputation"), Text.ui("Every faction remembers what you do"), Text.ui("See it in the Reputation tab")
    end
    return Text.ui("Preset"), Text.ui("Your world preset is set in Sandbox"), Text.ui("Project A-Life page, at world creation")
end

function Intro.mode()
    return ProjectALife.UI2Prefs.get("intro") or "once"
end

function Intro.due()
    local mode = Intro.mode()
    if mode == "off" then return false end
    if mode == "always" then return true end
    return not ProjectALife.UI2Prefs.introSeen()
end

function Intro.layout(sw, sh)
    local Kit, px = ProjectALife.UI2Kit, Intro.px
    local pad = px(14)
    local w = math.max(px(300), math.min(px(420), math.floor(sw * 0.4)))
    local title, line, more = Intro.text(Intro.index)
    local small, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local lines = Kit.wrap(UIFont.Medium, line, w - pad * 2)
    local extra = Kit.wrap(UIFont.Small, more or "", w - pad * 2)
    local L = { w = w, pad = pad, title = string.upper(title), lines = lines, extra = extra, small = small, med = med }
    L.lineY = pad + small + px(8)
    L.extraY = L.lineY + #lines * (med + 2) + px(4)
    L.footY = L.extraY + #extra * (small + 2) + px(10)
    L.h = L.footY + small + pad
    L.x = math.floor((sw - w) / 2)
    L.y = math.floor(sh - L.h - px(150))
    if ProjectALife.UIPos ~= nil then L.x, L.y = ProjectALife.UIPos.shift("intro", L.x, L.y, L.w, L.h) end
    L.skipLabel = string.upper(ProjectALife.Text.ui("Skip"))
    L.skipW = Kit.measure(UIFont.Small, L.skipLabel) + px(16)
    L.skipH = small + px(6)
    L.skipX = w - pad - L.skipW
    L.skipY = L.footY - px(3)
    return L
end

function Intro.hitSkip(L, x, y)
    return x >= L.skipX and x <= L.skipX + L.skipW and y >= L.skipY and y <= L.skipY + L.skipH
end

function Intro.paint(el, L, a, mouseX, mouseY)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("startpick")
    local pad = L.pad
    local cut = Intro.px(10)
    Ch.cutBR(el, 0, 0, L.w, L.h, cut, K.optPlate, 0.9 * a)
    Ch.frameBR(el, 0, 0, L.w, L.h, cut, K.line, 0.95 * a)
    Kit.rect(el, 0, 0, Intro.px(64), 2, K.optSelect, a)
    Kit.rect(el, 0, 0, 2, Intro.px(18), K.optSelect, a)
    Ch.boldText(el, L.title, pad, pad, K.optCyan, a, UIFont.Small)
    local pager = tostring(Intro.index) .. "/" .. tostring(Intro.count)
    Kit.textRight(el, pager, L.w - pad - Intro.px(10), pad, K.dim, a)
    Kit.chevron(el, L.w - pad - Intro.px(6), pad + math.floor(L.small / 2) - 3, 6, "right", K.dim, a)
    for index, text in ipairs(L.lines) do
        Ch.softText(el, text, pad, L.lineY + (index - 1) * (L.med + 2), K.text, a, UIFont.Medium)
    end
    for index, text in ipairs(L.extra) do
        Kit.text(el, text, pad, L.extraY + (index - 1) * (L.small + 2), K.dim, a)
    end
    local hot = mouseX ~= nil and Intro.hitSkip(L, mouseX, mouseY)
    Ch.button(el, L.skipX, L.skipY, L.skipW, L.skipH, L.skipLabel, "ghost", hot, a, UIFont.Small)
    Kit.text(el, string.upper(ProjectALife.Text.ui("Click for next")), pad, L.footY, K.faint, a)
    for index = 1, Intro.count do
        local on = index == Intro.index
        Ch.cutBR(el, pad + (index - 1) * Intro.px(16), L.h - Intro.px(8), Intro.px(12), 3, 2, on and K.optSelect or K.faint, on and a or 0.5 * a)
    end
end

function Intro.finish(skipped)
    Intro.done = true
    Intro.metrics.finished = Intro.metrics.finished + 1
    if skipped then Intro.metrics.skipped = Intro.metrics.skipped + 1 end
    ProjectALife.UI2Prefs.markIntroSeen()
    Intro.close()
end

function Intro.close()
    local card = Intro.card
    Intro.card = nil
    if card ~= nil then pcall(function() card:removeFromUIManager() end) end
end

function Intro.advance()
    if Intro.index >= Intro.count then return Intro.finish(false) end
    Intro.index = Intro.index + 1
end

function Intro.onMouseDown(self, x, y)
    if Intro.hitSkip(Intro.L or Intro.layout(self.width, self.height), x, y) then
        Intro.finish(true)
    else
        Intro.advance()
    end
    return true
end

function Intro.onRightMouseDown()
    Intro.finish(true)
    return true
end

function Intro.isKeyConsumed(_, key)
    return Keyboard ~= nil and (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) and (key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_SPACE or key == Keyboard.KEY_RETURN)
end

function Intro.onKeyRelease(_, key)
    if Keyboard == nil or not (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) then return end
    if key == Keyboard.KEY_ESCAPE then Intro.finish(true)
    elseif key == Keyboard.KEY_SPACE or key == Keyboard.KEY_RETURN then Intro.advance() end
end

function Intro.onDeath()
    if not (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) then return end
    Intro.done = true
    Intro.close()
end

function Intro.prerender(self)
    local core = getCore()
    local L = Intro.layout(core:getScreenWidth(), core:getScreenHeight())
    Intro.L = L
    if self.x ~= L.x or self.y ~= L.y then self:setX(L.x); self:setY(L.y) end
    if self.width ~= L.w or self.height ~= L.h then self:setWidth(L.w); self:setHeight(L.h) end
end

function Intro.render(self)
    local L = Intro.L
    if L == nil then return end
    local mx, my = self:getMouseX(), self:getMouseY()
    local inside = mx >= 0 and my >= 0 and mx <= self.width and my <= self.height
    Intro.paint(self, L, ProjectALife.TalkUi.opacity(), inside and mx or nil, my)
end

function Intro.class()
    if Intro.Card ~= nil then return Intro.Card end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeUI2IntroCard")
    class.prerender, class.render = Intro.prerender, Intro.render
    class.onMouseDown, class.onRightMouseDown = Intro.onMouseDown, Intro.onRightMouseDown
    class.isKeyConsumed, class.onKeyRelease = Intro.isKeyConsumed, Intro.onKeyRelease
    Intro.Card = class
    return class
end

function Intro.open()
    if Intro.card ~= nil then return Intro.card end
    local class = Intro.class()
    if class == nil then return nil end
    local core = getCore()
    local L = Intro.layout(core:getScreenWidth(), core:getScreenHeight())
    Intro.L = L
    local card = class:new(L.x, L.y, L.w, L.h)
    card:initialise()
    if type(card.setWantKeyEvents) == "function" then card:setWantKeyEvents(true) end
    card.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    card.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    card:addToUIManager()
    card:setVisible(true)
    Intro.card = card
    Intro.metrics.shown = Intro.metrics.shown + 1
    return card
end

function Intro.step(_, _, _, _, now)
    if Intro.done or Intro.card ~= nil then return end
    if Intro.startAt == nil or now < Intro.startAt then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return end
    local ok, pad = pcall(function() return player:getJoypadBind() end)
    if ok and type(pad) == "number" and pad >= 0 then Intro.done = true; return end
    if not Intro.due() then Intro.done = true; return end
    Intro.open()
end

function Intro.onStart()
    Intro.index, Intro.done = 1, false
    Intro.close()
    Intro.startAt = ProjectALife.UI2Kit.now() + Intro.delayMs
end

ProjectALife.UI2Hud.register("intro", 45, Intro.step)
if ProjectALife.UIPos ~= nil then
    ProjectALife.UIPos.panel("intro", function()
        local card = Intro.card
        if card == nil or not card:isVisible() then return nil end
        return card:getX(), card:getY(), card:getWidth(), card:getHeight()
    end)
end
if Events ~= nil and Events.OnGameStart ~= nil and ProjectALife.TalkUi ~= nil then
    Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Intro.onStart))
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(ProjectALife.TalkUi.guarded(Intro.onDeath))) end
end

return Intro
