local T = BridgeTask
local U = T.U
local beginCleanHands = T.beginCleanHands
local clearPoseHands = T.clearPoseHands
local endCleanHands = T.endCleanHands

BridgeTask.kinds.washSink = {}

BridgeTask.kinds.washSink.unavailableSpeech = "AlreadyClean"

local function washWaterOn(sq)
    local obj = nil
    if BridgeWash ~= nil and BridgeWash.waterOn ~= nil then
        pcall(function() obj = BridgeWash.waterOn(sq) end)
    end
    return obj
end

local function washSinkWater(sink, body, scope)
    local avail, tainted = 0, false
    if sink ~= nil then
        pcall(function() tainted = sink:isTaintedWater() == true end)
        if BridgeWash ~= nil and BridgeWash.waterUnits ~= nil then
            pcall(function() avail = BridgeWash.waterUnits(sink) end)
        else
            pcall(function() avail = sink:getFluidAmount() or 0 end)
        end
    end
    local need = nil
    if BridgeWash ~= nil and BridgeWash.waterNeeded ~= nil then
        pcall(function() need = BridgeWash.waterNeeded(body, tainted, scope) end)
    end
    return avail, need, tainted
end

local function washSinkEmote(anim)
    if BridgeSocial ~= nil and BridgeSocial.emote ~= nil then
        pcall(function() BridgeSocial.emote(anim, true, true) end)
    end
end

local function washSinkSound(body, force)
    if body == nil or BridgeTask.WASH_SOUND == nil then return end
    local now = Bridge.time or 0
    if not force and BridgeTask.washSoundAt ~= nil
        and (now - BridgeTask.washSoundAt) < (BridgeTask.WASH_SOUND_EVERY or 120) then
        return
    end
    BridgeTask.washSoundAt = now
    pcall(function() body:playSound(BridgeTask.WASH_SOUND) end)
end

local function washPools(scope)
    if scope == "inventory" then
        return "JobWashInv", "JobWashInvNoSoap", "JobWashInvDone"
    end
    return "JobWashSelf", "JobWashSelfNoSoap", "JobWashSelfDone"
end

local function washSay(pool, fallbackKey)
    if BridgeWash ~= nil and BridgeWash.sayLine ~= nil then
        local ok = pcall(function() BridgeWash.sayLine(pool, fallbackKey) end)
        if ok then return end
    end
    Bridge.speak(fallbackKey)
end

local function washGoLine(scope, body)
    local goPool, noSoapPool = washPools(scope)
    local hasSoap = false
    pcall(function()
        hasSoap = BridgeWash ~= nil and BridgeWash.hasSoap ~= nil and BridgeWash.hasSoap(body)
    end)
    washSay(hasSoap and goPool or noSoapPool, "GoWash")
end

local function washDoneLine(scope)
    local _, _, donePool = washPools(scope)
    washSay(donePool, "Washed")
end

function BridgeTask.kinds.washSink.available(body, scope)
    local ok = false
    pcall(function()
        ok = BridgeWash ~= nil and BridgeWash.dirtyParts ~= nil
            and BridgeWash.dirtyParts(body, scope or "self") > 0
    end)
    return ok
end

function BridgeTask.kinds.washSink.missing(body)
    return nil
end

function BridgeTask.kinds.washSink.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    local scope = BridgeTask.washScope or "self"
    if BridgeTask.current == nil then
        if #BridgeTask.queue == 0 then
            Bridge.speak("NoWater")
            return BridgeTask.finish()
        end
        local t = table.remove(BridgeTask.queue, 1)
        BridgeTask.current = t
        BridgeTask.washSink = nil
        BridgeTask.washPhase = nil
        BridgeTask.washSince = 0
        BridgeTask.washTicks = nil
        BridgeTask.resetWalkDest()
    end
    local sink = BridgeTask.washSink
    if sink == nil then
        local t = BridgeTask.current
        if t ~= nil then
            sink = t.sink
            if sink == nil then
                sink = washWaterOn(getCell():getGridSquare(t.x, t.y, t.z))
            end
            BridgeTask.washSink = sink
        end
    end
    local target = nil
    if sink ~= nil then
        local sq = nil
        pcall(function() sq = sink:getSquare() end)
        if sq ~= nil then target = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
    end
    if target == nil then
        Bridge.speak("NoWater")
        return BridgeTask.finish()
    end

    if BridgeTask.washPhase == nil then
        if BridgeTask.cleanStowPending then
            local moving = false
            pcall(function() moving = BridgeWeapon ~= nil and BridgeWeapon.busy() end)
            if moving then
                BridgeTask.info = "putting weapon away"
                return true
            end
            BridgeTask.cleanStowPending = false
        end
        beginCleanHands(body, "wash", nil, nil)
        clearPoseHands(body)
        local cleanNow = false
        pcall(function()
            cleanNow = BridgeWash ~= nil and BridgeWash.dirtyParts ~= nil
                and BridgeWash.dirtyParts(body, scope) == 0
        end)
        if cleanNow then
            Bridge.speak("AlreadyClean")
            return BridgeTask.finish()
        end
        local avail, need, tainted = washSinkWater(sink, body, scope)
        local info = "?"
        if BridgeWash ~= nil and BridgeWash.objInfo ~= nil then
            pcall(function() info = BridgeWash.objInfo(sink) end)
        end
        U.log("wash check scope=" .. tostring(scope) .. " avail=" .. tostring(avail)
            .. " need=" .. tostring(need) .. " tainted=" .. tostring(tainted)
            .. " sink=" .. tostring(info))
        if need ~= nil and need <= 0 then
            Bridge.speak("AlreadyClean")
            return BridgeTask.finish()
        end
        if avail == nil or avail <= 0 then
            Bridge.speakText(BridgeSpeech.getSay("NotEnoughWater"))
            return BridgeTask.finish()
        end
        BridgeTask.washPhase = "going"
        BridgeTask.washSince = Bridge.time
        washGoLine(scope, body)
        BridgeTask.info = "wash going " .. tostring(scope)
        return true
    end

    if BridgeTask.washPhase == "going" then
        local bath = sink ~= nil and sink.bridgeBath == true
        local res = BridgeTask.walkTo(body, target,
            bath and (BridgeTask.BATH_REACH or 1.5) or (BridgeTask.WASH_REACH or 1), not bath, bath)
        if res == "arrived" then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            BridgeTask.washPhase = "greet"
            BridgeTask.washSince = Bridge.time
            BridgeTask.washTicks = nil
            if BridgeWash ~= nil and BridgeWash.washTicks ~= nil then
                pcall(function() BridgeTask.washTicks = BridgeWash.washTicks(body) end)
            end
            washSinkEmote("WipeBrow")
            BridgeTask.info = "wash greet"
            return true
          elseif res == "unreachable" then
              BridgeTask.washSink = nil
              BridgeTask.washPhase = nil
              BridgeTask.washTicks = nil
              if #BridgeTask.queue > 0 then
                  U.log("wash: source unreachable, next queued source")
                  return BridgeTask.dropTarget("wash")
              end
              Bridge.speak("CantReachWater")
              return BridgeTask.finish()
          end
        BridgeTask.info = "wash walking"
        return true
    end

    if BridgeTask.washPhase == "greet" then
        if (Bridge.time - (BridgeTask.washSince or Bridge.time)) * U.ffMult() >= (BridgeTask.WASH_GREET_TICKS or 90) then
            BridgeTask.washPhase = "washing"
            BridgeTask.washSince = Bridge.time
            BridgeTask.washSoundAt = nil
            washSinkSound(body, true)
        end
        return true
    end

    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    if sq == nil then
        Bridge.speak("CantReachWater")
        return BridgeTask.finish()
    end
    pcall(function() body:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5) end)
    pcall(function()
        if tostring(body:getBumpType()) ~= "washFace" then body:setBumpType("washFace") end
    end)
    washSinkSound(body, false)
    if (Bridge.time - (BridgeTask.washSince or Bridge.time)) * U.ffMult() >= (BridgeTask.washTicks or 420) then
        local okClean = false
        if BridgeWash ~= nil and BridgeWash.clean ~= nil then
            okClean = true
            local prevDirty = -1
            for pass = 1, (BridgeTask.WASH_PASSES or 12) do
                local d = 0
                pcall(function() d = BridgeWash.dirtyParts(body, scope) end)
                if d <= 0 then break end
                if prevDirty >= 0 and d >= prevDirty then break end
                prevDirty = d
                local okPass = pcall(function() BridgeWash.clean(body, sink, scope) end)
                if not okPass then okClean = false break end
            end
            local leftDirty = -1
            pcall(function() leftDirty = BridgeWash.dirtyParts(body, scope) end)
            U.log("wash done scope=" .. tostring(scope) .. " dirty=" .. tostring(leftDirty))
        end
        pcall(function() body:setBumpType("") end)
        if okClean then
            washDoneLine(scope)
            washSinkEmote("EmoteYes")
            pcall(function() Bridge.saveOutfit() end)
        else
            Bridge.speak("JobNoPath")
        end
        return BridgeTask.finish()
    end
    BridgeTask.info = "washing"
    return true
end

function BridgeTask.kinds.washSink.leave(body)
    BridgeTask.washSink = nil
    BridgeTask.washPhase = nil
    BridgeTask.washSoundAt = nil
    BridgeTask.washScope = nil
    if BridgeTask.cleanStowPending then
        BridgeTask.cleanStowPending = false
        if body ~= nil then pcall(function() BridgeWeapon.cancelMove(body) end) end
    end
    if body ~= nil then pcall(endCleanHands, body) end
    if body ~= nil then
        pcall(function()
            if tostring(body:getBumpType()) == "washFace" then body:setBumpType("") end
        end)
    end
end
