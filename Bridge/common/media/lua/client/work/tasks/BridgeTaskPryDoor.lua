local T = BridgeTask
local U = T.U
local ensureInMain = T.ensureInMain

BridgeTask.kinds.pryDoor = {}

BridgeTask.kinds.pryDoor.dangerRadius = BridgeTask.PRY_DANGER_RADIUS

function BridgeTask.kinds.pryDoor.available(body)
    if BridgeTask.PRY_ENABLED ~= 1 then return false end
    if BridgeTask.findCrowbar(body) == nil then return false end
    return true
end

function BridgeTask.kinds.pryDoor.missing(body)
    if BridgeTask.findCrowbar(body) == nil then return "crowbar" end
    return nil
end

function BridgeTask.kinds.pryDoor.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.PRY_ENABLED ~= 1 then return BridgeTask.finish() end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        local ok = false
        if target.v ~= nil then
            ok = BridgeTask.resolvePryVehicle(target) ~= nil
        else
            ok = BridgeTask.resolvePryDoor(target) ~= nil
        end
        if not ok then
            BridgeTask.info = "stale target"
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        BridgeTask.current = target
        BridgeTask.phase = "walk"
        BridgeTask.since = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.swingStart = nil
        BridgeTask.still = 0
        BridgeTask.checkX = nil
        BridgeTask.animHold = 0
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
        BridgeTask.pryDrained = 0
        BridgeTask.pryNoiseAt = nil
    end

    local door, part, vehicle = nil, nil, nil
    if target.v ~= nil then
        part, vehicle = BridgeTask.resolvePryVehicle(target)
        if part == nil then
            BridgeTask.info = "vehicle door no longer pryable"
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
    else
        door = BridgeTask.resolvePryDoor(target)
        if door == nil then
            BridgeTask.info = "door no longer pryable"
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
    end

    local crowbar = BridgeTask.cachedTool(body, "crowbar", BridgeTask.findCrowbar, BridgeTask.toolOk)
    if crowbar == nil then
        BridgeTask.cancel("noSupplies")
        return false
    end
    local crowbarTwo = false
    pcall(function()
        crowbarTwo = crowbar:isTwoHandWeapon() == true or crowbar:isRequiresEquippedBothHands() == true
    end)
    local offWanted = crowbarTwo and crowbar or nil
    local handsOk = false
    pcall(function()
        handsOk = body:getPrimaryHandItem() == crowbar and body:getSecondaryHandItem() == offWanted
    end)
    if not handsOk then
        ensureInMain(body, crowbar)
        pcall(function()
            body:setPrimaryHandItem(crowbar)
            body:setSecondaryHandItem(offWanted)
            body:resetModelNextFrame()
        end)
        pcall(function() BridgeInventory.redress(body) end)
    end

    if BridgeTask.openingStandTarget ~= target then
        BridgeTask.openingStand = nil
        BridgeTask.openingStandTarget = target
    end
    local stand = BridgeTask.openingStand
    if stand == nil then
        if part ~= nil then
            stand = BridgeTask.pryVehicleStand(body, vehicle, part)
        else
            local dsq, osq = nil, nil
            pcall(function() dsq = door:getSquare() end)
            pcall(function() osq = door:getOppositeSquare() end)
            local pick = BridgeTask.doorNearSide(body, door) and dsq or osq
            if pick ~= nil then stand = { x = pick:getX(), y = pick:getY(), z = pick:getZ() } end
        end
        if stand == nil then stand = { x = target.x, y = target.y, z = target.z } end
        BridgeTask.openingStand = stand
    end

    local reach = part ~= nil and BridgeTask.PRY_VEHICLE_RANGE or BridgeTask.PRY_RANGE
    local walk, why = BridgeTask.walkTo(body, stand, reach, nil, true)
    if walk == "unreachable" then return BridgeTask.dropTarget(why) end
    if walk == "walking" then return true end

    if BridgeTask.phase ~= "pry" then
        BridgeTask.phase = "pry"
        BridgeTask.since = Bridge.time
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        BridgeTask.pryDrained = 0
        BridgeTask.pryNoiseAt = Bridge.time
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "prying"
    end

    if part ~= nil then
        local c = nil
        pcall(function() c = vehicle:getAreaCenter(part:getArea()) end)
        if c ~= nil then
            pcall(function() body:faceLocationF(c:getX(), c:getY()) end)
        else
            pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
        end
    else
        pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
    end

    if BridgeTask.swingStart == nil then
        if (BridgeTask.animHold or 0) > 0 then
            BridgeTask.animHold = BridgeTask.animHold - 1
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.info = "resettling pry"
            return true
        end
        BridgeTask.swingStart = Bridge.time
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(BridgeTask.PRY_ANIM)
        end)
        BridgeSound.sfx(body, BridgeTask.PRY_SOUND_START)
        return true
    end

    local age = (Bridge.time - BridgeTask.swingStart) * U.ffMult()

    if BridgeFight ~= nil then
        local span = BridgeTask.PRY_TIME or 190
        if span <= 0 then span = 1 end
        local frac = age / span
        if frac > 1 then frac = 1 end
        local want = (BridgeTask.PRY_STAMINA or 0) * frac
        local have = BridgeTask.pryDrained or 0
        if want > have then
            pcall(function()
                BridgeFight.fatigue = math.min(1, (BridgeFight.fatigue or 0) + (want - have))
            end)
            BridgeTask.pryDrained = want
        end
    end

    if (Bridge.time - (BridgeTask.pryNoiseAt or -99999)) >= BridgeTask.PRY_NOISE_EVERY then
        BridgeTask.pryNoiseAt = Bridge.time
        pcall(function() addSound(body, target.x, target.y, target.z, BridgeTask.PRY_NOISE_RADIUS, 10) end)
    end

    if age >= BridgeTask.SCRUB_GUARD then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped"
                and tostring(body:getBumpType()) == BridgeTask.PRY_ANIM
        end)
        if not playing then
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.animHold = 2
            BridgeTask.swingStart = nil
            BridgeTask.info = "pry anim lost, restarting"
            return true
        end
    end

    local fin = false
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if not fin and age < BridgeTask.PRY_TIME then
        BridgeTask.info = "prying"
        return true
    end
    BridgeTask.swingStart = nil

    local strength = 0
    pcall(function()
        if BridgeSkills ~= nil and BridgeSkills.level ~= nil then
            strength = tonumber(BridgeSkills.level("Strength")) or 0
        else
            strength = tonumber(body:getPerkLevel(Perks.Strength)) or 0
        end
    end)
    local success = false
    pcall(function()
        local chance = BridgeTask.PRY_CHANCE_FLOOR
            + (1 - BridgeTask.PRY_CHANCE_FLOOR) * (strength / (strength + BridgeTask.PRY_CHANCE_K))
        success = ZombRand(100) < chance * 100
    end)

    if success then
        if part ~= nil then
            pcall(function() vehicle:playPartAnim(part, "Open") end)
            if isClient() then
                pcall(function()
                    sendClientCommand(BridgeData.owner(), "Bridge", "pryVehicleDoor",
                        { v = vehicle:getId(), part = part:getId(),
                          x = target.x, y = target.y, z = target.z })
                end)
            else
                pcall(function()
                    part:getDoor():setLocked(false)
                    part:getDoor():setOpen(true)
                    vehicle:transmitPartDoor(part)
                end)
            end
        else
            pcall(function()
                door:setLocked(false)
                door:setLockedByKey(false)
            end)
            if BridgeMove ~= nil and BridgeMove.openDoor ~= nil then
                pcall(function() BridgeMove.openDoor(body, door) end)
            end
            if isClient() then
                pcall(function()
                    sendClientCommand(BridgeData.owner(), "Bridge", "pryDoor",
                        { x = target.x, y = target.y, z = target.z })
                end)
            end
        end
        if part ~= nil then
            BridgeSound.sfx(body, BridgeTask.PRY_SOUND_VEHICLE)
        else
            BridgeSound.sfx(body, BridgeTask.PRY_SOUND_SUCCESS)
        end
        pcall(function() addSound(body, target.x, target.y, target.z, BridgeTask.PRY_NOISE_RADIUS, 10) end)
        Bridge.speak("PrySuccess")
    else
        BridgeSound.sfx(body, BridgeTask.PRY_SOUND_FAIL)
        pcall(function() addSound(body, target.x, target.y, target.z, BridgeTask.PRY_NOISE_RADIUS, 10) end)
        Bridge.speak("PryFail")
    end

    BridgeTask.current = nil
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end

function BridgeTask.kinds.pryDoor.leave(body)
    if body == nil then return end
    BridgeTask.openingStand = nil
    BridgeTask.openingStandTarget = nil
    pcall(function()
        body:setVariable("BumpAnimFinished", true)
        body:changeState(ZombieIdleState.instance())
        body:setBumpType("")
    end)
end
