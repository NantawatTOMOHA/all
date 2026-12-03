local T = BridgeTask
local U = T.U
local brushItem = T.brushItem
local holdFillItem = T.holdFillItem

BridgeTask.kinds.brushTeeth = {}

BridgeTask.kinds.brushTeeth.unavailableSpeech = "JobNoSupplies"

function BridgeTask.kinds.brushTeeth.available(body)
    if BridgeTask.BRUSH_TEETH_ENABLED ~= 1 then return false end
    return brushItem(body) ~= nil
end

function BridgeTask.kinds.brushTeeth.missing(body)
    if brushItem(body) == nil then return "toothbrush" end
    return nil
end

function BridgeTask.kinds.brushTeeth.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.BRUSH_TEETH_ENABLED ~= 1 then return BridgeTask.finish() end
    if not BridgeTask.brushReady() then
        if BridgeTask.chore ~= true then Bridge.speak("BrushedRecently") end
        return BridgeTask.finish()
    end
    local sink = BridgeTask.brushSink
    local spot = BridgeTask.brushSpot
    if sink == nil or spot == nil then
        local t = BridgeTask.current
        if t == nil then
            if #BridgeTask.queue == 0 then
                if BridgeTask.chore ~= true then Bridge.speakText(U.sayGet("NeedSink")) end
                return BridgeTask.finish()
            end
            t = table.remove(BridgeTask.queue, 1)
            BridgeTask.current = t
            BridgeTask.brushSink = nil
            BridgeTask.brushSpot = nil
            BridgeTask.brushPhase = nil
            BridgeTask.brushSince = 0
            BridgeTask.brushTicks = nil
            BridgeTask.resetWalkDest()
        end
        if t ~= nil and t.sink ~= nil and t.spot ~= nil then
            sink, spot = t.sink, t.spot
        else
            local s, p = nil, nil
            pcall(function() s, p = BridgeWash.findBrushWater(body) end)
            sink, spot = s, p
        end
        BridgeTask.brushSink = sink
        BridgeTask.brushSpot = spot
    end
    local target = spot
    if target == nil then
        if BridgeTask.chore ~= true then Bridge.speakText(U.sayGet("NeedSink")) end
        return BridgeTask.finish()
    end

    if BridgeTask.brushPhase == nil then
        local avail = 0
        if BridgeWash ~= nil and BridgeWash.waterUnits ~= nil then
            pcall(function() avail = BridgeWash.waterUnits(sink) end)
        end
        local brush = brushItem(body)
        if brush == nil then
            U.log("brush: refuse no-brush")
            if BridgeTask.chore ~= true then Bridge.speakText(U.sayGet("NoToothbrush")) end
            return BridgeTask.finish()
        end
        if avail < 1 then
            U.log("brush: refuse no-water")
            if BridgeTask.chore ~= true then Bridge.speakText(U.sayGet("NoWaterHere")) end
            return BridgeTask.finish()
        end
        local info = "?"
        if BridgeWash ~= nil and BridgeWash.objInfo ~= nil then
            pcall(function() info = BridgeWash.objInfo(sink) end)
        end
        local btype = "?"
        pcall(function() btype = brush:getType() end)
        U.log("brush: start sink=" .. tostring(info) .. " water=" .. tostring(avail) .. " brush=" .. tostring(btype))
        BridgeTask.brushPhase = "going"
        BridgeTask.brushSince = Bridge.time
        BridgeTask.info = "brush going"
        return true
    end

    if BridgeTask.brushPhase == "going" then
        local bath = sink ~= nil and sink.bridgeBath == true
        local reach = bath and (BridgeTask.BATH_REACH or 1.5) or (BridgeTask.BRUSH_REACH or 1)
        local res = BridgeTask.walkTo(body, target, reach, not bath, bath)
        if res == "arrived" then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            local sq = nil
            pcall(function() sq = sink:getSquare() end)
            if sq ~= nil then
                pcall(function() body:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5) end)
            end
            local brush = brushItem(body)
            if brush ~= nil then holdFillItem(body, brush) end
            BridgeTask.brushPhase = "brushing"
            BridgeTask.brushSince = Bridge.time
            BridgeTask.brushTicks = ZombRand(BridgeTask.BRUSH_TICKS_MAX - BridgeTask.BRUSH_TICKS_MIN + 1) + BridgeTask.BRUSH_TICKS_MIN
            BridgeTask.brushSoundAt = 0
            BridgeTask.brushSoundId = nil
            BridgeTask.info = "brushing"
            U.log("brush: arrived")
            return true
          elseif res == "unreachable" then
              U.log("brush: source unreachable, next queued source")
              BridgeTask.brushSink = nil
              BridgeTask.brushSpot = nil
              BridgeTask.brushPhase = nil
              BridgeTask.brushSince = 0
              BridgeTask.brushTicks = nil
              if #BridgeTask.queue > 0 then return BridgeTask.dropTarget("brush") end
              if BridgeTask.chore ~= true then Bridge.speakText(U.sayGet("CantReachSink")) end
              return BridgeTask.finish()
          end
        BridgeTask.info = "brush walking"
        return true
    end

    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    if sq ~= nil then
        pcall(function() body:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5) end)
    end
    pcall(function()
        if tostring(body:getBumpType()) ~= BridgeTask.BRUSH_ANIM then body:setBumpType(BridgeTask.BRUSH_ANIM) end
    end)
    if BridgeTask.brushSoundAt == nil or (Bridge.time - BridgeTask.brushSoundAt) >= BridgeTask.BRUSH_SOUND_EVERY then
        if BridgeTask.brushSoundId ~= nil then
            local old = BridgeTask.brushSoundId
            pcall(function() body:getEmitter():stopSound(old) end)
            BridgeTask.brushSoundId = nil
        end
        if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
            pcall(function() BridgeTask.brushSoundId = BridgeSound.sfx(body, BridgeTask.BRUSH_SOUND .. (1 + ZombRand(4))) end)
        end
        BridgeTask.brushSoundAt = Bridge.time
    end
    if (Bridge.time - (BridgeTask.brushSince or Bridge.time)) * U.ffMult() >= (BridgeTask.brushTicks or BridgeTask.BRUSH_TICKS_MIN) then
        if BridgeTask.brushSoundId ~= nil then
            local old = BridgeTask.brushSoundId
            pcall(function() body:getEmitter():stopSound(old) end)
            BridgeTask.brushSoundId = nil
        end
        pcall(function() body:setBumpType("") end)
        BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
        BridgeTask.setBrushCooldown()
        U.log("brush: end")
        return BridgeTask.finish()
    end
    BridgeTask.info = "brushing"
    return true
end

function BridgeTask.kinds.brushTeeth.leave(body)
    BridgeTask.brushSink = nil
    BridgeTask.brushSpot = nil
    BridgeTask.brushPhase = nil
    BridgeTask.brushSince = 0
    BridgeTask.brushTicks = nil
    BridgeTask.brushSoundAt = nil
    if body ~= nil then
        if BridgeTask.brushSoundId ~= nil then
            local old = BridgeTask.brushSoundId
            pcall(function() body:getEmitter():stopSound(old) end)
        end
        pcall(function()
            if tostring(body:getBumpType()) == BridgeTask.BRUSH_ANIM then body:setBumpType("") end
        end)
    end
    BridgeTask.brushSoundId = nil
end
