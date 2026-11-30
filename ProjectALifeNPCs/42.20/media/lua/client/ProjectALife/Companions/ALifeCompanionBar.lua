require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"

ProjectALife = ProjectALife or {}

local B = { quick = { "follow", "wait", "hold", "come", "dismiss" }, items = {}, cache = nil }
ProjectALife.CompanionBar = B

function B.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_companion") == true
end

function B.active(uid)
    local sheet, data = ProjectALife.CompanionSheet, ProjectALife.CompanionSheetData
    if sheet == nil or data == nil then return {} end
    local row = sheet.rowOf(uid)
    return data.activeIds(row)
end

function B.build(uid, confirming)
    local data, client = ProjectALife.CompanionSheetData, ProjectALife.CompanionClient
    local active = B.active(uid)
    local out = B.items
    for index = #out, 1, -1 do out[index] = nil end
    for _, id in ipairs(B.quick) do
        out[#out + 1] = { kind = "btn", id = id, label = data.orderName(id), icon = client ~= nil and client.iconFor(id) or nil,
            on = active[id] == true, danger = id == "dismiss", armed = id == "dismiss" and confirming == true }
    end
    return out
end

function B.loadout(extra)
    local Text = ProjectALife.Text
    local list = {}
    if type(extra) ~= "table" then return list end
    if type(extra.weapon) == "string" and extra.weapon ~= "" then
        local text = extra.weapon
        local loaded, spare = tonumber(extra.ammoLoaded), tonumber(extra.ammoReserve)
        if loaded ~= nil then text = text .. "  " .. tostring(math.floor(loaded)) .. (spare ~= nil and (" / " .. tostring(math.floor(spare))) or "") end
        list[#list + 1] = { label = Text.ui("Weapon"), text = text }
    end
    if type(extra.bag) == "string" and extra.bag ~= "" then list[#list + 1] = { label = Text.ui("Bag"), text = extra.bag } end
    local items = tonumber(extra.items)
    if items ~= nil then list[#list + 1] = { label = Text.ui("Items carried"), text = tostring(math.floor(items)) } end
    return list
end

function B.draw(Ui, el, view, model, x, y, w, a, room)
    local Kit, Ch, T = ProjectALife.UI2Kit, ProjectALife.UI2Chrome, ProjectALife.UI2Theme
    local K = T.skin("misc")
    local u = Kit.fontH(UIFont.Small)
    if room ~= nil and room < Ui.g(48) then return 0 end
    local gap = Ui.g(1) - 2
    local list = B.build(model.uid, model.confirming)
    local h = u + 10
    local used = 0
    local count = #list
    local armed = false
    local bw = math.floor((w - gap * (count - 1)) / math.max(1, count))
    for index, item in ipairs(list) do
        local bx = x + (index - 1) * (bw + gap)
        local r = { x = bx, y = y, w = bw, h = h, item = item }
        view.hit.btns[#view.hit.btns + 1] = r
        local over = Ui.hovered(el, r)
        local kind = "ghost"
        if item.armed then kind = "warm" elseif item.danger then kind = "danger" elseif item.on then kind = "primary" end
        Ch.button(el, bx, y, bw, h, "", kind, over, a, UIFont.Small)
        local label = item.armed and ProjectALife.Text.ui("Confirm") or item.label
        if item.armed then armed = true end
        local tx = bx + Ui.g(1)
        local room = bw - Ui.g(2)
        if item.icon ~= nil then
            el:drawTextureScaled(item.icon, tx - 2, y + math.floor((h - u - 4) / 2), u + 4, u + 4, a, 1, 1, 1)
            tx, room = tx + u + 6, room - u - 6
        end
        local text = Kit.fit(UIFont.Small, label, room)
        local c = K.optCyan
        if kind == "primary" then c = K.optOnSelect elseif kind == "warm" then c = K.optOnImportant elseif kind == "danger" then c = K.optOnRisky end
        Ch.boldText(el, text, tx + math.max(0, math.floor((room - Ch.boldWidth(UIFont.Small, text)) / 2)), y + math.floor((h - u) / 2), c, a, UIFont.Small)
    end
    used = h + 4
    if armed then
        Kit.text(el, ProjectALife.Text.ui("Click again to confirm"), x, y + used, K.amber, a, UIFont.Small)
        used = used + u + 4
    end
    local sheet = ProjectALife.CompanionSheet
    local extra = sheet ~= nil and sheet.extras ~= nil and sheet.extras[model.uid] or nil
    local gear = B.loadout(extra)
    if #gear > 0 and (room == nil or room >= Ui.g(75)) then
        local cx = x
        for _, row in ipairs(gear) do
            local label = row.label .. ": " .. row.text
            local cw = Kit.measure(UIFont.Small, label) + Ui.g(2)
            if cx + cw > x + w then break end
            Kit.rect(el, cx, y + used, cw, u + 6, K.black, 0.45 * a)
            Kit.frame(el, cx, y + used, cw, u + 6, K.line, 0.7 * a)
            Kit.text(el, label, cx + Ui.g(1), y + used + 3, K.dim, a, UIFont.Small)
            cx = cx + cw + 6
        end
        used = used + u + 6 + Ui.g(1)
    end
    return used
end

function B.dot(Ui, el, r, entry, a)
    local Kit = ProjectALife.UI2Kit
    local tone = entry.stateTone or "dim"
    local size = math.max(5, math.floor(Ui.g(1)))
    Kit.rect(el, r.x + r.w - size - Ui.g(1), r.y + Ui.g(1), size, size, Ui.color(tone), a)
end

return B
