local T = BridgeTask
local U = T.U
local ensureInMain = T.ensureInMain

local function smashAnimFor(weapon)
    if weapon == nil then return BridgeTask.SMASH_ANIM end
    local anim = nil
    pcall(function()
        if BridgeFight ~= nil and type(BridgeFight.attackAnims) == "function" then
            local list = BridgeFight.attackAnims(weapon, false, false)
            if type(list) == "table" and list[1] ~= nil then anim = list[1] end
        end
    end)
    return anim or BridgeTask.SMASH_ANIM
end

BridgeTask.kinds.smashWindow = {}

BridgeTask.kinds.smashWindow.dangerRadius = BridgeTask.SMASH_DANGER_RADIUS

function BridgeTask.kinds.smashWindow.available(body)
    if BridgeTask.SMASH_ENABLED ~= 1 then return false end
    return BridgeTask.findSmashWeapon(body) ~= nil
end

function BridgeTask.kinds.smashWindow.missing(body)
    if BridgeTask.findSmashWeapon(body) == nil then return "weapon" end
    return nil
end

function BridgeTask.kinds.smashWindow.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.SMASH_ENABLED ~= 1 then return BridgeTask.finish() end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        local ok = false
        if target.v ~= nil then
            ok = BridgeTask.resolveSmashVehicle(target) ~= nil
        else
            ok = BridgeTask.resolveSmashWindow(target) ~= nil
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
        BridgeTask.openingStand = nil
        BridgeTask.openingStandTarget = nil
    end

    local window, part, vehicle = nil, nil, nil
    if target.v ~= nil then
        part, vehicle, window = BridgeTask.resolveSmashVehicle(target)
        if window == nil then
            BridgeTask.info = "vehicle window no longer smashable"
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
    else
        window = BridgeTask.resolveSmashWindow(target)
        if window == nil then
            BridgeTask.info = "window no longer smashable"
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
    end

    local weapon = BridgeTask.cachedTool(body, "smash", BridgeTask.findSmashWeapon, BridgeTask.toolOk)
    if weapon == nil then
        BridgeTask.cancel("noSupplies")
        return false
    end
    local two = false
    pcall(function()
        two = weapon:isTwoHandWeapon() == true or weapon:isRequiresEquippedBothHands() == true
    end)
    local offWanted = two and weapon or nil
    local handsOk = false
    pcall(function()
        handsOk = body:getPrimaryHandItem() == weapon and body:getSecondaryHandItem() == offWanted
    end)
    if not handsOk then
        ensureInMain(body, weapon)
        pcall(function()
            body:setPrimaryHandItem(weapon)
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
            stand = BridgeTask.doorStand(body, window, "window", false)
        end
        if stand == nil then stand = { x = target.x, y = target.y, z = target.z } end
        BridgeTask.openingStand = stand
    end

    local reach = part ~= nil and BridgeTask.SMASH_VEHICLE_RANGE or BridgeTask.SMASH_RANGE
    local walk, why = BridgeTask.walkTo(body, stand, reach, nil, true)
    if walk == "unreachable" then return BridgeTask.dropTarget(why) end
    if walk == "walking" then return true end

    if BridgeTask.phase ~= "smash" then
        BridgeTask.phase = "smash"
        BridgeTask.since = Bridge.time
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "smashing"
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
            BridgeTask.info = "resettling smash"
            return true
        end
        BridgeTask.swingStart = Bridge.time
        local len, at = 0, 0
        pcall(function() len, at = BridgeFight.swingFrames(weapon) end)
        BridgeTask.smashLen = len
        BridgeTask.smashAt = at
        local anim = smashAnimFor(weapon)
        BridgeTask.smashAnim = anim
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
        local sound = nil
        pcall(function() sound = weapon:getSwingSound() end)
        BridgeSound.sfx(body, sound or BridgeTask.SMASH_SOUND_START)
        return true
    end

    local age = (Bridge.time - BridgeTask.swingStart) * U.ffMult()

    if age >= BridgeTask.SCRUB_GUARD then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped"
                and tostring(body:getBumpType()) == (BridgeTask.smashAnim or BridgeTask.SMASH_ANIM)
        end)
        if not playing then
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.animHold = 2
            BridgeTask.swingStart = nil
            BridgeTask.info = "smash anim lost, restarting"
            return true
        end
    end

    local fin = false
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    local at = BridgeTask.smashAt or 0
    if not fin and age < at then
        BridgeTask.info = "smashing"
        return true
    end
    BridgeTask.swingStart = nil

    if part ~= nil then
        pcall(function() window:hit(body) end)
    else
        pcall(function() window:smashWindow() end)
    end
    pcall(function() BridgeTask.markDone() end)
    BridgeTask.current = nil
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end

function BridgeTask.kinds.smashWindow.leave(body)
    if body == nil then return end
    BridgeTask.openingStand = nil
    BridgeTask.openingStandTarget = nil
    pcall(function()
        body:setVariable("BumpAnimFinished", true)
        body:changeState(ZombieIdleState.instance())
        body:setBumpType("")
    end)
end
