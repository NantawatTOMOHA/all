-- Stay With Me - Dual Companion: actor-owned eating adapter (B42.23).
-- Only food already inside Companion 2's own inventory is eligible. This adapter
-- deliberately does not fetch items, transfer containers, or touch Companion 1.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local RT = D.TaskRuntime
local EA = D.EatAdapter or {}
D.EatAdapter = EA

EA.VERSION = 1
EA.TASK_KIND = "eatFood"
EA.ANIMATION = "Eat"
EA.DURATION_WORLD_HOURS = 6 / 3600
EA.MAX_INVENTORY_ITEMS = 512

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function isEatInteger(value)
    return finite(value) and value >= 0 and value == math.floor(value)
end

local function safeCall(object, method, ...)
    if object == nil then return false, nil end
    local ok, fn = pcall(function() return object[method] end)
    if not ok or type(fn) ~= "function" then return false, nil end
    return pcall(fn, object, ...)
end

local function worldAgeHours()
    local scheduler = type(D.SimLife) == "table" and D.SimLife.Scheduler or nil
    if type(scheduler) ~= "table" or type(scheduler.readGameClock) ~= "function" then
        return nil
    end
    local ok, _, _, age = pcall(scheduler.readGameClock)
    if not ok or not finite(age) or age < 0 then return nil end
    return age
end

local function validActorBody(body, requireIdle)
    local isInstance = rawget(_G, "instanceof")
    if type(isInstance) ~= "function" then return false, "IsoZombie type inspection unavailable" end
    local typeOK, isZombie = pcall(isInstance, body, "IsoZombie")
    if not typeOK or isZombie ~= true then return false, "actor is not a verified IsoZombie" end

    local ok, dead, square, vehicle, asleep, action, bump = pcall(function()
        return body:isDead(), body:getCurrentSquare(), body:getVehicle(),
            body:isAsleep(), body:getActionStateName(), body:getBumpType()
    end)
    if not ok then return false, "actor state read failed: " .. tostring(dead) end
    if dead ~= false then return false, "actor is dead or liveness is unreadable" end
    if square == nil then return false, "actor has no loaded square" end
    if type(asleep) ~= "boolean" then return false, "actor asleep state is unreadable" end
    if type(action) ~= "string" then return false, "actor action state is unreadable" end
    if vehicle ~= nil or asleep then return false, "actor is in a vehicle or asleep" end
    if requireIdle and action ~= "idle" then return false, "actor is not idle" end
    if bump ~= nil and type(bump) ~= "string" then return false, "actor bump state is unreadable" end
    if requireIdle and bump ~= nil and bump ~= "" then
        return false, "actor already owns a bump animation"
    end
    return true
end

local function threatIsSafe(body, job)
    local safety = D.SimLifeSafety
    if type(safety) ~= "table" or type(safety.threatSafe) ~= "function"
            or type(job) ~= "table" or type(job.state) ~= "table" then
        return false, "shared Sim Life threat scanner unavailable"
    end
    -- Reuse the existing bounded threat scanner and persist its 250ms cache
    -- inside the task's primitive handler state, not a second scanner/cache.
    local cacheContext = {simLifeThreatCache=job.state.threatCache}
    local ok, safe = pcall(safety.threatSafe, body, cacheContext)
    if type(cacheContext.simLifeThreatCache) == "table" then
        job.state.threatCache = cacheContext.simLifeThreatCache
    end
    if not ok or safe ~= true then return false, "nearby threat or unreadable safety scan" end
    return true
end

local function inventoryOf(body)
    local ok, inventory = safeCall(body, "getInventory")
    if not ok or inventory == nil then return nil, "actor inventory unavailable" end
    local listOK, list = safeCall(inventory, "getItems")
    if not listOK or list == nil then return nil, "actor inventory item list unavailable" end
    local sizeOK, size = safeCall(list, "size")
    if not sizeOK or not isEatInteger(size) or size > EA.MAX_INVENTORY_ITEMS then
        return nil, "actor inventory list is unreadable or exceeds the safe scan limit"
    end
    return {container=inventory, list=list, size=size}
end

local function foodIsSafe(item)
    local foodOK, isFood = safeCall(item, "IsFood")
    local countOK, count = safeCall(item, "getCount")
    local drainableOK, drainable = safeCall(item, "IsDrainable")
    local usesOK, currentUses = safeCall(item, "getCurrentUses")
    if not foodOK or isFood ~= true or not countOK or not isEatInteger(count) or count ~= 1
            or not drainableOK or type(drainable) ~= "boolean" or drainable
            or not usesOK or not isEatInteger(currentUses) or currentUses > 1 then
        return false
    end

    local burntOK, burnt = safeCall(item, "isBurnt")
    local frozenOK, frozen = safeCall(item, "isFrozen")
    local cookedOK, cooked = safeCall(item, "isCooked")
    if not burntOK or type(burnt) ~= "boolean"
            or not frozenOK or type(frozen) ~= "boolean"
            or not cookedOK or type(cooked) ~= "boolean" then
        return false
    end
    if burnt or frozen then return false end

    local social = rawget(_G, "BridgeSocial")
    if type(social) ~= "table" or type(social.itemRotten) ~= "function"
            or type(social.isRawMeat) ~= "function" then
        return false
    end
    local rottenOK, rotten = pcall(social.itemRotten, item)
    local rawOK, rawMeat = pcall(social.isRawMeat, item)
    local replaceOK, replaceOnUse = safeCall(item, "getReplaceOnUse")
    local requiredOK, requiredItems = safeCall(item, "getRequireInHandOrInventory")
    if not rottenOK or type(rotten) ~= "boolean"
            or not rawOK or type(rawMeat) ~= "boolean"
            or not replaceOK or (replaceOnUse ~= nil and type(replaceOnUse) ~= "string")
            or not requiredOK then
        return false
    end
    local requiredCount = 0
    if requiredItems ~= nil then
        local countOK, count = safeCall(requiredItems, "size")
        if not countOK or not isEatInteger(count) or count > 64 then return false end
        requiredCount = count
    end
    -- The first safe slice deliberately avoids replacement containers and
    -- hand-required foods until their exact add/ownership transaction is covered.
    if (type(replaceOnUse) == "string" and replaceOnUse ~= "") or requiredCount > 0 then
        return false
    end
    return not rotten and not rawMeat
end

local function itemIdentity(item, inventory)
    if item == nil then return nil end
    local idOK, id = safeCall(item, "getID")
    local typeOK, fullType = safeCall(item, "getFullType")
    local containerOK, container = safeCall(item, "getContainer")
    if not idOK or not isEatInteger(id) or not typeOK
            or type(fullType) ~= "string" or fullType == "" or #fullType > 128
            or not containerOK or container ~= inventory then
        return nil
    end
    return {itemId=id, itemFullType=fullType}
end

local function findItem(body, itemId, itemFullType, requireSafe)
    if not isEatInteger(itemId) or type(itemFullType) ~= "string"
            or itemFullType == "" or #itemFullType > 128 then
        return nil, "invalid food identity"
    end
    local view, err = inventoryOf(body)
    if view == nil then return nil, err end
    local found = nil
    for index = 0, view.size - 1 do
        local itemOK, item = safeCall(view.list, "get", index)
        if not itemOK then return nil, "actor inventory enumeration failed" end
        if item ~= nil then
            local identity = itemIdentity(item, view.container)
            if identity ~= nil and identity.itemId == itemId
                    and identity.itemFullType == itemFullType then
                if found ~= nil then return nil, "food identity is ambiguous in actor inventory" end
                found = item
            end
        end
    end
    if found == nil then return nil, "food item is no longer in Companion 2 inventory" end
    if requireSafe and not foodIsSafe(found) then return nil, "food is unsafe or no longer edible" end
    return found, nil
end

function EA.findFood(body)
    local valid, reason = validActorBody(body, true)
    if not valid then return nil, reason end
    local view, err = inventoryOf(body)
    if view == nil then return nil, err end
    for index = 0, view.size - 1 do
        local itemOK, item = safeCall(view.list, "get", index)
        if not itemOK then return nil, "actor inventory enumeration failed" end
        if item ~= nil and foodIsSafe(item) then
            local identity = itemIdentity(item, view.container)
            if identity ~= nil then return identity end
        end
    end
    return nil, "no safe food in Companion 2's own inventory"
end

function EA.hasFood(slot)
    if slot ~= 2 then return false, "only Companion 2 may use this adapter" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
        return false, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, 2)
    if not ok or status ~= "loaded" or type(record) ~= "table" then
        return false, "Companion 2 is not uniquely loaded"
    end
    local identity, reason = EA.findFood(record.body)
    return identity ~= nil, reason
end

local function clearOwnedAnimation(body, state)
    local ok, bump = safeCall(body, "getBumpType")
    if not ok then return false end
    if bump ~= nil and type(bump) ~= "string" then return false end

    if bump ~= nil and bump ~= "" and bump ~= EA.ANIMATION then
        -- Another controller owns the current animation and its completion
        -- latch. Never mutate either, even while rolling back our own task.
        return true
    end

    if bump == EA.ANIMATION then
        local setOK = safeCall(body, "setBumpType", "")
        if not setOK then return false end
        local verifyOK, after = safeCall(body, "getBumpType")
        if not verifyOK or after == EA.ANIMATION then return false end
    elseif type(state) == "table" and state.animationStarted == true then
        -- We had verified our Eat animation, but it is no longer present.
        -- It may have been replaced and already completed between ticks. An
        -- empty bump type is not proof that we still own BumpAnimFinished.
        return true
    end

    -- Only restore the latch when clearing our still-current Eat animation,
    -- or when start failed before an Eat animation was ever verified. In the
    -- latter case we own the false latch but never acquired a foreign bump.
    local variableOK = safeCall(body, "setVariable", "BumpAnimFinished", true)
    return variableOK == true
end

local handler = {
    validate = function(body, _, job)
        local valid, reason = validActorBody(body, true)
        if not valid then return false, reason end
        local payload = type(job) == "table" and job.payload or nil
        if type(payload) ~= "table" then return false, "food task payload unavailable" end
        local item, itemError = findItem(body, payload.itemId, payload.itemFullType, true)
        if item == nil then return false, itemError end
        return true
    end,

    start = function(body, _, job)
        local valid, reason = validActorBody(body, true)
        if not valid then return false, reason end
        local safe, safetyError = threatIsSafe(body, job)
        if not safe then return false, safetyError end
        local payload = job.payload
        local item, itemError = findItem(body, payload.itemId, payload.itemFullType, true)
        if item == nil then return false, itemError end
        local startedAt = worldAgeHours()
        if startedAt == nil then return false, "B42.23 GameTime world age unavailable" end

        -- Persist rollback intent before changing the actor animation state.
        job.state.itemId = payload.itemId
        job.state.itemFullType = payload.itemFullType
        job.state.startedAtWorldAgeHours = startedAt
        job.state.animationOwned = true
        job.state.animationStarted = false
        local variableOK = safeCall(body, "setVariable", "BumpAnimFinished", false)
        if not variableOK then return false, "Eat animation variable API failed" end
        local bumpOK = safeCall(body, "setBumpType", EA.ANIMATION)
        if not bumpOK then return false, "Eat bump animation could not start" end
        local verifyOK, bump = safeCall(body, "getBumpType")
        if not verifyOK or bump ~= EA.ANIMATION then
            return false, "Eat bump animation start could not be verified"
        end
        job.state.animationStarted = true
        return "running"
    end,

    update = function(body, _, job)
        local valid, reason = validActorBody(body, false)
        if not valid then return false, reason end
        local safe, safetyError = threatIsSafe(body, job)
        if not safe then return false, safetyError end
        local state = job.state
        if type(state) ~= "table" or state.animationOwned ~= true
                or state.commitAttempted == true then
            return false, "food task state is invalid or already committed"
        end
        local item, itemError = findItem(body, state.itemId, state.itemFullType, true)
        if item == nil then return false, itemError end
        local bumpOK, bump = safeCall(body, "getBumpType")
        if not bumpOK or bump ~= EA.ANIMATION then
            return false, "Eat animation ownership was lost"
        end
        local now = worldAgeHours()
        if now == nil or not finite(state.startedAtWorldAgeHours) or now < state.startedAtWorldAgeHours then
            return false, "GameTime rollback or unreadable world age interrupted eating"
        end
        if now - state.startedAtWorldAgeHours < EA.DURATION_WORLD_HOURS then
            return "running"
        end

        -- Mirror Original BridgeTask.applyEat's actor-owned removal, but never
        -- use Bridge.body/BridgeCare or a foreign container. This adapter accepts
        -- only direct-inventory foods without replacement/hand-required items.
        if not clearOwnedAnimation(body, state) then return false, "Eat animation cleanup failed before consume" end
        state.animationOwned = false
        local view, inventoryError = inventoryOf(body)
        if view == nil then return false, inventoryError end
        local containerOK, currentContainer = safeCall(item, "getContainer")
        if not containerOK or currentContainer ~= view.container then
            return false, "food left Companion 2 inventory before consume"
        end
        state.commitAttempted = true
        local removeOK, removeError = safeCall(view.container, "Remove", item)
        local afterOK, afterContainer = safeCall(item, "getContainer")
        if not afterOK or afterContainer ~= nil then
            return false, removeOK and "ItemContainer.Remove did not detach the exact food item"
                or ("ItemContainer.Remove failed: " .. tostring(removeError))
        end
        state.committed = true
        return "completed"
    end,

    cancel = function(body, _, job)
        local state = type(job) == "table" and job.state or nil
        if type(state) ~= "table" or state.animationOwned ~= true then return true end
        local valid = validActorBody(body, false)
        if not valid then return false, "actor unavailable for Eat animation rollback" end
        if not clearOwnedAnimation(body, state) then return false, "Eat animation rollback is pending" end
        state.animationOwned = false
        return true
    end,
}

local registered = type(RT) == "table" and type(RT.register) == "function"
    and (RT._handlers[EA.TASK_KIND] ~= nil or RT.register(EA.TASK_KIND, handler) == true)
EA.registered = registered

function EA.enqueue(slot)
    if slot ~= 2 then return false, "only Companion 2 may eat autonomously" end
    if not registered or type(RT.enqueue) ~= "function" then
        return false, "actor-owned Eat task handler unavailable"
    end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
        return false, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, 2)
    if not ok or status ~= "loaded" or type(record) ~= "table" then
        return false, "Companion 2 is not uniquely loaded"
    end
    local identity, reason = EA.findFood(record.body)
    if identity == nil then return false, reason end
    return RT.enqueue(2, record.persistentId, record.generation,
        EA.TASK_KIND, nil, identity)
end

print("[DualCompanion] actor-owned eating adapter loaded (v" .. tostring(EA.VERSION) .. ")")
