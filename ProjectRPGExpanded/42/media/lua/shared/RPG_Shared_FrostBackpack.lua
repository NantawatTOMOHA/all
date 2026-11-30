-- Project RPG 1.20.08 / Frost backpack maintenance hotfix (B42.21)
-- Direct contents only. Cached bag maintenance is independent of discovery budgets.
local Frost = {}
Frost.TYPE = 'RPGSkillTree.HydrationBackpack_Mythic'
Frost.AGE_FACTOR = 0.20
Frost.MAX_ITEMS_PER_SCAN = 2000
Frost.MAX_DEPTH = 8

local warned = {}
local function warnOnce(key)
    if warned[key] then return end
    warned[key] = true
    print('[ProjectRPG FrostBackpack] '..key)
end
local function call(method, target, ...)
    if not target then return false, nil end
    -- Java method lookup itself can throw on some modded objects.
    local ok, fn = pcall(function() return target[method] end)
    if not ok or not fn then return false, nil end
    return pcall(fn, target, ...)
end
local function safe(method, target, ...)
    local ok, result = call(method, target, ...)
    if ok then return result end
    return nil
end

Frost.TEMPERATURE = 0.2
local bags = {}
local foodHistory = {}
local generation = 0
local function worldHours()
    return tonumber(safe('getWorldAgeHours', getGameTime and getGameTime()))
end
function Frost.configure(container)
    if not container then return false end
    local temperatureOK = call('setCustomTemperature',container,Frost.TEMPERATURE)
    local ageOK = call('setAgeFactor',container,Frost.AGE_FACTOR)
    local actual = tonumber(safe('getCustomTemperature',container))
    if not temperatureOK or not actual or math.abs(actual-Frost.TEMPERATURE)>0.001 then
        warnOnce('Container temperature setting failed; food maintenance remains active.')
        return false
    end
    if not ageOK then warnOnce('Container age factor unavailable; food age ceiling remains active.') end
    return ageOK
end

-- A ceiling, not a repeated multiplication of observed age deltas. Native
-- refrigeration/freezing which is already stronger is left untouched.
-- B42 FoodRotSpeed: very fast / fast / normal / slow / very slow.
local rotRates = {1.7, 1.4, 1.0, 0.7, 0.4}
local function preserveFood(item, container)
    -- In MP, player inventory aging belongs to its owning client. The server
    -- maintains world food; remote clients only maintain the cold appearance.
    if isClient and isClient() then
        if not safe('isInLocalPlayerInventory',item) then return end
    elseif isServer and isServer() and safe('isInPlayerInventory',item) then
        return
    end
    local age = tonumber(safe('getAge',item))
    local last = tonumber(safe('getLastAged',item))
    local now = worldHours()
    if not age or not last or not now or last < 0 then return end
    local old = foodHistory[item]
    if old and old.container == container and old.generation >= generation-1
        and age >= old.age and last > old.last and last <= now+0.01
        and now >= old.seen and now-old.seen <= 0.25 then
        -- Exclude aging accrued before first observing food in this bag.
        local elapsed = last-math.max(old.last,old.entered)
        if elapsed > 0 then
            local rate = rotRates[tonumber(SandboxVars and SandboxVars.FoodRotSpeed) or 3] or 1
            local ceiling = old.age + elapsed/24 * rate * Frost.AGE_FACTOR
            if age > ceiling+0.0000001 then
                if call('setAge',item,ceiling) then age=ceiling
                else warnOnce('Food age correction failed.') end
            end
        end
    end
    foodHistory[item] = {container=container,age=age,last=last,seen=now,
        entered=(old and old.container==container and old.entered) or now,
        generation=generation}
end
function Frost.coolFood(item, container)
    if not item or not (instanceof and instanceof(item,'Food')) then return false end
    if (tonumber(safe('getHeat',item)) or 1)>Frost.TEMPERATURE then
        if not call('setHeat',item,Frost.TEMPERATURE) then warnOnce('Food temperature setting failed.') end
    end
    preserveFood(item,container)
    return true
end
local function maintainBag(container)
    Frost.configure(container)
    local list=safe('getItems',container)
    local count=tonumber(safe('size',list)) or 0
    for i=0,count-1 do
        local item=safe('get',list,i)
        if safe('getContainer',item)==container then Frost.coolFood(item,container) end
    end
end
function Frost.maintain()
    -- Survivor PDA 1.0.7: nothing to keep while no Frost backpack was seen (no clock read every tick)
    local any=false;for _ in pairs(bags) do any=true;break end
    if not any then for _ in pairs(foodHistory) do any=true;break end end
    if not any then return end
    generation=generation+1
    local now=worldHours()
    for container, entry in pairs(bags) do
        -- Discovery renews leases; unloaded/remote bags must not stay retained.
        if entry.tick and generation-entry.tick<=400 then   -- Survivor PDA 1.0.12: outlasts the slower walk (150 ticks)
            maintainBag(container)
        else bags[container]=nil end
    end
    for item, old in pairs(foodHistory) do
        if old.generation~=generation or safe('getContainer',item)~=old.container then
            foodHistory[item]=nil
        end
    end
end
function Frost.clear()
    bags={}; foodHistory={}; generation=0
end

local function itemContents(item)
    -- InventoryContainer:getInventory() is the standard bag contents API.
    -- getItemContainer() is retained for compatible inventory mods.
    local contents=safe('getInventory',item)
    if contents and contents.getItems then return contents end
    contents=safe('getItemContainer',item)
    if contents and contents.getItems then return contents end
    return nil
end

-- Recursively scan a container for mythic backpacks. Only their contents
-- get cooled directly; merely being near or carrying the backpack does not cool
-- unrelated food in a player's inventory.
local function scanContainer(container, now, state, depth, insideFrost)
    if depth > Frost.MAX_DEPTH or state.scanned >= Frost.MAX_ITEMS_PER_SCAN then return end
    if insideFrost then
        bags[container]={tick=generation}
        maintainBag(container)
    end
    local list = safe('getItems', container)
    if not list then return end
    local count = tonumber(safe('size', list)) or 0
    for i = 0, count-1 do
        if state.scanned >= Frost.MAX_ITEMS_PER_SCAN then break end
        local item = safe('get', list, i)
        if item and not state.items[item] then
            state.items[item] = true
            state.scanned = state.scanned + 1
            if insideFrost and Frost.coolFood(item, container) then state.cooled = state.cooled+1 end
            local ft = safe('getFullType', item)
            local isFrost = ft == Frost.TYPE
            local child = itemContents(item)
            if child then scanContainer(child, now, state, depth+1, isFrost) end
        end
    end
end

local function scanLooseItem(item, now, state)
    if not item or state.items[item] then return end
    state.items[item] = true
    local child = itemContents(item)
    if child then scanContainer(child, now, state, 0, safe('getFullType', item) == Frost.TYPE) end
end

-- Optional vehicle inventory coverage, including cargo trunks near the player.
local function scanVehicle(vehicle, now, state)
    if not vehicle or state.vehicles[vehicle] then return end
    state.vehicles[vehicle] = true
    local count = tonumber(safe('getPartCount', vehicle)) or 0
    for i=0,math.min(count-1,127) do
        local part = safe('getPartByIndex', vehicle, i)
        local cargo = safe('getItemContainer', part)
        if cargo then scanContainer(cargo, now, state, 0, false) end
    end
end

function Frost.processPlayer(player, now)
    if not player then return 0 end
    now = now or 0
    -- Survivor PDA 1.0.12 (player reports: ms rising): no Frost backpack anywhere the walk would look = nothing to do
    if not Frost.Near(player) then return 0 end
    local state = {items={},vehicles={},scanned=0,cooled=0}
    -- Find all directly carried/equipped frost bags BEFORE any recursive scan.
    -- No worn-slot count cap; each bag has a separate maintenance path.
    local function prioritize(item)
        if safe('getFullType',item)==Frost.TYPE then
            local child=itemContents(item)
            if child then bags[child]={tick=generation}; maintainBag(child) end
        end
    end
    local function equipment(list)
        local count=tonumber(safe('size',list)) or 0
        for i=0,count-1 do prioritize(safe('getItemByIndex',list,i)) end
    end
    equipment(safe('getWornItems',player))
    equipment(safe('getAttachedItems',player))
    prioritize(safe('getPrimaryHandItem',player))
    prioritize(safe('getSecondaryHandItem',player))
    local inv = safe('getInventory', player)
    local direct=safe('getItems',inv)
    for i=0,(tonumber(safe('size',direct)) or 0)-1 do prioritize(safe('get',direct,i)) end
    if inv then scanContainer(inv, now, state, 0, false) end
    -- Nearby storage has its own discovery budget, separate from carried bags.
    state.scanned=0
    scanVehicle(safe('getVehicle',player), now, state)
    -- Ground-dropped backpacks and backpacks in nearby loaded storage tiles.
    -- Never iterate the entire world or all vehicles each minute.
    local sq = safe('getSquare', player)
    local cell = getCell and getCell() or nil
    if sq and cell then
        local x,y,z = safe('getX',sq),safe('getY',sq),safe('getZ',sq)
        if x and y and z then
            for dx=-1,1 do for dy=-1,1 do
                local tile=safe('getGridSquare',cell,x+dx,y+dy,z)
                if tile then
                    scanVehicle(safe('getVehicle',tile), now, state)
                    local ground=safe('getWorldObjects',tile)
                    if ground then
                        for j=0,math.min((tonumber(safe('size',ground)) or 0)-1,127) do
                            local dropped=safe('get',ground,j)
                            scanLooseItem(safe('getItem',dropped),now,state)
                        end
                    end
                    local objects=safe('getObjects',tile)
                    if objects then
                        for j=0,math.min((tonumber(safe('size',objects)) or 0)-1,127) do
                            local obj=safe('get',objects,j)
                            local holder=safe('getContainer',obj)
                            if holder then scanContainer(holder,now,state,0,false) end
                        end
                    end
                end
            end end
        end
    end
    return state.cooled
end

-- Survivor PDA 1.0.12 (player reports: ms rising): the engine says whether a Frost backpack is in a container, bags inside
-- included (Java containsTypeRecurse, no Lua walk); a container that cannot answer counts as 'maybe' (the walk runs)
local function holds(c)
    if not c then return false end
    local ok, r = pcall(function() return c:containsTypeRecurse(Frost.TYPE) end)
    if ok then return r == true end
    return true
end
local function vehicleHolds(vehicle)
    if not vehicle then return false end
    local count = tonumber(safe('getPartCount', vehicle)) or 0
    for i=0,math.min(count-1,127) do
        if holds(safe('getItemContainer', safe('getPartByIndex', vehicle, i))) then return true end
    end
    return false
end
function Frost.Near(player)
    if not player then return false end
    if holds(safe('getInventory', player)) then return true end   -- worn, attached and held items are in it
    if vehicleHolds(safe('getVehicle', player)) then return true end
    local sq = safe('getSquare', player)
    local cell = getCell and getCell() or nil
    if not (sq and cell) then return false end
    local x,y,z = safe('getX',sq),safe('getY',sq),safe('getZ',sq)
    if not (x and y and z) then return false end
    for dx=-1,1 do for dy=-1,1 do
        local tile=safe('getGridSquare',cell,x+dx,y+dy,z)
        if tile then
            if vehicleHolds(safe('getVehicle',tile)) then return true end
            local ground=safe('getWorldObjects',tile)
            for j=0,math.min((tonumber(ground and safe('size',ground)) or 0)-1,127) do
                local it=safe('getItem',safe('get',ground,j))
                if it and (safe('getFullType',it)==Frost.TYPE or holds(itemContents(it))) then return true end
            end
            local objects=safe('getObjects',tile)
            for j=0,math.min((tonumber(objects and safe('size',objects)) or 0)-1,127) do
                if holds(safe('getContainer',safe('get',objects,j))) then return true end
            end
        end
    end end
    return false
end

return Frost
