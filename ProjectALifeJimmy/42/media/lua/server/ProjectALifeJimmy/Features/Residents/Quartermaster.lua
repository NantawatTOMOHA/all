-- The quartermaster (docs/jobs-plan.md J8): what you put in the base's drop box (a store kind no item is of,
-- StoreKinds.lua) goes into the marked store of its kind (StoreKinds.of), and rotten food goes to the base's compost bin
-- (a vanilla composter marked Compost bin; IsoCompost turns it into compost while it's loaded). Rotten food in the drop
-- box goes straight to the bin, and rotten food in the Food stores (the pantry leaves it) is taken there too. What fits no
-- marked store, or no store with room, stays in the box. Real items moved on the server between loaded containers, with
-- the same rule as the stores (Stores.lua storeContainers): never with a player within 3 tiles of either container.
-- Paid for by Work hours on the 10-minute tick, as the other jobs (Manage.lua doWork): count things a batch of the job's
-- hours; hours that find nothing to move, or no container they may touch, aren't banked.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/StoreKinds"
local J = ProjectALifeJimmy
local R = J.Residents
local K = J.StoreKinds

local Q = R.quartermaster or {}
R.quartermaster = Q
Q.metrics = Q.metrics or { sorted = 0, composted = 0, kept = 0, busy = 0 }

local function B() return J.BaseAreas end
local function S() return R.stores end
local function sameTile(a, b)
    return type(a) == "table" and type(b) == "table" and a.x == b.x and a.y == b.y and (a.z or 0) == (b.z or 0)
end
local function server() return type(isServer) == "function" and isServer() == true end

local function items(inventory)
    local okItems, list = J.call(inventory, "getItems")
    local _, size = J.call(okItems and list or nil, "size")
    return list, tonumber(size) or 0
end

-- Rotten food (Food:isRotten; anything else isn't).
function Q.rotten(item)
    local _, rotten = J.call(item, "isRotten")
    return rotten == true
end

-- Room for the item in the container by weight. A container that doesn't say its capacity takes it (AddItem doesn't ask).
function Q.room(inventory, item)
    local _, capacity = J.call(inventory, "getCapacity")
    capacity = tonumber(capacity)
    if capacity == nil or capacity <= 0 then return true end
    local _, used = J.call(inventory, "getCapacityWeight")
    local _, weight = J.call(item, "getUnequippedWeight")
    return capacity - (tonumber(used) or 0) >= (tonumber(weight) or 0)
end

-- Does the container take the item by the game's own rule (ItemContainer:isItemAllowed: a composter takes compostable
-- food, some containers take one kind of thing only)? A container that can't say takes it.
function Q.allowed(inventory, item)
    local ok, yes = J.call(inventory, "isItemAllowed", item)
    return not ok or yes ~= false
end

-- An appliance or a bin (a fridge, an oven, a microwave: Manage.lua's applianceWords), not a place to put things away.
local function appliance(inventory)
    local M = R.manage
    return M ~= nil and type(M.isAppliance) == "function" and M.isAppliance(inventory) == true
end

-- The container of the list that takes the item: allowed (Q.allowed) and room for it, the first that isn't an appliance,
-- else the first appliance that takes it (Manage.backTo's preference). bins: the list is the compost bin's composters,
-- which are appliances by name and are what's wanted. nil: none.
function Q.into(list, item, bins)
    local fallback
    for _, inventory in ipairs(list or {}) do
        if Q.allowed(inventory, item) and Q.room(inventory, item) then
            if bins or not appliance(inventory) then return inventory end
            fallback = fallback or inventory
        end
    end
    return fallback
end

-- One item from one container to another, synced as the stores' own moves are (Manage.lua remove / putAway). Nothing
-- happens when the item doesn't leave the first container; when it doesn't end up in the second (item:getContainer), it
-- is put back. So it is never in two containers, nor in none. Returns true when it moved.
function Q.move(from, item, to)
    if from == to then return false end
    local okRemove = J.call(from, "Remove", item)
    local _, still = J.call(from, "contains", item)
    if not okRemove or still == true then return false end
    if server() and type(sendRemoveItemFromContainer) == "function" then pcall(sendRemoveItemFromContainer, from, item) end
    J.call(to, "AddItem", item)
    local _, holder = J.call(item, "getContainer")
    if holder == to then
        if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, to, item) end
        return true
    end
    J.call(to, "Remove", item)
    J.call(from, "AddItem", item)
    if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, from, item) end
    return false
end

-- Is this store tile one the quartermaster sorts into? Not the drop box's, and never a drop box or a compost bin (they
-- hold no other kind: StoreKinds.alone; checked here too for a base marked before that rule).
local function sortsInto(st, box)
    if sameTile(st, box) then return false end
    for k, on in pairs(type(st.kinds) == "table" and st.kinds or {}) do
        if on and K.alone[k] then return false end
    end
    return true
end

-- The containers of the base's marked stores of kind that may be touched now (loaded, no player within 3 tiles), never
-- the drop box's or the compost bin's tile.
function Q.storesOf(base, kind, box, players)
    local out = {}
    for _, st in ipairs(B().storesOf(base, kind)) do
        if sortsInto(st, box) then
            for _, inventory in ipairs(S().storeContainers(st, players) or {}) do out[#out + 1] = inventory end
        end
    end
    return out
end

-- The compost bin's composter containers that may be touched now ({} without one).
function Q.bins(base, players)
    local out = {}
    local st = B().storesOf(base, "compost")[1]
    if st == nil then return out end
    for _, inventory in ipairs(S().storeContainers(st, players) or {}) do
        local _, t = J.call(inventory, "getType")
        if t == "composter" then out[#out + 1] = inventory end
    end
    return out
end

-- Up to budget things moved out of the drop box (box: its store tile; from: its containers) into their stores, rotten
-- food to the bins first. Returns moved, composted, kept (left in the box).
local function sortBox(base, box, from, bins, budget, players)
    local dest, moved, composted, kept = {}, 0, 0, 0
    for _, inventory in ipairs(from) do
        local list, size = items(inventory)
        for i = size - 1, 0, -1 do
            if moved >= budget then break end
            local item = list:get(i)
            local to, toBin = nil, false
            if #bins > 0 and Q.rotten(item) then
                to = Q.into(bins, item, true)
                toBin = to ~= nil
            end
            if to == nil then
                local kind = K.of(item)
                if K.routed(kind) then
                    if dest[kind] == nil then dest[kind] = Q.storesOf(base, kind, box, players) end
                    to = Q.into(dest[kind], item, false)
                end
            end
            if to ~= nil and to ~= inventory and Q.move(inventory, item, to) then
                moved = moved + 1
                if toBin then composted = composted + 1 end
            else
                kept = kept + 1
            end
        end
    end
    return moved, composted, kept
end

-- Rotten food out of the Food stores (each by its own 3-tile rule; never the drop box's or the bin's tile) into the bins,
-- up to budget. Returns how many.
local function sweepFood(base, box, bins, budget, players)
    local n = 0
    for _, st in ipairs(B().storesOf(base, "food")) do
        if sortsInto(st, box) then
            for _, inventory in ipairs(n < budget and S().storeContainers(st, players) or {}) do
                local list, size = items(inventory)
                for i = size - 1, 0, -1 do
                    if n >= budget then break end
                    local item = list:get(i)
                    if K.of(item) == "food" and Q.rotten(item) then
                        local to = Q.into(bins, item, true)
                        if to ~= nil and to ~= inventory and Q.move(inventory, item, to) then n = n + 1 end
                    end
                end
            end
        end
    end
    return n
end

-- Up to budget things moved: out of the drop box into their stores (rotten food to the bin), then rotten food out of the
-- Food stores to the bin. Each container by its own 3-tile rule: a player at the drop box doesn't stop the Food stores'
-- sweep. players: tiles of the players ({ x, y }; Stores.lua's, when nil). Returns moved, composted, and why the drop box
-- couldn't be sorted (nil, "no_dropbox", "busy": unloaded or a player near it).
function Q.sort(base, budget, players)
    budget = math.max(0, math.floor(tonumber(budget) or 0))
    players = players or S().playerTiles()
    local box = B().storesOf(base, "dropbox")[1]
    if box == nil then return 0, 0, "no_dropbox" end
    local from = S().storeContainers(box, players)
    local bins = Q.bins(base, players)
    local moved, composted, kept, why = 0, 0, 0, nil
    if from == nil then
        Q.metrics.busy = Q.metrics.busy + 1
        why = "busy"
    else
        moved, composted, kept = sortBox(base, box, from, bins, budget, players)
    end
    if #bins > 0 and moved < budget then
        local swept = sweepFood(base, box, bins, budget - moved, players)
        moved, composted = moved + swept, composted + swept
    end
    Q.metrics.sorted = Q.metrics.sorted + moved - composted
    Q.metrics.composted = Q.metrics.composted + composted
    Q.metrics.kept = kept
    if moved > 0 then
        J.log(string.format("residents: the quartermaster at %s '%s' put away %d thing(s) (%d to compost), %d left in the drop box",
            tostring(base.id), tostring(base.name), moved - composted, composted, kept))
    end
    return moved, composted, why
end

-- The job's work on done hours (Manage.lua doWork): a batch of job.count things for each job.hours. Hours used are the
-- batches the things moved took; when the box ran out, or nothing could be touched, what's left isn't banked beyond one
-- batch (a full pile's rule). Returns the hours left.
function Q.work(base, job, done, players)
    done = tonumber(done) or 0
    local batches = math.floor(done / job.hours)
    if batches <= 0 then return done end
    local budget = batches * job.count
    local moved = Q.sort(base, budget, players)
    if moved > 0 then done = done - math.ceil(moved / job.count) * job.hours end
    if moved < budget then done = math.min(done, job.hours) end
    return math.max(0, done)
end

return Q
