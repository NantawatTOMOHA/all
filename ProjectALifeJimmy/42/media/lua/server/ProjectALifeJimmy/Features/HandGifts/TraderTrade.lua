-- Trader trade (server, part of hand gifts): the Trade window with a visiting trader (Features/Traders).
-- Their goods are a list (Services/TraderStock), not things on the NPC: the quote shows each unit under a made-up id
-- ("Base.Saw#2"), and an item is only made, in your inventory, when it's sold. What you hand over leaves the world
-- (they pack it away; it's never sold back). Prices (Services/TraderGoods): theirs cost what they're worth to them x
-- a markup by your standing (allied 1.1, friendly 1.25, neutral 1.4; careful or worse: no trade, gifts still help);
-- yours are worth gift worth x how much they want that kind x 0.6. Kinds they don't want are worth nothing to them,
-- and rotten food never is. Paying over the price is a gift (standing, under the daily cap), as with anyone.
-- A resident trader (Residents/TraderShop.lua) sells from their shop, which has a visit's shape: priced by your standing
-- with the faction they came from (never under friendly for the people who run their base), what you pay them that's as
-- good as new goes on their list to be sold again (the rest is packed away), and the people who run the base may spend the
-- base's credit with them (what the base sold them) to make up a shortfall.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
require "ProjectALifeJimmy/Services/TraderGoods"
require "ProjectALifeJimmy/Services/TraderStock"
require "ProjectALifeJimmy/Features/HandGifts/HandGifts"
local J = ProjectALifeJimmy
local W, Goods, Stock, H = J.GiftWorth, J.TraderGoods, J.TraderStock, J.HandGifts

local TT = { maxUnits = 30, idsPerRow = 30, maxIds = 120, lockMs = 500, lastAt = {}, metrics = { trades = 0, refused = 0 } }
J.TraderTrade = TT

local function nameOf(fullType)
    local manager = ScriptManager and ScriptManager.instance
    if manager == nil and type(getScriptManager) == "function" then manager = getScriptManager() end
    if manager ~= nil then
        local ok, script = pcall(function() return manager:getItem(fullType) end)
        local _, name = J.call(ok and script or nil, "getDisplayName")
        if type(name) == "string" and name ~= "" then return name end
    end
    return (string.gsub(tostring(fullType), "^[^.]*%.", ""))
end
TT.nameOf = nameOf

function TT.exists(fullType)
    local manager = ScriptManager and ScriptManager.instance
    if manager == nil and type(getScriptManager) == "function" then manager = getScriptManager() end
    if manager == nil then return true end
    local ok, script = pcall(function() return manager:getItem(fullType) end)
    return ok and script ~= nil
end

-- The standing label that sets their price: ours, else A-Life's stance. A resident trader's: with the faction they came
-- from (visit.priceFactionId), and never under friendly for someone who runs their base (TT.runsBase).
TT.labelRank = { hostile = 0, careful = 1, neutral = 2, friendly = 3, allied = 4 }
function TT.labelFor(player, record, visit)
    local factionId = type(visit) == "table" and visit.priceFactionId or record.factionId
    local standing = J.StandingService
    local label
    if standing ~= nil then label = standing.labelFor(J.playerKey(player), factionId) else label = H.stanceOf(record, player) or "neutral" end
    if type(visit) == "table" and visit.resident == true and TT.runsBase(player, visit)
            and (TT.labelRank[tostring(label)] or 2) < TT.labelRank.friendly then
        label = "friendly"
    end
    return label
end

-- Does this player run the base a resident trader lives at?
function TT.runsBase(player, visit)
    local B = J.BaseAreas
    if type(visit) ~= "table" or visit.baseId == nil or B == nil or type(B.base) ~= "function" then return false end
    local base = B.base(visit.baseId)
    if base == nil then return false end
    local who = B.who(player)
    return B.canManage(base, who.key, who.faction, who.admin) == true
end

-- The base's credit with a resident trader this player may spend (0 for anyone else, and with visiting traders).
function TT.creditFor(player, visit)
    if type(visit) ~= "table" or visit.resident ~= true or not TT.runsBase(player, visit) then return 0 end
    return math.max(0, tonumber(visit.credit) or 0)
end

-- Kinds they want more than most / won't take, for the window's reasons.
local function wantsSummary(archetype)
    local short, refuse = {}, {}
    for _, kind in ipairs(Goods.kinds) do
        local demand = Goods.demandOf(archetype, kind)
        if demand <= 0 then refuse[#refuse + 1] = kind
        elseif demand >= 1.2 then short[#short + 1] = kind end
    end
    return short, refuse
end

-- The quote's trade half for a trader: their goods, what they pay for yours, their price, how long they'll stay.
function TT.addToQuote(q, player, record, visit)
    local short, refuse = wantsSummary(visit.archetype)
    local hours = J.worldHours()
    q.trader = { archetype = visit.archetype, phase = visit.phase, buyRate = Goods.buyRate, short = short, refuse = refuse,
        left = Stock.left(visit), maxUnits = TT.maxUnits, maxGive = H.maxItems, leavesInHours = visit.phase == "waiting" and visit.untilHours and math.max(0, visit.untilHours - hours) or nil }
    if visit.resident == true then
        q.label = TT.labelFor(player, record, visit)
        q.trader.resident = true
        local credit = TT.creditFor(player, visit)
        q.trader.credit = credit > 0 and credit or nil
    end
    q.markup = H.opinionMarkup(Goods.markupFor(q.label or "neutral"), record, player)
    if q.markup == nil then q.tradeRefused = "wary" end   -- (gifts still help)
    q.wants = Goods.wants(visit.archetype)
    q.theirs = {}
    if visit.phase == "fled" or visit.phase == "closed" then q.ok, q.why = false, "trader_gone" return q end
    for _, row in ipairs(type(visit.stock) == "table" and visit.stock or {}) do
        local name = nameOf(row.fullType)
        for i = 1, math.min(math.floor(tonumber(row.count) or 0), TT.idsPerRow) do
            if #q.theirs >= TT.maxIds then break end
            q.theirs[#q.theirs + 1] = { id = row.fullType .. "#" .. i, fullType = row.fullType, name = name, kind = row.kind, value = row.value }
        end
    end
    return q
end

-- What the ids ask for: fullType -> units, clamped to what's there and maxUnits in all; also how many distinct
-- well-formed ids were asked for (more asked than can be had: the trade is refused, never cut short).
function TT.wanted(visit, ids)
    local out, total, seen, asked = {}, 0, {}, 0
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local fullType = type(id) == "string" and string.match(id, "^(.-)#%d+$") or nil
        if fullType and not seen[id] then
            seen[id] = true
            asked = asked + 1
            local row = Stock.row(visit, fullType)
            if row and total < TT.maxUnits and (out[fullType] or 0) < math.floor(tonumber(row.count) or 0) then
                out[fullType] = (out[fullType] or 0) + 1
                total = total + 1
            end
        end
    end
    return out, total, asked
end

-- What one of yours is worth to this trader (0: they won't take it).
function TT.worthTo(item, wants)
    return W.tradeValue(item, wants)
end

-- Swap. Returns { ok, why, gave, got, points, need, offer }.
function TT.execute(player, record, visit, giveIds, takeIds)
    local ok, why = H.check(player, record)
    if not ok then return { ok = false, why = why } end
    if visit.phase == "fled" or visit.phase == "closed" then return { ok = false, why = "trader_gone" } end
    local markup = H.opinionMarkup(Goods.markupFor(TT.labelFor(player, record, visit)), record, player)
    if markup == nil then TT.metrics.refused = TT.metrics.refused + 1 return { ok = false, why = "wary" } end
    local key = J.playerKey(player) or "?"
    local now = J.nowMs()
    if now - (TT.lastAt[key] or -math.huge) < TT.lockMs then return { ok = false, why = "busy" } end
    TT.lastAt[key] = now
    local wants = Goods.wants(visit.archetype)
    local giving, kept = {}, 0
    for _, item in ipairs(H.itemsById(player, giveIds)) do
        if TT.worthTo(item, wants) > 0 then giving[#giving + 1] = item else kept = kept + 1 end
    end
    local taking, units, asked = TT.wanted(visit, takeIds)
    if asked == 0 then return { ok = false, why = "nothing" } end
    if asked > TT.maxUnits then return { ok = false, why = "too_many" } end
    if units < asked then return { ok = false, why = "sold_out" } end   -- (stock gone since the quote: never take full pay for less)
    for fullType in pairs(taking) do
        if not TT.exists(fullType) then return { ok = false, why = "unknown" } end
    end
    local offer, ask = 0, 0
    for _, item in ipairs(giving) do offer = offer + TT.worthTo(item, wants) end
    for fullType, n in pairs(taking) do ask = ask + (tonumber(Stock.row(visit, fullType).value) or 0) * n end
    local fair, surplus, need = W.deal(offer, ask, markup)
    local credit, used = TT.creditFor(player, visit), 0
    if not fair and credit > 0 then   -- (the base's credit makes up a shortfall; never a gift)
        used = math.min(credit, need - offer)
        fair = offer + used + 1e-9 >= need
    end
    if not fair then
        TT.metrics.refused = TT.metrics.refused + 1
        return { ok = false, why = "not_enough", need = need, offer = offer, credit = credit > 0 and credit or nil }
    end
    if used > 0 then visit.credit = math.max(0, (tonumber(visit.credit) or 0) - used) end
    -- yours: packed away (gone from the world, never sold back); a resident trader puts what's as good as new on their list
    for _, item in ipairs(giving) do
        if visit.resident == true and Stock.whole(item) then
            local _, fullType = J.call(item, "getFullType")
            local kind = W.kind(item)
            if type(fullType) == "string" then Stock.addUnits(visit.stock, fullType, kind, Goods.resaleValue(fullType, kind, visit.archetype), 1, Goods.rowCap(visit.archetype, fullType)) end
        end
        H.takeFrom(player, item)
    end
    -- theirs: made now, in your inventory
    local _, inventory = J.call(player, "getInventory")
    local server = type(isServer) == "function" and isServer()
    local got, names = 0, {}
    for fullType, n in pairs(taking) do
        local taken = Stock.take(visit, fullType, n)
        local made = 0
        for _ = 1, taken do
            local okAdd, item = J.call(inventory, "AddItem", fullType)
            if okAdd and item ~= nil then
                made = made + 1
                if server and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
            end
        end
        if made < taken then Stock.untake(visit, fullType, taken - made) end
        got = got + made
        if made > 0 then names[#names + 1] = (made > 1 and (made .. " x ") or "") .. nameOf(fullType) end
    end
    -- anything over their price is a gift
    local points = 0
    local giftFaction = visit.priceFactionId or record.factionId
    if surplus > 0.01 and used <= 0 then
        points = J.GiftsService.allow(key, giftFaction, surplus)
        if points > 0 then
            local witnesses = {}
            for _, member in ipairs(visit.members or {}) do if not member.dead and not member.gone then witnesses[#witnesses + 1] = member.uid end end
            local p = type(record.worldPosition) == "table" and record.worldPosition or {}
            J.emit("standingDeed", { key = key, factionId = giftFaction, points = points, kind = "gift", x = p.x, y = p.y,
                witnesses = witnesses, groupId = "jimmy_trader:" .. tostring(visit.id), groupPoints = points * 2,
                act = "gift", uid = record.uid })
        end
    end
    J.emit("alifeDeed", { key = key, factionId = record.factionId, uid = record.uid, act = "trade" })
    visit.trades = (tonumber(visit.trades) or 0) + 1
    visit.sold = (tonumber(visit.sold) or 0) + got
    visit.bought = (tonumber(visit.bought) or 0) + #giving
    visit.lastTradeHours = J.worldHours()
    TT.metrics.trades = TT.metrics.trades + 1
    J.emit("traderTraded", { visitId = visit.id, baseId = visit.baseId, key = key, sold = got, bought = #giving, resident = visit.resident == true or nil,
        uid = record.uid, credit = used > 0 and used or nil })
    J.notice(player, points > 0 and "IGUI_ALJ_Trade_DoneGift" or "IGUI_ALJ_Trade_Done", tostring(#giving), tostring(got), string.format("%.0f", points))
    J.log(string.format("trader trade: %s gave %d (worth %.1f to them) for %s from %s (%s, %s, asking %.1f at x%.2f); +%.1f standing",
        tostring(key), #giving, offer, table.concat(names, ", "), tostring(visit.id), tostring(record.factionId), tostring(visit.archetype), ask, markup, points))
    return { ok = true, gave = #giving, got = got, points = points, offer = offer, need = need, keptWorthless = kept > 0 and kept or nil,
        credit = used > 0 and used or nil }
end

return TT
