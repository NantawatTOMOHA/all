require "ISUI/ISCollapsableWindow"
require "ISUI/ISTextEntryBox"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Admin/ALifeGmClient"
require "ProjectALife/Admin/ALifeGmPlan"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"

ProjectALife = ProjectALife or {}

local S = { window = nil, opened = 0, copies = 0, exports = 0 }
ProjectALife.UI2GmStatus = S

S.showMembers = 6
S.showRows = 10
S.showOrders = 6
S.showPlaces = 4

function S.text(s, vars) return ProjectALife.Text.ui(s, vars) end
function S.kit() return ProjectALife.UI2Kit end
function S.theme() return ProjectALife.UI2Theme end
function S.client() return ProjectALife.GmClient end
function S.plan() return ProjectALife.GmPlan end

S.Window = ISCollapsableWindow:derive("ALifeUI2GmStatus")

function S.Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:setResizable(false)
    self.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.ui, self.hit, self.scroll, self.selected = {}, {}, 0, nil
    self:setTitle(ProjectALife.Text.ui("GM plan"))
    local entry = ISTextEntryBox:new("", 0, 0, 100, S.kit().fontH(UIFont.Small) + 10)
    entry:initialise()
    entry:instantiate()
    entry.backgroundColor = S.kit().T.rgba("black", 0.7)
    entry.borderColor = S.kit().T.rgba("optKeyEdge", 0.6)
    if type(entry.setPlaceholderText) == "function" then entry:setPlaceholderText(ProjectALife.Text.ui("Note for the selected entry")) end
    self:addChild(entry)
    self.note = entry
end

function S.Window:prerender()
end

function S.Window:render()
    local ok, err = pcall(S.draw, self)
    if not ok and self.failedOnce ~= true then
        self.failedOnce = true
        print("[ALIFE-UI2] gm plan failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function S.typeColor(kind)
    local c = S.theme().c
    if kind == "spawn" then return c.green end
    if kind == "place" then return c.optRisky end
    return c.amber
end

function S.select(win, index)
    win.selected = index
    local entry = S.plan().items[index]
    win.note:setText(entry ~= nil and tostring(entry.note or "") or "")
end

function S.button(win, x, y, w, h, label, mx, my, a)
    local Kit, Ch = S.kit(), ProjectALife.UI2Chrome
    Ch.button(win, x, y, w, h, label, "ghost", mx >= x and mx <= x + w and my >= y and my <= y + h, a, UIFont.Small)
    return { x = x, y = y, w = w, h = h }
end

function S.draw(win)
    local Kit, T, Ch = S.kit(), S.theme(), ProjectALife.UI2Chrome
    local K = T.skin("tools")
    local client, plan = S.client(), S.plan()
    Kit.tick(win.ui)
    local w = win.width
    local u = Kit.fontH(UIFont.Small)
    local a = ProjectALife.TalkUi.opacity() * Kit.anim(win.ui, "intro", 1, 0.8, 0)
    local pad = Ch.px(20)
    win.hit = { rows = {}, ups = {}, downs = {}, dels = {}, runs = {}, cancels = {}, removes = {} }
    Ch.window(win, 0, 0, w, win.height, a)
    local headW, headH = Ch.heading(win, pad, pad, ProjectALife.Text.ui("GM PLAN"), a, UIFont.Medium)
    local keyH = u + Ch.px(8)
    local closeX, closeW = Ch.closeKey(win, w - pad, pad + math.floor((headH - keyH) / 2), keyH, "Esc", a)
    win.hit.close = { x = closeX, y = pad, w = closeW, h = headH }
    local mode = client.execOn() and ProjectALife.Text.ui("running is ON") or ProjectALife.Text.ui("log only, nothing is executed")
    Kit.text(win, mode, pad + headW + Ch.px(14), pad + math.floor((headH - u) / 2), client.execOn() and K.optRisky or K.dim, a)
    local y = pad + headH + Ch.px(12)
    local rowH = u + 10
    local mx, my = win:getMouseX(), win:getMouseY()

    local selected = client.selected
    Kit.text(win, ProjectALife.Text.ui("SELECTED SQUAD"), pad, y, K.dim, a)
    y = y + u + 4
    if selected == nil then
        Kit.text(win, ProjectALife.Text.ui("None. Right-click an NPC: GM, select this squad"), pad, y, K.faint, a)
        y = y + rowH
    else
        local head = ProjectALife.Text.ui("{id}  {name}  faction {faction}  {n} members, {live} loaded",
            { id = tostring(selected.short or ""), name = tostring(selected.name or selected.faction), faction = tostring(selected.faction),
              n = selected.size or 0, live = selected.active or 0 })
        Kit.text(win, Kit.fit(UIFont.Small, head, w - pad * 2), pad, y, K.text, a)
        y = y + rowH
        for index, member in ipairs(selected.members or {}) do
            if index > S.showMembers then break end
            local line = tostring(member.name) .. "  " .. tostring(member.profile or "") .. "  " .. tostring(member.stance) .. "  "
                .. tostring(member.x) .. "," .. tostring(member.y) .. "," .. tostring(member.z)
            Kit.text(win, Kit.fit(UIFont.Small, line, w - pad * 2 - 16), pad + 12, y, member.live and K.dim or K.faint, a)
            y = y + u + 3
        end
        if selected.order ~= nil then
            Kit.text(win, ProjectALife.Text.ui("Live order: {kind} at {x},{y}", { kind = client.kindLabel(selected.order.kind), x = selected.order.x, y = selected.order.y }),
                pad + 12, y, K.amber, a)
            y = y + u + 3
        end
        y = y + 4
    end

    Kit.text(win, ProjectALife.Text.ui("PLAN ({n})", { n = #plan.items }), pad, y + 6, K.dim, a)
    y = y + u + 10
    local count = #plan.items
    win.scroll = math.max(0, math.min(win.scroll or 0, count - S.showRows))
    win.listY, win.listCount = y, count
    if count == 0 then
        Kit.text(win, ProjectALife.Text.ui("Empty. Pick something in the GM right-click menu"), pad, y, K.faint, a)
        y = y + rowH
    end
    local exec = client.execOn()
    local runW = Kit.measure(UIFont.Small, ProjectALife.Text.ui("Run")) + 20
    local smallW = rowH
    for offset = 0, S.showRows - 1 do
        local index = win.scroll + offset + 1
        local entry = plan.items[index]
        if entry == nil then break end
        local on = win.selected == index
        Ch.rowSoft(win, pad, y, w - pad * 2, rowH, on and 2 or 0, a)
        local right = w - pad - 6
        local delBox = S.button(win, right - smallW, y, smallW, rowH, "x", mx, my, a)
        win.hit.dels[#win.hit.dels + 1] = { x = delBox.x, y = delBox.y, w = delBox.w, h = delBox.h, id = index }
        right = right - smallW - 4
        local downBox = S.button(win, right - smallW, y, smallW, rowH, "v", mx, my, a)
        win.hit.downs[#win.hit.downs + 1] = { x = downBox.x, y = downBox.y, w = downBox.w, h = downBox.h, id = index }
        right = right - smallW - 4
        local upBox = S.button(win, right - smallW, y, smallW, rowH, "^", mx, my, a)
        win.hit.ups[#win.hit.ups + 1] = { x = upBox.x, y = upBox.y, w = upBox.w, h = upBox.h, id = index }
        right = right - smallW - 4
        if exec then
            local runBox = S.button(win, right - runW, y, runW, rowH, ProjectALife.Text.ui("Run"), mx, my, a)
            win.hit.runs[#win.hit.runs + 1] = { x = runBox.x, y = runBox.y, w = runBox.w, h = runBox.h, id = index }
            right = right - runW - 4
        end
        local color = S.typeColor(entry.type)
        Kit.rect(win, pad + 6, y + math.floor(rowH / 2) - 3, 6, 6, color, a)
        Kit.text(win, Kit.fit(UIFont.Small, plan.line(index), right - pad - 24), pad + 20, y + 5, on and K.text or K.dim, a)
        win.hit.rows[#win.hit.rows + 1] = { x = pad, y = y, w = right - pad, h = rowH, id = index }
        y = y + rowH + 2
    end
    if count > S.showRows then
        Ch.scroll(win, w - pad - 2, win.listY, (rowH + 2) * S.showRows, count, win.scroll + 1, S.showRows, a)
    end
    y = y + 6

    local noteW = w - pad * 2 - 140
    win.note:setX(pad)
    win.note:setY(y)
    win.note:setWidth(noteW)
    win.note:setHeight(rowH)
    local setLabel = ProjectALife.Text.ui("Set note")
    local setW = Kit.measure(UIFont.Small, setLabel) + 28
    win.hit.setNote = S.button(win, pad + noteW + 8, y, setW, rowH, setLabel, mx, my, a)
    y = y + rowH + 10

    local x = pad
    local labels = { { "copy", ProjectALife.Text.ui("Copy all") }, { "export", ProjectALife.Text.ui("Export to file") }, { "clear", ProjectALife.Text.ui("Clear") } }
    if exec then labels[#labels + 1] = { "runAll", ProjectALife.Text.ui("Run all") } end
    for _, item in ipairs(labels) do
        local bw = Kit.measure(UIFont.Small, item[2]) + 28
        win.hit[item[1]] = S.button(win, x, y, bw, rowH, item[2], mx, my, a)
        x = x + bw + 8
    end
    y = y + rowH + 8
    if win.message ~= nil then
        Kit.text(win, Kit.fit(UIFont.Small, win.message, w - pad * 2), pad, y, K.dim, a)
        y = y + u + 6
    end

    if exec then
        Kit.text(win, ProjectALife.Text.ui("LIVE ORDERS"), pad, y + 4, K.dim, a)
        y = y + u + 8
        if #client.orders == 0 then
            Kit.text(win, ProjectALife.Text.ui("No live orders"), pad, y, K.faint, a)
            y = y + rowH
        end
        for index, order in ipairs(client.orders) do
            if index > S.showOrders then break end
            local left = order.left ~= nil and ProjectALife.Text.ui("{h} h left", { h = string.format("%.1f", order.left) }) or ProjectALife.Text.ui("until cancelled")
            local line = ProjectALife.Text.ui("{id} {name}: {kind} at {x},{y}  {near}/{n} there  {left}",
                { id = order.short, name = tostring(order.name), kind = client.kindLabel(order.kind), x = order.x, y = order.y,
                  near = order.near, n = order.size, left = left })
            local label = ProjectALife.Text.ui("Cancel")
            local bw = Kit.measure(UIFont.Small, label) + 24
            local bx = w - pad - bw
            Kit.text(win, Kit.fit(UIFont.Small, line, bx - pad - 10), pad, y + 3, K.text, a)
            local box = S.button(win, bx, y, bw, rowH, label, mx, my, a)
            win.hit.cancels[#win.hit.cancels + 1] = { x = box.x, y = box.y, w = box.w, h = box.h, id = order.gid }
            y = y + rowH + 4
        end
        if client.placeOn() then
            Kit.text(win, ProjectALife.Text.ui("PLACED"), pad, y + 4, K.dim, a)
            y = y + u + 8
            if #client.places == 0 then
                Kit.text(win, ProjectALife.Text.ui("Nothing placed"), pad, y, K.faint, a)
                y = y + rowH
            end
            for index, place in ipairs(client.places) do
                if index > S.showPlaces then break end
                local line = ProjectALife.Text.ui("{what} at {x},{y} facing {dir}, {state}",
                    { what = tostring(place.label), x = place.x, y = place.y, dir = tostring(place.dir), state = tostring(place.state) })
                local label = ProjectALife.Text.ui("Remove")
                local bw = Kit.measure(UIFont.Small, label) + 24
                local bx = w - pad - bw
                Kit.text(win, Kit.fit(UIFont.Small, line, bx - pad - 10), pad, y + 3, K.text, a)
                local box = S.button(win, bx, y, bw, rowH, label, mx, my, a)
                win.hit.removes[#win.hit.removes + 1] = { x = box.x, y = box.y, w = box.w, h = box.h, id = place.key }
                y = y + rowH + 4
            end
        end
        local allLabel = ProjectALife.Text.ui("Clear all live orders")
        local aw = Kit.measure(UIFont.Small, allLabel) + 28
        win.hit.clearLive = S.button(win, pad, y + 4, aw, rowH, allLabel, mx, my, a)
        y = y + rowH + 8
    end
    win.contentBottom = y + pad
end

function S.say(win, text)
    win.message = text
end

function S.Window:onMouseDown(x, y)
    local inside = function(r) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end
    local client, plan = S.client(), S.plan()
    local hit = self.hit
    if inside(hit.close) then self:close(); return true end
    for _, box in ipairs(hit.ups or {}) do
        if inside(box) then
            if plan.move(box.id, -1) and self.selected == box.id then self.selected = box.id - 1 end
            return true
        end
    end
    for _, box in ipairs(hit.downs or {}) do
        if inside(box) then
            if plan.move(box.id, 1) and self.selected == box.id then self.selected = box.id + 1 end
            return true
        end
    end
    for _, box in ipairs(hit.dels or {}) do
        if inside(box) then
            plan.remove(box.id)
            self.selected = nil
            self.note:setText("")
            return true
        end
    end
    for _, box in ipairs(hit.runs or {}) do
        if inside(box) then
            client.runEntry(self.playerNum, box.id)
            return true
        end
    end
    for _, box in ipairs(hit.rows or {}) do
        if inside(box) then S.select(self, box.id); return true end
    end
    if inside(hit.setNote) then
        if self.selected ~= nil and plan.setNote(self.selected, self.note:getText()) then
            S.say(self, ProjectALife.Text.ui("Note saved"))
        else
            S.say(self, ProjectALife.Text.ui("Click an entry first"))
        end
        return true
    end
    if inside(hit.copy) then
        local ok, why = plan.copy()
        if ok then S.copies = S.copies + 1 end
        S.say(self, ok and ProjectALife.Text.ui("Copied {n} lines", { n = #plan.items }) or ProjectALife.Text.ui("Nothing to copy"))
        return true
    end
    if inside(hit.export) then
        local ok = plan.export()
        if ok then S.exports = S.exports + 1 end
        S.say(self, ok and ProjectALife.Text.ui("Written to Zomboid/Lua/alife_scenario.txt") or ProjectALife.Text.ui("Nothing to export"))
        return true
    end
    if inside(hit.clear) then
        local removed = plan.clear()
        self.selected = nil
        self.note:setText("")
        S.say(self, ProjectALife.Text.ui("Cleared {n} entries", { n = removed }))
        return true
    end
    if inside(hit.runAll) then
        local ran = client.runAll(self.playerNum)
        S.say(self, ProjectALife.Text.ui("Ran {n} entries", { n = ran }))
        return true
    end
    for _, box in ipairs(hit.cancels or {}) do
        if inside(box) then client.cancel(self.playerNum, box.id); return true end
    end
    for _, box in ipairs(hit.removes or {}) do
        if inside(box) then client.removePlace(self.playerNum, box.id); return true end
    end
    if inside(hit.clearLive) then client.clearAll(self.playerNum); client.clearPlaces(self.playerNum); return true end
    return ISCollapsableWindow.onMouseDown(self, x, y)
end

function S.Window:onMouseWheel(delta)
    if (self.listCount or 0) <= S.showRows then return false end
    self.scroll = math.max(0, math.min((self.scroll or 0) + (delta > 0 and 2 or -2), self.listCount - S.showRows))
    return true
end

function S.Window:isKeyConsumed(key)
    return Keyboard ~= nil and key == Keyboard.KEY_ESCAPE
end

function S.Window:onKeyRelease(key)
    if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then self:close() end
end

function S.Window:update()
    ISCollapsableWindow.update(self)
    local bottom = self.contentBottom
    if bottom ~= nil and math.abs(bottom - self.height) > 2 then
        self:setHeight(bottom)
    end
end

function S.Window:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if S.window == self then S.window = nil end
end

function S.open(playerNum)
    playerNum = playerNum or 0
    if not S.client().on() then return nil, "gm_off" end
    if S.window ~= nil then S.window:close() end
    local sw, sh = ProjectALife.UI2Hud.screen()
    local px = ProjectALife.TalkUi.px
    local w = math.min(math.max(px(640), math.min(px(820), px(math.floor(sw * 0.5)))), sw - 40)
    local win = S.Window:new(math.floor((sw - w) / 2), math.floor(sh * 0.06), w, px(300))
    win.playerNum = playerNum
    win:initialise()
    win:setWantKeyEvents(true)
    win:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(win, "gmStatus") end
    S.window = win
    S.opened = S.opened + 1
    if S.client().execOn() then S.client().refresh(playerNum) end
    S.client().show(playerNum)
    return win
end

return S
