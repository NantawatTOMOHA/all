-- TDDUP spouse survival self-care
-- v1.1.3: restore only inventory eating/drinking after the old Relax scheduler was removed.
-- No autonomous wandering, no furniture/sleep ownership, no custom health system.
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}

local Core = TDDUPCompanionCore
local P = Core.Private
Core.SurvivalSelfCare = Core.SurvivalSelfCare or {}
local S = Core.SurvivalSelfCare

S.VERSION = "v1.1.4"
S.scanEveryTicks = 90
S.hungerStart = 0.40
S.thirstStart = 0.35
S.state = S.state or {
    tick = 0,
    active = false,
    kind = nil,
    actor = nil,
    startedTick = 0,
    lastAttemptTick = -9999,
}

pcall(require, "TimedActions/ISEatFoodAction")
pcall(require, "TimedActions/ISDrinkFromBottle")
pcall(require, "TimedActions/ISTimedActionQueue")

local function safe(label, fn, fallback)
    local ok, a = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a
    end
    return fallback
end

local function num(v, fallback)
    local n = tonumber(v)
    if n == nil then return fallback end
    return n
end

local function clamp(v, lo, hi)
    v = num(v, lo) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- The old Relax/needs module owned these tiny native-stat helpers.  Keep only
-- the generic helpers so passive suspension and any status UI can still read
-- the spouse's real PZ hunger/thirst/fatigue after Relax itself is gone.
if type(P.nativeSurvivalStatEnum) ~= "function" then
    function P.nativeSurvivalStatEnum(need)
        if not CharacterStat then return nil end
        need = string.lower(tostring(need or ""))
        if need == "hunger" then return CharacterStat.HUNGER end
        if need == "thirst" then return CharacterStat.THIRST end
        if need == "fatigue" then return CharacterStat.FATIGUE end
        return nil
    end
end

if type(P.readNativeSurvivalNeed01) ~= "function" then
    function P.readNativeSurvivalNeed01(actor, need)
        if not actor or not actor.getStats then return nil end
        local stats = safe("native.getStats", function() return actor:getStats() end, nil)
        if not stats then return nil end
        local enum = P.nativeSurvivalStatEnum and P.nativeSurvivalStatEnum(need) or nil
        if enum and stats.get then
            local v = num(safe("native.stats.get", function() return stats:get(enum) end, nil), nil)
            if v ~= nil then return clamp(v, 0, 1) end
        end
        local method = need == "hunger" and "getHunger"
            or need == "thirst" and "getThirst"
            or need == "fatigue" and "getFatigue"
            or nil
        if method and stats[method] then
            local v = num(safe("native." .. method, function() return stats[method](stats) end, nil), nil)
            if v ~= nil then return clamp(v, 0, 1) end
        end
        return nil
    end
end

if type(P.writeNativeSurvivalNeedPercent) ~= "function" then
    function P.writeNativeSurvivalNeedPercent(actor, need, percent)
        if not actor or not actor.getStats then return false end
        local stats = safe("native.write.getStats", function() return actor:getStats() end, nil)
        if not stats then return false end
        local v = clamp((num(percent, 0) or 0) / 100.0, 0, 1)
        local enum = P.nativeSurvivalStatEnum and P.nativeSurvivalStatEnum(need) or nil
        if enum and stats.set then
            local ok, result = pcall(function() return stats:set(enum, v) end)
            if ok and result ~= false then return true end
        end
        local method = need == "hunger" and "setHunger"
            or need == "thirst" and "setThirst"
            or need == "fatigue" and "setFatigue"
            or nil
        if method and stats[method] then
            return pcall(function() stats[method](stats, v) end)
        end
        return false
    end
end

local function queueSize(actor)
    if not actor or not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then return 0 end
    local q = safe("getTimedActionQueue", function()
        return ISTimedActionQueue.getTimedActionQueue(actor)
    end, nil)
    if not q then return 0 end
    if q.queue and q.queue.size then
        return num(safe("queue.size", function() return q.queue:size() end, 0), 0) or 0
    end
    if q.queue and type(q.queue) == "table" then return #q.queue end
    if q.size then return num(safe("q.size", function() return q:size() end, 0), 0) or 0 end
    return 0
end

local function directControlActive()
    if Core.state and Core.state.directControlActive == true then return true end
    return WolfBond and WolfBond.DirectControl and WolfBond.DirectControl.active == true or false
end

local function taskBusy()
    local st = Core.state
    if not st then return false end
    if st.partnerCareTaskActive == true then return true end
    if st.householdTaskActive == true then return true end
    return false
end

local function threatNear(actor)
    if not actor then return false end
    if P and type(P.findNearestZombie) == "function" then
        local z, d = safe("findNearestZombie", function()
            return P.findNearestZombie(actor, 6.0)
        end, nil)
        if z then
            local dist = tonumber(d)
            if dist == nil or dist <= 6.0 then return true end
        end
    end
    return false
end

local function actorIsResting(actor)
    if not actor then return false end
    for _, fn in ipairs({ "isAsleep", "isSittingOnFurniture", "isSitOnGround", "isSeatedInVehicle" }) do
        if actor[fn] and safe(fn, function() return actor[fn](actor) end, false) == true then
            return true
        end
    end
    return false
end

local function readNeed01(actor, need)
    if P and type(P.readNativeSurvivalNeed01) == "function" then
        local v = num(safe("readNativeSurvivalNeed01", function()
            return P.readNativeSurvivalNeed01(actor, need)
        end, nil), nil)
        if v ~= nil then return clamp(v, 0, 1) end
    end

    local stats = actor and actor.getStats and safe("getStats", function() return actor:getStats() end, nil) or nil
    if not stats then return nil end

    if CharacterStat and stats.get then
        local enum = nil
        if need == "hunger" then enum = CharacterStat.HUNGER
        elseif need == "thirst" then enum = CharacterStat.THIRST
        elseif need == "fatigue" then enum = CharacterStat.FATIGUE end
        if enum then
            local v = num(safe("stats.get." .. need, function() return stats:get(enum) end, nil), nil)
            if v ~= nil then return clamp(v, 0, 1) end
        end
    end

    local method = need == "hunger" and "getHunger"
        or need == "thirst" and "getThirst"
        or need == "fatigue" and "getFatigue"
        or nil
    if method and stats[method] then
        local v = num(safe(method, function() return stats[method](stats) end, nil), nil)
        if v ~= nil then return clamp(v, 0, 1) end
    end
    return nil
end

local function collectContainerItems(container, out, seen, depth)
    if not container or depth > 4 then return end
    seen = seen or {}
    if seen[container] then return end
    seen[container] = true

    local items = container.getItems and safe("container.getItems", function() return container:getItems() end, nil) or nil
    local n = items and items.size and num(safe("items.size", function() return items:size() end, 0), 0) or 0
    for i = 0, math.min(n - 1, 250) do
        local item = safe("items.get", function() return items:get(i) end, nil)
        if item then
            out[#out + 1] = item
            local nested = item.getInventory and safe("item.getInventory", function() return item:getInventory() end, nil) or nil
            if not nested and item.getItemContainer then
                nested = safe("item.getItemContainer", function() return item:getItemContainer() end, nil)
            end
            if nested then collectContainerItems(nested, out, seen, depth + 1) end
        end
    end
end

local function inventoryItems(actor)
    local out = {}
    local inv = actor and actor.getInventory and safe("getInventory", function() return actor:getInventory() end, nil) or nil
    collectContainerItems(inv, out, {}, 0)
    return out
end

local function itemText(item)
    local values = {}
    for _, fn in ipairs({ "getFullType", "getType", "getDisplayName", "getName" }) do
        if item and item[fn] then
            local v = safe(fn, function() return item[fn](item) end, nil)
            if v then values[#values + 1] = tostring(v) end
        end
    end
    return string.lower(table.concat(values, " "))
end

local function spoiledOrUnsafeFood(item)
    if not item then return true end
    if item.isRotten and safe("isRotten", function() return item:isRotten() end, false) == true then return true end
    if item.isBurnt and safe("isBurnt", function() return item:isBurnt() end, false) == true then return true end
    if item.getPoisonPower then
        local poison = num(safe("getPoisonPower", function() return item:getPoisonPower() end, 0), 0) or 0
        if poison > 0 then return true end
    end
    local txt = itemText(item)
    if txt:find("bleach", 1, true) or txt:find("gasoline", 1, true) or txt:find("petrol", 1, true) then
        return true
    end
    return false
end

local function hungerChange(item)
    if not item or not item.getHungerChange then return nil end
    return num(safe("getHungerChange", function() return item:getHungerChange() end, nil), nil)
end

local function bestFood(actor)
    local best, bestScore = nil, 0
    for _, item in ipairs(inventoryItems(actor)) do
        local hc = hungerChange(item)
        local food = (instanceof and safe("instanceof Food", function() return instanceof(item, "Food") end, false) == true)
            or (hc ~= nil and hc < -0.001)
        if food and not spoiledOrUnsafeFood(item) then
            local relief = math.abs(hc or 0)
            if relief > bestScore then
                best, bestScore = item, relief
            end
        end
    end
    return best, bestScore
end

local function isDrinkCandidate(item)
    if not item then return false end
    local txt = itemText(item)
    if txt:find("bleach", 1, true) or txt:find("gasoline", 1, true) or txt:find("petrol", 1, true) then
        return false
    end

    if item.getThirstChange then
        local tc = num(safe("getThirstChange", function() return item:getThirstChange() end, 0), 0) or 0
        if tc < -0.001 then return true end
    end
    if item.isWaterSource and safe("isWaterSource", function() return item:isWaterSource() end, false) == true then
        return true
    end
    if item.getFluidContainer then
        local fc = safe("getFluidContainer", function() return item:getFluidContainer() end, nil)
        if fc then
            local amount = nil
            for _, fn in ipairs({ "getAmount", "getFluidAmount" }) do
                if fc[fn] then
                    amount = num(safe(fn, function() return fc[fn](fc) end, nil), nil)
                    if amount ~= nil then break end
                end
            end
            if amount == nil or amount > 0 then return true end
        end
    end
    return false
end

local function bestDrink(actor)
    local best = nil
    for _, item in ipairs(inventoryItems(actor)) do
        if isDrinkCandidate(item) then
            best = item
            local txt = itemText(item)
            if txt:find("water", 1, true) or txt:find("canteen", 1, true) then break end
        end
    end
    return best
end

local function setActive(actor, kind)
    S.state.active = true
    S.state.actor = actor
    S.state.kind = kind
    S.state.startedTick = S.state.tick
    S.state.lastAttemptTick = S.state.tick
    if Core.state then
        Core.state.survivalSelfCareActive = true
        Core.state.survivalSelfCareKind = kind
    end
end

local function clearActive(reason)
    if S.state.active == true then
        print("[TDDUP SurvivalSelfCare " .. S.VERSION .. "] finished kind="
            .. tostring(S.state.kind) .. " reason=" .. tostring(reason or "queue_empty"))
    end
    S.state.active = false
    S.state.actor = nil
    S.state.kind = nil
    if Core.state then
        Core.state.survivalSelfCareActive = false
        Core.state.survivalSelfCareKind = nil
    end
end

local function queueEat(actor, hunger)
    if not ISEatFoodAction then return false, "ISEatFoodAction_missing" end
    local food, relief = bestFood(actor)
    if not food then return false, "no_safe_food_in_inventory" end

    relief = relief or 0
    if relief > 1.0 then relief = relief / 100.0 end
    if relief < 0.01 then relief = 0.25 end
    local portion = clamp((hunger - 0.15) / relief, 0.25, 1.0)

    local action = safe("ISEatFoodAction.new", function()
        return ISEatFoodAction:new(actor, food, portion)
    end, nil)
    if not action then return false, "eat_constructor_failed" end

    setActive(actor, "eat")
    ISTimedActionQueue.add(action)
    print("[TDDUP SurvivalSelfCare " .. S.VERSION .. "] eat "
        .. tostring(itemText(food)) .. " hunger=" .. string.format("%.2f", hunger)
        .. " portion=" .. string.format("%.2f", portion))
    return true, "eat_queued"
end

local function queueDrink(actor, thirst)
    if not ISDrinkFromBottle then return false, "ISDrinkFromBottle_missing" end
    local drink = bestDrink(actor)
    if not drink then return false, "no_drink_in_inventory" end

    local action = safe("ISDrinkFromBottle.new", function()
        return ISDrinkFromBottle:new(actor, drink, 1)
    end, nil)
    if not action then return false, "drink_constructor_failed" end

    setActive(actor, "drink")
    ISTimedActionQueue.add(action)
    print("[TDDUP SurvivalSelfCare " .. S.VERSION .. "] drink "
        .. tostring(itemText(drink)) .. " thirst=" .. string.format("%.2f", thirst))
    return true, "drink_queued"
end

function S.tryStart()
    local st = Core.state
    local actor = st and st.npc or nil
    if not actor then return false, "no_spouse" end
    if RR and RR.Household and RR.Household.isHeld(actor) then return false, "rail_hold" end
    if directControlActive() then return false, "direct_control" end
    if taskBusy() then return false, "other_task" end
    if Core.IsPassiveOrderSuspended and Core.IsPassiveOrderSuspended(actor) == true then return false, "passive_suspended" end
    if threatNear(actor) then return false, "threat" end
    if actorIsResting(actor) then return false, "resting_or_seated" end
    if actor.getVehicle and safe("getVehicle", function() return actor:getVehicle() end, nil) then return false, "vehicle" end
    if queueSize(actor) > 0 then return false, "timed_action_busy" end

    local thirst = readNeed01(actor, "thirst")
    local hunger = readNeed01(actor, "hunger")

    -- Thirst gets priority because dehydration rises faster and a drink is short.
    if thirst ~= nil and thirst >= S.thirstStart then
        local ok, why = queueDrink(actor, thirst)
        if ok then return true, why end
    end
    if hunger ~= nil and hunger >= S.hungerStart then
        local ok, why = queueEat(actor, hunger)
        if ok then return true, why end
    end
    return false, "no_serviceable_need"
end

function S.onTick()
    S.state.tick = (S.state.tick or 0) + 1

    if S.state.active == true then
        local actor = S.state.actor
        if not actor then
            clearActive("actor_missing")
            return
        end
        if directControlActive() or taskBusy() or threatNear(actor) then
            if ISTimedActionQueue and ISTimedActionQueue.clear then
                safe("cancel self care", function() ISTimedActionQueue.clear(actor) return true end, false)
            end
            clearActive("preempted")
            return
        end
        if queueSize(actor) <= 0 and S.state.tick - (S.state.startedTick or 0) > 2 then
            clearActive("queue_empty")
        end
        return
    end

    if S.state.tick % S.scanEveryTicks ~= 0 then return end
    S.tryStart()
end

function S.getNeeds(actor)
    actor = actor or (Core.state and Core.state.npc or nil)
    return {
        hunger = readNeed01(actor, "hunger"),
        thirst = readNeed01(actor, "thirst"),
        fatigue = readNeed01(actor, "fatigue"),
        autoSleep = false,
    }
end

if Events and Events.OnTick then Events.OnTick.Add(S.onTick) end
print("[TDDUP SurvivalSelfCare " .. S.VERSION .. "] loaded inventoryEatDrink=true autoSleep=false noRelaxWander=true")
