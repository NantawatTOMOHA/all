local T = BridgeTask
local K = T.K
local U = T.U
local applyClean = T.applyClean
local ashCleanAnim = T.ashCleanAnim
local beginCleanHands = T.beginCleanHands
local cleanSound = T.cleanSound
local endCleanHands = T.endCleanHands
local implementVariant = T.implementVariant
local isBroom = T.isBroom
local restoreForcedWalk = T.restoreForcedWalk
local stainIsWall = T.stainIsWall
local stopCleanSound = T.stopCleanSound
local vineCleanAnim = T.vineCleanAnim
local vineUseEndurance = T.vineUseEndurance

BridgeTask.kinds.cleanUp = {}

BridgeTask.kinds.cleanUp.unavailableSpeech = "JobNoSupplies"

function BridgeTask.kinds.cleanUp.available(body)
    return true
end

function BridgeTask.kinds.cleanUp.missing(body)
    if BridgeTask.findCleanStainItem(body) == nil
            and BridgeTask.findAshTool(body) == nil
            and BridgeTask.findCutTool(body) == nil then
        return "implement"
    end
    return nil
end

function BridgeTask.kinds.cleanUp.update(body)
    if BridgeTask.CLEANING_ENABLED ~= 1 then return BridgeTask.finish() end


    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end



    if BridgeTask.cleanStowPending then
        local moving = false
        pcall(function() moving = BridgeWeapon ~= nil and BridgeWeapon.busy() end)
        if moving then
            BridgeTask.info = "putting weapon away"
            return true
        end
        BridgeTask.cleanStowPending = false
    end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        local bx, by = body:getX(), body:getY()
        local bestI, bestD = nil, nil
        local bestAnyI, bestAnyD = nil, nil
        local bodyKey = BridgeTask.enclosureKey(body)
        local i = 1
        while i <= #BridgeTask.queue do
            local t = BridgeTask.queue[i]
            local sq = getCell():getGridSquare(t.x, t.y, t.z)
            local d = (bx - t.x) ^ 2 + (by - t.y) ^ 2
            if bestAnyD == nil or d < bestAnyD then bestAnyD = d; bestAnyI = i end
            if bodyKey == nil or BridgeTask.enclosureKeyOf(sq) == bodyKey then
                if bestD == nil or d < bestD then bestD = d; bestI = i end
            end
            i = i + 1
        end
        local must = BridgeTask.mustTarget
        if must ~= nil then
            BridgeTask.mustTarget = nil
            for j = 1, #BridgeTask.queue do
                local t = BridgeTask.queue[j]
                if t.x == must.x and t.y == must.y and t.z == must.z then bestI = j break end
            end
        end
        if bestI == nil then bestI, bestD = bestAnyI, bestAnyD end
        if bestI == nil then
            BridgeTask.info = "nothing reachable"
            return BridgeTask.finish()
        end
        target = table.remove(BridgeTask.queue, bestI)
        BridgeTask.current = target
        BridgeTask.phase = "walk"
        BridgeTask.swings = 0
        BridgeTask.since = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.swingStart = nil
        BridgeTask.still = 0
        BridgeTask.checkX = nil
        BridgeTask.animHold = 0
        BridgeTask.animLogged = false
        BridgeTask.cleanRounds = 0
        BridgeTask.cleanApplied = {}
        BridgeTask.cleanKindCache, BridgeTask.cleanClassKey, BridgeTask.cleanClassAt, BridgeTask.cleanWallCache = nil, nil, nil, nil
        BridgeTask.vineObject = nil
        BridgeTask.chargeCleanSpend()
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
    end

    local square = getCell():getGridSquare(target.x, target.y, target.z)
    local targetKey = target.x .. "," .. target.y .. "," .. target.z
    if BridgeTask.cleanClassKey ~= targetKey
            or (Bridge.tick - (BridgeTask.cleanClassAt or -99999)) >= 30 then
        BridgeTask.cleanClassKey = targetKey
        BridgeTask.cleanClassAt = Bridge.tick
        BridgeTask.cleanKindCache = BridgeTask.cleanCanDo(body, square, BridgeTask.cleanApplied)
        BridgeTask.cleanWallCache = nil
        if BridgeTask.cleanKindCache == "blood" or BridgeTask.cleanKindCache == "grime" then
            BridgeTask.cleanWallCache = stainIsWall(square)
        end
        if Bridge.tick % 60 == 0 then
            U.log(string.format("target %d,%d enclosure=%s", target.x, target.y, tostring(BridgeTask.enclosureKeyOf(square))))
        end
    end

    local kind = BridgeTask.cleanKindCache
    if kind == nil then
        BridgeTask.recordCleanNeeds(body, square)
        BridgeTask.clearChop(body)
        pcall(stopCleanSound, body)
        BridgeTask.info = "clean"
        BridgeTask.current = nil
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        return true
    end
    local tool, cleaner = BridgeTask.cleanGear(body, kind)

    BridgeTask.cleanSpan = (kind == "vine") and BridgeTask.VINE_TIME or BridgeTask.SCRUB_TIME





    if tool ~= nil or kind == "glass" or kind == "window" then
        beginCleanHands(body, kind, tool, cleaner)
    end

    local reach = BridgeTask.CLEAN_RANGE

    if kind == "window" or kind == "glass" then reach = 1.0 end
    if BridgeTask.phase == "scrub" then reach = reach + 1.0 end
    local walk, why = BridgeTask.walkTo(body, target, reach)
    if walk == "unreachable" then return BridgeTask.dropTarget(why) end
    if walk == "walking" then return true end

    if BridgeTask.phase ~= "scrub" then
        BridgeTask.phase = "scrub"
        BridgeTask.since = Bridge.time
        BridgeTask.scrubStart = Bridge.time
        BridgeTask.swings = 0
        BridgeTask.swingStart = nil
        BridgeTask.swingHit = false
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "scrubbing"
        cleanSound(body, square, kind, tool)
        if kind == "vine" then

            pcall(function()
                addSound(body, body:getX(), body:getY(), body:getZ(), 20, 10)
            end)
        end
        U.log(string.format("arrived at clean-up %d,%d kind=%s", target.x, target.y, tostring(kind)))
    end

    if (Bridge.time - (BridgeTask.since or Bridge.time)) > BridgeTask.SCRUB_TIMEOUT then
        BridgeTask.clearChop(body)
        BridgeTask.info = "skip stubborn stain"
        return BridgeTask.dropTarget(nil)
    end
    if kind == "vine" then

        if BridgeTask.vineObject == nil and BridgeClean ~= nil then
            BridgeTask.vineObject = BridgeClean.squareVine(square)
        end
        local vineObj = BridgeTask.vineObject
        if vineObj ~= nil then
            pcall(function() body:faceThisObject(vineObj) end)
        else
            pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
        end
    else
        pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
    end


    local wall = false
    if kind == "blood" or kind == "grime" then
        wall = BridgeTask.cleanWallCache == true
    elseif kind == "graffiti" then
        wall = true
    end
    local anim
    if kind == "window" then
        anim = BridgeTask.LOOT_MID
    elseif kind == "glass" then
        anim = BridgeTask.LOOT_LOW
    elseif kind == "ashes" then
        anim = ashCleanAnim(tool)
    elseif kind == "vine" then
        anim = vineCleanAnim(tool)
    elseif kind == "grime" and isBroom(tool) and not wall then


        anim = BridgeTask.RAKE_ANIM
    else
        local tbl = wall and BridgeTask.SCRUB_WALL_BY_TOOL or BridgeTask.SCRUB_FLOOR_BY_TOOL
        anim = tbl[implementVariant(tool)]
            or (wall and BridgeTask.SCRUB_WALL_SPONGE or BridgeTask.SCRUB_FLOOR_SPONGE)
    end
    if not BridgeTask.animLogged then
        BridgeTask.animLogged = true
        U.log(string.format("clean anim=%s kind=%s wall=%s", tostring(anim), tostring(kind), tostring(wall)))
    end




    local cleanEvent = K.CLEAN_EVENT[kind] or "EvCleaning"
    if (Bridge.time - (BridgeTask.lastCleanSayCheck or 0)) >= K.SECOND then
        BridgeTask.lastCleanSayCheck = Bridge.time
        if (Bridge.time - (BridgeTask.lastCleanSay or -99999)) >= BridgeTask.CLEAN_SAY_COOLDOWN
                and ZombRand(100) < 30 then
            local said = false
            pcall(function()
                said = BridgeMoments ~= nil
                    and BridgeMoments.say(cleanEvent, BridgeTask.CLEAN_SAY_COOLDOWN, true, "CleanUp") == true
            end)
            if said then BridgeTask.lastCleanSay = Bridge.time end
        end
    end

    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    if BridgeTask.swingStart == nil then
        if (BridgeTask.animHold or 0) > 0 then
            BridgeTask.animHold = BridgeTask.animHold - 1
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.info = "resettling scrub"
            return true
        end
        BridgeTask.swingStart = Bridge.time
        BridgeTask.swingHit = false
        pcall(function() body:setVariable("NotAloneHitNow", false) end)
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
        return true
    end

    local age = (Bridge.time - BridgeTask.swingStart) * U.ffMult()


    if age >= BridgeTask.SCRUB_GUARD then
        local fin, playing = false, false
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        pcall(function()
            playing = body:getActionStateName() == "bumped"
                and tostring(body:getBumpType()) == anim
        end)
        if not playing then
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            BridgeTask.animHold = 2
            BridgeTask.swingStart = nil
            BridgeTask.info = "scrub anim lost, restarting"
            return true
        end
        if fin or bump ~= anim then

            BridgeTask.swingStart = nil
        end
    end




    local workTime = BridgeTask.SCRUB_TIME
    if kind == "vine" then workTime = BridgeTask.VINE_TIME end
    if (Bridge.time - (BridgeTask.scrubStart or Bridge.time)) * U.ffMult() >= workTime then
        applyClean(body, square, kind)
        if kind == "vine" then



            pcall(function() square:playSound("ChopTree") end)
            pcall(function()
                addSound(body, body:getX(), body:getY(), body:getZ(), 20, 1)
            end)
            vineUseEndurance(body, tool)
        end
        BridgeTask.swings = (BridgeTask.swings or 0) + 1
        BridgeTask.info = "clean " .. tostring(kind) .. " " .. tostring(BridgeTask.swings)


        if Bridge ~= nil and Bridge.mp then
            BridgeTask.cleanApplied[kind] = true
        end



        if cleaner ~= nil then
            BridgeTask.noteCleanSpend(cleaner)
        end




        local remaining = BridgeTask.cleanCanDo(body, square, BridgeTask.cleanApplied)
        if remaining == nil then

            BridgeTask.chargeCleanSpend()
            BridgeTask.clearChop(body)
            pcall(stopCleanSound, body)
            BridgeTask.info = "clean"
            BridgeTask.markDone()
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        BridgeTask.cleanKindCache = remaining
        BridgeTask.cleanClassAt = Bridge.tick
        BridgeTask.cleanWallCache = nil
        if remaining == "blood" or remaining == "grime" then
            BridgeTask.cleanWallCache = stainIsWall(square)
        end


        BridgeTask.cleanRounds = (BridgeTask.cleanRounds or 0) + 1
        if BridgeTask.cleanRounds > 8 then
            BridgeTask.info = "clean round cap"
            return BridgeTask.dropTarget(nil)
        end
        BridgeTask.scrubStart = Bridge.time
        cleanSound(body, square, kind, tool)
    end

    if age >= BridgeTask.SWING_MAX then
        BridgeTask.swingStart = nil
    end
    return true
end

function BridgeTask.kinds.cleanUp.leave(body)
    BridgeTask.clearChop(body)


    if BridgeTask.cleanStowPending then
        BridgeTask.cleanStowPending = false
        if body ~= nil then pcall(function() BridgeWeapon.cancelMove(body) end) end
    end
    if body ~= nil then pcall(endCleanHands, body) end
    if body ~= nil then pcall(stopCleanSound, body) end
    restoreForcedWalk()
    BridgeTask.deferred = {}
end
