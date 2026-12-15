-- HF67G3M24: child mobility parity Java-number-safe traversal fix.
-- Extends the proven world-attached M5 child lane with three spouse-derived behaviors:
-- 1) passenger vehicle boarding/exiting,
-- 2) child-owned path-to-seat while spouse is already inside,
-- 3) event-driven low/tall fence traversal after the spouse crosses the same edge.
--
-- No teleport, no direct coordinate follow, no local-player registration, no combat ownership.
-- Doors/stairs remain native pathing. Window traversal is intentionally deferred until fence parity proves stable.

pcall(function() require "Vehicles/TimedActions/ISPathFindAction" end)
pcall(function() require "TimedActions/ISClimbOverFence" end)

TDDUPChildMobilityParity = TDDUPChildMobilityParity or {}
local B = TDDUPChildMobilityParity

B.VERSION = "0.3-hf67g3m24-java-number-safe-traversal"
B.enabled = true
B.tick = B.tick or 0
B.vehicleBoardDistance = 6.0
B.vehicleRetryTicks = 40
B.vehiclePathRefreshTicks = 36
B.traversalEventTicks = 220
B.traversalApproachDistance = 1.20
B.traversalAssistDistance = 7.0
B.traversalPathRefreshTicks = 24
B.traversalAttemptCooldownTicks = 24
B._lastVehicleAttemptTick = -99999
B._lastVehiclePathTick = -99999
B._lastVehicleState = ""
B._lastSpouseSquare = nil
B._traversalEvent = nil
B._lastTraversalAttemptTick = -99999

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUPChildMobility] " .. tostring(label) .. " failed: " .. tostring(a))
    return fallback
end

-- Build 42/Kahlua can expose Java numeric return values (notably Double) as
-- non-Lua-number objects. Passing those directly to tonumber() throws
-- ClassCastException because Kahlua's tonumber Java bridge expects a String.
-- Convert through tostring only when the value is not already a Lua number.
local function safeNum(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, n = pcall(function()
        return tonumber(tostring(value))
    end)
    if ok and n ~= nil then return n end
    return fallback
end

local function actorName(a)
    if not a then return "nil" end
    local d = safe("descriptor", function() return a:getDescriptor() end, nil)
    if d then
        local f = safe("forename", function() return d:getForename() end, "") or ""
        local s = safe("surname", function() return d:getSurname() end, "") or ""
        if tostring(f) ~= "" then
            if tostring(s) ~= "" then return tostring(f) .. " " .. tostring(s) end
            return tostring(f)
        end
    end
    return tostring(a)
end

local function md(a)
    if not a or not a.getModData then return nil end
    return safe("getModData", function() return a:getModData() end, nil)
end

local function squareOf(a)
    if not a or not a.getSquare then return nil end
    return safe("getSquare", function() return a:getSquare() end, nil)
end

local function squareKey(sq)
    if not sq then return "nil" end
    return tostring(sq:getX()) .. ":" .. tostring(sq:getY()) .. ":" .. tostring(sq:getZ())
end

local function followEnabled(child)
    local m = md(child)
    return not (m and tostring(m.TDDUPHF67G3FollowMode or "") == "stay")
end

local function safetyOrActivityOwns(child)
    local m = md(child)
    if not m then return false end
    return m.TDDUPChildSafetyEscapeActive == true
        or m.TDDUPChildActivityActive == true
end

local function getActors()
    local L = rawget(_G, "TDDUPChildLocomotion")
    if type(L) ~= "table" then return nil,nil end
    local child = type(L.ResolveChild) == "function" and select(1, L.ResolveChild()) or nil
    local spouse = type(L.ResolveSpouse) == "function" and select(1, L.ResolveSpouse()) or nil
    return child, spouse
end

local function getVehicle(character, strictOccupancy)
    if not character then return nil end

    -- Build 42 can leave getVehicle()/getCurrentVehicle() holding a stale reference
    -- for a few updates after a character has physically exited.  For the spouse,
    -- isInVehicle()==false is authoritative so Noah is not kept seated by a stale
    -- vehicle pointer.  The child path keeps the old reference fallback because
    -- direct follower vehicle entry can report occupancy a tick later.
    if strictOccupancy == true and character.isInVehicle then
        local inVehicle = safe("isInVehicle", function()
            return character:isInVehicle() == true
        end, nil)
        if inVehicle == false then return nil end
    end

    local v = safe("getVehicle", function()
        if character.getVehicle then return character:getVehicle() end
        return nil
    end, nil)
    if v then return v end
    return safe("getCurrentVehicle", function()
        if character.getCurrentVehicle then return character:getCurrentVehicle() end
        return nil
    end, nil)
end

local function vehicleSeat(vehicle, character)
    if not vehicle or not character then return -1 end
    return safeNum(safe("vehicle:getSeat", function() return vehicle:getSeat(character) end, -1), -1)
end

local function maxPassengers(vehicle)
    if not vehicle then return 0 end
    return safeNum(safe("vehicle:getMaxPassengers", function() return vehicle:getMaxPassengers() end, 0), 0)
end

local function seatUsable(vehicle, child, seat)
    if not vehicle or not child or seat == nil or seat < 0 then return false end
    local installed = safe("vehicle:isSeatInstalled", function()
        if vehicle.isSeatInstalled then return vehicle:isSeatInstalled(seat) end
        return true
    end, true)
    if installed == false then return false end

    local occupied = safe("vehicle:isSeatOccupied", function()
        if vehicle.isSeatOccupied then return vehicle:isSeatOccupied(seat) end
        return false
    end, false)
    if occupied == true then return false end

    local blocked = safe("vehicle:isEnterBlocked", function()
        if vehicle.isEnterBlocked then return vehicle:isEnterBlocked(child, seat) end
        return false
    end, false)
    return blocked ~= true
end

local function chooseSeat(vehicle, child, spouse)
    local count = maxPassengers(vehicle)
    if count <= 0 then return -1 end
    local spouseSeat = vehicleSeat(vehicle, spouse)

    -- Same policy as spouse vehicle bridge: passenger seats first.
    for seat=1,count-1 do
        if seat ~= spouseSeat and seatUsable(vehicle, child, seat) then
            return seat
        end
    end
    if spouseSeat ~= 0 and seatUsable(vehicle, child, 0) then
        return 0
    end
    return -1
end

local function vehicleDistance(vehicle, character)
    if not vehicle or not character then return 999999 end
    local d = safe("vehicle:DistTo", function()
        if vehicle.DistTo then return vehicle:DistTo(character) end
        return nil
    end, nil)
    if d ~= nil then return safeNum(d, 999999) end
    local vx = safe("vehicle:getX", function() return vehicle:getX() end, nil)
    local vy = safe("vehicle:getY", function() return vehicle:getY() end, nil)
    local cx = safe("character:getX", function() return character:getX() end, nil)
    local cy = safe("character:getY", function() return character:getY() end, nil)
    if not vx or not vy or not cx or not cy then return 999999 end
    local dx,dy = vx-cx, vy-cy
    return math.sqrt(dx*dx + dy*dy)
end

local function clearTimedActions(child)
    if not child then return end
    safe("ISTimedActionQueue.clear", function()
        if ISTimedActionQueue then ISTimedActionQueue.clear(child) end
        return true
    end, false)
    safe("characterActions.clear", function()
        if child.getCharacterActions and child:getCharacterActions() then
            child:getCharacterActions():clear()
        end
        return true
    end, false)
end

local function setVehicleOwner(child, active)
    local m = md(child)
    if m then m.TDDUPChildVehicleBridgeActive = active == true end
end

local function setTraversalOwner(child, active)
    local m = md(child)
    if m then m.TDDUPChildTraversalActive = active == true end
end

local function suspendM5(reason)
    local L = rawget(_G, "TDDUPChildLocomotion")
    if L and type(L.SuspendForActivity) == "function" then
        safe("M5.SuspendForActivity", function() return L.SuspendForActivity(reason) end, false)
    end
end

local function resumeM5(reason)
    local L = rawget(_G, "TDDUPChildLocomotion")
    if L and type(L.ResumeAfterActivity) == "function" then
        safe("M5.ResumeAfterActivity", function() return L.ResumeAfterActivity(reason) end, false)
    end
end

local function closeSeatDoors(vehicle, seat, reason)
    if TDDUPCompanionCore and type(TDDUPCompanionCore.closeFollowerVehicleSeatDoors) == "function" then
        safe("closeFollowerVehicleSeatDoors", function()
            TDDUPCompanionCore.closeFollowerVehicleSeatDoors(vehicle, seat, reason)
            return true
        end, false)
    end
end

local function enterVehicle(child, spouse, vehicle, seat)
    if not seatUsable(vehicle, child, seat) then return false, "seat_unusable" end
    setVehicleOwner(child, true)
    suspendM5("child_vehicle_enter")
    clearTimedActions(child)

    safe("setRunning(false)", function() child:setRunning(false) return true end, false)
    if child.setPathfindRunning then
        safe("setPathfindRunning(false)", function() child:setPathfindRunning(false) return true end, false)
    end

    local ok, result = pcall(function() return vehicle:enter(seat, child) end)
    if not ok or result == false then
        setVehicleOwner(child, false)
        resumeM5("child_vehicle_enter_failed")
        return false, "vehicle_enter_failed:" .. tostring(result)
    end

    safe("setCharacterPosition", function() vehicle:setCharacterPosition(child, seat, "inside") return true end, false)
    safe("transmitCharacterPosition", function()
        if vehicle.transmitCharacterPosition then vehicle:transmitCharacterPosition(seat, "inside") end
        return true
    end, false)
    closeSeatDoors(vehicle, seat, "child-direct-enter")
    safe("playPassengerAnim", function()
        if vehicle.playPassengerAnim then vehicle:playPassengerAnim(seat, "idle") end
        return true
    end, false)
    safe("setCollidable(false)", function() child:setCollidable(false) return true end, false)
    safe("vehicle vars", function()
        child:setVariable("TDDUP_InChildVehicle", true)
        child:setVariable("TDDUP_ChildVehicleSeat", tostring(seat))
        return true
    end, false)

    print("[TDDUPChildMobility] vehicle boarded child=" .. actorName(child)
        .. " spouse=" .. actorName(spouse)
        .. " seat=" .. tostring(seat)
        .. " teleport=false")
    return true, "boarded"
end

local function vehicleStopped(vehicle)
    if not vehicle then return true end
    return safe("vehicle:isStopped", function()
        if vehicle.isStopped then return vehicle:isStopped() == true end
        return true
    end, true) == true
end

local function exitVehicle(child, spouse, vehicle, reason)
    if not vehicle or not child then return false, "missing_vehicle" end
    if not vehicleStopped(vehicle) then return false, "vehicle_moving" end

    local seat = vehicleSeat(vehicle, child)
    clearTimedActions(child)
    local ok, result = pcall(function() return vehicle:exit(child) end)
    if not ok or result == false then
        return false, "vehicle_exit_failed:" .. tostring(result)
    end

    if seat >= 0 then
        safe("exit position", function()
            if vehicle.setCharacterPosition then vehicle:setCharacterPosition(child, seat, "outside") end
            if vehicle.transmitCharacterPosition then vehicle:transmitCharacterPosition(seat, "outside") end
            return true
        end, false)
        closeSeatDoors(vehicle, seat, "child-direct-exit")
    end

    safe("post exit stance", function()
        child:setCollidable(true)
        child:setRunning(false)
        if child.setPathfindRunning then child:setPathfindRunning(false) end
        child:setVariable("TDDUP_InChildVehicle", false)
        child:setVariable("TDDUP_ChildVehicleSeat", "")
        if child.ensureOnTile then child:ensureOnTile() end
        if child.setMovingSquareNow then child:setMovingSquareNow() end
        if child.updateLightInfo then child:updateLightInfo() end
        if child.resetModelNextFrame then child:resetModelNextFrame() end
        return true
    end, false)

    setVehicleOwner(child, false)
    resumeM5("child_vehicle_exit")
    print("[TDDUPChildMobility] vehicle exited child=" .. actorName(child)
        .. " spouse=" .. actorName(spouse)
        .. " reason=" .. tostring(reason or "spouse_left"))
    return true, "exited"
end

local function pathToVehicleSeat(child, vehicle, seat)
    if not ISPathFindAction or not ISTimedActionQueue
        or type(ISPathFindAction.pathToVehicleSeat) ~= "function" then
        return false, "pathToVehicleSeat_unavailable"
    end
    setVehicleOwner(child, true)
    suspendM5("child_vehicle_approach")
    local ok, err = pcall(function()
        ISTimedActionQueue.clear(child)
        child:setRunning(true)
        if child.setPathfindRunning then child:setPathfindRunning(true) end
        ISTimedActionQueue.add(ISPathFindAction:pathToVehicleSeat(child, vehicle, seat))
        if child.setPathfindRunning then child:setPathfindRunning(true) end
        child:setRunning(true)
    end)
    if not ok then return false, tostring(err) end
    return true, "path_to_vehicle_seat"
end

local function updateVehicle(child, spouse)
    -- Spouse occupancy must be authoritative: stale getVehicle() references were
    -- keeping Noah seated after Phyllis had already exited.
    local sv = getVehicle(spouse, true)
    local cv = getVehicle(child, false)

    if sv then
        -- A vehicle supersedes fence/path ownership.
        if B._traversalEvent then
            B._traversalEvent = nil
            setTraversalOwner(child, false)
        end
        setVehicleOwner(child, true)

        if cv == sv then
            safe("vehicle passenger stance", function()
                child:setCollidable(false)
                child:setRunning(false)
                if child.setPathfindRunning then child:setPathfindRunning(false) end
                return true
            end, false)
            return true
        end

        if cv and cv ~= sv then
            if vehicleStopped(cv) and (B.tick - B._lastVehicleAttemptTick) >= B.vehicleRetryTicks then
                B._lastVehicleAttemptTick = B.tick
                exitVehicle(child, spouse, cv, "spouse_changed_vehicle")
            end
            return true
        end

        local seat = chooseSeat(sv, child, spouse)
        if seat < 0 then
            if B._lastVehicleState ~= "no-seat" then
                B._lastVehicleState = "no-seat"
                print("[TDDUPChildMobility] vehicle no seat child=" .. actorName(child))
            end
            return true
        end

        local d = vehicleDistance(sv, child)
        if d <= B.vehicleBoardDistance then
            if (B.tick - B._lastVehicleAttemptTick) >= B.vehicleRetryTicks then
                B._lastVehicleAttemptTick = B.tick
                local ok, why = enterVehicle(child, spouse, sv, seat)
                B._lastVehicleState = tostring(why)
                if not ok then
                    print("[TDDUPChildMobility] vehicle board failed child=" .. actorName(child)
                        .. " seat=" .. tostring(seat) .. " why=" .. tostring(why))
                end
            end
            return true
        end

        if (B.tick - B._lastVehiclePathTick) >= B.vehiclePathRefreshTicks then
            B._lastVehiclePathTick = B.tick
            local ok, why = pathToVehicleSeat(child, sv, seat)
            B._lastVehicleState = tostring(why)
            if ok then
                print("[TDDUPChildMobility] vehicle approach child=" .. actorName(child)
                    .. " seat=" .. tostring(seat)
                    .. " distance=" .. string.format("%.2f", d)
                    .. " running=true")
            end
        end
        return true
    end

    if cv then
        setVehicleOwner(child, true)
        if vehicleStopped(cv) and (B.tick - B._lastVehicleAttemptTick) >= B.vehicleRetryTicks then
            B._lastVehicleAttemptTick = B.tick
            exitVehicle(child, spouse, cv, "spouse_left_vehicle")
        end
        return true
    end

    local m = md(child)
    if m and m.TDDUPChildVehicleBridgeActive == true then
        m.TDDUPChildVehicleBridgeActive = false
        B._lastVehicleState = ""
        resumeM5("child_vehicle_owner_released")
    end
    return false
end

local function distToSquare(character, sq)
    if not character or not sq then return 999999 end
    local x = safeNum(safe("getX", function() return character:getX() end, nil), nil)
    local y = safeNum(safe("getY", function() return character:getY() end, nil), nil)
    if not x or not y then return 999999 end
    local dx = x - (sq:getX() + 0.5)
    local dy = y - (sq:getY() + 0.5)
    return math.sqrt(dx*dx + dy*dy)
end

local function dirFromDelta(dx, dy)
    if not IsoDirections then return nil end
    if dx == 1 and dy == 0 then return IsoDirections.E end
    if dx == -1 and dy == 0 then return IsoDirections.W end
    if dx == 0 and dy == 1 then return IsoDirections.S end
    if dx == 0 and dy == -1 then return IsoDirections.N end
    return nil
end

local function squareHasFlag(sq, flag)
    if not sq or not flag then return false end
    local props = safe("square:getProperties", function() return sq:getProperties() end, nil)
    if props then
        local v = safe("properties:has", function() return props:has(flag) end, false)
        if v == true then return true end
    end
    return safe("square:has", function() return sq:has(flag) end, false) == true
end

local function fenceData(aSq, bSq)
    if not aSq or not bSq or not IsoFlagType then return nil end
    if aSq:getZ() ~= bSq:getZ() then return nil end
    local dx = bSq:getX() - aSq:getX()
    local dy = bSq:getY() - aSq:getY()
    if math.abs(dx) + math.abs(dy) ~= 1 then return nil end

    local edgeSq, lowFlag, tallFlag
    if dy ~= 0 then
        edgeSq = dy > 0 and bSq or aSq
        lowFlag = IsoFlagType.HoppableN
        tallFlag = IsoFlagType.TallHoppableN
    else
        edgeSq = dx > 0 and bSq or aSq
        lowFlag = IsoFlagType.HoppableW
        tallFlag = IsoFlagType.TallHoppableW
    end

    local obj = safe("getHoppableTo", function() return aSq:getHoppableTo(bSq) end, nil)
    if not obj then
        obj = safe("getHoppableToBack", function() return bSq:getHoppableTo(aSq) end, nil)
    end

    local tall = squareHasFlag(edgeSq, tallFlag)
    local low = squareHasFlag(edgeSq, lowFlag)
    if obj then
        local objTall = safe("isTallHoppable", function()
            if obj.isTallHoppable then return obj:isTallHoppable() == true end
            return false
        end, false)
        local objHop = safe("isHoppable", function()
            if obj.isHoppable then return obj:isHoppable() == true end
            return false
        end, false)
        tall = tall or objTall == true
        low = low or (objHop == true and objTall ~= true)
    end

    if tall then
        return { kind="tall-fence", object=obj, dx=dx, dy=dy, dir=dirFromDelta(dx,dy) }
    end
    if low then
        return { kind="low-fence", object=obj, dx=dx, dy=dy, dir=dirFromDelta(dx,dy) }
    end
    return nil
end

local function crossedEdge(childSq, ev)
    if not childSq or not ev or not ev.fromSq or not ev.toSq then return false end
    local fx,fy,fz = ev.fromSq:getX(), ev.fromSq:getY(), ev.fromSq:getZ()
    local tx,ty,tz = ev.toSq:getX(), ev.toSq:getY(), ev.toSq:getZ()
    local cx,cy,cz = childSq:getX(), childSq:getY(), childSq:getZ()
    if cz ~= tz then return false end
    local dx,dy = tx-fx, ty-fy
    if dx == 1 and dy == 0 then return cx >= tx end
    if dx == -1 and dy == 0 then return cx <= tx end
    if dy == 1 and dx == 0 then return cy >= ty end
    if dy == -1 and dx == 0 then return cy <= ty end
    return cx == tx and cy == ty
end

local function clearTraversal(child, reason)
    B._traversalEvent = nil
    setTraversalOwner(child, false)
    resumeM5("child_traversal_complete:" .. tostring(reason or "complete"))
    print("[TDDUPChildMobility] traversal released child=" .. actorName(child)
        .. " reason=" .. tostring(reason or "complete"))
end

local function pathToSquare(child, sq, why)
    if not child or not sq or not ISPathFindAction or not ISTimedActionQueue then return false end
    setTraversalOwner(child, true)
    suspendM5("child_traversal_approach")
    local ok, err = pcall(function()
        ISTimedActionQueue.clear(child)
        child:setRunning(true)
        if child.setPathfindRunning then child:setPathfindRunning(true) end
        ISTimedActionQueue.add(ISPathFindAction:pathToLocationF(
            child, sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()))
        if child.setPathfindRunning then child:setPathfindRunning(true) end
        child:setRunning(true)
    end)
    if not ok then
        print("[TDDUPChildMobility] traversal path failed why=" .. tostring(why)
            .. " err=" .. tostring(err))
        return false
    end
    return true
end

local function beginFenceClimb(child, ev)
    if not child or not ev or not ev.dir then return false end
    setTraversalOwner(child, true)
    suspendM5("child_" .. tostring(ev.kind))
    clearTimedActions(child)

    safe("fence stop running", function()
        child:setRunning(false)
        if child.setPathfindRunning then child:setPathfindRunning(false) end
        if child.setSprinting then child:setSprinting(false) end
        if child.setDir then child:setDir(ev.dir) end
        return true
    end, false)

    local ok = false
    if ev.kind == "low-fence" and child.climbOverFence then
        local called, value = pcall(function() return child:climbOverFence(ev.dir) end)
        ok = called == true and value ~= false
    elseif ev.kind == "tall-fence" then
        -- Same preference as spouse traversal: use the vanilla timed action when
        -- the actual tall-hoppable object exists; direct native climb is fallback.
        local tallObj = ev.object
        if tallObj and ISClimbOverFence and ISTimedActionQueue then
            local isTall = safe("isTallHoppable", function()
                return tallObj.isTallHoppable and tallObj:isTallHoppable() == true
            end, false)
            if isTall == true then
                local called = pcall(function()
                    ISTimedActionQueue.clear(child)
                    ISTimedActionQueue.add(ISClimbOverFence:new(child, tallObj, ev.dir))
                end)
                ok = called == true
            end
        end
        if not ok and child.climbOverWall then
            safe("setClimbOverWallSuccess", function()
                if child.setClimbOverWallSuccess then child:setClimbOverWallSuccess(true) end
                if child.setClimbOverWallStruggle then child:setClimbOverWallStruggle(false) end
                return true
            end, false)
            local called, value = pcall(function() return child:climbOverWall(ev.dir) end)
            ok = called == true and value ~= false
        end
    end

    if ok then
        ev.attempted = true
        ev.attemptTick = B.tick
        B._lastTraversalAttemptTick = B.tick
        print("[TDDUPChildMobility] traversal started child=" .. actorName(child)
            .. " kind=" .. tostring(ev.kind)
            .. " from=" .. squareKey(ev.fromSq)
            .. " to=" .. squareKey(ev.toSq)
            .. " teleport=false")
        return true
    end

    return false
end

local function updateSpouseTraversalEvent(spouse)
    local sq = squareOf(spouse)
    if not sq then return end

    local prev = B._lastSpouseSquare
    if prev and prev ~= sq then
        local ev = fenceData(prev, sq)
        if ev then
            ev.fromSq = prev
            ev.toSq = sq
            ev.tick = B.tick
            B._traversalEvent = ev
            print("[TDDUPChildMobility] spouse traversal event=" .. tostring(ev.kind)
                .. " from=" .. squareKey(prev)
                .. " to=" .. squareKey(sq))
        end
    end
    B._lastSpouseSquare = sq
end

local function updateTraversal(child, spouse)
    updateSpouseTraversalEvent(spouse)
    local ev = B._traversalEvent
    if not ev then
        local m = md(child)
        if m and m.TDDUPChildTraversalActive == true then
            setTraversalOwner(child, false)
            resumeM5("child_traversal_no_event")
        end
        return false
    end

    if B.tick - (ev.tick or -99999) > B.traversalEventTicks then
        clearTraversal(child, "event_expired")
        return false
    end

    local csq = squareOf(child)
    if crossedEdge(csq, ev) then
        clearTraversal(child, "edge_crossed")
        return true
    end

    local startDist = distToSquare(child, ev.fromSq)
    if startDist > B.traversalAssistDistance then
        return false
    end

    setTraversalOwner(child, true)

    if startDist > B.traversalApproachDistance then
        if (B.tick - (ev.lastPathTick or -99999)) >= B.traversalPathRefreshTicks then
            ev.lastPathTick = B.tick
            pathToSquare(child, ev.fromSq, "approach_" .. tostring(ev.kind))
        end
        return true
    end

    if ev.attempted == true then
        -- Wait for the native state/timed action to carry the child across.
        if B.tick - (ev.attemptTick or B.tick) > 150 then
            clearTraversal(child, "native_timeout")
        end
        return true
    end

    if (B.tick - B._lastTraversalAttemptTick) < B.traversalAttemptCooldownTicks then
        return true
    end

    if not beginFenceClimb(child, ev) then
        B._lastTraversalAttemptTick = B.tick
    end
    return true
end

local function tick()
    if B.enabled ~= true then return end
    B.tick = B.tick + 1
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end
    if (B.tick % 3) ~= 0 then return end

    local child, spouse = getActors()
    if not child or not spouse then return end
    if not followEnabled(child) then
        setVehicleOwner(child, false)
        setTraversalOwner(child, false)
        B._traversalEvent = nil
        B._lastSpouseSquare = squareOf(spouse)
        return
    end
    if safetyOrActivityOwns(child) then return end

    if updateVehicle(child, spouse) then
        B._lastSpouseSquare = squareOf(spouse)
        return
    end

    updateTraversal(child, spouse)
end

if Events and Events.OnTick then
    Events.OnTick.Add(tick)
end

print("[TDDUPChildMobility] loaded " .. B.VERSION
    .. " followLease=spouse_perf_style"
    .. " running=true"
    .. " vehiclePassenger=true"
    .. " vehicleTarget=spouse_vehicle"
    .. " fenceTraversal=low+tall_event_driven"
    .. " windows=false"
    .. " javaNumberSafe=true"
    .. " teleport=false"
    .. " localPlayerRegistration=false")
