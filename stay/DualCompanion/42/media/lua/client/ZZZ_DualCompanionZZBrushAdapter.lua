-- Actor-owned Brush Teeth adapter for Companion 2 (B42.23).
-- Reuses the bounded SinkDiscovery, TaskRuntime lease, secondary path controller,
-- shared threat scanner, and Sim Life profile. It never calls Original task globals.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local BA = D.BrushAdapter or {}
D.BrushAdapter = BA

BA.VERSION = 1
BA.TASK_KIND = "brushTeeth"
BA.COOLDOWN_KEY = "brush_teeth"
BA.COOLDOWN_HOURS = 12
BA.DURATION_MS = 12000 -- nominal midpoint; each job samples Original 600–960 ticks
BA.SOUND_INTERVAL_MS = 3000 -- nominal 180-tick interval; runtime uses Original Bridge.time
BA.MAX_INVENTORY_ITEMS = 512
BA.MAX_INVENTORY_CONTAINERS = 64
BA.MAX_INVENTORY_DEPTH = 4
BA.ANIMATION = "BrushTeeth"
BA.BRUSH_TYPES = {
    ["Base.Toothbrush"]=true,
    ["Base.MakeshiftToothbrush"]=true,
    ["Base.HomemadeToothbrush"]=true,
}

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function safeErrorText(value)
    local ok, message = pcall(tostring, value)
    if ok and type(message) == "string" then
        if #message > 256 then return message:sub(1, 256) end
        return message
    end
    return "unprintable callback error"
end

local function releaseSinkBinding(discovery, targetKey, bindingToken)
    if type(discovery) ~= "table"
            or type(targetKey) ~= "string" or targetKey == ""
            or type(bindingToken) ~= "string" or bindingToken == "" then
        return false, "sink binding release identity or API unavailable"
    end
    local methodOK, releaseFn = pcall(function() return discovery.release end)
    if not methodOK or type(releaseFn) ~= "function" then
        return false, "sink binding release API unavailable"
    end
    local ok, released, reason = pcall(releaseFn, targetKey, bindingToken)
    if not ok then
        return false, "sink binding release threw: " .. safeErrorText(released)
    end
    if released ~= true then
        return false, type(reason) == "string" and reason or "sink binding release rejected"
    end
    return true
end

local function integer(value, minimum, maximum)
    return finite(value) and value == math.floor(value)
        and value >= minimum and value <= maximum
end

local function call(object, method, ...)
    if object == nil then return false, nil end
    local ok, fn = pcall(function() return object[method] end)
    if not ok or type(fn) ~= "function" then return false, nil end
    return pcall(fn, object, ...)
end

local function nowMs()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    if not ok or not finite(value) or value < 0 then return nil end
    return value
end

local bindingSequence = 0

local function newBindingToken(record)
    local now = nowMs()
    if now == nil or type(record) ~= "table"
            or type(record.persistentId) ~= "string" or record.persistentId == ""
            or #record.persistentId > 48
            or record.persistentId:match("^[%w_:%-%.]+$") == nil
            or not integer(record.generation, 0, 2147483647) then
        return nil, "actor identity or monotonic clock unavailable for sink binding token"
    end
    bindingSequence = bindingSequence + 1
    if bindingSequence > 2147483646 then bindingSequence = 1 end
    local token = record.persistentId .. ":" .. tostring(record.generation)
        .. ":" .. tostring(math.floor(now)) .. ":" .. tostring(bindingSequence)
    if #token > 128 then return nil, "sink binding token exceeds its length cap" end
    return token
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
    if not ok then return false, "actor state read failed: " .. safeErrorText(dead) end
    if dead ~= false or square == nil or type(asleep) ~= "boolean"
            or type(action) ~= "string" then
        return false, "actor liveness, square, sleep, or action state is unreadable"
    end
    if vehicle ~= nil or asleep then return false, "actor is in a vehicle or asleep" end
    if requireIdle and action ~= "idle" then return false, "actor is not idle" end
    if bump ~= nil and type(bump) ~= "string" then return false, "actor bump state is unreadable" end
    if requireIdle and bump ~= nil and bump ~= "" then
        return false, "actor already owns another bump animation"
    end
    return true
end

local function threatIsSafe(body, job)
    local safety = D.SimLifeSafety
    if type(safety) ~= "table" or type(safety.threatSafe) ~= "function"
            or type(job) ~= "table" or type(job.state) ~= "table" then
        return false, "shared Sim Life threat scanner unavailable"
    end
    local cacheContext = {simLifeThreatCache=job.state.threatCache}
    local ok, safe = pcall(safety.threatSafe, body, cacheContext)
    if type(cacheContext.simLifeThreatCache) == "table" then
        job.state.threatCache = cacheContext.simLifeThreatCache
    end
    if not ok or safe ~= true then return false, "nearby threat or unreadable safety scan" end
    return true
end

local function brushEnabled()
    local task = rawget(_G, "BridgeTask")
    if type(task) ~= "table" or task.BRUSH_TEETH_ENABLED ~= 1 then
        return false, "Original Brush Teeth setting is disabled or unavailable"
    end
    return true
end

local function inventoryOf(body)
    local ok, inventory = call(body, "getInventory")
    if not ok or inventory == nil then return nil, "actor inventory unavailable" end
    local listOK, list = call(inventory, "getItems")
    if not listOK or list == nil then return nil, "actor inventory list unavailable" end
    local sizeOK, size = call(list, "size")
    if not sizeOK or not integer(size, 0, BA.MAX_INVENTORY_ITEMS) then
        return nil, "actor inventory list unreadable or oversized"
    end
    return {container=inventory, list=list, size=size}
end

local function itemIdentity(item, expectedContainer, rootContainer)
    local idOK, id = call(item, "getID")
    local typeOK, fullType = call(item, "getFullType")
    local containerOK, container = call(item, "getContainer")
    if not idOK or not integer(id, 0, 2147483647)
            or not typeOK or type(fullType) ~= "string" or fullType == "" or #fullType > 128
            or not containerOK or container == nil
            or (expectedContainer ~= nil and container ~= expectedContainer) then
        return nil
    end
    if rootContainer ~= nil and container ~= rootContainer then
        local outerOK, outermost = call(container, "getOutermostContainer")
        if not outerOK or outermost ~= rootContainer then return nil end
    end
    return {itemId=id, itemFullType=fullType}
end

-- Bounded depth-first walk of Companion 2's own inventory tree. The exact
-- B42.23 ItemContainer/InventoryContainer methods are checked in CI; each
-- item must report its current container and the same root outermost owner.
local function walkInventory(body, visitor, expectedRoot)
    local root, rootError = inventoryOf(body)
    if root == nil then return false, rootError end
    if expectedRoot ~= nil and root.container ~= expectedRoot then
        return false, "actor root inventory changed before traversal"
    end
    local isInstance = rawget(_G, "instanceof")
    if type(isInstance) ~= "function" then
        return false, "B42.23 InventoryContainer type guard unavailable"
    end
    local stack = {{container=root.container,list=root.list,size=root.size,depth=0}}
    local seen = {[root.container]=true}
    -- Item IDs are world-unique; repeated IDs with distinct wrappers indicate
    -- a stale/duplicated inventory graph and must never be treated as two items.
    local seenItemIds = {}
    local containerCount, totalItems = 1, 0
    while #stack > 0 do
        local node = table.remove(stack)
        if type(node) ~= "table" or node.container == nil
                or not integer(node.depth, 0, BA.MAX_INVENTORY_DEPTH)
                or not integer(node.size, 0, BA.MAX_INVENTORY_ITEMS) then
            return false, "inventory traversal node is corrupt"
        end
        if totalItems + node.size > BA.MAX_INVENTORY_ITEMS then
            return false, "nested inventory total item cap exceeded"
        end
        totalItems = totalItems + node.size
        for index = 0, node.size - 1 do
            local itemOK, item = call(node.list, "get", index)
            if not itemOK then return false, "nested inventory enumeration failed" end
            if item ~= nil then
                local identity = itemIdentity(item, node.container, root.container)
                if identity == nil then
                    return false, "nested inventory item identity or ownership is unreadable"
                end
                if seenItemIds[identity.itemId] then
                    return false, "duplicate item identity in Companion 2 inventory tree"
                end
                seenItemIds[identity.itemId] = true
                local visitOK, visitResult, visitError = pcall(visitor, item, identity)
                if not visitOK then return false, safeErrorText(visitResult) end
                if visitResult == false then return false, visitError or "inventory visitor rejected item" end

                local instanceOK, isContainer = pcall(isInstance, item, "InventoryContainer")
                if not instanceOK or type(isContainer) ~= "boolean" then
                    return false, "nested inventory container classification is unreadable"
                end
                if isContainer then
                    if node.depth >= BA.MAX_INVENTORY_DEPTH then
                        return false, "nested inventory depth cap exceeded"
                    end
                    local childOK, child = call(item, "getInventory")
                    if not childOK or child == nil then
                        return false, "nested InventoryContainer inventory is unavailable"
                    end
                    if seen[child] then return false, "nested inventory cycle detected" end
                    containerCount = containerCount + 1
                    if containerCount > BA.MAX_INVENTORY_CONTAINERS then
                        return false, "nested inventory container cap exceeded"
                    end
                    local outerOK, outermost = call(child, "getOutermostContainer")
                    if not outerOK or outermost ~= root.container then
                        return false, "nested inventory root ownership could not be verified"
                    end
                    local listOK, list = call(child, "getItems")
                    if not listOK or list == nil then
                        return false, "nested inventory item list unavailable"
                    end
                    local sizeOK, size = call(list, "size")
                    if not sizeOK or not integer(size, 0, BA.MAX_INVENTORY_ITEMS) then
                        return false, "nested inventory list unreadable or oversized"
                    end
                    seen[child] = true
                    stack[#stack + 1] = {
                        container=child,list=list,size=size,depth=node.depth + 1,
                    }
                end
            end
        end
    end
    return true
end

local function findItem(body, itemId, fullType)
    if not integer(itemId, 0, 2147483647) or type(fullType) ~= "string"
            or fullType == "" or #fullType > 128 then
        return nil, "invalid brush item identity"
    end
    local found = nil
    local walked, walkError = walkInventory(body, function(item, identity)
        if identity.itemId == itemId and identity.itemFullType == fullType then
            if found ~= nil then return false, "brush item identity is ambiguous" end
            found = item
        end
        return true
    end)
    if not walked then return nil, walkError end
    if found == nil then return nil, "brush item is no longer in Companion 2 inventory" end
    return found
end

function BA.findBrush(body)
    local found = nil
    local walked, walkError = walkInventory(body, function(_, identity)
        if found == nil and BA.BRUSH_TYPES[identity.itemFullType] then
            found = identity
        end
        return true
    end)
    if not walked then return nil, walkError end
    if found == nil then return nil, "no supported toothbrush in Companion 2 inventory tree" end
    return found
end

-- Read-only primitive snapshot for downstream Companion-2 inventory work.
-- It deliberately reuses the Brush adapter's already-bounded tree walk rather
-- than introducing a second scanner, and never returns Java item/container refs.
function BA.snapshotInventory(slot)
    if slot ~= 2 then return nil, "only Companion 2 inventory may be inspected" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, "actor registry context API unavailable"
    end
    local resolveOK, record, status = pcall(registry.resolve, 2)
    if not resolveOK or status ~= "loaded" or type(record) ~= "table" then
        return nil, "Companion 2 is not uniquely loaded"
    end
    local recordOK, body, persistentId, generation = pcall(function()
        return rawget(record, "body"), rawget(record, "persistentId"), rawget(record, "generation")
    end)
    if not recordOK or body == nil or type(persistentId) ~= "string"
            or persistentId == "" or #persistentId > 128
            or not integer(generation, 1, 2147483647) then
        return nil, "Companion 2 actor identity snapshot is invalid"
    end
    local contextOK, context, contextGeneration, contextPersistentId =
        pcall(registry.getContext, 2, persistentId, generation)
    if not contextOK or type(context) ~= "table"
            or contextGeneration ~= generation or contextPersistentId ~= persistentId then
        return nil, "Companion 2 actor context changed before inventory inspection"
    end
    local identity = rawget(context, "identity")
    if type(identity) ~= "table" or rawget(identity, "slot") ~= 2
            or rawget(identity, "persistentId") ~= persistentId
            or rawget(identity, "generation") ~= generation then
        return nil, "Companion 2 context identity does not match inventory owner"
    end

    -- Capture the root independently before traversal. A body can keep the
    -- same actor generation while its ItemContainer wrapper is replaced.
    local initialRoot, initialRootError = inventoryOf(body)
    if initialRoot == nil then
        return nil, "Companion 2 root inventory unavailable: " .. safeErrorText(initialRootError)
    end

    local items = {}
    local walked, walkError = walkInventory(body, function(_, itemIdentityValue)
        if #items >= BA.MAX_INVENTORY_ITEMS then
            return false, "inventory snapshot item cap exceeded"
        end
        items[#items + 1] = {
            itemId=itemIdentityValue.itemId,
            itemFullType=itemIdentityValue.itemFullType,
        }
        return true
    end, initialRoot.container)
    if not walked then return nil, walkError end

    -- Re-read the root after enumeration; both the traversal start and end
    -- must refer to the same ItemContainer instance.
    local currentRoot, rootVerifyError = inventoryOf(body)
    if currentRoot == nil or currentRoot.container == nil then
        return nil, "Companion 2 root inventory became unreadable during inspection: "
            .. safeErrorText(rootVerifyError)
    end
    if currentRoot.container ~= initialRoot.container then
        return nil, "Companion 2 root inventory changed during inventory inspection"
    end

    -- Re-resolve after enumeration: a chunk unload/reload or body replacement
    -- during the walk invalidates the whole snapshot rather than returning a
    -- mixed-generation view.
    local verifyOK, verified, verifyStatus = pcall(registry.resolve, 2)
    if not verifyOK or verifyStatus ~= "loaded" or type(verified) ~= "table"
            or rawget(verified, "body") ~= body
            or rawget(verified, "persistentId") ~= persistentId
            or rawget(verified, "generation") ~= generation then
        return nil, "Companion 2 identity changed during inventory inspection"
    end
    local contextVerifyOK, verifiedContext, verifiedGeneration, verifiedPersistentId =
        pcall(registry.getContext, 2, persistentId, generation)
    if not contextVerifyOK or verifiedContext ~= context
            or verifiedGeneration ~= generation or verifiedPersistentId ~= persistentId then
        return nil, "Companion 2 context changed during inventory inspection"
    end
    local verifiedIdentity = rawget(verifiedContext, "identity")
    if type(verifiedIdentity) ~= "table"
            or rawget(verifiedIdentity, "slot") ~= 2
            or rawget(verifiedIdentity, "persistentId") ~= persistentId
            or rawget(verifiedIdentity, "generation") ~= generation then
        return nil, "Companion 2 context identity changed during inventory inspection"
    end
    return {
        slot=2,
        persistentId=persistentId,
        generation=generation,
        itemCount=#items,
        items=items,
    }
end


local function cooldownLeft()
    local age = worldAgeHours()
    local sim = D.SimLife
    if age == nil or type(sim) ~= "table" or type(sim.cooldownLeft) ~= "function" then
        return nil, "Sim Life world-age cooldown service unavailable"
    end
    local ok, left, reason = pcall(sim.cooldownLeft, 2, BA.COOLDOWN_KEY, age)
    if not ok or not finite(left) or left < 0 then
        return nil, ok and safeErrorText(reason or "brush cooldown unreadable") or safeErrorText(left)
    end
    return left
end


function BA.hasBrush(slot)
    if slot ~= 2 then return false, "only Companion 2 may use this adapter" end
    local enabled, enabledError = brushEnabled()
    if not enabled then return false, enabledError end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
        return false, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, 2)
    if not ok or status ~= "loaded" or type(record) ~= "table" then
        return false, "Companion 2 is not uniquely loaded"
    end
    local brush, reason = BA.findBrush(record.body)
    if brush == nil then return false, reason end
    local left, cooldownError = cooldownLeft()
    if left == nil then return false, cooldownError end
    if left > 0 then return false, "brush cooldown active" end
    return true
end

local function exactSink(body, payload)
    local discovery = D.SinkDiscovery
    if type(discovery) ~= "table" or type(discovery.resolveExact) ~= "function" then
        return nil, "bounded exact sink resolver unavailable"
    end
    return discovery.resolveExact(body, payload.sinkX, payload.sinkY, payload.sinkZ,
        payload.objectIndex, payload.targetKey, payload.bindingToken)
end

local function adjacentSpot(body, payload, candidate)
    local discovery = D.SinkDiscovery
    if type(discovery) ~= "table" or type(discovery.resolveAdjacent) ~= "function" then
        return nil, "Companion 2 adjacent sink resolver unavailable"
    end
    local spot, reason = discovery.resolveAdjacent(body, candidate)
    if spot == nil then return nil, reason end
    if spot.z ~= payload.standZ or math.floor(spot.x) ~= payload.standX
            or math.floor(spot.y) ~= payload.standY then
        return nil, "sink adjacent stand square changed after task enqueue"
    end
    return spot
end

local function brushTiming()
    local original = rawget(_G, "BridgeTask")
    local minimum = type(original) == "table" and original.BRUSH_TICKS_MIN or 600
    local maximum = type(original) == "table" and original.BRUSH_TICKS_MAX or 960
    local soundEvery = type(original) == "table" and original.BRUSH_SOUND_EVERY or 180
    local soundBase = type(original) == "table" and original.BRUSH_SOUND or "NA_BrushTeeth"
    if not integer(minimum, 1, 3600) then minimum = 600 end
    if not integer(maximum, minimum, 3600) then
        if minimum > 960 then minimum = 600 end
        maximum = 960
    end
    if not integer(soundEvery, 1, 3600) then soundEvery = nil end
    if type(soundBase) ~= "string" or soundBase == "" or #soundBase > 64 then
        soundBase = "NA_BrushTeeth"
    end
    local offset = math.floor((maximum - minimum) / 2)
    local random = rawget(_G, "ZombRand")
    if type(random) == "function" then
        local randomOK, randomValue = pcall(random, maximum - minimum + 1)
        if randomOK and integer(randomValue, 0, maximum - minimum) then
            offset = randomValue
        end
    end
    local durationTicks = minimum + offset
    local intervalTicks = soundEvery or math.floor(BA.SOUND_INTERVAL_MS * 60 / 1000)
    if not integer(durationTicks, 600, 960)
            or not integer(intervalTicks, 1, 3600) then
        return nil, nil, nil, "Original BrushTeeth timing constants are outside safe bounds"
    end
    return durationTicks, intervalTicks, soundBase
end

local function bridgeTick()
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and bridge.time or nil
    if not finite(tick) or tick < 0 then return nil end
    return tick
end

-- Mirrors Original BridgeTask.ffMult(): use GameTime's true multiplier,
-- clamp to [1,10], and fall back to normal speed if the clock is unavailable.
local function fastForwardMultiplier()
    local getTime = rawget(_G, "getGameTime")
    if type(getTime) ~= "function" then return 1 end
    local ok, multiplier = pcall(function() return getTime():getTrueMultiplier() end)
    if not ok or not finite(multiplier) or multiplier < 1 then return 1 end
    if multiplier > 10 then return 10 end
    return multiplier
end

local function playBrushSound(body, job, soundBase)
    if type(soundBase) ~= "string" or soundBase == "" or #soundBase > 64 then
        return true
    end
    local suffix = 1
    local random = rawget(_G, "ZombRand")
    if type(random) == "function" then
        local randomOK, randomValue = pcall(random, 4)
        if randomOK and integer(randomValue, 0, 3) then suffix = randomValue + 1 end
    end
    local emitterOK, emitter = call(body, "getEmitter")
    if not emitterOK or emitter == nil then return true end -- audio is optional
    local played, soundId = call(emitter, "playSound", soundBase .. tostring(suffix))
    if played and finite(soundId) and soundId > 0 and soundId == math.floor(soundId)
            and soundId <= 2147483647 then
        job.state.soundId = soundId
    else
        job.state.soundId = nil
    end
    return true
end

local function stopBrushSound(body, job)
    local soundId = job.state.soundId
    if soundId == nil then return true end
    if not integer(soundId, 1, 2147483647) then
        return false, "brush sound handle is invalid"
    end
    local emitterOK, emitter = call(body, "getEmitter")
    if not emitterOK then return false, "brush sound emitter is unreadable during cleanup" end
    if emitter == nil then
        job.state.soundId = nil -- actor emitter vanished; engine owns final teardown
        return true
    end
    local stopped = call(emitter, "stopSound", soundId)
    if not stopped then return false, "brush sound stop failed" end
    job.state.soundId = nil
    return true
end

local function currentNearStand(body, payload)
    if type(payload) ~= "table" or not integer(payload.standX, -1000000, 1000000)
            or not integer(payload.standY, -1000000, 1000000)
            or not integer(payload.standZ, -1000, 1000) then return false end
    local ok, x, y, z = pcall(function() return body:getX(), body:getY(), body:getZ() end)
    if not ok or not finite(x) or not finite(y) or not finite(z)
            or math.floor(z) ~= payload.standZ then return false end
    local squareOK, square = call(body, "getCurrentSquare")
    if not squareOK or square == nil then return false end
    local xOK, squareX = call(square, "getX")
    local yOK, squareY = call(square, "getY")
    local zOK, squareZ = call(square, "getZ")
    if not xOK or not yOK or not zOK or squareX ~= payload.standX
            or squareY ~= payload.standY or squareZ ~= payload.standZ then
        return false
    end
    local dx, dy = x - (payload.standX + 0.5), y - (payload.standY + 0.5)
    return dx * dx + dy * dy <= 1.0
end

-- Mark the shared path as owned only after the controller confirms a live
-- "moving" route. Busy actors and stale abort cleanup must never be cancelled
-- by this task merely because an approach was attempted.
local function approachToSink(context, job)
    local approach = D.approachSecondary
    if type(approach) ~= "function" then
        return nil, "secondary path controller unavailable"
    end
    local arrived, status = approach(2, context.identity.persistentId,
        context.identity.generation, job.payload.standX + 0.5,
        job.payload.standY + 0.5, job.payload.standZ, 0.25,
        job.payload.bindingToken)
    if arrived == true then
        job.state.pathOwned = false
        return true
    end
    if arrived ~= false or type(status) ~= "string" then
        job.state.pathOwned = false
        return nil, status or "secondary approach failed"
    end
    if status == "moving" then
        job.state.pathOwned = true
        return false
    end
    if status == "path-cleanup-pending" then
        -- Preserve a prior true ownership marker so cancel() retries this task's
        -- own deferred abort; a fresh task never claims another task's cleanup.
        return nil, status
    end
    if status:find("^path%-update%-retry:") then
        -- The route was already token-owned before update failed. Keep cleanup
        -- ownership even if the controller has deferred its engine abort.
        job.state.pathOwned = true
        return false
    end
    if status == "path-retry-deferred" or status == "path-request-retry" then
        -- Preserve ownership from an earlier successful request: a failed
        -- re-request may itself have left a deferred abort for this token.
        if job.state.pathOwned ~= true then job.state.pathOwned = false end
        return false
    end
    job.state.pathOwned = false
    return nil, status
end

local function snapshotHand(item, inventory)
    if item == nil then return {itemId=0, itemFullType=""} end
    local identity = itemIdentity(item, nil, inventory)
    if identity == nil then return nil end
    return identity
end

local function prepareHands(body, job, brush)
    local state = job.state
    local view, err = inventoryOf(body)
    if view == nil then return false, err end
    local primaryOK, primary = call(body, "getPrimaryHandItem")
    local secondaryOK, secondary = call(body, "getSecondaryHandItem")
    if not primaryOK or not secondaryOK then return false, "actor hand snapshot unavailable" end
    local primaryIdentity = snapshotHand(primary, view.container)
    local secondaryIdentity = snapshotHand(secondary, view.container)
    if primaryIdentity == nil or secondaryIdentity == nil then
        return false, "current hand item is not safely owned by Companion 2 inventory"
    end
    local resetOK, resetFn = pcall(function() return body.resetModelNextFrame end)
    local primarySetOK, primaryFn = pcall(function() return body.setPrimaryHandItem end)
    local secondarySetOK, secondaryFn = pcall(function() return body.setSecondaryHandItem end)
    if not resetOK or type(resetFn) ~= "function" or not primarySetOK
            or type(primaryFn) ~= "function" or not secondarySetOK
            or type(secondaryFn) ~= "function" then
        return false, "B42.23 actor hand/model APIs unavailable"
    end
    local brushIdentity = itemIdentity(brush, nil, view.container)
    if brushIdentity == nil then return false, "brush left Companion 2 inventory" end
    state.savedPrimaryId, state.savedPrimaryType =
        primaryIdentity.itemId, primaryIdentity.itemFullType
    state.savedSecondaryId, state.savedSecondaryType =
        secondaryIdentity.itemId, secondaryIdentity.itemFullType
    state.brushId, state.brushFullType = brushIdentity.itemId, brushIdentity.itemFullType
    state.handsChanged = true
    state.primaryRestorePending = true
    state.secondaryRestorePending = secondaryIdentity.itemId ~= 0
    state.secondaryCleared = false
    local setPrimary = call(body, "setPrimaryHandItem", brush)
    if not setPrimary then return false, "could not equip Companion 2 toothbrush" end
    local setSecondary = call(body, "setSecondaryHandItem", nil)
    if not setSecondary then return false, "could not clear Companion 2 secondary hand" end
    state.secondaryCleared = secondaryIdentity.itemId ~= 0
    local reset = call(body, "resetModelNextFrame")
    if not reset then return false, "actor model refresh request failed" end
    local verifyOK, held = call(body, "getPrimaryHandItem")
    local secondaryVerifyOK, secondaryHeld = call(body, "getSecondaryHandItem")
    if not verifyOK or held ~= brush or not secondaryVerifyOK or secondaryHeld ~= nil then
        return false, "toothbrush hand ownership could not be verified"
    end
    return true
end

local function restoreHands(body, job)
    local state = job.state
    if state.handsChanged ~= true then return true end
    local view, inventoryError = inventoryOf(body)
    if view == nil then return false, inventoryError end

    if state.primaryRestorePending == true then
        local primaryOK, currentPrimary = call(body, "getPrimaryHandItem")
        if not primaryOK then return false, "current primary hand unreadable during restore" end
        local currentIdentity = currentPrimary ~= nil
            and itemIdentity(currentPrimary, nil, view.container) or nil
        if currentPrimary ~= nil and currentIdentity == nil then
            return false, "current primary-hand item identity unreadable during restore"
        end
        local alreadyRestored = state.savedPrimaryId == 0 and currentPrimary == nil
            or currentIdentity ~= nil and currentIdentity.itemId == state.savedPrimaryId
                and currentIdentity.itemFullType == state.savedPrimaryType
        if alreadyRestored then
            state.primaryRestorePending = false
        elseif currentIdentity ~= nil and currentIdentity.itemId == state.brushId
                and currentIdentity.itemFullType == state.brushFullType then
            local primary = nil
            if state.savedPrimaryId ~= 0 then
                primary = findItem(body, state.savedPrimaryId, state.savedPrimaryType)
                if primary == nil then return false, "saved primary-hand item is no longer available for restore" end
            end
            local setPrimary = call(body, "setPrimaryHandItem", primary)
            if not setPrimary then return false, "primary hand restore failed" end
            local verifyOK, verify = call(body, "getPrimaryHandItem")
            if not verifyOK or verify ~= primary then return false, "primary hand restore could not be verified" end
            state.primaryRestorePending = false
        else
            -- Another controller owns the primary hand now. Do not restore either
            -- hand over it; retain the foreign controller's complete hand state.
            state.primaryRestorePending = false
            state.secondaryRestorePending = false
            state.handsChanged = false
            return true
        end
    end

    if state.primaryRestorePending ~= true and state.secondaryRestorePending == true then
        -- If primary restore already settled on an earlier cleanup attempt,
        -- confirm that another controller has not since taken that hand before
        -- completing a delayed secondary restore.
        local primaryOK, currentPrimary = call(body, "getPrimaryHandItem")
        if not primaryOK then return false, "primary hand unreadable during delayed secondary restore" end
        local currentIdentity = currentPrimary ~= nil
            and itemIdentity(currentPrimary, nil, view.container) or nil
        if currentPrimary ~= nil and currentIdentity == nil then
            return false, "primary hand identity unreadable during delayed secondary restore"
        end
        local primaryStillOwned = state.savedPrimaryId == 0 and currentPrimary == nil
            or currentIdentity ~= nil and currentIdentity.itemId == state.savedPrimaryId
                and currentIdentity.itemFullType == state.savedPrimaryType
        if not primaryStillOwned then state.secondaryRestorePending = false end
    end

    if state.secondaryRestorePending == true then
        local secondaryOK, currentSecondary = call(body, "getSecondaryHandItem")
        if not secondaryOK then return false, "current secondary hand unreadable during restore" end
        local currentIdentity = currentSecondary ~= nil
            and itemIdentity(currentSecondary, nil, view.container) or nil
        if currentSecondary ~= nil and currentIdentity == nil then
            return false, "current secondary-hand item identity unreadable during restore"
        end
        local alreadyRestored = currentIdentity ~= nil
            and currentIdentity.itemId == state.savedSecondaryId
            and currentIdentity.itemFullType == state.savedSecondaryType
        if alreadyRestored then
            state.secondaryRestorePending = false
        elseif currentSecondary == nil and state.secondaryCleared == true then
            local secondary = findItem(body, state.savedSecondaryId, state.savedSecondaryType)
            if secondary == nil then return false, "saved secondary-hand item is no longer available for restore" end
            local setSecondary = call(body, "setSecondaryHandItem", secondary)
            if not setSecondary then return false, "secondary hand restore failed" end
            local verifyOK, verify = call(body, "getSecondaryHandItem")
            if not verifyOK or verify ~= secondary then
                return false, "secondary hand restore could not be verified"
            end
            state.secondaryRestorePending = false
        else
            -- The secondary slot was not cleared by this adapter, or another
            -- controller has equipped a different item. Leave it untouched.
            state.secondaryRestorePending = false
        end
    end

    state.handsChanged = state.primaryRestorePending == true
        or state.secondaryRestorePending == true
    return not state.handsChanged
end

local function clearOwnedAnimation(body, job)
    local state = job.state
    if state.animationStarted ~= true then return true end
    local bumpOK, bump = call(body, "getBumpType")
    if not bumpOK or (bump ~= nil and type(bump) ~= "string") then
        return false, "brush animation ownership unreadable"
    end
    if bump ~= BA.ANIMATION then
        -- Empty means our animation ended; a foreign non-empty bump belongs to
        -- another controller. In either case ownership is gone and cleanup must
        -- not attempt to clear the current controller's animation later.
        state.animationStarted = false
        return true
    end
    local cleared = call(body, "setBumpType", "")
    if not cleared then return false, "brush animation cleanup failed" end
    local verifyOK, after = call(body, "getBumpType")
    if not verifyOK or after == BA.ANIMATION then return false, "brush animation remained active" end
    state.animationStarted = false
    return true
end

local function beginBrushing(body, context, job)
    local payload = job.payload
    local candidate, reason = exactSink(body, payload)
    if candidate == nil then return false, reason end
    local spot, spotError = adjacentSpot(body, payload, candidate)
    if spot == nil then return false, spotError end
    if not currentNearStand(body, payload) then return false, "Companion 2 is not at the sink stand square" end
    local brush, brushError = findItem(body, payload.brushId, payload.brushFullType)
    if brush == nil then return false, brushError end
    local faceOK = call(body, "faceLocationF", payload.sinkX + 0.5, payload.sinkY + 0.5)
    if not faceOK then return false, "Companion 2 could not face the sink" end
    local handsOK, handsError = prepareHands(body, job, brush)
    if not handsOK then return false, handsError end
    job.state.phase = "brushing"
    local startedAtTick = bridgeTick()
    local durationTicks, soundIntervalTicks, soundBase, timingError = brushTiming()
    if startedAtTick == nil then return false, "Original Bridge.time clock unavailable for brush animation" end
    if durationTicks == nil or soundIntervalTicks == nil or soundBase == nil then
        return false, timingError or "Original BrushTeeth timing is unavailable"
    end
    job.state.startedAtTick = startedAtTick
    job.state.soundAtTick = 0 -- Original starts brushSoundAt at zero
    job.state.durationTicks = durationTicks
    job.state.soundIntervalTicks = soundIntervalTicks
    job.state.durationMs = durationTicks * (1000 / 60) -- nominal display/test value only
    job.state.soundIntervalMs = soundIntervalTicks * (1000 / 60)
    job.state.soundBase = soundBase
    job.state.animationStarted = true
    local bumpSet = call(body, "setBumpType", BA.ANIMATION)
    if not bumpSet then return false, "BrushTeeth animation could not start" end
    local bumpOK, bump = call(body, "getBumpType")
    if not bumpOK or bump ~= BA.ANIMATION then return false, "BrushTeeth animation ownership not verified" end
    return true
end

local function validateBrushTask(body, context, job)
    local enabled, enabledError = brushEnabled()
    if not enabled then return false, enabledError end
    local valid, reason = validActorBody(body, true)
    if not valid then return false, reason end
    local safe, safetyError = threatIsSafe(body, job)
    if not safe then return false, safetyError end
    local left, cooldownError = cooldownLeft()
    if left == nil then return false, cooldownError end
    if left > 0 then return false, "brush cooldown active" end
    if type(job) ~= "table" or type(job.payload) ~= "table"
            or job.targetKey ~= job.payload.targetKey then
        return false, "task target key does not match sink payload"
    end
    local brush, brushError = findItem(body, job.payload.brushId, job.payload.brushFullType)
    if brush == nil then return false, brushError end
    local candidate, sinkError = exactSink(body, job.payload)
    if candidate == nil then return false, sinkError end
    local spot, spotError = adjacentSpot(body, job.payload, candidate)
    if spot == nil then return false, spotError end
    return true
end

local handler = {
    validate = function(body, context, job)
        local callOK, valid, reason = pcall(validateBrushTask, body, context, job)
        if not callOK then
            reason, valid = safeErrorText(valid), false
        end
        if valid ~= true then
            local discovery = D.SinkDiscovery
            local key = type(job) == "table" and type(job.payload) == "table"
                and job.payload.targetKey or nil
            if type(discovery) == "table" and type(discovery.release) == "function"
                    and type(key) == "string" then
                discovery.release(key, job.payload.bindingToken)
            end
        end
        return valid, reason
    end,

    start = function(body, context, job)
        local enabled, enabledError = brushEnabled()
        if not enabled then return false, enabledError end
        local valid, reason = validActorBody(body, true)
        if not valid then return false, reason end
        local safe, safetyError = threatIsSafe(body, job)
        if not safe then return false, safetyError end
        local candidate, sinkError = exactSink(body, job.payload)
        if candidate == nil then return false, sinkError end
        local spot, spotError = adjacentSpot(body, job.payload, candidate)
        if spot == nil then return false, spotError end
        job.state.phase = "approaching"
        job.state.targetKey = job.targetKey
        if type(D.stopSecondaryPath) ~= "function" then
            return false, "secondary path cleanup API unavailable"
        end
        local arrived, approachError = approachToSink(context, job)
        if arrived == true then
            local begun, beginError = beginBrushing(body, context, job)
            if not begun then return false, beginError end
            return "running"
        end
        if arrived == false then return "running" end
        return false, approachError or "secondary approach failed"
    end,

    update = function(body, context, job)
        local enabled, enabledError = brushEnabled()
        if not enabled then return false, enabledError end
        local valid, reason = validActorBody(body, false)
        if not valid then return false, reason end
        local safe, safetyError = threatIsSafe(body, job)
        if not safe then return false, safetyError end
        local state = job.state
        if type(state) ~= "table" or state.targetKey ~= job.targetKey then
            return false, "brush task state or target ownership is invalid"
        end
        local candidate, sinkError = exactSink(body, job.payload)
        if candidate == nil then return false, sinkError end
        -- The adjacent-tile finder is intentionally not called every frame.
        -- It is checked at enqueue/validate and once again on arrival; pathing
        -- owns intermediate obstacle changes without an extra 2D world scan.
        if state.phase == "approaching" then
            local arrived, approachError = approachToSink(context, job)
            if arrived == true then
                local begun, beginError = beginBrushing(body, context, job)
                if not begun then return false, beginError end
                return "running"
            end
            if arrived == false then return "running" end
            return false, approachError or "secondary approach failed"
        end
        if state.phase == "brushing" then
            if state.animationStarted ~= true or not finite(state.startedAtTick)
                    or state.startedAtTick < 0 or not finite(state.soundAtTick)
                    or state.soundAtTick < 0
                    or not integer(state.durationTicks, 600, 960)
                    or not integer(state.soundIntervalTicks, 1, 3600)
                    or type(state.soundBase) ~= "string" or #state.soundBase > 64 then
                return false, "brush animation lifecycle state is invalid"
            end
            if not currentNearStand(body, job.payload) then
                return false, "Companion 2 moved away from the reserved sink"
            end
            local bumpOK, bump = call(body, "getBumpType")
            if not bumpOK or bump ~= BA.ANIMATION then
                return false, "BrushTeeth animation ownership was lost"
            end
            local tick = bridgeTick()
            if tick == nil or tick < state.startedAtTick or tick < state.soundAtTick then
                return false, "Original Bridge.time clock reset or unavailable during brushing"
            end
            local elapsedTicks = (tick - state.startedAtTick) * fastForwardMultiplier()
            if not finite(elapsedTicks) or elapsedTicks < 0 then
                return false, "Original BrushTeeth elapsed tick calculation is invalid"
            end
            -- Original updates the sound timer before checking animation
            -- completion; preserve that ordering, including the final short SFX.
            if tick - state.soundAtTick >= state.soundIntervalTicks then
                local soundStopped, soundError = stopBrushSound(body, job)
                if not soundStopped then return false, soundError end
                playBrushSound(body, job, state.soundBase)
                state.soundAtTick = tick
            end
            if elapsedTicks < state.durationTicks then return "running" end
            local soundStopped, soundError = stopBrushSound(body, job)
            if not soundStopped then return false, soundError end
            if not clearOwnedAnimation(body, job) then
                return false, "brush animation cleanup pending"
            end
            -- Persist the phase before hand restoration. If a setter or JNI
            -- read fails, the next update retries restoration without requiring
            -- the BrushTeeth bump to still be active.
            state.phase = "restoring"
        end

        if state.phase == "restoring" then
            local handsOK, handsError = restoreHands(body, job)
            if not handsOK then return false, handsError end
            state.phase = "committing"
        end

        if state.phase ~= "committing" then
            return false, "brush completion phase is invalid"
        end
        -- Profile commits are independently retryable. Do not set a combined
        -- committed flag before either operation succeeds: TaskRuntime retries
        -- a failed update, and a premature flag would silently skip hygiene.
        local age = worldAgeHours()
        if age == nil then return false, "world-age clock unavailable at brush completion" end
        local sim = D.SimLife
        if type(sim) ~= "table" or type(sim.setCooldown) ~= "function"
                or type(sim.recordActivity) ~= "function" then
            return false, "Sim Life profile completion APIs unavailable"
        end
        if state.cooldownCommitted ~= true then
            if not finite(state.cooldownUntilWorldAge) then
                state.cooldownUntilWorldAge = age + BA.COOLDOWN_HOURS
            end
            if not finite(state.cooldownUntilWorldAge)
                    or state.cooldownUntilWorldAge < age then
                return false, "profile cooldown expiry is invalid"
            end
            local cooldownOK, cooldownResult, cooldownError = pcall(sim.setCooldown, 2,
                BA.COOLDOWN_KEY, state.cooldownUntilWorldAge)
            if not cooldownOK or cooldownResult ~= true then
                local attempts = finite(state.cooldownAttempts) and state.cooldownAttempts or 0
                if attempts < 2 then
                    state.cooldownAttempts = attempts + 1
                    return "running"
                end
                return false, "profile cooldown commit failed after bounded retries: "
                    .. safeErrorText(cooldownOK and cooldownError or cooldownResult)
            end
            state.cooldownCommitted = true
        end
        if state.activityCommitted ~= true then
            local activityOK, activityResult, activityError = pcall(sim.recordActivity,
                2, "brushing_teeth", "completed", "sink", job.payload.bindingToken)
            if not activityOK or activityResult ~= true then
                local attempts = finite(state.activityAttempts) and state.activityAttempts or 0
                if attempts < 2 then
                    state.activityAttempts = attempts + 1
                    return "running"
                end
                return false, "profile hygiene activity commit failed after bounded retries: "
                    .. safeErrorText(activityOK and activityError or activityResult)
            end
            state.activityCommitted = true
        end
        local discovery = D.SinkDiscovery
        local released, releaseError = releaseSinkBinding(discovery,
            job.payload.targetKey, job.payload.bindingToken)
        if not released then return false, "active sink identity binding release failed: " .. releaseError end
        state.phase = "completed"
        return "completed"
    end,

    cancel = function(body, context, job, reason)
        local state = type(job) == "table" and job.state or nil
        local discovery = D.SinkDiscovery
        local targetKey = type(job) == "table" and type(job.payload) == "table"
            and job.payload.targetKey or nil
        if type(state) ~= "table" then
            local payload = type(job) == "table" and type(job.payload) == "table"
                and job.payload or nil
            if payload == nil then return false, "sink binding payload unavailable during rollback" end
            local released, releaseError = releaseSinkBinding(discovery,
                targetKey, payload.bindingToken)
            if not released then return false, "sink binding rollback release failed: " .. releaseError end
            return true
        end
        local soundStopped, soundError = stopBrushSound(body, job)
        if not soundStopped then return false, soundError end
        if state.pathOwned == true then
            local stop = D.stopSecondaryPath
            if type(stop) ~= "function" then return false, "secondary path cleanup API unavailable" end
            local stopped, stopError = stop(2, context.identity.persistentId,
                context.identity.generation, job.payload.bindingToken)
            if stopped ~= true then
                state.phase = "cleanup-pending"
                return false
            end
            state.pathOwned = false
        end
        if not clearOwnedAnimation(body, job) then return false, "brush animation rollback pending" end
        local handsOK = restoreHands(body, job)
        if not handsOK then return false, "brush hand rollback pending" end
        local released, releaseError = releaseSinkBinding(discovery,
            targetKey, job.payload.bindingToken)
        if not released then return false, "active sink identity binding release failed: " .. releaseError end
        state.phase = "cancelled"
        return true
    end,
}

local RT = D.TaskRuntime
local registered = type(RT) == "table" and type(RT.register) == "function"
    and type(RT._handlers) == "table"
    and (RT._handlers[BA.TASK_KIND] ~= nil or RT.register(BA.TASK_KIND, handler) == true)
BA.registered = registered
if not registered then BA.registrationError = "task runtime unavailable or handler registration failed" end

function BA.enqueue(slot, radius)
    if slot ~= 2 then return false, "only Companion 2 may brush teeth autonomously" end
    local enabled, enabledError = brushEnabled()
    if not enabled then return false, enabledError end
    if not registered or type(RT.enqueue) ~= "function" then
        return false, BA.registrationError or "actor-owned Brush Teeth task unavailable"
    end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
        return false, "actor registry unavailable"
    end
    local resolveOK, record, status = pcall(registry.resolve, 2)
    if not resolveOK or status ~= "loaded" or type(record) ~= "table" then
        return false, "Companion 2 is not uniquely loaded"
    end
    local valid, validError = validActorBody(record.body, true)
    if not valid then return false, validError end
    local left, cooldownError = cooldownLeft()
    if left == nil then return false, cooldownError end
    if left > 0 then return false, "brush cooldown active" end
    local brush, brushError = BA.findBrush(record.body)
    if brush == nil then return false, brushError end
    local discovery = D.SinkDiscovery
    if type(discovery) ~= "table" or type(discovery.discover) ~= "function" then
        return false, "bounded sink discovery unavailable"
    end
    local scan, scanError = discovery.discover(record.body, {radius=radius or 5})
    if scan == nil then return false, scanError end
    local selected = nil
    for index = 1, #scan.candidates do
        local candidate = scan.candidates[index]
        local spot = discovery.resolveAdjacent(record.body, candidate)
        if spot ~= nil then
            selected = {candidate=candidate, spot=spot}
            break
        end
    end
    if selected == nil then return false, "no safe adjacent sink found" end
    local candidate, spot = selected.candidate, selected.spot
    local token, tokenError = newBindingToken(record)
    if token == nil then return false, tokenError end
    local payload = {
        sinkX=candidate.x, sinkY=candidate.y, sinkZ=candidate.z,
        objectIndex=candidate.objectIndex, targetKey=candidate.targetKey,
        bindingToken=token,
        standX=math.floor(spot.x), standY=math.floor(spot.y), standZ=spot.z,
        brushId=brush.itemId, brushFullType=brush.itemFullType,
    }
    local bound, bindingError = discovery.bindCandidate(candidate, token)
    if bound ~= true then return false, bindingError end
    local enqueueOK, queued, taskId = pcall(RT.enqueue, 2, record.persistentId,
        record.generation, BA.TASK_KIND, candidate.targetKey, payload, {timeoutMs=180000})
    if not enqueueOK then
        -- RT.enqueue may have committed the job before throwing from a later
        -- callback/log hook. Its acceptance state is therefore ambiguous:
        -- retain the object binding until the bounded TTL rather than allowing
        -- another task to bind the same live sink while the first job may run.
        return false, "TaskRuntime enqueue outcome is ambiguous; sink binding retained: "
            .. safeErrorText(queued)
    end
    if queued ~= true then
        -- An explicit rejection is the only result that proves no task owns
        -- this binding, so this is the safe release path.
        local released, releaseError = releaseSinkBinding(discovery, candidate.targetKey, token)
        if not released then
            return false, "TaskRuntime rejected enqueue but sink binding cleanup is pending: " .. releaseError
        end
        return false, taskId or "Brush Teeth task enqueue rejected"
    end
    if type(taskId) ~= "string" or taskId == "" then
        -- A true acceptance without a usable ID cannot be cancelled safely.
        -- Keep the binding until its bounded expiry; releasing it here could
        -- let a second task operate the same sink concurrently.
        return false, "TaskRuntime accepted Brush Teeth without a stable task ID; "
            .. "sink binding retained until expiry"
    end
    return true, taskId
end


-- Exact item-instance reservation foundation for future inventory transactions.
-- This is deliberately reservation-only: it does not move, equip, attach, or
-- delete items. Java wrappers remain transient and are never copied to task state.
local itemBindings = {}
local itemBindingSequence = 0
local MAX_ITEM_BINDINGS = 32

local function validTaskId(value)
    return type(value) == "string" and #value > 0 and #value <= 128
        and value:match("^[%w_:%-%.]+$") ~= nil
end

-- A lease acquired by this adapter must never be forgotten when validation
-- fails. Retry one transient release failure; if ownership is still exact but
-- cleanup remains unavailable, retain a private cleanup-only binding until the
-- coordinator confirms expiry/replacement. No Java wrapper is exposed.
local function releaseAcquiredLease(world, key, ownerId, generation, taskId,
        leaseToken, kind, root, container, itemId, fullType, item, containerItemId)
    local lastError = "lease cleanup rejected"
    for attempt = 1, 2 do
        local releaseOK, released, reason = pcall(world.release,
            key, ownerId, taskId, leaseToken)
        if releaseOK and released == true then return true end
        lastError = releaseOK and (type(reason) == "string" and reason
            or "lease cleanup rejected") or safeErrorText(released)
        if type(world.isReserved) ~= "function" then break end
        local stateOK, reserved, actualOwner, actualTask, expiresAt, actualToken =
            pcall(world.isReserved, key)
        if not stateOK then
            lastError = "lease cleanup state is unreadable: " .. safeErrorText(reserved)
            break
        end
        if reserved ~= true or actualOwner ~= ownerId or actualTask ~= taskId
                or actualToken ~= leaseToken then
            return true -- absent or replaced; never release a foreign lease
        end
        if not finite(expiresAt) then
            lastError = "owned lease expiry is unreadable"
            break
        end
    end
    itemBindingSequence = itemBindingSequence + 1
    if itemBindingSequence > 2147483646 then itemBindingSequence = 1 end
    local cleanupHandle = ownerId .. ":cleanup:" .. tostring(generation)
        .. ":" .. tostring(itemBindingSequence)
    if itemBindings[cleanupHandle] == nil then
        itemBindings[cleanupHandle] = {
            slot=2, kind=kind, persistentId=ownerId, generation=generation,
            taskId=taskId, targetKey=key, leaseToken=leaseToken,
            root=root, container=container, itemId=itemId, fullType=fullType,
            item=item, containerItemId=containerItemId, cleanupOnly=true,
        }
    end
    return false, "acquired lease cleanup retained for retry: " .. lastError
end

local function resolveInventoryActor(slot)
    if slot ~= 2 then return nil, nil, nil, nil, "only Companion 2 inventory is supported" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, nil, nil, nil, "actor registry context API unavailable"
    end
    local ok, record, status = pcall(registry.resolve, 2)
    if not ok or status ~= "loaded" or type(record) ~= "table" then
        return nil, nil, nil, nil, "Companion 2 is not uniquely loaded"
    end
    local readOK, body, persistentId, generation = pcall(function()
        return rawget(record, "body"), rawget(record, "persistentId"), rawget(record, "generation")
    end)
    if not readOK or body == nil or type(persistentId) ~= "string"
            or persistentId == "" or #persistentId > 128
            or persistentId:match("^[%w_:%-%.]+$") == nil
            or not integer(generation, 1, 2147483647) then
        return nil, nil, nil, nil, "Companion 2 identity is unreadable"
    end
    local contextOK, context, contextGeneration, contextId =
        pcall(registry.getContext, 2, persistentId, generation)
    if not contextOK or type(context) ~= "table" or contextGeneration ~= generation
            or contextId ~= persistentId then
        return nil, nil, nil, nil, "Companion 2 context is stale"
    end
    local identity = rawget(context, "identity")
    if type(identity) ~= "table" or rawget(identity, "slot") ~= 2
            or rawget(identity, "persistentId") ~= persistentId
            or rawget(identity, "generation") ~= generation then
        return nil, nil, nil, nil, "Companion 2 context identity mismatch"
    end
    return record, body, context, {persistentId=persistentId,generation=generation}, nil
end

local function inventoryActorStillCurrent(body, context, identity)
    local registry = D.Registry
    local ok, current, status = pcall(registry.resolve, 2)
    if not ok or status ~= "loaded" or type(current) ~= "table"
            or rawget(current, "body") ~= body
            or rawget(current, "persistentId") ~= identity.persistentId
            or rawget(current, "generation") ~= identity.generation then
        return false
    end
    local contextOK, currentContext, generation, persistentId =
        pcall(registry.getContext, 2, identity.persistentId, identity.generation)
    if not contextOK or currentContext ~= context or generation ~= identity.generation
            or persistentId ~= identity.persistentId then
        return false
    end
    local currentIdentity = rawget(currentContext, "identity")
    return type(currentIdentity) == "table"
        and rawget(currentIdentity, "slot") == 2
        and rawget(currentIdentity, "persistentId") == identity.persistentId
        and rawget(currentIdentity, "generation") == identity.generation
end

local function exactLeaseState(world, key, binding, token)
    if type(key) ~= "string" or type(binding) ~= "table"
            or type(world.isReserved) ~= "function" then
        return nil
    end
    local ok, reserved, ownerId, taskId, expiresAt, actualToken =
        pcall(world.isReserved, key)
    if not ok then return nil end
    if reserved ~= true then return false end
    local now = nowMs()
    if now == nil then return nil end
    return ownerId == binding.persistentId and taskId == binding.taskId
        and actualToken == token and finite(expiresAt) and expiresAt > now
end

local function pruneExpiredItemBindings(world)
    -- A target may already be leased by a NEW task after this binding's lease
    -- expired. "reserved == true" alone is not proof that this handle still
    -- owns the lease; compare owner, task and token before retaining wrappers.
    if type(world.prune) == "function" then pcall(world.prune) end
    if type(world.isReserved) ~= "function" then return end
    for handle, binding in pairs(itemBindings) do
        if type(binding) == "table" and type(binding.targetKey) == "string" then
            local itemState = exactLeaseState(world, binding.targetKey, binding, binding.leaseToken)
            if itemState == false then
                local gearState = false
                if type(binding.gearSlotKey) == "string" then
                    gearState = exactLeaseState(world, binding.gearSlotKey,
                        binding, binding.gearLeaseToken)
                end
                if gearState == false then
                    itemBindings[handle] = nil
                elseif gearState == true then
                    -- The item lease was replaced/lost but this handle still
                    -- owns its gear lease. Release only that exact token; never
                    -- touch a newer foreign lease on the item target.
                    local releaseOK, released = pcall(world.release,
                        binding.gearSlotKey, binding.persistentId,
                        binding.taskId, binding.gearLeaseToken)
                    if releaseOK and released == true then
                        itemBindings[handle] = nil
                    else
                        local afterState = exactLeaseState(world, binding.gearSlotKey,
                            binding, binding.gearLeaseToken)
                        if afterState == false then itemBindings[handle] = nil end
                    end
                end
                -- Unknown gear-lease state is retained: deleting the wrapper
                -- could strand a lease that this handle still owns.
            elseif itemState == true and type(binding.gearSlotKey) == "string" then
                local gearState = exactLeaseState(world, binding.gearSlotKey,
                    binding, binding.gearLeaseToken)
                if gearState == false then
                    binding.gearSlotKey, binding.gearLeaseToken = nil, nil
                    binding.gearSlotLocation, binding.gearSlotType, binding.gearProviderId = nil, nil, nil
                end
            end
            -- Unknown item-lease state is retained; fail closed on coordinator
            -- errors rather than discarding a wrapper needed for safe cleanup.
        end
    end
end

local function resolveGearSlot(body, item, location, slotType, providerId)
    local gear = rawget(_G, "BridgeGear")
    if type(gear) ~= "table" or type(gear.slotsFor) ~= "function"
            or type(gear.canAttach) ~= "function" then
        return false, "Original gear slot discovery API unavailable"
    end
    local canAttachOK, canAttach = pcall(gear.canAttach, item)
    if not canAttachOK or canAttach ~= true then
        return false, "item is not safely attachable"
    end
    local slotsOK, slots = pcall(gear.slotsFor, body, item)
    if not slotsOK or type(slots) ~= "table" then
        return false, "actor-scoped gear slot discovery failed"
    end
    local matched = false
    for i = 1, #slots do
        local candidate = slots[i]
        if type(candidate) == "table" and candidate.location == location
                and candidate.type == slotType and candidate.providerId == providerId then
            matched = true
            break
        end
    end
    if not matched then return false, "requested gear slot is not valid for this item and actor" end
    local itemAttachedOK, itemAttached = call(item, "getAttachedToModel")
    if not itemAttachedOK then return false, "item attachment model state is unreadable" end
    if itemAttached and itemAttached ~= "" then
        return false, "item is already attached to a model location"
    end
    local attachedOK, attached = call(body, "getAttachedItem", location)
    if not attachedOK then return false, "actor attachment slot state is unreadable" end
    if attached ~= nil then return false, "actor attachment slot is already occupied" end
    return true
end

local function transientItemBindingCount()
    local count = 0
    for _ in pairs(itemBindings) do count = count + 1 end
    return count
end

-- Reserve an exact destination container. Pass nil for Companion 2's root
-- inventory or the owning InventoryContainer item's stable world ID for a bag.
-- This function never inserts, removes, or moves an item.
function BA.reserveContainer(slot, containerItemId, taskId, durationMs)
    if slot ~= 2 then return false, "only Companion 2 inventory may be reserved" end
    if containerItemId ~= nil and not integer(containerItemId, 0, 2147483647) then
        return false, "invalid destination container item identity"
    end
    if not validTaskId(taskId) then return false, "invalid destination task identity" end
    if durationMs == nil then durationMs = 30000 end
    if not integer(durationMs, 1000, 300000) then
        return false, "destination reservation duration outside safe bounds"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.acquire) ~= "function"
            or type(world.release) ~= "function" then
        return false, "shared world coordinator unavailable"
    end
    pruneExpiredItemBindings(world)
    local count = transientItemBindingCount()
    if count >= MAX_ITEM_BINDINGS then return false, "transient inventory binding capacity reached" end
    local record, body, context, identity, actorError = resolveInventoryActor(slot)
    if record == nil then return false, actorError end
    local root, rootError = inventoryOf(body)
    if root == nil then return false, "Companion 2 root inventory unavailable: " .. safeErrorText(rootError) end

    local destination, ownerItem, containerFullType = root.container, nil, nil
    if containerItemId ~= nil then
        local foundCount = 0
        local walked, walkError = walkInventory(body, function(item, itemIdentityValue)
            if itemIdentityValue.itemId == containerItemId then
                local instanceOK, isContainer = pcall(rawget(_G, "instanceof"), item, "InventoryContainer")
                if not instanceOK or isContainer ~= true then
                    return false, "destination item is not a verified InventoryContainer"
                end
                local childOK, child = call(item, "getInventory")
                if not childOK or child == nil then return false, "destination child inventory unavailable" end
                local outerOK, outermost = call(child, "getOutermostContainer")
                if not outerOK or outermost ~= root.container then
                    return false, "destination container is not owned by Companion 2"
                end
                foundCount = foundCount + 1
                if foundCount > 1 then return false, "destination container identity is ambiguous" end
                destination, ownerItem, containerFullType = child, item, itemIdentityValue.itemFullType
            end
            return true
        end, root.container)
        if not walked then return false, walkError end
        if foundCount ~= 1 then return false, "exact destination container is not in Companion 2 inventory" end
    end
    if not inventoryActorStillCurrent(body, context, identity) then
        return false, "Companion 2 identity changed before destination reservation"
    end
    local rootAfter, rootAfterError = inventoryOf(body)
    if rootAfter == nil or rootAfter.container ~= root.container then
        return false, "Companion 2 root inventory changed before destination reservation: "
            .. safeErrorText(rootAfterError)
    end
    -- A nested container is owned by its InventoryContainer item. Share the
    -- same item resource key so another task cannot move the bag while a task
    -- is reserving or mutating its contents.
    local targetKey = containerItemId == nil
        and ("inventory-container:" .. identity.persistentId .. ":root")
        or ("inventory-item:" .. identity.persistentId .. ":" .. tostring(containerItemId))
    for _, existingBinding in pairs(itemBindings) do
        if type(existingBinding) == "table" and existingBinding.targetKey == targetKey
                and existingBinding.taskId == taskId then
            return false, "this task already has a transient binding for the destination"
        end
    end
    local acquiredOK, acquired, status, leaseToken =
        pcall(world.acquire, targetKey, identity.persistentId, taskId, durationMs)
    if not acquiredOK or acquired ~= true or not integer(leaseToken, 1, 9007199254740991) then
        return false, acquiredOK and (status or "destination reservation rejected")
            or ("destination reservation failed: " .. safeErrorText(acquired))
    end
    local rootVerify, rootVerifyError = inventoryOf(body)
    local stillOwned = true
    if ownerItem ~= nil then
        local ownerContainerOK, ownerContainer = call(ownerItem, "getContainer")
        local ownerOuterOK, ownerOuter = false, nil
        if ownerContainerOK and ownerContainer ~= nil then
            ownerOuterOK, ownerOuter = call(ownerContainer, "getOutermostContainer")
        end
        local ownerIdOK, ownerId = call(ownerItem, "getID")
        local ownerTypeOK, ownerType = call(ownerItem, "getFullType")
        local childVerifyOK, childVerify = call(ownerItem, "getInventory")
        local outerVerifyOK, outerVerify = false, nil
        if childVerifyOK then
            outerVerifyOK, outerVerify = call(childVerify, "getOutermostContainer")
        end
        stillOwned = ownerContainerOK and ownerContainer ~= nil
            and ownerOuterOK and ownerOuter == root.container
            and ownerIdOK and ownerId == containerItemId
            and ownerTypeOK and ownerType == containerFullType
            and childVerifyOK and childVerify == destination
            and outerVerifyOK and outerVerify == root.container
    end
    if not inventoryActorStillCurrent(body, context, identity)
            or rootVerify == nil or rootVerify.container ~= root.container or not stillOwned then
        local cleaned, cleanupError = releaseAcquiredLease(world, targetKey,
            identity.persistentId, identity.generation, taskId, leaseToken,
            "container", root.container, destination, nil, containerFullType, nil, containerItemId)
        return false, "destination identity, root inventory or ownership changed during reservation"
            .. (cleaned and "" or "; " .. cleanupError)
    end
    itemBindingSequence = itemBindingSequence + 1
    if itemBindingSequence > 2147483646 then itemBindingSequence = 1 end
    local handle = identity.persistentId .. ":container:" .. tostring(identity.generation)
        .. ":" .. tostring(itemBindingSequence)
    if itemBindings[handle] ~= nil then
        local cleaned, cleanupError = releaseAcquiredLease(world, targetKey,
            identity.persistentId, identity.generation, taskId, leaseToken,
            "container", root.container, destination, nil, containerFullType, nil, containerItemId)
        return false, "transient destination binding token collision"
            .. (cleaned and "" or "; " .. cleanupError)
    end
    itemBindings[handle] = {
        slot=2, kind="container", persistentId=identity.persistentId,
        generation=identity.generation, containerItemId=containerItemId,
        fullType=containerFullType, taskId=taskId, targetKey=targetKey,
        leaseToken=leaseToken, root=root.container,
        container=destination, ownerItem=ownerItem,
    }
    return true, {handle=handle,containerItemId=containerItemId,
        persistentId=identity.persistentId,generation=identity.generation}
end

-- Returns a primitive reservation handle. The actual item/container wrappers
-- are held only in this module-local table and expire through the coordinator.
function BA.reserveItem(slot, itemId, fullType, taskId, durationMs)
    if slot ~= 2 then return false, "only Companion 2 inventory may be reserved" end
    if not integer(itemId, 0, 2147483647) or type(fullType) ~= "string"
            or fullType == "" or #fullType > 128 or not validTaskId(taskId) then
        return false, "invalid item or task identity"
    end
    if durationMs == nil then durationMs = 30000 end
    if not integer(durationMs, 1000, 300000) then
        return false, "item reservation duration outside safe bounds"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.acquire) ~= "function"
            or type(world.release) ~= "function" then
        return false, "shared world coordinator unavailable"
    end
    pruneExpiredItemBindings(world)
    local bindingCount = transientItemBindingCount()
    if bindingCount >= MAX_ITEM_BINDINGS then
        return false, "transient item binding capacity reached"
    end
    local record, body, context, identity, actorError = resolveInventoryActor(slot)
    if record == nil then return false, actorError end
    local root, rootError = inventoryOf(body)
    if root == nil then return false, "Companion 2 root inventory unavailable: " .. safeErrorText(rootError) end
    local foundItem, foundContainer = nil, nil
    local walked, walkError = walkInventory(body, function(item, itemIdentityValue)
        if itemIdentityValue.itemId == itemId and itemIdentityValue.itemFullType == fullType then
            if foundItem ~= nil then return false, "item identity is ambiguous" end
            local containerOK, container = call(item, "getContainer")
            if not containerOK or container == nil then return false, "item container is unreadable" end
            foundItem, foundContainer = item, container
        end
        return true
    end, root.container)
    if not walked then return false, walkError end
    if foundItem == nil then return false, "exact item is not owned by Companion 2" end
    if not inventoryActorStillCurrent(body, context, identity) then
        return false, "Companion 2 identity changed before item reservation"
    end
    local rootAfter, rootAfterError = inventoryOf(body)
    if rootAfter == nil or rootAfter.container ~= root.container then
        return false, "Companion 2 root inventory changed before item reservation: "
            .. safeErrorText(rootAfterError)
    end
    local targetKey = "inventory-item:" .. identity.persistentId .. ":" .. tostring(itemId)
    -- WorldCoordinator renews a lease for the same owner/task. Creating a second
    -- wrapper handle for that renewed lease would let one handle release the
    -- other, so reject duplicate local bindings before calling acquire().
    for _, existingBinding in pairs(itemBindings) do
        if type(existingBinding) == "table" and existingBinding.targetKey == targetKey
                and existingBinding.taskId == taskId then
            return false, "this task already has a transient binding for the item"
        end
    end
    local acquiredOK, acquired, status, leaseToken =
        pcall(world.acquire, targetKey, identity.persistentId, taskId, durationMs)
    if not acquiredOK or acquired ~= true or not integer(leaseToken, 1, 9007199254740991) then
        return false, acquiredOK and (status or "item reservation rejected")
            or ("item reservation failed: " .. safeErrorText(acquired))
    end
    -- Revalidate the exact wrapper and its current container after acquiring the
    -- lease. A concurrent move or chunk replacement invalidates the reservation.
    local currentContainerOK, currentContainer = call(foundItem, "getContainer")
    local currentIdOK, currentId = call(foundItem, "getID")
    local currentTypeOK, currentType = call(foundItem, "getFullType")
    local rootVerify, rootVerifyError = inventoryOf(body)
    if not inventoryActorStillCurrent(body, context, identity)
            or rootVerify == nil or rootVerify.container ~= root.container
            or not currentContainerOK or currentContainer ~= foundContainer
            or not currentIdOK or currentId ~= itemId
            or not currentTypeOK or currentType ~= fullType then
        local cleaned, cleanupError = releaseAcquiredLease(world, targetKey,
            identity.persistentId, identity.generation, taskId, leaseToken,
            "item", root.container, foundContainer, itemId, fullType, foundItem, nil)
        return false, "item identity, root inventory or ownership changed during reservation"
            .. (cleaned and "" or "; " .. cleanupError)
    end
    itemBindingSequence = itemBindingSequence + 1
    if itemBindingSequence > 2147483646 then itemBindingSequence = 1 end
    local handle = identity.persistentId .. ":item:" .. tostring(identity.generation)
        .. ":" .. tostring(itemBindingSequence)
    if itemBindings[handle] ~= nil then
        local cleaned, cleanupError = releaseAcquiredLease(world, targetKey,
            identity.persistentId, identity.generation, taskId, leaseToken,
            "item", root.container, foundContainer, itemId, fullType, foundItem, nil)
        return false, "transient item binding token collision"
            .. (cleaned and "" or "; " .. cleanupError)
    end
    itemBindings[handle] = {
        slot=2, kind="item", persistentId=identity.persistentId, generation=identity.generation,
        itemId=itemId, fullType=fullType, taskId=taskId, targetKey=targetKey,
        leaseToken=leaseToken, root=root.container, container=foundContainer,
        item=foundItem,
    }
    return true, {handle=handle,itemId=itemId,itemFullType=fullType,
        persistentId=identity.persistentId,generation=identity.generation}
end

-- Add an actor-scoped gear-slot lease to an already reserved exact item.
-- Slot discovery is read-only and receives the explicit Companion 2 body.
function BA.reserveGearSlot(slot, itemHandle, location, slotType, providerId, taskId, durationMs)
    if slot ~= 2 or type(itemHandle) ~= "string" or #itemHandle == 0 or #itemHandle > 256 then
        return false, "invalid Companion 2 item reservation handle"
    end
    if type(location) ~= "string" or location == "" or #location > 100 or location:find("[%c]") then
        return false, "invalid gear attachment location"
    end
    if type(slotType) ~= "string" or slotType == "" or #slotType > 128 or slotType:find("[%c]") then
        return false, "invalid gear attachment slot type"
    end
    if providerId ~= nil and not integer(providerId, 0, 2147483647) then
        return false, "invalid gear provider identity"
    end
    if not validTaskId(taskId) then return false, "invalid gear task identity" end
    local cleanupWorld = D.WorldCoordinator
    if type(cleanupWorld) == "table" then pruneExpiredItemBindings(cleanupWorld) end
    local binding = itemBindings[itemHandle]
    if type(binding) ~= "table" or binding.kind ~= "item" or binding.taskId ~= taskId then
        return false, "gear reservation requires this task's exact item reservation"
    end
    if type(binding.gearSlotKey) == "string" then
        return false, "this item reservation already owns a gear slot lease"
    end
    local itemValid, itemState = BA.validateInventoryReservation(slot, itemHandle)
    if not itemValid then return false, itemState end
    local record, body, context, identity, actorError = resolveInventoryActor(slot)
    if record == nil or identity.persistentId ~= binding.persistentId
            or identity.generation ~= binding.generation then
        return false, actorError or "Companion 2 identity changed before gear reservation"
    end
    local slotValid, slotError = resolveGearSlot(body, binding.item, location, slotType, providerId)
    if not slotValid then return false, slotError end
    local now = nowMs()
    if now == nil or not finite(itemState.expiresAt) then
        return false, "item reservation clock or expiry unavailable for gear reservation"
    end
    local remaining = itemState.expiresAt - now
    if durationMs == nil then durationMs = math.min(30000, math.floor(remaining)) end
    if not integer(durationMs, 1000, 300000) or durationMs > remaining then
        return false, "gear lease duration must fit within the existing item lease"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.acquire) ~= "function"
            or type(world.release) ~= "function" then
        return false, "shared world coordinator acquisition API unavailable"
    end
    local targetKey = "gear-slot:" .. identity.persistentId .. ":" .. location
    local acquiredOK, acquired, status, leaseToken =
        pcall(world.acquire, targetKey, identity.persistentId, taskId, durationMs)
    if not acquiredOK or acquired ~= true or not integer(leaseToken, 1, 9007199254740991) then
        return false, acquiredOK and (status or "gear slot already reserved")
            or ("gear slot reservation failed: " .. safeErrorText(acquired))
    end
    binding.gearSlotKey = targetKey
    binding.gearLeaseToken = leaseToken
    binding.gearSlotLocation = location
    binding.gearSlotType = slotType
    binding.gearProviderId = providerId
    local postValid, postState = BA.validateInventoryReservation(slot, itemHandle)
    if not postValid then
        local releaseOK, released, reason =
            pcall(world.release, targetKey, identity.persistentId, taskId, leaseToken)
        if releaseOK and released == true then
            binding.gearSlotKey, binding.gearLeaseToken = nil, nil
            binding.gearSlotLocation, binding.gearSlotType, binding.gearProviderId = nil, nil, nil
        else
            local stateOK, stillReserved = false, nil
            if type(world.isReserved) == "function" then
                stateOK, stillReserved = pcall(world.isReserved, targetKey)
            end
            if stateOK and stillReserved == false then
                binding.gearSlotKey, binding.gearLeaseToken = nil, nil
                binding.gearSlotLocation, binding.gearSlotType, binding.gearProviderId = nil, nil, nil
            else
                return false, tostring(postState) .. "; gear lease cleanup pending: "
                    .. (releaseOK and tostring(reason) or safeErrorText(released))
            end
        end
        return false, postState
    end
    return true, {
        handle=itemHandle, gearSlotLocation=location,
        gearSlotType=slotType, gearProviderId=providerId,
        persistentId=identity.persistentId, generation=identity.generation,
        leaseToken=leaseToken,
    }
end

-- Re-resolve a reservation against the current actor tree and exact live lease.
-- This exposes primitive metadata only; Java wrappers remain module-private.
function BA.validateInventoryReservation(slot, handle)
    if slot ~= 2 or type(handle) ~= "string" or #handle == 0 or #handle > 256 then
        return false, "invalid inventory reservation handle"
    end
    local binding = itemBindings[handle]
    if type(binding) ~= "table" or binding.slot ~= 2 then
        return false, "inventory reservation binding unavailable"
    end
    local record, body, context, identity, actorError = resolveInventoryActor(slot)
    if record == nil or identity.persistentId ~= binding.persistentId
            or identity.generation ~= binding.generation then
        return false, actorError or "inventory reservation actor identity changed"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.isReserved) ~= "function" then
        return false, "shared world coordinator validation API unavailable"
    end
    local leaseOK, reserved, ownerId, taskId, expiresAt, leaseToken =
        pcall(world.isReserved, binding.targetKey)
    local now = nowMs()
    if not leaseOK then return false, "inventory reservation lease lookup threw" end
    if reserved ~= true then return false, "inventory reservation lease is absent" end
    if ownerId ~= binding.persistentId then return false, "inventory reservation lease owner mismatch" end
    if taskId ~= binding.taskId then return false, "inventory reservation lease task mismatch" end
    if leaseToken ~= binding.leaseToken then return false, "inventory reservation lease token mismatch" end
    if not finite(expiresAt) then return false, "inventory reservation lease expiry is unreadable" end
    if now == nil then return false, "monotonic clock unavailable for inventory reservation validation" end
    if expiresAt <= now then return false, "inventory reservation lease expired" end
    local root, rootError = inventoryOf(body)
    if root == nil or root.container ~= binding.root then
        return false, "inventory reservation root container changed: " .. safeErrorText(rootError)
    end
    local resolvedItem, resolvedContainer, resolvedOwner = nil, nil, nil
    if binding.kind == "item" then
        local walked, walkError = walkInventory(body, function(item, itemIdentityValue)
            if itemIdentityValue.itemId == binding.itemId
                    and itemIdentityValue.itemFullType == binding.fullType then
                if resolvedItem ~= nil then return false, "reserved item identity is ambiguous" end
                local containerOK, container = call(item, "getContainer")
                if not containerOK or container ~= binding.container then
                    return false, "reserved item moved from its exact source container"
                end
                resolvedItem, resolvedContainer = item, container
            end
            return true
        end, root.container)
        if not walked then return false, walkError end
        if resolvedItem == nil then return false, "reserved item no longer exists in Companion 2 inventory" end
        binding.item = resolvedItem
    elseif binding.kind == "container" then
        if binding.containerItemId == nil then
            resolvedContainer = root.container
        else
            local walked, walkError = walkInventory(body, function(item, itemIdentityValue)
                if itemIdentityValue.itemId == binding.containerItemId
                        and itemIdentityValue.itemFullType == binding.fullType then
                    if resolvedOwner ~= nil then return false, "reserved container identity is ambiguous" end
                    local instanceOK, isContainer = pcall(rawget(_G, "instanceof"), item, "InventoryContainer")
                    if not instanceOK or isContainer ~= true then
                        return false, "reserved destination is no longer an InventoryContainer"
                    end
                    local childOK, child = call(item, "getInventory")
                    local outerOK, outer = false, nil
                    if childOK then outerOK, outer = call(child, "getOutermostContainer") end
                    if not childOK or child ~= binding.container
                            or not outerOK or outer ~= root.container then
                        return false, "reserved nested container identity or ownership changed"
                    end
                    resolvedOwner, resolvedContainer = item, child
                end
                return true
            end, root.container)
            if not walked then return false, walkError end
            if resolvedOwner == nil then return false, "reserved destination container no longer exists" end
            binding.ownerItem = resolvedOwner
        end
        if resolvedContainer ~= binding.container then
            return false, "reserved destination container wrapper changed"
        end
    else
        return false, "unknown inventory reservation binding kind"
    end
    local gearExpiresAt = nil
    if type(binding.gearSlotKey) == "string" then
        if binding.kind ~= "item" or type(binding.gearSlotLocation) ~= "string"
                or type(binding.gearSlotType) ~= "string" then
            return false, "gear reservation binding metadata is corrupt"
        end
        local gearLeaseOK, gearReserved, gearOwner, gearTask, gearExpires, gearToken =
            pcall(world.isReserved, binding.gearSlotKey)
        if not gearLeaseOK then return false, "gear slot lease lookup threw" end
        if gearReserved ~= true then return false, "gear slot lease is absent" end
        if gearOwner ~= binding.persistentId then return false, "gear slot lease owner mismatch" end
        if gearTask ~= binding.taskId then return false, "gear slot lease task mismatch" end
        if gearToken ~= binding.gearLeaseToken then return false, "gear slot lease token mismatch" end
        if not finite(gearExpires) or now == nil or gearExpires <= now then
            return false, "gear slot lease expired or has unreadable expiry"
        end
        gearExpiresAt = gearExpires
        local slotValid, slotError = resolveGearSlot(body, binding.item,
            binding.gearSlotLocation, binding.gearSlotType, binding.gearProviderId)
        if not slotValid then return false, slotError end
    end
    local finalNow = nowMs()
    if finalNow == nil or expiresAt <= finalNow then
        return false, "inventory reservation lease expired during validation"
    end
    if gearExpiresAt ~= nil and gearExpiresAt <= finalNow then
        return false, "gear slot lease expired during validation"
    end
    if not inventoryActorStillCurrent(body, context, identity) then
        return false, "Companion 2 identity changed during reservation validation"
    end
    local rootAfter, rootAfterError = inventoryOf(body)
    if rootAfter == nil or rootAfter.container ~= binding.root then
        return false, "Companion 2 root changed during reservation validation: "
            .. safeErrorText(rootAfterError)
    end
    return true, {
        kind=binding.kind, persistentId=binding.persistentId,
        generation=binding.generation, taskId=binding.taskId,
        itemId=binding.itemId, fullType=binding.fullType,
        containerItemId=binding.containerItemId,
        gearSlotLocation=binding.gearSlotLocation,
        gearSlotType=binding.gearSlotType, gearProviderId=binding.gearProviderId,
        gearLeaseToken=binding.gearLeaseToken,
        leaseToken=binding.leaseToken, expiresAt=expiresAt,
    }
end

function BA.releaseInventoryReservation(slot, handle)
    if slot ~= 2 or type(handle) ~= "string" or #handle == 0 or #handle > 256 then
        return false, "invalid item reservation handle"
    end
    local binding = itemBindings[handle]
    if type(binding) ~= "table" or binding.slot ~= 2 then
        return false, "item reservation binding unavailable or already released"
    end
    local record, body, context, identity, actorError = resolveInventoryActor(slot)
    if record == nil or identity.persistentId ~= binding.persistentId
            or identity.generation ~= binding.generation then
        return false, actorError or "item reservation actor identity changed"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.release) ~= "function" then
        return false, "shared world coordinator release API unavailable"
    end
    if type(binding.gearSlotKey) == "string" then
        local gearOK, gearReleased, gearReason = pcall(world.release,
            binding.gearSlotKey, binding.persistentId, binding.taskId, binding.gearLeaseToken)
        if not gearOK or gearReleased ~= true then
            local stateOK, stillReserved = false, nil
            if type(world.isReserved) == "function" then
                stateOK, stillReserved = pcall(world.isReserved, binding.gearSlotKey)
            end
            if not stateOK or stillReserved ~= false then
                return false, gearOK and (gearReason or "gear slot lease release rejected")
                    or ("gear slot lease release threw: " .. safeErrorText(gearReleased))
            end
        end
        binding.gearSlotKey, binding.gearLeaseToken = nil, nil
        binding.gearSlotLocation, binding.gearSlotType, binding.gearProviderId = nil, nil, nil
    end
    local ok, released, reason = pcall(world.release, binding.targetKey,
        binding.persistentId, binding.taskId, binding.leaseToken)
    if not ok or released ~= true then
        local stateOK, stillReserved = false, nil
        if type(world.isReserved) == "function" then
            stateOK, stillReserved = pcall(world.isReserved, binding.targetKey)
        end
        if not stateOK or stillReserved ~= false then
            return false, ok and (reason or "item lease release rejected")
                or ("item lease release threw: " .. safeErrorText(released))
        end
    end
    itemBindings[handle] = nil
    return true
end

-- Backward-compatible name for the item-only first reservation API; both
-- item and container handles now use the same exact-token release implementation.
BA.releaseItemReservation = BA.releaseInventoryReservation

print("[DualCompanion] actor-owned Brush Teeth adapter loaded (v" .. tostring(BA.VERSION) .. ")")
