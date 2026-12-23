local T = BridgeTask
local K = T.K
local U = T.U
local ownerNear = T.ownerNear
local restoreForcedWalk = T.restoreForcedWalk
local sitDown = T.sitDown
local standUp = T.standUp

local function corpseIsBurning(sq)
    if sq == nil then return false end
    local burn = false
    pcall(function() burn = sq:has(IsoFlagType.burning) == true end)
    return burn
end

local function corpseOn(sq)
    local found = nil
    if sq == nil then return nil end
    pcall(function()
        local list = sq:getStaticMovingObjects()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoDeadBody") and not o:isAnimal() then found = o return end
        end
    end)
    if found == nil then
        pcall(function()
            local list = sq:getDeadBodys()
            for i = 0, (list and list:size() or 0) - 1 do
                local o = list:get(i)
                if o ~= nil and not o:isAnimal() then found = o return end
            end
        end)
    end
    return found
end

local function corpseNearest(sq, cx, cy)
    local best, bestD = nil, nil
    if sq == nil then return nil end
    pcall(function()
        local list = sq:getStaticMovingObjects()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoDeadBody") and not o:isAnimal() then
                local d = 0
                if cx ~= nil and cy ~= nil then
                    d = (o:getX() - cx) ^ 2 + (o:getY() - cy) ^ 2
                end
                if bestD == nil or d < bestD then best, bestD = o, d end
            end
        end
    end)
    if best == nil then best = corpseOn(sq) end
    return best
end

function U.dropSquareValid(sq)
    if sq == nil then return false end
    local floor = nil
    pcall(function() floor = sq:getFloor() end)
    if floor == nil then return false end
    if corpseIsBurning(sq) then return false end
    return true
end

function U.resolveDropSquare(dest)
    if dest == nil then return nil end
    local cell = getCell()
    local best, bestD = nil, nil
    local w = tonumber(dest.w) or 1
    local h = tonumber(dest.h) or 1
    if w > 1 or h > 1 then
        local cx, cy = dest.x + (w - 1) / 2, dest.y + (h - 1) / 2
        for x = dest.x, dest.x + w - 1 do
            for y = dest.y, dest.y + h - 1 do
                local sq = nil
                pcall(function() sq = cell:getGridSquare(x, y, dest.z) end)
                if U.dropSquareValid(sq) then
                    local d = (x - cx) ^ 2 + (y - cy) ^ 2
                    if bestD == nil or d < bestD then best, bestD = sq, d end
                end
            end
        end
        return best
    end
    local maxR = BridgeTask.CORPSE_DROP_SEARCH
    for dx = -maxR, maxR do
        for dy = -maxR, maxR do
            local sq = nil
            pcall(function() sq = cell:getGridSquare(dest.x + dx, dest.y + dy, dest.z) end)
            if U.dropSquareValid(sq) then
                local d = dx * dx + dy * dy
                if bestD == nil or d < bestD then best, bestD = sq, d end
            end
        end
    end
    return best
end

local function corpseBendClear(body)
    if body == nil then return end
    pcall(function()
        body:setVariable("NotAloneHitNow", false)
        body:setVariable("BumpAnimFinished", true)
        body:changeState(ZombieIdleState.instance())
        body:setBumpType("")
    end)
end

local function corpseDropLocal(sq, carry)
    if sq == nil or carry == nil then return false end
    local done = false
    local mp = Bridge ~= nil and Bridge.mp == true
    local function placeObject()
        if carry.corpse == nil then return end
        pcall(function()
            local c = carry.corpse
            c:setX(sq:getX() + 0.5)
            c:setY(sq:getY() + 0.5)
            c:setZ(sq:getZ())
            if c.setSquare ~= nil then c:setSquare(sq) end
            if c.setCurrent ~= nil then c:setCurrent(sq) end
            sq:addCorpse(c, false)
            done = true
        end)
    end
    if not mp then placeObject() end
    if not done and carry.item ~= nil then
        pcall(function() sq:tryAddCorpseToWorld(carry.item, 0.5, 0.5) done = true end)
    end
    if not done then placeObject() end
    return done
end

function BridgeTask.corpseToServer(name, args, localFn)
    if isClient() then

        if localFn ~= nil then pcall(localFn) end
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", name, args) end)
        return true
    end
    local mp = false
    pcall(function() mp = isMultiplayer() end)
    if mp then

        pcall(function()
            if BridgeServer ~= nil and BridgeServer.Commands ~= nil
                    and BridgeServer.Commands[name] ~= nil then
                BridgeServer.Commands[name](getPlayer(), args)
            end
        end)
        return true
    end
    if localFn ~= nil then pcall(localFn) end
    return true
end

local function corpseBend(body, workTime)
    if body == nil then return false end
    if BridgeTask.swingStart == nil then
        if (BridgeTask.animHold or 0) > 0 then
            BridgeTask.animHold = BridgeTask.animHold - 1
            corpseBendClear(body)
            BridgeTask.info = "resettling bend"
            return false
        end
        BridgeTask.swingStart = Bridge.time
        pcall(function()
            body:setVariable("NotAloneHitNow", false)
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(BridgeTask.LOOT_LOW)
        end)
        return false
    end
    local age = (Bridge.time - BridgeTask.swingStart) * U.ffMult()
    if age >= BridgeTask.SCRUB_GUARD then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped"
                and tostring(body:getBumpType()) == BridgeTask.LOOT_LOW
        end)
        if not playing then
            corpseBendClear(body)
            BridgeTask.animHold = 2
            BridgeTask.swingStart = nil
            BridgeTask.info = "bend anim lost, restarting"
            return false
        end
    end
    if (Bridge.time - (BridgeTask.corpseStart or Bridge.time)) * U.ffMult() >= workTime then
        return true
    end
    return false
end

BridgeTask.kinds.moveCorpses = {}

function BridgeTask.kinds.moveCorpses.available(body)
    return BridgeTask.MOVE_CORPSES_ENABLED == 1
end

function BridgeTask.kinds.moveCorpses.missing(body)
    return nil
end

function BridgeTask.kinds.moveCorpses.update(body)
    if BridgeTask.MOVE_CORPSES_ENABLED ~= 1 then return BridgeTask.finish() end
    if BridgeMove ~= nil then
        BridgeMove.forcedWalk = (BridgeTask.carryCorpse ~= nil)
            and BridgeTask.CORPSE_HAUL_WALK or "Walk"
    end


    if BridgeTask.corpseRest then
        pcall(function() BridgeMove.stopPath(body) end)
        if Bridge.time < (BridgeTask.corpseRestSitAt or 0) then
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
        if f <= (1 - U.workValue("resumeStamina", BridgeTask.CORPSE_RESUME_STAMINA)) then
            BridgeTask.corpseRest = false
            standUp(body)
            BridgeTask.corpseResumeAt = Bridge.time + BridgeTask.CORPSE_RESUME_DELAY
            BridgeTask.info = "getting up"
            if ownerNear(body, BridgeTask.CORPSE_REST_SAY_RANGE) then
                pcall(function()
                    if BridgeMoments ~= nil then
                        BridgeMoments.say("EvRested", BridgeTask.CORPSE_REST_SAY_COOLDOWN, true, "CorpseRested")
                    end
                end)
            end
        end
        return true
    end


    if BridgeTask.corpseResumeAt ~= nil then
        if Bridge.time < BridgeTask.corpseResumeAt then
            pcall(function() BridgeMove.stopPath(body) end)
            BridgeTask.info = "getting back to it"
            return true
        end
        BridgeTask.corpseResumeAt = nil
        BridgeTask.since = Bridge.time
        BridgeTask.progressAt = Bridge.time
    end


    if BridgeTask.carryCorpse == nil and BridgeFight ~= nil
            and (BridgeFight.fatigue or 0) >= U.workValue("restFatigue", BridgeTask.CORPSE_REST_AT)
            and (BridgeTask.current ~= nil or #BridgeTask.queue > 0) then
        BridgeTask.corpseRest = true
        BridgeTask.corpseRestSitAt = Bridge.time + BridgeTask.CORPSE_REST_SIT_DELAY
        BridgeTask.corpsePhase = nil
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "winded"
        if ownerNear(body, BridgeTask.CORPSE_REST_SAY_RANGE) then
            pcall(function()
                if BridgeMoments ~= nil then
                    BridgeMoments.say("EvWinded", BridgeTask.CORPSE_REST_SAY_COOLDOWN, true, "CorpseRest")
                end
            end)
        end
        return true
    end


    if (Bridge.time - (BridgeTask.lastCorpseSayCheck or 0)) >= K.SECOND then
        BridgeTask.lastCorpseSayCheck = Bridge.time
        if (Bridge.time - (BridgeTask.lastCorpseSay or -99999)) >= BridgeTask.CORPSE_SAY_COOLDOWN
                and ZombRand(100) < 25 then
            local said = false
            pcall(function()
                said = BridgeMoments ~= nil
                    and BridgeMoments.say("EvDraggingCorpse", BridgeTask.CORPSE_SAY_COOLDOWN, true, "DraggingCorpse") == true
            end)
            if said then BridgeTask.lastCorpseSay = Bridge.time end
        end
    end


    if BridgeTask.carryCorpse ~= nil then
        return BridgeTask.kinds.moveCorpses.haul(body)
    end


    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        BridgeTask.current = target
        BridgeTask.corpsePhase = nil
        BridgeTask.corpseStart = nil
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        BridgeTask.since = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.still = 0
        BridgeTask.checkX = nil
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
    end

    local sq = nil
    pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
    local corpse = corpseOn(sq)
    if corpse == nil then
        local mv, dead = -1, -1
        pcall(function()
            if sq ~= nil then
                local a = sq:getStaticMovingObjects()
                mv = a ~= nil and a:size() or 0
                local b = sq:getDeadBodys()
                dead = b ~= nil and b:size() or 0
            end
        end)
        U.log(string.format("corpse gone t=%d,%d,%d sq=%s mv=%d dead=%d body=%.2f,%.2f",
            target.x, target.y, target.z, tostring(sq ~= nil), mv, dead,
            body:getX(), body:getY()))
        BridgeTask.info = "corpse gone"
        corpseBendClear(body)
        BridgeTask.current = nil
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        return true
    end

    local reach = BridgeTask.CORPSE_RANGE
    if BridgeTask.corpsePhase == "bend" then reach = reach + 1.0 end
    local walk, why = BridgeTask.walkTo(body, target, reach, nil, nil, nil, BridgeTask.CORPSE_WALK_OPTS)
    if walk == "unreachable" then return BridgeTask.dropTarget(why) end
    if walk == "walking" then return true end

    if BridgeTask.corpsePhase ~= "bend" then
        BridgeTask.corpsePhase = "bend"
        BridgeTask.corpseStart = Bridge.time
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "bending to the body"
        U.log(string.format("arrived at corpse %d,%d", target.x, target.y))
    end

    if (Bridge.time - (BridgeTask.corpseStart or Bridge.time)) > BridgeTask.CORPSE_TIMEOUT then
        corpseBendClear(body)
        BridgeTask.info = "skip stubborn corpse"
        return BridgeTask.dropTarget(nil)
    end

    pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)

    if corpseBend(body, BridgeTask.CORPSE_PICKUP_MS) then
        local item = nil
        pcall(function() item = corpse:getItem() end)
        local cx, cy = target.x + 0.5, target.y + 0.5
        pcall(function() cx, cy = corpse:getX(), corpse:getY() end)
        BridgeTask.carryCorpse = { item = item, corpse = corpse }
        BridgeTask.carrySource = { x = target.x, y = target.y, z = target.z }
        BridgeTask.corpseToServer("corpseGrab",
            { x = target.x, y = target.y, z = target.z, cx = cx, cy = cy },
            function()
                if sq ~= nil then pcall(function() sq:removeCorpse(corpse, false) end) end
            end)
        corpseBendClear(body)
        BridgeTask.swingStart = nil
        BridgeTask.corpsePhase = "haul"
        BridgeTask.current = nil
        BridgeTask.since = Bridge.time
        BridgeTask.progressAt = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.bestD = nil
        BridgeTask.info = "carrying the body"
        U.log("corpse picked up")
        return true
    end
    return true
end

function BridgeTask.kinds.moveCorpses.haul(body)
    local dest = BridgeTask.corpseDest
    if dest == nil and BridgeData ~= nil and type(BridgeData.corpseSpotOf) == "function" then
        dest = BridgeData.corpseSpotOf(Bridge.store)
        BridgeTask.corpseDest = dest
    end
    if dest == nil then return BridgeTask.kinds.moveCorpses.dropHere(body) end

    local walkDest = dest
    local dw = tonumber(dest.w) or 1
    local dh = tonumber(dest.h) or 1
    if dw > 1 or dh > 1 then
        walkDest = { x = dest.x + math.floor((dw - 1) / 2), y = dest.y + math.floor((dh - 1) / 2), z = dest.z }
    end

    local walk, why = BridgeTask.walkTo(body, walkDest, BridgeTask.CORPSE_RANGE, false, true, nil, BridgeTask.CORPSE_WALK_OPTS)
    if walk == "unreachable" then
        BridgeTask.markUnreachable(why, true)
        return BridgeTask.kinds.moveCorpses.dropHere(body, true)
    end
    if walk == "walking" then return true end

    if BridgeTask.corpsePhase ~= "drop" then
        BridgeTask.corpsePhase = "drop"
        BridgeTask.corpseStart = Bridge.time
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = "bending to set it down"
        U.log("arrived at destination")
    end

    if (Bridge.time - (BridgeTask.corpseStart or Bridge.time)) > BridgeTask.CORPSE_TIMEOUT then
        return BridgeTask.kinds.moveCorpses.dropHere(body)
    end

    pcall(function() body:faceLocationF(walkDest.x + 0.5, walkDest.y + 0.5) end)

    if corpseBend(body, BridgeTask.CORPSE_DROP_MS) then
        local sq = U.resolveDropSquare(dest)
        if sq == nil then return BridgeTask.kinds.moveCorpses.dropHere(body) end
        return BridgeTask.kinds.moveCorpses.placeCarry(sq, body)
    end
    return true
end

function BridgeTask.kinds.moveCorpses.placeCarry(sq, body)
    local carry = BridgeTask.carryCorpse
    if carry == nil then return true end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    BridgeTask.corpseToServer("corpseDrop", { x = x, y = y, z = z },
        function() corpseDropLocal(sq, carry) end)
    corpseBendClear(body)

    local tiles = 1
    local src = BridgeTask.carrySource
    if src ~= nil then tiles = math.sqrt((src.x - x) ^ 2 + (src.y - y) ^ 2) end
    local use = BridgeTask.CORPSE_STAMINA_PER + tiles * BridgeTask.CORPSE_STAMINA_PER_TILE
    pcall(function()
        if BridgeFight ~= nil then
            BridgeFight.fatigue = math.min(1, (BridgeFight.fatigue or 0) + use)
        end
    end)
    pcall(function()
        if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
            BridgeSkills.add("Strength", BridgeTask.CORPSE_XP_STRENGTH, "corpse")
            BridgeSkills.add("Fitness", BridgeTask.CORPSE_XP_FITNESS, "corpse")
        end
    end)

    BridgeTask.markDone()
    BridgeTask.corpseCarried = (BridgeTask.corpseCarried or 0) + 1
    BridgeTask.carryCorpse = nil
    BridgeTask.carrySource = nil
    BridgeTask.corpsePhase = nil
    BridgeTask.corpseStart = nil
    BridgeTask.swingStart = nil
    BridgeTask.current = nil
    BridgeTask.since = Bridge.time
    BridgeTask.progressAt = Bridge.time
    BridgeTask.info = "body on the pile"
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end

function BridgeTask.kinds.moveCorpses.dropHere(body, quiet)
    local carry = BridgeTask.carryCorpse
    if carry == nil then return BridgeTask.finish() end
    local sq = nil
    pcall(function() sq = body ~= nil and body:getCurrentSquare() or nil end)
    if sq == nil then
        local src = BridgeTask.carrySource
        if src ~= nil then pcall(function() sq = getCell():getGridSquare(src.x, src.y, src.z) end) end
    end
    if sq == nil then
        if not quiet then Bridge.speak("JobBodyDropBlocked") end
        return BridgeTask.finish()
    end
    local drop = nil
    pcall(function() drop = U.resolveDropSquare({ x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end)
    if drop == nil then drop = sq end
    local x, y, z = drop:getX(), drop:getY(), drop:getZ()
    BridgeTask.corpseToServer("corpseDrop", { x = x, y = y, z = z },
        function() corpseDropLocal(drop, carry) end)
    corpseBendClear(body)
    BridgeTask.carryCorpse = nil
    BridgeTask.carrySource = nil
    BridgeTask.corpsePhase = nil
    BridgeTask.corpseStart = nil
    BridgeTask.swingStart = nil
    BridgeTask.info = quiet and "body dropped after walk failure" or "body set down where she stands"
    if not quiet then Bridge.speak("JobBodyDropBlocked") end
    return BridgeTask.finish()
end

function BridgeTask.kinds.moveCorpses.leave(body)
    if BridgeTask.carryCorpse ~= nil then
        local carry = BridgeTask.carryCorpse
        local sq = nil
        pcall(function() sq = body ~= nil and body:getCurrentSquare() or nil end)
        if sq == nil then
            local src = BridgeTask.carrySource
            if src ~= nil then pcall(function() sq = getCell():getGridSquare(src.x, src.y, src.z) end) end
        end
        if sq ~= nil then
            local x, y, z = sq:getX(), sq:getY(), sq:getZ()
            BridgeTask.corpseToServer("corpseDrop", { x = x, y = y, z = z },
                function() corpseDropLocal(sq, carry) end)
        end
        BridgeTask.carryCorpse = nil
        BridgeTask.carrySource = nil
    end
    corpseBendClear(body)
    BridgeTask.corpsePhase = nil
    BridgeTask.corpseStart = nil
    BridgeTask.swingStart = nil
    BridgeTask.animHold = 0
    restoreForcedWalk()
end
