local T = BridgeTask
local U = T.U
local fillSoundStop = T.fillSoundStop
local holdFillItem = T.holdFillItem

BridgeTask.kinds.fillWater = {}

BridgeTask.kinds.fillWater.unavailableSpeech = "JobFillNothing"

local function fillSay(pool, fallbackKey)
    if BridgeWash ~= nil and BridgeWash.sayLine ~= nil then
        local ok = pcall(function() BridgeWash.sayLine(pool, fallbackKey) end)
        if ok then return end
    end
    Bridge.speak(fallbackKey)
end

local function fillTicksFor(amount)
    local ticks = math.floor((amount or 0) * (BridgeTask.FILL_UNIT_TICKS or 100) + (BridgeTask.FILL_BASE_TICKS or 30))
    local minTicks = BridgeTask.FILL_MIN_TICKS or 60
    if ticks < minTicks then ticks = minTicks end
    return ticks
end

local function fillCurrentItem(st)
    st = st or BridgeTask
    local list = st.fillItems
    local i = st.fillIndex
    if list == nil or i == nil then return nil end
    return list[i + 1]
end

local function fillSoundStart(body, st, item)
    st = st or BridgeTask
    fillSoundStop(body, st)
    if body == nil or st.fillSink == nil then return end
    local name = "GetWaterFromTap"
    if BridgeWash ~= nil and BridgeWash.fillSoundFor ~= nil then
        pcall(function() name = BridgeWash.fillSoundFor(st.fillSink, item) end)
    end
    local emitter = nil
    pcall(function() emitter = body:getEmitter() end)
    local snd = nil
    if emitter ~= nil then
        pcall(function() snd = emitter:playSound(name) end)
    else
        pcall(function() snd = body:playSound(name) end)
    end
    st.fillSoundEmitter = emitter
    st.fillSoundHandle = snd
    U.log("fill sound " .. tostring(name) .. " id=" .. tostring(snd))
end

local function fillApply(body, sink, item, amount)
    if body == nil or sink == nil or item == nil or amount == nil or amount <= 0 then return end
    if BridgeWash ~= nil and type(BridgeWash.isFeedingTrough) == "function"
            and BridgeWash.isFeedingTrough(sink) then return end
    local fc = nil
    pcall(function() fc = item:getFluidContainer() end)
    if fc == nil then return end
    local before = -1
    pcall(function() before = fc:getAmount() end)
    local fluid = Fluid.Water
    pcall(function() if sink:isTaintedWater() == true and Fluid.TaintedWater ~= nil then fluid = Fluid.TaintedWater end end)
    pcall(function() fc:addFluid(fluid, amount) end)
    local after = before
    pcall(function() after = fc:getAmount() end)
    local added = amount
    if type(before) == "number" and type(after) == "number" then
        added = after - before
        if added < 0 then added = 0 end
    end
    pcall(function() item:syncItemFields() end)
    pcall(function() sendItemStats(item) end)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    if isClient() then
        local sq = nil
        pcall(function() sq = sink:getSquare() end)
        if sq ~= nil then
            pcall(function()
                sendClientCommand(BridgeData.owner(), "Bridge", "water",
                    { x = sq:getX(), y = sq:getY(), z = sq:getZ(), amount = added })
            end)
        end
    else
        pcall(function() sink:useFluid(added) end)
        pcall(function() sink:transmitModData() end)
    end
    U.log(string.format("fill %s +%.2f -> %s", tostring(item:getName()), added, tostring(after)))
end

local function fillAnimFor(item)
    local pour = nil
    pcall(function() pour = item:getPourType() end)
    local p = string.lower(tostring(pour or ""))
    if p == "bucket" or p == "wateringcan" then return "fillBucket" end
    return "fillBottle"
end

function BridgeTask.fillRun(body, st, opts)
    st = st or BridgeTask
    opts = opts or {}
    local single = opts.single == true
    local quiet = opts.quiet == true
    local sink = st.fillSink
    local sq = nil
    if sink ~= nil then pcall(function() sq = sink:getSquare() end) end
    local target = nil
    if sq ~= nil then target = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
    if target == nil then
        if not quiet then Bridge.speak("CantReachWater") end
        if single then return "unreachable" end
        return BridgeTask.finish()
    end

    if st.fillPhase == nil then
        local list = {}
        if st.fillItems ~= nil then
            for _, it in ipairs(st.fillItems) do list[#list + 1] = it end
        elseif st.fillItem ~= nil then
            list[1] = st.fillItem
        end
        local keep = {}
        for _, it in ipairs(list) do
            local ok = false
            pcall(function() ok = BridgeWash.isFillable(it) and U.ownedByBody(body, it) end)
            if ok then keep[#keep + 1] = it end
        end
        st.fillItems = keep
        st.fillIndex = 0
        U.log("fill containers=" .. tostring(#keep) .. " of " .. tostring(#list))
        if #keep == 0 then
            if not quiet then fillSay("JobFillNothing", "JobFillNothing") end
            if single then return "empty" end
            return BridgeTask.finish()
        end
        BridgeRoute.state.spot = nil
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.since = Bridge.time
        BridgeTask.pathFails = 0
        holdFillItem(body, keep[1])
        local avail = 0
        pcall(function() avail = BridgeWash.waterUnits(sink) end)
        if avail <= 0 then
            if not quiet then fillSay("JobFillDry", "JobFillDry") end
            if single then return "dry" end
            return BridgeTask.finish()
        end
        local tainted = false
        pcall(function() tainted = sink:isTaintedWater() == true end)
        st.fillTainted = tainted
        st.fillPhase = "going"
        st.fillSince = Bridge.time
        if not quiet then fillSay(tainted and "JobFillTainted" or "JobFill", "JobFill") end
        BridgeTask.info = "fill going containers=" .. tostring(#keep)
        return true
    end

    if st.fillPhase == "going" then
        local bath = sink ~= nil and sink.bridgeBath == true
        local res = BridgeTask.walkTo(body, target,
            bath and (BridgeTask.BATH_REACH or 1.5) or (BridgeTask.FILL_REACH or 1), not bath, bath)
        if res == "arrived" then
            local tsq = nil
            local bsq = nil
            pcall(function() tsq = getCell():getGridSquare(target.x, target.y, target.z) end)
            pcall(function()
                bsq = getCell():getGridSquare(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
            end)
            local wet = tsq ~= nil and BridgeWash.waterSquare(tsq)
            if single and wet and bsq ~= nil
                    and bsq:getX() == target.x and bsq:getY() == target.y then
                BridgeRoute.state.spot = nil
                BridgeTask.info = "water underfoot"
                return "unreachable"
            end
            local sd = math.sqrt((body:getX() - (target.x + 0.5)) ^ 2 + (body:getY() - (target.y + 0.5)) ^ 2)
            local near = false
            if bsq ~= nil and tsq ~= nil and math.floor(bsq:getZ()) == math.floor(target.z) then
                local adx = math.abs(bsq:getX() - target.x)
                local ady = math.abs(bsq:getY() - target.y)
                near = adx <= 1 and ady <= 1 and not U.sealedBetween(bsq, tsq)
            end
            if single and not near and sd > (BridgeTask.FILL_MAX_DIST or 1.6) then
                if BridgeTask.spot ~= nil then
                    local key = BridgeTask.spot.x .. "," .. BridgeTask.spot.y
                    BridgeTask.badSpots = BridgeTask.badSpots or {}
                    BridgeTask.badSpots[key] = true
                end
                BridgeRoute.state.spot = nil
                st.fillPhase = "going"
                BridgeTask.info = "fill too far"
                return true
            end
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            st.fillPhase = "filling"
            st.fillSince = Bridge.time
            st.fillIndex = 0
            st.fillTicks = nil
            BridgeTask.info = "fill at source"
            return true
        elseif res == "unreachable" then
            if not quiet then Bridge.speak("CantReachWater") end
            if single then return "unreachable" end
            return BridgeTask.finish()
        end
        BridgeTask.info = "fill walking"
        return true
    end

    pcall(function() body:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5) end)
    local cur = fillCurrentItem(st)
    local anim = st.fillAnim
    if cur ~= nil then
        anim = fillAnimFor(cur)
        st.fillAnim = anim
    end
    if anim == nil then anim = "fillBottle" end
    pcall(function()
        if tostring(body:getBumpType()) ~= anim then
            body:setBumpType(anim)
        end
    end)

    local list = st.fillItems or {}
    st.fillIndex = st.fillIndex or 0
    if st.fillIndex >= #list then
        fillSoundStop(body, st)
        if not quiet then fillSay("JobFillDone", "JobFillDone") end
        if single then return "filled" end
        return BridgeTask.finish()
    end

    if st.fillTicks == nil then
        local it = fillCurrentItem(st)
        local ok = false
        pcall(function() ok = it ~= nil and BridgeWash.isFillable(it) and U.ownedByBody(body, it) end)
        if not ok then
            st.fillIndex = st.fillIndex + 1
            return true
        end
        holdFillItem(body, it)
        local avail = 0
        pcall(function() avail = BridgeWash.waterUnits(sink) end)
        if avail <= 0 then
            fillSoundStop(body, st)
            if not quiet then fillSay("JobFillDry", "JobFillDry") end
            if single then return "dry" end
            return BridgeTask.finish()
        end
        local fc = nil
        pcall(function() fc = it:getFluidContainer() end)
        local free = 0
        pcall(function() free = fc:getFreeCapacity() end)
        local amount = free
        if avail < amount then amount = avail end
        local cap = tonumber(opts.want)
        if cap ~= nil and cap > 0 and amount > cap then amount = cap end
        if type(amount) ~= "number" or amount <= 0 then
            U.log(string.format("fill skip %s free=%s avail=%s", tostring(it:getName()), tostring(free), tostring(avail)))
            st.fillIndex = st.fillIndex + 1
            return true
        end
        st.fillAmount = amount
        st.fillTicks = fillTicksFor(amount)
        st.fillSince = Bridge.time
        st.fillAnim = fillAnimFor(it)
        pcall(function() body:setBumpType(st.fillAnim) end)
        fillSoundStart(body, st, it)
        BridgeTask.info = string.format("fill %s amount=%.2f ticks=%d",
            tostring(it:getName()), amount, st.fillTicks)
        return true
    end

    local fillAge = (Bridge.time - (st.fillSince or Bridge.time)) * U.ffMult()
    if fillAge >= (st.fillTicks or 1) then
        local it = fillCurrentItem(st)
        fillSoundStop(body, st)
        fillApply(body, sink, it, st.fillAmount)
        st.fillTicks = nil
        st.fillAmount = nil
        st.fillIndex = st.fillIndex + 1
        if single then
            st.fillAnim = nil
            return "filled"
        end
        if st.fillIndex >= #list then
            if not quiet then fillSay("JobFillDone", "JobFillDone") end
            return BridgeTask.finish()
        end
        local avail = 0
        pcall(function() avail = BridgeWash.waterUnits(sink) end)
        if avail <= 0 then
            if not quiet then fillSay("JobFillDry", "JobFillDry") end
            return BridgeTask.finish()
        end
        return true
    end
    BridgeTask.info = string.format("fill %d/%d", (st.fillIndex or 0) + 1, #list)
    return true
end

function BridgeTask.kinds.fillWater.available(body, scope)
    local ok = false
    pcall(function()
        ok = BridgeWash ~= nil and BridgeWash.fillables ~= nil and #BridgeWash.fillables(body) > 0
    end)
    return ok
end

function BridgeTask.kinds.fillWater.missing(body)
    return nil
end

function BridgeTask.kinds.fillWater.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    return BridgeTask.fillRun(body, BridgeTask, nil)
end

function BridgeTask.kinds.fillWater.leave(body)
    fillSoundStop(body, BridgeTask)
    local anim = BridgeTask.fillAnim
    BridgeTask.fillSink = nil
    BridgeTask.fillPhase = nil
    BridgeTask.fillItems = nil
    BridgeTask.fillItem = nil
    BridgeTask.fillIndex = nil
    BridgeTask.fillTicks = nil
    BridgeTask.fillAmount = nil
    BridgeTask.fillTainted = false
    BridgeTask.fillAnim = nil
    BridgeTask.fillSoundAt = nil
    BridgeTask.fillSoundHandle = nil
    BridgeTask.fillSoundEmitter = nil
    if body ~= nil then
        pcall(function()
            if anim ~= nil and tostring(body:getBumpType()) == anim then body:setBumpType("") end
        end)
        pcall(function() body:setVariable("PourType", "") end)
        pcall(function() body:setVariable("PerformingAction", "") end)
    end
end
