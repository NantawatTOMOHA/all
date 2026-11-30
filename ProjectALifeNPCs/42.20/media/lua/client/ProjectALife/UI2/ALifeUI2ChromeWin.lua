require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local Chrome = ProjectALife.UI2Chrome
local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme

function Chrome.buttonPre(self)
    local off = self.enable == false
    local zoom = self.zoom ~= nil and self.zoom > 1 and self.zoom or 1
    local font = self.font or UIFont.Small
    local title = tostring(self.title or "")
    if title ~= "" then title = Chrome.capsFit(font, title, 0, (self.width - 8) / zoom) end
    Chrome.button(self, 0, 0, self.width, self.height, title, self.chromeKind, not off and self.mouseOver == true, 1, font, off, zoom)
    if type(self.updateTooltip) == "function" then self:updateTooltip() end
end

function Chrome.buttonPost(self)
    if self.mouseOver and self.onmouseover then self.onmouseover(self.target, self, self:getMouseX(), self:getMouseY()) end
end

function Chrome.skinButton(button, kind)
    if button == nil or button.image ~= nil then return button end
    button.chromeKind = kind
    button.prerender = Chrome.buttonPre
    button.render = Chrome.buttonPost
    return button
end

function Chrome.skinButtons(list, kind)
    for _, button in ipairs(list) do Chrome.skinButton(button, kind) end
end

function Chrome.tabPre(self)
    local title = tostring(self.title or "")
    local font = self.font or UIFont.Small
    Chrome.tab(self, 0, 0, self.width, self.height, Chrome.capsFit(font, title, 0, self.width - 6), self.chromeOn == true, self.mouseOver and 1 or 0.9, font)
    if type(self.updateTooltip) == "function" then self:updateTooltip() end
end

function Chrome.skinTab(button)
    if button == nil then return button end
    button.prerender = Chrome.tabPre
    button.render = Chrome.buttonPost
    return button
end

function Chrome.rowPre(self)
    local K = T.skin("chrome")
    local off = self.enable == false
    local hot = not off and self.mouseOver == true
    local font = self.font or UIFont.Small
    local a = off and 0.5 or 1
    Chrome.rowSoft(self, 0, 0, self.width, self.height, hot and 2 or 0, a)
    local c = hot and K.optLight or (self.chromeAsked and K.faint or K.text)
    Kit.text(self, tostring(self.title or ""), Chrome.px(12), math.floor((self.height - Kit.fontH(font)) / 2), c, a, font)
    if type(self.updateTooltip) == "function" then self:updateTooltip() end
end

function Chrome.skinRow(button)
    if button == nil then return button end
    button.prerender = Chrome.rowPre
    button.render = Chrome.buttonPost
    return button
end

function Chrome.barHeight(window)
    if type(window.titleBarHeight) == "function" then return window:titleBarHeight() end
    return 19
end

function Chrome.framePre(self)
    local K = T.skin("chrome")
    if self.drawFrame == false then return end
    local th = Chrome.barHeight(self)
    local w = self.width
    local h = self.isCollapsed and th or self.height
    Chrome.window(self, 0, 0, w, h, 1, { cut = Chrome.px(10) })
    local font = UIFont.Small
    local title = tostring(self.title or "")
    local fit = w - Chrome.px(24) - (self.chromeChipsW or 0)
    title = Chrome.capsFit(font, title, 0, fit)
    Chrome.boldText(self, title, Chrome.px(12), math.floor((th - Kit.fontH(font)) / 2) + 1, K.optLight, 1, font, 0, 0.5)
    if not self.isCollapsed then Kit.rect(self, 1, th, w - 2, 1, K.line, 0.7) end
end

function Chrome.framePost(self)
    local K = T.skin("chrome")
    if self.drawJoypadFocus then Kit.frame(self, 0, 0, self.width, self.height, K.optKeyEdge, 0.5) end
end

function Chrome.chip(button, label, x, size)
    if button == nil then return end
    button.image = nil
    button.title = label
    button.font = UIFont.Small
    button.anchorLeft, button.anchorRight = false, true
    button:setX(x)
    button:setY(math.floor((button.chromeBar - size) / 2) + 1)
    button:setWidth(size)
    button:setHeight(size)
    Chrome.skinButton(button, nil)
end

function Chrome.skinWindow(window, own)
    local th = Chrome.barHeight(window)
    local size = math.max(14, th - 3)
    local at = window.width - size - Chrome.px(8)
    local list = { { window.closeButton, "X" }, { window.collapseButton, "-" }, { window.pinButton, "+" }, { window.infoButton, "i" } }
    for _, entry in ipairs(list) do
        if entry[1] ~= nil then
            entry[1].chromeBar = th
            Chrome.chip(entry[1], entry[2], at, size)
            if entry[2] ~= "-" then at = at - size - 4 end
        end
    end
    window.chromeChipsW = size * 2 + Chrome.px(20)
    if not own then
        window.prerender = Chrome.framePre
        window.render = Chrome.framePost
    end
    return window
end

function Chrome.well(el, x, y, w, h, a)
    local K = T.skin("chrome")
    a = a or 1
    Kit.rect(el, x, y, w, h, K.black, 0.4 * a)
    Kit.frame(el, x, y, w, h, K.line, 0.9 * a)
    Kit.rect(el, x, y, Chrome.px(12), 2, K.optKeyEdge, 0.7 * a)
end

function Chrome.panelPre(self)
    Chrome.window(self, 0, 0, self.width, self.height, 1, { cut = Chrome.px(12) })
end

function Chrome.status(el, x, y, text, tone, a, font)
    local K = T.skin("chrome")
    local c = K[tone or "dim"] or K.dim
    Kit.rect(el, x, y + 2, 2, Kit.fontH(font or UIFont.Small) - 4, c, a or 1)
    Kit.text(el, text, x + Chrome.px(8), y, c, a or 1, font)
end

Chrome.pad = { taken = 0, released = 0, restored = 0, stale = 0 }

function Chrome.padOn(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(row) == true
end

function Chrome.padData(playerNum)
    if type(JoypadState) ~= "table" or type(JoypadState.players) ~= "table" then return nil end
    return JoypadState.players[(tonumber(playerNum) or 0) + 1]
end

function Chrome.padShown(el)
    if type(el) ~= "table" then return false end
    if type(el.isReallyVisible) == "function" then return el:isReallyVisible() == true end
    return type(el.isVisible) == "function" and el:isVisible() == true
end

function Chrome.padTake(el, playerNum, row)
    if type(el) ~= "table" or type(setJoypadFocus) ~= "function" or not Chrome.padOn(row) then return false end
    local data = Chrome.padData(playerNum)
    if data == nil then return false end
    local number = tonumber(playerNum) or 0
    if data.focus ~= el then el.padBack = data.focus end
    el.joypadData, el.padPlayer = data, number
    setJoypadFocus(number, el)
    Chrome.pad.taken = Chrome.pad.taken + 1
    return true
end

function Chrome.padRelease(el)
    if type(el) ~= "table" or el.joypadData == nil then return false end
    local data, back, number = el.joypadData, el.padBack, el.padPlayer or 0
    el.joypadData, el.padBack = nil, nil
    if type(setJoypadFocus) ~= "function" or data.focus ~= el then return false end
    Chrome.pad.released = Chrome.pad.released + 1
    if back ~= nil and back ~= el and Chrome.padShown(back) then
        setJoypadFocus(number, back)
        Chrome.pad.restored = Chrome.pad.restored + 1
        return true
    end
    setJoypadFocus(number, nil)
    return true
end

function Chrome.padStale(el)
    if Chrome.padShown(el) then return false end
    local data = Chrome.padData(el.padPlayer)
    if data ~= nil and data.focus == el and type(setJoypadFocus) == "function" then setJoypadFocus(el.padPlayer or 0, nil) end
    el.joypadData, el.padBack = nil, nil
    Chrome.pad.stale = Chrome.pad.stale + 1
    return true
end

function Chrome.padKeeps(data, el)
    if not Chrome.padOn("padfocus_popups") or type(data) ~= "table" then return false end
    local focus = data.focus
    if type(focus) ~= "table" or focus == el then return false end
    local holder = focus
    if holder.padPlayer == nil and type(holder.origin) == "table" then holder = holder.origin end
    if holder == el or holder.padPlayer == nil then return false end
    return Chrome.padShown(focus)
end

return Chrome
