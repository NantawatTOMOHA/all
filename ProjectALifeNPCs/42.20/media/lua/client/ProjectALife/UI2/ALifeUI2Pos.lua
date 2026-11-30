require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local Pos = { fileName = "alife_ui_positions.ini", loaded = false, wins = {}, offs = {}, tracked = {}, panels = {},
    live = {}, prev = {}, editing = false, resets = 0, saves = 0, version = 0 }
ProjectALife.UIPos = Pos

-- id, label, anchor of the placeholder (fraction of the screen) and its size in pixels, shown while the element is not on screen
Pos.items = {
    { id = "subtitles", label = "Subtitles", ax = 0.28, ay = 0.80, w = 460, h = 56 },
    { id = "notify", label = "Popups and task cards", ax = 0.012, ay = 0.12, w = 300, h = 72 },
    { id = "talk", label = "Talk strip", ax = 0.28, ay = 0.66, w = 520, h = 160 },
    { id = "intro", label = "Intro cards", ax = 0.30, ay = 0.65, w = 480, h = 140 },
    { id = "repBar", label = "Reputation bar", ax = 0.35, ay = 0.06, w = 420, h = 44 },
    { id = "repBanner", label = "Reputation banner", ax = 0.35, ay = 0.12, w = 420, h = 50 },
    { id = "perfHud", label = "Performance box", ax = 0.01, ay = 0.12, w = 220, h = 90 },
    { id = "captiveCard", label = "Captive card", ax = 0.35, ay = 0.25, w = 360, h = 80 },
    { id = "chatLog", label = "NPC chat log", ax = 0.01, ay = 0.70, w = 360, h = 150 },
    { id = "prompt", label = "Talk prompt", ax = 0.50, ay = 0.50, w = 200, h = 28 },
}

Pos.painterGroup = { subtitles = "subtitles", notify = "notify", missionToasts = "notify", missionAlert = "notify",
    talkPlate = "talk", talkCaption = "talk", repBar = "repBar", perfHud = "perfHud", captiveCard = "captiveCard" }

function Pos.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("ui3_move_ui") == true
end

function Pos.screen()
    if type(getCore) ~= "function" then return 1920, 1080 end
    local core = getCore()
    if core == nil then return 1920, 1080 end
    return core:getScreenWidth(), core:getScreenHeight()
end

function Pos.item(id)
    for _, item in ipairs(Pos.items) do if item.id == id then return item end end
    return nil
end

function Pos.load()
    if Pos.loaded then return end
    Pos.loaded = true
    if type(getFileReader) ~= "function" then return end
    pcall(function()
        local reader = getFileReader(Pos.fileName, true)
        if reader == nil then return end
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local kind, id, a, b, c, d, e, f = string.match(line, "^%s*([wo]):([%w_]+)%s*=%s*(%-?[%d%.]+)%s+(%-?[%d%.]+)%s*(%-?[%d%.]*)%s*(%-?[%d%.]*)%s*(%-?[%d%.]*)%s*(%-?[%d%.]*)%s*$")
            if kind == "w" and tonumber(a) ~= nil and tonumber(b) ~= nil then
                Pos.wins[id] = { x = tonumber(a), y = tonumber(b), sw = tonumber(c) or 0, sh = tonumber(d) or 0,
                    w = tonumber(e), h = tonumber(f) }
            elseif kind == "o" and Pos.item(id) ~= nil and tonumber(a) ~= nil and tonumber(b) ~= nil then
                Pos.offs[id] = { fx = math.max(-1, math.min(1, tonumber(a))), fy = math.max(-1, math.min(1, tonumber(b))) }
            end
        end
        reader:close()
    end)
end

function Pos.sizeTail(row)
    if row.w == nil or row.h == nil or row.w <= 0 or row.h <= 0 then return "" end
    return " " .. string.format("%.0f", row.w) .. " " .. string.format("%.0f", row.h)
end

function Pos.save()
    Pos.saves = Pos.saves + 1
    if type(getFileWriter) ~= "function" then return false end
    local ok = pcall(function()
        local writer = getFileWriter(Pos.fileName, true, false)
        if writer == nil then return end
        for id, row in pairs(Pos.wins) do
            writer:write("w:" .. id .. " = " .. string.format("%.0f", row.x) .. " " .. string.format("%.0f", row.y) .. " "
                .. string.format("%.0f", row.sw) .. " " .. string.format("%.0f", row.sh) .. Pos.sizeTail(row) .. "\n")
        end
        for id, row in pairs(Pos.offs) do
            if row.fx ~= 0 or row.fy ~= 0 then
                writer:write("o:" .. id .. " = " .. string.format("%.5f", row.fx) .. " " .. string.format("%.5f", row.fy) .. "\n")
            end
        end
        writer:close()
    end)
    return ok
end

-- Windows ---------------------------------------------------------------

function Pos.clampWindow(win, x, y)
    local sw, sh = Pos.screen()
    local w = type(win.getWidth) == "function" and win:getWidth() or 0
    local h = type(win.getHeight) == "function" and win:getHeight() or 0
    local maxX, maxY = sw - math.min(w, sw), sh - math.min(h, sh)
    return math.max(0, math.min(maxX, x)), math.max(0, math.min(maxY, y))
end

function Pos.moveTo(win, x, y)
    x, y = Pos.clampWindow(win, x, y)
    if type(win.setX) == "function" then win:setX(x) end
    if type(win.setY) == "function" then win:setY(y) end
    win.alifeLast = { x = x, y = y }
    return x, y
end

function Pos.remember(win)
    local id = win.alifePosId
    if id == nil or type(win.getX) ~= "function" then return false end
    local x, y = win:getX(), win:getY()
    local last = win.alifeLast
    if last ~= nil and last.x == x and last.y == y then return false end
    win.alifeLast = { x = x, y = y }
    local sw, sh = Pos.screen()
    local old = Pos.wins[id]
    local row = { x = x, y = y, sw = sw, sh = sh }
    if old ~= nil and old.w ~= nil and old.h ~= nil then
        row.w, row.h = old.w, old.h
        if old.sw ~= nil and old.sw > 0 and old.sh > 0 and (old.sw ~= sw or old.sh ~= sh) then
            row.w, row.h = old.w * sw / old.sw, old.h * sh / old.sh
        end
    end
    Pos.wins[id] = row
    Pos.save()
    return true
end

function Pos.sizeFor(id, sw, sh)
    Pos.load()
    local row = Pos.wins[id]
    if row == nil or row.w == nil or row.h == nil or row.w <= 0 or row.h <= 0 then return nil end
    local w, h = row.w, row.h
    if row.sw ~= nil and row.sw > 0 and row.sh > 0 and (row.sw ~= sw or row.sh ~= sh) then
        w, h = w * sw / row.sw, h * sh / row.sh
    end
    return math.floor(w + 0.5), math.floor(h + 0.5)
end

function Pos.rememberSize(win, id)
    id = id or win.alifePosId
    if id == nil or type(win.getWidth) ~= "function" then return false end
    Pos.load()
    local sw, sh = Pos.screen()
    Pos.wins[id] = { x = win:getX(), y = win:getY(), sw = sw, sh = sh, w = win:getWidth(), h = win:getHeight() }
    win.alifeLast = { x = win:getX(), y = win:getY() }
    Pos.save()
    return true
end

function Pos.forgetSize(id)
    Pos.load()
    local row = Pos.wins[id]
    if row == nil then return false end
    row.w, row.h = nil, nil
    Pos.save()
    return true
end

function Pos.wrapDrop(win, name)
    local base = win[name]
    if type(base) ~= "function" then return false end
    win[name] = function(self, a, b, c)
        local result = base(self, a, b, c)
        Pos.remember(self)
        return result
    end
    return true
end

-- Call once a window exists: it goes back to where the player last dropped it, and a drop is remembered.
function Pos.attach(win, id)
    if win == nil or id == nil or not Pos.on() then return false end
    Pos.load()
    win.alifePosId = id
    if type(win.getX) == "function" then win.alifeHome = { x = win:getX(), y = win:getY() } end
    Pos.tracked[id] = win
    local saved = Pos.wins[id]
    if saved ~= nil then
        local sw, sh = Pos.screen()
        local x, y = saved.x, saved.y
        if saved.sw ~= nil and saved.sw > 0 and saved.sh > 0 and (saved.sw ~= sw or saved.sh ~= sh) then
            x, y = x * sw / saved.sw, y * sh / saved.sh
        end
        Pos.moveTo(win, x, y)
    else
        win.alifeLast = win.alifeHome
    end
    if win.alifeDropWrapped ~= true then
        win.alifeDropWrapped = true
        Pos.wrapDrop(win, "onMouseUp")
        Pos.wrapDrop(win, "onMouseUpOutside")
    end
    return true
end

-- Offsets of on-screen elements ------------------------------------------

function Pos.offsetPx(id)
    local row = Pos.offs[id]
    if row == nil then return 0, 0 end
    local sw, sh = Pos.screen()
    return math.floor(row.fx * sw + 0.5), math.floor(row.fy * sh + 0.5)
end

function Pos.offset(id)
    if not Pos.on() then return 0, 0 end
    Pos.load()
    return Pos.offsetPx(id)
end

function Pos.setOffset(id, dx, dy, keep)
    if Pos.item(id) == nil then return false end
    local sw, sh = Pos.screen()
    Pos.offs[id] = { fx = dx / sw, fy = dy / sh }
    Pos.version = Pos.version + 1
    if keep ~= true then Pos.save() end
    return true
end

function Pos.clearOffset(id)
    if Pos.offs[id] == nil then return false end
    Pos.offs[id] = nil
    Pos.version = Pos.version + 1
    Pos.save()
    return true
end

-- A panel the owner places itself: the position it would take, moved by the saved offset and kept on screen.
function Pos.shift(id, x, y, w, h)
    local dx, dy = Pos.offset(id)
    if dx == 0 and dy == 0 then return x, y end
    local sw, sh = Pos.screen()
    local nx, ny = x + dx, y + dy
    if w ~= nil and w <= sw then nx = math.max(0, math.min(sw - w, nx)) end
    if h ~= nil and h <= sh then ny = math.max(0, math.min(sh - h, ny)) end
    return nx, ny
end

function Pos.panel(id, boundsFn)
    Pos.panels[id] = boundsFn
end

function Pos.point(id, x, y)
    local group = Pos.painterGroup[id] or id
    local dx, dy = Pos.offset(group)
    return x - dx, y - dy
end

-- Layer painters ------------------------------------------------------------

Pos.recorded = { "drawRect", "drawRectBorder", "drawText", "drawTextCentre", "drawTextRight", "drawTextureScaled",
    "drawTextureScaledUniform", "drawTextureScaledAspect", "drawTexture" }

function Pos.grow(group, x1, y1, x2, y2)
    local sw, sh = Pos.screen()
    if x2 - x1 >= sw * 0.9 and y2 - y1 >= sh * 0.5 then return end
    local box = Pos.live[group]
    if box == nil then Pos.live[group] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }; return end
    if x1 < box.x1 then box.x1 = x1 end
    if y1 < box.y1 then box.y1 = y1 end
    if x2 > box.x2 then box.x2 = x2 end
    if y2 > box.y2 then box.y2 = y2 end
end

function Pos.textSize(font, str)
    if type(getTextManager) ~= "function" then return 0, 0 end
    local manager = getTextManager()
    return manager:MeasureStringX(font, tostring(str)), manager:getFontHeight(font)
end

function Pos.record(layer, group)
    local base = ISUIElement
    if base == nil then return end
    layer.drawRect = function(self, x, y, w, h, a, r, g, b)
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawRect(self, x, y, w, h, a, r, g, b)
    end
    layer.drawRectBorder = function(self, x, y, w, h, a, r, g, b)
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawRectBorder(self, x, y, w, h, a, r, g, b)
    end
    layer.drawText = function(self, str, x, y, r, g, b, a, font)
        local w, h = Pos.textSize(font, str)
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawText(self, str, x, y, r, g, b, a, font)
    end
    layer.drawTextCentre = function(self, str, x, y, r, g, b, a, font)
        local w, h = Pos.textSize(font, str)
        Pos.grow(group, x - w / 2, y, x + w / 2, y + h)
        return base.drawTextCentre(self, str, x, y, r, g, b, a, font)
    end
    layer.drawTextRight = function(self, str, x, y, r, g, b, a, font)
        local w, h = Pos.textSize(font, str)
        Pos.grow(group, x - w, y, x, y + h)
        return base.drawTextRight(self, str, x, y, r, g, b, a, font)
    end
    layer.drawTextureScaled = function(self, tex, x, y, w, h, a, r, g, b)
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawTextureScaled(self, tex, x, y, w, h, a, r, g, b)
    end
    layer.drawTextureScaledUniform = function(self, tex, x, y, scale, a, r, g, b)
        local w = type(tex) == "userdata" and tex:getWidth() or 0
        local h = type(tex) == "userdata" and tex:getHeight() or 0
        Pos.grow(group, x, y, x + w * scale, y + h * scale)
        return base.drawTextureScaledUniform(self, tex, x, y, scale, a, r, g, b)
    end
    layer.drawTextureScaledAspect = function(self, tex, x, y, w, h, a, r, g, b)
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawTextureScaledAspect(self, tex, x, y, w, h, a, r, g, b)
    end
    layer.drawTexture = function(self, tex, x, y, a, r, g, b)
        local w = type(tex) == "userdata" and tex:getWidth() or 0
        local h = type(tex) == "userdata" and tex:getHeight() or 0
        Pos.grow(group, x, y, x + w, y + h)
        return base.drawTexture(self, tex, x, y, a, r, g, b)
    end
end

function Pos.unrecord(layer)
    for _, name in ipairs(Pos.recorded) do layer[name] = nil end
end

function Pos.frameStart()
    if not Pos.editing then return end
    Pos.prev, Pos.live = Pos.live, {}
end

-- Called around every layer painter; the result goes back to endPaint.
function Pos.beginPaint(layer, id)
    local group = Pos.painterGroup[id]
    if group == nil or not Pos.on() then return nil end
    Pos.load()
    local dx, dy = Pos.offsetPx(group)
    local recording = Pos.editing == true
    if dx == 0 and dy == 0 and not recording then return nil end
    local token = { x = layer:getX(), y = layer:getY(), group = group, recording = recording, dx = dx, dy = dy }
    if dx ~= 0 or dy ~= 0 then
        layer:setX(token.x + dx)
        layer:setY(token.y + dy)
    end
    if recording then Pos.record(layer, group) end
    return token
end

function Pos.endPaint(layer, token)
    if token == nil then return end
    if token.recording then Pos.unrecord(layer) end
    if token.dx ~= 0 or token.dy ~= 0 then
        layer:setX(token.x)
        layer:setY(token.y)
    end
end

-- Where an element is right now, on screen: its offset included.
function Pos.bounds(id)
    local dx, dy = Pos.offsetPx(id)
    local x1, y1, x2, y2
    local fn = Pos.panels[id]
    if fn ~= nil then
        local ok, x, y, w, h = pcall(fn)
        if ok and x ~= nil and w ~= nil and w > 0 then x1, y1, x2, y2 = x, y, x + w, y + h end
    end
    local box = Pos.prev[id]
    if box ~= nil then
        local bx1, by1, bx2, by2 = box.x1 + dx, box.y1 + dy, box.x2 + dx, box.y2 + dy
        if x1 == nil then x1, y1, x2, y2 = bx1, by1, bx2, by2
        else x1, y1, x2, y2 = math.min(x1, bx1), math.min(y1, by1), math.max(x2, bx2), math.max(y2, by2) end
    end
    if x1 ~= nil then return x1, y1, x2 - x1, y2 - y1, true end
    local item = Pos.item(id)
    local sw, sh = Pos.screen()
    return math.floor(item.ax * sw) + dx, math.floor(item.ay * sh) + dy, item.w, item.h, false
end

-- Move UI mode ---------------------------------------------------------------

function Pos.hitTest(x, y)
    local best
    for index = #Pos.items, 1, -1 do
        local item = Pos.items[index]
        local bx, by, bw, bh = Pos.bounds(item.id)
        if x >= bx and x <= bx + bw and y >= by and y <= by + bh then
            best = item.id
            break
        end
    end
    return best
end

function Pos.dragStart(id, mx, my)
    local dx, dy = Pos.offsetPx(id)
    local bx, by, bw, bh = Pos.bounds(id)
    Pos.drag = { id = id, mx = mx, my = my, dx = dx, dy = dy, bx = bx, by = by, bw = bw, bh = bh, moved = false }
end

function Pos.dragTo(mx, my)
    local drag = Pos.drag
    if drag == nil then return false end
    local sw, sh = Pos.screen()
    local nx, ny = drag.dx + (mx - drag.mx), drag.dy + (my - drag.my)
    local x, y = drag.bx - drag.dx + nx, drag.by - drag.dy + ny
    if drag.bw <= sw then
        if x < 0 then nx = nx - x elseif x + drag.bw > sw then nx = nx - (x + drag.bw - sw) end
    end
    if drag.bh <= sh then
        if y < 0 then ny = ny - y elseif y + drag.bh > sh then ny = ny - (y + drag.bh - sh) end
    end
    if math.abs(mx - drag.mx) + math.abs(my - drag.my) > 3 then drag.moved = true end
    if drag.moved then Pos.setOffset(drag.id, nx, ny, true) end
    return drag.moved
end

function Pos.dragEnd(now)
    local drag = Pos.drag
    Pos.drag = nil
    if drag == nil then return false end
    if drag.moved then
        Pos.save()
        Pos.lastTap = nil
        return true
    end
    if Pos.lastTap ~= nil and Pos.lastTap.id == drag.id and (now or 0) - Pos.lastTap.at <= 400 then
        Pos.clearOffset(drag.id)
        Pos.lastTap = nil
        return true
    end
    Pos.lastTap = { id = drag.id, at = now or 0 }
    return false
end

function Pos.resetAll()
    Pos.wins, Pos.offs = {}, {}
    Pos.loaded = true
    Pos.resets = Pos.resets + 1
    Pos.version = Pos.version + 1
    Pos.save()
    for _, win in pairs(Pos.tracked) do
        if win.alifeHome ~= nil and type(win.setX) == "function" then
            win:setX(win.alifeHome.x)
            win:setY(win.alifeHome.y)
            win.alifeLast = { x = win.alifeHome.x, y = win.alifeHome.y }
        end
        if win.alifeHomeSize ~= nil and type(win.setWidth) == "function" then
            win:setWidth(win.alifeHomeSize.w)
            win:setHeight(win.alifeHomeSize.h)
            win.userSized, win.sizeDirty = false, false
        end
    end
    local tracker = ProjectALife.UI2Tracker
    if tracker ~= nil and type(tracker.dragReset) == "function" then pcall(tracker.dragReset) end
    return true
end

function Pos.class()
    if Pos.Editor ~= nil then return Pos.Editor end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeUIPosEditor")
    class.prerender = Pos.editorPaint
    class.onMouseDown = Pos.editorDown
    class.onRightMouseDown = Pos.editorRight
    Pos.Editor = class
    return class
end

function Pos.editorDown(panel, x, y)
    local id = Pos.hitTest(x, y)
    if id == nil then return true end
    local mx = type(getMouseX) == "function" and getMouseX() or x
    local my = type(getMouseY) == "function" and getMouseY() or y
    Pos.dragStart(id, mx, my)
    return true
end

function Pos.editorRight()
    Pos.stopEdit()
    return true
end

function Pos.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Pos.editorPaint(panel)
    local sw, sh = Pos.screen()
    local font = UIFont.Small
    local manager = getTextManager()
    local rowH = manager:getFontHeight(font)
    panel:drawRect(0, 0, sw, sh, 0.35, 0, 0, 0)
    if Pos.drag ~= nil then
        if type(isMouseButtonDown) == "function" and isMouseButtonDown(0) == true then
            Pos.dragTo(getMouseX(), getMouseY())
        else
            Pos.dragEnd(Pos.nowMs())
        end
    end
    local mx = type(getMouseX) == "function" and getMouseX() or -1
    local my = type(getMouseY) == "function" and getMouseY() or -1
    local hover = Pos.drag ~= nil and Pos.drag.id or Pos.hitTest(mx, my)
    for _, item in ipairs(Pos.items) do
        local bx, by, bw, bh, live = Pos.bounds(item.id)
        local lit = hover == item.id
        panel:drawRect(bx, by, bw, bh, lit and 0.35 or 0.18, 0.3, 0.7, 1)
        panel:drawRectBorder(bx, by, bw, bh, lit and 1 or 0.7, 0.4, 0.8, 1)
        local label = ProjectALife.Text.ui(item.label) .. (live and "" or " (not showing now)")
        local tw = manager:MeasureStringX(font, label)
        local ly = by - rowH - 2
        if ly < 2 then ly = by + 2 end
        panel:drawRect(bx, ly, tw + 8, rowH + 2, 0.75, 0, 0, 0)
        panel:drawText(label, bx + 4, ly + 1, 1, 1, 1, 1, font)
    end
    local title = ProjectALife.Text.ui("Move UI: drag an element, double-click it to put it back, right-click or Esc when done")
    local width = manager:MeasureStringX(font, title)
    panel:drawRect(math.floor((sw - width) / 2) - 10, 10, width + 20, rowH + 12, 0.8, 0, 0, 0)
    panel:drawText(title, math.floor((sw - width) / 2), 16, 1, 1, 1, 1, font)
end

function Pos.startEdit()
    if not Pos.on() or Pos.editing then return false end
    local class = Pos.class()
    if class == nil or type(getSpecificPlayer) ~= "function" or getSpecificPlayer(0) == nil then return false end
    Pos.load()
    local sw, sh = Pos.screen()
    local panel = class:new(0, 0, sw, sh)
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    panel:addToUIManager()
    panel:bringToTop()
    local manager = getTextManager()
    local text = ProjectALife.Text
    local label = text.ui("Reset all")
    local width = manager:MeasureStringX(UIFont.Small, label) + 24
    local reset = ISButton:new(math.floor(sw / 2) - width - 8, sh - 56, width, 28, label, panel, Pos.onResetButton)
    reset:initialise()
    panel:addChild(reset)
    local done = ISButton:new(math.floor(sw / 2) + 8, sh - 56, width, 28, text.ui("Done"), panel, Pos.onDoneButton)
    done:initialise()
    panel:addChild(done)
    Pos.editor, Pos.editing = panel, true
    Pos.live, Pos.prev = {}, {}
    return true
end

function Pos.onResetButton()
    Pos.resetAll()
end

function Pos.onDoneButton()
    Pos.stopEdit()
end

function Pos.stopEdit()
    if not Pos.editing then return false end
    Pos.editing, Pos.drag = false, nil
    local panel = Pos.editor
    Pos.editor = nil
    if panel ~= nil then
        if type(panel.removeFromUIManager) == "function" then panel:removeFromUIManager() end
    end
    Pos.save()
    return true
end

function Pos.toggleEdit()
    if Pos.editing then return Pos.stopEdit() end
    return Pos.startEdit()
end

function Pos.onKey(key)
    if Pos.editing and type(Keyboard) == "table" and key == Keyboard.KEY_ESCAPE then Pos.stopEdit() end
end

if type(Events) == "table" and Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(Pos.onKey) end

function Pos.pressMove()
    if not Pos.editing then
        local missions = ProjectALife.UI2Missions
        local journal = missions ~= nil and missions.journal or nil
        if journal ~= nil and type(journal.close) == "function" then journal:close() end
    end
    return Pos.toggleEdit()
end

function Pos.pressReset()
    return Pos.resetAll()
end

if ProjectALife.UI2Prefs ~= nil and type(ProjectALife.UI2Prefs.addRow) == "function" then
    ProjectALife.UI2Prefs.addRow({ key = "moveUi", label = "Move UI elements", values = { "ready", "moving" }, virtual = true,
        names = { ready = "Start", moving = "Stop" }, visible = Pos.on, press = Pos.pressMove,
        read = function() return Pos.editing and "moving" or "ready" end,
        tip = "Closes this window, then drag the subtitles, popups, intro cards, talk strip and other A-Life elements where you want them. Windows can always be dragged by their title bar and remember their place" })
    ProjectALife.UI2Prefs.addRow({ key = "resetUi", label = "Reset UI positions", values = { "ready" }, virtual = true,
        names = { ready = "Reset" }, visible = Pos.on, press = Pos.pressReset,
        read = function() return "ready" end,
        tip = "Puts every moved A-Life window and element back to its default place" })
end

return Pos
