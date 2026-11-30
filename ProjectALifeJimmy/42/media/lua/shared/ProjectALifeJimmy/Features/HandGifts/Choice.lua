-- Hand gifts (shared): "Here, take this." in A-Life's conversation window (Supplies tab),
-- naming what's in your hands, and "Let's trade." (opens the Trade window). The server side (server/.../HandGifts/HandGifts.lua) hands it over.
-- On A-Life 1.4 "Let's trade." shows only where a trade can happen (C.showTrade: not hostile, someone with a faction, not
-- one of its visitor persons, whose talk is its own), with a tip, and reads "Show me what you've got." to a trader of
-- ours; the grid opens inside the talk window (client/.../HandGifts/TalkTrade.lua).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

-- text is set from Translate/EN (IGUI_ALJ_Gifts_Choice) when the choice is added; words are what
-- A-Life's classifier matches in typed chat, so they stay as they are.
local C = { choice = { id = "OFFER_ITEM", text = "Here, take this.", words = "take this", topic = "Supplies" },
    trade = { id = "ASK_TRADE", text = "Let's trade.", words = "lets trade", topic = "Supplies" } }
J.HandGiftsChoice = C

-- A trader, as far as this machine's copy of the record says: "ours" (a visiting party of ours: memory.jimmyTrader, or
-- its relayed copy), "alife" (A-Life 1.4's own trader visitor: memory.visit.event "trader"), else nil. Not while they
-- pack up or run.
C.gone = { leaving = true, fled = true, closed = true }
-- A trader of ours' visit info on this machine (memory.jimmyTrader, or its relayed copy): { visit, role, phase, alife }.
function C.traderInfo(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    if type(memory.jimmyTrader) == "table" then return memory.jimmyTrader end
    local relay = J.relayCopy(memory) or {}
    return type(relay.jimmyTrader) == "table" and relay.jimmyTrader or nil
end

-- A-Life 1.4.4 has an ASK_TRADE row of its own ("Have you got anything to trade?", shown to everyone, answered "Nothing
-- to trade right now"). J.addTalkChoice keeps a row that's already there, so ours (translated, with its show rule and tip)
-- never went in: ours takes its place, where it stands in the list. Our answer comes first either way (J.talkAnswer); where
-- we don't answer, A-Life's own line still does.
function C.takeTradeRow()
    local intents = ProjectALife and ProjectALife.TalkIntents
    if type(intents) ~= "table" or type(intents.choices) ~= "table" then return false end
    for i, c in ipairs(intents.choices) do
        if c.id == C.trade.id and c ~= C.trade then
            intents.choices[i] = C.trade
            return true
        end
    end
    return false
end

function C.traderKind(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    local ours = C.traderInfo(record)
    if ours ~= nil then
        if not J.TraderGoods.isTrader(ours.kind) or C.gone[tostring(ours.phase)] then return nil end
        return "ours"
    end
    local visit = memory.visit
    if type(visit) == "table" and visit.event == "trader" and visit.leaving ~= true then return "alife" end
    return nil
end

-- Whether "Let's trade." is offered in this view (A-Life's choice.show): not to someone
-- hostile, nor without a faction, nor to one of 1.4's visitor persons (its VisitorTalk answers them, not ours; our own
-- traders at a door have "Let's trade." among the door's choices). No record on this machine yet: offered (the server
-- decides).
-- The visit info of a trader of ours on this machine, in any phase (nil for anyone else, and for a refugees' visit).
function C.visitingTrader(record)
    local info = C.traderInfo(record)
    return info ~= nil and J.TraderGoods.isTrader(info.kind) and info or nil
end

function C.showTrade(view)
    if type(view) ~= "table" then return true end
    if view.stance == "hostile" then return false end
    local record = view.record
    if type(record) ~= "table" then return true end
    if record.lifecycle ~= nil and record.lifecycle ~= "active" then return false end
    if record.factionId == nil then return false end
    local info = C.traderInfo(record)
    if info ~= nil and not J.TraderGoods.isTrader(info.kind) then return false end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.person) == "table" then return false end
    return true
end

-- The record of whoever A-Life's talk window is open on, on this machine (nil on the server).
function C.talkRecord()
    local menu = ProjectALife and ProjectALife.TalkMenu
    local panel = type(menu) == "table" and menu.instance or nil
    if type(panel) ~= "table" or panel.uid == nil or type(menu.recordFor) ~= "function" then return nil end
    local ok, record = pcall(menu.recordFor, panel.uid)
    return ok and type(record) == "table" and record or nil
end

-- The display name of what the local player holds, or nil.
function C.heldName()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    for _, method in ipairs({ "getPrimaryHandItem", "getSecondaryHandItem" }) do
        local _, item = J.call(player, method)
        local _, fullType = J.call(item, "getFullType")
        if item ~= nil and fullType ~= nil and fullType ~= "Base.BareHands" then
            local _, name = J.call(item, "getDisplayName")
            return tostring(name or fullType)
        end
    end
    return nil
end

J.addInstaller("hand_gifts", function()
    if not J.enabled("hand_gifts") then return end
    C.choice.text = J.t("IGUI_ALJ_Gifts_Choice")
    C.trade.text = J.t("IGUI_ALJ_Trade_AskChoice")
    C.trade.tip = J.t("IGUI_ALJ_Trade_AskTip")
    C.trade.show = C.showTrade
    if not J.addTalkChoice("hand_gifts", C.choice) then return end
    C.takeTradeRow()
    J.addTalkChoice("hand_gifts", C.trade)   -- A-Life reads "want to trade?" as ASK_TRADE; we open the Trade window
    J.wrap("hand_gifts", "ProjectALife.TalkIntents", "choiceLabel", function(original)
        return function(choice, turn, ...)
            if type(choice) == "table" and choice.id == C.choice.id then
                local name = C.heldName()
                return name and J.t("IGUI_ALJ_Gifts_ChoiceNamed", name) or J.t("IGUI_ALJ_Gifts_ChoiceEmpty")
            end
            if type(choice) == "table" and choice.id == C.trade.id and C.traderKind(C.talkRecord()) == "ours" then
                return J.t("IGUI_ALJ_Trade_AskTrader")
            end
            return original(choice, turn, ...)
        end
    end)
    -- A-Life 1.5's talk window (client only) swaps a row for a copy with its own words and a tag once your reputation
    -- reaches a level (TalkStyle.lines: "People say I deal straight, so let's trade fair" for ASK_TRADE): ours keeps its
    -- own label (translated, "Show me what you've got." to a trader of ours), so it isn't swapped.
    if J.resolve("ProjectALife.TalkStyle.variant") ~= nil then
        J.wrap("hand_gifts", "ProjectALife.TalkStyle", "variant", C.variantWrap)
    end
    -- A-Life 1.5's own swap (FB_TRADE "Swap something with me", a talk-row hook: one item for one at its rates) is left out
    -- wherever our Let's trade. is offered: trading goes through our Trade window. Its rows are decided by the hook's
    -- evaluate, on the server for what the window offers (TalkRowHookServer: Hook.open) and again when one is said (its
    -- handler: typed words, an old list), so the server never offers or runs it there; the client drops it from the rows the
    -- server sent (UI2TalkHook.rowsFor) as well. Its gate was copied into the row when it registered, so the row isn't
    -- touched; evaluate is asked instead.
    if J.resolve("ProjectALife.TalkRowHook.evaluate") ~= nil then
        J.wrap("hand_gifts", "ProjectALife.TalkRowHook", "evaluate", C.evaluateWrap)
    end
    if J.resolve("ProjectALife.UI2TalkHook.rowsFor") ~= nil then
        J.wrap("hand_gifts", "ProjectALife.UI2TalkHook", "rowsFor", C.rowsForWrap)
    end
end)

-- A-Life 1.5's swap rows that our Let's trade. replaces.
C.swapIds = { FB_TRADE = true }

-- Is our Let's trade. offered to whoever view is about ({ stance, record }: a talk window's view, or A-Life's talk-row
-- context)? Trade on and its row ours (the installer set its show rule), and that rule says yes.
function C.tradeOffered(view)
    if type(view) ~= "table" or not J.enabled("hand_gifts") or C.trade.show ~= C.showTrade then return false end
    return C.showTrade({ stance = view.stance, record = view.record }) == true
end

-- Hook.evaluate(def, ctx): a swap row where ours is offered is closed, the way a row whose gate says no is ("gate": its
-- handler then says nothing and A-Life's talk answers as for any line).
function C.evaluateWrap(original)
    return function(def, ctx, ...)
        if type(def) == "table" and C.swapIds[def.id] == true and C.tradeOffered(ctx) then return false, "gate" end
        return original(def, ctx, ...)
    end
end

-- UI2TalkHook.rowsFor(win, tab) -> rows, slots, focus: the swap rows out where ours is offered to the window's NPC.
function C.rowsForWrap(original)
    return function(win, tab, ...)
        local rows, slots, focus = original(win, tab, ...)
        if type(rows) ~= "table" or #rows == 0 or type(win) ~= "table" or type(win.view) ~= "function" then return rows, slots, focus end
        local swap = false
        for _, row in ipairs(rows) do if type(row) == "table" and C.swapIds[row.id] == true then swap = true end end
        if not swap then return rows, slots, focus end
        local ok, view = pcall(win.view, win)
        if not ok or not C.tradeOffered(view) then return rows, slots, focus end
        local kept = {}
        for _, row in ipairs(rows) do if not (type(row) == "table" and C.swapIds[row.id] == true) then kept[#kept + 1] = row end end
        return kept, slots, focus
    end
end

function C.variantWrap(original)
    return function(base, line, win, ...)
        if type(base) == "table" and base.id == C.trade.id and J.enabled("hand_gifts") then return base end
        return original(base, line, win, ...)
    end
end

return C
