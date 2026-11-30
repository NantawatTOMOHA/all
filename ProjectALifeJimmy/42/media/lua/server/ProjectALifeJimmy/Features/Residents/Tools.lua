-- Tools from the stores (docs/jobs-plan.md J4). A job with a tool (job.tool: an ItemTag name, an axe's CHOP_TREE, a saw's
-- SAW) only works while its worker holds one: on a Work shift the server takes the first fitting tool with any wear left
-- out of the base's Tools stores and keeps it in their memory (memory.jimmyTool = { type, condition, job }: our own
-- record, not A-Life's captureItem, which repairs what it saves), worn on the saved state as they work, and puts it back
-- in a Tools store when the work is over (the shift, a job change, a mission, death), broken or not. While the store
-- isn't loaded the return waits in base.toolReturns. The item never goes to the client running the NPC: the work act
-- shows a prop of the same type (day.tool, WorkActs.lua).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local T = R.tools or {}
R.tools = T
T.swingsPerHour = 20   -- a worker's swings in an hour of work, each a wear roll (vanilla: one roll a swing)
T.wearScale = 2        -- vanilla's chopping odds: 1 in ConditionLowerChance x 2 a swing
T.defaultLowerChance = 10   -- an item with no ConditionLowerChance
-- Tools with no ItemTag, matched by type instead (B42 tags no watering can: Base.WateredCan is a FluidContainer item with
-- no tags), and tools that don't wear (vanilla never lowers a watering can's condition). The farmer's can is the tool only:
-- its water isn't drawn, the base's water is taken as there (docs/jobs.md decision 5A).
T.byType = { WATERING_CAN = { ["Base.WateredCan"] = true } }
T.noWear = { WATERING_CAN = true }
T.metrics = T.metrics or { taken = 0, returned = 0, queued = 0, broke = 0, missing = 0 }

local function server() return type(isServer) == "function" and isServer() == true end
local function B() return J.BaseAreas end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

-- The tag a job's tool needs (an ItemTag name), or nil for a job with none (every job, with Residents_JobTools off).
function T.tagOf(jobId)
    if not R.jobToolsOn() then return nil end
    local M = R.manage
    local job = M and jobId ~= nil and M.jobs[jobId] or nil
    return job and job.tool or nil
end

-- May this item be used for a tool of tag: it has the tag and some condition left (a tool matched by type: it is of that
-- type; one that doesn't wear has no condition to ask).
function T.fits(item, tag)
    if item == nil or tag == nil then return false end
    if T.byType[tag] ~= nil then
        local _, fullType = J.call(item, "getFullType")
        if not T.byType[tag][tostring(fullType)] then return false end
        if T.noWear[tag] then return true end
        local _, c = J.call(item, "getCondition")
        return (tonumber((c)) or 0) > 0
    end
    if ItemTag == nil then return false end
    local okTag, value = pcall(function() return ItemTag[tag] end)
    if not okTag or value == nil then return false end
    local _, has = J.call(item, "hasTag", value)
    if has ~= true then return false end
    local _, c = J.call(item, "getCondition")
    return (tonumber((c)) or 0) > 0
end

function T.held(record)
    local m = type(record) == "table" and record.memory or nil
    return type(m) == "table" and type(m.jimmyTool) == "table" and m.jimmyTool or nil
end

local function write(record, tool)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return false end
    return reg.update(record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyTool = tool or nil
    end) ~= nil
end

-- The base's Tools store containers loaded now: a list (empty when none is), and whether the base has a Tools store.
local function containers(base)
    local M = R.manage
    local list = M and M.kindContainers(base, "tools", true) or nil
    return list or {}, list ~= nil, list ~= nil and list.unloaded == true
end

-- Is a tool for job in a Tools store (for the job list's needs)? true: one fits in a loaded store; false: none fits, or no
-- Tools store; nil: can't tell (no Tools store container loaded). A job with no tool: true.
function T.inStore(base, jobId)
    local tag = T.tagOf(jobId)
    if tag == nil then return true end
    local list, has, unloaded = containers(base)
    if not has then return false end
    for _, inventory in ipairs(list) do
        local _, items = J.call(inventory, "getItems")
        local _, n = J.call(items, "size")
        for i = 0, (tonumber((n)) or 0) - 1 do
            local _, item = J.call(items, "get", i)
            if T.fits(item, tag) then return true end
        end
    end
    if #list == 0 and unloaded then return nil end
    return false
end

-- Make sure record works job with a tool: true when they hold one for it (taken out of a Tools store now if they had
-- none), else nil and why ("no_tool_store", "no_tool": none fits in the loaded stores). A tool held for another job goes
-- back first.
function T.ready(base, record, jobId)
    local tag = T.tagOf(jobId)
    if tag == nil then return true end
    local held = T.held(record)
    if held ~= nil and held.job == jobId and (T.noWear[tag] or (tonumber(held.condition) or 0) > 0) then return true end
    if held ~= nil then
        if T.giveBack(base, record) == nil then return nil, "busy" end   -- (not cleared: never overwrite a tool they still hold)
        record = (actors() and actors().read(record.uid)) or record
    end
    local list, has, unloaded = containers(base)
    if not has then
        T.metrics.missing = T.metrics.missing + 1
        return nil, "no_tool_store"
    end
    -- (off screen is bookkeeping, as the plan has it: with no Tools store container loaded nothing can be taken or looked
    -- at, so the job runs as it did before tools, rather than stopping at every base nobody is near)
    if #list == 0 and unloaded then return true, "unloaded" end
    for _, inventory in ipairs(list) do
        local _, items = J.call(inventory, "getItems")
        local _, n = J.call(items, "size")
        for i = 0, (tonumber((n)) or 0) - 1 do
            local _, item = J.call(items, "get", i)
            if T.fits(item, tag) then
                local _, fullType = J.call(item, "getFullType")
                local _, condition = J.call(item, "getCondition")
                local _, max = J.call(item, "getConditionMax")
                local _, lower = J.call(item, "getConditionLowerChance")
                local tool = { type = fullType, condition = tonumber((condition)), max = tonumber((max)), lower = tonumber((lower)), job = jobId }
                T.keep(item, tool)
                if not write(record, tool) then return nil, "busy" end
                J.call(inventory, "Remove", item)
                if server() and type(sendRemoveItemFromContainer) == "function" then pcall(sendRemoveItemFromContainer, inventory, item) end
                T.metrics.taken = T.metrics.taken + 1
                J.log(string.format("residents: %s took a %s (condition %s) out of the Tools store at %s for %s", J.nameOf(record, tostring(record.uid)),
                    tostring(fullType), tostring(condition), tostring(base.id), tostring(jobId)))
                return true
            end
        end
    end
    T.metrics.missing = T.metrics.missing + 1
    return nil, "no_tool"
end

-- A roll of 1..n (the game's ZombRand).
function T.rand(n)
    if type(ZombRand) == "function" then return ZombRand(n) + 1 end
    return math.random(n)
end

-- The tool's condition after swings uses, each a 1 in (lower x T.wearScale) chance of losing one point. rand(n): 1..n.
function T.worn(tool, swings, rand)
    rand = rand or T.rand
    local condition = tonumber(tool.condition) or 0
    local odds = math.max(1, math.floor((tonumber(tool.lower) or T.defaultLowerChance) * T.wearScale))
    for _ = 1, math.max(0, math.floor(tonumber(swings) or 0)) do
        if condition <= 0 then break end
        if rand(odds) == 1 then condition = condition - 1 end
    end
    return condition
end

-- Wear for hours of work. Returns the condition left (0: broken, the job stops until they have another).
function T.wear(record, hours, rand)
    local held = T.held(record)
    if held == nil then return nil end
    if T.noWear[T.tagOf(held.job) or ""] then return math.max(1, tonumber(held.condition) or 1) end
    local before = tonumber(held.condition) or 0
    local after = T.worn(held, (tonumber(hours) or 0) * T.swingsPerHour, rand)
    if after ~= before then
        local copy = {}
        for k, v in pairs(held) do copy[k] = v end
        copy.condition = after
        if not write(record, copy) then return before end
        if after <= 0 then
            T.metrics.broke = T.metrics.broke + 1
            J.log(string.format("residents: %s's %s broke", J.nameOf(record, tostring(record.uid)), tostring(held.type)))
        end
    end
    return after
end

-- What else of the item comes back with it: its repairs (vanilla's repair odds read them), sharpness, a name the player
-- gave it, the favourite mark.
function T.keep(item, tool)
    local _, repaired = J.call(item, "getHaveBeenRepaired")
    tool.repaired = tonumber((repaired))
    local _, sharp = J.call(item, "hasSharpness")
    if sharp == true then
        local _, v = J.call(item, "getSharpness")
        tool.sharpness = tonumber((v))
    end
    local _, custom = J.call(item, "isCustomName")
    if custom == true then
        local _, name = J.call(item, "getName")
        if type(name) == "string" then tool.name = name end
    end
    local _, fav = J.call(item, "isFavorite")
    tool.favorite = fav == true or nil
    T.keepFluid(item, tool)
    return tool
end

-- What a tool with a fluid container holds (the farmer's watering can): its main fluid's type name and amount
-- (FluidContainer:getPrimaryFluid / getPrimaryFluidAmount), so it comes back as it went. A mixture comes back as its main
-- fluid only, never more of it than there was.
function T.keepFluid(item, tool)
    local okF, fc = J.call(item, "getFluidContainer")
    if not okF or fc == nil then return end
    local _, amount = J.call(fc, "getPrimaryFluidAmount")
    amount = tonumber((amount))
    if amount == nil then
        local _, pure = J.call(fc, "isPureFluid")
        local _, all = J.call(fc, "getAmount")
        amount = (pure == true and tonumber((all))) or 0
    end
    tool.fluidAmount = math.max(0, amount)
    if tool.fluidAmount > 0 then
        local _, fluid = J.call(fc, "getPrimaryFluid")
        local _, name = J.call(fluid, "getFluidTypeString")
        tool.fluid = type(name) == "string" and name or nil
        if tool.fluid == nil then tool.fluidAmount = 0 end
    end
end

-- A FluidType by its name ("Water", "TaintedWater"), or nil.
function T.fluidType(name)
    if type(name) ~= "string" or FluidType == nil then return nil end
    local ok, ft = pcall(function() return FluidType[name] end)
    if ok and ft ~= nil then return ft end
    local okLower, byLower = pcall(function() return FluidType.FromNameLower(string.lower(name)) end)
    return okLower and byLower or nil
end

-- Its fluid back into a returned tool: emptied (a new item may come with some), then exactly what it held, or nothing
-- when the fluid isn't known.
local function restoreFluid(item, tool)
    if tonumber(tool.fluidAmount) == nil then return end
    local okF, fc = J.call(item, "getFluidContainer")
    if not okF or fc == nil then return end
    J.call(fc, "Empty")
    local ft = tool.fluidAmount > 0 and T.fluidType(tool.fluid) or nil
    if ft ~= nil then J.call(fc, "addFluid", ft, tool.fluidAmount) end
end

local function restore(item, tool)
    if tonumber(tool.condition) ~= nil then J.call(item, "setCondition", math.max(0, math.floor(tool.condition))) end
    if tonumber(tool.repaired) ~= nil and tool.repaired > 0 then J.call(item, "setHaveBeenRepaired", math.floor(tool.repaired)) end
    if tonumber(tool.sharpness) ~= nil then J.call(item, "setSharpness", tool.sharpness) end
    if type(tool.name) == "string" then
        J.call(item, "setName", tool.name)
        J.call(item, "setCustomName", true)
    end
    if tool.favorite == true then J.call(item, "setFavorite", true) end
    restoreFluid(item, tool)
end

-- Into an inventory as it was (T.keep's fields). The item, or nil.
local function put(inventory, tool)
    local ok, item = J.call(inventory, "AddItem", tool.type)
    if not ok or item == nil then return nil end
    restore(item, tool)
    if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
    return item
end

-- A held tool back into a Tools store (the first loaded container), else into base.toolReturns until one is loaded.
-- Returns "returned", "queued" or nil (they held none).
function T.giveBack(base, record)
    local held = T.held(record)
    if held == nil then return nil end
    if not write(record, false) then return nil end
    return T.store(base, held)
end

-- A tool record into the store now or the queue. Returns "returned" or "queued".
function T.store(base, tool)
    local list = containers(base)
    if list[1] ~= nil and put(list[1], tool) ~= nil then
        T.metrics.returned = T.metrics.returned + 1
        return "returned"
    end
    base.toolReturns = type(base.toolReturns) == "table" and base.toolReturns or {}
    base.toolReturns[#base.toolReturns + 1] = { type = tool.type, condition = tool.condition, repaired = tool.repaired, sharpness = tool.sharpness,
        name = tool.name, favorite = tool.favorite, fluid = tool.fluid, fluidAmount = tool.fluidAmount }
    T.metrics.queued = T.metrics.queued + 1
    return "queued"
end

-- Queued returns into a loaded Tools store. Returns how many went in.
function T.drain(base)
    if type(base.toolReturns) ~= "table" or #base.toolReturns == 0 then return 0 end
    local list = containers(base)
    if list[1] == nil then return 0 end
    local left, n = {}, 0
    for _, tool in ipairs(base.toolReturns) do
        if put(list[1], tool) ~= nil then n = n + 1 else left[#left + 1] = tool end
    end
    base.toolReturns = #left > 0 and left or nil
    T.metrics.returned = T.metrics.returned + n
    return n
end

-- A resident's death or leaving: what they held goes back (or waits for the store).
function T.lost(base, record)
    local held = T.held(record)
    if held == nil then return nil end
    if not write(record, false) then
        record = actors() and actors().read(record.uid) or nil   -- (once more, on the record as it is now)
        held = T.held(record)
        if held == nil or not write(record, false) then return nil end
    end
    return T.store(base, held)
end

-- A resident who dies holding a tool: it goes back to the base's Tools store, or waits there for it.
function T.onDeath(e)
    local record = type(e) == "table" and e.actor or nil
    local resident = R.residentOf(record)
    if resident == nil or T.held(record) == nil then return nil end
    local base = B().base(resident.baseId)
    if base == nil then return nil end
    record = (actors() and actors().read(record.uid)) or record
    return T.lost(base, record)
end
J.on("actorDied", function(e) pcall(T.onDeath, e) end)

return T
