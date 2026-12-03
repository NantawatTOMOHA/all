-- Residents' stores: the crew draws what it needs from the containers the player marked as stores
-- (BaseAreas' base.stores, StoreKinds.lua), every 10 game minutes, while no player is within 3 tiles of the container:
--   Food      tops the crew's supplies up to a target, and takes no more (only food, drink and smokes worth
--             something; rotten food stays), food closest to spoiling first. With Residents_NeedFood on: pantryDays' worth of eating
--             (3 x residents x 1 a day). Off (they don't eat): a working reserve so training and trades can
--             start, max(pantryDays x residents, a trade's cost, a training's cost)
--   Medical   up to 2 items heal the most hurt dormant residents (only what's used is taken)
--   Caffeine  a resident on watch (a guard shift or post, or a work shift at night) whose tiredness is at caffeine.at or
--             more takes one coffee, tea, Vitamins, coffee beans or cola (GiftWorth.caffeine) from a Food or Medical store
--             (S.caffeinate), at most every caffeine.everyHours, never with caffeine.maxJitter or more still in them;
--             Needs does what it does ("residentCaffeine"), and a News line says so
--   Weapons / Ammo arm the crew (Manage.lua)
--   every kind is counted while its containers are loaded, for the faction window (server-only ModData)
-- The quarters' own containers are left alone: a player marked their house as quarters and the crew emptied every
-- fridge and cupboard in it into supplies. Residents_QuartersIntake (off by default) brings back the old way: every
-- 10 game minutes, while no player is inside (or within 3 tiles of) a quarters area, the crew takes in what was left there:
--   food, water, drink, smokes -> supplies (they eat 1 a day each; medicine heals)
--   medicine                   -> supplies, and heals the most hurt resident
--   ammo, melee weapons        -> the armory
--   guns                       -> the armory, but only while a resident has no gun
--                                 (the rest stay in the crate until someone needs one)
--   anything else              -> left where it is
-- A base with weapon stores (Manage.lua) arms its crew from those: weapons and ammo left
-- in the quarters stay put. A store container (any kind) inside the quarters is never emptied.
-- A base's "Use every container in Quarters" switch (off by default, BaseAreas.usesQuarters) makes the quarters' containers
-- stores for weapons, ammo and clothing after the marked ones (S.quartersTiles below; Manage.kindContainers): counted
-- here, read by arming and dressing; the intake then leaves the quarters' guns and rounds where they are.
-- Food (Residents_NeedFood, off by default until missions let them scavenge): a crew
-- brings 5 supplies each, scrounges 0.5 a day each and eats 1. Out of food for 3 days
-- they're hungry (logged; raids will feel it); for 7 days they leave.
-- The beds in the quarters are recounted on the same tick (Residents' capacity), and once
-- a game day anyone over capacity leaves (checked when the quarters are next loaded).
-- The armory hands guns and rounds to residents like any outpost guard (Donations'
-- tick assigns, ArmedGuards arms them on their next spawn).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/Armory"
require "ProjectALifeJimmy/Services/Gifts"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Services/ClothingSlots"
local J = ProjectALifeJimmy
local R = J.Residents
local A, Gifts, K, W = J.ArmoryService, J.GiftsService, J.StoreKinds, J.GiftWorth

local S = { KEY = "ProjectALifeJimmy.ResidentStores", clearMargin = 3, levels = { 0, 1 }, healPerMed = 20,
    eatPerDay = 1, foragePerDay = 0.5, bringPerMember = 5, hungryDays = 3, leaveDays = 7, pantryDays = 3, medPerTick = 2,
    reserveFallback = { trade = 10, train = 3 },   -- if Missions / Manage aren't loaded (their costs: trade.cost, trainCost)
    metrics = { items = 0, guns = 0, rounds = 0, supplies = 0, healed = 0, pantry = 0, medicated = 0 } }
R.stores = S

function S.data()
    local data = ModData.getOrCreate(S.KEY)
    data.supplies = type(data.supplies) == "table" and data.supplies or {}   -- baseId -> supplies
    data.ateAt = type(data.ateAt) == "table" and data.ateAt or {}          -- baseId -> hours
    data.recent = type(data.recent) == "table" and data.recent or {}       -- baseId -> summary line
    data.warned = type(data.warned) == "table" and data.warned or {}       -- baseId -> day warned
    data.capacityDay = type(data.capacityDay) == "table" and data.capacityDay or {} -- baseId -> day checked
    data.stock = type(data.stock) == "table" and data.stock or {}          -- baseId -> "x,y,z" -> { at, n = { kind = count }, rounds, cal, rk, cl }
    data.qtiles = type(data.qtiles) == "table" and data.qtiles or {}       -- baseId -> { sig, at, tiles = { { x, y, z } } } (S.quartersTiles)
    return data
end

local function playerTiles()
    local out = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local _, x = J.call(p, "getX")
        local _, y = J.call(p, "getY")
        if tonumber(x) then out[#out + 1] = { x = x, y = y } end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            local _, x = J.call(p, "getX")
            local _, y = J.call(p, "getY")
            if tonumber(x) then out[#out + 1] = { x = x, y = y } end
        end
    end
    return out
end

local function someoneInside(area, players)
    local m = S.clearMargin
    for _, p in ipairs(players) do
        if p.x >= area.x1 - m and p.x <= area.x2 + m and p.y >= area.y1 - m and p.y <= area.y2 + m then return true end
    end
    return false
end

local function tileKey(x, y, z) return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z or 0) end

-- The containers on one square, or nil when it isn't loaded here.
function S.tileContainers(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, square = J.call(cell, "getGridSquare", x, y, z or 0)
    if square == nil then return nil end
    local out = {}
    local okObjects, objects = J.call(square, "getObjects")
    local _, size = J.call(okObjects and objects or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local object = objects:get(i)
        local _, count = J.call(object, "getContainerCount")
        for c = 0, (tonumber(count) or 0) - 1 do
            local _, inventory = J.call(object, "getContainerByIndex", c)
            if inventory ~= nil then out[#out + 1] = inventory end
        end
    end
    return out
end

-- ---------------------------------------------------------------- every container in Quarters
-- With a base's "Use every container in Quarters" on (BaseAreas.usesQuarters), the containers in its quarters are stores
-- for weapons, ammo and clothing after the marked ones. Which tiles hold one is kept per base (data.qtiles), found again
-- when the quarters or the marked stores change (sig) or every quarters.rescanHours, from the loaded squares only: a
-- tile known from before whose square isn't loaded now is kept (its count too), one loaded with no container left goes.
-- Only tiles whose area there is quarters (the smallest area wins: never the Main building's, never the grounds'), never
-- a marked store tile (it is read as a store of its own kinds, so a Tools cupboard's guns stay out), at most maxTiles.
-- Only objects' containers: a corpse, a vehicle or anyone's inventory isn't a square object, and is skipped if one is.
S.quarters = { rescanHours = 0.5, maxTiles = 200 }

-- A container of a square object that can be a store (not a body, a vehicle or a character).
local function storable(object)
    return not (J.isa(object, "IsoDeadBody") or J.isa(object, "BaseVehicle") or J.isa(object, "IsoGameCharacter"))
end

-- The store-worthy containers on a square (nil square: none).
local function squareContainers(square)
    local out = {}
    local okObjects, objects = J.call(square, "getObjects")
    local _, size = J.call(okObjects and objects or nil, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local object = objects:get(i)
        if storable(object) then
            local _, count = J.call(object, "getContainerCount")
            for c = 0, (tonumber(count) or 0) - 1 do
                local _, inventory = J.call(object, "getContainerByIndex", c)
                if inventory ~= nil then out[#out + 1] = inventory end
            end
        end
    end
    return out
end

-- Changes whenever what the quarters' tiles are could: any area of the base (a Main building marked inside the quarters'
-- outline takes its tiles out), the marked store tiles.
function S.quartersSig(base)
    local parts = {}
    for _, a in ipairs(J.BaseAreas.areasOf(base.id)) do
        parts[#parts + 1] = table.concat({ tostring(a.id), tostring(a.role), a.x1, a.y1, a.x2, a.y2, tostring(a.roomId), tostring(a.z) }, ":")
    end
    for _, st in ipairs(J.BaseAreas.storesOf(base)) do parts[#parts + 1] = tileKey(st.x, st.y, st.z) end
    return table.concat(parts, ";")
end

-- Is this tile in the base's quarters (and not a Main building inside them)?
local function inQuarters(base, x, y)
    local area = J.BaseAreas.areaAt(x, y, 0)
    return area ~= nil and area.baseId == base.id and area.role == "quarters"
end

-- Find the tiles again (see above). old: the tiles known before.
function S.scanQuarters(base, old)
    local out, seen = {}, {}
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return old or {} end
    local B = J.BaseAreas
    local skip = S.storeTiles(base)
    for _, area in ipairs(B.quartersOf(base.id)) do
        for _, z in ipairs(B.floorsOf(area)) do
            for x = area.x1, area.x2 do
                for y = area.y1, area.y2 do
                    if #out >= S.quarters.maxTiles then return out end
                    local key = tileKey(x, y, z)
                    local square = not seen[key] and not skip[key] and B.tileIn(area, cell, x, y, z) or nil
                    if square ~= nil then
                        seen[key] = true
                        if #squareContainers(square) > 0 and inQuarters(base, x, y) then out[#out + 1] = { x = x, y = y, z = z } end
                    end
                end
            end
        end
    end
    for _, t in ipairs(old or {}) do
        local key = tileKey(t.x, t.y, t.z)
        local _, square = J.call(cell, "getGridSquare", t.x, t.y, t.z or 0)
        if #out < S.quarters.maxTiles and not seen[key] and not skip[key] and square == nil and inQuarters(base, t.x, t.y) then
            seen[key] = true
            out[#out + 1] = { x = t.x, y = t.y, z = t.z or 0 }
        end
    end
    return out
end

-- The base's quarters container tiles ({ { x, y, z } }; empty with the switch off), found again when due.
function S.quartersTiles(base, hours)
    if not J.BaseAreas.usesQuarters(base) then
        local qtiles = ModData ~= nil and S.data().qtiles or nil
        if qtiles ~= nil and qtiles[base.id] ~= nil then qtiles[base.id] = nil end   -- (switched off: forget them)
        return {}
    end
    hours = tonumber(hours) or J.worldHours()
    local data = S.data()
    local cache = type(data.qtiles[base.id]) == "table" and data.qtiles[base.id] or nil
    local sig = S.quartersSig(base)
    local at = cache and tonumber(cache.at) or nil
    if cache == nil or cache.sig ~= sig or at == nil or hours - at >= S.quarters.rescanHours or hours < at then
        local tiles = S.scanQuarters(base, cache and cache.sig == sig and cache.tiles or nil)
        cache = { sig = sig, at = hours, tiles = tiles }
        data.qtiles[base.id] = cache
    end
    return cache.tiles
end

-- Has the base anywhere to keep kind: a marked store, or with every container in Quarters on, a quarters tile known to
-- hold a container (quarters with none are no store: things going back would have nowhere to go).
function S.hasStore(base, kind)
    if #J.BaseAreas.storesOf(base, kind) > 0 then return true end
    return J.BaseAreas.usesQuarters(base, kind) and #S.quartersTiles(base) > 0
end

-- The containers on one quarters tile, or nil when it isn't loaded here (or is a marked store tile now).
function S.quartersTileContainers(base, t)
    if J.BaseAreas.storeAt(base, t.x, t.y, t.z) ~= nil then return {} end
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, square = J.call(cell, "getGridSquare", t.x, t.y, t.z or 0)
    if square == nil then return nil end
    return squareContainers(square)
end

-- Every store tile of a base, as a set of "x,y,z".
function S.storeTiles(base)
    local out = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base)) do out[tileKey(st.x, st.y, st.z)] = true end
    return out
end

-- Every container on loaded squares of an area (skip: a set of "x,y,z" tiles to leave out).
function S.containers(area, skip)
    local out = {}
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return out end
    local B = J.BaseAreas
    for _, z in ipairs(area.roomId and B.floorsOf(area) or S.levels) do
        for x = area.x1, area.x2 do
            for y = area.y1, area.y2 do
                local square = B.tileIn(area, cell, x, y, z)   -- a room area: only that room's squares
                if square ~= nil and skip and skip[tileKey(x, y, z)] then square = nil end
                local okObjects, objects = J.call(square, "getObjects")
                local _, size = J.call(okObjects and objects or nil, "size")
                for i = 0, (tonumber(size) or 0) - 1 do
                    local object = objects:get(i)
                    local _, count = J.call(object, "getContainerCount")
                    for c = 0, (tonumber(count) or 0) - 1 do
                        local _, inventory = J.call(object, "getContainerByIndex", c)
                        if inventory ~= nil then out[#out + 1] = inventory end
                    end
                end
            end
        end
    end
    return out
end

local function remove(inventory, item)
    J.call(inventory, "Remove", item)
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, inventory, item)
    end
end

-- Residents with no weapon (a recruit keeps their own: Armory.armed), less guns already waiting in the armory.
local function gunsWanted(siteId, residents)
    local unarmed = 0
    for _, r in ipairs(residents) do
        if not A.armed(r) then unarmed = unarmed + 1 end
    end
    local waiting = 0
    for _, g in ipairs(A.of(siteId).guns) do if g.uid == nil then waiting = waiting + 1 end end
    return math.max(0, unarmed - waiting)
end

-- Take in from one base's quarters (only called with Residents_QuartersIntake on). Returns totals.
function S.takeIn(base, site, residents)
    local totals = { items = 0, supplies = 0, meds = 0, guns = 0, rounds = 0, melee = 0 }
    local wanted = gunsWanted(site.id, residents)
    -- then weapons come from there (Manage.lua); with every container in Quarters on, the quarters' guns and rounds are a store
    local stores = #J.BaseAreas.storesOf(base, "weapons") > 0 or J.BaseAreas.usesQuarters(base, "weapons")
    local skip = S.storeTiles(base)   -- a store in the quarters is the base's, not the crew's to take in
    for _, area in ipairs(J.BaseAreas.areasOf(base.id)) do
        if area.role == "quarters" then
            for _, inventory in ipairs(S.containers(area, skip)) do
                local okItems, items = J.call(inventory, "getItems")
                local _, size = J.call(okItems and items or nil, "size")
                for i = (tonumber(size) or 0) - 1, 0, -1 do
                    local item = items:get(i)
                    local kind, supplies, _, rounds = Gifts.worth(item)
                    local _, fullType = J.call(item, "getFullType")
                    local take = true
                    -- (ammo too, and only with a Weapons store: the armory arms a crew without one, from its own rounds; an
                    -- Ammo store alone is never read, so quarters ammo left beside it would reach no gun. 0.4.5 hotfix review)
                    if stores and (kind == "gun" or kind == "melee" or kind == "ammo") then take = false
                    elseif kind == "gun" then
                        take = wanted > 0
                        if take then wanted = wanted - 1 A.addGun(site.id, fullType) totals.guns = totals.guns + 1 end
                    elseif kind == "melee" then A.addMelee(site.id, fullType) totals.melee = totals.melee + 1
                    elseif kind == "ammo" then A.addAmmo(site.id, rounds) totals.rounds = totals.rounds + rounds
                    elseif kind == "medical" then totals.meds = totals.meds + 1 totals.supplies = totals.supplies + supplies
                    elseif kind == "food" or kind == "vice" then totals.supplies = totals.supplies + supplies
                    else take = false end
                    if take then
                        remove(inventory, item)
                        totals.items = totals.items + 1
                    end
                end
            end
        end
    end
    return totals
end

-- Medicine heals the most hurt residents (dormant records; on-screen ones heal themselves).
function S.heal(residents, meds)
    local actors = ProjectALife.ActorRegistry
    local hurt = {}
    for _, listed in ipairs(residents) do
        local r = actors.read(listed.uid)   -- fresh: the list can be from before this tick's other healing (a stale revision fails)
        local s = r and type(r.memory) == "table" and type(r.memory.shellState) == "table" and r.memory.shellState or nil
        if s and r.lifecycle == "dormant" and (tonumber(s.health) or 100) < (tonumber(s.maximumHealth) or 100) then hurt[#hurt + 1] = r end
    end
    table.sort(hurt, function(a, b) return (a.memory.shellState.health or 100) < (b.memory.shellState.health or 100) end)
    local healed = 0
    for i = 1, math.min(meds, #hurt) do
        local r = hurt[i]
        if actors.update(r.uid, r.revision, function(x)
            local s = x.memory.shellState
            s.health = math.min(tonumber(s.maximumHealth) or 100, (tonumber(s.health) or 0) + S.healPerMed)
        end) ~= nil then healed = healed + 1 end
    end
    return healed
end

local function items(inventory)
    local okItems, list = J.call(inventory, "getItems")
    local _, size = J.call(okItems and list or nil, "size")
    return list, tonumber(size) or 0
end

-- A store tile's containers, unless a player is within clearMargin tiles of it (nothing vanishes in front of you). Counted
-- by the tile the player stands on: their position is a float inside it, and compared raw the margin was lopsided (3
-- tiles west and north, about 2.5 east and south).
local function storeContainers(st, players)
    local m = S.clearMargin
    for _, p in ipairs(players or {}) do
        if math.abs(math.floor(p.x) - st.x) <= m and math.abs(math.floor(p.y) - st.y) <= m then return nil end
    end
    return S.tileContainers(st.x, st.y, st.z)
end
S.storeContainers = storeContainers
S.playerTiles = playerTiles

-- The supplies the Food stores keep the crew topped up to: pantryDays' worth (eating, Residents_NeedFood on, or 3 a
-- head when not), and never below a working reserve, enough for a trade or a training (else a small crew could never
-- start one: 2 eating people topped up to 6, and a trade costs 10).
function S.pantryTarget(residents)
    local n = #residents
    local days = J.opt("Residents_NeedFood", false) == true and S.pantryDays * n * S.eatPerDay or S.pantryDays * n
    local trade = R.missions and type(R.missions.trade) == "table" and tonumber(R.missions.trade.cost) or nil
    local train = R.manage and tonumber(R.manage.trainCost) or nil
    return math.max(days, trade or S.reserveFallback.trade, train or S.reserveFallback.train)
end

-- How soon food spoils, for the pantry's order (the game's Food, read from the jar: isFresh is age < getOffAge, isRotten
-- age >= getOffAgeMax, and getOffAgeMax 1000000000 means it never rots: canAge). Returns rank, days: 1 fresh (days until
-- it goes stale), 2 stale (days until it rots), 3 keeps (tins, dry food, drinks: anything that doesn't rot; and frozen
-- food, Food isFrozen, which ages at a fraction of the rate while it stays frozen: FreezerAgeMultiplier).
S.neverRots = 1000000000
function S.spoilRank(item)
    local _, offMax = J.call(item, "getOffAgeMax")
    local _, age = J.call(item, "getAge")
    offMax, age = tonumber(offMax), tonumber(age)
    if offMax == nil or age == nil or offMax <= 0 or offMax >= S.neverRots then return 3, 0 end
    local _, frozen = J.call(item, "isFrozen")
    if frozen == true then return 3, 0 end
    local _, fresh = J.call(item, "isFresh")
    if fresh == true then
        local _, off = J.call(item, "getOffAge")
        return 1, math.max(0, (tonumber(off) or offMax) - age)
    end
    return 2, math.max(0, offMax - age)
end

-- What the pantry may take from a base's Food stores (food, drink and smokes worth something: rotten food stays), in the
-- order it takes it: closest to spoiling first (S.spoilRank: fresh by days until stale, then stale by days until rotten,
-- then what keeps). Ties go by the walk (stores in order, their containers in order, each container's items from the
-- last), which every row's place compares last: Kahlua's table.sort doesn't keep equal items in order.
-- { { item, inventory, supplies, rank, days, at } }
function S.pantryFood(base, players)
    local out = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base, "food")) do
        for _, inventory in ipairs(storeContainers(st, players) or {}) do
            local list, size = items(inventory)
            for i = size - 1, 0, -1 do
                local item = list:get(i)
                if K.of(item) == "food" and not J.isa(item, "InventoryContainer") then
                    local kind, supplies = Gifts.worth(item)
                    if (kind == "food" or kind == "vice") and (tonumber(supplies) or 0) > 0 then
                        local rank, days = S.spoilRank(item)
                        out[#out + 1] = { item = item, inventory = inventory, supplies = supplies, rank = rank, days = days, at = #out + 1 }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.days ~= b.days then return a.days < b.days end
        return a.at < b.at
    end)
    return out
end

-- The crew draws from the Food stores: with supplies under the target (S.pantryTarget), food comes out of them in
-- S.pantryFood's order, food closest to spoiling first, until that's reached, and no more. Returns items, supplies.
function S.pantry(base, residents, players)
    if #residents == 0 then return 0, 0 end
    local target = S.pantryTarget(residents)
    local have = tonumber(S.data().supplies[base.id]) or 0
    if have >= target then return 0, 0 end
    local taken, added = 0, 0
    for _, row in ipairs(S.pantryFood(base, players)) do
        if have + added >= target then break end
        remove(row.inventory, row.item)
        taken, added = taken + 1, added + row.supplies
    end
    if added > 0 then
        S.addSupplies(base.id, added)
        S.metrics.pantry = S.metrics.pantry + taken
        J.log(string.format("residents: the crew at %s '%s' took %d food from its store (+%.1f supplies)", base.id, tostring(base.name), taken, added))
    end
    return taken, added
end

-- Medicine that's used up treating someone (not tweezers, a stethoscope, a surgical mask, a scalpel or a whole box).
S.medicines = { "bandage", "bandaid", "rippedsheets", "alcoholwipes", "disinfectant", "pills", "antibiotics", "cataplasm",
    "poultice", "coldpack", "cottonballs", "sutureneedle", "splint" }
function S.consumable(item)
    if K.of(item) ~= "medical" or J.isa(item, "InventoryContainer") or J.isa(item, "Clothing") or J.isa(item, "HandWeapon") then return false end
    local _, fullType = J.call(item, "getFullType")
    local t = string.lower(tostring(fullType or ""))
    if string.find(t, "box", 1, true) or string.find(t, "holder", 1, true) or string.find(t, "dirty", 1, true) then return false end
    for _, word in ipairs(S.medicines) do if string.find(t, word, 1, true) then return true end end
    return false
end

-- Medicine from the Medical stores heals the most hurt dormant residents: up to medPerTick items a tick, and
-- only the ones used are taken. Returns how many were healed.
function S.medicate(base, residents, players)
    local found = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base, "medical")) do
        for _, inventory in ipairs(#found < S.medPerTick and storeContainers(st, players) or {}) do
            local list, size = items(inventory)
            for i = size - 1, 0, -1 do
                if #found >= S.medPerTick then break end
                local item = list:get(i)
                if S.consumable(item) then found[#found + 1] = { inventory = inventory, item = item } end
            end
        end
    end
    if #found == 0 then return 0 end
    local healed = S.heal(residents, #found)
    for i = 1, healed do remove(found[i].inventory, found[i].item) end
    if healed > 0 then
        S.metrics.medicated = S.metrics.medicated + healed
        S.metrics.healed = S.metrics.healed + healed
    end
    return healed
end

-- ---------------------------------------------------------------- caffeine on watch
-- Night is 22-06 (as Needs' night rest). A dose is never taken while asleep, away, on a mission, or with Needs' caffeine
-- (sandbox Needs_Caffeine) or tiredness off. caffeine.taken: uid -> game hours of their last dose (this session).
S.caffeine = { at = 70, everyHours = 3, maxJitter = 50, nightFrom = 22, nightTo = 6, taken = {} }

-- Is this resident on watch now: a guard shift or a held post, or a work shift at night? Not asleep (a sleep shift or a
-- sleep block of their day), not on a mission.
function S.onWatch(record, hours, hour)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local resident = m and R.residentOf(record) or nil
    if resident == nil or m.jimmyMission ~= nil or record.lifecycle == "dead" then return false end
    local day = type(m.jimmyDay) == "table" and m.jimmyDay or nil
    if day ~= nil and day.act == "sleep" and (tonumber(hours) or 0) < (tonumber(day.untilH) or 0) then return false end
    if resident.now == "sleep" then return false end
    if resident.now == "guard" or m.jimmyTargetHold == true then return true end
    local c = S.caffeine
    local night = tonumber(hour) ~= nil and J.inHours(tonumber(hour), c.nightFrom, c.nightTo)
    return night and (resident.now == "work" or (resident.now == nil and resident.job ~= nil))
end

-- One dose out of a store item: one use of a drainable with more than one left (a bottle of Vitamins is 5 pills, each a
-- dose), synced to clients on a server; else the whole item (a can, a jar, a bag of beans). Returns true when the item
-- itself went.
function S.takeDose(inventory, item)
    local _, uses = J.call(item, "getCurrentUses")
    uses = tonumber(uses)
    if uses ~= nil and uses > 1 and J.call(item, "setCurrentUses", uses - 1) then
        if type(isServer) == "function" and isServer() and type(sendItemStats) == "function" then pcall(sendItemStats, item) end
        return false
    end
    remove(inventory, item)
    return true
end

-- Residents on watch and tired take a dose from a Food or Medical store. Returns how many did.
function S.caffeinate(base, residents, players, hours, hour)
    if J.opt("Needs_Caffeine", true) ~= true or not J.enabled("needs") or J.opt("Needs_Fatigue", true) ~= true then return 0 end
    local W = J.GiftWorth
    local c = S.caffeine
    local reg = ProjectALife and ProjectALife.ActorRegistry
    if reg == nil or W == nil or type(W.caffeine) ~= "function" then return 0 end
    hours = tonumber(hours) or J.worldHours()
    local due = {}
    for _, listed in ipairs(residents) do
        local record = reg.read(listed.uid)
        local needs = record and type(record.memory) == "table" and type(record.memory.jimmyNeeds) == "table" and record.memory.jimmyNeeds or nil
        local last = c.taken[listed.uid]
        if needs ~= nil and (tonumber(needs.fatigue) or 0) >= c.at and (tonumber(needs.caffeine) or 0) < c.maxJitter
                and (last == nil or hours - last >= c.everyHours or hours < last) and S.onWatch(record, hours, hour) then
            due[#due + 1] = record
        end
    end
    if #due == 0 then return 0 end
    local done = 0
    for _, kind in ipairs({ "food", "medical" }) do
        for _, st in ipairs(J.BaseAreas.storesOf(base, kind)) do
            for _, inventory in ipairs(done < #due and storeContainers(st, players) or {}) do
                local list, size = items(inventory)
                for i = size - 1, 0, -1 do
                    if done >= #due then break end
                    local item = list:get(i)
                    local key = W.caffeine(item)
                    if key ~= nil then
                        local record = due[done + 1]
                        local _, name = J.call(item, "getDisplayName")
                        local _, fullType = J.call(item, "getFullType")
                        S.takeDose(inventory, item)
                        done = done + 1
                        c.taken[record.uid] = hours
                        J.emit("residentCaffeine", { uid = record.uid, baseId = base.id, caffeine = key, fullType = fullType })
                        if R.news then R.news.add(base.id, "IGUI_ALJ_News_Caffeine", { J.nameOf(record, record.uid), tostring(name or fullType) }) end
                        J.log(string.format("residents: %s on watch at %s took a %s from the stores (tired %d)", tostring(record.uid),
                            tostring(base.id), tostring(fullType), math.floor(tonumber(record.memory.jimmyNeeds.fatigue) or 0)))
                    end
                end
            end
        end
    end
    S.metrics.caffeine = (S.metrics.caffeine or 0) + done
    return done
end

-- Count what each loaded store tile holds, by kind (weapons: what the crew can be armed with; rounds: the
-- ammo's rounds). A tile that isn't loaded keeps its last count; removed tiles are forgotten.
-- cal: its ammo by item type, { [fullType] = items } (loose rounds, boxes and cartons, each under its own type), and
-- rk: { [fullType] = its own AmmoType's round } for a loose round that is a copy of another (Guns of Marz's 9x19 beside
-- the framework's). By type, not by calibre: which gun a box fits is asked when the count is shown (S.calibres), so a
-- store counted before the crew got a gun of a new calibre still answers for it.
-- cl (a tile marked Clothing): its clothes by item type, { [fullType] = { n, name, loc } } (loc: ClothingSlots' location key).
-- With every container in Quarters on, each quarters tile holding any weapons, ammo or clothes is counted the same way
-- under "q:x,y,z" (q = true; only those three kinds), and a loaded one holding none of them is left out.
local function countTile(containers, kinds, hours, deep)
    local n, rounds, cal, rk = {}, 0, {}, nil
    local cl = kinds.clothing == true and {} or nil
    -- deep (a store marked as one, never a quarters container, where a player's own backpack may lie): ammo is counted in the
    -- containers' ammo cans and bags too, one level in (a can in a can isn't read): the can or bag counts as the item it is,
    -- its rounds as theirs, and never as rounds itself (W.isRounds).
    local function ammo(item)
        local _, fullType = J.call(item, "getFullType")
        rounds = rounds + W.rounds(fullType)
        if type(fullType) == "string" then
            cal[fullType] = (cal[fullType] or 0) + 1
            local key = W.roundKey(item)
            if key ~= nil and key ~= fullType then rk = rk or {} rk[fullType] = key end
        end
    end
    for _, inventory in ipairs(containers) do
        local list, size = items(inventory)
        for i = 0, size - 1 do
            local item = list:get(i)
            local kind = K.of(item)
            if kind then n[kind] = (n[kind] or 0) + 1 end
            for k in pairs(K.whole) do   -- (the trader's stall, the drop box, the compost bin: everything in it)
                if kinds[k] == true then n[k] = (n[k] or 0) + 1 end
            end
            if kind == "clothing" and cl ~= nil then S.countClothes(cl, item) end
            if kind == "ammo" and W.isRounds(item) then ammo(item) end   -- (a magazine or an ammo can isn't rounds)
            if deep == true and J.isa(item, "InventoryContainer") then
                local _, bag = J.call(item, "getInventory")
                local inner, innerSize = items(bag)
                for j = 0, innerSize - 1 do
                    local thing = inner:get(j)
                    if K.of(thing) == "ammo" and W.isRounds(thing) then
                        n.ammo = (n.ammo or 0) + 1
                        ammo(thing)
                    end
                end
            end
            local gift = W.kind(item)
            if (gift == "gun" or gift == "melee") and not (kinds.tools and kind == "tools") then n.armable = (n.armable or 0) + 1 end
        end
    end
    n.weapons = n.armable
    n.armable = nil
    return { at = hours, n = n, rounds = rounds, cal = cal, rk = rk, cl = cl }
end

S.countTile = countTile

function S.readStores(base, hours)
    local data = S.data()
    local stock = type(data.stock[base.id]) == "table" and data.stock[base.id] or {}
    local current = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base)) do
        local key = tileKey(st.x, st.y, st.z)
        current[key] = true
        local containers = S.tileContainers(st.x, st.y, st.z)
        if containers ~= nil then stock[key] = countTile(containers, type(st.kinds) == "table" and st.kinds or {}, hours, true) end
    end
    for _, t in ipairs(S.quartersTiles(base, hours)) do
        local key = "q:" .. tileKey(t.x, t.y, t.z)
        local containers = S.quartersTileContainers(base, t)
        if containers ~= nil then
            local read = countTile(containers, J.BaseAreas.quartersKinds, hours)
            local n = read.n
            n = { weapons = n.weapons, ammo = n.ammo, clothing = n.clothing }
            read.n, read.q = n, true
            if (n.weapons or 0) + (n.ammo or 0) + (n.clothing or 0) > 0 then current[key], stock[key] = true, read end
        elseif stock[key] ~= nil then
            current[key] = true   -- (not loaded: its last count stands)
        end
    end
    for key in pairs(stock) do if not current[key] then stock[key] = nil end end
    data.stock[base.id] = stock
    return stock
end

-- The quarters tiles' counts (S.readStores' "q:" entries): { read } while the switch is on, else empty.
local function quartersReads(base, stock)
    local out = {}
    if not J.BaseAreas.usesQuarters(base) then return out end
    for _, read in pairs(stock) do
        if type(read) == "table" and read.q == true then out[#out + 1] = read end
    end
    return out
end

-- One clothing item into a tile's count by type (S.readStores' cl).
function S.countClothes(cl, item)
    local _, fullType = J.call(item, "getFullType")
    local loc = J.ClothingSlots.ofItem(item)
    if type(fullType) ~= "string" or loc == nil then return end
    local row = cl[fullType]
    if row == nil then
        local _, name = J.call(item, "getDisplayName")
        row = { n = 0, name = tostring(name or fullType), loc = loc }
        cl[fullType] = row
    end
    row.n = row.n + 1
end

-- What the Clothing stores hold, for the faction window's Clothes... picker: { [slot] = { { t, name, loc, n } by name } },
-- or nil when the base has no Clothing store; counted = false while any of its tiles has no count yet.
function S.clothesStock(base)
    local tiles = J.BaseAreas.storesOf(base, "clothing")
    if not S.hasStore(base, "clothing") then return nil end
    local stock = S.data().stock[base.id] or {}
    local byType, out = {}, { counted = true }
    local reads = {}
    for _, st in ipairs(tiles) do reads[#reads + 1] = stock[tileKey(st.x, st.y, st.z)] or false end
    for _, read in ipairs(quartersReads(base, stock)) do reads[#reads + 1] = read end
    for _, read in ipairs(reads) do
        if type(read) ~= "table" or type(read.cl) ~= "table" then out.counted = false
        else
            for fullType, row in pairs(read.cl) do
                local e = byType[fullType]
                if e == nil then
                    e = { t = fullType, name = row.name, loc = row.loc, n = 0 }
                    byType[fullType] = e
                end
                e.n = e.n + (tonumber(row.n) or 0)
            end
        end
    end
    for _, e in pairs(byType) do
        local g = J.ClothingSlots.groupOf(e.loc)
        if g ~= nil then
            out[g] = out[g] or {}
            out[g][#out[g] + 1] = e
        end
    end
    for _, g in ipairs(J.ClothingSlots.groups) do
        if out[g] then table.sort(out[g], function(a, b) if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end return a.t < b.t end) end
    end
    return out
end

-- What the stores hold, for the faction window: { { k, tiles, n, rounds, quarters } } in StoreKinds order, for the kinds
-- with a tile or read from the quarters (quarters true: every container in Quarters on; n nil: none of its marked tiles
-- counted yet).
function S.readings(base)
    local stock = S.data().stock[base.id] or {}
    local out = {}
    local quarters = quartersReads(base, stock)
    for _, kind in ipairs(K.order) do
        local tiles = J.BaseAreas.storesOf(base, kind)
        local inQuarters = J.BaseAreas.usesQuarters(base, kind)
        if #tiles > 0 or inQuarters then
            local row = { k = kind, tiles = #tiles, rounds = 0, quarters = inQuarters or nil }
            for _, st in ipairs(tiles) do
                local read = stock[tileKey(st.x, st.y, st.z)]
                if type(read) == "table" and type(read.n) == "table" then
                    row.n = (row.n or 0) + (tonumber(read.n[kind]) or 0)
                    row.rounds = row.rounds + (tonumber(read.rounds) or 0)
                end
            end
            if inQuarters then
                -- (only what the tile holds of this kind: a quarters tile's rounds count in the Ammo and Weapons rows as a
                -- marked Weapons and Ammo tile's do)
                if #tiles == 0 then row.n = row.n or 0 end
                for _, read in ipairs(quarters) do
                    if row.n ~= nil then row.n = row.n + (tonumber(read.n[kind]) or 0) end
                    if kind ~= "clothing" then row.rounds = row.rounds + (tonumber(read.rounds) or 0) end
                end
            end
            out[#out + 1] = row
        end
    end
    return out
end

-- The rounds in a base's stores by calibre, for the faction window. calibres: Manage.crewCalibres (each with ammos, what
-- its guns take). Only the tiles arming reads - marked Ammo or Weapons, and the quarters' with every container in Quarters
-- on (one more store in tiles) - and each tile once (a tile marked both was in
-- both of S.readings' rows). Each counted type goes to the first calibre it fits (GiftWorth.fitStep, the rule arming
-- uses), worth what arming would get from it (GiftWorth.stepRounds); what fits none is "other".
-- { tiles, counted, by = { [round type] = rounds }, other, ageH }: counted false while any of those tiles has no count
-- by type yet (never loaded, or counted by a version before this: "not counted", never 0; by and other are nil then);
-- ageH: how old the oldest tile's count is (nil with no tile counted).
function S.calibres(base, calibres, hours)
    local stock = S.data().stock[base.id] or {}
    local out = { tiles = 0, counted = true, by = {}, other = 0 }
    for _, c in ipairs(calibres or {}) do out.by[c.t] = 0 end
    local oldest
    local reads = {}
    for _, st in ipairs(J.BaseAreas.storesOf(base)) do
        if type(st.kinds) == "table" and (st.kinds.ammo == true or st.kinds.weapons == true) then
            out.tiles = out.tiles + 1
            reads[#reads + 1] = stock[tileKey(st.x, st.y, st.z)] or false
        end
    end
    if J.BaseAreas.usesQuarters(base, "ammo") then
        out.tiles = out.tiles + 1   -- (the quarters count as one store: arming reads them)
        for _, read in ipairs(quartersReads(base, stock)) do reads[#reads + 1] = read end
    end
    for _, read in ipairs(reads) do
        if type(read) ~= "table" or type(read.cal) ~= "table" then
            out.counted = false
        else
            local at = tonumber(read.at)
            if at ~= nil and (oldest == nil or at < oldest) then oldest = at end
            local rk = type(read.rk) == "table" and read.rk or {}
            for fullType, n in pairs(read.cal) do
                n = tonumber(n) or 0
                local placed = false
                for _, c in ipairs(calibres or {}) do
                    for _, ammo in ipairs(c.ammos or {}) do
                        local step = not placed and W.fitStep(fullType, rk[fullType], ammo) or nil
                        if step ~= nil then
                            out.by[c.t] = out.by[c.t] + n * W.stepRounds(fullType, ammo, step)
                            placed = true
                        end
                    end
                end
                if not placed then out.other = out.other + n * W.rounds(fullType) end
            end
        end
    end
    if oldest ~= nil then out.ageH = math.max(0, (tonumber(hours) or J.worldHours()) - oldest) end
    if not out.counted then out.by, out.other = nil, nil end
    return out
end

-- The Food stores' item count, for the faction window: { tiles, items, ageH }. items is nil with no Food store, and while
-- any of its tiles isn't counted yet (as S.calibres: part of the count would read as all of it); ageH: how old the
-- oldest tile's count is.
function S.foodCount(base, hours)
    local stock = S.data().stock[base.id] or {}
    local out = { tiles = 0 }
    local oldest, items, whole = nil, 0, true
    for _, st in ipairs(J.BaseAreas.storesOf(base, "food")) do
        out.tiles = out.tiles + 1
        local read = stock[tileKey(st.x, st.y, st.z)]
        if type(read) == "table" and type(read.n) == "table" then
            items = items + (tonumber(read.n.food) or 0)
            local at = tonumber(read.at)
            if at ~= nil and (oldest == nil or at < oldest) then oldest = at end
        else
            whole = false
        end
    end
    if out.tiles > 0 and whole then
        out.items = items
        if oldest ~= nil then out.ageH = math.max(0, (tonumber(hours) or J.worldHours()) - oldest) end
    end
    return out
end

function S.tick(hours, onlyBase, playersSnapshot)
    local data = S.data()
    -- The scheduler shares one online-player snapshot across all bases due in this minute.
    -- Preserve the old single-snapshot behavior instead of rescanning players per base.
    local players = playersSnapshot or playerTiles()
    local bases = onlyBase ~= nil and { onlyBase } or J.BaseAreas.data().bases
    for _, base in pairs(bases) do
        local okBeds, bedsNow, bedsWhole = pcall(R.beds, base)   -- every base, lived in or not: menus show this count, and nobody can move in without it
        pcall(R.assignRooms, base)   -- everyone gets a quarters area with a free bed (rooms)
        if R.assignBeds then pcall(R.assignBeds, base, hours) end   -- ... and a place in a bed there (BedAssign.lua)
        if R.manage then pcall(R.manage.deliverLoot, base) end   -- a scavenging party's haul, once its container is loaded
        local site = base.siteId and R.site(base) or nil
        if site ~= nil then
            -- (not those with a player as A-Life's companion: A-Life feeds and doses them, R.companionAway)
            local residents = R.notAway(R.residents(base.id))
            local last = tonumber(data.ateAt[base.id]) or hours
            local eats = J.opt("Residents_NeedFood", false) == true
            if eats then
                data.supplies[base.id] = math.max(0, (tonumber(data.supplies[base.id]) or 0)
                    - #residents * (S.eatPerDay - S.foragePerDay) * math.max(0, hours - last) / 24)
            end
            data.ateAt[base.id] = hours
            S.checkCapacity(base, hours, okBeds and { beds = bedsNow, whole = bedsWhole } or nil)   -- (the count just made)
            local mood = eats and S.hunger(base, hours) or "fed"
            local hungry = mood == "hungry"
            if (base.hungry == true) ~= hungry then base.hungry = hungry or nil J.BaseAreas.transmit() end   -- raids read it
            if mood == "hungry" and data.warned ~= nil and data.warned[base.id] ~= math.floor(hours / 24) then
                data.warned[base.id] = math.floor(hours / 24)
                J.log(string.format("residents: the crew at %s '%s' is out of food", base.id, base.name))
                J.emit("residentsHungry", { baseId = base.id })
            end
            if R.site(base) == nil then residents = {} end
            local okPantry, errPantry = pcall(S.pantry, base, residents, players)
            if not okPantry then J.log("resident pantry failed at " .. tostring(base.id) .. ": " .. tostring(errPantry)) end
            local okMed, errMed = pcall(S.medicate, base, residents, players)
            if not okMed then J.log("resident medicine failed at " .. tostring(base.id) .. ": " .. tostring(errMed)) end
            local okCaf, errCaf = pcall(S.caffeinate, base, residents, players, hours, J.timeOfDay())
            if not okCaf then J.log("resident caffeine failed at " .. tostring(base.id) .. ": " .. tostring(errCaf)) end
            -- The quarters' containers are only the crew's with Residents_QuartersIntake on (off by default: a player
            -- marked their own house as quarters and lost every fridge and cupboard in it to supplies).
            local busy = #residents == 0 or J.opt("Residents_QuartersIntake", false) ~= true
            for _, area in ipairs(busy and {} or J.BaseAreas.areasOf(base.id)) do
                if area.role == "quarters" and someoneInside(area, players) then busy = true end
            end
            if not busy then
                local t = S.takeIn(base, site, residents)
                if t.items > 0 then
                    data.supplies[base.id] = data.supplies[base.id] + t.supplies
                    local healed = t.meds > 0 and S.heal(residents, t.meds) or 0
                    if t.guns > 0 or t.rounds > 0 then pcall(A.assign, site.id) end
                    S.metrics.items = S.metrics.items + t.items
                    S.metrics.guns = S.metrics.guns + t.guns
                    S.metrics.rounds = S.metrics.rounds + t.rounds
                    S.metrics.supplies = S.metrics.supplies + t.supplies
                    S.metrics.healed = S.metrics.healed + healed
                    -- (keyed, J.keyed: the faction window words it in the player's language)
                    data.recent[base.id] = { J.keyed("IGUI_ALJ_Residents_StoresTookIn", t.items, math.floor(t.supplies), t.guns, t.rounds, t.melee),
                        healed > 0 and J.keyed("IGUI_ALJ_Residents_StoresHealed", healed) or "" }
                    J.log(string.format("residents: base %s '%s' %s", base.id, base.name, J.shown(data.recent[base.id])))
                    J.emit("residentSupplies", { baseId = base.id, siteId = site.id, supplies = t.supplies, guns = t.guns, rounds = t.rounds })
                end
            end
        end
        local okRead, errRead = pcall(S.readStores, base, hours)   -- every base: the faction window shows what its stores hold
        if not okRead then J.log("resident store count failed at " .. tostring(base.id) .. ": " .. tostring(errRead)) end
    end
end

-- Once a game day (as soon as the quarters are loaded that day): anyone over capacity
-- (beds, Base_MaxResidents) leaves, the last to arrive first. Beds only on a count that had every quarters area loaded
-- whole just now: not on a provisional count (the least an area can hold, from the part of it seen so far), not on saved
-- counts while nothing is loaded, not on a total with a quarters area never counted (R.beds says whole only when every
-- area was counted whole: an area adds nothing till then, so the total is short, never a reason to send anyone away), and
-- not on a whole count kept for one area while another is counted now (a bed carried
-- from the room counted now into the one kept was in neither). Until then only Base_MaxResidents holds (it needs nothing
-- loaded), and the beds are tried again next tick. counted: { beds, whole } from R.beds this tick (else it counts now).
function S.checkCapacity(base, hours, counted)
    local data = S.data()
    local day = math.floor(hours / 24)
    if data.capacityDay[base.id] == day then return nil end
    local cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12
    if J.bedRule() == "needed" then
        local beds = tonumber(base.bedsOverride)
        if beds == nil then
            local n, whole
            if type(counted) == "table" then
                n, whole = counted.beds, counted.whole
            else
                local total, _, _, allWhole = R.countBeds(base.id)
                n, whole = total, allWhole
            end
            if n == nil or whole ~= true then
                local over = R.headcount(base.id) - cap
                if over > 0 then return R.evict(base, over) end
                return nil   -- try again next tick
            end
            beds = n
        end
        cap = math.min(cap, beds)
    end
    data.capacityDay[base.id] = day
    local over = R.headcount(base.id) - cap
    if over > 0 then return R.evict(base, over) end
    return 0
end

function S.addSupplies(baseId, amount)
    local data = S.data()
    data.supplies[baseId] = math.max(0, (tonumber(data.supplies[baseId]) or 0) + (tonumber(amount) or 0))
    if data.supplies[baseId] > 0 then R.data().hungrySince[baseId] = nil end
end

-- Out of food: hungry after hungryDays, gone after leaveDays. Returns "fed" | "hungry" | "left".
function S.hunger(base, hours)
    local data, rdata = S.data(), R.data()
    if (tonumber(data.supplies[base.id]) or 0) > 0 then rdata.hungrySince[base.id] = nil return "fed" end
    local since = tonumber(rdata.hungrySince[base.id])
    if since == nil then rdata.hungrySince[base.id] = hours return "fed" end
    local days = (hours - since) / 24
    if days >= S.leaveDays then
        R.leave(base, "hungry", nil)
        return "left"
    end
    if days >= S.hungryDays then return "hungry" end
    return "fed"
end

function S.summary(baseId)
    local data = S.data()
    return J.t("IGUI_ALJ_Residents_StoresSummary", math.floor(tonumber(data.supplies[baseId]) or 0)) .. (data.recent[baseId] and J.t("IGUI_ALJ_Residents_StoresLast", J.shown(data.recent[baseId])) or "")
end

-- Spread the ten-minute stores/quarters pass across successive game minutes. Each base remains
-- on a ten-game-minute cadence; only the timing of the work is staggered.
S.tickSchedule = S.tickSchedule or { last = {}, cursor = nil }
S.tickSchedule.last = S.tickSchedule.last or {}
if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() or ModData == nil then return end
        local bases = {}
        for _, base in pairs(J.BaseAreas.data().bases) do bases[#bases + 1] = base end
        table.sort(bases, function(a, b) return tostring(a.id) < tostring(b.id) end)
        local count = #bases
        if count == 0 then S.tickSchedule.cursor = 0; return end
        local hours = J.worldHours()
        local minute = math.floor((tonumber(hours) or 0) * 60 + 0.0001)
        local playersSnapshot, playersReady = nil, false
        local budget = math.max(1, math.ceil(count / 10))
        if S.tickSchedule.cursor == nil then S.tickSchedule.cursor = math.floor(count / 2) end
        local start = (S.tickSchedule.cursor % count) + 1
        local done = 0
        for offset = 0, count - 1 do
            local index = (start + offset - 1) % count + 1
            local base = bases[index]
            local last = S.tickSchedule.last[base.id]
            if last == nil or minute - last >= 10 then
                if not playersReady then
                    playersSnapshot = playerTiles()
                    playersReady = true
                end
                local ok, err = pcall(S.tick, hours, base, playersSnapshot)
                if ok then S.tickSchedule.last[base.id] = minute
                else J.log("resident stores tick failed at " .. tostring(base.id) .. ": " .. tostring(err)) end
                S.tickSchedule.cursor = index
                done = done + 1
                if done >= budget then break end
            end
        end
    end)
end

return S
