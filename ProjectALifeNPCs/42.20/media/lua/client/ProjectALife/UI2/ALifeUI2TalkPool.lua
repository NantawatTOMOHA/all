require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/UI2/ALifeUI2Talk"
require "ProjectALife/UI2/ALifeUI2TalkAsk"
require "ProjectALife/UI2/ALifeUI2TalkStyle"
require "ProjectALife/UI2/ALifeUI2TalkBar"
require "ProjectALife/Talk/ALifeTalkGeneral"

ProjectALife = ProjectALife or {}

local Pool = { metrics = { shaped = 0, hints = 0, replaced = 0, capped = 0, drawn = 0 } }
ProjectALife.UI2TalkPool = Pool

local FT = ProjectALife.FactionTalk
local Data = ProjectALife.FactionTalkData
local Talk2 = ProjectALife.UI2Talk
local W = Talk2 ~= nil and Talk2.Window or nil
if W == nil then return Pool end

function Pool.on(win)
    if not FT.enabled("factions2_questions") then return false end
    if win.askEmbed ~= nil or win.giftPicker ~= nil or win.visitor ~= nil or win.doorPeer == true then return false end
    if win.party == true or win.partyTask == true then return false end
    return true
end

function Pool.badge(player)
    if player == nil or type(player.getInventory) ~= "function" then return false end
    local inventory = player:getInventory()
    if inventory == nil or type(inventory.getFirstTypeRecurse) ~= "function" then return false end
    return inventory:getFirstTypeRecurse(Data.kos.badge.item) ~= nil
end

function Pool.context(win, info, view)
    local style, rows = ProjectALife.TalkStyle, ProjectALife.TalkOrderRows
    local player = view.player or win.player
    return { profession = info.profession, group = info.group, stance = view.stance,
        repLevel = style ~= nil and style.repLevel(win) or 0, job = rows ~= nil and rows.jobOf(player) or nil, badge = Pool.badge(player) }
end

function Pool.askedSet(win)
    local set = {}
    for id in pairs(win.ftAsked or {}) do set[id] = true end
    local state = win.ftState
    for _, id in ipairs(type(state) == "table" and type(state.asked) == "table" and state.asked or {}) do set[id] = true end
    return set
end

function Pool.lockedRow(id, row)
    return { id = "LOCK_" .. id, text = ProjectALife.Text.ui("???"), topic = row.tab, info = true, locked = true, styleTag = FT.hintTag(row.need) }
end

function Pool.gather(win, previous, topics)
    local all = {}
    for _, topic in ipairs(topics) do
        for _, row in ipairs(previous(win, topic)) do
            if all[row.id] == nil then all[row.id] = row end
        end
    end
    return all
end

function Pool.split(all, ctx)
    local open, locked = {}, {}
    for id, row in pairs(all) do
        local meta = FT.rowOf(id)
        if meta ~= nil and not FT.needMet(meta.need, ctx) then locked[id] = meta else open[id] = row end
    end
    return open, locked
end

function Pool.talk(win, previous)
    local view = win:view()
    local info = FT.info(view.record)
    local ctx = Pool.context(win, info, view)
    local pool = FT.poolFor(info, win.uid)
    local open, locked = Pool.split(Pool.gather(win, previous, { "Personal", "World", "Supplies" }), ctx)
    local general = ProjectALife.TalkGeneral
    if general ~= nil and general.willing(view) then
        for id in pairs(general.set) do open[id], locked[id] = nil, nil end
        open.ASK_NAME, locked.ASK_NAME = nil, nil
    end
    local asked = Pool.askedSet(win)
    local ids = FT.pickVisible(pool, open, asked, Data.limits.visible)
    if #ids == 0 and (win.ftAsked ~= nil or win.ftState ~= nil) then
        win.ftAsked = nil
        if type(win.ftState) == "table" then win.ftState.asked = nil end
        Pool.metrics.replaced = Pool.metrics.replaced + 1
        asked = Pool.askedSet(win)
        ids = FT.pickVisible(pool, open, asked, Data.limits.visible)
    end
    local list = {}
    for _, id in ipairs(ids) do list[#list + 1] = open[id] end
    if #list < Data.limits.visible then
        local hintId, meta = FT.firstHint(pool, locked, asked)
        if hintId ~= nil and Data.limits.hintMax > 0 then
            list[#list + 1] = Pool.lockedRow(hintId, meta)
            Pool.metrics.hints = Pool.metrics.hints + 1
        end
    end
    Pool.metrics.shaped = Pool.metrics.shaped + 1
    return list
end

function Pool.general(win, previous)
    local general = ProjectALife.TalkGeneral
    local view = win:view()
    if general == nil or not general.willing(view) then return {} end
    local byId = Pool.gather(win, previous, { "World", "Personal" })
    local asked = Pool.askedSet(win)
    local list = {}
    if byId.ASK_NAME ~= nil and asked.ASK_NAME ~= true and win.known ~= true then list[1] = byId.ASK_NAME end
    for _, id in ipairs(general.ids) do
        if byId[id] ~= nil and asked[id] ~= true and #list < Data.limits.visible then list[#list + 1] = byId[id] end
    end
    if #list == 0 then
        for _, id in ipairs(general.ids) do
            if byId[id] ~= nil and #list < Data.limits.visible then list[#list + 1] = byId[id] end
        end
    end
    Pool.metrics.general = (Pool.metrics.general or 0) + 1
    return list
end

function Pool.pick(rowsById, ids, limit)
    local list = {}
    for _, id in ipairs(ids) do
        if rowsById[id] ~= nil and #list < limit then list[#list + 1] = rowsById[id] end
    end
    return list
end

function Pool.orderIds(state, stance)
    local active = type(state) == "table" and state.order or nil
    if stance == "careful" or stance == "hostile" then return Data.holdUpIds end
    if active ~= nil then
        local rest = { "F2_ORD_STAND", "F2_ORD_AWAY", "F2_ORD_SHARE" }
        local order = { follow = "F2_ORD_FOLLOW", hold = "F2_ORD_HOLD", guard = "F2_ORD_GUARD" }
        for _, id in ipairs({ "F2_ORD_FOLLOW", "F2_ORD_HOLD", "F2_ORD_GUARD" }) do
            if id ~= order[active] then rest[#rest + 1] = id end
        end
        return rest
    end
    if stance == "friendly" then return { "F2_ORD_FOLLOW", "F2_ORD_HOLD", "F2_ORD_GUARD", "F2_ORD_SHARE", "F2_ORD_AWAY" } end
    return { "F2_ORD_SHARE", "F2_ORD_FOLLOW", "F2_ORD_HOLD", "F2_ORD_AWAY", "F2_ORD_GUARD" }
end

function Pool.orders(win, previous)
    local prior = previous(win, "Orders")
    if win.surrendered == true or not FT.enabled("factions2_orders") then return prior end
    local view = win:view()
    local info = FT.info(view.record)
    local ctx = Pool.context(win, info, view)
    local byId = {}
    for _, row in ipairs(prior) do byId[row.id] = row end
    local open, locked = Pool.split(byId, ctx)
    local wanted = Pool.orderIds(win.ftState, view.stance)
    local ids, hint = Pool.holdUps(open), nil
    local seen = {}
    for _, id in ipairs(ids) do seen[id] = true end
    local cap = Data.limits.visible + #ids
    for _, id in ipairs(wanted) do
        if seen[id] == true then
        elseif open[id] ~= nil then
            if #ids < cap then ids[#ids + 1] = id end
        elseif locked[id] ~= nil and hint == nil then
            hint = id
        end
    end
    local list = Pool.pick(open, ids, cap)
    if hint ~= nil and #list < cap then list[#list + 1] = Pool.lockedRow(hint, locked[hint]) end
    return list
end

function Pool.fullOrders()
    return FT.enabled("talk_orders_full")
end

function Pool.holdUps(open)
    local ids = {}
    if not Pool.fullOrders() then return ids end
    for _, id in ipairs(Data.holdUpFull) do
        if open[id] ~= nil then ids[#ids + 1] = id end
    end
    return ids
end

function Pool.cap(win, list)
    local Intents = ProjectALife.TalkIntents
    if not FT.enabled("factions2_questions") or not Intents.encounterPending(win.pending) then return list end
    local order = Data.encounterAnswers[win.pending]
    if order == nil or #list <= Data.limits.visible then return list end
    local byId = {}
    for _, row in ipairs(list) do byId[row.id] = row end
    local ids = {}
    for _, id in ipairs(order) do
        if byId[id] ~= nil then ids[#ids + 1] = id end
    end
    if #ids == 0 then return list end
    local view = win:view()
    local ctx = Pool.context(win, FT.info(view.record), view)
    local out = {}
    for _, id in ipairs(FT.mergeAnswers(ids, FT.extrasFor(win.pending, ctx), Data.limits.visible)) do
        if byId[id] ~= nil then out[#out + 1] = byId[id] end
    end
    Pool.metrics.capped = Pool.metrics.capped + 1
    return out
end

local previousAvailable = W.available
function W:available(topic)
    if not Pool.on(self) then return previousAvailable(self, topic) end
    if self.pending ~= nil then return Pool.cap(self, previousAvailable(self, topic)) end
    if topic == "World" then return Pool.general(self, previousAvailable) end
    if topic == "Supplies" then return {} end
    if topic == "Orders" then return Pool.orders(self, previousAvailable) end
    if topic ~= "Personal" then return previousAvailable(self, topic) end
    return Pool.talk(self, previousAvailable)
end

local previousChoose = W.choose
function W:choose(button)
    local choice = button ~= nil and button.choice or nil
    if choice ~= nil and self.waitingAt == nil and Pool.on(self) and self.pending == nil and choice.info ~= true
            and choice.answer ~= true and choice.answerTo == nil and choice.localOnly ~= true then
        local meta = FT.rowOf(choice.id)
        if meta == nil or meta.tab ~= "Orders" then
            self.ftAsked = self.ftAsked or {}
            self.ftAsked[choice.id] = true
        end
    end
    return previousChoose(self, button)
end

local previousExtras = W.takeExtras
function W:takeExtras(args)
    if type(args.ftState) == "table" then self.ftState = args.ftState end
    return previousExtras(self, args)
end

function Pool.lines(win)
    local button = win.buttons ~= nil and win.buttons[win.cursor or 1] or nil
    local choice = button ~= nil and button.choice or nil
    if choice == nil or FT.enabled("talknohint_impact") then return {} end
    local id = tostring(choice.id)
    local locked = string.sub(id, 1, 5) == "LOCK_"
    local meta = FT.metaOf(locked and string.sub(id, 6) or id)
    local checks = ProjectALife.TalkChecks
    local need = Pool.fullOrders() and checks ~= nil and type(checks.lockLine) == "function" and checks.lockLine(choice) or nil
    if need ~= nil then
        local out = { need }
        if meta ~= nil and meta.impact ~= nil then out[2] = Talk2.text(meta.impact) end
        return out
    end
    if meta == nil then return {} end
    local out = {}
    if locked then
        local why = meta.hint or meta.risk
        if why ~= nil then out[1] = Talk2.text(why) end
        return out
    end
    if meta.impact ~= nil then out[#out + 1] = Talk2.text(meta.impact) end
    if meta.risk ~= nil then out[#out + 1] = Talk2.text(meta.risk) end
    return out
end

function Pool.drawImpact(win)
    if not FT.enabled("factions2_impact") or win.failed ~= nil or win.listGeo == nil then return end
    local button = win.buttons ~= nil and win.buttons[win.cursor or 1] or nil
    local id = button ~= nil and button.choice ~= nil and button.choice.id or nil
    local cache = win.ftLines
    if cache == nil or cache.id ~= id or cache.width ~= win.width then
        local fitted = {}
        local font = Talk2.fonts().small
        for index, text in ipairs(Pool.lines(win)) do fitted[index] = Talk2.kit().fit(font, text, win.width - win.listGeo.leadX) end
        cache = { id = id, width = win.width, lines = fitted }
        win.ftLines = cache
    end
    local lines = cache.lines
    if #lines == 0 then return end
    local Kit, T = Talk2.kit(), Talk2.theme()
    local K = T.skin("talk")
    local m = Talk2.metrics(win)
    local font = Talk2.fonts().small
    local alpha = ProjectALife.TalkUi.opacity()
    local height = Kit.fontH(font) + 3
    local top = -(height * #lines) - 8
    if win.askEmbed ~= nil then
        local _, barH, gap = ProjectALife.UI2TalkBar.size(m.sw, m.k)
        top = top - gap - barH - height
    end
    for index, text in ipairs(lines) do
        Kit.text(win, text, win.listGeo.leadX, top + (index - 1) * height, K.optImportant, alpha, font)
    end
    Pool.metrics.drawn = Pool.metrics.drawn + 1
end

local previousDraw = Talk2.draw
function Talk2.draw(win)
    previousDraw(win)
    if win.failed == nil then Pool.drawImpact(win) end
end

return Pool
