-- Trader stock (server service): visiting traders' visits and their stock, in server ModData "ProjectALifeJimmy.Traders".
-- The traders feature (Features/Traders/Visits.lua) writes the visits; the hand_gifts feature (HandGifts/TraderTrade.lua)
-- reads them and takes what it sells. Never transmitted: players learn it from trade quotes and notices.
--   { version, seq, day = { n, count },
--     visits = { [id] = visit },
--     bases = { [baseId] = { cooldownUntil, bannedUntil, rolledHour, lastFaction, lastArchetype, lastHours,
--         refugeesCooldownUntil, refugeesBannedUntil, refugeesRolledHour } },
--         (the refugees' fields are their own: a refugee harm sets only refugeesBannedUntil)
--     history = { last few closed visits },
--     shops = { [uid] = a resident trader's shop (below) } }
-- A visit's stock is a list: { { fullType, kind, value, count, carrier }, ... }. All times are world hours.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/GiftWorth"
local J = ProjectALifeJimmy

local S = { KEY = "ProjectALifeJimmy.Traders", VERSION = 1, historyKept = 12 }
J.TraderStock = S

function S.data()
    local data = ModData ~= nil and ModData.getOrCreate(S.KEY) or nil
    if data == nil then
        S.fallback = S.fallback or {}
        data = S.fallback
    end
    data.version = tonumber(data.version) or S.VERSION
    data.seq = tonumber(data.seq) or 0
    data.visits = type(data.visits) == "table" and data.visits or {}
    data.bases = type(data.bases) == "table" and data.bases or {}
    data.history = type(data.history) == "table" and data.history or {}
    data.day = type(data.day) == "table" and data.day or { n = -1, count = 0 }
    return data
end

-- Per-base memory (cooldowns, bans, who came last).
function S.base(baseId)
    local bases = S.data().bases
    bases[baseId] = type(bases[baseId]) == "table" and bases[baseId] or {}
    return bases[baseId]
end

function S.isOpen(visit) return type(visit) == "table" and visit.phase ~= "closed" end

function S.visit(id)
    local visit = S.data().visits[id]
    return S.isOpen(visit) and visit or nil
end

-- The open visit a trader (by uid) belongs to, the member entry and its index; or nil. One who stayed at the base
-- (member.stayed, Residents/TraderShop.lua) is no longer the visit's.
function S.visitOf(uid)
    if uid == nil then return nil end
    for _, visit in pairs(S.data().visits) do
        if S.isOpen(visit) then
            for i, member in ipairs(type(visit.members) == "table" and visit.members or {}) do
                if member.uid == uid and member.stayed ~= true then return visit, member, i end
            end
        end
    end
    return nil
end

-- ---------------------------------------------------------------- at an A-Life 1.4 door
-- One of our traders knocking at a base (A-Life's door visit, Traders/VisitsDoor.lua) is talked to through the door, as
-- its own door visitors are; trading waits until the two are face to face. A-Life's own test for that is its search's
-- (SafehouseVisit.openPeer): the player inside with the front door open and them in reach and in sight, or the player
-- stepped out to them. At a window only stepping out does it. Anyone face to face trades, resident of the house or
-- not. Invited in (its invited / inside states), and before or after they stand at the door, it's no business of this.
-- Returns true and why ("door_closed": open the door or step out; "door_far": step up to them) while it stands in the way.
S.doorStates = { at_door = true, talking = true }
S.doorClosedWhy = { door_closed = true, door_state_unavailable = true, door_not_adjacent = true }

local function alifeVisit()
    local visit = type(ProjectALife) == "table" and ProjectALife.SafehouseVisit or nil
    return type(visit) == "table" and visit or nil
end

local function insideHouse(player, house)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil or type(house) ~= "table" then return false end
    local x1, y1, x2, y2 = tonumber(house.x1), tonumber(house.y1), tonumber(house.x2), tonumber(house.y2)
    return x1 ~= nil and y1 ~= nil and x2 ~= nil and y2 ~= nil and x >= x1 and x < x2 and y >= y1 and y < y2
end

function S.doorShut(player, uid)
    local Visit = alifeVisit()
    if Visit == nil or uid == nil or player == nil or type(Visit.live) ~= "function" then return false end
    local ok, pending, house = pcall(Visit.live, uid)
    if not ok or type(pending) ~= "table" or pending.jimmyVisit == nil or not S.doorStates[tostring(pending.state)] then return false end
    if type(Visit.openPeer) ~= "function" then return true, "door_closed" end
    -- (the trader's body against the player, as its search does; not its doorPeer, which is the door talk's test and
    -- also wants the player on the house's resident list and the trader on their stand spot)
    local okShell, shell = false, nil
    if type(Visit.shell) == "function" then okShell, shell = pcall(Visit.shell, uid) end
    if not okShell or shell == nil then shell = J.shellOf(uid) end
    local okOpen, open, why = pcall(Visit.openPeer, player, { shell = shell }, house)
    if not okOpen then return true, "door_closed" end
    if open ~= true then return true, S.doorClosedWhy[tostring(why)] and "door_closed" or "door_far" end
    if type(Visit.doorFor) == "function" then
        local okDoor, door = pcall(Visit.doorFor, house, pending)
        if okDoor and type(door) == "table" and door.mode == "window" and insideHouse(player, house) then return true, "door_closed" end
    end
    return false
end

function S.row(visit, fullType)
    for _, row in ipairs(type(visit) == "table" and type(visit.stock) == "table" and visit.stock or {}) do
        if row.fullType == fullType then return row end
    end
    return nil
end

-- Units left altogether.
function S.left(visit)
    local n = 0
    for _, row in ipairs(type(visit) == "table" and type(visit.stock) == "table" and visit.stock or {}) do n = n + math.max(0, tonumber(row.count) or 0) end
    return n
end

-- Take up to n of a type; returns how many were taken (never below zero).
function S.take(visit, fullType, n)
    local row = S.row(visit, fullType)
    if row == nil then return 0 end
    local have = math.max(0, math.floor(tonumber(row.count) or 0))
    local taken = math.max(0, math.min(have, math.floor(tonumber(n) or 0)))
    row.count = have - taken
    return taken
end

-- Put back what couldn't be handed over.
function S.untake(visit, fullType, n)
    local row = S.row(visit, fullType)
    if row == nil or (tonumber(n) or 0) <= 0 then return 0 end
    row.count = math.max(0, math.floor(tonumber(row.count) or 0)) + math.floor(n)
    return n
end

-- A trader fell: share (0-1) of what they carried is dropped, the rest is lost. Returns { { fullType, n } } and
-- takes that carrier's rows out of the stock.
function S.dropShare(visit, carrier, share)
    local dropped, keep = {}, {}
    for _, row in ipairs(type(visit) == "table" and type(visit.stock) == "table" and visit.stock or {}) do
        if row.carrier == carrier then
            local n = math.floor(math.max(0, tonumber(row.count) or 0) * math.max(0, math.min(1, tonumber(share) or 0)))
            if n > 0 then dropped[#dropped + 1] = { fullType = row.fullType, n = n } end
        else
            keep[#keep + 1] = row
        end
    end
    if type(visit) == "table" then visit.stock = keep end
    return dropped
end

-- A closed visit goes into the short history (for the admin dump, and the release check's refugee reading: its kind,
-- route, how A-Life settled it, and its members' uids).
function S.remember(visit)
    local history = S.data().history
    local uids = {}
    for _, m in ipairs(type(visit.members) == "table" and visit.members or {}) do uids[#uids + 1] = m.uid end
    history[#history + 1] = { id = visit.id, baseId = visit.baseId, factionId = visit.factionId, archetype = visit.archetype,
        sold = visit.sold or 0, bought = visit.bought or 0, reason = visit.closedReason, hours = visit.closedHours,
        kind = visit.kind, via = visit.via, settledAs = visit.settledAs, opened = visit.createdHours, uids = uids }
    while #history > S.historyKept do table.remove(history, 1) end
end

-- ---------------------------------------------------------------- resident traders' shops
-- A trader who stayed at a base (Residents/TraderShop.lua) keeps a shop here, in data.shops[uid]:
--   { id = "r:<uid>", uid, baseId, archetype, priceFactionId (the faction they came from: it sets their prices),
--     faction (its name), phase = "resident", resident = true, members = { { uid } }, stock = { rows as a visit's },
--     credit (what the base has sold them and not spent yet, in worth), surplus (the base lets them sell its surplus),
--     restockedHours, restocks, trades, sold, bought }
-- It has a visit's shape, so the Trade window's trader side (HandGifts/TraderTrade.lua) sells from it unchanged.
S.shopRows, S.creditCap = 24, 200

function S.shops()
    local data = S.data()
    data.shops = type(data.shops) == "table" and data.shops or {}
    return data.shops
end

-- Shops trade while their option is on (Traders_CanStay); off, the trader is an ordinary resident.
function S.shopsOn() return J.enabled("resident_traders") end

function S.shop(uid)
    if uid == nil then return nil end
    local shop = S.shops()[uid]
    return type(shop) == "table" and shop or nil
end

-- Whoever sells from a list: a visiting trader's visit, else a resident trader's shop (while shops are on).
function S.shopOf(uid)
    local visit = S.visitOf(uid)
    if visit ~= nil then return visit end
    if not S.shopsOn() then return nil end
    return S.shop(uid)
end

function S.openShop(uid, fields)
    local shop = { id = "r:" .. tostring(uid), uid = uid, phase = "resident", resident = true, members = { { uid = uid } }, stock = {},
        credit = 0, surplus = false, restocks = 0, trades = 0, sold = 0, bought = 0 }
    for k, v in pairs(type(fields) == "table" and fields or {}) do shop[k] = v end
    S.shops()[uid] = shop
    return shop
end

function S.closeShop(uid)
    local shop = S.shop(uid)
    S.shops()[uid] = nil
    return shop
end

-- Put n of a type into a stock list, a row's count never above cap. Returns how many went in.
function S.addUnits(stock, fullType, kind, value, n, cap)
    if type(stock) ~= "table" or type(fullType) ~= "string" then return 0 end
    n = math.max(0, math.floor(tonumber(n) or 0))
    cap = math.max(0, math.floor(tonumber(cap) or n))
    local row
    for _, r in ipairs(stock) do if r.fullType == fullType then row = r break end end
    if row == nil then
        if #stock >= S.shopRows then return 0 end
        row = { fullType = fullType, kind = kind or "other", value = tonumber(value) or 0, count = 0, carrier = 1 }
        stock[#stock + 1] = row
    end
    local have = math.max(0, math.floor(tonumber(row.count) or 0))
    local put = math.max(0, math.min(n, cap - have))
    row.count = have + put
    row.value = math.max(tonumber(row.value) or 0, tonumber(value) or 0)   -- (never below what it was worth to them)
    return put
end

-- Fresh goods (TraderGoods.roll rows) into a stock list; capFor(fullType) is a row's cap. Returns units added.
function S.merge(stock, rows, capFor)
    local added = 0
    for _, r in ipairs(type(rows) == "table" and rows or {}) do
        local cap = type(capFor) == "function" and capFor(r.fullType) or r.count
        added = added + S.addUnits(stock, r.fullType, r.kind, r.value, r.count, cap)
    end
    return added
end

-- As good as new: not rotten, a full food or drink, a full drainable, at least 90 percent condition. Only such things
-- go on a shop's list, since an item is made new when it's sold.
function S.whole(item)
    if item == nil or J.isa(item, "InventoryContainer") then return false end
    local _, rotten = J.call(item, "isRotten")
    if rotten == true then return false end
    local W = J.GiftWorth
    if W ~= nil and type(W.foodShare) == "function" then
        local _, food = J.call(item, "IsFood")
        local _, fluid = J.call(item, "getFluidContainer")
        if (food == true or fluid ~= nil) and W.foodShare(item) < 0.99 then return false end
    end
    local _, uses = J.call(item, "getCurrentUsesFloat")
    if tonumber(uses) ~= nil and tonumber(uses) < 0.99 then return false end
    local _, condition = J.call(item, "getCondition")
    local _, most = J.call(item, "getConditionMax")
    condition, most = tonumber(condition), tonumber(most)
    if condition ~= nil and most ~= nil and most > 0 and condition < most * 0.9 then return false end
    return true
end

return S
