require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/Audio/ALifeStreamerMode"

ProjectALife = ProjectALife or {}

local B = {
    panel = nil, parent = nil, state = nil, textures = {},
    settings = { doneMs = 4500, fadeMs = 350, textFadeMs = 220, frameMs = 520, blinkEveryMs = 3400, blinkMs = 160,
        bobPx = 2, maxTextW = 340, mascot = 60, radius = 12, tail = 12 },
    frames = { "media/ui/ProjectALife/Streamer/buddy_1.png", "media/ui/ProjectALife/Streamer/buddy_2.png",
        "media/ui/ProjectALife/Streamer/buddy_3.png", "media/ui/ProjectALife/Streamer/buddy_4.png" },
    cycle = { { frame = 1, dy = 0 }, { frame = 2, dy = 1 }, { frame = 1, dy = 0 }, { frame = 3, dy = -1 } },
    blink = { frame = 4, dy = 0 },
    metrics = { shown = 0, answers = 0, closed = 0, failed = 0 },
}
ProjectALife.UI2StreamerBubble = B

B.nodes = {
    ask = { yes = "music", no = "bye" },
    music = { yes = "on", no = "off" },
    bye = { final = true },
    on = { final = true, mode = true },
    off = { final = true, mode = false },
}

function B.text(node)
    local Text = ProjectALife.Text
    if node == "ask" then return Text.ui("Hey, are you a content creator?") end
    if node == "music" then return Text.ui("Cool! Do you want us to disable potentially copyrighted music?") end
    if node == "bye" then return Text.ui("Alright, have fun!") end
    if node == "on" then return Text.ui("Done! You can always revert this in settings by disabling Streamer Mode") end
    if node == "off" then return Text.ui("Cool! You can always turn it on by enabling Streamer Mode") end
    return ""
end

function B.foot(node)
    if node ~= "bye" then return nil end
    return ProjectALife.Text.ui("We ask so content creators can play without copyrighted music, enjoy A-Life!")
end

function B.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("streamer_prompt") == true
end

function B.registerRows()
    local prefs, S = ProjectALife.UI2Prefs, ProjectALife.StreamerMode
    if type(prefs) ~= "table" or type(prefs.addRow) ~= "function" or S == nil then return false end
    if S.rowOn() then
        prefs.addRow({ key = S.modeKey, label = "Streamer Mode", values = { "off", "on" },
            names = { off = "Off", on = "On" }, tip = "On: music that may be copyrighted is skipped. Sounds and voices stay" })
    end
    if S.rowOn() and B.rowOn() then
        prefs.addRow({ key = S.askKey, label = "Streamer question", values = { "ask", "answered" },
            names = { ask = "Ask again", answered = "Answered" }, tip = "Ask again: the bubble asks on the next new game" })
    end
    return true
end

function B.shouldShow()
    local S = ProjectALife.StreamerMode
    if S == nil or not B.rowOn() or not S.rowOn() then return false, "rows_off" end
    if S.answered() then return false, "answered" end
    return true
end

function B.start(now)
    B.state = { node = "ask", openedAt = now, enteredAt = now, anim = {}, hot = nil, layout = nil }
    B.metrics.shown = B.metrics.shown + 1
    return B.state
end

function B.enter(id, now)
    local st, spec = B.state, B.nodes[id]
    if st == nil or spec == nil then return false end
    st.node, st.enteredAt, st.layout, st.hot = id, now, nil, nil
    if spec.final then
        local S = ProjectALife.StreamerMode
        if spec.mode ~= nil then S.setOn(spec.mode) end
        S.markAnswered()
        B.metrics.answers = B.metrics.answers + 1
    end
    return true
end

function B.answer(choice, now)
    local st = B.state
    if st == nil then return nil end
    local spec = B.nodes[st.node]
    if spec == nil or spec.final then return nil end
    local target = spec[choice]
    if target == nil then return nil end
    B.enter(target, now)
    return target
end

function B.expired(now)
    local st = B.state
    if st == nil then return false end
    local spec = B.nodes[st.node]
    return spec ~= nil and spec.final == true and now - st.enteredAt >= B.settings.doneMs
end

function B.frameAt(now, calm)
    if calm then return B.cycle[1] end
    local s = B.settings
    if now % s.blinkEveryMs < s.blinkMs then return B.blink end
    return B.cycle[math.floor(now / s.frameMs) % #B.cycle + 1]
end

function B.texture(index)
    local path = B.frames[index]
    if path == nil then return nil end
    local cached = B.textures[path]
    if cached == nil and type(getTexture) == "function" then
        cached = getTexture(path) or false
        B.textures[path] = cached
    end
    return cached or nil
end

function B.anchor()
    local pick = ProjectALife.UI2StartPick
    local st = pick ~= nil and pick.state or nil
    return st ~= nil and st.layout or nil
end

function B.layout(st, sw, sh, L)
    local Kit, Ch, Text = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.Text
    local px, s = Ch.px, B.settings
    local med, small = Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Small)
    local pad, maxW = px(14), px(s.maxTextW)
    local lines = Kit.wrap(UIFont.Medium, B.text(st.node), maxW)
    local foot = B.foot(st.node)
    local footLines = foot ~= nil and Kit.wrap(UIFont.Small, foot, maxW) or {}
    local textW = 0
    for _, line in ipairs(lines) do textW = math.max(textW, Kit.measure(UIFont.Medium, line)) end
    for _, line in ipairs(footLines) do textW = math.max(textW, Kit.measure(UIFont.Small, line)) end
    local btnH = math.max(px(26), small + px(10))
    local buttons, rowW = {}, 0
    if not B.nodes[st.node].final then
        local yes, no = Text.ui("Yes"), Text.ui("No")
        buttons[1] = { id = "yes", label = yes, w = Ch.buttonWidth(yes, UIFont.Small, btnH) + px(18), h = btnH }
        buttons[2] = { id = "no", label = no, w = Ch.buttonWidth(no, UIFont.Small, btnH) + px(18), h = btnH }
        rowW = buttons[1].w + px(10) + buttons[2].w
    end
    local bw = math.max(textW, rowW, px(160)) + pad * 2
    local bh = pad * 2 + #lines * (med + 2)
    if #footLines > 0 then bh = bh + px(6) + #footLines * (small + 2) end
    if #buttons > 0 then bh = bh + px(12) + btnH end
    local m, tail = px(s.mascot), px(s.tail)
    local w = bw + tail + m
    local h = math.max(bh, m + px(s.bobPx) * 2)
    local margin = L ~= nil and tonumber(L.marginR) or px(48)
    local top = L ~= nil and tonumber(L.eyebrowY) ~= nil and L.eyebrowY + px(16) or math.floor(sh * 0.08)
    local bottom = L ~= nil and tonumber(L.cardY) ~= nil and L.cardY - px(18) or math.floor(sh * 0.3)
    local out = { sw = sw, sh = sh, cardY = L ~= nil and L.cardY or nil, node = st.node,
        x = math.max(0, sw - margin - w), y = math.max(top, bottom - h), w = w, h = h,
        bx = 0, by = h - bh, bw = bw, bh = bh, pad = pad, med = med, small = small,
        lines = lines, foot = footLines, buttons = buttons, mascot = m, tail = tail }
    local bx = bw - pad
    for index = #buttons, 1, -1 do
        local button = buttons[index]
        bx = bx - button.w
        button.x, button.y = bx, out.by + bh - pad - btnH
        bx = bx - px(10)
    end
    return out
end

function B.hit(Lb, x, y)
    if Lb == nil or x == nil or y == nil then return nil end
    for _, button in ipairs(Lb.buttons) do
        if x >= button.x and x <= button.x + button.w and y >= button.y and y <= button.y + button.h then return button.id end
    end
    if x >= 0 and x <= Lb.w and y >= 0 and y <= Lb.h then return "bubble" end
    return nil
end

function B.round(el, x, y, w, h, r, c, a)
    local Kit = ProjectALife.UI2Kit
    r = math.max(0, math.min(r, math.floor(h / 2), math.floor(w / 2)))
    if r <= 1 then Kit.rect(el, x, y, w, h, c, a) return end
    local ins = Kit.insets(r)
    for row = 1, r do
        local i = ins[row]
        Kit.rect(el, x + i, y + row - 1, w - i * 2, 1, c, a)
        Kit.rect(el, x + i, y + h - row, w - i * 2, 1, c, a)
    end
    Kit.rect(el, x, y + r, w, h - r * 2, c, a)
end

function B.alpha(st, now, calm)
    local s = B.settings
    local a = calm and 1 or ProjectALife.UI2Kit.anim(st.anim, "a", 1, 0.82, 0)
    local spec = B.nodes[st.node]
    if spec ~= nil and spec.final then
        local left = s.doneMs - (now - st.enteredAt)
        if left < s.fadeMs then a = a * math.max(0, left / s.fadeMs) end
    end
    local ta = calm and 1 or math.max(0, math.min(1, (now - st.enteredAt) / s.textFadeMs))
    return a, ta
end

function B.draw(self)
    local st = B.state
    local Lb = st ~= nil and st.layout or nil
    if Lb == nil then return end
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local K = ProjectALife.UI2Theme.skin("startpick")
    local _, now = Kit.tick(st.anim)
    local calm = ProjectALife.UI2Prefs.calm()
    local a, ta = B.alpha(st, now, calm)
    local bx, by, bw, bh, m = Lb.bx, Lb.by, Lb.bw, Lb.bh, Lb.mascot
    local r = Ch.px(B.settings.radius)
    B.round(self, bx - 1, by - 1, bw + 2, bh + 2, r + 1, K.optSelect, 0.8 * a)
    B.round(self, bx, by, bw, bh, r, K.optPlate, 0.96 * a)
    local cy = Lb.h - math.floor(m * 0.45)
    for i = 0, Lb.tail - 1 do
        local half = math.max(1, math.floor((Lb.tail - i) * 0.55))
        Kit.rect(self, bx + bw - 1 + i, cy - half - 1, 1, half * 2 + 2, K.optSelect, 0.8 * a)
        Kit.rect(self, bx + bw - 2 + i, cy - half, 1, half * 2, K.optPlate, 0.96 * a)
    end
    local tx, ty = bx + Lb.pad, by + Lb.pad
    for _, line in ipairs(Lb.lines) do
        Kit.shadow(self, line, tx, ty, K.text, a * ta, UIFont.Medium)
        ty = ty + Lb.med + 2
    end
    if #Lb.foot > 0 then
        ty = ty + Ch.px(6)
        for _, line in ipairs(Lb.foot) do
            Kit.text(self, line, tx, ty, K.dim, a * ta, UIFont.Small)
            ty = ty + Lb.small + 2
        end
    end
    for index, button in ipairs(Lb.buttons) do
        Ch.button(self, button.x, button.y, button.w, button.h, button.label, index == 1 and "primary" or nil, st.hot == button.id, a * ta, UIFont.Small)
    end
    local pose = B.frameAt(now, calm)
    local texture = B.texture(pose.frame)
    local bob = Ch.px(B.settings.bobPx)
    if texture ~= nil then self:drawTextureScaled(texture, Lb.w - m, Lb.h - m - bob + pose.dy * bob, m, m, a, 1, 1, 1) end
end

function B.prerender(self)
    if self ~= B.panel or B.state == nil then return end
    local Kit = ProjectALife.UI2Kit
    local now = Kit.now()
    if B.expired(now) then B.close() return end
    local parent = B.parent
    local sw = parent ~= nil and tonumber(parent.width) or nil
    local sh = parent ~= nil and tonumber(parent.height) or nil
    if sw == nil or sh == nil then
        local core = getCore()
        sw, sh = core:getScreenWidth(), core:getScreenHeight()
    end
    local st, L = B.state, B.anchor()
    local cardY = L ~= nil and L.cardY or nil
    local Lb = st.layout
    if Lb == nil or Lb.sw ~= sw or Lb.sh ~= sh or Lb.cardY ~= cardY or Lb.node ~= st.node then
        Lb = B.layout(st, sw, sh, L)
        st.layout = Lb
    end
    if self.x ~= Lb.x or self.y ~= Lb.y or self.width ~= Lb.w or self.height ~= Lb.h then
        self:setX(Lb.x); self:setY(Lb.y); self:setWidth(Lb.w); self:setHeight(Lb.h)
    end
end

function B.render(self)
    if self ~= B.panel or B.state == nil then return end
    local ok = pcall(B.draw, self)
    if not ok then
        B.metrics.failed = B.metrics.failed + 1
        B.close()
    end
end

function B.onMouseDown(self, x, y)
    local st = B.state
    if self ~= B.panel or st == nil or st.layout == nil then return true end
    local kind = B.hit(st.layout, x, y)
    if kind == "yes" or kind == "no" then
        B.answer(kind, ProjectALife.UI2Kit.now())
    elseif kind ~= nil and B.nodes[st.node].final then
        B.close()
    end
    return true
end

function B.onMouseMove(self)
    local st = B.state
    if self ~= B.panel or st == nil or st.layout == nil then return true end
    st.hot = B.hit(st.layout, self:getMouseX(), self:getMouseY())
    return true
end

function B.onMouseMoveOutside()
    local st = B.state
    if st ~= nil then st.hot = nil end
    return true
end

function B.swallow() return true end

function B.class()
    if B.Panel ~= nil then return B.Panel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeUI2StreamerBubblePanel")
    class.prerender, class.render = B.prerender, B.render
    class.onMouseDown, class.onMouseUp, class.onMouseMove = B.onMouseDown, B.swallow, B.onMouseMove
    class.onMouseMoveOutside, class.onRightMouseDown, class.onRightMouseUp = B.onMouseMoveOutside, B.swallow, B.swallow
    B.Panel = class
    return class
end

function B.attach(parent)
    if parent == nil or type(parent.addChild) ~= "function" then return false end
    if B.panel ~= nil then B.close() end
    if not B.shouldShow() then return false end
    local class = B.class()
    if class == nil then return false end
    local panel = class:new(0, 0, 1, 1)
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    parent:addChild(panel)
    B.panel, B.parent = panel, parent
    B.start(ProjectALife.UI2Kit.now())
    return true
end

function B.close()
    local panel, parent = B.panel, B.parent
    B.panel, B.parent, B.state = nil, nil, nil
    if panel == nil then return false end
    B.metrics.closed = B.metrics.closed + 1
    if type(panel.setVisible) == "function" then panel:setVisible(false) end
    if parent ~= nil and type(parent.removeChild) == "function" then pcall(parent.removeChild, parent, panel) end
    return true
end

B.registerRows()

return B
