local T = BridgeTask
local K = T.K
local U = T.U
local S = T.S
local waterPourStart = T.waterPourStartFn
local waterPourStep = T.waterPourStep
local waterStopSound = T.waterStopSound
local holdFillItem = T.holdFillItem

BridgeTask.kinds.refuelGenerator = {}

BridgeTask.kinds.refuelGenerator.unavailableSpeech = "JobFillNothing"

local REFUEL_REACH = 1.45

local function refuelGeneratorAt(target)
    if target == nil then return nil end
    local gen = nil
    pcall(function()
        local sq = getCell():getGridSquare(target.x, target.y, target.z)
        if sq == nil then return end
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            local o = objects:get(i)
            if o ~= nil and instanceof(o, "IsoGenerator") then gen = o break end
        end
    end)
    return gen
end

local function refuelPetrolCan(body)
    local found = nil
    pcall(function()
        for _, it in ipairs(BridgeInventoryScan.items(body, { excludeWorn = true })) do
            local fc = nil
            pcall(function() fc = it:getFluidContainer() end)
            if fc ~= nil and fc:contains(Fluid.Petrol) == true and fc:getAmount() > 0 then
                found = it
                break
            end
        end
    end)
    return found
end

function BridgeTask.kinds.refuelGenerator.available(body, scope, opts)
    if opts ~= nil and opts.item ~= nil then
        local fc = nil
        pcall(function() fc = opts.item:getFluidContainer() end)
        if fc ~= nil and fc:contains(Fluid.Petrol) == true and fc:getAmount() > 0 then return true end
    end
    return refuelPetrolCan(body) ~= nil
end

function BridgeTask.kinds.refuelGenerator.missing(body)
    return nil
end

function BridgeTask.kinds.refuelGenerator.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    return BridgeTask.refuelUpdate(body)
end

function BridgeTask.kinds.refuelGenerator.leave(body)
    BridgeTask.refuelLeave(body)
end

local function refuelPourApply(body, T)
    local gen = T.generator
    local item = T.waterContainer
    if gen == nil or item == nil then return "skip" end
    local fc = nil
    pcall(function() fc = item:getFluidContainer() end)
    if fc == nil then return "skip" end
    local have = 0
    pcall(function() have = tonumber(fc:getAmount()) or 0 end)
    local free = 0
    pcall(function() free = (tonumber(gen:getMaxFuel()) or 0) - (tonumber(gen:getFuel()) or 0) end)
    local amount = math.min(have, free)
    if amount <= 0 then
        T.waterPhase = nil
        T.phase = nil
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return "done"
    end
    if Bridge ~= nil and Bridge.mp == true then
        BridgeTask.refuelSeq = (BridgeTask.refuelSeq or 0) + 1
        local id = BridgeTask.refuelSeq
        BridgeTask.refuelPending = {
            id = id,
            gen = gen,
            item = item,
            itemId = item:getID(),
            amount = amount,
            fuel = gen:getFuel(),
            at = Bridge.time,
        }
        BridgeTask.refuelPendingAt = Bridge.time
        local ok = false
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "refuelGenerator",
                { id = id, x = T.current.x, y = T.current.y, z = T.current.z, amount = amount })
            ok = true
        end)
        if not ok then
            BridgeTask.refuelPending = nil
            BridgeTask.refuelPendingAt = nil
            T.waterPhase = nil
            T.phase = nil
            T.waterPourStart = nil
            T.waterPourSpan = nil
            return "skip"
        end
        T.waterPhase = "wait"
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return "wait"
    end
    pcall(function() fc:adjustAmount(have - amount) end)
    pcall(function() gen:setFuel((tonumber(gen:getFuel()) or 0) + amount) end)
    pcall(function() gen:sync() end)
    pcall(function() item:syncItemFields() end)
    pcall(function() sendItemStats(item) end)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    T.waterPhase = nil
    T.phase = nil
    T.waterPourStart = nil
    T.waterPourSpan = nil
    return "done"
end

function BridgeTask.refuelUpdate(body)
    local T = BridgeTask.refuel
    if T == nil or body == nil then return BridgeTask.finish() end
    if T.failed == true then
        T.failed = nil
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    local target = BridgeTask.current
    if target == nil then return BridgeTask.finish() end
    local gen = refuelGeneratorAt(target)
    if gen == nil then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    T.generator = gen
    local pct = 100
    pcall(function() pct = tonumber(gen:getFuelPercentage()) or 100 end)
    if pct >= 100 then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    if BridgeTask.refuelPending ~= nil then
        if Bridge.time - (BridgeTask.refuelPendingAt or Bridge.time) > (20 * K.SECOND) then
            BridgeTask.refuelPending = nil
            BridgeTask.refuelPendingAt = nil
            T.waterPhase = nil
            T.phase = nil
            Bridge.speak("JobFillNothing")
            return BridgeTask.finish()
        end
        return true
    end
    if T.waterPhase == "wait" then
        T.waterPhase = nil
        T.phase = nil
    end
    if T.waterPhase == "pour" then
        local res = waterPourStep(body, T, refuelPourApply)
        if res == "wait" or res == true then return true end
        if res == "done" then
            BridgeTask.markDone()
            return BridgeTask.finish()
        end
        if res == "skip" then
            Bridge.speak("JobFillNothing")
            return BridgeTask.finish()
        end
        return true
    end
    local walk = BridgeTask.walkTo(body, { x = target.x, y = target.y, z = target.z }, REFUEL_REACH, false)
    if walk == "unreachable" then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    if walk ~= "arrived" then return true end
    pcall(function() BridgeMove.stopPath(body) end)
    T.forceIdle(body)
    local item = T.waterContainer
    if item == nil then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    local fc = nil
    pcall(function() fc = item:getFluidContainer() end)
    if fc == nil then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    local have = 0
    pcall(function() have = tonumber(fc:getAmount()) or 0 end)
    if have <= 0 then
        Bridge.speak("JobFillNothing")
        return BridgeTask.finish()
    end
    T.waterUses = math.max(1, math.ceil(have))
    waterPourStart(body, T, target, "GeneratorAddFuel")
    return true
end

function BridgeTask.refuelGeneratorResult(args)
    local pending = BridgeTask.refuelPending
    if pending == nil or args == nil then return end
    if tostring(args.id) ~= tostring(pending.id) then return end
    BridgeTask.refuelPending = nil
    BridgeTask.refuelPendingAt = nil
    local T = BridgeTask.refuel
    if T == nil then return end
    if args.ok ~= true then
        T.failed = true
        T.waterPhase = nil
        T.phase = nil
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return
    end
    local added = tonumber(args.added) or 0
    if added > 0 then
        local item = pending.item
        if item ~= nil and (pending.itemId == nil or item:getID() == pending.itemId) then
            local fc = nil
            pcall(function() fc = item:getFluidContainer() end)
            if fc ~= nil then
                pcall(function() fc:adjustAmount(math.max(0, fc:getAmount() - added)) end)
                pcall(function() item:syncItemFields() end)
                pcall(function() sendItemStats(item) end)
            end
        end
    end
    T.waterPhase = nil
    T.phase = nil
    T.waterPourStart = nil
    T.waterPourSpan = nil
end

function BridgeTask.refuelLeave(body)
    local T = BridgeTask.refuel
    if T ~= nil then waterStopSound(body, T) end
    pcall(function() BridgeGardening.clearAnim(body) end)
    pcall(function() BridgeTask.clearChop(body) end)
    BridgeTask.refuel = nil
    BridgeTask.refuelPending = nil
    BridgeTask.refuelPendingAt = nil
    if body ~= nil then
        pcall(function() body:setVariable("PourType", "") end)
        pcall(function() body:setVariable("PerformingAction", "") end)
    end
end
