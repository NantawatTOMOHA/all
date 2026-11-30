-- Resident traders (server, or single player): a trader who agreed to stay, and their shop. Shared part: TraderStay.lua.
--   Stay     "Would you stay with us?" to the trader of a party waiting outside your base (Features/Traders/Visits.lua). They
--            will when (TS.refusal): you run that base; your standing with their faction is friendly or better; A-Life 1.4's
--            opinion of you is Traders_StayOpinion or more (without it: you've traded with them this visit); the quarters
--            have a free bed; the base has Traders_StayCost supplies, which they take. Then they come alone (Residents'
--            recruit with opts.trader: past its trader and allied checks, no standing cost), their visit lets them go
--            ("traderStays": the guards pack up when no trader's left) and what they carried becomes their shop. Until
--            then a visiting trader is a visitor: hurt, hold up or kill one and the party runs and the base is shunned.
--   Shop     Services/TraderStock's data.shops[uid], sold through the Trade window (HandGifts/TraderTrade.lua): priced by
--            your standing with the faction they came from (never under friendly for the base's own people) and A-Life
--            1.4's opinion. Restocked every Traders_RestockHours from their faction's goods (half a visit's roll, each
--            type up to twice a visit's most). What you pay them that's as good as new goes on the list to sell again.
--   Stall    a container marked Trade goods (StoreKinds "trade"): they stand beside it (R.stallSpot) and buy what's put in
--            it, every 10 game minutes while no player is within 3 tiles: what they want (worth to them as in a trade:
--            gift worth x demand x 0.6) is taken, credited to the base, and goes on their list when it's as good as new.
--   Surplus  "Sell what we can spare." (off by default, per trader): once an hour they also buy up to surplusPerHour
--            things from the base's Food and Medical stores, only what's beyond Traders_SurplusKeep of that kind there.
--   Credit   what the base sold them (shop.credit, at most TraderStock.creditCap) pays for what the base's people buy from
--            them: the Trade window makes up a shortfall from it.
-- A shop goes when its trader is no longer a resident trader (left, moved out, died). Every number is in docs/tuning.md
-- ("Resident traders").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/TraderStay"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Services/TraderGoods"
require "ProjectALifeJimmy/Services/TraderStock"
local J = ProjectALifeJimmy
local R, TS = J.Residents, J.TraderStay
local W, K, Goods, S = J.GiftWorth, J.StoreKinds, J.TraderGoods, J.TraderStock

local RS = { restockScale = 0.5, intakePerTick = 20, surplusPerHour = 10, surplusKinds = { "food", "medical" }, clearMargin = 3,
    metrics = { stayed = 0, refused = 0, restocked = 0, bought = 0, credit = 0, closed = 0 } }
R.traderShop = RS
TS.server = RS.metrics

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function opt(name, default) return J.opt("Traders_" .. name, default) end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 8 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- ---------------------------------------------------------------- the ask
-- A-Life 1.4's opinion of this player (NpcOpinion, its Reputation_NpcOpinion on), or nil: none to go by.
function RS.opinion(record, player)
    local o = ProjectALife and ProjectALife.NpcOpinion
    if type(o) ~= "table" or type(o.valueOf) ~= "function" then return nil end
    if type(o.enabled) == "function" then
        local okOn, on = pcall(o.enabled)
        if not okOn or on ~= true then return nil end
    end
    local ok, v = pcall(o.valueOf, record, player)
    return ok and tonumber(v) or nil
end

-- The facts TS.refusal judges, for this player asking this trader. Returns facts, visit, member, index, base.
function RS.facts(player, record)
    local visit, member, index = S.visitOf(record and record.uid)
    local base = visit and B().base(visit.baseId) or nil
    local who = B().who(player)
    local f = { on = J.enabled("resident_traders"), residents = J.enabled("residents"), info = type(record.memory) == "table" and record.memory.jimmyTrader or nil,
        manages = base ~= nil and B().canManage(base, who.key, who.faction, who.admin) == true, minOpinion = TS.minOpinion(), minTrades = TS.minTrades,
        cost = TS.cost() }
    if visit == nil then f.info = nil end
    if visit ~= nil and visit.via == "alife" and type(f.info) == "table" then f.info = { role = f.info.role, alife = true } end
    if visit ~= nil then
        local standing = J.StandingService
        f.label = standing ~= nil and standing.labelFor(who.key, visit.factionId) or "neutral"
        f.trades = type(visit.tradedBy) == "table" and tonumber(visit.tradedBy[who.key]) or 0
    end
    local opinion = RS.opinion(record, player)
    f.opinionOn, f.opinion = opinion ~= nil, opinion
    if base ~= nil then
        f.capacity, f.headcount = R.capacity(base), R.headcount(base.id)
        f.uncounted = type(R.uncountedList) == "function" and #R.uncountedList(base) > 0 or false
        f.supplies = R.stores and tonumber(R.stores.data().supplies[base.id]) or 0
    end
    return f, visit, member, index, base
end

local function line(group, record, now)
    local lines = J.lines("IGUI_ALJ_TraderStay_" .. group)
    if #lines == 0 then return nil end
    return lines[math.floor(J.hash01(tostring(record.uid) .. ":" .. tostring(now)) * #lines) + 1]
end

-- Ask them. Returns what they say, and true when they stay.
function RS.ask(player, record, now)
    local f, visit, member, index, base = RS.facts(player, record)
    local why = TS.refusal(f)
    if why ~= nil then
        RS.metrics.refused = RS.metrics.refused + 1
        J.notice(player, TS.whyKey(why), tostring(f.minOpinion), tostring(f.cost), tostring(math.floor(f.supplies or 0)))
        return line("No" .. (TS.lineGroup[why] or "Busy"), record, now), false
    end
    local ok, done, whyNot = pcall(RS.join, player, record, visit, member, index, base)
    if not ok then J.log("resident traders: joining failed: " .. tostring(done)) done, whyNot = false, "unavailable" end
    if not done then
        J.notice(player, R.explainKey(whyNot) or TS.whyKey("off"))
        return line("NoBusy", record, now), false
    end
    return line("Yes", record, now), true
end

-- They stay: no longer the visit's trader, a resident of the base, their goods their shop's. Returns true, or false, why.
function RS.join(player, record, visit, member, index, base)
    local reg = actors()
    local fresh = reg and reg.read(record.uid)
    if fresh == nil then return false, "busy" end
    -- (cleared first: a resident with jimmyTrader is walked by the traders' module and swept as a stray)
    local cleared = reg.update(fresh.uid, fresh.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyTrader = nil
    end)
    if cleared == nil then return false, "busy" end
    local hours = J.worldHours()
    local trader = { archetype = visit.archetype, factionId = visit.factionId, since = hours }
    local n, why = R.recruit(player, record.uid, base.id, false, { trader = trader })
    if n == nil then return false, why end   -- (their visit stamps them again within a minute)
    local cost = TS.cost()
    if cost > 0 and R.stores then R.stores.addSupplies(base.id, -cost) end
    local rows, keep = {}, {}
    for _, row in ipairs(type(visit.stock) == "table" and visit.stock or {}) do
        if row.carrier == index then
            local mine = copy(row)
            mine.carrier = 1
            rows[#rows + 1] = mine
        else
            keep[#keep + 1] = row
        end
    end
    visit.stock = keep
    S.openShop(record.uid, { baseId = base.id, archetype = visit.archetype, priceFactionId = visit.factionId, faction = visit.faction,
        restockedHours = hours, stock = rows })
    J.emit("traderStays", { visitId = visit.id, uid = record.uid, baseId = base.id })
    RS.metrics.stayed = RS.metrics.stayed + 1
    local name = J.nameOf(record, record.uid)
    if R.news then R.news.add(base.id, "IGUI_ALJ_TraderStay_News", { name, Goods.archetypeKey(visit.archetype), tostring(visit.faction or "") }, true) end
    J.log(string.format("resident traders: %s (%s, %s from %s) stays at %s '%s'; %d kinds of goods, %d supplies paid", tostring(record.uid), name,
        tostring(visit.archetype), tostring(visit.factionId), tostring(base.id), tostring(base.name), #rows, cost))
    return true
end

-- Sell what we can spare / stop: flips their shop's surplus switch (and its copy on their record, which the talk menu reads).
function RS.setSurplus(player, record, on)
    local trader = R.traderOf(record)
    local shop = S.shop(record.uid)
    if trader == nil or shop == nil then return false, "not_resident" end
    local base = B().base(shop.baseId)
    local who = B().who(player)
    if base == nil or not B().canManage(base, who.key, who.faction, who.admin) then return false, "not_yours" end
    shop.surplus = on == true
    local reg = actors()
    local fresh = reg and reg.read(record.uid)
    if fresh ~= nil then
        reg.update(fresh.uid, fresh.revision, function(r)
            local res = type(r.memory) == "table" and r.memory.jimmyResident or nil
            if type(res) == "table" and type(res.trader) == "table" then res.trader.surplus = shop.surplus or nil end
        end)
    end
    J.notice(player, shop.surplus and "IGUI_ALJ_TraderStay_SurplusOnDone" or "IGUI_ALJ_TraderStay_SurplusOffDone", tostring(math.floor(tonumber(opt("SurplusKeep", 20)) or 20)))
    return true
end

-- ---------------------------------------------------------------- the shop over time
local function itemExists(fullType)
    local manager = ScriptManager and ScriptManager.instance
    if manager == nil and type(getScriptManager) == "function" then manager = getScriptManager() end
    if manager == nil then return true end
    local ok, script = pcall(function() return manager:getItem(fullType) end)
    return ok and script ~= nil
end

-- Fresh goods from their faction. Returns units added.
function RS.restock(shop, hours)
    shop.restocks = (tonumber(shop.restocks) or 0) + 1
    local rows = Goods.roll(shop.archetype, "rt:" .. tostring(shop.uid) .. ":" .. shop.restocks,
        { scale = RS.restockScale, guns = opt("Guns", true) ~= false, members = 1, exists = itemExists })
    shop.stock = type(shop.stock) == "table" and shop.stock or {}
    local added = S.merge(shop.stock, rows, function(fullType) return Goods.rowCap(shop.archetype, fullType) end)
    shop.restockedHours = hours
    RS.metrics.restocked = RS.metrics.restocked + 1
    return added
end

local function removeItem(inventory, item)
    J.call(inventory, "Remove", item)
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, inventory, item)
    end
end

local function playerSpots()
    local out = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = online:get(i)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) and tonumber(y) then out[#out + 1] = { x = tonumber(x), y = tonumber(y) } end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) and tonumber(y) then out[1] = { x = tonumber(x), y = tonumber(y) } end
    end
    return out
end
RS.playerSpots = playerSpots

-- A store tile's containers, unless a player stands within clearMargin of it (nothing vanishes in front of you), or nil.
function RS.containersAt(st, players)
    for _, p in ipairs(players or {}) do
        if math.abs(p.x - st.x) <= RS.clearMargin and math.abs(p.y - st.y) <= RS.clearMargin then return nil end
    end
    if R.stores == nil or type(R.stores.tileContainers) ~= "function" then return nil end
    return R.stores.tileContainers(st.x, st.y, st.z)
end

-- Never bought: bags, crates and other containers (what's inside them would go with them, never counted) and anything
-- marked favourite.
function RS.keeps(item)
    if J.isa(item, "InventoryContainer") then return true end
    local _, favourite = J.call(item, "isFavorite")
    return favourite == true
end

-- They buy one thing from the base: credit for what it's worth to them, and on their list when it's as good as new.
-- Returns its worth to them (0: they don't want it, and it stays).
function RS.buy(shop, inventory, item, wants)
    if item == nil or RS.keeps(item) then return 0 end
    local value = W.tradeValue(item, wants)
    if value <= 0 then return 0 end
    if S.whole(item) then
        local _, fullType = J.call(item, "getFullType")
        local kind = W.kind(item)
        if type(fullType) == "string" then
            S.addUnits(shop.stock, fullType, kind, Goods.resaleValue(fullType, kind, shop.archetype), 1, Goods.rowCap(shop.archetype, fullType))
        end
    end
    removeItem(inventory, item)
    shop.credit = math.min(S.creditCap, (tonumber(shop.credit) or 0) + value)
    shop.bought = (tonumber(shop.bought) or 0) + 1
    RS.metrics.bought = RS.metrics.bought + 1
    RS.metrics.credit = RS.metrics.credit + value
    return value
end

local function items(inventory)
    local okItems, list = J.call(inventory, "getItems")
    local _, size = J.call(okItems and list or nil, "size")
    return list, tonumber(size) or 0
end

-- What's in the Trade goods store. Returns things bought, worth credited.
function RS.intake(shop, base, players)
    local wants = Goods.wants(shop.archetype)
    local n, worth = 0, 0
    for _, st in ipairs(B().storesOf(base, "trade")) do
        for _, inventory in ipairs(RS.containersAt(st, players) or {}) do
            local list, size = items(inventory)
            for i = size - 1, 0, -1 do
                if n >= RS.intakePerTick then return n, worth end
                local value = RS.buy(shop, inventory, list:get(i), wants)
                if value > 0 then n, worth = n + 1, worth + value end
            end
        end
    end
    return n, worth
end

-- The base's surplus: what its Food and Medical stores hold beyond Traders_SurplusKeep of that kind. Returns things bought, worth.
function RS.sellSurplus(shop, base, players)
    local keep = math.max(0, math.floor(tonumber(opt("SurplusKeep", 20)) or 20))
    local wants = Goods.wants(shop.archetype)
    local n, worth = 0, 0
    for _, kind in ipairs(RS.surplusKinds) do
        local found, total = {}, 0
        for _, st in ipairs(B().storesOf(base, kind)) do
            for _, inventory in ipairs(RS.containersAt(st, players) or {}) do
                local list, size = items(inventory)
                for i = size - 1, 0, -1 do
                    local item = list:get(i)
                    if K.of(item) == kind then
                        total = total + 1
                        found[#found + 1] = { inventory = inventory, item = item }
                    end
                end
            end
        end
        local spare = total - keep
        for _, f in ipairs(found) do
            if spare <= 0 or n >= RS.surplusPerHour then break end
            local value = RS.buy(shop, f.inventory, f.item, wants)
            if value > 0 then n, worth, spare = n + 1, worth + value, spare - 1 end
        end
    end
    return n, worth
end

-- Every 10 game minutes: shops whose trader is gone close; the rest restock, buy from the stall and the surplus.
function RS.tick(hours)
    local reg = actors()
    if reg == nil or type(reg.read) ~= "function" then return 0 end
    local players = playerSpots()
    local uids = {}
    for uid in pairs(S.shops()) do uids[#uids + 1] = uid end
    table.sort(uids)
    for _, uid in ipairs(uids) do
        local shop = S.shop(uid)
        local record = reg.read(uid)
        local resident = R.residentOf(record)
        if record == nil or record.lifecycle == "dead" or resident == nil or type(resident.trader) ~= "table" then
            S.closeShop(uid)
            RS.metrics.closed = RS.metrics.closed + 1
            J.log(string.format("resident traders: %s is no longer a resident trader: their shop closed", tostring(uid)))
        else
            shop.baseId = resident.baseId   -- (moved to another base: the shop goes with them)
            local base = B().base(resident.baseId)
            local every = math.max(1, tonumber(opt("RestockHours", 24)) or 24)
            if hours - (tonumber(shop.restockedHours) or hours) >= every then RS.restock(shop, hours) end
            if base ~= nil then
                local ok, err = pcall(RS.intake, shop, base, players)
                if not ok then J.log("resident traders: stall failed for " .. tostring(uid) .. ": " .. tostring(err)) end
                if shop.surplus == true and hours - (tonumber(shop.surplusHours) or -math.huge) >= 1 then
                    shop.surplusHours = hours
                    local okS, errS = pcall(RS.sellSurplus, shop, base, players)
                    if not okS then J.log("resident traders: surplus failed for " .. tostring(uid) .. ": " .. tostring(errS)) end
                end
            end
        end
    end
    return #uids
end

-- ---------------------------------------------------------------- status (admins)
function TS.status(ctx)
    local lines = { J.t("IGUI_ALJ_TraderStay_Status", J.enabled("resident_traders") and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Traders_CanStay"),
        RS.metrics.stayed, RS.metrics.refused, RS.metrics.restocked, RS.metrics.bought) }
    for uid, shop in pairs(S.shops()) do
        local base = B().base(shop.baseId)
        lines[#lines + 1] = J.t("IGUI_ALJ_TraderStay_StatusShop", tostring(uid), tostring(base and base.name or shop.baseId),
            J.t(Goods.archetypeKey(shop.archetype)), S.left(shop), string.format("%.0f", tonumber(shop.credit) or 0),
            shop.surplus and J.t("IGUI_ALJ_Status_On") or "-")
    end
    return { title = J.t("IGUI_ALJ_TraderStay_Title"), adminOnly = true, order = 79, lines = lines }
end

-- ---------------------------------------------------------------- conversation
J.talkAnswer("resident_traders_stay", 24, function(ctx)
    if not J.isAuthority() or ctx.record == nil or ctx.intent ~= TS.stay.id then return nil end
    if type(ctx.record.memory) ~= "table" or ctx.record.memory.jimmyTrader == nil then return nil end   -- (anyone else: A-Life's own reply)
    if not J.TraderGoods.isTrader(ctx.record.memory.jimmyTrader.kind) then return nil end   -- (refugees don't run a shop)
    local said = RS.ask(ctx.player, ctx.record, ctx.now)
    return said, "trader_stay"
end)

J.talkAnswer("resident_traders_surplus", 24, function(ctx)
    if not J.isAuthority() or ctx.record == nil then return nil end
    if ctx.intent ~= TS.surplusOn.id and ctx.intent ~= TS.surplusOff.id then return nil end
    if not J.enabled("resident_traders") or R.traderOf(ctx.record) == nil then return nil end
    local ok, why = RS.setSurplus(ctx.player, ctx.record, ctx.intent == TS.surplusOn.id)
    if not ok then
        J.notice(ctx.player, R.explainKey(why) or TS.whyKey("off"))
        return line("NoNotYours", ctx.record, ctx.now), "trader_surplus"
    end
    return line(ctx.intent == TS.surplusOn.id and "SurplusYes" or "SurplusStop", ctx.record, ctx.now), "trader_surplus"
end)

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if not J.enabled("resident_traders") or not J.isAuthority() then return end
        local ok, err = pcall(RS.tick, J.worldHours())
        if not ok then J.log("resident traders failed: " .. tostring(err)) end
    end)
end

return RS
