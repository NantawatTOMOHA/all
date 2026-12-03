local T = BridgeTask
local K = T.K
local U = T.U
local ensureInMain = T.ensureInMain
local ownerNear = T.ownerNear
local resolveTree = T.resolveTree
local sitDown = T.sitDown
local standUp = T.standUp

BridgeTask.kinds.chopTree = {}

function BridgeTask.kinds.chopTree.available(body)
    if BridgeTask.TREECUTTING_ENABLED ~= 1 then return false end
    if BridgeTask.cachedTool(body, "axe", BridgeTask.findAxe, BridgeTask.toolOk) == nil then return false end
    return true
end

function BridgeTask.kinds.chopTree.missing(body)
    if BridgeTask.cachedTool(body, "axe", BridgeTask.findAxe, BridgeTask.toolOk) == nil then return "axe" end
    return nil
end

function BridgeTask.kinds.chopTree.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.TREECUTTING_ENABLED ~= 1 then return BridgeTask.finish() end



    if BridgeTask.chopRest then
        pcall(function() BridgeMove.stopPath(body) end)

        if Bridge.time < (BridgeTask.chopRestSitAt or 0) then
            BridgeTask.info = "catching her breath"
            return true
        end
        sitDown(body)


        pcall(function()
            if BridgeFight ~= nil and BridgeFight.rest ~= nil then BridgeFight.rest(false, true) end
        end)
        local f = 0
        pcall(function() f = tonumber(BridgeFight and BridgeFight.fatigue) or 0 end)
        BridgeTask.info = string.format("resting %d%%", math.floor((1 - f) * 100 + 0.5))
        if f <= (1 - U.workValue("resumeStamina", BridgeTask.CHOP_RESUME_STAMINA)) then
            BridgeTask.chopRest = false
            standUp(body)
            BridgeTask.chopResumeAt = Bridge.time + BridgeTask.CHOP_RESUME_DELAY
            BridgeTask.info = "getting up"
            if ownerNear(body, BridgeTask.CHOP_REST_SAY_RANGE) then
                pcall(function()
                    if BridgeMoments ~= nil then
                        BridgeMoments.say("EvRested", BridgeTask.CHOP_REST_SAY_COOLDOWN, true, "ChopRested")
                    end
                end)
            end
        end
        return true
    end


    if BridgeTask.chopResumeAt ~= nil then
        if Bridge.time < BridgeTask.chopResumeAt then
            pcall(function() BridgeMove.stopPath(body) end)
            BridgeTask.info = "getting back to it"
            return true
        end
        BridgeTask.chopResumeAt = nil
        BridgeTask.since = Bridge.time
        BridgeTask.progressAt = Bridge.time
    end



    if BridgeFight ~= nil and (BridgeFight.fatigue or 0) >= U.workValue("restFatigue", BridgeTask.CHOP_REST_AT)
            and (BridgeTask.current ~= nil or #BridgeTask.queue > 0) then
        if BridgeTask.chopBeginRest(body) then return true end
    end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        if resolveTree(target) == nil then
            BridgeTask.info = "stale target"
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        BridgeTask.current = target
        BridgeTask.phase = "walk"
        BridgeTask.swings = 0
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
    end

    local tree = resolveTree(target)
    if tree ~= nil and Bridge.tick % 60 == 0 then
        U.log(string.format("tree target %d,%d enclosure=%s", target.x, target.y,
            tostring(BridgeTask.enclosureKeyOf(getCell():getGridSquare(target.x, target.y, target.z)))))
    end
    if tree == nil then
        BridgeTask.clearChop(body)
        BridgeTask.info = "tree down"
        BridgeTask.markDone()
        BridgeTask.current = nil
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        return true
    end

    local axe = BridgeTask.cachedTool(body, "axe", BridgeTask.findAxe, BridgeTask.toolOk)
    if axe == nil then
        BridgeTask.cancel("noAxe")
        return false
    end
    if body:getPrimaryHandItem() ~= axe then


        ensureInMain(body, axe)
        pcall(function()
            body:setPrimaryHandItem(axe)
            if axe:isTwoHandWeapon() or axe:isRequiresEquippedBothHands() then body:setSecondaryHandItem(axe) end
        end)
    end

    local reach = BridgeTask.CHOP_RANGE
    if BridgeTask.phase == "chop" then reach = BridgeTask.CHOP_RANGE + 1.0 end
    local walk, why = BridgeTask.walkTo(body, target, reach)
    if walk == "unreachable" then return BridgeTask.dropTarget(why) end
    if walk == "walking" then return true end

    if BridgeTask.phase ~= "chop" then
        BridgeTask.phase = "chop"
        BridgeTask.since = Bridge.time
        BridgeTask.swings = 0
        BridgeTask.swingStart = nil
        BridgeTask.swingHit = false
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "chopping"
        U.log(string.format("arrived at tree %d,%d", target.x, target.y))
    end


    if (Bridge.time - (BridgeTask.lastChopSayCheck or 0)) >= K.SECOND then
        BridgeTask.lastChopSayCheck = Bridge.time
        if (Bridge.time - (BridgeTask.lastChopSay or -99999)) >= BridgeTask.CHOP_SAY_COOLDOWN
                and ZombRand(100) < 30 then
            local said = false
            pcall(function()
                said = BridgeMoments ~= nil
                    and BridgeMoments.say("EvChopping", BridgeTask.CHOP_SAY_COOLDOWN, true, "Chopping") == true
            end)
            if said then BridgeTask.lastChopSay = Bridge.time end
        end
    end

    if (Bridge.time - (BridgeTask.since or Bridge.time)) > BridgeTask.CHOP_TIMEOUT then
        BridgeTask.clearChop(body)
        BridgeTask.info = "skip stubborn tree"
        return BridgeTask.dropTarget(nil)
    end
    pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)

    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    if BridgeTask.swingStart == nil then



        if (BridgeTask.animHold or 0) > 0 then
            BridgeTask.animHold = BridgeTask.animHold - 1
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.info = "resettling chop"
            return true
        end
        BridgeTask.swingStart = Bridge.time
        BridgeTask.swingHit = false
        local at, len = nil, nil
        pcall(function() len, at = BridgeFight.swingFrames(axe) end)
        BridgeTask.attackAt = at or BridgeTask.ATTACK_AT
        BridgeTask.swingLen = len or BridgeTask.SWING_MAX

        BridgeTask.chopAlt = not BridgeTask.chopAlt
        local anim = BridgeTask.chopAlt and BridgeTask.CHOP_ANIM_B or BridgeTask.CHOP_ANIM
        BridgeTask.chopCurrent = anim
        pcall(function() body:setVariable("NotAloneHitNow", false) end)
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
        return true
    end

    local age = (Bridge.time - BridgeTask.swingStart) * U.ffMult()
    local mark = false
    pcall(function() mark = body:getVariableBoolean("NotAloneHitNow") end)



    if not BridgeTask.swingHit and not mark and
            age >= (BridgeTask.attackAt or BridgeTask.ATTACK_AT) then
        local fin = false
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        local playing = false
        pcall(function()
            local b = tostring(body:getBumpType())
            playing = body:getActionStateName() == "bumped"
                and (b == BridgeTask.CHOP_ANIM or b == BridgeTask.CHOP_ANIM_B)
        end)
        if fin or not playing then
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.animHold = 2
            BridgeTask.swingStart = nil
            BridgeTask.info = "chop anim lost, restarting"
            return true
        end
    end
    if not BridgeTask.swingHit and (mark or age >= (BridgeTask.attackAt or BridgeTask.ATTACK_AT)) then
        BridgeTask.swingHit = true
        pcall(function() body:setVariable("NotAloneHitNow", false) end)
        if isClient() then


            pcall(function()
                local full = nil
                pcall(function() full = axe ~= nil and axe:getFullType() or nil end)
                sendClientCommand(BridgeData.owner(), "Bridge", "chopHit",
                    { x = target.x, y = target.y, z = target.z, axe = full })
            end)
            pcall(function() tree:WeaponHitEffects(body, axe) end)
        else
            pcall(function() tree:WeaponHit(body, axe) end)
        end

        pcall(function()
            if BridgeFight ~= nil and BridgeFight.tireTree ~= nil then
                BridgeFight.tireTree(axe, body)
            end
        end)
        BridgeTask.swings = (BridgeTask.swings or 0) + 1
        BridgeTask.info = "swing " .. tostring(BridgeTask.swings)


        pcall(function()
            if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
                BridgeSkills.add("Strength", 2, "chop")
            end
        end)



        pcall(function()
            if BridgeSkills ~= nil and BridgeSkills.rollMaintenance ~= nil then
                local mxp = BridgeSkills.rollMaintenance(axe)
                if mxp > 0 then BridgeSkills.add("Maintenance", mxp, "chop") end
            end
        end)
    end

    local fin = false
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if (age > BridgeTask.MIN_SWING and (fin or bump ~= (BridgeTask.chopCurrent or BridgeTask.CHOP_ANIM)))
            or age >= BridgeTask.SWING_MAX then
        BridgeTask.swingStart = nil
    end
    return true
end

function BridgeTask.kinds.chopTree.leave(body)
    BridgeTask.clearChop(body)
end
