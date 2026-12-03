local T = BridgeTask
local U = T.U

BridgeTask.kinds.emptyFluid = {}

BridgeTask.kinds.emptyFluid.noTargets = true

BridgeTask.kinds.emptyFluid.unavailableSpeech = "JobEmptyNothing"

local function emptyTicksFor(amount, item)
    local ms = nil
    pcall(function()
        local perLiter = FluidUtil.getTransferActionTimePerLiter()
        local minTime = FluidUtil.getMinTransferActionTime()
        if type(perLiter) == "number" and perLiter > 0 then ms = (amount or 0) * perLiter end
        local rate = 0
        pcall(function() rate = item:getFluidContainer():getTransferRate() end)
        if type(ms) == "number" and type(rate) == "number" and rate > 0 then ms = ms / rate end
        if type(minTime) == "number" and (ms == nil or ms < minTime) then ms = minTime end
    end)
    if type(ms) ~= "number" then
        ms = (amount or 0) * (BridgeTask.EMPTY_UNIT_TICKS or 100) + (BridgeTask.EMPTY_BASE_TICKS or 30)
    end
    local ticks = math.floor(ms)
    if ticks < (BridgeTask.EMPTY_MIN_TICKS or 60) then ticks = BridgeTask.EMPTY_MIN_TICKS or 60 end
    return ticks
end

local function emptySoundStop(body)
    local emitter = BridgeTask.emptyEmitter
    local snd = BridgeTask.emptySound
    BridgeTask.emptyEmitter, BridgeTask.emptySound = nil, nil
    if snd == nil then return end
    if emitter ~= nil then
        pcall(function() emitter:stopSound(snd) end)
        return
    end
    if body ~= nil then
        local playing = false
        pcall(function() playing = body:getEmitter():isPlaying(snd) == true end)
        if playing then pcall(function() body:stopOrTriggerSound(snd) end) end
    end
end

local function emptySoundStart(body, item)
    emptySoundStop(body)
    if body == nil or item == nil then return end
    local name = nil
    pcall(function() name = item:getPourLiquidOnGroundSound() end)
    if type(name) ~= "string" or name == "" then name = "PourLiquidOnGround" end
    local emitter = nil
    pcall(function() emitter = body:getEmitter() end)
    local snd = nil
    if emitter ~= nil then
        pcall(function() snd = emitter:playSound(name) end)
    else
        pcall(function() snd = body:playSound(name) end)
    end
    BridgeTask.emptyEmitter = emitter
    BridgeTask.emptySound = snd
    U.log("empty sound " .. tostring(name) .. " id=" .. tostring(snd))
end

local function emptyApply(body, item)
    if item == nil then return end
    local cont = nil
    pcall(function() cont = item:getFluidContainer() end)
    if cont == nil then return end
    local ok = false
    pcall(function() cont:Empty() ok = true end)
    pcall(function() item:syncItemFields() end)
    pcall(function() sendItemStats(item) end)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    U.log("empty " .. tostring(item:getName()) .. (ok and "" or " (failed)"))
end

function BridgeTask.kinds.emptyFluid.available(body, scope)
    local ok = false
    pcall(function()
        ok = BridgeWash ~= nil and BridgeWash.emptyables ~= nil and #BridgeWash.emptyables(body) > 0
    end)
    return ok
end

function BridgeTask.kinds.emptyFluid.missing(body)
    return nil
end

function BridgeTask.kinds.emptyFluid.update(body)
    local list = BridgeTask.emptyItems
    if list == nil then
        list = {}
        if BridgeTask.emptyItem ~= nil then list[1] = BridgeTask.emptyItem end
        BridgeTask.emptyItems = list
        BridgeTask.emptyIndex = 0
    end
    BridgeTask.emptyIndex = BridgeTask.emptyIndex or 0
    if BridgeTask.emptyIndex >= #list then
        emptySoundStop(body)
        Bridge.speak("JobEmptyDone")
        return BridgeTask.finish()
    end

    pcall(function()
        if tostring(body:getBumpType()) ~= BridgeTask.EMPTY_ANIM then
            body:setBumpType(BridgeTask.EMPTY_ANIM)
        end
    end)

    local it = list[BridgeTask.emptyIndex + 1]
    local ok = false
    pcall(function()
        ok = it ~= nil and U.ownedByBody(body, it)
            and it:getFluidContainer() ~= nil and it:getFluidContainer():getAmount() > 0
    end)
    if not ok then
        emptySoundStop(body)
        BridgeTask.emptyTicks = nil
        BridgeTask.emptyIndex = BridgeTask.emptyIndex + 1
        return true
    end

    if BridgeTask.emptyTicks == nil then
        local amount = 0
        pcall(function() amount = it:getFluidContainer():getAmount() end)
        BridgeTask.emptyTicks = emptyTicksFor(amount, it)
        BridgeTask.emptySince = Bridge.time
        local pt = nil
        pcall(function() pt = it:getPourType() end)
        BridgeTask.emptyPourType = pt
        pcall(function() body:setVariable("PourType", pt or "Bottle") end)
        emptySoundStart(body, it)
        BridgeTask.info = string.format("empty %s amount=%.2f ticks=%d",
            tostring(it:getName()), amount, BridgeTask.emptyTicks)
        return true
    end

    if (Bridge.time - (BridgeTask.emptySince or Bridge.time)) * U.ffMult() >= (BridgeTask.emptyTicks or 1) then
        emptySoundStop(body)
        emptyApply(body, it)
        BridgeTask.emptyTicks = nil
        BridgeTask.emptyIndex = BridgeTask.emptyIndex + 1
        pcall(function() body:setVariable("PourType", "") end)
        if BridgeTask.emptyIndex >= #list then
            Bridge.speak("JobEmptyDone")
            return BridgeTask.finish()
        end
        return true
    end
    BridgeTask.info = string.format("emptying %d/%d", (BridgeTask.emptyIndex or 0) + 1, #list)
    return true
end

function BridgeTask.kinds.emptyFluid.leave(body)
    emptySoundStop(body)
    BridgeTask.emptyItems = nil
    BridgeTask.emptyItem = nil
    BridgeTask.emptyIndex = nil
    BridgeTask.emptyTicks = nil
    BridgeTask.emptySince = 0
    BridgeTask.emptyPourType = nil
    if body ~= nil then
        pcall(function()
            if tostring(body:getBumpType()) == BridgeTask.EMPTY_ANIM then body:setBumpType("") end
        end)
        pcall(function() body:setVariable("PourType", "") end)
    end
end
