require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local Card = { row = "ui_wardrobecards", maxWidth = 360, minWidth = 220, cursorGap = 18, edge = 8, shown = nil }
ProjectALife.WardrobeCard = Card

function Card.active()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(Card.row) == true
end

function Card.px(value)
    local creator = ProjectALife.CreatorScreen
    if creator ~= nil and type(creator.px) == "function" then return creator.px(value) end
    return value
end

function Card.lower(value)
    return string.lower(tostring(value or ""))
end

function Card.oneWord(why, fallback)
    local word = string.match(tostring(why or ""), "^%s*([%a][%a%-]*)")
    if word == nil or #word > 12 then return fallback end
    return string.upper(string.sub(word, 1, 1)) .. string.lower(string.sub(word, 2))
end

function Card.sentence(first)
    local Text = ProjectALife.Text
    if first.same then return Text.ui("Both sit on the same body spot, one hides the other") end
    if first.reason ~= nil and first.reason ~= "" then return tostring(first.reason) end
    return Text.ui("They would clip through each other")
end

function Card.slotWord(found)
    return string.upper(tostring(found.slot or found.name or ""))
end

function Card.model(entry, rating, ctx, found, Advisor, Master)
    local Text = ProjectALife.Text
    local rec = rating ~= nil and rating.rec or nil
    local model = { title = tostring(entry.label or entry.id), id = tostring(entry.id), chips = {}, seasons = {} }
    if rec == nil then
        model.note = Text.ui("Not in the clothing guide, no season or role rating")
    else
        model.chips[1] = Text.ui("Warmth") .. ": " .. Card.lower(Advisor.warmthWord(rec))
        model.chips[2] = Text.ui("Wind") .. ": " .. Card.lower(rec.wind and rec.wind or Text.ui("none"))
        model.chips[3] = Text.ui("Water") .. ": " .. Card.lower(rec.water and rec.water or Text.ui("none"))
        for index = 1, 4 do
            local score = tonumber(rec.seasons[index]) or 0
            local fallback = string.upper(string.sub(Advisor.SCORE_WORD[score + 1] or "", 1, 1)) .. string.sub(Advisor.SCORE_WORD[score + 1] or "", 2)
            local first = string.match(fallback, "^(%a+)") or fallback
            model.seasons[index] = { name = Advisor.SEASON_NAME[index], score = score,
                word = Card.oneWord(Master.whyOf(rec, index), first), current = ctx ~= nil and ctx.season == index }
        end
        if rec.roleText ~= nil and rec.roleText ~= "" then model.role = Text.ui("Role fit") .. ": " .. Card.lower(rec.roleText) end
    end
    local first = found ~= nil and found[1] or nil
    if first ~= nil then
        model.collide = { head = Text.ui("Collides with {name}", { name = tostring(first.name) }),
            slot = Text.ui("{slot} slot", { slot = Card.lower(first.slot) }), sentence = Card.sentence(first) }
    end
    return model
end

function Card.layout(model, metrics, screenW)
    local Kit = ProjectALife.UI2Kit
    local fh = metrics.fh
    local pad = metrics.pad
    local width = math.max(metrics.minWidth, math.min(metrics.maxWidth, screenW - Card.edge * 2))
    local inner = width - pad * 2
    local items = {}
    local y = pad
    local function add(item) items[#items + 1] = item end
    local function lines(text, role, startY, maxLines)
        local wrapped = Kit.wrap(UIFont.Small, text, inner)
        local count = math.min(#wrapped, maxLines or #wrapped)
        for index = 1, count do
            local line = wrapped[index]
            if index == count and #wrapped > count then line = Kit.fit(UIFont.Small, table.concat(wrapped, " ", index), inner) end
            if Kit.measure(UIFont.Small, line) > inner then line = Kit.fit(UIFont.Small, line, inner) end
            add({ kind = "text", x = pad, y = startY + (index - 1) * (fh + 1), text = line, role = role })
        end
        return count * (fh + 1)
    end
    local used = lines(model.title, "text", y, 2)
    y = y + used
    used = lines(model.id, "textMuted", y, 1)
    y = y + used + pad
    local function chipRow(list, role, startY)
        local x, rowY, rowH = pad, startY, fh + 4
        for _, text in ipairs(list) do
            local label = Kit.fit(UIFont.Small, text, inner - 12)
            local w = Kit.measure(UIFont.Small, label) + 12
            if x > pad and x + w > pad + inner then x, rowY = pad, rowY + rowH + 3 end
            add({ kind = "chip", x = x, y = rowY, w = w, h = rowH, text = label, role = role })
            x = x + w + 4
        end
        return rowY + rowH - startY
    end
    if model.note ~= nil then
        y = y + lines(model.note, "textDim", y, 3) + pad
    else
        y = y + chipRow(model.chips, "accent", y) + pad
        local nameW = 0
        for _, row in ipairs(model.seasons) do nameW = math.max(nameW, Kit.measure(UIFont.Small, row.name)) end
        local pip = math.max(6, math.floor(fh * 0.5))
        for _, row in ipairs(model.seasons) do
            add({ kind = "pip", x = pad, y = y + math.floor((fh - pip) / 2), w = pip, h = pip, score = row.score, current = row.current })
            add({ kind = "text", x = pad + pip + 6, y = y, text = row.name, role = row.current and "text" or "textDim" })
            add({ kind = "text", x = pad + pip + 12 + nameW, y = y, text = Kit.fit(UIFont.Small, row.word, math.max(10, inner - pip - 12 - nameW)), role = row.current and "text" or "textDim" })
            y = y + fh + 2
        end
        y = y + pad - 2
        if model.role ~= nil then y = y + chipRow({ model.role }, "textDim", y) + pad end
    end
    if model.collide ~= nil then
        local top = y
        local bodyY = top + pad
        local used1 = lines(model.collide.head, "dangerText", bodyY, 2)
        local used2 = lines(model.collide.slot, "dangerText", bodyY + used1, 1)
        local used3 = lines(model.collide.sentence, "text", bodyY + used1 + used2, 3)
        local height = pad * 2 + used1 + used2 + used3
        table.insert(items, 1, { kind = "block", x = 0, y = top, w = width, h = height })
        y = top + height
    end
    return { w = width, h = y, items = items, collide = model.collide ~= nil }
end

function Card.place(width, height, mouseX, mouseY, screenW, screenH)
    local x = mouseX + Card.cursorGap
    if x + width > screenW - Card.edge then x = mouseX - Card.cursorGap - width end
    x = math.max(Card.edge, math.min(x, screenW - Card.edge - width))
    local top = mouseY + Card.cursorGap + 2
    if top + height > screenH - Card.edge then top = mouseY - Card.cursorGap - height end
    top = math.max(Card.edge, math.min(top, screenH - Card.edge - height))
    return x, top
end

function Card.metrics()
    local Kit = ProjectALife.UI2Kit
    return { fh = Kit.fontH(UIFont.Small), pad = Card.px(8), maxWidth = Card.px(Card.maxWidth), minWidth = Card.px(Card.minWidth) }
end

function Card.paint(el, plan)
    local Kit = ProjectALife.UI2Kit
    local K = ProjectALife.UI2Theme.skin("ui")
    local pips = { K.textDisabled, K.important, K.accent, K.success }
    Kit.rect(el, 0, 0, plan.w, plan.h, K.panel, 0.97)
    Kit.frame(el, 0, 0, plan.w, plan.h, plan.collide and K.danger or K.border, 1)
    for _, item in ipairs(plan.items) do
        local kind = item.kind
        if kind == "block" then
            Kit.rect(el, item.x + 1, item.y, item.w - 2, item.h - 1, K.dangerSoft, 1)
            Kit.rect(el, item.x + 1, item.y, 3, item.h - 1, K.danger, 1)
        elseif kind == "text" then
            Kit.text(el, item.text, item.x, item.y, K[item.role], 1, UIFont.Small)
        elseif kind == "chip" then
            Kit.chip(el, item.x, item.y, item.h, item.text, K[item.role], UIFont.Small, 1)
        elseif kind == "pip" then
            Kit.rect(el, item.x, item.y, item.w, item.h, pips[item.score + 1] or K.textDisabled, 1)
            if item.current then Kit.frame(el, item.x - 2, item.y - 2, item.w + 4, item.h + 4, K.text, 0.9) end
        end
    end
end

function Card.paintCollision(card, slotWord, stripH)
    local Kit = ProjectALife.UI2Kit
    local K = ProjectALife.UI2Theme.skin("ui")
    local px = Card.px
    local fh = Kit.fontH(UIFont.Small)
    local w, h = card.width, card.height
    local iconH = math.max(1, h - px(50) - (stripH or 0))
    Kit.rect(card, 0, 0, w, h, K.danger, 0.14)
    Kit.rect(card, px(12), px(8), math.max(1, w - px(24)), iconH, K.ink, 0.3)
    Kit.frame(card, 0, 0, w, h, K.danger, 1)
    Kit.frame(card, 1, 1, w - 2, h - 2, K.danger, 0.8)
    local label = ProjectALife.Text.ui("COLLIDES") .. ": " .. tostring(slotWord)
    local room = w - px(8) - px(8)
    local badgeX, badgeY = px(4), px(4)
    if Kit.measure(UIFont.Small, label) + px(8) <= w - px(8) then
        Kit.rect(card, badgeX, badgeY, w - px(8), fh + 4, K.danger, 0.92)
        Kit.text(card, label, badgeX + math.floor((w - px(8) - Kit.measure(UIFont.Small, label)) / 2), badgeY + 2, K.onDanger, 1, UIFont.Small)
    else
        Kit.rect(card, badgeX, badgeY, w - px(8), fh * 2 + 6, K.danger, 0.92)
        local first = ProjectALife.Text.ui("COLLIDES") .. ":"
        Kit.text(card, first, badgeX + math.floor((w - px(8) - Kit.measure(UIFont.Small, first)) / 2), badgeY + 2, K.onDanger, 1, UIFont.Small)
        local second = Kit.fit(UIFont.Small, tostring(slotWord), room)
        Kit.text(card, second, badgeX + math.floor((w - px(8) - Kit.measure(UIFont.Small, second)) / 2), badgeY + fh + 4, K.onDanger, 1, UIFont.Small)
    end
end

function Card.hovered(list)
    for index = 1, #list do
        local entry = list[index]
        if entry.card:getIsVisible() and entry.card:isMouseOver() then return entry end
    end
    return nil
end

function Card.attach(view, picker)
    local tip = ISPanel:new(0, 0, 1, 1)
    tip:initialise()
    tip.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    tip.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    local pass = function() return false end
    tip.onMouseDown, tip.onMouseUp, tip.onRightMouseDown, tip.onRightMouseUp, tip.onMouseMove, tip.onMouseWheel = pass, pass, pass, pass, pass, pass
    tip.prerender = function(self)
        if view.tipPlan ~= nil then Card.paint(self, view.tipPlan) end
    end
    tip.update = function() Card.update(view) end
    picker:addChild(tip)
    view.tip, view.hoverList = tip, {}
end

function Card.update(view)
    local tip = view.tip
    if tip == nil then return end
    local entry = Card.hovered(view.hoverList)
    if entry == nil then
        if view.tipPlan ~= nil then
            view.tipPlan, view.tipKey = nil, nil
            tip:setWidth(1)
            tip:setHeight(1)
            tip:setX(-4)
            tip:setY(-4)
        end
        return
    end
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    if view.tipKey ~= entry.item.id or view.tipScreen ~= sw then
        view.tipPlan = Card.layout(view:cardModel(entry.item), Card.metrics(), sw)
        view.tipKey, view.tipScreen = entry.item.id, sw
        tip:setWidth(view.tipPlan.w)
        tip:setHeight(view.tipPlan.h)
    end
    local x, y = Card.place(view.tipPlan.w, view.tipPlan.h, getMouseX(), getMouseY(), sw, sh)
    tip:setX(x - view.picker:getAbsoluteX())
    tip:setY(y - view.picker:getAbsoluteY())
    tip:bringToTop()
end

return Card
