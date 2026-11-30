require "ISUI/ISCollapsableWindow"
require "ISUI/ISUI3DModel"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2ChromeWin"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/Companions/ALifeCompanionSheet"
require "ProjectALife/Companions/ALifeCompanionSheetPanels"
require "ProjectALife/Companions/ALifeCompanionBar"

ProjectALife = ProjectALife or {}

local Ui = { window = nil, grid = 8, panelAlpha = 0.97, portrait = 96 }
ProjectALife.CompanionSheetUi = Ui

function Ui.color(name)
    return ProjectALife.UI2Theme.color(name)
end

function Ui.kit()
    return ProjectALife.UI2Kit
end

function Ui.g(count)
    local px = ProjectALife.TalkUi.px
    return px(Ui.grid * count)
end

function Ui.newView()
    return { ui = {}, hit = { rail = {}, tabs = {}, btns = {}, acts = {} }, first = 1, scroll = 0, cache = nil }
end

function Ui.measureFn(font)
    local Kit = Ui.kit()
    return function(text) return Kit.measure(font, text) end
end

function Ui.layout(items, width, u, measure)
    local lines, flow = {}, nil
    for _, item in ipairs(items) do
        if item.kind == "btn" then
            local w = measure(item.label) + 20 + (item.icon ~= nil and 20 or 0)
            if flow == nil or flow.used + w > width then
                flow = { kind = "flow", h = u + 14, used = 0, items = {} }
                lines[#lines + 1] = flow
            end
            flow.items[#flow.items + 1] = { item = item, x = flow.used, w = w }
            flow.used = flow.used + w + 6
        else
            flow = nil
            lines[#lines + 1] = { kind = item.kind, h = item.kind == "head" and (u + 14) or (u + 10), item = item }
        end
    end
    return lines
end

function Ui.cached(view, model, width, u)
    local key = tostring(model.version) .. "|" .. tostring(model.tab) .. "|" .. tostring(width) .. "|" .. tostring(u)
    if view.cache == nil or view.cache.key ~= key then
        view.cache = { key = key, lines = Ui.layout(model.items or {}, width, u, Ui.measureFn(UIFont.Small)) }
    end
    return view.cache.lines
end

function Ui.inside(r, x, y)
    return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h
end

function Ui.hovered(el, r)
    if type(el.getMouseX) ~= "function" then return false end
    return Ui.inside(r, el:getMouseX(), el:getMouseY())
end

function Ui.clip(el, view, x, y, w, h)
    view.clipTop, view.clipBottom = y, y + h
    if type(el.setStencilRect) == "function" then el:setStencilRect(x, y, w, h) end
end

function Ui.unclip(el, view)
    view.clipTop, view.clipBottom = nil, nil
    if type(el.clearStencilRect) == "function" then el:clearStencilRect() end
end

function Ui.hitAdd(view, x, y, w, h, run, label)
    if view.clipTop ~= nil and (y < view.clipTop or y + h > view.clipBottom) then return nil end
    local r = { x = x, y = y, w = w, h = h, run = run, label = label }
    view.hit.acts[#view.hit.acts + 1] = r
    return r
end

function Ui.button(el, view, x, y, w, h, label, a, run, state)
    local Kit = Ui.kit()
    local r = { x = x, y = y, w = w, h = h }
    local visible = view.clipTop == nil or (y >= view.clipTop and y + h <= view.clipBottom)
    if visible and run ~= nil then Ui.hitAdd(view, x, y, w, h, run, label) end
    local over = visible and run ~= nil and Ui.hovered(el, r)
    local kind = "ghost"
    if state == "danger" then kind = "danger" elseif state == "on" then kind = "primary" end
    local Ch = ProjectALife.UI2Chrome
    Ch.button(el, x, y, w, h, "", kind, over, a, UIFont.Small)
    local text = Kit.fit(UIFont.Small, label, w - Ui.g(1))
    local c = Ui.color(kind == "primary" and "optOnSelect" or (kind == "danger" and "optOnRisky" or "optCyan"))
    Ch.boldText(el, text, x + math.floor((w - Ch.boldWidth(UIFont.Small, text)) / 2), y + math.floor((h - Kit.fontH(UIFont.Small)) / 2), c, a, UIFont.Small)
    return w
end

function Ui.section(el, x, y, w, label, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    ProjectALife.UI2Chrome.section(el, x, y, w, label, a, UIFont.Small, Ui.color("heading"))
    return u + Ui.g(1) + 2
end

function Ui.drawAvatar(el, x, y, size, entry, a)
    local Kit = Ui.kit()
    Kit.rect(el, x, y, size, size, Ui.color("ink"), a)
    Kit.frame(el, x, y, size, size, Ui.color("line"), a)
    local icon = entry.role ~= nil and ProjectALife.CompanionClient.iconFor(entry.role.icon) or nil
    if icon ~= nil then
        el:drawTextureScaled(icon, x + 4, y + 4, size - 8, size - 8, a, 1, 1, 1)
    else
        local letter = string.upper(string.sub(tostring(entry.name or "?"), 1, 1))
        Kit.text(el, letter, x + math.floor((size - Kit.measure(UIFont.Small, letter)) / 2), y + math.floor((size - Kit.fontH(UIFont.Small)) / 2), Ui.color("dim"), a, UIFont.Small)
    end
end

function Ui.drawSilhouette(el, x, y, size, a)
    local Kit = Ui.kit()
    Kit.rect(el, x, y, size, size, Ui.color("raised"), a)
    local fill = Ui.color("line")
    local head = math.floor(size * 0.30)
    Kit.rect(el, x + math.floor((size - head) / 2), y + math.floor(size * 0.18), head, head + 4, fill, a)
    local neck = math.floor(head * 0.5)
    Kit.rect(el, x + math.floor((size - neck) / 2), y + math.floor(size * 0.18) + head + 4, neck, math.floor(size * 0.07), fill, a)
    Kit.rect(el, x + math.floor(size * 0.18), y + math.floor(size * 0.60), math.floor(size * 0.64), size - math.floor(size * 0.60) - 2, fill, a)
end

function Ui.drawRail(el, view, model, x, y, w, h, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local pad = Ui.g(2)
    Kit.rect(el, x, y, w, h, Ui.color("panel"), 0.99 * a)
    Kit.rect(el, x + w, y, 1, h, Ui.color("line"), a)
    local cy = y + pad
    ProjectALife.UI2Chrome.section(el, x + pad, cy, w - 2 * pad, ProjectALife.Text.ui("Companions"), a, UIFont.Small, Ui.color("heading"))
    cy = cy + u + Ui.g(1)
    if #model.rail == 0 then
        local lines = Kit.wrap(UIFont.Small, ProjectALife.Text.ui("No companions yet. Right-click a friendly survivor and ask them to come with you."), w - 2 * pad)
        for _, line in ipairs(lines) do
            Kit.text(el, line, x + pad, cy, Ui.color("faint"), a, UIFont.Small)
            cy = cy + u + 2
        end
        return
    end
    local rowH = math.max(Ui.g(7), 3 * u + Ui.g(2))
    for _, entry in ipairs(model.rail) do
        if cy + rowH > y + h - 4 then break end
        local r = { x = x + Ui.g(1), y = cy, w = w - Ui.g(2), h = rowH - 4, uid = entry.uid }
        view.hit.rail[#view.hit.rail + 1] = r
        local over = Ui.hovered(el, r)
        ProjectALife.UI2Chrome.rowSoft(el, r.x, r.y, r.w, r.h, entry.selected and 2 or (over and 1 or 0), a)
        local badge = r.h - Ui.g(2)
        Ui.drawAvatar(el, r.x + Ui.g(1) + 2, r.y + Ui.g(1), badge, entry, a)
        local tx = r.x + Ui.g(2) + badge + 4
        local room = r.x + r.w - tx - Ui.g(1)
        Kit.text(el, Kit.fit(UIFont.Small, entry.name, room), tx, r.y + Ui.g(1) - 2, Ui.color(entry.selected and "text" or "dim"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, entry.role.label, room), tx, r.y + Ui.g(1) - 2 + u, Ui.color("faint"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, entry.state, room), tx, r.y + Ui.g(1) - 2 + 2 * u, Ui.color(entry.stateTone or "dim"), a, UIFont.Small)
        local dots = ProjectALife.CompanionBar
        if dots ~= nil and dots.on() then dots.dot(Ui, el, r, entry, a) end
        if entry.hp ~= nil then
            local by = r.y + r.h - 5
            Kit.rect(el, tx, by, room, 3, Ui.color("black"), 0.7 * a)
            Kit.rect(el, tx, by, math.floor(room * math.max(0, math.min(100, entry.hp)) / 100), 3, Ui.color(entry.hpTone or "green"), a)
        end
        cy = cy + rowH
    end
end

function Ui.drawHeader(el, view, model, x, y, w, a, size)
    local Kit = Ui.kit()
    local u, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Large)
    local header = model.header
    local pad = Ui.g(1)
    local tx = x + pad
    view.portraitRect = nil
    local height = large + u * 3 + Ui.g(3)
    if size ~= nil and size > 0 then
        size = math.max(size, large + u * 2 + Ui.g(2))
        height = size + 2 * pad
    end
    Kit.rect(el, x, y, w, height, Ui.color("panel"), 0.99 * a)
    Kit.frame(el, x, y, w, height, Ui.color("line"), a)
    if size ~= nil and size > 0 then
        view.portraitRect = { x = x + pad, y = y + pad, w = size, h = size }
        Ui.drawSilhouette(el, x + pad, y + pad, size, a)
        Kit.frame(el, x + pad, y + pad, size, size, Ui.color("line"), a)
        tx = x + pad + size + Ui.g(2)
    end
    local room = x + w - tx - pad
    local cy = y + pad
    Kit.shadow(el, Kit.fit(UIFont.Large, header.name, room), tx, cy, Ui.color("text"), a, UIFont.Large)
    cy = cy + large + 4
    local chipH = u + 6
    local chipW = ProjectALife.UI2Chrome.badge(el, tx, cy, chipH, header.role.label, Ui.color("teal"), a, UIFont.Small)
    ProjectALife.UI2Chrome.badge(el, tx + chipW + 8, cy, chipH, header.state, Ui.color(header.stateTone or "dim"), a, UIFont.Small)
    cy = cy + chipH + Ui.g(1)
    local labelW = math.min(Ui.g(9), math.floor(room * 0.25))
    local barW = math.max(40, math.min(Ui.g(30), room - labelW - Ui.g(11)))
    if header.hp ~= nil then
        local percent = math.max(0, math.min(100, header.hp))
        local tone = ProjectALife.CompanionSheetData.hpTone(percent)
        Kit.text(el, ProjectALife.Text.ui("Health"), tx, cy - 1, Ui.color("dim"), a, UIFont.Small)
        Kit.bar(el, view.ui, "hp:" .. tostring(model.uid), tx + labelW, cy + 2, barW, u - 4, percent / 100, Ui.color(tone))
        Kit.text(el, math.floor(percent) .. "%", tx + labelW + barW + 8, cy - 1, Ui.color(tone), a, UIFont.Small)
        cy = cy + u + 4
    end
    if header.trust ~= nil then
        Kit.text(el, ProjectALife.Text.ui("Trust"), tx, cy - 1, Ui.color("dim"), a, UIFont.Small)
        Kit.bar(el, view.ui, "trust:" .. tostring(model.uid), tx + labelW, cy + 2, barW, u - 4, header.trust, Ui.color(header.trustTone or "accent"))
        Kit.text(el, Kit.fit(UIFont.Small, header.mood or "", room - labelW - barW - 8), tx + labelW + barW + 8, cy - 1, Ui.color(header.trustTone or "accent"), a, UIFont.Small)
    end
    return height
end

function Ui.drawTabs(el, view, model, x, y, w, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local tx = x
    local height = u + Ui.g(2)
    Kit.rect(el, x, y, w, height, Ui.color("ink"), 0.99 * a)
    Kit.rect(el, x, y + height - 1, w, 1, Ui.color("line"), a)
    for _, id in ipairs(ProjectALife.CompanionSheetData.TAB_IDS) do
        local label = string.upper(ProjectALife.CompanionSheetData.tabLabel(id))
        local tw = Kit.measure(UIFont.Small, label) + Ui.g(3)
        local on = model.tab == id
        local r = { x = tx, y = y, w = tw, h = height, id = id }
        local over = Ui.hovered(el, r)
        ProjectALife.UI2Chrome.tab(el, tx, y, tw, height, label, on or over, a, UIFont.Small)
        view.hit.tabs[#view.hit.tabs + 1] = r
        tx = tx + tw + 4
    end
    return height
end

function Ui.drawButton(el, view, entry, x, y, u, a)
    local Kit = Ui.kit()
    local item = entry.item
    local r = { x = x + entry.x, y = y, w = entry.w, h = u + 10, item = item }
    view.hit.btns[#view.hit.btns + 1] = r
    local over = Ui.hovered(el, r)
    local kind = "ghost"
    if item.danger == true then kind = "danger" elseif item.on == true then kind = "primary" end
    local armed = ProjectALife.CompanionSheet.model ~= nil and ProjectALife.CompanionSheet.model.confirming == true and item.id == "dismiss"
    if armed then kind = "warm" end
    ProjectALife.UI2Chrome.button(el, r.x, r.y, r.w, r.h, "", kind, over, a, UIFont.Small)
    local tx = r.x + 10
    if item.icon ~= nil then
        el:drawTextureScaled(item.icon, tx - 2, r.y + 3, u + 4, u + 4, a, 1, 1, 1)
        tx = tx + 20
    end
    local label = armed and ProjectALife.Text.ui("Click again to confirm") or item.label
    ProjectALife.UI2Chrome.boldText(el, label, tx, r.y + 5, kind == "ghost" and Ui.color("optCyan") or Ui.color(kind == "warm" and "optOnImportant" or (kind == "danger" and "optOnRisky" or "optOnSelect")), a, UIFont.Small)
end

function Ui.drawLine(el, view, line, x, y, w, u, a)
    local Kit = Ui.kit()
    local item = line.item
    if line.kind == "flow" then
        for _, entry in ipairs(line.items) do Ui.drawButton(el, view, entry, x, y, u, a) end
    elseif line.kind == "head" then
        ProjectALife.UI2Chrome.section(el, x, y + 6, w, item.label, a, UIFont.Small, Ui.color("heading"))
    elseif line.kind == "bar" then
        local labelW = math.min(150, math.floor(w * 0.3))
        local barW = math.floor(w * 0.36)
        Kit.text(el, Kit.fit(UIFont.Small, item.label, labelW - 6), x, y + 2, Ui.color("dim"), a, UIFont.Small)
        Kit.bar(el, view.ui, "b:" .. tostring(item.id) .. "|" .. tostring(ProjectALife.CompanionSheet.uid), x + labelW, y + 4, barW, u - 4, item.value, Ui.color(item.tone))
        Kit.text(el, Kit.fit(UIFont.Small, item.text, w - labelW - barW - 10), x + labelW + barW + 8, y + 2, Ui.color(item.tone), a, UIFont.Small)
    elseif line.kind == "text" then
        local labelW = math.min(150, math.floor(w * 0.3))
        Kit.text(el, Kit.fit(UIFont.Small, item.label, labelW - 6), x, y + 2, Ui.color("dim"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, item.text, w - labelW), x + labelW, y + 2, Ui.color(item.tone), a, UIFont.Small)
    elseif line.kind == "line" then
        Kit.text(el, item.when, x, y + 2, Ui.color("faint"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, item.text, w - 86), x + 86, y + 2, Ui.color(item.tone), a, UIFont.Small)
    end
end

function Ui.scrollbar(el, x, y, h, first, total, a)
    if total <= 0 then return end
    ProjectALife.UI2Chrome.scroll(el, x, y, h, total + 1, first + 1, 1, a)
end

function Ui.drawLines(el, view, model, x, y, w, h, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local lines = Ui.cached(view, model, w, u)
    view.pixel = false
    view.first = math.max(1, math.min(view.first or 1, math.max(1, #lines)))
    view.lineCount = #lines
    local cy = y
    local last = view.first - 1
    for index = view.first, #lines do
        local line = lines[index]
        if cy + line.h > y + h then break end
        Ui.drawLine(el, view, line, x, cy, w, u, a)
        cy = cy + line.h
        last = index
    end
    view.last = last
    if view.first > 1 or last < #lines then
        Ui.scrollbar(el, x + w + 4, y, h, view.first - 1, #lines - (last - view.first + 1), a)
    end
end

function Ui.drawContent(el, view, model, x, y, w, h, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    if model.empty ~= nil then
        Kit.text(el, model.empty, x, y + 4, Ui.color("faint"), a, UIFont.Small)
        return
    end
    local Panels = ProjectALife.CompanionSheetPanels
    if model.tab == "stats" and model.panels ~= nil then
        view.pixel = true
        Panels.drawStats(Ui, el, view, model, x, y, w, h, a)
    elseif model.tab == "gear" and model.gear ~= nil then
        view.pixel = true
        Panels.drawGear(Ui, el, view, model, x, y, w, h, a)
    else
        Ui.drawLines(el, view, model, x, y, w - 8, h, a)
    end
end

function Ui.paint(el, view, x, y, w, h, a, portraitSize)
    local Kit = Ui.kit()
    local sheet = ProjectALife.CompanionSheet
    local model = sheet.tick(Kit.now())
    view.hit = { rail = {}, tabs = {}, btns = {}, acts = {}, close = view.hit and view.hit.close or nil }
    view.clipTop, view.clipBottom = nil, nil
    if model == nil then return end
    local pad = Ui.g(2)
    local rw = math.max(Ui.g(22), math.min(Ui.g(30), math.floor(w * 0.26)))
    Ui.drawRail(el, view, model, x, y, rw, h, a)
    local mx = x + rw + pad
    local mw = w - rw - pad * 2
    local my = y + Ui.g(1)
    if model.header == nil then
        Kit.text(el, ProjectALife.Text.ui("Pick a companion on the left."), mx, my + pad, Ui.color("faint"), a, UIFont.Small)
        return
    end
    local used = Ui.drawHeader(el, view, model, mx, my, mw, a, portraitSize)
    my = my + used + Ui.g(1)
    local quick = ProjectALife.CompanionBar
    if quick ~= nil and quick.on() then my = my + quick.draw(Ui, el, view, model, mx, my, mw, a, h) end
    my = my + Ui.drawTabs(el, view, model, mx, my, mw, a) + Ui.g(1)
    local bottom = y + h - pad
    Ui.clip(el, view, mx, my, mw, bottom - my)
    Ui.drawContent(el, view, model, mx, my, mw, bottom - my, a)
    Ui.unclip(el, view)
end

function Ui.click(view, x, y)
    local sheet = ProjectALife.CompanionSheet
    for _, r in ipairs(view.hit.acts) do
        if Ui.inside(r, x, y) then
            r.run()
            return true
        end
    end
    for _, r in ipairs(view.hit.rail) do
        if Ui.inside(r, x, y) then
            sheet.select(r.uid)
            view.first, view.scroll = 1, 0
            return true
        end
    end
    for _, r in ipairs(view.hit.tabs) do
        if Ui.inside(r, x, y) then
            sheet.setTab(r.id)
            view.first, view.scroll = 1, 0
            return true
        end
    end
    for _, r in ipairs(view.hit.btns) do
        if Ui.inside(r, x, y) then
            sheet.press(r.item)
            return true
        end
    end
    return false
end

function Ui.wheel(view, delta)
    local step = delta > 0 and 1 or -1
    if view.pixel == true then
        local limit = math.max(0, (view.contentH or 0) - (view.viewH or 0))
        view.scroll = math.max(0, math.min(limit, (view.scroll or 0) + step * Ui.g(5)))
        return true
    end
    local count = view.lineCount or 0
    view.first = math.max(1, math.min(math.max(1, count), (view.first or 1) + step))
    return true
end

function Ui.drawTab(win, x, y, w, h, a)
    win.sheetView = win.sheetView or Ui.newView()
    Ui.paint(win, win.sheetView, x, y, w, h, a, 0)
end

function Ui.tabClick(win, x, y)
    if win.sheetView == nil then return false end
    return Ui.click(win.sheetView, x, y)
end

function Ui.tabWheel(win, delta)
    if win.sheetView == nil then return false end
    return Ui.wheel(win.sheetView, delta)
end

Ui.Window = ISCollapsableWindow:derive("ALifeCompanionSheetWindow")

Ui.CHROME = { "closeButton", "collapseButton", "pinButton", "infoButton", "resizeWidget", "resizeWidget2" }

function Ui.Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:setResizable(false)
    self.backgroundColor = ProjectALife.UI2Theme.rgba("black", 0)
    self.borderColor = ProjectALife.UI2Theme.rgba("black", 0)
    self.view = Ui.newView()
    for _, name in ipairs(Ui.CHROME) do
        local child = self[name]
        if type(child) == "table" and type(child.setVisible) == "function" then child:setVisible(false) end
    end
    self:setTitle(ProjectALife.Text.ui("Companions"))
end

function Ui.Window:prerender()
end

function Ui.Window:render()
    local ok, err = pcall(Ui.paintWindow, self)
    if not ok and self.failedOnce ~= true then
        self.failedOnce = true
        print("[ALIFE-UI2] companion sheet failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function Ui.paintWindow(win)
    local Kit = Ui.kit()
    Kit.tick(win.view.ui)
    local w, h = win.width, win.height
    local intro = Kit.anim(win.view.ui, "intro", 1, 0.8, 0)
    local a = ProjectALife.TalkUi.opacity() * intro
    Ui.panelDrawn = Ui.panelAlpha * math.max(0.95, intro)
    local Chrome = ProjectALife.UI2Chrome
    Chrome.window(win, 0, 0, w, h, Ui.panelDrawn)
    local u = Kit.fontH(UIFont.Small)
    local bar = u + Ui.g(1)
    Chrome.boldText(win, string.upper(ProjectALife.Text.ui("Companions")), Ui.g(2), math.floor((bar - u) / 2) + 2, ProjectALife.UI2Theme.skin("misc").optLight, a, UIFont.Small, 0, 0.5)
    local closeX, closeW = Chrome.closeKey(win, w - Ui.g(1), 4, bar - 2, "Esc", a)
    local close = { x = closeX, y = 4, w = closeW, h = bar - 2 }
    Chrome.divider(win, 1, bar + 3, w - 2, a)
    Ui.paint(win, win.view, 1, bar + 4, w - 2, h - bar - 5, a, Ui.g(12))
    win.view.hit.close = close
    if win.joypadData ~= nil and win.padIndex ~= nil then Ui.padDraw(win, a) end
end

function Ui.Window:onMouseDown(x, y)
    local close = self.view.hit.close
    if Ui.inside(close, x, y) then
        self:close()
        return true
    end
    if Ui.click(self.view, x, y) then return true end
    return ISCollapsableWindow.onMouseDown(self, x, y)
end

function Ui.Window:onMouseWheel(delta)
    return Ui.wheel(self.view, delta)
end

function Ui.shiftDown()
    if Keyboard == nil or type(isKeyDown) ~= "function" then return false end
    return isKeyDown(Keyboard.KEY_LSHIFT) == true or isKeyDown(Keyboard.KEY_RSHIFT) == true
end

function Ui.key(win, key)
    local sheet = ProjectALife.CompanionSheet
    if Keyboard == nil then return false end
    if key == Keyboard.KEY_ESCAPE then
        win:close()
        return true
    end
    local moved = false
    if key == Keyboard.KEY_TAB then
        moved = sheet.nextTab(Ui.shiftDown() and -1 or 1)
    elseif key == Keyboard.KEY_RIGHT then
        moved = sheet.nextTab(1)
    elseif key == Keyboard.KEY_LEFT then
        moved = sheet.nextTab(-1)
    elseif key == Keyboard.KEY_DOWN then
        moved = sheet.nextCompanion(1)
    elseif key == Keyboard.KEY_UP then
        moved = sheet.nextCompanion(-1)
    else
        return false
    end
    win.view.first, win.view.scroll = 1, 0
    return moved
end

function Ui.Window:isKeyConsumed(key)
    if Keyboard == nil then return false end
    return key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_TAB or key == Keyboard.KEY_LEFT or key == Keyboard.KEY_RIGHT
        or key == Keyboard.KEY_UP or key == Keyboard.KEY_DOWN
end

function Ui.Window:onKeyPress(key)
    Ui.key(self, key)
end

function Ui.Window:onKeyRepeat(key)
    if Keyboard ~= nil and key ~= Keyboard.KEY_ESCAPE then Ui.key(self, key) end
end

function Ui.Window:close()
    ProjectALife.UI2Chrome.padRelease(self)
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if self.portrait ~= nil then self.portrait:setVisible(false) end
    if Ui.window == self then Ui.window = nil end
    local panels = ProjectALife.CompanionSheetPanels
    if panels ~= nil and type(panels.closed) == "function" then panels.closed() end
end

Ui.padPlayer = 0

function Ui.padCount(view)
    local hit = view.hit
    if type(hit) ~= "table" then return 0 end
    return #(hit.btns or {}) + #(hit.acts or {})
end

function Ui.padTarget(view, index)
    local hit = view.hit
    if type(hit) ~= "table" or index == nil or index < 1 then return nil end
    local btns = hit.btns or {}
    if index <= #btns then return btns[index] end
    return (hit.acts or {})[index - #btns]
end

function Ui.padMove(win, step)
    local count = Ui.padCount(win.view)
    if count == 0 then
        win.padIndex = nil
        return false
    end
    local index = (tonumber(win.padIndex) or 0) + step
    if win.padIndex == nil and step < 0 then index = count end
    if index < 1 then index = count elseif index > count then index = 1 end
    win.padIndex = index
    return true
end

function Ui.padPress(win)
    local r = Ui.padTarget(win.view, win.padIndex)
    if r == nil then return Ui.padMove(win, 1) end
    if r.item ~= nil then
        ProjectALife.CompanionSheet.press(r.item)
    elseif type(r.run) == "function" then
        r.run()
    end
    return true
end

function Ui.padReset(win)
    win.view.first, win.view.scroll = 1, 0
    win.padIndex = nil
end

function Ui.padDraw(win, a)
    local count = Ui.padCount(win.view)
    if count == 0 then return false end
    if win.padIndex > count then win.padIndex = count end
    local r = Ui.padTarget(win.view, win.padIndex)
    if r == nil then return false end
    local Kit = Ui.kit()
    Kit.frame(win, r.x - 2, r.y - 2, r.w + 4, r.h + 4, Ui.color("optSelect"), a)
    Kit.frame(win, r.x - 3, r.y - 3, r.w + 6, r.h + 6, Ui.color("optSelect"), 0.5 * a)
    return true
end

function Ui.Window:onJoypadDown(button, joypadData)
    if self.padPlayer == nil or type(Joypad) ~= "table" then return ISCollapsableWindow.onJoypadDown(self, button, joypadData) end
    if ProjectALife.UI2Chrome.padStale(self) then return end
    if button == Joypad.BButton then
        self:close()
    elseif button == Joypad.AButton then
        Ui.padPress(self)
    elseif button == Joypad.XButton then
        Ui.padMove(self, 1)
    elseif button == Joypad.YButton then
        Ui.padMove(self, -1)
    elseif button == Joypad.LBumper then
        Ui.wheel(self.view, -1)
    elseif button == Joypad.RBumper then
        Ui.wheel(self.view, 1)
    end
end

function Ui.Window:onJoypadDirUp(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirUp(self, joypadData) end
    ProjectALife.CompanionSheet.nextCompanion(-1)
    Ui.padReset(self)
end

function Ui.Window:onJoypadDirDown(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirDown(self, joypadData) end
    ProjectALife.CompanionSheet.nextCompanion(1)
    Ui.padReset(self)
end

function Ui.Window:onJoypadDirLeft(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirLeft(self, joypadData) end
    ProjectALife.CompanionSheet.nextTab(-1)
    Ui.padReset(self)
end

function Ui.Window:onJoypadDirRight(joypadData)
    if self.padPlayer == nil then return ISCollapsableWindow.onJoypadDirRight(self, joypadData) end
    ProjectALife.CompanionSheet.nextTab(1)
    Ui.padReset(self)
end

function Ui.portraitPrerender(model)
    model.javaObject:setAnimate(false)
end

function Ui.syncPortrait(win)
    local model = ProjectALife.CompanionSheet.model
    local uid = model ~= nil and model.uid or nil
    local rect = win.view.portraitRect
    if uid ~= win.portraitUid then
        win.portraitUid = uid
        local body = uid ~= nil and ProjectALife.CompanionSheet.bodyFor(uid) or nil
        if body == nil or type(ISUI3DModel) ~= "table" then
            if win.portrait ~= nil then win.portrait:setVisible(false) end
        else
            local ok = pcall(function()
                if win.portrait == nil then
                    local portrait = ISUI3DModel:new(0, 0, Ui.portrait, Ui.portrait)
                    portrait:initialise()
                    win:addChild(portrait)
                    portrait:setIsometric(false)
                    portrait:setDirection(IsoDirections.S)
                    portrait:setDoRandomExtAnimations(false)
                    portrait:setState("idle")
                    portrait:setZoom(10)
                    portrait:setYOffset(-0.75)
                    portrait.prerender = Ui.portraitPrerender
                    win.portrait = portrait
                end
                win.portrait:setCharacter(body)
                win.portrait:setVisible(true)
            end)
            if not ok and win.portrait ~= nil then win.portrait:setVisible(false) end
        end
    end
    if win.portrait ~= nil and rect ~= nil then
        win.portrait:setX(rect.x)
        win.portrait:setY(rect.y)
        win.portrait:setWidth(rect.w)
        win.portrait:setHeight(rect.h)
    end
end

function Ui.size(sw, sh)
    local px = ProjectALife.TalkUi.px
    local w = math.min(px(math.min(1040, math.floor(sw * 0.7))), sw - 40)
    local h = math.min(px(math.min(660, math.floor(sh * 0.74))), sh - 40)
    return w, h
end

function Ui.Window:update()
    ISCollapsableWindow.update(self)
    local scale = ProjectALife.TalkUi.textScale()
    if self.scaleSeen ~= scale then
        self.scaleSeen = scale
        local sw, sh = ProjectALife.UI2Hud.screen()
        local w, h = Ui.size(sw, sh)
        self:setWidth(w)
        self:setHeight(h)
        self:setX(math.floor((sw - w) / 2))
        self:setY(math.floor((sh - h) / 2))
    end
    Ui.syncPortrait(self)
end

function Ui.show()
    if Ui.window ~= nil then
        Ui.window:bringToTop()
        ProjectALife.UI2Chrome.padTake(Ui.window, Ui.padPlayer, "padfocus_companion")
        return Ui.window
    end
    local sw, sh = ProjectALife.UI2Hud.screen()
    local w, h = Ui.size(sw, sh)
    local win = Ui.Window:new(math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    win.scaleSeen = ProjectALife.TalkUi.textScale()
    win:initialise()
    win:setWantKeyEvents(true)
    win:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(win, "companionSheet") end
    Ui.window = win
    ProjectALife.UI2Chrome.padTake(win, Ui.padPlayer, "padfocus_companion")
    return win
end

function Ui.hide()
    if Ui.window ~= nil then Ui.window:close() end
end

return Ui
