-- Trade (server): swap things with someone who isn't hostile, from the Trade window (client/.../HandGifts/GiftWindow.lua).
-- What they have is what they really carry: A-Life's NPCs hold real items (Scavenging.carried: inventory and bag).
-- They don't part with their weapons, the clothes they wear, their ID card or their bag (the quote lists those too, as
-- `blocked` with the reason, for the window to show greyed; T.execute only ever takes from T.theirItems). What they ask for
-- your things depends on how they feel about you (a markup, from allied to careful; hostile won't trade) and
-- on what they need: food when hungry or thirsty, medicine when hurt, ammo when low, a smoke or a drink when
-- stressed. Give more than they ask and the rest counts as a gift (standing, under the daily cap).
-- Keeping A-Life straight when things leave an NPC (see docs/tuning.md "Trade"):
--   the death drops are rebuilt (or the corpse would still drop what they traded away), their checkpoint
--   (memory.shellState) is saved at once (or a respawn brings the old one back), and things A-Life re-issues
--   at every spawn (pocket loot, the medical kit) are remembered in memory.jimmyTaken so they don't come back
--   to be traded again. What you give them: food and drink they eat or drink (Needs), a weapon goes in their
--   hands (HandGifts.equip), the rest they carry (marked as scavenged, so it's saved and dropped at death).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Features/HandGifts/HandGifts"
require "ProjectALifeJimmy/Features/HandGifts/TraderTrade"
require "ProjectALifeJimmy/Services/Armory"
local J = ProjectALifeJimmy
local W, H, A = J.GiftWorth, J.HandGifts, J.ArmoryService

local T = { maxItems = 30, metrics = { trades = 0, refused = 0 } }
J.Trade = T

local function isa(object, class)
    if object == nil or type(instanceof) ~= "function" then return false end
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

T.shellOf = H.shellOf

local function dataOf(item)
    local _, data = J.call(item, "getModData")
    return type(data) == "table" and data or {}
end

-- A real thing (not the bare hands the game counts as a weapon).
function T.realItem(item)
    local _, fullType = J.call(item, "getFullType")
    return item ~= nil and fullType ~= nil and fullType ~= "Base.BareHands"
end

-- Why they won't part with this (a reason key, IGUI_ALJ_Trade_Blocked_<why>), or nil when they would. What you gave
-- or traded them comes first, so a gift shows as yours whatever it is.
function T.blockedWhy(shell, item)
    local d = dataOf(item)
    if d.jimmyTradedIn then return "given" end   -- (selling it back made a standing farm of any need)
    local _, weapon = J.call(item, "IsWeapon")
    if weapon == true or isa(item, "HandWeapon") then return "weapon" end
    if isa(item, "InventoryContainer") then return "bag" end
    if d.ProjectALifeIdentityCard then return "idcard" end
    if d.ProjectALifeAuthoredClothing or d.ProjectALifeClothingSlot then return "worn" end
    -- A-Life 1.4's trader stock: reserved for its own door trade (ProfileHydrator marks each slot's item), not ours to move
    if d.ProjectALifeTraderSlot ~= nil or d.ProjectALifeTraderUID ~= nil then return "trader" end
    local _, worn = J.call(shell, "isEquippedClothing", item)
    if worn == true then return "worn" end
    for _, method in ipairs({ "getPrimaryHandItem", "getSecondaryHandItem" }) do
        local _, held = J.call(shell, method)
        if held == item then return "held" end
    end
    return nil
end

-- Would they part with this?
function T.offerable(shell, item)
    return T.realItem(item) and T.blockedWhy(shell, item) == nil
end

-- Re-issued by A-Life at every spawn (not saved in their checkpoint): pocket loot, the medical kit.
function T.regenerates(item)
    return dataOf(item).ProjectALifeScavenged ~= true
end

-- Everything they carry: what they'd trade ({ item, ... }), and what they won't ({ { item, why }, ... }), the re-issued
-- kind they've already traded away among the second ("reissued").
function T.scan(record, shell)
    local scavenging = ProjectALife and ProjectALife.Scavenging
    local items = {}
    if scavenging and type(scavenging.carried) == "function" then
        local ok, list = pcall(scavenging.carried, shell)
        if ok and type(list) == "table" then items = list end
    else
        local _, inventory = J.call(shell, "getInventory")
        local _, list = J.call(inventory, "getItems")
        local _, size = J.call(list, "size")
        for i = 0, (tonumber(size) or 0) - 1 do items[#items + 1] = list:get(i) end
    end
    local memory = type(record.memory) == "table" and record.memory or {}
    local hidden = {}
    for k, v in pairs(type(memory.jimmyTaken) == "table" and memory.jimmyTaken or {}) do hidden[k] = tonumber(v) or 0 end
    local out, blocked = {}, {}
    for _, item in ipairs(items) do
        if T.realItem(item) then
            local why = T.blockedWhy(shell, item)
            local _, fullType = J.call(item, "getFullType")
            if why == nil and T.regenerates(item) and (hidden[fullType] or 0) > 0 then
                hidden[fullType] = hidden[fullType] - 1
                why = "reissued"
            end
            if why == nil then out[#out + 1] = item else blocked[#blocked + 1] = { item = item, why = why } end
        end
    end
    return out, blocked
end

-- What they have to trade: { item, ... }, less what they've already traded away of the re-issued kind.
function T.theirItems(record, shell)
    return (T.scan(record, shell))
end

-- What they won't trade, for the window to show greyed: { fullType, name, kind, why, n }, one row per type, name and
-- reason, at most T.maxBlocked rows.
T.maxBlocked = 40
function T.blockedRows(blocked)
    local rows, byKey = {}, {}
    for _, b in ipairs(type(blocked) == "table" and blocked or {}) do
        local _, fullType = J.call(b.item, "getFullType")
        local _, name = J.call(b.item, "getDisplayName")
        name = tostring(name or fullType)
        local key = tostring(fullType) .. "|" .. name .. "|" .. tostring(b.why)
        local row = byKey[key]
        if row ~= nil then row.n = row.n + 1
        elseif #rows < T.maxBlocked then
            row = { fullType = fullType, name = name, kind = W.kind(b.item), why = b.why, n = 1 }
            byKey[key] = row
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- What they need, as multipliers on what your things are worth to them.
function T.wants(record, shell)
    local memory = type(record.memory) == "table" and record.memory or {}
    local needs = type(memory.jimmyNeeds) == "table" and memory.jimmyNeeds or {}
    local body = type(memory.jimmyBody) == "table" and type(memory.jimmyBody.injuries) == "table" and memory.jimmyBody.injuries or {}
    local hungry = math.max(tonumber(needs.hunger) or 0, tonumber(needs.thirst) or 0)
    local wants = { food = 1 + math.min(1, hungry / 100) }
    if #body > 0 then wants.medical = 1.5 end
    if (tonumber(needs.stress) or 0) >= 50 then wants.vice = 1.4 end
    local rounds = tonumber(dataOf(shell).ProjectALifePrimaryAmmoUnits)   -- A-Life's reserve for the gun
    if rounds ~= nil and rounds < 12 then wants.ammo = 1.5 end
    return wants
end

-- The quote's trade half: their things (id, name, type, kind, value), what they need, their markup.
function T.addToQuote(q, player, record)
    local shell = T.shellOf(record.uid)
    q.markup = H.opinionMarkup(W.markup[q.label or "neutral"], record, player)
    if q.markup == nil then q.tradeRefused = "hostile_standing" end   -- (gifts still help)
    q.wants = shell and T.wants(record, shell) or {}
    q.theirs = {}
    if shell == nil then q.theirsUnloaded = true return q end
    local items, blocked = T.scan(record, shell)
    q.blocked = T.blockedRows(blocked)   -- (shown greyed: what you gave them arrived; never taken, findTheirs)
    for _, item in ipairs(items) do
        local kind, _, value = W.worth(item)
        local _, id = J.call(item, "getID")
        local _, fullType = J.call(item, "getFullType")
        local _, name = J.call(item, "getDisplayName")
        if id ~= nil and #q.theirs < 120 then
            q.theirs[#q.theirs + 1] = { id = id, fullType = fullType, name = tostring(name or fullType), kind = kind, value = value }
        end
    end
    return q
end

-- Their death drops rebuilt, and their checkpoint saved at once (HandGifts: gifts that go in their bag do the same).
T.rebuildDeathItems, T.checkpoint = H.rebuildDeathItems, H.checkpoint

local function findTheirs(record, shell, ids)
    local byId, out, seen = {}, {}, {}
    for _, item in ipairs(T.theirItems(record, shell)) do
        local _, id = J.call(item, "getID")
        if id ~= nil then byId[id] = item end
    end
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        id = tonumber(id)
        if id ~= nil and byId[id] and not seen[id] and #out < T.maxItems then
            seen[id] = true
            out[#out + 1] = byId[id]
        end
    end
    return out
end

-- Swap. Returns a result: { ok, why, gave, got, points, need, offer }.
function T.execute(player, record, giveIds, takeIds)
    local ok, why = H.check(player, record)
    if not ok then return { ok = false, why = why } end
    local label = J.StandingService and J.StandingService.labelFor(J.playerKey(player), record.factionId) or "neutral"
    local markup = H.opinionMarkup(W.markup[label], record, player)
    if markup == nil then T.metrics.refused = T.metrics.refused + 1 return { ok = false, why = "hostile" } end
    local shell = T.shellOf(record.uid)
    if shell == nil then return { ok = false, why = "unloaded" } end
    local giving, keptWeapons = H.oneWeapon(H.itemsById(player, giveIds))
    local taking = findTheirs(record, shell, takeIds)
    if #taking == 0 then return { ok = false, why = "nothing" } end
    local wants = T.wants(record, shell)
    local offer, ask = 0, 0
    for _, item in ipairs(giving) do offer = offer + W.tradeValue(item, wants) end
    for _, item in ipairs(taking) do local _, _, value = W.worth(item) ask = ask + value end
    local fair, surplus, need = W.deal(offer, ask, markup)
    if not fair then
        T.metrics.refused = T.metrics.refused + 1
        return { ok = false, why = "not_enough", need = need, offer = offer }
    end
    local key = J.playerKey(player)
    local _, inventory = J.call(player, "getInventory")
    local server = type(isServer) == "function" and isServer()
    -- yours to them: a weapon in their hands as you had it, ammo that fits it or a gun they carry into its spare rounds
    -- (A-Life never reloads from the bag), the rest in their bag
    local weapon
    for _, item in ipairs(giving) do
        local kind = W.kind(item)
        if (kind == "gun" or kind == "melee") and (weapon == nil or (kind == "gun" and weapon.kind ~= "gun")) then
            local _, fullType = J.call(item, "getFullType")
            weapon = { item = item, fullType = fullType, kind = kind }
        end
    end
    local fits, withGun = H.fitting(record, shell, weapon, giving)
    local loose = {}
    for _, item in ipairs(giving) do
        local kind = W.kind(item)
        if weapon ~= nil and item == weapon.item then weapon.saved = A.capture(item) end
        H.takeFrom(player, item)
        if (weapon ~= nil and item == weapon.item) or fits[item] ~= nil then
        elseif kind ~= "food" then loose[#loose + 1] = item end
    end
    if weapon ~= nil then pcall(H.equip, record, weapon.fullType, weapon.kind, { saved = weapon.saved, rounds = withGun }) end
    local left = H.creditFits(record, shell, fits)
    for _, item in ipairs(left) do loose[#loose + 1] = item end
    local back, kept = {}, {}
    for _, item in ipairs(loose) do
        if not H.toBag(shell, item) and H.giveBack(player, item) then back[item] = true end
    end
    for _, item in ipairs(giving) do
        if not back[item] then
            kept[#kept + 1] = item
            local _, fullType = J.call(item, "getFullType")
            J.emit("npcGiven", { uid = record.uid, kind = W.kind(item), fullType = fullType, key = key, caffeine = W.caffeine(item) })
        end
    end
    if #kept < #giving then
        -- Something had nowhere to go and came back to you: the deal is worked out again on what they kept. Not enough
        -- now: they keep their things, and what they did take counts as a gift.
        offer = 0
        for _, item in ipairs(kept) do offer = offer + W.tradeValue(item, wants) end
        fair, surplus, need = W.deal(offer, ask, markup)
        giving = kept
        if not fair then
            T.metrics.refused = T.metrics.refused + 1
            local worth = 0
            for _, item in ipairs(kept) do local _, _, standing = W.worth(item) worth = worth + standing end
            local points = worth > 0 and J.GiftsService.allow(key, record.factionId, worth) or 0
            if points > 0 then
                local memory = type(record.memory) == "table" and record.memory or {}
                local siteId = H.outpostOf(record)
                local p = type(record.worldPosition) == "table" and record.worldPosition or {}
                J.emit("standingDeed", { key = key, factionId = record.factionId, points = points, kind = "gift", x = p.x, y = p.y,
                    witnesses = H.crewOf(record), groupId = memory.groupId or (siteId and ("outpost:" .. siteId)) or nil, groupPoints = points * 2,
                    act = "gift", uid = record.uid })
            end
            pcall(T.rebuildDeathItems, shell)
            pcall(T.checkpoint, record, shell)
            return { ok = false, why = "not_enough", need = need, offer = offer, points = points, gave = #kept, keptWeapons = keptWeapons }
        end
    end
    -- theirs to you
    local taken, names = {}, {}
    for _, item in ipairs(taking) do
        local _, fullType = J.call(item, "getFullType")
        local _, name = J.call(item, "getDisplayName")
        if T.regenerates(item) then taken[fullType] = (taken[fullType] or 0) + 1 end
        local _, container = J.call(item, "getContainer")
        J.removeItem(container, item)
        J.call(inventory, "AddItem", item)
        if server and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
        names[#names + 1] = tostring(name or fullType)
    end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if not J.isEmpty(taken) and actors then
        local fresh = actors.read(record.uid)
        if fresh then
            actors.update(fresh.uid, fresh.revision, function(r)
                r.memory = type(r.memory) == "table" and r.memory or {}
                r.memory.jimmyTaken = type(r.memory.jimmyTaken) == "table" and r.memory.jimmyTaken or {}
                for k, n in pairs(taken) do r.memory.jimmyTaken[k] = (tonumber(r.memory.jimmyTaken[k]) or 0) + n end
            end)
        end
    end
    pcall(T.rebuildDeathItems, shell)
    pcall(T.checkpoint, record, shell)
    -- anything over their price is a gift
    local points = 0
    if surplus > 0.01 then
        points = J.GiftsService.allow(key, record.factionId, surplus)
        local memory = type(record.memory) == "table" and record.memory or {}
        local siteId = H.outpostOf(record)
        local p = type(record.worldPosition) == "table" and record.worldPosition or {}
        if points > 0 then
            J.emit("standingDeed", { key = key, factionId = record.factionId, points = points, kind = "gift", x = p.x, y = p.y,
                witnesses = H.crewOf(record), groupId = memory.groupId or (siteId and ("outpost:" .. siteId)) or nil, groupPoints = points * 2,
                act = "gift", uid = record.uid })
        end
    end
    J.emit("alifeDeed", { key = key, factionId = record.factionId, uid = record.uid, act = "trade" })
    T.metrics.trades = T.metrics.trades + 1
    J.notice(player, points > 0 and "IGUI_ALJ_Trade_DoneGift" or "IGUI_ALJ_Trade_Done", tostring(#giving), tostring(#taking), string.format("%.0f", points))
    J.log(string.format("trade: %s gave %d (worth %.1f to them) for %d of %s's (%s, asking %.1f at x%.2f): %s; +%.1f standing",
        tostring(key), #giving, offer, #taking, tostring(record.uid), tostring(record.factionId), ask, markup, table.concat(names, ", "), points))
    return { ok = true, gave = #giving, got = #taking, points = points, offer = offer, need = need, keptWeapons = keptWeapons }
end

J.command("tradeDo", function(player, args)
    if not J.enabled("hand_gifts") or type(args) ~= "table" then return end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(args.uid)
    local visit = J.TraderStock and J.TraderStock.shopOf(args.uid) or nil
    pcall(H.keepTalking, player, args.uid)
    local ok, result
    if visit and J.TraderTrade then ok, result = pcall(J.TraderTrade.execute, player, record, visit, args.give, args.take)
    else ok, result = pcall(T.execute, player, record, args.give, args.take) end
    if not ok then J.log("trade failed: " .. tostring(result)) result = { ok = false, why = "unknown" } end
    result.uid = args.uid
    result.quote = H.quote(player, args.uid)
    H.send(player, "tradeDone", result)
end)

return T
