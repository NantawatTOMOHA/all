-- Equip escorts (shared): lend your own people and the people following you what they need for a trip, from the Trade
-- window's Equip mode (client/.../HandGifts/GiftWindow.lua); the server side is server/.../HandGifts/Equip.lua.
-- Here, for every machine:
--   who     EK.eligible: your own people (residents, members of your own faction) and anyone following or waiting for
--           you on an order (Friendlies' follow / wait, a resident's escort, A-Life 1.4's own "follow me"). Read from
--           this machine's copy of the record (the relay copy where another machine runs them), so the menu entry and
--           the conversation's choice show where the server will agree.
--   escort  EK.escorting: on a follow or wait order of yours right now; the kit comes back when that ends.
--   talk    "Gear up for this." in A-Life's conversation: the Home tab for a resident, Supplies for a follower, and the
--           Orders tab for your own people (residents and your faction's). The
--           server answers by opening the window (Equip.lua).
--   recall  taking back a weapon from someone another machine runs (multiplayer: the client running them). The server
--           writes memory.jimmyEquipRecall = { { id, n, t } } (relayed); that machine takes the weapon off their body
--           (stamped ALJEquipId = id, else ALJGiftN = n, else one of type t a player handed over) and writes back
--           memory.jimmyEquipRecalled = { { id, f = found, s = its state (A-Life's captureItem) } } (a client key) so
--           the server closes it and hands it over as it was here, or not at all when it wasn't (E.settleRecalls).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local EK = J.EquipKit or {}
J.EquipKit = EK
EK.recalledKeep = 8
EK.metrics = EK.metrics or { recalled = 0, missing = 0 }
-- words: what A-Life's classifier matches in typed chat (kept as they are); text is set from Translate/EN on install.
EK.homeChoice = { id = "JIMMY_EQUIP_HOME", key = "IGUI_ALJ_Equip_Choice", words = "gear up", topic = "JimmyHome", group = "JimmyHome" }
EK.choice = { id = "JIMMY_EQUIP", key = "IGUI_ALJ_Equip_Choice", words = "take this gear", topic = "Supplies" }
-- (A-Life 1.4's Orders tab, for your own people: Residents/TalkOrders.lua fills that tab for them)
EK.ordersChoice = { id = "JIMMY_EQUIP_ORDERS", key = "IGUI_ALJ_Equip_Choice", words = "gear up for the road", topic = "Orders", group = "Orders" }
EK.ids = { JIMMY_EQUIP_HOME = true, JIMMY_EQUIP = true, JIMMY_EQUIP_ORDERS = true }

local function memoryOf(record) return type(record) == "table" and type(record.memory) == "table" and record.memory or nil end

-- A resident of a base (memory.jimmyResident, or its relayed copy).
function EK.resident(record)
    return type(J.jimmyField(memoryOf(record), "jimmyResident")) == "table"
end

-- Following or waiting for this player (or someone on their side) on an order right now: ours (memory.jimmyOrder, not a
-- captive's hold), or A-Life 1.4's own follow.
function EK.escorting(record, player, nowMs)
    local memory = memoryOf(record)
    if memory == nil or player == nil then return false end
    local key = J.playerKey(player)
    if key == nil then return false end
    local o = J.jimmyField(memory, "jimmyOrder")
    if type(o) == "table" and (o.kind == "follow" or o.kind == "hold") and o.source ~= "surrender"
            and J.worldHours() < (tonumber(o.untilHours) or 0) and J.sameSide(o.player, key) then
        return true
    end
    local held = J.alifeOrderOf(memory, nowMs)
    return held ~= nil and held.kind == "follow" and J.sameSide(held.playerKey, key)
end

-- May this player equip them? true and how ("resident", "own", "follower"), or false and why ("unknown", "not_yours").
function EK.eligible(record, player, nowMs)
    if type(record) ~= "table" or record.lifecycle == "dead" or player == nil then return false, "unknown" end
    local own = J.isOwnPerson(record, player)
    if own and EK.resident(record) then return true, "resident" end
    if EK.escorting(record, player, nowMs) then return true, "follower" end
    if own then return true, "own" end
    return false, "not_yours"
end

-- ---------------------------------------------------------------- the conversation
local function viewPlayer(view)
    local player = type(view) == "table" and view.player or nil
    if player == nil and type(getSpecificPlayer) == "function" then player = getSpecificPlayer(0) end
    return player
end

-- The choice is offered (A-Life 1.4's choice.show): the Home tab one for a resident of yours, the Supplies one for
-- anyone else you may equip. No record on this machine yet: offered (the server decides).
function EK.showHome(view)
    if type(view) ~= "table" or type(view.record) ~= "table" then return true end
    local ok, how = EK.eligible(view.record, viewPlayer(view))
    return ok and how == "resident"
end

function EK.showSupplies(view)
    if type(view) ~= "table" or type(view.record) ~= "table" then return true end
    local ok, how = EK.eligible(view.record, viewPlayer(view))
    return ok and how ~= "resident"
end

-- The Orders one: your own people (a resident of yours, or your faction's), not just anyone following you.
function EK.showOrders(view)
    if type(view) ~= "table" or type(view.record) ~= "table" then return false end
    local ok, how = EK.eligible(view.record, viewPlayer(view))
    return ok and (how == "resident" or how == "own")
end

-- ---------------------------------------------------------------- weapons taken back (the machine running them)
local function dataOf(item)
    local _, data = J.call(item, "getModData")
    return type(data) == "table" and data or {}
end

local function itemsOf(shell)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local out = {}
    for i = 0, (tonumber(size) or 0) - 1 do out[#out + 1] = items:get(i) end
    return out, inventory
end

-- The lent weapon on this body: stamped with the lend's id, else with its gift's number, else one of its type a player
-- handed over, else (plain: it did reach them) any unstamped one of its type, the one in their hands first. A-Life's saved
-- state keeps no stamps, so after a trip off screen only the type is left. nil when none.
function EK.findWeapon(shell, r, plain)
    if shell == nil or type(r) ~= "table" then return nil end
    local items, byType, anyOfType = itemsOf(shell), nil, nil
    local _, held = J.call(shell, "getPrimaryHandItem")
    for _, item in ipairs(items) do
        local d = dataOf(item)
        if r.id ~= nil and tonumber(d.ALJEquipId) == tonumber(r.id) then return item end
        if r.n ~= nil and tonumber(d.ALJGiftN) == tonumber(r.n) then return item end
        local _, t = J.call(item, "getFullType")
        if t ~= nil and t == r.t then
            if byType == nil and d.ALJGiftHand == true then byType = item end
            if d.ALJGiftN == nil and d.ALJEquipId == nil and (anyOfType == nil or item == held) then anyOfType = item end
        end
    end
    return byType or (plain and anyOfType or nil)
end

-- Off this body: out of both hands and the inventory, A-Life's weapon look refreshed.
function EK.takeOff(shell, item)
    local _, inventory = J.call(shell, "getInventory")
    local _, primary = J.call(shell, "getPrimaryHandItem")
    if primary == item then J.call(shell, "setPrimaryHandItem", nil) end
    local _, secondary = J.call(shell, "getSecondaryHandItem")
    if secondary == item then J.call(shell, "setSecondaryHandItem", nil) end
    local _, container = J.call(item, "getContainer")
    J.removeItem(container or inventory, item)
    local animations = ProjectALife and ProjectALife.Animations
    if animations and type(animations.refreshWeapon) == "function" then pcall(animations.refreshWeapon, shell, false) end
    return true
end

-- Is gift n still on their waiting list here (not in their hands yet)? Then it isn't on the body to take: wait.
local function stillWaiting(memory, n)
    n = tonumber(n)
    if n == nil or type(memory.jimmyGiftPending) ~= "table" then return false end
    local applied = tonumber(memory.jimmyGiftApplied) or 0
    for _, g in ipairs(memory.jimmyGiftPending) do
        if type(g) == "table" and tonumber(g.n) == n and n > applied then return true end
    end
    return false
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- An answer's recall id (an answer is { id, f, s }; a bare id from before answers said more).
function EK.recalledId(a)
    return tonumber(type(a) == "table" and a.id or a)
end

local function capture(item)
    local state = ProjectALife and ProjectALife.ShellState
    if state == nil or type(state.captureItem) ~= "function" then return nil end
    local ok, saved = pcall(state.captureItem, item)
    return ok and type(saved) == "table" and saved or nil
end

-- One NPC's recalls on this body: each one not answered yet comes off (when it's there) and is answered. Returns the
-- answers given now: { { id, f = found, s = its state as it came off } }.
function EK.applyRecalls(shell, memory)
    local recalls = type(memory) == "table" and memory.jimmyEquipRecall or nil
    if type(recalls) ~= "table" or shell == nil then return {} end
    local done = {}
    for _, a in ipairs(type(memory.jimmyEquipRecalled) == "table" and memory.jimmyEquipRecalled or {}) do
        local id = EK.recalledId(a)
        if id ~= nil then done[id] = true end
    end
    local out = {}
    for _, r in ipairs(recalls) do
        local id = type(r) == "table" and tonumber(r.id) or nil
        if id ~= nil and not done[id] and not stillWaiting(memory, r.n) then
            local item = EK.findWeapon(shell, r, r.p ~= true)   -- (p: it never reached them, so one of its type is theirs)
            local answer = { id = id, f = item ~= nil }
            if item ~= nil then
                answer.s = capture(item)
                EK.takeOff(shell, item)
                EK.metrics.recalled = EK.metrics.recalled + 1
            else
                EK.metrics.missing = EK.metrics.missing + 1   -- (not on them: answered all the same, nothing to take or give)
            end
            out[#out + 1] = answer
        end
    end
    return out
end

-- Every game minute where NPCs run (single player: nothing is ever recalled, the server takes it off itself; multiplayer:
-- each client for its own): recalls applied and answered (jimmyEquipRecalled, the last EK.recalledKeep). Returns how
-- many NPCs answered.
function EK.recallTick()
    local registry = ProjectALife and ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" or type(registry.updateTransient) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local record = registry.read(uid)
        local memory = memoryOf(record)
        local shell = memory and type(memory.jimmyEquipRecall) == "table" and record.lifecycle == "active" and shellOf(uid) or nil
        local answered = shell and EK.applyRecalls(shell, memory) or {}
        if #answered > 0 then
            registry.updateTransient(uid, record.revision, function(r)
                r.memory = type(r.memory) == "table" and r.memory or {}
                local list = {}
                for _, a in ipairs(type(r.memory.jimmyEquipRecalled) == "table" and r.memory.jimmyEquipRecalled or {}) do list[#list + 1] = a end
                for _, a in ipairs(answered) do list[#list + 1] = a end
                while #list > EK.recalledKeep do table.remove(list, 1) end
                r.memory.jimmyEquipRecalled = list
            end)
            n = n + 1
            J.log(string.format("equip: %s: %d lent weapon(s) taken back off them here", tostring(uid), #answered))
        end
    end
    return n
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if type(isServer) == "function" and isServer() then return end
        local ok, err = pcall(EK.recallTick)   -- (not behind the switch: the weapon is the player's again already)
        if not ok then J.log("equip: taking back lent weapons failed: " .. tostring(err)) end
    end)
end

J.feature{
    id = "equip", option = "Equip_Enabled", default = true,
    diag = function(delta, side)
        local E = J.Equip
        if side ~= "world" or E == nil then return nil end
        return { equip_lent = delta("equip_lent", E.metrics.lent), equip_back = delta("equip_back", E.metrics.back) }
    end,
    install = function()
        if not J.enabled("equip") then return end
        if J.EquipWear ~= nil then J.EquipWear.install() end   -- (lent bags worn: EquipWear.lua)
        EK.homeChoice.text, EK.homeChoice.tip, EK.homeChoice.show = J.t("IGUI_ALJ_Equip_Choice"), J.t("IGUI_ALJ_Equip_ChoiceTip"), EK.showHome
        EK.choice.text, EK.choice.tip, EK.choice.show = J.t("IGUI_ALJ_Equip_Choice"), J.t("IGUI_ALJ_Equip_ChoiceTip"), EK.showSupplies
        EK.ordersChoice.text, EK.ordersChoice.tip, EK.ordersChoice.show = J.t("IGUI_ALJ_Equip_Choice"), J.t("IGUI_ALJ_Equip_ChoiceTip"), EK.showOrders
        if not J.addTalkChoice("equip", EK.homeChoice) then return end
        J.addTalkChoice("equip", EK.choice)
        J.addTalkChoice("equip", EK.ordersChoice)
    end,
}

return EK
