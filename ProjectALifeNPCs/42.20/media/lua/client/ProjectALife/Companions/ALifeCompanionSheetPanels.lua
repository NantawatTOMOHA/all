require "ProjectALife/Core/ALifeText"
require "ProjectALife/Companions/ALifeCompanionSheetData"
require "ProjectALife/Companions/ALifeCompanionSheetGear"

ProjectALife = ProjectALife or {}

local Panels = {}
ProjectALife.CompanionSheetPanels = Panels

function Panels.rowHeight(Ui)
    return Ui.kit().fontH(UIFont.Small) + 6
end

function Panels.meter(Ui, el, view, key, x, y, w, label, value, text, tone, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local labelW = math.floor(w * 0.30)
    local wordW = math.floor(w * 0.28)
    Kit.text(el, Kit.fit(UIFont.Small, label, labelW - 4), x, y, Ui.color("dim"), a, UIFont.Small)
    Kit.bar(el, view.ui, key, x + labelW, y + 3, w - labelW - wordW - 6, u - 5, value, Ui.color(tone))
    Kit.text(el, Kit.fit(UIFont.Small, text, wordW), x + w - wordW, y, Ui.color(tone), a, UIFont.Small)
    return Panels.rowHeight(Ui)
end

function Panels.pips(Ui, el, x, y, w, label, level, maxLevel, a)
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local labelW = math.floor(w * 0.36)
    local numW = Kit.measure(UIFont.Small, "10/10") + 4
    Kit.text(el, Kit.fit(UIFont.Small, label, labelW - 4), x, y, Ui.color("dim"), a, UIFont.Small)
    local gap = 2
    local size = math.max(4, math.floor((w - labelW - numW - gap * (maxLevel - 1)) / maxLevel))
    local high = math.max(4, u - 6)
    local top = y + math.floor((u - high) / 2) + 2
    for index = 1, maxLevel do
        local sx = x + labelW + (index - 1) * (size + gap)
        Kit.rect(el, sx, top, size, high, Ui.color(index <= level and "teal" or "line"), (index <= level and 1 or 0.55) * a)
        if index <= level then Kit.rect(el, sx, top, size, 1, Ui.color("text"), 0.3 * a) end
    end
    Kit.textRight(el, level .. "/" .. maxLevel, x + w, y, Ui.color("text"), a, UIFont.Small)
    return Panels.rowHeight(Ui)
end

function Panels.pair(Ui, el, x, y, w, label, value, tone, a)
    local Kit = Ui.kit()
    local labelW = math.floor(w * 0.36)
    Kit.text(el, Kit.fit(UIFont.Small, label, labelW - 4), x, y, Ui.color("dim"), a, UIFont.Small)
    Kit.text(el, Kit.fit(UIFont.Small, value, w - labelW), x + labelW, y, Ui.color(tone), a, UIFont.Small)
    return Panels.rowHeight(Ui)
end

function Panels.condition(Ui, el, view, model, x, y, w, a)
    local list = model.panels.condition
    if #list == 0 then return 0 end
    local used = Ui.section(el, x, y, w, ProjectALife.Text.ui("Condition"), a)
    for _, item in ipairs(list) do
        used = used + Panels.meter(Ui, el, view, "b:" .. tostring(item.id) .. "|" .. tostring(model.uid), x, y + used, w, item.label, item.value, item.text, item.tone, a)
    end
    return used
end

function Panels.skills(Ui, el, model, x, y, w, a)
    local list = model.panels.skills
    if #list == 0 then return 0 end
    local used = Ui.section(el, x, y, w, ProjectALife.Text.ui("Skills"), a)
    for _, item in ipairs(list) do
        used = used + Panels.pips(Ui, el, x, y + used, w, item.label, item.level, item.max, a)
    end
    return used
end

function Panels.weapon(Ui, el, model, x, y, w, a)
    local card = model.panels.weapon
    if card == nil then return 0 end
    local Kit = Ui.kit()
    local u = Kit.fontH(UIFont.Small)
    local used = Ui.section(el, x, y, w, ProjectALife.Text.ui("Weapon"), a)
    local h = math.max(Ui.g(6), 2 * u + Ui.g(2))
    local top = y + used
    Kit.rect(el, x, top, w, h, Ui.color("raised"), a)
    Kit.frame(el, x, top, w, h, Ui.color("line"), a)
    local icon = ProjectALife.CompanionClient.iconFor(card.loaded ~= nil and "guns_free" or "melee_only")
    local tx = x + Ui.g(1)
    if icon ~= nil then
        local size = h - Ui.g(2)
        el:drawTextureScaled(icon, x + Ui.g(1), top + Ui.g(1), size, size, a, 1, 1, 1)
        tx = x + Ui.g(2) + size
    end
    Kit.text(el, Kit.fit(UIFont.Small, card.name, x + w - tx - Ui.g(1)), tx, top + Ui.g(1) - 1, Ui.color("text"), a, UIFont.Small)
    if card.loaded ~= nil then
        local line = ProjectALife.Text.ui("{count} loaded", { count = card.loaded })
        if card.spare ~= nil then line = line .. ", " .. ProjectALife.Text.ui("{count} spare", { count = card.spare }) end
        Kit.text(el, Kit.fit(UIFont.Small, line, x + w - tx - Ui.g(1)), tx, top + Ui.g(1) - 1 + u, Ui.color("dim"), a, UIFont.Small)
    end
    return used + h
end

function Panels.bond(Ui, el, view, model, x, y, w, a)
    local bond = model.panels.bond
    if bond == nil then return 0 end
    local used = Ui.section(el, x, y, w, ProjectALife.Text.ui("You and them"), a)
    if bond.trust ~= nil then
        used = used + Panels.meter(Ui, el, view, "opinion:" .. tostring(model.uid), x, y + used, w, ProjectALife.Text.ui("Opinion"), bond.trust, bond.level or "", bond.tone, a)
    end
    if bond.days ~= nil then used = used + Panels.pair(Ui, el, x, y + used, w, ProjectALife.Text.ui("With you"), bond.days, "text", a) end
    if bond.favours ~= nil then
        used = used + Panels.pair(Ui, el, x, y + used, w, ProjectALife.Text.ui("Favours"), tostring(bond.favours), "heading", a)
        used = used + Panels.pair(Ui, el, x, y + used, w, ProjectALife.Text.ui("Complaints"), tostring(bond.complaints), bond.complaints > 0 and "amber" or "text", a)
    end
    if bond.mood ~= nil then used = used + Panels.pair(Ui, el, x, y + used, w, ProjectALife.Text.ui("Mood"), bond.mood, bond.moodTone, a) end
    return used
end

function Panels.settle(view, contentH, viewH)
    view.contentH, view.viewH = contentH, viewH
    local limit = math.max(0, contentH - viewH)
    view.scroll = math.max(0, math.min(limit, view.scroll or 0))
    return limit
end

function Panels.scrollbar(Ui, el, view, x, y, h, a)
    local limit = math.max(0, (view.contentH or 0) - (view.viewH or 0))
    if limit <= 0 then return end
    local Kit = Ui.kit()
    Kit.rect(el, x, y, 3, h, Ui.color("line"), 0.6 * a)
    local thumb = math.max(16, math.floor(h * h / view.contentH))
    Kit.rect(el, x, y + math.floor((h - thumb) * view.scroll / limit), 3, thumb, Ui.color("hair"), a)
end

function Panels.drawStats(Ui, el, view, model, x, y, w, h, a)
    local gap = Ui.g(3)
    local inner = w - 8
    local top = y - (view.scroll or 0)
    local total
    if inner >= Ui.g(60) then
        local colW = math.floor((inner - gap) / 2)
        local left = Panels.condition(Ui, el, view, model, x, top, colW, a)
        left = left + (left > 0 and Ui.g(2) or 0)
        left = left + Panels.bond(Ui, el, view, model, x, top + left, colW, a)
        local rx = x + colW + gap
        local right = Panels.skills(Ui, el, model, rx, top, colW, a)
        right = right + (right > 0 and Ui.g(2) or 0)
        right = right + Panels.weapon(Ui, el, model, rx, top + right, colW, a)
        total = math.max(left, right)
    else
        local used = Panels.condition(Ui, el, view, model, x, top, inner, a)
        used = used + (used > 0 and Ui.g(2) or 0)
        used = used + Panels.skills(Ui, el, model, x, top + used, inner, a)
        used = used + Ui.g(2)
        used = used + Panels.weapon(Ui, el, model, x, top + used, inner, a)
        used = used + Ui.g(2)
        total = used + Panels.bond(Ui, el, view, model, x, top + used, inner, a)
    end
    Panels.settle(view, total, h)
    Panels.scrollbar(Ui, el, view, x + w - 3, y, h, a)
end

function Panels.drawGear(Ui, el, view, model, x, y, w, h, a)
    ProjectALife.CompanionSheetGear.draw(Ui, Panels, el, view, model, x, y, w, h, a)
end

function Panels.closed()
    ProjectALife.CompanionSheetGear.closed()
end

return Panels
