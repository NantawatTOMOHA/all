local T = BridgeTask
local K = T.K
local U = T.U
local ensureInMain = T.ensureInMain
local plantKind = T.plantKind
local restoreForcedWalk = T.restoreForcedWalk
local vineCleanAnim = T.vineCleanAnim
local vineUseEndurance = T.vineUseEndurance

function U.dropBushTargets()
    local i = 1
    while i <= #BridgeTask.queue do
        local t = BridgeTask.queue[i]
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(t.x, t.y, t.z) end)
        if plantKind(sq) == "bush" and (BridgePlants == nil or not BridgePlants.squareGrass(sq)) then
            table.remove(BridgeTask.queue, i)
        else
            i = i + 1
        end
    end
end

BridgeTask.kinds.clearPlants = {}

function BridgeTask.kinds.clearPlants.available(body)
    return BridgeTask.CLEARING_ENABLED == 1
end

function BridgeTask.kinds.clearPlants.missing(body)
    if BridgeTask.findCutTool(body) == nil then return "cut" end
    return nil
end

function BridgeTask.clearPlantStep(body, target, kind, opts, state)
    local T = state or BridgeTask
    if T == nil or body == nil or target == nil or kind == nil then return "skip" end
    opts = opts or {}
    local square = getCell():getGridSquare(target.x, target.y, target.z)
    if square == nil then return "skip" end

    local reach = T.CLEAR_RANGE
    if T.phase == "work" then reach = reach + 1.0 end
    local walk, why = T.walkTo(body, target, reach)
    if walk == "unreachable" then
        T.phase = nil
        T.swingStart = nil
        T.animLogged = false
        return "unreachable", why
    end
    if walk == "walking" then return "busy" end

    if T.phase ~= "work" then
        T.phase = "work"
        T.clearStart = Bridge.time
        T.swings = 0
        T.swingStart = nil
        T.swingHit = false
        pcall(function() BridgeMove.stopPath(body) end)
        T.info = "clearing"
        U.log(string.format("arrived at clear %d,%d kind=%s", target.x, target.y, tostring(kind)))
    end

    if (Bridge.time - (T.since or Bridge.time)) > T.CLEAR_TIMEOUT then
        T.clearChop(body)
        T.info = "skip stubborn plant"
        T.phase = nil
        T.swingStart = nil
        T.animLogged = false
        return "unreachable", nil
    end

    pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)

    local anim = (kind == "bush") and vineCleanAnim(opts.tool) or T.GRASS_ANIM
    if not T.animLogged then
        T.animLogged = true
        U.log(string.format("clear anim=%s kind=%s", tostring(anim), tostring(kind)))
    end

    local sayEvent = opts.sayEvent or "EvClearing"
    local saySlot = opts.saySlot or "Clearing"
    if (Bridge.time - (T.lastClearSayCheck or 0)) >= K.SECOND then
        T.lastClearSayCheck = Bridge.time
        if (Bridge.time - (T.lastClearSay or -99999)) >= T.CLEAR_SAY_COOLDOWN
                and ZombRand(100) < 30 then
            local said = false
            pcall(function()
                said = BridgeMoments ~= nil
                    and BridgeMoments.say(sayEvent, T.CLEAR_SAY_COOLDOWN, true, saySlot) == true
            end)
            if said then T.lastClearSay = Bridge.time end
        end
    end

    if T.swingStart == nil then
        if (T.animHold or 0) > 0 then
            T.animHold = T.animHold - 1
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            T.info = "resettling clear"
            return "busy"
        end
        T.swingStart = Bridge.time
        T.swingHit = false
        pcall(function() body:setVariable("NotAloneHitNow", false) end)
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
        return "busy"
    end

    local age = (Bridge.time - T.swingStart) * U.ffMult()

    if age >= T.SCRUB_GUARD then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped"
                and tostring(body:getBumpType()) == anim
        end)
        if not playing then
            pcall(function() body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
            pcall(function() body:setBumpType("") end)
            T.animHold = 2
            T.swingStart = nil
            T.info = "clear anim lost, restarting"
            return "busy"
        end
    end

    local workTime = (kind == "bush") and T.BUSH_TIME or T.GRASS_TIME
    if (Bridge.time - (T.clearStart or Bridge.time)) * U.ffMult() >= workTime then
        local applied = BridgePlants.applyPlant(square, kind, body)
        if applied == "noRoom" then
            T.info = "no room for clippings"
            T.phase = nil
            T.clearStart = nil
            T.swingStart = nil
            T.swingHit = false
            T.animHold = 0
            T.animLogged = false
            return "noRoom"
        end
        if Bridge ~= nil and Bridge.mp then
            pcall(function()
                sendClientCommand(BridgeData.owner(), "Bridge", "clearPlants",
                    { x = square:getX(), y = square:getY(), z = square:getZ(), kind = kind })
            end)
        end
        if kind == "bush" then
            pcall(function() square:playSound("ChopTree") end)
            pcall(function() addSound(body, body:getX(), body:getY(), body:getZ(), 20, 1) end)
            vineUseEndurance(body, opts.tool)
        else
            pcall(function() square:playSound("RemovePlant") end)
            pcall(function() addSound(body, body:getX(), body:getY(), body:getZ(), 10, 5) end)
            pcall(function()
                local skill = body:getPerkLevel(Perks.Farming)
                local use = (1 - (skill * 0.05)) * T.GRASS_ENDURANCE
                if use > 0 then body:getStats():remove(CharacterStat.ENDURANCE, use) end
            end)
        end
        T.swings = (T.swings or 0) + 1
        T.info = "clear " .. tostring(kind) .. " " .. tostring(T.swings)
        T.clearChop(body)
        T.markDone()
        T.phase = nil
        T.clearStart = nil
        T.swingStart = nil
        T.swingHit = false
        T.animHold = 0
        T.animLogged = false
        return "done"
    end

    if age >= T.SWING_MAX then T.swingStart = nil end
    return "busy"
end

function BridgeTask.kinds.clearPlants.update(body)
    if BridgeTask.CLEARING_ENABLED ~= 1 then return BridgeTask.finish() end

    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end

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
        if bestI == nil then bestI, bestD = bestAnyI, bestAnyD end
        if bestI == nil then
            BridgeTask.info = "nothing to clear"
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
        BridgeTask.clearStart = nil
        BridgeTask.plantKindCache, BridgeTask.plantKindKey, BridgeTask.plantKindAt = nil, nil, nil
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
    end

    local square = getCell():getGridSquare(target.x, target.y, target.z)
    local plantKey = target.x .. "," .. target.y .. "," .. target.z
    if BridgeTask.plantKindKey ~= plantKey
            or (Bridge.tick - (BridgeTask.plantKindAt or -99999)) >= 30 then
        BridgeTask.plantKindKey = plantKey
        BridgeTask.plantKindAt = Bridge.tick
        BridgeTask.plantKindCache = plantKind(square)
    end
    local kind = BridgeTask.plantKindCache
    if kind == nil then
        BridgeTask.clearChop(body)
        BridgeTask.info = "clear"
        BridgeTask.current = nil
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        return true
    end

    local tool = nil
    if kind == "bush" then
        tool = BridgeTask.cachedTool(body, "cut", BridgeTask.findCutTool, BridgeTask.toolOk)
        if tool == nil then
            BridgeTask.clearNeedCut = true
            U.dropBushTargets()
            Bridge.speak("JobNeedCutTool")
            BridgeTask.clearChop(body)
            BridgeTask.current = nil
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        if body:getPrimaryHandItem() ~= tool then
            ensureInMain(body, tool)
            pcall(function()
                body:setPrimaryHandItem(tool)
                if tool:isTwoHandWeapon() or tool:isRequiresEquippedBothHands() then body:setSecondaryHandItem(tool) end
                body:resetModelNextFrame()
            end)
        end
    end

    local res, why = BridgeTask.clearPlantStep(body, target, kind, { tool = tool })
    if res == "done" then
        BridgeTask.current = nil
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        return true
    end
    if res == "busy" then return true end
    if res == "noRoom" then
        BridgeTask.current = nil
        BridgeTask.lootFull = true
        return BridgeTask.finish()
    end
    if res == "unreachable" then
        BridgeTask.current = nil
        return BridgeTask.dropTarget(why)
    end
    BridgeTask.current = nil
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end

function BridgeTask.kinds.clearPlants.leave(body)
    BridgeTask.clearChop(body)
    restoreForcedWalk()
    BridgeTask.clearNeedCut = nil
    BridgeTask.clearStart = nil
    BridgeTask.deferred = {}
end
