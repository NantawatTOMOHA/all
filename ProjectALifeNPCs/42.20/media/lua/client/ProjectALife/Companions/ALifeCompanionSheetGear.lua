require "ProjectALife/Core/ALifeText"
require "ProjectALife/Companions/ALifeCompanionInventory"
require "ProjectALife/Companions/ALifeCompanionSheet"

ProjectALife = ProjectALife or {}

local Gear = { icons = {}, made = 0, mine = nil, mineAt = -1000000000, mineMs = 800, mineMax = 150, loot = { uid = nil, container = nil } }
ProjectALife.CompanionSheetGear = Gear

function Gear.sheet()
    return ProjectALife.CompanionSheet
end

function Gear.player()
    local client = ProjectALife.CompanionClient
    return client ~= nil and client.player() or nil
end

function Gear.icon(fullType)
    local known = Gear.icons[fullType]
    if known ~= nil then return known or nil end
    if Gear.made >= 4 or type(instanceItem) ~= "function" then return nil end
    Gear.made = Gear.made + 1
    local texture = false
    pcall(function()
        local item = instanceItem(fullType)
        local found = item ~= nil and item:getTex() or nil
        if found ~= nil then texture = found end
    end)
    Gear.icons[fullType] = texture
    return texture or nil
end

function Gear.playerRows(now)
    if Gear.mine ~= nil and now - Gear.mineAt < Gear.mineMs then return Gear.mine end
    local inv = ProjectALife.CompanionInventory
    local rows, index = {}, {}
    local player = Gear.player()
    pcall(function()
        local list = player:getInventory():getItems()
        for position = 0, list:size() - 1 do
            local item = list:get(position)
            if not player:isEquipped(item) then
                local fullType = tostring(item:getFullType())
                local row = index[fullType]
                if row ~= nil then
                    row.c = row.c + 1
                elseif #rows < Gear.mineMax then
                    row = { t = fullType, n = tostring(item:getDisplayName()), c = 1, w = tonumber(item:getActualWeight()) or 0,
                        cat = inv.classify(item:getDisplayCategory(), item:getCategory()), sec = 0 }
                    row.sec = inv.sectionIndex(row.cat)
                    index[fullType] = row
                    rows[#rows + 1] = row
                end
            end
        end
    end)
    table.sort(rows, inv.compare)
    Gear.mine, Gear.mineAt = rows, now
    return rows
end

function Gear.canOpenFull(model)
    if model.canEdit ~= true or model.uid == nil then return false end
    if type(ISInventoryPage) ~= "table" or type(getPlayerLoot) ~= "function" then return false end
    return Gear.sheet().bodyFor(model.uid) ~= nil
end

function Gear.attach(page, state)
    local loot = Gear.loot
    if state ~= "buttonsAdded" or loot.container == nil or type(page) ~= "table" or page.onCharacter ~= false then return end
    local sheet = Gear.sheet()
    local name = sheet.model ~= nil and sheet.model.header ~= nil and sheet.model.header.name or ProjectALife.Text.ui("Companion")
    pcall(function() page:addContainerButton(loot.container, nil, name, ProjectALife.Text.ui("What they are carrying")) end)
end

function Gear.openFull()
    local sheet = Gear.sheet()
    local model = sheet.model
    if model == nil or not Gear.canOpenFull(model) then return false end
    local body = sheet.bodyFor(model.uid)
    local container = nil
    pcall(function() container = body:getInventory() end)
    if container == nil then return false end
    Gear.loot.uid, Gear.loot.container = model.uid, container
    local shown = pcall(function()
        local inventory = getPlayerInventory(0)
        local page = getPlayerLoot(0)
        inventory:setVisible(true)
        page:setVisible(true)
        page:refreshBackpacks()
        page:selectButtonForContainer(container)
    end)
    print("[ALIFE] companion_item open uid=" .. tostring(model.uid) .. " " .. (shown and "ok" or "failed"))
    return shown
end

function Gear.closed()
    local loot = Gear.loot
    if loot.container == nil then return end
    loot.uid, loot.container = nil, nil
    pcall(function() getPlayerLoot(0):refreshBackpacks() end)
end

function Gear.act(op, row, count)
    return function()
        Gear.sheet().itemOp(op, row, count)
        Gear.mineAt = -1000000000
    end
end

function Gear.togglePicker()
    local sheet = Gear.sheet()
    sheet.picker = not sheet.picker
    Gear.mineAt = -1000000000
    return true
end

function Gear.buttonWidth(Ui, label)
    return Ui.kit().measure(UIFont.Small, label) + Ui.g(2)
end

function Gear.rowButtons(row, canEdit)
    local list = {}
    if not canEdit or row.wn == true then return list end
    local releasable = row.cur ~= true or row.rel == true
    if releasable then list[#list + 1] = { op = "take", label = ProjectALife.Text.ui("Take") } end
    if row.wp == true then
        if row.cur == true and row.rel ~= true then
            list[#list + 1] = { op = "unequip", label = ProjectALife.Text.ui("Unequip") }
        elseif row.cur ~= true then
            list[#list + 1] = { op = "equip", label = ProjectALife.Text.ui("Equip") }
        end
    end
    if releasable then list[#list + 1] = { op = "drop", label = ProjectALife.Text.ui("Drop") } end
    return list
end

function Gear.drawRow(Ui, el, view, row, x, y, w, rowH, a, buttons, give)
    local Kit = Ui.kit()
    local inv = ProjectALife.CompanionInventory
    local u = Kit.fontH(UIFont.Small)
    local over = Ui.hovered(el, { x = x, y = y, w = w, h = rowH })
    Kit.rect(el, x, y, w, rowH - 2, Ui.color("raised"), over and 0.9 or 0.55)
    local size = rowH - Ui.g(1)
    local texture = Gear.icon(row.t)
    if texture ~= nil then
        el:drawTextureScaled(texture, x + 4, y + math.floor((rowH - 2 - size) / 2), size, size, a, 1, 1, 1)
    else
        Kit.frame(el, x + 4, y + math.floor((rowH - 2 - size) / 2), size, size, Ui.color("line"), a)
    end
    local bx = x + w - 4
    local by = y + math.floor((rowH - 2 - (u + 8)) / 2)
    for index = #buttons, 1, -1 do
        local button = buttons[index]
        local bw = Gear.buttonWidth(Ui, button.label)
        bx = bx - bw
        local run = give and Gear.act("give", row, row.c) or Gear.act(button.op, row, row.c)
        Ui.button(el, view, bx, by, bw, u + 8, button.label, a, run, button.op == "unequip" and "on" or nil)
        bx = bx - 4
    end
    local weightText = inv.weightText((tonumber(row.w) or 0) * (tonumber(row.c) or 1))
    local weightW = Kit.measure(UIFont.Small, "000.0")
    Kit.textRight(el, weightText, bx - 4, y + math.floor((rowH - 2 - u) / 2), Ui.color("dim"), a, UIFont.Small)
    bx = bx - weightW - 8
    local tx = x + 4 + size + 8
    local name = row.n
    local tag = nil
    if row.wn == true then tag = ProjectALife.Text.ui("Worn") elseif row.cur == true and row.rel ~= true then tag = ProjectALife.Text.ui("In use") end
    local count = (tonumber(row.c) or 1) > 1 and ("x" .. tostring(row.c)) or nil
    local countW = count ~= nil and Kit.measure(UIFont.Small, count) + 8 or 0
    local tagW = tag ~= nil and Kit.measure(UIFont.Small, tag) + 16 or 0
    local room = bx - tx - countW - tagW
    local text = Kit.fit(UIFont.Small, name, room)
    local ty = y + math.floor((rowH - 2 - u) / 2)
    Kit.text(el, text, tx, ty, Ui.color("text"), a, UIFont.Small)
    local cx = tx + Kit.measure(UIFont.Small, text) + 8
    if count ~= nil then
        Kit.text(el, count, cx, ty, Ui.color("heading"), a, UIFont.Small)
        cx = cx + countW
    end
    if tag ~= nil then Kit.chip(el, cx, ty - 2, u + 4, tag, Ui.color(row.wn == true and "dim" or "teal"), UIFont.Small, a) end
end

function Gear.drawList(Ui, Panels, el, view, groups, x, y, w, a, buttonsFor, give)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local rowH = math.max(Ui.g(4), u + 10)
    local used = 0
    for _, group in ipairs(groups) do
        used = used + Ui.section(el, x, y + used, w, group.label .. "  " .. ProjectALife.CompanionInventory.weightText(group.weight), a)
        for _, row in ipairs(group.rows) do
            Gear.drawRow(Ui, el, view, row, x, y + used, w, rowH, a, buttonsFor(row), give)
            used = used + rowH
        end
        used = used + Ui.g(1)
    end
    return used
end

function Gear.footer(Ui, el, view, model, x, y, w, h, a)
    local Kit = Ui.kit()
    local sheet = Gear.sheet()
    local u = Kit.fontH(UIFont.Small)
    Kit.rect(el, x, y, w, 1, Ui.color("line"), a)
    local by = y + math.floor((h - (u + 10)) / 2) + 1
    local bx = x
    if model.canEdit == true then
        local label = sheet.picker and ProjectALife.Text.ui("Back to their items") or ProjectALife.Text.ui("Give an item")
        local bw = Gear.buttonWidth(Ui, label) + Ui.g(1)
        Ui.button(el, view, bx, by, bw, u + 10, label, a, Gear.togglePicker, sheet.picker and "on" or nil)
        bx = bx + bw + 8
        if Gear.canOpenFull(model) then
            local open = ProjectALife.Text.ui("Open full inventory")
            local ow = Gear.buttonWidth(Ui, open) + Ui.g(1)
            Ui.button(el, view, bx, by, ow, u + 10, open, a, Gear.openFull, nil)
            bx = bx + ow + 8
        end
    else
        Kit.text(el, Kit.fit(UIFont.Small, ProjectALife.Text.ui("View only. Only their owner can move items."), w), x, by + 4, Ui.color("faint"), a, UIFont.Small)
    end
    local note = model.note
    if note ~= nil then
        Kit.textRight(el, Kit.fit(UIFont.Small, note.text, w - (bx - x)), x + w, by + 4, Ui.color(note.tone), a, UIFont.Small)
    end
end

function Gear.summary(Ui, Panels, el, view, model, x, y, w, a)
    local gear = model.gear
    local used = 0
    if gear.weight ~= nil then
        local value = gear.cap ~= nil and gear.cap > 0 and math.min(1, gear.weight / gear.cap) or 0
        local text = ProjectALife.CompanionInventory.weightText(gear.weight)
        if gear.cap ~= nil then text = text .. " / " .. ProjectALife.CompanionInventory.weightText(gear.cap) end
        local tone = value >= 0.9 and "red" or (value >= 0.7 and "amber" or "accent")
        used = used + Panels.meter(Ui, el, view, "carry:" .. tostring(model.uid), x, y, w, ProjectALife.Text.ui("Carrying"), value, text, tone, a)
    end
    return used
end

function Gear.draw(Ui, Panels, el, view, model, x, y, w, h, a)
    local Kit = Ui.kit()
    local sheet = Gear.sheet()
    local u = Kit.fontH(UIFont.Small)
    local footerH = u + Ui.g(3)
    local bodyH = h - footerH - Ui.g(1)
    local inner = w - 8
    local top = y - (view.scroll or 0)
    local used = 0
    Ui.clip(el, view, x, y, w, bodyH)
    if sheet.picker == true and model.canEdit == true then
        local rows = Gear.playerRows(Kit.now())
        used = used + Ui.section(el, x, top, inner, ProjectALife.Text.ui("Give from your items"), a)
        if #rows == 0 then
            Kit.text(el, ProjectALife.Text.ui("You have nothing to give"), x, top + used + 4, Ui.color("faint"), a, UIFont.Small)
            used = used + u + 8
        else
            used = used + Gear.drawList(Ui, Panels, el, view, ProjectALife.CompanionInventory.groups(rows), x, top + used, inner, a,
                function() return { { op = "give", label = ProjectALife.Text.ui("Give") } } end, true)
        end
    else
        used = used + Gear.summary(Ui, Panels, el, view, model, x, top, inner, a)
        used = used + Ui.g(1)
        local gear = model.gear
        if #gear.sections == 0 then
            Kit.text(el, ProjectALife.Text.ui("They are carrying nothing"), x, top + used + 4, Ui.color("faint"), a, UIFont.Small)
            used = used + u + 8
        else
            used = used + Gear.drawList(Ui, Panels, el, view, gear.sections, x, top + used, inner, a,
                function(row) return Gear.rowButtons(row, model.canEdit) end, false)
        end
        if gear.more > 0 then
            Kit.text(el, ProjectALife.Text.ui("{count} more items are not shown", { count = gear.more }), x, top + used, Ui.color("faint"), a, UIFont.Small)
            used = used + u + 6
        end
    end
    Panels.settle(view, used, bodyH)
    Panels.scrollbar(Ui, el, view, x + w - 3, y, bodyH, a)
    Ui.unclip(el, view)
    Gear.footer(Ui, el, view, model, x, y + bodyH + Ui.g(1), w, footerH, a)
end

if type(Events) == "table" and type(Events.OnRefreshInventoryWindowContainers) == "table" then
    Events.OnRefreshInventoryWindowContainers.Add(Gear.attach)
end

return Gear
