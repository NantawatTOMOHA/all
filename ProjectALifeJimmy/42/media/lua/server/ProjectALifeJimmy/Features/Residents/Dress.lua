-- Clothes from the base's Clothing store (server side, or single player): the faction window's Clothes... picker sends
-- { op = "dress", uid, location, item } (FactionPage.lua), item a full type, "none" (take it off) or "default" (what the
-- profile gives; with group = a slot or "all" instead of a location, every given slot there).
--   A full type comes out of a loaded Clothing store container (or, with every container in Quarters on, a quarters
--   container after them: Manage.kindContainers) (Remove, sent to clients on a server), its colour kept as
--   the tint and its wear (condition, wetness, blood, dirt and holes by body part) kept with it; on them the condition and
--   pattern are A-Life's when it dresses them. It's theirs in memory.jimmyResident.clothes (Residents' Clothes.lua dresses
--   them from it). What it replaces goes back into the store: only store clothes (fromStore), made again as they went
--   out (colour and wear), so a profile's own clothes can't be taken off someone and farmed and a worn jacket can't come
--   back mended. A slot that clashes with the new one (a full hat over a hat) gives its store clothes back too and goes
--   back to the profile. Clothes going back go to a marked Clothing store (a quarters container only with none: Manage.backTo).
--   Not for the dead (their store clothes stay on the body) or anyone away on a mission.
--   Clothes going back while no Clothing store container is loaded (or the base has no Clothing store) wait in
--   base.clothesBack and go in when one is (D.tick, every game minute); a change that would take the queue past
--   D.backMax is refused instead. A resident who leaves (Server.lua free()) gives theirs back the same way (D.release).
-- Person rows get wear (what they wear now: A-Life's plan with the given clothes) and clothes (the given slots).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Manage"
require "ProjectALifeJimmy/Features/Residents/Clothes"
require "ProjectALifeJimmy/Services/ClothingSlots"
require "ProjectALifeJimmy/Services/StoreKinds"
local J = ProjectALifeJimmy
local R = J.Residents
local S, K = J.ClothingSlots, J.StoreKinds

local D = { backMax = 40, metrics = { dressed = 0, returned = 0 } }
R.dress = D

local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- An item's wear, to make it again as it was: { c = condition, w = wetness, p = "part:blood:dirt:hole;..." (body parts
-- with any), or nil when it has none of it to keep.
function D.wearOf(item)
    local wear = {}
    local _, c = J.call(item, "getCondition")
    local _, max = J.call(item, "getConditionMax")
    if tonumber(c) and not (tonumber(max) and c >= max) then wear.c = math.floor(c) end
    local _, w = J.call(item, "getWetness")
    if tonumber(w) and w > 0 then wear.w = math.floor(w * 100 + 0.5) / 100 end
    local _, visual = J.call(item, "getVisual")
    local parts = {}
    local _, maxPart = J.call(BloodBodyPartType ~= nil and BloodBodyPartType.MAX or nil, "index")
    for i = 0, (visual ~= nil and tonumber(maxPart) or 0) - 1 do
        local part = BloodBodyPartType.FromIndex(i)
        local _, b = J.call(visual, "getBlood", part)
        local _, d = J.call(visual, "getDirt", part)
        local _, h = J.call(visual, "getHole", part)
        b, d, h = tonumber(b) or 0, tonumber(d) or 0, (tonumber(h) or 0) > 0 and 1 or 0
        if b > 0 or d > 0 or h > 0 then parts[#parts + 1] = string.format("%d:%.2f:%.2f:%d", i, b, d, h) end
    end
    if #parts > 0 then wear.p = table.concat(parts, ";") end
    if J.isEmpty(wear) then return nil end
    return wear
end

-- Put a kept wear (D.wearOf) back on a new item.
function D.applyWear(item, wear)
    if type(wear) ~= "table" or item == nil then return end
    if tonumber(wear.c) then J.call(item, "setCondition", math.floor(wear.c)) end
    if tonumber(wear.w) then J.call(item, "setWetness", wear.w) end
    local _, visual = J.call(item, "getVisual")
    if visual == nil or type(wear.p) ~= "string" or BloodBodyPartType == nil then return end
    for i, b, d, h in string.gmatch(wear.p, "(%d+):([%d%.]+):([%d%.]+):(%d)") do
        local part = BloodBodyPartType.FromIndex(tonumber(i))
        if part ~= nil then
            if tonumber(b) > 0 then J.call(visual, "setBlood", part, tonumber(b)) end
            if tonumber(d) > 0 then J.call(visual, "setDirt", part, tonumber(d)) end
            if h == "1" then J.call(visual, "setHole", part) end
        end
    end
end

-- A store item of this type for this location, out of the containers (marked Clothing stores first, then the quarters'
-- with every container in Quarters on: Manage.kindContainers): true, its tint, its wear and the container it was in;
-- false when there is none.
local function takeOut(containers, fullType, loc)
    for _, inventory in ipairs(containers or {}) do
        local okItems, items = J.call(inventory, "getItems")
        local _, size = J.call(okItems and items or nil, "size")
        for i = (tonumber(size) or 0) - 1, 0, -1 do
            local item = items:get(i)
            local _, t = J.call(item, "getFullType")
            if t == fullType and K.of(item) == "clothing" and S.ofItem(item) == loc then
                local tint, wear = S.tintOf(item), D.wearOf(item)
                R.manage.removeItem(inventory, item)
                return true, tint, wear, inventory
            end
        end
    end
    return false
end

-- One piece of clothing ({ t, tint, wear }) into the stores (Manage.backTo: a marked Clothing store first, a quarters
-- container only when the base has none), coloured and worn as it was; false when it can't go in.
function D.putBack(containers, piece)
    local inventory = R.manage.backTo(containers)
    if inventory == nil or type(piece) ~= "table" or type(piece.t) ~= "string" then return false end
    local ok, item = J.call(inventory, "AddItem", piece.t)
    if not ok or item == nil then return false end
    if piece.tint ~= nil then S.paint(item, piece.tint) end
    D.applyWear(item, piece.wear)
    if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
        pcall(sendAddItemToContainer, inventory, item)
    end
    D.metrics.returned = D.metrics.returned + 1
    return true
end

-- Store clothes going back: into a loaded Clothing store container, else waiting on the base (base.clothesBack, at most
-- cap pieces; D.set checks first, so only a container refusing an item loses one). Returns how many were lost.
local function giveBack(base, containers, pieces, cap)
    local lost = 0
    for _, piece in ipairs(pieces) do
        if not D.putBack(containers, piece) then
            base.clothesBack = type(base.clothesBack) == "table" and base.clothesBack or {}
            if #base.clothesBack < (cap or D.backMax) then
                base.clothesBack[#base.clothesBack + 1] = { t = piece.t, tint = piece.tint, wear = piece.wear }
            else
                lost = lost + 1
            end
        end
    end
    if lost > 0 then J.log(string.format("residents: %d store clothes lost going back to base %s (its queue is full)", lost, tostring(base.id))) end
    return lost
end

-- The location keys of a slot ("all": every slot) among what they were given.
local function givenIn(clothes, group)
    local out = {}
    for loc in pairs(type(clothes) == "table" and clothes or {}) do
        if group == "all" or S.groupOf(loc) == group then out[#out + 1] = loc end
    end
    return out
end

-- The change to their clothes table (memory.jimmyResident.clothes, made if missing): returns the store clothes that come
-- off ({ t, tint, wear } each). item: a full type (with its tint and wear), "none" or "default"; locs: the locations it
-- applies to.
function D.change(resident, locs, item, tint, wear)
    resident.clothes = type(resident.clothes) == "table" and resident.clothes or {}
    local clothes, back = resident.clothes, {}
    local function free(loc)
        local v = clothes[loc]
        if type(v) == "table" and v.fromStore == true and type(v.t) == "string" then back[#back + 1] = { t = v.t, tint = v.tint, wear = v.wear, lent = v.lent } end
        clothes[loc] = nil
    end
    for _, loc in ipairs(locs) do
        free(loc)
        if item == "none" then clothes[loc] = { none = true }
        elseif item ~= "default" then
            local where = S.whereOfType(item)
            local clashing = {}
            for other, v in pairs(clothes) do
                if type(v) == "table" and type(v.t) == "string" and S.clash(where or loc, (S.whereOfType(v.t)) or other) then clashing[#clashing + 1] = other end
            end
            for _, other in ipairs(clashing) do free(other) end
            clothes[loc] = { t = item, tint = tint, wear = wear, fromStore = true }
        end
    end
    if J.isEmpty(clothes) then resident.clothes = nil end
    return back
end

-- The faction window's pick for uid: see the header. Returns true, or nil and why.
function D.set(player, args)
    if type(args) ~= "table" then return nil, "unavailable" end
    local record, base, why = R.manage.managed(player, args.uid)
    if record == nil then return nil, why end
    if record.lifecycle == "dead" or type(record.memory.jimmyMission) == "table" then return nil, "busy" end
    local item = args.item
    if type(item) ~= "string" or item == "" then return nil, "clothes_bad_slot" end
    local locs
    if item == "default" and args.group ~= nil then
        locs = givenIn(R.residentOf(record).clothes, args.group)
        if #locs == 0 then return true end
    else
        local loc = S.key(args.location)
        if S.groupOf(loc) == nil then return nil, "clothes_bad_slot" end
        locs = { loc }
    end
    local containers = R.manage.kindContainers(base, "clothing", true)
    local tint, wear, from
    if item ~= "none" and item ~= "default" then
        if containers == nil then return nil, "no_clothing_store" end
        if #containers == 0 then return nil, "clothes_store_unloaded" end
    end
    if R.manage.backTo(containers) == nil then
        -- (what comes off waits on the base: refused rather than past the queue's cap)
        local trial = { clothes = {} }
        for loc, v in pairs(R.residentOf(record).clothes or {}) do trial.clothes[loc] = v end
        local queued = type(base.clothesBack) == "table" and #base.clothesBack or 0
        if queued + #D.change(trial, locs, item) > D.backMax then return nil, containers == nil and "no_clothing_store" or "clothes_store_unloaded" end
    end
    if item ~= "none" and item ~= "default" then
        local found
        found, tint, wear, from = takeOut(containers, item, locs[1])
        if not found then return nil, "clothes_not_in_store" end
    end
    local back
    local reg = actors()
    local written = reg and reg.update(record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        if type(r.memory.jimmyResident) ~= "table" then return end
        back = D.change(r.memory.jimmyResident, locs, item, tint, wear)
    end) ~= nil
    if not written or back == nil then
        if from ~= nil then D.putBack({ from }, { t = item, tint = tint, wear = wear }) end   -- (where it came from)
        return nil, "moving"
    end
    giveBack(base, containers, back)
    D.metrics.dressed = D.metrics.dressed + 1
    J.log(string.format("residents: %s's clothes: %s %s (%d back to the store)", tostring(record.uid), table.concat(locs, ","), item, #back))
    return true
end

-- A resident leaving (Server.lua free(), before memory.jimmyResident goes): their store clothes back to their base's
-- Clothing store, or waiting on the base (no cap: at most a person's slots each). Not for the dead: theirs stay on the
-- body. Returns how many pieces.
function D.release(record)
    local resident = R.residentOf(record)
    if resident == nil or record.lifecycle == "dead" or type(resident.clothes) ~= "table" then return 0 end
    local base = B().base(resident.baseId)
    if base == nil then return 0 end
    local back = {}
    for _, v in pairs(resident.clothes) do
        if type(v) == "table" and v.fromStore == true and type(v.t) == "string" then back[#back + 1] = { t = v.t, tint = v.tint, wear = v.wear } end
    end
    if #back == 0 then return 0 end
    giveBack(base, R.manage.kindContainers(base, "clothing", true), back, math.huge)
    J.log(string.format("residents: %s left, %d store clothes back to base %s", tostring(record.uid), #back, tostring(base.id)))
    return #back
end

-- Where clothes waiting for a Clothing store go when the base has none any more (unmarked, every container in Quarters
-- switched off, or no container left there): the first loaded container of any store of the base (not the drop box, the
-- compost bin or the trader's stall), else of its quarters
-- (not an appliance: Manage.backTo), never thrown away. A list for D.putBack, or nil while none is loaded. Tried every
-- strandedEveryHours, not every minute (it may look through the quarters).
D.strandedEveryHours = 1 / 6
D.strandedAt = D.strandedAt or {}
function D.strandedContainers(base)
    local whole = K.whole
    for _, st in ipairs(B().storesOf(base)) do
        -- (never a store only of kinds no item is of: the drop box would sort them on, the compost bin and the trader's
        -- stall aren't for keeping things in)
        local keeps = false
        for k, on in pairs(st.kinds or {}) do if on and not whole[k] then keeps = true end end
        local list = keeps and R.stores.tileContainers(st.x, st.y, st.z or 0) or nil
        if list ~= nil and list[1] ~= nil then return { list[1] } end
    end
    local found, where = R.manage.lootContainers(base)
    if found == nil or found[1] == nil then return nil end
    if where ~= "quarters" then return { found[1] } end
    local list = { marked = 0 }
    for i, inventory in ipairs(found) do list[i] = inventory end
    return list
end

-- Every game minute: clothes waiting to go back go into a loaded Clothing store container (with no Clothing store any
-- more, D.strandedContainers).
function D.tick(hours)
    local n = 0
    hours = tonumber(hours) or J.worldHours()
    for _, base in pairs(B().data().bases) do
        if type(base.clothesBack) == "table" and #base.clothesBack > 0 then
            local containers = R.manage.kindContainers(base, "clothing", true)
            -- (no store of the kind: none marked and the quarters off, or on with no container there)
            if containers == nil or (#containers == 0 and not R.stores.hasStore(base, "clothing")) then
                local last = D.strandedAt[base.id]
                containers = nil
                if last == nil or hours - last >= D.strandedEveryHours or hours < last then
                    D.strandedAt[base.id] = hours
                    containers = D.strandedContainers(base)
                end
            end
            if R.manage.backTo(containers) ~= nil then
                local left = {}
                for _, piece in ipairs(base.clothesBack) do
                    if D.putBack(containers, piece) then n = n + 1 else left[#left + 1] = piece end
                end
                base.clothesBack = #left > 0 and left or nil
            end
        end
    end
    return n
end

-- ---------------------------------------------------------------- clothes lent for a trip (Equip, HandGifts/Equip.lua)
-- A piece a player lends a resident from the Equip window is worn like store clothes (fromStore, so a pick from the
-- faction window or their leaving puts it in the Clothing store rather than losing it) and marked lent = the lender's key.
-- The event "equipClothes" { op, record, key, item (give), loc and t (off), pieces (back), into (the lender's inventory) }:
--   give  the item's slot (ClothingSlots.ofItem) wears it, its colour and wear kept; what it replaces goes back: a piece
--         this lender lent into ctx.into, store clothes to the store. ctx.done, ctx.loc.
--   off     inside the write that ends the lend (Equip's E.takeBack, ctx.record: the record being written): the slot back
--           to what the profile gives, when it still holds this lender's piece of ctx.t and the piece has somewhere to go
--           (ctx.into, else their base; neither: ctx.busy). ctx.done, ctx.pieces (what came off). Nothing is made here: the write may still be refused, and then the piece is still theirs.
--   back    once that write is in: ctx.pieces made again into ctx.into (the lender's inventory) as they are, or with
--           no ctx.into into the base's Clothing store (or its queue: giveBack). ctx.done.
--   dressed the shell dressed again now (Clothes.lua C.dressNow), so the piece is off them at once.
-- Not for the dead or anyone away on a trip (their clothes are a snapshot then). An escort is no trip: they walk with the
-- player, on the map, and what they wear can change. A refusal that may pass later (away) sets ctx.busy: the lend stays
-- theirs and can be taken back after.

-- One piece ({ t, tint, wear }) made again into an inventory, coloured and worn as it was. The item, or nil.
function D.toInventory(inventory, piece)
    if inventory == nil or type(piece) ~= "table" or type(piece.t) ~= "string" then return nil end
    local ok, item = J.call(inventory, "AddItem", piece.t)
    if not ok or item == nil then return nil end
    if piece.tint ~= nil then S.paint(item, piece.tint) end
    D.applyWear(item, piece.wear)
    if type(isServer) == "function" and isServer() and type(sendAddItemToContainer) == "function" then
        pcall(sendAddItemToContainer, inventory, item)
    end
    return item
end

-- Pieces coming off: ones this lender lent into their inventory (when there is one), the rest to the base's store.
local function lentBack(base, pieces, key, into)
    local store = {}
    for _, piece in ipairs(pieces) do
        if piece.lent ~= nil and into ~= nil and J.sameSide(piece.lent, key) and D.toInventory(into, piece) ~= nil then
            D.metrics.returned = D.metrics.returned + 1
        else
            store[#store + 1] = piece
        end
    end
    if #store > 0 then giveBack(base, R.manage.kindContainers(base, "clothing", true), store, math.huge) end
end

function D.equip(ctx)
    if type(ctx) ~= "table" or ctx.op ~= "give" or type(ctx.record) ~= "table" or not J.enabled("residents") then return false end
    local reg = actors()
    local record = reg and reg.read(ctx.record.uid)
    local resident = R.residentOf(record)
    if resident == nil or record.lifecycle == "dead" then return false end
    local mission = record.memory.jimmyMission
    if type(mission) == "table" and mission.kind ~= "escort" then ctx.busy = true return false end
    local base = B().base(resident.baseId)
    if base == nil then return false end
    local loc = S.ofItem(ctx.item)
    local _, t = J.call(ctx.item, "getFullType")
    if loc == nil or type(t) ~= "string" then return false end
    local tint, wear = S.tintOf(ctx.item), D.wearOf(ctx.item)
    local back
    local written = reg.update(record.uid, record.revision, function(r)
        if type(r.memory.jimmyResident) ~= "table" then return end
        back = D.change(r.memory.jimmyResident, { loc }, t, tint, wear)
        r.memory.jimmyResident.clothes[loc].lent = ctx.key
    end) ~= nil
    if not written or back == nil then return false end
    lentBack(base, back, ctx.key, ctx.into)
    ctx.done, ctx.loc = true, loc
    J.log(string.format("residents: %s wears a %s lent by %s", tostring(record.uid), t, tostring(ctx.key)))
    return true
end

-- The take side of "equipClothes" (see above): ctx.op "off", "back" or "dressed".
function D.equipBack(ctx)
    if type(ctx) ~= "table" or not J.enabled("residents") then return false end
    if ctx.op == "dressed" then
        if ctx.uid ~= nil and R.clothes and type(R.clothes.dressNow) == "function" then pcall(R.clothes.dressNow, ctx.uid) end
        return true
    end
    local record = ctx.record
    local resident = R.residentOf(record)
    if resident == nil then return false end
    if ctx.op == "off" then
        if record.lifecycle == "dead" then return false end
        local mission = record.memory.jimmyMission
        if type(mission) == "table" and mission.kind ~= "escort" then ctx.busy = true return false end
        local loc = S.key(ctx.loc)
        local v = type(resident.clothes) == "table" and resident.clothes[loc] or nil
        -- (changed since: the store's now, gone, or another lend's piece in that slot)
        if type(v) ~= "table" or v.lent == nil or not J.sameSide(v.lent, ctx.key) then return false end
        if ctx.t ~= nil and v.t ~= ctx.t then return false end
        -- (nowhere for it to go: no lender's inventory and no base. It stays on them, and lent, rather than vanish)
        if ctx.into == nil and B().base(resident.baseId) == nil then ctx.busy = true return false end
        ctx.pieces = D.change(resident, { loc }, "default")
        ctx.done = true
        return true
    end
    if ctx.op ~= "back" or type(ctx.pieces) ~= "table" then return false end
    local base = B().base(resident.baseId)
    if base == nil and ctx.into == nil then return false end
    if base == nil then
        for _, piece in ipairs(ctx.pieces) do
            if D.toInventory(ctx.into, piece) ~= nil then D.metrics.returned = D.metrics.returned + 1 end
        end
    else
        lentBack(base, ctx.pieces, ctx.key, ctx.into)
    end
    ctx.done = true
    return true
end
J.on("equipClothes", D.equip)
J.on("equipClothes", D.equipBack)

-- ---------------------------------------------------------------- the faction report
-- A person row's clothes: clothes = { [loc] = full type | "none" } (the given slots) and, not when light (the pulse keeps
-- the full report's: FactionWindow W.pulseKeep), wear = { { t, loc, g, store } } (what they wear now: A-Life's plan with
-- the given clothes).
function D.personRow(row, record, light)
    local resident = R.residentOf(record)
    if resident == nil then return row end
    if type(resident.clothes) == "table" then
        row.clothes = {}
        for loc, v in pairs(resident.clothes) do
            if type(v) == "table" then row.clothes[loc] = v.none == true and "none" or v.t end
        end
    end
    local hydrator = ProjectALife and ProjectALife.ProfileHydrator
    if light or hydrator == nil or type(hydrator.plan) ~= "function" then return row end
    local ok, plan = pcall(hydrator.plan, record)
    if not ok or type(plan) ~= "table" or type(plan.clothing) ~= "table" then return row end
    row.wear = {}
    for _, entry in ipairs(plan.clothing) do
        local _, key = S.whereOfType(entry.itemType)
        local g = S.groupOf(key)
        if g ~= nil then row.wear[#row.wear + 1] = { t = entry.itemType, loc = key, g = g, store = entry.jimmyStore == true or nil } end
    end
    return row
end

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if not J.enabled("residents") or not J.isAuthority() then return end
        local ok, err = pcall(D.tick)
        if not ok then J.log("residents: clothes back to the store failed: " .. tostring(err)) end
    end)
end

return D
