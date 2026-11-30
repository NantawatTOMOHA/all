-- The farmer (docs/jobs-plan.md J6, docs/jobs.md §3.1 and §5.2): tends the player's own crops in the base's grounds and
-- main buildings through vanilla's farming system (SFarmingSystem, only where it runs: single player and the server).
-- Paid for by Work hours on the 10-minute tick, as the other jobs (Manage.lua doWork): job.count plants a batch of
-- job.hours, a plant tended once a pass, in vanilla's order of what loses a crop: ripe plants harvested first (a crop that
-- doesn't grow back only once it has its seed, at fullGrown, so the player's seed line goes on), then thirsty plants watered up to
-- what they need (waterNeeded) and never past their limit (waterNeededMax), then weedy plots weeded (vanilla's weeds double a
-- plant's thirst and bring pests), then pests and mildew treated. Water and cures
-- are numbers on the plant (vanilla's SPlantGlobalObject calls, which need no loaded square), so they happen off screen
-- too; a harvest changes the plot's sprite, so it waits while a player is within Fa.near tiles of it. The harvest is our
-- copy of vanilla's SFarmingSystem:harvest (that one gives the crop to a player): into the Food store while it's loaded
-- and nobody is by it, else kept in base.cropBank with the hour it was picked and put in later, aged by the hours it
-- waited, so a kept crop rots on the same clock as one in a crate. Weeding is on-screen work (vanilla's hasWeeds is only
-- found again where the square is loaded): only on a loaded square, with nobody within Fa.near tiles unless the farmer is at
-- that plot; what vanilla's removal leaves (a tree, a bush, vines) marks the plot as needing the player (base.weedsLeft),
-- said on the card and not tried again until it's clear. A shift with nothing to tend goes to the job's
-- fallback (branches), else its hours aren't banked beyond one batch. The farmer's station (Stations.lua) is beside one
-- plant with a task, the work its act shows (Fa.taskOf: water, harvest by the crop's height, cure, tend): while they stand
-- there that plant is tended first in the pass, its harvest too with a player near (they see who picks it), and other
-- farmers leave it to them; once it needs nothing the station moves on to the next.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Services/AnimalPens"
local J = ProjectALifeJimmy
local R = J.Residents
local K = J.StoreKinds

local Fa = R.farmer or {}
R.farmer = Fa
Fa.skill = 3            -- the farming level a resident works at (docs/jobs.md decision 9A)
Fa.near = 10            -- no harvest with a player within this many tiles of the plot (the plot's sprite changes)
Fa.cureAt = 10          -- a pest or mildew level treated from here (vanilla: under 10 does a plant no harm)
Fa.perUse = 10          -- water a use of vanilla's plant:water adds
Fa.waterMax = 100       -- vanilla's cap, and the limit of a plant with no waterNeededMax
Fa.indexHours = 1       -- the plant index is found again after this, or at once when the base's areas change
Fa.bankMax = 200        -- crops kept for an out-of-reach Food store, at most; past it ripe crops are left on the plant
Fa.bankResume = 20      -- ... until the bank is this many under the cap again (no harvest on and off at the cap)
Fa.capped = Fa.capped or {}   -- baseId -> true: the crop bank reached the cap and hasn't come down by Fa.bankResume yet
Fa.reach = 2           -- tiles from their station's stand at which a farmer is at it (their plant tended first)
Fa.areaRoles = { grounds = true, main = true }
-- A harvest's task by the crop's height (vanilla's props.harvestPosition, ISHarvestPlantAction's LootPosition; Low when unset)
Fa.harvestTasks = { Low = "harvest", Mid = "harvest_mid", High = "harvest_high" }
Fa.pests = { { lvl = "mildewLvl", cure = "cureMildew" }, { lvl = "aphidLvl", cure = "cureAphids" },
    { lvl = "fliesLvl", cure = "cureFlies" }, { lvl = "slugsLvl", cure = "cureSlugs" } }
Fa.index = Fa.index or {}     -- baseId -> { sig, at, plants = { { x, y, z } } }
Fa.claims = Fa.claims or {}   -- "x,y,z" -> { uid, h }: one farmer to a plant a tick
Fa.metrics = Fa.metrics or { watered = 0, cured = 0, harvested = 0, crops = 0, banked = 0, flushed = 0, held = 0, scans = 0 }
Fa.metrics.weeded, Fa.metrics.weedsLeft = Fa.metrics.weeded or 0, Fa.metrics.weedsLeft or 0

local function B() return J.BaseAreas end
local function S() return R.stores end
local function M() return R.manage end
local function server() return type(isServer) == "function" and isServer() == true end
local function key(t) return t.x .. "," .. t.y .. "," .. (t.z or 0) end

-- A method of a plant (a Lua table: SPlantGlobalObject) called safely. Returns ok, result.
local function call(p, name, ...)
    if type(p) ~= "table" or type(p[name]) ~= "function" then return false end
    return pcall(p[name], p, ...)
end

-- Vanilla's farming system, or nil where it doesn't run (an MP client) or hasn't started.
function Fa.system()
    if type(isClient) == "function" and isClient() then return nil end
    local cls = SFarmingSystem
    return type(cls) == "table" and cls.instance or nil
end

-- ---------------------------------------------------------------- the plant index
local function areasOf(base)
    local out = {}
    for _, a in ipairs(B().areasOf(base.id)) do if Fa.areaRoles[a.role] then out[#out + 1] = a end end
    return out
end

local function sigOf(areas)
    local parts = {}
    for _, a in ipairs(areas) do parts[#parts + 1] = table.concat({ tostring(a.id), a.x1, a.y1, a.x2, a.y2 }, ":") end
    return table.concat(parts, ";")
end

local function inside(areas, x, y)
    for _, a in ipairs(areas) do
        if x >= a.x1 and x <= a.x2 and y >= a.y1 and y <= a.y2 then return true end
    end
    return false
end

local function chunkSize()
    local n = type(getChunkSizeInSquares) == "function" and tonumber((getChunkSizeInSquares())) or nil
    return (n ~= nil and n > 0) and n or 8
end

-- The plants inside the base's grounds and main areas, from the farming system's chunks those areas touch
-- (GlobalObjectSystem:getObjectsInChunk works with the chunk unloaded; no world-wide scan). A scan is a job read
-- Fa.scanChunks chunks at a time (Fa.scanStep): a 400 x 400 base touches 2500 chunks, three Java calls each, too many for
-- one tick; a base of the old size (80 a side, about 120 chunks) is still read in one go.
Fa.scanChunks = 400
function Fa.scanJob(base, sys)
    local areas = areasOf(base)
    local job = { areas = areas, sig = sigOf(areas), chunks = {}, i = 1, out = {} }
    local size, seen = chunkSize(), {}
    for _, a in ipairs(areas) do
        for wx = math.floor(a.x1 / size), math.floor(a.x2 / size) do
            for wy = math.floor(a.y1 / size), math.floor(a.y2 / size) do
                local ck = wx .. "," .. wy
                if not seen[ck] then seen[ck] = true job.chunks[#job.chunks + 1] = { wx, wy } end
            end
        end
    end
    return job
end

-- Read up to Fa.scanChunks more of the job's chunks; true once all are read (job.out holds the plants).
function Fa.scanStep(job, sys)
    local system = sys and sys.system or nil
    if system == nil or #job.areas == 0 then job.i = #job.chunks + 1 return true end
    local last = math.min(#job.chunks, job.i + Fa.scanChunks - 1)
    for k = job.i, last do
        local wx, wy = job.chunks[k][1], job.chunks[k][2]
        local okList, list = J.call(system, "getObjectsInChunk", wx, wy)
        local _, n = J.call(okList and list or nil, "size")
        for i = 0, (tonumber((n)) or 0) - 1 do
            local _, go = J.call(list, "get", i)
            local _, x = J.call(go, "getX")
            local _, y = J.call(go, "getY")
            local _, z = J.call(go, "getZ")
            x, y, z = tonumber((x)), tonumber((y)), tonumber((z)) or 0
            if x ~= nil and y ~= nil and inside(job.areas, x, y) then job.out[#job.out + 1] = { x = x, y = y, z = z } end
        end
        if okList and list ~= nil then J.call(system, "finishedWithList", list) end
    end
    job.i = last + 1
    if job.i > #job.chunks then
        Fa.metrics.scans = Fa.metrics.scans + 1
        return true
    end
    return false
end

-- The whole scan at once (tests, debug): { { x, y, z } }, the areas' signature.
function Fa.scan(base, sys)
    local job = Fa.scanJob(base, sys)
    while not Fa.scanStep(job, sys) do end
    return job.out, job.sig
end

-- The base's plant tiles, found again every Fa.indexHours or when its areas change. While a scan spread over calls is
-- under way, the last index stands (the plants found so far when there's none, or the areas changed).
function Fa.plants(base, sys, nowH)
    nowH = nowH or J.worldHours()
    local idx = Fa.index[base.id]
    local sig = sigOf(areasOf(base))
    if idx == nil or idx.sig ~= sig or nowH - idx.at >= Fa.indexHours or nowH < idx.at then
        local job = idx and idx.job
        if job == nil or job.sig ~= sig then job = Fa.scanJob(base, sys) end
        if Fa.scanStep(job, sys) then
            idx = { sig = sig, at = nowH, plants = job.out }
        elseif idx == nil or idx.sig ~= sig then
            idx = { sig = "", at = nowH, plants = job.out, job = job }
        else
            idx.job = job
        end
        Fa.index[base.id] = idx
    end
    return idx.plants
end

-- The plant (vanilla's Lua object) on a tile, or nil.
function Fa.plantAt(sys, x, y, z)
    if sys == nil or type(sys.getLuaObjectAt) ~= "function" then return nil end
    local ok, p = pcall(sys.getLuaObjectAt, sys, x, y, z or 0)
    return ok and type(p) == "table" and p or nil
end

-- ---------------------------------------------------------------- what a plant needs
function Fa.props(p)
    local conf = farming_vegetableconf
    local props = type(conf) == "table" and type(conf.props) == "table" and p ~= nil and conf.props[p.typeOfSeed] or nil
    return type(props) == "table" and props or nil
end

function Fa.alive(p)
    local ok, yes = call(p, "isAlive")
    return ok and yes == true
end

-- Ready to pick: vanilla's canHarvest (true from harvestLevel on), and for a crop that doesn't grow back, its seed too
-- (vanilla sets hasSeed only at fullGrown; picked before, it gives no seed and the player's seed line ends). fullGrown
-- lasts rotTime before the next growth step rots it, and the farmer picks it on the first pass in that time.
function Fa.ripe(p)
    local ok, yes = call(p, "canHarvest")
    local props = Fa.props(p)
    return ok and yes == true and props ~= nil and (props.growBack ~= nil or p.hasSeed == true)
end

-- Uses of vanilla's water (Fa.perUse each) that bring a growing plant up to waterNeeded without passing waterNeededMax
-- (vanilla slows growth on either side: farming_vegetableconf.grow's calcWater both ways). 0: none needed, or none fits.
function Fa.waterUses(p)
    if type(p) ~= "table" or p.state ~= "seeded" or not Fa.alive(p) then return 0 end
    local lvl, need = tonumber(p.waterLvl), tonumber(p.waterNeeded)
    if lvl == nil or need == nil or lvl >= need then return 0 end
    local max = math.min(tonumber(p.waterNeededMax) or Fa.waterMax, Fa.waterMax)
    local uses = math.ceil((need - lvl) / Fa.perUse)
    while uses > 0 and lvl + uses * Fa.perUse > max do uses = uses - 1 end
    return uses
end

-- Pests and mildew at or over Fa.cureAt: { { lvl, cure, uses } }.
function Fa.ailments(p)
    local out = {}
    if type(p) ~= "table" or not Fa.alive(p) then return out end
    for _, pest in ipairs(Fa.pests) do
        local lvl = tonumber(p[pest.lvl])
        if lvl ~= nil and lvl >= Fa.cureAt then
            out[#out + 1] = { lvl = pest.lvl, cure = pest.cure, uses = math.ceil(lvl / (10 + Fa.skill)) }   -- (vanilla kills 10 + skill a use)
        end
    end
    return out
end

-- Weedy (vanilla's hasWeeds, found where the square is loaded), growing (seeded: a bare ploughed bed isn't tended) and not
-- a plot left for the player (left: base.weedsLeft, "x,y,z" -> true: weeded once and still weedy, a tree, a bush or vines).
function Fa.weedy(p, left)
    if type(p) ~= "table" or p.hasWeeds ~= true or p.state ~= "seeded" or not Fa.alive(p) then return false end
    local x, y = tonumber(p.x), tonumber(p.y)
    if x == nil or y == nil then return false end
    return not (type(left) == "table" and left[key({ x = x, y = y, z = tonumber(p.z) or 0 })] == true)
end

-- The work a plant needs now, in the pass's order, as the farmer's station task: "harvest" / "harvest_mid" / "harvest_high"
-- (ripe, by the crop's height; not with the crop bank full, when it stays on the plant), "water" (not with noWater: no
-- can), "weed" (Fa.weedy, left: base.weedsLeft), "cure"; nil when it needs nothing (or is gone).
function Fa.taskOf(p, noWater, bankFull, left)
    if type(p) ~= "table" or not Fa.alive(p) then return nil end
    if Fa.ripe(p) and not bankFull then
        local props = Fa.props(p)
        return Fa.harvestTasks[props and props.harvestPosition or "Low"] or "harvest"
    end
    if not noWater and Fa.waterUses(p) > 0 then return "water" end
    if Fa.weedy(p, left) then return "weed" end
    if #Fa.ailments(p) > 0 then return "cure" end
    return nil
end

-- No watering can for the farmer (record, or their uid): tools from the stores on (Residents_JobTools) and none held for
-- the job. Water isn't a task then.
function Fa.noCan(record)
    local T = R.tools
    if T == nil or T.tagOf("farmer") == nil then return false end
    if type(record) ~= "table" then
        local reg = ProjectALife and ProjectALife.ActorRegistry or nil
        record = reg ~= nil and type(reg.read) == "function" and record ~= nil and reg.read(record) or nil
    end
    local held = T.held(record)
    return not (held ~= nil and held.job == "farmer")
end

-- ---------------------------------------------------------------- the work on a plant
-- Water up to what it needs. Returns the level before, after (nil: nothing done).
function Fa.water(p)
    local uses = Fa.waterUses(p)
    if uses <= 0 then return nil end
    local before = p.waterLvl
    if not call(p, "water", nil, uses) then return nil end
    return before, p.waterLvl
end

-- Every pest or mildew at Fa.cureAt or more treated (vanilla's cure calls, no spray: the resident's own). Returns how many.
function Fa.cure(p)
    local n = 0
    for _, a in ipairs(Fa.ailments(p)) do
        if call(p, a.cure, nil, a.uses, Fa.skill) then n = n + 1 end
    end
    return n
end

-- The loaded square of a plant tile, or nil (weeding is on-screen work: vanilla finds hasWeeds only where it's loaded).
function Fa.squareAt(t)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, sq = J.call(cell, "getGridSquare", t.x, t.y, t.z or 0)
    return sq
end

local function propsOf(o)
    local _, sprite = J.call(o, "getSprite")
    local _, props = J.call(sprite, "getProperties")
    return sprite, props
end

local function flag(props, name)
    local f = IsoFlagType ~= nil and IsoFlagType[name] or nil
    if f == nil or props == nil then return false end
    local _, yes = J.call(props, "has", f)
    return yes == true
end

local function named(props, name)
    local _, yes = J.call(props, "has", name)
    return yes == true
end

-- What vanilla's removeTallGrass takes off a square (SFarmingSystem.lua:562-574): canBeRemoved, vegitation that isn't a tree,
-- the blends_grassoverlays tiles.
local function grassLike(o)
    local sprite, props = propsOf(o)
    if sprite == nil or props == nil then return false end
    if flag(props, "canBeRemoved") then return true end
    if flag(props, "vegitation") then
        local _, kind = J.call(o, "getType")
        if IsoObjectType == nil or kind ~= IsoObjectType.tree then return true end
    end
    local _, name = J.call(sprite, "getName")
    return type(name) == "string" and name:sub(1, 20) == "blends_grassoverlays"
end

-- A sprite a player can pick up (IsMoveAble, MoveType: ornamental hedges, bushes and flowers placed as decor): left alone.
local function movable(o)
    local _, props = propsOf(o)
    return props ~= nil and (named(props, "IsMoveAble") or named(props, "MoveType"))
end

local function vines(o)
    local _, attached = J.call(o, "getAttachedAnimSprite")
    local _, n = J.call(attached, "size")
    for i = 0, (tonumber((n)) or 0) - 1 do
        local _, sprite = J.call(attached, "get", i)
        local _, parent = J.call(sprite, "getParentSprite")
        local _, name = J.call(parent, "getName")
        if type(name) == "string" and name:sub(1, 12) == "f_wallvines_" then return true end
    end
    return false
end

local function objectsOf(sq)
    local out = {}
    local _, list = J.call(sq, "getObjects")
    local _, n = J.call(list, "size")
    for i = 0, (tonumber((n)) or 0) - 1 do
        local _, o = J.call(list, "get", i)
        if o ~= nil then out[#out + 1] = o end
    end
    return out
end

-- What weeding won't take off a loaded square that keeps vanilla's hasWeeds true: a tree, a bush (canBeCut, what
-- ISRemovePlantCursor finds), wall vines (f_wallvines_), grass-like decor a player can pick up. false: nothing of it.
function Fa.leftover(sq)
    local _, tree = J.call(sq, "HasTree")
    if tree == true then return true end
    for _, o in ipairs(objectsOf(sq)) do
        local _, props = propsOf(o)
        if flag(props, "canBeCut") or vines(o) or (grassLike(o) and movable(o)) then return true end
    end
    return false
end

-- Weeds pulled the vanilla way (ISPlowAction / ISShovelAction): what SFarmingSystem:removeTallGrass(sq) takes (grass and
-- non-tree vegetation), with its test, but never a sprite a player can pick up (decor would be destroyed with nothing
-- back), each removed by transmitRemoveItemFromSquare (clients see it go); then sq:removeGrass() for the grass on its
-- floor, which changes only the machine it runs on, so the server tells every client as ISScything does (the 'square'
-- 'removeGrass' server command, client/ServerCommands.lua). Then hasWeeds found again by vanilla's SFarmingSystem:hasWeeds,
-- which also counts a tree, a bush (canBeCut), wall vines and the decor left: what this leaves. Should that call fail the
-- plot is taken as clear (not tried again every pass). Returns removed (anything came off), still (still weedy); nil when
-- it couldn't.
function Fa.weed(sys, p, sq)
    if sys == nil or sq == nil or type(p) ~= "table" then return nil end
    local list = objectsOf(sq)
    local removed = false
    for i = #list, 1, -1 do
        local o = list[i]
        if grassLike(o) and not movable(o) and J.call(sq, "transmitRemoveItemFromSquare", o) then removed = true end
    end
    local _, grass = J.call(sq, "removeGrass")
    if grass == true and server() and type(sendServerCommand) == "function" then
        pcall(sendServerCommand, "square", "removeGrass", { x = p.x, y = p.y, z = p.z or 0 })
    end
    local okW, still = call(sys, "hasWeeds", sq)
    p.hasWeeds = okW and still == true
    call(p, "saveData")
    return removed or grass == true, p.hasWeeds
end

-- Our copy of vanilla's SFarmingSystem:harvest with no player: the crop's count by vanilla's getVegetablesNumber at
-- Fa.skill, its produce, extra produce and seeds, then the plant to its next state (growBack, else harvested). Returns
-- { { t = fullType, n } } or nil when it couldn't.
function Fa.harvest(sys, p)
    local props = Fa.props(p)
    if props == nil or type(getVegetablesNumber) ~= "function" then return nil end
    local okN, n = pcall(getVegetablesNumber, props.minVeg, props.maxVeg, props.minVegAutorized, props.maxVegAutorized, p, Fa.skill)
    n = okN and math.floor(tonumber((n)) or 0) or 0
    local out = {}
    if props.vegetableName and n > 0 then out[#out + 1] = { t = props.vegetableName, n = n } end
    if props.produceExtra and n > 0 then out[#out + 1] = { t = props.produceExtra, n = n } end
    if p.hasSeed and props.seedName then
        out[#out + 1] = { t = props.seedName, n = math.max(math.floor(n * (props.seedPerVeg or 0.5)), 1) }
    end
    p.hasVegetable = false
    p.hasSeed = false
    if props.growBack then
        p.nbOfGrow = props.growBack
        p.fertilizer = 0
        call(sys, "growPlant", p, nil, true)
        local conf = farming_vegetableconf
        local okS, sprite = false, nil
        if type(conf) == "table" and type(conf.getSpriteName) == "function" then okS, sprite = pcall(conf.getSpriteName, p) end
        if okS and sprite then call(p, "setSpriteName", sprite) end
        call(p, "saveData")
    else
        call(p, "harvestThis")
    end
    return out
end

-- ---------------------------------------------------------------- the crop's way to the Food store
-- A store tile of kind that is also a kind held alone on its container (a drop box, a compost bin: StoreKinds.alone) holds
-- nothing of kind: Manage.lua jobOk counts the same tiles, so the farmer runs only where a crop has somewhere to go.
function Fa.usableStore(st, kind)
    for k, on in pairs(type(st) == "table" and type(st.kinds) == "table" and st.kinds or {}) do
        if on and k ~= kind and K.alone and K.alone[k] then return false end
    end
    return true
end
local function aloneTile(st) return not Fa.usableStore(st, "food") end

-- The Food stores' containers that may be touched now (loaded, no player within 3 tiles: Stores.lua's rule), never a
-- drop box's or compost bin's tile.
function Fa.foodContainers(base, players)
    local out = {}
    for _, st in ipairs(B().storesOf(base, "food")) do
        if not aloneTile(st) then
            for _, inventory in ipairs(S().storeContainers(st, players) or {}) do out[#out + 1] = inventory end
        end
    end
    return out
end

local function full(inventory)
    local _, capacity = J.call(inventory, "getCapacity")
    capacity = tonumber((capacity))
    if capacity == nil or capacity <= 0 then return false end
    local _, used = J.call(inventory, "getCapacityWeight")
    return (tonumber((used)) or 0) > capacity
end

-- Food that waited ageH hours comes out that much older (Food:setAge, in days).
local function age(item, ageH)
    if (tonumber(ageH) or 0) <= 0 or not J.isa(item, "Food") then return end
    local _, a = J.call(item, "getAge")
    J.call(item, "setAge", (tonumber((a)) or 0) + ageH / 24)
end

-- One item of fullType into the first container with room for it, aged ageH hours, sent to clients (spike T4's way:
-- AddItem, then sendAddItemToContainer). Returns the item, or nil.
function Fa.put(list, fullType, ageH)
    for _, inventory in ipairs(list) do
        local ok, item = J.call(inventory, "AddItem", fullType)
        if ok and item ~= nil then
            if full(inventory) then
                J.call(inventory, "Remove", item)
            else
                age(item, ageH)
                if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
                return item
            end
        end
    end
    return nil
end

local function bank(base, fullType, n, nowH)
    if n <= 0 then return end
    base.cropBank = type(base.cropBank) == "table" and base.cropBank or {}
    local last = base.cropBank[#base.cropBank]
    if last ~= nil and last.t == fullType and last.at == nowH then last.n = last.n + n
    else base.cropBank[#base.cropBank + 1] = { t = fullType, n = n, at = nowH } end
end

-- Is the crop bank full: true from Fa.bankMax until it is back under Fa.bankMax - Fa.bankResume.
function Fa.bankFull(base)
    local n = Fa.banked(base)
    if n >= Fa.bankMax then Fa.capped[base.id] = true
    elseif n < Fa.bankMax - Fa.bankResume then Fa.capped[base.id] = nil end
    return Fa.capped[base.id] == true
end

-- How many crops are kept for the Food store.
function Fa.banked(base)
    local n = 0
    for _, e in ipairs(type(base.cropBank) == "table" and base.cropBank or {}) do n = n + (tonumber(e.n) or 0) end
    return n
end

-- A harvest into the Food store, the rest kept for it. Returns stored, banked.
function Fa.store(base, crop, players, nowH)
    local list = Fa.foodContainers(base, players)
    local stored, banked = 0, 0
    for _, c in ipairs(crop) do
        local put = 0
        while put < c.n and #list > 0 and Fa.put(list, c.t, 0) ~= nil do put = put + 1 end
        stored = stored + put
        bank(base, c.t, c.n - put, nowH)
        banked = banked + c.n - put
    end
    return stored, banked
end

-- Kept crops into the Food store once it can be touched, each aged by the hours it waited. Returns how many went in.
function Fa.flush(base, players, nowH)
    if type(base.cropBank) ~= "table" or #base.cropBank == 0 then return 0 end
    nowH = nowH or J.worldHours()
    local list = Fa.foodContainers(base, players or S().playerTiles())
    if #list == 0 then return 0 end
    local left, n, oldest = {}, 0, 0
    for _, e in ipairs(base.cropBank) do
        local ageH = math.max(0, nowH - (tonumber(e.at) or nowH))
        local put = 0
        while put < (tonumber(e.n) or 0) and Fa.put(list, e.t, ageH) ~= nil do put = put + 1 end
        if put > 0 then oldest = math.max(oldest, ageH) end
        n = n + put
        if put < (tonumber(e.n) or 0) then left[#left + 1] = { t = e.t, n = e.n - put, at = e.at } end
    end
    base.cropBank = #left > 0 and left or nil
    if n > 0 then
        Fa.metrics.flushed = Fa.metrics.flushed + n
        J.log(string.format("residents: farmer at %s '%s' put %d kept crop(s) into the Food store (aged up to %.1f h), %d still kept",
            tostring(base.id), tostring(base.name), n, oldest, #left))
    end
    return n
end

-- ---------------------------------------------------------------- a farmer's pass
local function nearPlayer(t, players)
    for _, p in ipairs(players or {}) do
        if math.abs(math.floor(p.x) - t.x) <= Fa.near and math.abs(math.floor(p.y) - t.y) <= Fa.near then return true end
    end
    return false
end

local function claimable(t, uid, nowH)
    local c = Fa.claims[key(t)]
    return c == nil or c.h ~= nowH or c.uid == uid
end

local function claim(t, uid, nowH) Fa.claims[key(t)] = { uid = uid, h = nowH } end

-- Is the farmer at their station's plot (st: the station; record: theirs): working there now (their live work block on the
-- station's stand) and standing within Fa.reach tiles of the stand on its floor, by their live body where it's loaded.
function Fa.atPlot(st, record)
    if type(st) ~= "table" or type(st.stand) ~= "table" or type(record) ~= "table" or type(record.memory) ~= "table" then return false end
    local day = record.memory.jimmyDay
    if type(day) ~= "table" or day.act ~= "work" or type(day.spot) ~= "table" or tonumber(day.spot.x) == nil or tonumber(day.spot.y) == nil then return false end
    local sz = math.floor(tonumber(st.stand.z) or 0)
    if math.floor(day.spot.x) ~= st.stand.x or math.floor(day.spot.y) ~= st.stand.y or math.floor(tonumber(day.spot.z) or 0) ~= sz then return false end
    if type(R.livePosition) ~= "function" then return false end
    local x, y, z = R.livePosition(record)
    if x == nil or y == nil or math.floor(tonumber(z) or 0) ~= sz then return false end
    return math.abs(math.floor(x) - st.stand.x) <= Fa.reach and math.abs(math.floor(y) - st.stand.y) <= Fa.reach
end

-- The farmers' station plants (Stations.lua): this farmer's own when they're at it (Fa.atPlot; record: theirs), its key or
-- nil, and the keys of the plants held for another farmer (or for them, still walking there): each for St.plantHours after
-- the station was picked (st.pickedH), and after that only while its farmer is at it. A plant whose farmer never comes is
-- tended by the normal pass then.
function Fa.stationPlants(base, uid, nowH, record)
    local St = R.stations
    local by = St and St.by and St.by[base.id] or nil
    local own, kept = nil, {}
    local reg = ProjectALife and ProjectALife.ActorRegistry or nil
    local grace = St and St.plantHours or 0.5
    for u, st in pairs(by or {}) do
        if St.kinds[st.job] == "crops" and type(st.face) == "table" and type(st.stand) == "table" then
            local k = key({ x = math.floor(st.face.x), y = math.floor(st.face.y), z = math.floor(tonumber(st.face.z) or 0) })
            local rec = u == uid and record or nil
            if rec == nil and reg ~= nil and type(reg.read) == "function" then rec = reg.read(u) end
            local there = Fa.atPlot(st, rec)
            if u == uid and there then
                own = k
            elseif uid ~= nil and (there or (tonumber(nowH) or 0) < (tonumber(st.pickedH) or -math.huge) + grace) then
                kept[k] = true
            end
        end
    end
    return own, kept
end

local function crops(list)
    local parts = {}
    for _, c in ipairs(list) do parts[#parts + 1] = tostring(c.t) .. " x" .. tostring(c.n) end
    return table.concat(parts, ", ")
end

-- Up to budget plants tended at the base, harvests first, then the thirsty (weeded and treated too when weedy or ill),
-- then the weedy (treated too), then the ill; each plant is one of the budget whatever it gets. Weeding only on a loaded
-- square with no player within Fa.near tiles, unless it's the farmer's own plot (Fa.atPlot); a plot still weedy after it
-- is marked in base.weedsLeft (counted once, then left to the player until vanilla finds it clear). The plant at the farmer's station goes before all of them while they stand
-- there (its harvest even with a player near), and the plants held for a farmer (Fa.stationPlants) are left, counted as
-- held when they need work. ctx: { uid, name, players, nowH, record (theirs: where they are, their block), noWater (no watering can: watering skipped, the rest as ever) }. Returns a summary: used
-- (plants tended), todo (what needed work, harvests held back not counted), held (ripe plots left: a player near, or the
-- crop bank full; weedy plots a player is near), watered, weeded, weedsLeft (marked this pass), cured, harvested, crops,
-- stored, banked.
function Fa.tend(base, budget, ctx)
    ctx = ctx or {}
    local out = { used = 0, todo = 0, held = 0, watered = 0, weeded = 0, weedsLeft = 0, cured = 0, harvested = 0, crops = 0, stored = 0, banked = 0 }
    local sys = Fa.system()
    budget = math.max(0, math.floor(tonumber(budget) or 0))
    if sys == nil then return out end
    local nowH = ctx.nowH or J.worldHours()
    for k, c in pairs(Fa.claims) do if c.h ~= nowH then Fa.claims[k] = nil end end   -- (a claim lasts its tick)
    local players = ctx.players or S().playerTiles()
    local name = ctx.name or tostring(ctx.uid)
    local ripe, thirsty, weedy, sick = {}, {}, {}, {}
    local bankFull = Fa.bankFull(base)
    local own, kept = Fa.stationPlants(base, ctx.uid, nowH, ctx.record)
    local left = type(base.weedsLeft) == "table" and base.weedsLeft or {}
    local seen = {}
    for _, t in ipairs(Fa.plants(base, sys, nowH)) do
        local k = key(t)
        seen[k] = true
        local p = claimable(t, ctx.uid, nowH) and Fa.plantAt(sys, t.x, t.y, t.z) or nil
        if p ~= nil and left[k] and (p.hasWeeds ~= true or p.state ~= "seeded" or not Fa.alive(p)) then left[k] = nil end   -- (cleared, or gone)
        if p ~= nil and left[k] then
            -- (loaded: what we won't remove gone, a bush cut, the plot is weeded again; grass back alone would keep it marked)
            local sqLeft = Fa.squareAt(t)
            if sqLeft ~= nil and not Fa.leftover(sqLeft) then left[k] = nil end
        end
        if p ~= nil and kept[k] then
            -- (held for a farmer on the way: work waiting, not "nothing to tend")
            if Fa.taskOf(p, ctx.noWater, bankFull, left) ~= nil then out.held = out.held + 1 end
        elseif p ~= nil then
            local first = k == own   -- (their station's plant, they at it: before the rest)
            local function add(list, e) if first then table.insert(list, 1, e) else list[#list + 1] = e end end
            local sq = Fa.weedy(p, left) and Fa.squareAt(t) or nil   -- (unloaded: no weeding, and nothing held for it)
            local canWeed = sq ~= nil and (first or not nearPlayer(t, players))
            local e = { t = t, p = p, first = first, sq = canWeed and sq or nil }
            if Fa.ripe(p) then
                if bankFull or (nearPlayer(t, players) and not first) then out.held = out.held + 1 else add(ripe, e) end
            elseif not ctx.noWater and Fa.waterUses(p) > 0 then
                add(thirsty, e)
            elseif canWeed then
                add(weedy, e)
            elseif #Fa.ailments(p) > 0 then
                add(sick, e)
            elseif sq ~= nil then
                out.held = out.held + 1   -- (weeds a player stands by: waiting for them to walk off)
            end
        end
    end
    local gone = {}
    for k in pairs(left) do if not seen[k] then gone[#gone + 1] = k end end   -- (a plot gone from the base)
    for _, k in ipairs(gone) do left[k] = nil end
    out.todo = #ripe + #thirsty + #weedy + #sick
    Fa.metrics.held = Fa.metrics.held + out.held
    local where = tostring(base.id)
    local function pick(e)
        if Fa.banked(base) >= Fa.bankMax then out.held = out.held + 1 return false end   -- (filled by this pass: the rest stay on the plant)
        local crop = Fa.harvest(sys, e.p)
        if crop ~= nil then
            local n = 0
            for _, c in ipairs(crop) do n = n + c.n end
            local stored, banked = Fa.store(base, crop, players, nowH)
            out.used, out.harvested, out.crops = out.used + 1, out.harvested + 1, out.crops + n
            out.stored, out.banked = out.stored + stored, out.banked + banked
            claim(e.t, ctx.uid, nowH)
            J.log(string.format("residents: farmer %s harvested the %s at %s (%s): %d item(s) (%s), %d into the Food store, %d kept for it",
                name, tostring(e.p.typeOfSeed), key(e.t), where, n, crops(crop), stored, banked))
        end
        return true
    end
    local function treat(e)
        local n = Fa.cure(e.p)
        if n > 0 then
            out.cured = out.cured + 1
            J.log(string.format("residents: farmer %s treated the %s at %s (%s): %d pest(s) or mildew", name, tostring(e.p.typeOfSeed), key(e.t), where, n))
        end
        return n > 0
    end
    -- (true: weeded, or tried and left for the player; either is work done on the plant)
    local function pull(e)
        if e.sq == nil then return false end
        local removed, still = Fa.weed(sys, e.p, e.sq)
        if removed == nil then return false end
        if removed then
            out.weeded = out.weeded + 1
            J.log(string.format("residents: farmer %s weeded the %s at %s (%s)", name, tostring(e.p.typeOfSeed), key(e.t), where))
        end
        if still then
            left[key(e.t)] = true
            out.weedsLeft = out.weedsLeft + 1
            J.log(string.format("residents: farmer %s left the %s at %s (%s) weedy: a tree, a bush or vines there need clearing by the player",
                name, tostring(e.p.typeOfSeed), key(e.t), where))
        end
        return true
    end
    local function pour(e)
        local need, max = e.p.waterNeeded, e.p.waterNeededMax or Fa.waterMax
        local before, after = Fa.water(e.p)
        if before ~= nil then
            out.watered = out.watered + 1
            J.log(string.format("residents: farmer %s watered the %s at %s (%s): water %s -> %s (needs %s, max %s)",
                name, tostring(e.p.typeOfSeed), key(e.t), where, tostring(before), tostring(after), tostring(need), tostring(max)))
        end
        local pulled = pull(e)
        local cured = treat(e)
        if before ~= nil or pulled or cured then
            out.used = out.used + 1
            claim(e.t, ctx.uid, nowH)
        end
        return true
    end
    local function clear(e)
        local pulled = pull(e)
        if treat(e) or pulled then
            out.used = out.used + 1
            claim(e.t, ctx.uid, nowH)
        end
        return true
    end
    local function spray(e)
        if treat(e) then
            out.used = out.used + 1
            claim(e.t, ctx.uid, nowH)
        end
        return true
    end
    -- (the station's plant first, whatever it needs; then each list in its order)
    local lists = { { ripe, pick }, { thirsty, pour }, { weedy, clear }, { sick, spray } }
    for _, l in ipairs(lists) do
        if l[1][1] ~= nil and l[1][1].first and budget > 0 then l[2](l[1][1]) l[1][1].done = true end
    end
    for _, l in ipairs(lists) do
        for _, e in ipairs(l[1]) do
            if out.used >= budget then break end
            if not e.done and not l[2](e) then break end
        end
    end
    Fa.metrics.watered = Fa.metrics.watered + out.watered
    Fa.metrics.cured = Fa.metrics.cured + out.cured
    Fa.metrics.weeded = Fa.metrics.weeded + out.weeded
    Fa.metrics.weedsLeft = Fa.metrics.weedsLeft + out.weedsLeft
    Fa.metrics.harvested = Fa.metrics.harvested + out.harvested
    Fa.metrics.crops = Fa.metrics.crops + out.crops
    Fa.metrics.banked = Fa.metrics.banked + out.banked
    base.weedsLeft = not J.isEmpty(left) and left or nil
    if out.harvested > 0 then
        J.emit("cropsHarvested", { baseId = base.id, uid = ctx.uid, name = ctx.newsName or name, crops = out.crops, banked = out.banked })
    end
    return out
end

-- The job's work on done hours (Manage.lua doWork): job.count plants for each job.hours. Hours used are the batches the
-- plants tended took. Nothing to tend at all: the hours go to the job's fallback (job.fallback, while it can run at the
-- base), else at most one batch's hours are kept, as when the plants needing work are all done or held back by a player.
-- ctx: { uid, name, players, nowH, containers, pile (the materials store's, for the fallback), noWater }. Returns the hours left,
-- items the fallback made, and why for the card ("nothing_to_tend", "nothing_to_tend_fallback") or nil; a plot left for the
-- player (base.weedsLeft) says "needs_clearing" in place of nothing or nothing to tend (the card has one line, and that one
-- asks something of the player).
function Fa.work(base, job, done, ctx)
    ctx = ctx or {}
    done = tonumber(done) or 0
    local batches = math.floor(done / job.hours + 1e-9)
    local clearing = type(base.weedsLeft) == "table" and not J.isEmpty(base.weedsLeft)
    if batches <= 0 then return done, 0, clearing and "needs_clearing" or nil end   -- (the card's line stays between paid ticks)
    local budget = batches * job.count
    local r = Fa.tend(base, budget, ctx)
    if r.used > 0 then done = done - math.ceil(r.used / job.count) * job.hours end
    local made, why = 0, nil
    if r.used < budget then
        local Mg = M()
        local fb = job.fallback and Mg and Mg.jobs[job.fallback] or nil
        if r.todo == 0 and r.held == 0 then
            if fb ~= nil and Mg.jobOk(base, job.fallback) == true and type(Mg.makeBatches) == "function" and ctx.pile ~= nil then
                local n
                done, n = Mg.makeBatches(base, ctx.containers, ctx.pile, fb, done)
                made = n * (fb.count or 1)
                why = "nothing_to_tend_fallback"
            else
                done = math.min(done, job.hours)
                why = "nothing_to_tend"
            end
        else
            done = math.min(done, job.hours)
        end
    end
    if type(base.weedsLeft) == "table" and not J.isEmpty(base.weedsLeft) then why = "needs_clearing" end
    return math.max(0, done), made, why
end

-- ---------------------------------------------------------------- the station (Stations.lua)
-- A plant for a farmer to stand beside, and its task (Fa.taskOf; "tend" for one that needs nothing): a live one on a
-- loaded square, not faced by another farmer (taken: key -> tile), one that needs work first, chosen by the uid and the
-- hour among them (it moves on with the station's hours). noWater: no can, so thirst isn't work; avoid: a plant tile they
-- left undone (never reached), not picked again this time. Never a plant in an animal pen (J.AnimalPens). spotFor(t): the
-- tile to stand on beside plant t, or nil; given, only a plant with one is picked: from the uid's pick on through the
-- list, the needy first, then any, and its tile comes back third. nil: no plant at all has one (the whole field searched).
function Fa.stationPlant(base, uid, nowH, taken, moveHours, noWater, avoid, spotFor)
    local sys = Fa.system()
    if sys == nil then return nil end
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local busy = {}
    for _, t in pairs(taken or {}) do busy[key(t)] = true end
    if type(avoid) == "table" then busy[key({ x = math.floor(avoid.x), y = math.floor(avoid.y), z = math.floor(tonumber(avoid.z) or 0) })] = true end
    local bankFull = Fa.bankFull(base)
    local needy, any = {}, {}
    for _, t in ipairs(Fa.plants(base, sys, nowH)) do
        local p = not busy[key(t)] and Fa.plantAt(sys, t.x, t.y, t.z) or nil
        local _, sq = J.call(cell, "getGridSquare", t.x, t.y, t.z or 0)
        if p ~= nil and sq ~= nil and Fa.alive(p) and not J.AnimalPens.at(t.x, t.y, t.z or 0, 0) then
            any[#any + 1] = { t = t, task = "tend" }
            local task = Fa.taskOf(p, noWater, bankFull, base.weedsLeft)
            if task ~= nil then needy[#needy + 1] = { t = t, task = task } end
        end
    end
    local seed = tostring(uid) .. ":" .. tostring(math.floor((tonumber(nowH) or 0) / (moveHours or 1)))
    for _, list in ipairs({ needy, any }) do
        local n = #list
        local first = n > 0 and math.floor(J.hash01(seed) * n) or 0
        for i = 0, (spotFor ~= nil and n - 1 or math.min(n, 1) - 1) do
            local e = list[(first + i) % n + 1]
            local spot = nil
            if spotFor ~= nil then spot = spotFor(e.t) end
            if spotFor == nil or spot ~= nil then return e.t, e.task, spot end
        end
    end
    return nil
end

-- What the plant a station faces needs now (Fa.taskOf), "gone" when there's no live plant there any more.
function Fa.stationTask(base, face, noWater)
    local sys = Fa.system()
    local p = sys and type(face) == "table" and Fa.plantAt(sys, face.x, face.y, face.z or 0) or nil
    if p == nil or not Fa.alive(p) then return "gone" end
    return Fa.taskOf(p, noWater, Fa.bankFull(base), base.weedsLeft)
end

return Fa
