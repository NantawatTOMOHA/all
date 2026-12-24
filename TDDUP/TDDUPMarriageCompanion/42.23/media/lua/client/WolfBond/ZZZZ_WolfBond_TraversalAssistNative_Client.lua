require "TDDUPTraversalAssistNative_Shared"
pcall(function() require "Vehicles/TimedActions/ISPathFindAction" end)
pcall(function() require "TimedActions/ISClimbOverFence" end)

TDDUPTraversalAssistNative = TDDUPTraversalAssistNative or {}
local TA = TDDUPTraversalAssistNative

TA.state = TA.state or {
    tick = 0,
    lastPlayerSq = nil,
    lastPlayerInside = nil,
    lastPlayerEvent = nil,
    pendingTallFence = nil,
    pendingWindowOpen = nil,
    lastAttemptTick = -9999,
    lastPathRefreshTick = -9999,
    lastRescueTick = -9999,
    stuckSqKey = nil,
    stuckSinceTick = nil,
    lastDoorAttemptKey = nil,
    lastDoorAttemptTick = -9999,
    lastWindowAttemptKey = nil,
    lastWindowAttemptTick = -9999,
    traversalStateSqKey = nil,
    traversalStateSinceTick = nil,
    blockedCombatUntilTick = -9999,
    blockedCombatTargetId = nil,
    visualCrouchSqKey = nil,
    visualCrouchSinceTick = nil,
    threatYieldUntilTick = -9999,
    lastThreatYieldTick = -9999
}

local function cfg(key)
    return TA.Config and TA.Config[key]
end

local function log(line)
    if cfg("debug") == true then
        print((TA.TAG or "[TDDUP NativeTraversal]") .. " " .. tostring(line))
    end
end

local function safe(label, fn)
    local ok, a, b, c = pcall(fn)
    if not ok then
        log(tostring(label) .. " failed: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c
end

local function activePlayer()
    if getSpecificPlayer then
        local p = getSpecificPlayer(0)
        if p then return p end
    end
    if getPlayer then return getPlayer() end
    return nil
end

local function isActiveLocalPlayer(character)
    if not character then return false end
    if getSpecificPlayer then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p and p == character then return true end
        end
    end
    local p = activePlayer()
    return p ~= nil and p == character
end

local function safeNpcTarget(character)
    if not character then return false end
    if cfg("hardPlayerSafetyLock") ~= false and isActiveLocalPlayer(character) then
        return false
    end
    local p = activePlayer()
    if cfg("hardPlayerSafetyLock") ~= false and p and p == character then
        return false
    end
    return true
end

local function isInstance(obj, className)
    if not obj or not instanceof then return false end
    local ok, value = pcall(function() return instanceof(obj, className) end)
    return ok == true and value == true
end

local function isValidCharacter(character)
    if not character then return false end
    if character.isDead then
        local ok, dead = safe("isDead", function() return character:isDead() end)
        if ok and dead == true then return false end
    end
    local okSq, sq = safe("getSquare", function() return character:getSquare() end)
    return okSq == true and sq ~= nil
end

local function modData(character)
    if not character or not character.getModData then return nil end
    local ok, md = safe("getModData", function() return character:getModData() end)
    if ok then return md end
    return nil
end

local function isTDDUPCompanion(character)
    if not character or isActiveLocalPlayer(character) then return false end
    local md = modData(character)
    if not md then return false end
    return md.TDDUP_IsPartnerNPC == true
        or md.TDDUP_CompanionActor == true
        or md.TDDUP_AdoptedExternalSpouse == true
        or md.tddupCompanionMember == true
        or md.wolfCompanionMember == true
        or md.TDDUP_BrainId ~= nil
end

local function getCompanion()
    if TDDUPCompanionCore and TDDUPCompanionCore.state and isValidCharacter(TDDUPCompanionCore.state.npc) and safeNpcTarget(TDDUPCompanionCore.state.npc) then
        return TDDUPCompanionCore.state.npc, TDDUPCompanionCore.state.brain
    end
    if WolfCompanion and WolfCompanion.getInactiveMember then
        local ok, member = safe("WolfCompanion.getInactiveMember", function() return WolfCompanion.getInactiveMember() end)
        if ok and isValidCharacter(member) and safeNpcTarget(member) and isTDDUPCompanion(member) then return member, nil end
    end
    if WolfCompanion and WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if isValidCharacter(member) and safeNpcTarget(member) and isTDDUPCompanion(member) then return member, nil end
        end
    end
    return nil, nil
end

local function currentOrder(npc, brain)
    if brain and brain.order then return tostring(brain.order) end
    local md = modData(npc)
    if not md then return "follow" end
    return tostring(md.TDDUP_Order or md.wolfCompanionFrameworkRequestedOrder or md.wolfCompanionCommand or "follow")
end

-- PERF05: traversal completion + movement ownership contract with CompanionCore Follow.
-- A door event owns movement only while the spouse is crossing that exact edge.
local function setDoorMovementOwner(npc, active, reason)
    local md = modData(npc)
    if not md then return end
    md.TDDUPTraversalDoorOwner = active == true
    md.TDDUPTraversalDoorOwnerReason = active == true and tostring(reason or "door-crossing") or nil
end

local function shouldRunForOrder(npc, brain)
    if cfg("followOnly") ~= true then return true end
    return currentOrder(npc, brain) == "follow"
end

local function inVehicle(character)
    if not character then return false end
    if character.getVehicle then
        local ok, vehicle = safe("getVehicle", function() return character:getVehicle() end)
        if ok and vehicle ~= nil then return true end
    end
    return false
end

local function floorNum(v)
    return math.floor(tonumber(v or 0) or 0)
end

local function squareOf(character)
    if not character or not character.getSquare then return nil end
    local ok, sq = safe("squareOf", function() return character:getSquare() end)
    if ok then return sq end
    return nil
end

local function squareKey(sq)
    if not sq then return nil end
    return tostring(sq:getX()) .. "," .. tostring(sq:getY()) .. "," .. tostring(sq:getZ())
end

local function distanceXY(ax, ay, bx, by)
    local dx = (tonumber(ax) or 0) - (tonumber(bx) or 0)
    local dy = (tonumber(ay) or 0) - (tonumber(by) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function distCharacterToSquare(character, sq)
    if not character or not sq then return 9999 end
    return distanceXY(character:getX(), character:getY(), sq:getX() + 0.5, sq:getY() + 0.5)
end

local function distCharacters(a, b)
    if not a or not b then return 9999 end
    return distanceXY(a:getX(), a:getY(), b:getX(), b:getY())
end

local function squareIsOutside(sq)
    if not sq then return false end
    if sq.isOutside then
        local ok, outside = safe("square:isOutside", function() return sq:isOutside() end)
        if ok then return outside == true end
    end
    if sq.getRoom then
        local ok, room = safe("square:getRoom", function() return sq:getRoom() end)
        if ok then return room == nil end
    end
    if sq.getRoomID then
        local ok, roomId = safe("square:getRoomID", function() return sq:getRoomID() end)
        if ok then return tonumber(roomId or -1) == -1 end
    end
    return false
end

local function adjacentSquare(sq, dir)
    if not sq or not dir then return nil end
    if sq.getAdjacentSquare then
        local ok, adj = safe("getAdjacentSquare", function() return sq:getAdjacentSquare(dir) end)
        if ok then return adj end
    end
    if not getCell then return nil end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    if dir == IsoDirections.N then y = y - 1
    elseif dir == IsoDirections.S then y = y + 1
    elseif dir == IsoDirections.W then x = x - 1
    elseif dir == IsoDirections.E then x = x + 1
    else return nil end
    return getCell():getGridSquare(x, y, z)
end

local function dirFromDelta(dx, dy)
    dx = floorNum(dx)
    dy = floorNum(dy)
    if dx == 0 and dy == -1 then return IsoDirections.N end
    if dx == 0 and dy == 1 then return IsoDirections.S end
    if dx == -1 and dy == 0 then return IsoDirections.W end
    if dx == 1 and dy == 0 then return IsoDirections.E end
    return nil
end

local function dirToward(fromSq, toSq)
    if not fromSq or not toSq then return nil end
    local dx = toSq:getX() - fromSq:getX()
    local dy = toSq:getY() - fromSq:getY()
    if math.abs(dx) > math.abs(dy) then
        return dx > 0 and IsoDirections.E or IsoDirections.W
    elseif math.abs(dy) > 0 then
        return dy > 0 and IsoDirections.S or IsoDirections.N
    end
    return nil
end

local function squareLooksUsable(sq, allowSolidTrans)
    if not sq then return false end
    local okFloor, floor = safe("TreatAsSolidFloor", function() return sq:TreatAsSolidFloor() end)
    if okFloor and floor ~= true then return false end
    if sq.has and IsoFlagType then
        local okWater, water = safe("hasWater", function() return sq:has(IsoFlagType.water) end)
        if okWater and water == true then return false end
    end
    if sq.isSolid then
        local okSolid, solid = safe("isSolid", function() return sq:isSolid() end)
        if okSolid and solid == true then return false end
    end
    if allowSolidTrans ~= true and sq.isSolidTrans then
        local okSolidTrans, solidTrans = safe("isSolidTrans", function() return sq:isSolidTrans() end)
        if okSolidTrans and solidTrans == true then return false end
    end
    return true
end

local function objectsOnSquare(sq)
    if not sq or not sq.getObjects then return {} end
    local ok, objects = safe("getObjects", function() return sq:getObjects() end)
    if not ok or not objects then return {} end
    local result = {}
    local count = 0
    safe("objects:size", function() count = objects:size() end)
    for i = 0, count - 1 do
        local got, obj = safe("objects:get", function() return objects:get(i) end)
        if got and obj then table.insert(result, obj) end
    end
    return result
end

local function objectIsDoorLike(obj)
    if not obj then return false end
    if isInstance(obj, "IsoDoor") then return true end
    if isInstance(obj, "IsoThumpable") then
        local ok, value = safe("isDoor", function() return obj:isDoor() end)
        return ok and value == true
    end
    return false
end

local function objectIsWindowLike(obj)
    if not obj then return false end
    if isInstance(obj, "IsoWindow") or isInstance(obj, "IsoWindowFrame") then return true end
    if isInstance(obj, "IsoThumpable") then
        local ok, value = safe("isWindow", function() return obj:isWindow() end)
        if ok and value == true then return true end
    end
    return false
end

local function objectIsTallHoppable(obj)
    if not obj then return false end
    local ok, value = safe("isTallHoppable", function() return obj:isTallHoppable() end)
    return ok == true and value == true
end

local function objectIsHoppable(obj)
    if not obj then return false end
    local ok, value = safe("isHoppable", function() return obj:isHoppable() end)
    return ok == true and value == true
end

local function squareHasIsoFlag(sq, flag)
    if not sq or not flag then return false end

    -- ProjectRemnants/NavGrid checks the square's PropertyContainer, not
    -- IsoGridSquare:has(...).  Some B42 Lua proxies do not expose Java methods
    -- as fields, so call both paths directly inside pcall instead of testing
    -- sq.has/props.has first.
    local okProps, props = safe("square:getProperties", function() return sq:getProperties() end)
    if okProps and props then
        local okHas, value = safe("square:getProperties():has", function() return props:has(flag) end)
        if okHas and value == true then return true end
    end

    local ok, value = safe("square:has", function() return sq:has(flag) end)
    if ok and value == true then return true end

    return false
end


local function getDoorBetween(aSq, bSq)
    if not aSq or not bSq then return nil end

    local ok, door = safe("getDoorTo:a", function() return aSq:getDoorTo(bSq) end)
    if ok and door then return door end

    local okBack, doorBack = safe("getDoorTo:b", function() return bSq:getDoorTo(aSq) end)
    if okBack and doorBack then return doorBack end

    -- Broad object scans are dangerous around interiors because a door/window
    -- object merely sharing one of the squares can be mistaken for the crossed edge.
    -- Keep the escape hatch for custom maps, but default it off.
    if cfg("allowBroadDoorObjectScan") == true then
        for _, sq in ipairs({ aSq, bSq }) do
            for _, obj in ipairs(objectsOnSquare(sq)) do
                if objectIsDoorLike(obj) then return obj end
            end
        end
    end

    return nil
end

local function getWindowBetween(aSq, bSq, allowClosed)
    if not aSq or not bSq then return nil end

    local ok, window = safe("getWindowTo:a", function() return aSq:getWindowTo(bSq) end)
    if ok and window then return window end
    local okBack, windowBack = safe("getWindowTo:b", function() return bSq:getWindowTo(aSq) end)
    if okBack and windowBack then return windowBack end

    local okT, thumpable = safe("getWindowThumpableTo:a", function() return aSq:getWindowThumpableTo(bSq) end)
    if okT and thumpable then return thumpable end
    local okTB, thumpableBack = safe("getWindowThumpableTo:b", function() return bSq:getWindowThumpableTo(aSq) end)
    if okTB and thumpableBack then return thumpableBack end

    if cfg("nativeWindowFrameClimbEnabled") == true then
        local okF, frame = safe("getWindowFrameTo:a", function() return aSq:getWindowFrameTo(bSq) end)
        if okF and frame then return frame end
        local okFB, frameBack = safe("getWindowFrameTo:b", function() return bSq:getWindowFrameTo(aSq) end)
        if okFB and frameBack then return frameBack end
    end

    -- Do not default to scanning every object on both squares. That caused a
    -- nearby door action to be misclassified as a window and made spouse open or
    -- climb the wrong window.
    if cfg("allowBroadWindowObjectScan") == true then
        for _, sq in ipairs({ aSq, bSq }) do
            for _, obj in ipairs(objectsOnSquare(sq)) do
                if objectIsWindowLike(obj) then
                    if allowClosed == true then return obj end
                    local okCan, can = safe("window:canClimbThrough", function() return obj:canClimbThrough(activePlayer()) end)
                    if okCan and can == true then return obj end
                end
            end
        end
    end

    return nil
end

local function getRealWindowBetween(aSq, bSq)
    if not aSq or not bSq then return nil end

    local ok, window = safe("getRealWindowTo:a", function() return aSq:getWindowTo(bSq) end)
    if ok and window then return window end
    local okBack, windowBack = safe("getRealWindowTo:b", function() return bSq:getWindowTo(aSq) end)
    if okBack and windowBack then return windowBack end

    local okT, thumpable = safe("getRealWindowThumpableTo:a", function() return aSq:getWindowThumpableTo(bSq) end)
    if okT and thumpable then return thumpable end
    local okTB, thumpableBack = safe("getRealWindowThumpableTo:b", function() return bSq:getWindowThumpableTo(aSq) end)
    if okTB and thumpableBack then return thumpableBack end

    if cfg("allowBroadWindowObjectScan") == true then
        for _, sq in ipairs({ aSq, bSq }) do
            for _, obj in ipairs(objectsOnSquare(sq)) do
                if isInstance(obj, "IsoWindow") then return obj end
                if isInstance(obj, "IsoThumpable") then
                    local okWin, value = safe("thumpable:isWindow", function() return obj:isWindow() end)
                    if okWin and value == true then return obj end
                end
            end
        end
    end

    return nil
end
local function getHoppableBetween(aSq, bSq)
    if not aSq or not bSq then return nil end
    local ok, obj = safe("getHoppableTo", function() return aSq:getHoppableTo(bSq) end)
    if ok and obj then return obj end
    local ok2, value = safe("isHoppableTo", function() return aSq:isHoppableTo(bSq) end)
    if ok2 and value == true then return true end
    return nil
end

local function findHoppableObjectNear(edgeSq, aSq, bSq, wantTall)
    for _, sq in ipairs({ edgeSq, aSq, bSq }) do
        if sq then
            for _, obj in ipairs(objectsOnSquare(sq)) do
                if wantTall == true then
                    if objectIsTallHoppable(obj) then return obj end
                else
                    if objectIsHoppable(obj) and not objectIsTallHoppable(obj) then return obj end
                end
            end
        end
    end
    local hop = getHoppableBetween(aSq, bSq)
    if hop and hop ~= true then
        if wantTall == true and objectIsTallHoppable(hop) then return hop end
        if wantTall ~= true and objectIsHoppable(hop) and not objectIsTallHoppable(hop) then return hop end
    end
    return nil
end

local function fenceEdgeData(aSq, bSq)
    if not aSq or not bSq then return nil end
    if aSq:getZ() ~= bSq:getZ() then return nil end
    local dx = bSq:getX() - aSq:getX()
    local dy = bSq:getY() - aSq:getY()
    if math.abs(dx) + math.abs(dy) ~= 1 then return nil end
    if not IsoFlagType then return nil end

    -- Same edge-square choice as ProjectRemnants/NavGrid:
    -- moving south/east checks the destination square; north/west checks origin.
    local edgeSq, lowFlag, tallFlag = nil, nil, nil
    if dy ~= 0 then
        edgeSq = dy > 0 and bSq or aSq
        lowFlag = IsoFlagType.HoppableN
        tallFlag = IsoFlagType.TallHoppableN
    else
        edgeSq = dx > 0 and bSq or aSq
        lowFlag = IsoFlagType.HoppableW
        tallFlag = IsoFlagType.TallHoppableW
    end

    local low = squareHasIsoFlag(edgeSq, lowFlag)
    local tall = squareHasIsoFlag(edgeSq, tallFlag)

    -- Prefer the tall flag when both are present.  The vanilla timed action uses
    -- item:isTallHoppable(), and the direct native call must be climbOverWall().
    if tall == true then
        return {
            kind = "tall",
            edgeSq = edgeSq,
            object = findHoppableObjectNear(edgeSq, aSq, bSq, true) or findHoppableObjectNear(edgeSq, aSq, bSq, false),
            dx = dx,
            dy = dy
        }
    end
    if low == true then
        return {
            kind = "low",
            edgeSq = edgeSq,
            object = findHoppableObjectNear(edgeSq, aSq, bSq, false),
            dx = dx,
            dy = dy
        }
    end

    -- Last resort: object inspection.  This is weaker than the property flags but
    -- keeps compatibility with custom tiles that expose object methods.
    local hop = getHoppableBetween(aSq, bSq)
    if hop and hop ~= true then
        if objectIsTallHoppable(hop) then
            return { kind = "tall", edgeSq = edgeSq, object = hop, dx = dx, dy = dy }
        elseif objectIsHoppable(hop) then
            return { kind = "low", edgeSq = edgeSq, object = hop, dx = dx, dy = dy }
        end
    end

    return nil
end

local function hasTallFenceBetween(aSq, bSq)
    local edge = fenceEdgeData(aSq, bSq)
    if edge and edge.kind == "tall" then return true, edge.object, edge end
    return false, nil, nil
end

local function hasLowFenceBetween(aSq, bSq)
    local edge = fenceEdgeData(aSq, bSq)
    if edge and edge.kind == "low" then return true, edge.object, edge end
    return false, nil, nil
end

local function isDoorOpen(door)
    if not door then return false end
    if door.IsOpen then
        local ok, open = safe("door:IsOpen", function() return door:IsOpen() end)
        if ok then return open == true end
    end
    if door.isOpen then
        local ok, open = safe("door:isOpen", function() return door:isOpen() end)
        if ok then return open == true end
    end
    return false
end

local function isDoorLocked(door)
    if not door then return false end
    local names = { "isLocked", "IsLocked", "isLockedByKey", "isBarricaded" }
    for _, name in ipairs(names) do
        if door[name] then
            local ok, value = safe("door:" .. name, function() return door[name](door) end)
            if ok and value == true then return true end
        end
    end
    return false
end

local function isWindowOpenOrDestroyed(obj)
    if not obj then return false end
    if isInstance(obj, "IsoWindowFrame") then return true end
    if obj.isDestroyed then
        local ok, destroyed = safe("window:isDestroyed", function() return obj:isDestroyed() end)
        if ok and destroyed == true then return true end
    end
    if obj.isSmashed then
        local ok, smashed = safe("window:isSmashed", function() return obj:isSmashed() end)
        if ok and smashed == true then return true end
    end
    if obj.IsOpen then
        local ok, open = safe("window:IsOpen", function() return obj:IsOpen() end)
        if ok and open == true then return true end
    end
    if obj.isOpen then
        local ok, open = safe("window:isOpen", function() return obj:isOpen() end)
        if ok and open == true then return true end
    end
    return false
end

local function isWindowDestroyedOrSmashed(obj)
    if not obj then return false end
    if obj.isDestroyed then
        local ok, destroyed = safe("window:isDestroyed", function() return obj:isDestroyed() end)
        if ok and destroyed == true then return true end
    end
    if obj.isSmashed then
        local ok, smashed = safe("window:isSmashed", function() return obj:isSmashed() end)
        if ok and smashed == true then return true end
    end
    return false
end

local function isWindowOpenOnly(obj)
    if not obj then return false end
    if obj.IsOpen then
        local ok, open = safe("window:IsOpen", function() return obj:IsOpen() end)
        if ok and open == true then return true end
    end
    if obj.isOpen then
        local ok, open = safe("window:isOpen", function() return obj:isOpen() end)
        if ok and open == true then return true end
    end
    return false
end

local function windowNeedsOpenBeforeClimb(obj)
    if cfg("windowStrictOpenBeforeClimb") ~= true then return false end
    if not obj or isInstance(obj, "IsoWindowFrame") then return false end
    if isWindowDestroyedOrSmashed(obj) then return false end
    if isInstance(obj, "IsoWindow") then return not isWindowOpenOnly(obj) end
    if isInstance(obj, "IsoThumpable") then
        local ok, value = safe("thumpable:isWindow", function() return obj:isWindow() end)
        if ok and value == true then return not isWindowOpenOnly(obj) end
    end
    return false
end

local function windowHasUnsafeBrokenGlass(obj)
    if not obj or not isInstance(obj, "IsoWindow") then return false end
    local smashed = false
    if obj.isSmashed then
        local ok, value = safe("window:isSmashed", function() return obj:isSmashed() end)
        smashed = ok == true and value == true
    elseif obj.isDestroyed then
        local ok, value = safe("window:isDestroyed", function() return obj:isDestroyed() end)
        smashed = ok == true and value == true
    end
    if smashed ~= true then return false end

    if obj.isGlassRemoved then
        local ok, removed = safe("window:isGlassRemoved", function() return obj:isGlassRemoved() end)
        if ok == true and removed == true then return false end
    end
    return true
end

local function makeWindowSafeForNpc(npc, obj, reason)
    if cfg("windowGlassSafetyEnabled") ~= true then return true end
    if not windowHasUnsafeBrokenGlass(obj) then return true end

    if cfg("windowAutoRemoveBrokenGlass") == true and obj.removeBrokenGlass then
        safe("faceBrokenWindow", function() if npc and npc.faceThisObject then npc:faceThisObject(obj) end end)
        local ok = safe("window:removeBrokenGlass", function() obj:removeBrokenGlass() end)
        if ok == true then
            safe("window:setGlassRemoved", function() if obj.setGlassRemoved then obj:setGlassRemoved(true) end end)
            safe("window:sync", function() if isServer and isServer() and obj.sync then obj:sync() end end)
            if not windowHasUnsafeBrokenGlass(obj) then
                log("removed broken window glass before spouse traversal reason=" .. tostring(reason))
                return true
            end
        end
    end

    if cfg("windowBlockUnsafeBrokenGlass") ~= false then
        log("blocked unsafe broken-window traversal reason=" .. tostring(reason))
        return false
    end
    return true
end

local function objectCanClimbThrough(obj, character)
    if not obj then return false end
    if windowNeedsOpenBeforeClimb(obj) then return false end
    if isInstance(obj, "IsoWindow") and not isWindowOpenOrDestroyed(obj) then return false end
    if isInstance(obj, "IsoThumpable") then
        local okWin, isWin = safe("thumpable:isWindow", function() return obj:isWindow() end)
        if okWin and isWin == true and not isWindowOpenOrDestroyed(obj) then return false end
    end
    if obj.canClimbThrough then
        local ok, can = safe("canClimbThrough", function() return obj:canClimbThrough(character) end)
        return ok == true and can == true
    end
    return isInstance(obj, "IsoWindowFrame")
end

local function canClimbWall(character, dir)
    if not character or not dir or not character.canClimbOverWall then return false end
    local ok, value = safe("canClimbOverWall", function() return character:canClimbOverWall(dir) end)
    return ok == true and value == true
end

local function reportEvent(character, eventName)
    if not character or not eventName or not character.reportEvent then return false end
    return safe("character:reportEvent:" .. tostring(eventName), function() character:reportEvent(eventName) end)
end

local clearManualMovement -- forward; must be declared before assignment so onTick sees the function.

local function isTraversalState(character)
    if not character or not character.isCurrentState then return false end
    if ClimbThroughWindowState then
        local ok, value = safe("isCurrentWindowState", function() return character:isCurrentState(ClimbThroughWindowState.instance()) end)
        if ok and value == true then return true end
    end
    if ClimbOverFenceState then
        local ok, value = safe("isCurrentFenceState", function() return character:isCurrentState(ClimbOverFenceState.instance()) end)
        if ok and value == true then return true end
    end
    if ClimbOverWallState then
        local ok, value = safe("isCurrentWallState", function() return character:isCurrentState(ClimbOverWallState.instance()) end)
        if ok and value == true then return true end
    end
    if OpenWindowState then
        local ok, value = safe("isCurrentOpenWindowState", function() return character:isCurrentState(OpenWindowState.instance()) end)
        if ok and value == true then return true end
    end
    if CloseWindowState then
        local ok, value = safe("isCurrentCloseWindowState", function() return character:isCurrentState(CloseWindowState.instance()) end)
        if ok and value == true then return true end
    end
    return false
end

clearManualMovement = function(npc)
    if not npc then return end
    if not safeNpcTarget(npc) then return false end
    -- Do not clear timed actions here. Native traversal owns its own action/state.
    safe("setRunningFalse", function() if npc.setRunning then npc:setRunning(false) end end)
    safe("setSprintingFalse", function() if npc.setSprinting then npc:setSprinting(false) end end)
    safe("setJustMovedFalse", function() if npc.setJustMoved then npc:setJustMoved(false) end end)
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.clearAIControls then
        safe("TDDUP clearAIControls", function() TDDUPCompanionCore.Private.clearAIControls(npc) end)
    end
end

local function hardStopForTraversal(npc, cancelPath)
    if not npc or not safeNpcTarget(npc) then return false end
    clearManualMovement(npc)

    -- ProjectRemnants' NPCMovementUtil.stopMovement cancels pathfinding and clears
    -- playerMoveDir before calling native traversal.  Without this, the follow
    -- controller can keep pushing into the fence and prevent the climb state from
    -- taking ownership.
    if cancelPath ~= false then
        safe("pathfind:cancel", function()
            if npc.getPathFindBehavior2 then
                local behavior = npc:getPathFindBehavior2()
                if behavior and behavior.cancel then behavior:cancel() end
            end
        end)
        safe("setPath2 nil", function() if npc.setPath2 then npc:setPath2(nil) end end)
        safe("clearTimedActionQueue-preTraversal", function() if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end end)
        safe("StopAllActionQueue-preTraversal", function() if npc.StopAllActionQueue then npc:StopAllActionQueue() end end)
    end

    safe("clear playerMoveDir", function()
        local v = npc.playerMoveDir
        if v then
            v.x = 0.0
            v.y = 0.0
        end
    end)
    safe("setIgnoreMovement false", function() if npc.setIgnoreMovement then npc:setIgnoreMovement(false) end end)
    safe("setBlockMovement false", function() if npc.setBlockMovement then npc:setBlockMovement(false) end end)
    safe("setNoClip false", function() if npc.setNoClip then npc:setNoClip(false) end end)
    safe("setCollidable true", function() if npc.setCollidable then npc:setCollidable(true) end end)
    return true
end


local function cancelPathOnly(npc)
    if not npc or not safeNpcTarget(npc) then return false end
    safe("threatYield:pathfindCancel", function()
        if npc.getPathFindBehavior2 then
            local behavior = npc:getPathFindBehavior2()
            if behavior and behavior.cancel then behavior:cancel() end
        end
    end)
    safe("threatYield:setPath2Nil", function() if npc.setPath2 then npc:setPath2(nil) end end)
    return true
end

local function markCoreTraversal(npc, kind, targetSq)
    local md = modData(npc)
    if not safeNpcTarget(npc) then return false end
    if md then
        md.TDDUPTraversalAssistNativeBusy = true
        md.TDDUPTraversalAssistNativeKind = tostring(kind or "unknown")
        md.TDDUPTraversalAssistNativeTarget = squareKey(targetSq)
        md.TDDUPTraversalAssistNativeTick = TA.state.tick
    end
end


local function clearCoreTraversal(npc)
    local md = modData(npc)
    if not safeNpcTarget(npc) then return false end
    if md then
        md.TDDUPTraversalAssistNativeBusy = false
        md.TDDUPTraversalAssistNativeKind = nil
        md.TDDUPTraversalAssistNativeTarget = nil
    end
end

-- PERF05: traversal completion is a neutral handoff, not an immediate Follow
-- reacquire.  An IsoPlayer shell can retain the completed path's running state for
-- a few frames after a door/fence/window state ends.  Starting a fresh path on that
-- same frame is what produces the visible "running on one tile" loop.
local function beginPostTraversalHandoff(npc, kind, reason)
    if not npc or not safeNpcTarget(npc) then return false end

    setDoorMovementOwner(npc, false, tostring(reason or "post-traversal"))
    cancelPathOnly(npc)

    -- We only call this after isTraversalState(npc) is false.  Clearing the Follow
    -- path/timed action here is therefore safe and does not cancel the native climb.
    safe("postTraversal:clearTimedPath", function()
        if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end
    end)
    clearManualMovement(npc)
    clearCoreTraversal(npc)

    local md = modData(npc)
    if md then
        local coreTick = TA.state.tick
        safe("postTraversal:coreTick", function()
            if TDDUPCompanionCore and TDDUPCompanionCore.state then
                coreTick = tonumber(TDDUPCompanionCore.state.tick or coreTick) or coreTick
            end
        end)
        local hold = tonumber(cfg("postTraversalFollowHoldTicks") or 12) or 12
        md.TDDUPTraversalPostFollowHoldUntilCoreTick = coreTick + math.max(3, hold)
        md.TDDUPTraversalPostHandoffKind = tostring(kind or "traversal")
    end

    if TDDUPCompanionCore and TDDUPCompanionCore.Private
            and TDDUPCompanionCore.Private.resetFollowPathLease then
        safe("postTraversal:resetFollowPathLease", function()
            TDDUPCompanionCore.Private.resetFollowPathLease(npc, tostring(reason or kind or "traversal"), false)
        end)
    end

    TA.state.lastPathRefreshTick = -9999
    TA.state.lastAttemptTick = TA.state.tick
    log("post-traversal neutral handoff kind=" .. tostring(kind) .. " reason=" .. tostring(reason))
    return true
end

local function clearVisualTraversalFlags(npc)
    if not npc or not safeNpcTarget(npc) then return false end
    local vars = {
        "Vaulting", "VaultOver", "VaultOverRun", "ClimbFence", "ClimbWindow",
        "ClimbOverFence", "ClimbOverWall", "ClimbThroughWindow", "Climbing",
        "bClimbing", "WalkOnTop", "Crawling", "CrawlUnder", "FenceLunge"
    }
    for _, key in ipairs(vars) do
        safe("clearVar:" .. tostring(key), function()
            if npc.setVariable then npc:setVariable(key, false) end
        end)
    end
    safe("setIgnoreMovement false recovery", function() if npc.setIgnoreMovement then npc:setIgnoreMovement(false) end end)
    safe("setBlockMovement false recovery", function() if npc.setBlockMovement then npc:setBlockMovement(false) end end)
    safe("setCollidable true recovery", function() if npc.setCollidable then npc:setCollidable(true) end end)
    safe("exitCombatStance recovery", function() if npc.exitCombatStance then npc:exitCombatStance() end end)
    return true
end

local function recoverStaleTraversalState(npc)
    if cfg("crouchStuckRecoveryEnabled") ~= true then return false end
    if not npc or not safeNpcTarget(npc) then return false end
    local sq = squareOf(npc)
    if not sq then return false end
    local key = squareKey(sq)
    if TA.state.traversalStateSqKey ~= key then
        TA.state.traversalStateSqKey = key
        TA.state.traversalStateSinceTick = TA.state.tick
        return false
    end
    local since = tonumber(TA.state.traversalStateSinceTick or TA.state.tick) or TA.state.tick
    if (TA.state.tick - since) < (tonumber(cfg("crouchStuckTicks") or 90) or 90) then
        return false
    end

    clearManualMovement(npc)
    clearCoreTraversal(npc)
    clearVisualTraversalFlags(npc)
    TA.state.pendingTallFence = nil
    TA.state.pendingWindowOpen = nil
    TA.state.traversalStateSqKey = nil
    TA.state.traversalStateSinceTick = nil
    safe("DefaultPlayerState recovery", function()
        if DefaultPlayerState and npc.getStateMachine then
            local sm = npc:getStateMachine()
            if sm and sm.changeState then sm:changeState(DefaultPlayerState.instance()) end
        end
    end)
    log("recovered stale native traversal/crouch state")
    return true
end


local function characterVariableTruthy(character, key)
    if not character or not key then return false end

    local okBool, valueBool = safe("getVariableBoolean:" .. tostring(key), function()
        if character.getVariableBoolean then return character:getVariableBoolean(key) end
        return nil
    end)
    if okBool and valueBool == true then return true end

    local okStr, valueStr = safe("getVariableString:" .. tostring(key), function()
        if character.getVariableString then return character:getVariableString(key) end
        return nil
    end)
    if okStr and valueStr ~= nil then
        local s = tostring(valueStr):lower()
        if s == "true" or s == "1" or s == "yes" then return true end
    end

    return false
end

local function hasLingeringCrouchLikeTraversalVar(npc)
    if not npc then return false end
    local vars = {
        "WalkOnTop", "Crawling", "CrawlUnder", "Vaulting", "VaultOver",
        "VaultOverRun", "ClimbFence", "ClimbWindow", "ClimbOverFence",
        "ClimbOverWall", "ClimbThroughWindow", "Climbing", "bClimbing"
    }
    for _, key in ipairs(vars) do
        if characterVariableTruthy(npc, key) then return true end
    end
    return false
end

local function recoverLingeringVisualCrouchIfStale(npc)
    if cfg("visualCrouchStuckRecoveryEnabled") ~= true then return false end
    if not npc or not safeNpcTarget(npc) then return false end
    if isTraversalState(npc) then return false end

    local sq = squareOf(npc)
    if not sq then return false end
    if not hasLingeringCrouchLikeTraversalVar(npc) then
        TA.state.visualCrouchSqKey = nil
        TA.state.visualCrouchSinceTick = nil
        return false
    end

    local key = squareKey(sq)
    if TA.state.visualCrouchSqKey ~= key then
        TA.state.visualCrouchSqKey = key
        TA.state.visualCrouchSinceTick = TA.state.tick
        return false
    end

    local since = tonumber(TA.state.visualCrouchSinceTick or TA.state.tick) or TA.state.tick
    if (TA.state.tick - since) < (tonumber(cfg("visualCrouchStuckTicks") or 75) or 75) then
        return false
    end

    clearManualMovement(npc)
    clearCoreTraversal(npc)
    clearVisualTraversalFlags(npc)
    TA.state.pendingTallFence = nil
    TA.state.pendingWindowOpen = nil
    TA.state.visualCrouchSqKey = nil
    TA.state.visualCrouchSinceTick = nil
    safe("DefaultPlayerState visual-crouch recovery", function()
        if DefaultPlayerState and npc.getStateMachine then
            local sm = npc:getStateMachine()
            if sm and sm.changeState then sm:changeState(DefaultPlayerState.instance()) end
        end
    end)
    log("recovered lingering visual crouch/vault state")
    return true
end


local function nearestZombieDistanceToSquare(sq)
    if not sq or not getCell then return 9999 end
    local perf = rawget(_G, "WolfBondPerf")
    local perfStarted = perf and perf.Begin and perf.Begin("scan.zombie.traversalLanding") or nil
    local list = nil
    safe("getZombieList", function() list = getCell():getZombieList() end)
    if not list then
        if perf and perf.Finish then perf.Finish("scan.zombie.traversalLanding", perfStarted) end
        return 9999
    end
    local size = 0
    safe("zombieList:size", function() size = list:size() end)
    if perf and perf.Units then perf.Units("scan.zombie.traversalLanding", size) end
    local best = 9999
    for i = 0, size - 1 do
        local zombie = nil
        local ok = safe("zombieList:get", function() zombie = list:get(i) end)
        if ok and zombie and zombie.getSquare and not (TDDUPCompat and TDDUPCompat.NPCProtection and TDDUPCompat.NPCProtection.isStayWithMe and TDDUPCompat.NPCProtection.isStayWithMe(zombie)) then
            local alive = true
            safe("zombie:isDead", function() if zombie:isDead() then alive = false end end)
            if alive then
                local d = distCharacterToSquare(zombie, sq)
                if d < best then best = d end
            end
        end
    end
    if perf and perf.Finish then perf.Finish("scan.zombie.traversalLanding", perfStarted) end
    return best
end

local function squareDangerBlocked(sq, radius)
    if cfg("blockTraversalNearZombies") ~= true then return false end
    return nearestZombieDistanceToSquare(sq) <= (tonumber(radius or cfg("dangerZombieBlockRadius") or 2.75) or 2.75)
end

local function safeLandingSquare(sq, zombieRadius)
    if not sq then return false end
    if not squareLooksUsable(sq, false) then return false end
    if squareDangerBlocked(sq, zombieRadius) then return false end
    return true
end

local function tryPathTo(npc, sq, reason, force)
    if not npc or not sq then return false end
    if not safeNpcTarget(npc) then return false end
    if force ~= true and TA.state.tick - (TA.state.lastPathRefreshTick or -9999) < (tonumber(cfg("pathRefreshCooldownTicks") or 24) or 24) then
        return false
    end
    TA.state.lastPathRefreshTick = TA.state.tick
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("path.traversal.requests", 1) end
    local x, y, z = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()
    local ok = false
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.tryPathToLocation then
        local called, value = safe("core:tryPathToLocation", function()
            return TDDUPCompanionCore.Private.tryPathToLocation(npc, x, y, z, true, false)
        end)
        ok = called == true and value ~= false
    end
    if ok ~= true and npc.pathToLocationF then
        local called = safe("npc:pathToLocationF", function() npc:pathToLocationF(x, y, z) end)
        ok = called == true
    end
    if ok then log("path refresh reason=" .. tostring(reason) .. " target=" .. tostring(squareKey(sq))) end
    return ok == true
end


local function attemptDoorOpen(npc, door, reason)
    if cfg("nativeDoorOpenEnabled") ~= true then return false end
    if not npc or not door then return false end
    if not safeNpcTarget(npc) then return false end
    if isDoorOpen(door) then return false end
    if isDoorLocked(door) then return false end
    local ns = squareOf(npc)
    local okNear, near = pcall(function() return door:isAdjacentToSquare(ns) end)
    if okNear and near ~= true then return false end

    local key = tostring(squareKey(squareOf(npc))) .. "|" .. tostring(door)
    local cd = tonumber(cfg("doorAttemptCooldownTicks") or 150) or 150
    if TA.state.lastDoorAttemptKey == key and (TA.state.tick - (TA.state.lastDoorAttemptTick or -9999)) < cd then
        return false
    end
    TA.state.lastDoorAttemptKey = key
    TA.state.lastDoorAttemptTick = TA.state.tick

    -- v0.2.7: do not cancel spouse pathing for doors.  Repeated hard stops at
    -- interior doors caused run-in-place loops.  Just face/toggle once, then let
    -- the normal follow controller resume.
    if npc.faceThisObject then safe("faceDoor", function() npc:faceThisObject(door) end) end

    local ok = false
    if door.ToggleDoor then
        ok = safe("door:ToggleDoor", function() door:ToggleDoor(npc) end)
    end
    if not ok and npc.triggerContextualAction then
        ok = safe("npc:triggerContextualAction ToggleDoor", function() npc:triggerContextualAction("ToggleDoor", door) end)
    end
    if ok then
        TA.state.lastAttemptTick = TA.state.tick
        log("door open requested once reason=" .. tostring(reason))
        return true
    end
    return false
end

local function attemptWindowOpenOrClimb(npc, window, targetSq, reason)
    if cfg("nativeWindowEnabled") ~= true then return false end
    if not tostring(reason or ""):find("recent-player-window",1,true) then return false end
    local ns=squareOf(npc)
    if not ns or not targetSq or ns:getZ()~=targetSq:getZ() or math.abs(ns:getX()-targetSq:getX())+math.abs(ns:getY()-targetSq:getY())~=1 then return false end
    if not npc or not window or not targetSq then return false end
    if not safeNpcTarget(npc) then return false end
    if squareDangerBlocked(targetSq, cfg("dangerZombieBlockRadius")) then return false end

    local npcSq = squareOf(npc)
    local realWindow = getRealWindowBetween(npcSq, targetSq)
    if realWindow then window = realWindow end

    -- v0.2.7: do not climb ambiguous frames.  In B42 a frame result can be
    -- returned near a still-closed window; that was the source of spouse visually
    -- jumping through closed glass.
    if isInstance(window, "IsoWindowFrame") and cfg("nativeWindowFrameClimbEnabled") ~= true then
        log("blocked ambiguous window-frame climb reason=" .. tostring(reason))
        return false
    end

    local key = tostring(squareKey(npcSq)) .. "|" .. tostring(squareKey(targetSq)) .. "|" .. tostring(window)
    local cd = tonumber(cfg("windowAttemptCooldownTicks") or 90) or 90
    if TA.state.lastWindowAttemptKey == key and (TA.state.tick - (TA.state.lastWindowAttemptTick or -9999)) < cd then
        return false
    end

    if npc.faceThisObject then safe("faceWindow", function() npc:faceThisObject(window) end) end

    if windowNeedsOpenBeforeClimb(window) or not isWindowOpenOrDestroyed(window) then
        if cfg("nativeWindowOpenEnabled") == true then
            TA.state.lastWindowAttemptKey = key
            TA.state.lastWindowAttemptTick = TA.state.tick
            local okOpen = false
            if npc.openWindow then
                okOpen = safe("npc:openWindow", function() npc:openWindow(window) end)
            end
            if not okOpen and window.ToggleWindow then
                okOpen = safe("window:ToggleWindow", function() window:ToggleWindow(npc) end)
            end
            if not okOpen and npc.triggerContextualAction then
                okOpen = safe("npc:triggerContextualAction ToggleWindow", function() npc:triggerContextualAction("ToggleWindow", window) end)
            end
            if not okOpen and npc.triggerContextualAction then
                okOpen = safe("npc:triggerContextualAction OpenWindow", function() npc:triggerContextualAction("OpenWindow", window) end)
            end
            if okOpen then
                TA.state.pendingWindowOpen = {
                    npc = npc,
                    window = window,
                    targetSq = targetSq,
                    startedTick = TA.state.tick,
                    deadline = TA.state.tick + 120,
                    reason = tostring(reason or "window-open")
                }
                TA.state.lastAttemptTick = TA.state.tick
                markCoreTraversal(npc, "open-window", targetSq)
                log("window open requested reason=" .. tostring(reason))
                return true
            end
        end
        log("blocked closed-window climb because open attempt was unavailable reason=" .. tostring(reason))
        return false
    end

    if not makeWindowSafeForNpc(npc, window, reason) then return false end
    if not objectCanClimbThrough(window, npc) then return false end

    TA.state.lastWindowAttemptKey = key
    TA.state.lastWindowAttemptTick = TA.state.tick
    hardStopForTraversal(npc, true)

    local ok = false
    if isInstance(window, "IsoWindowFrame") and npc.climbThroughWindowFrame and cfg("nativeWindowFrameClimbEnabled") == true then
        ok = safe("npc:climbThroughWindowFrame", function() npc:climbThroughWindowFrame(window) end)
    elseif npc.climbThroughWindow then
        ok = safe("npc:climbThroughWindow", function() npc:climbThroughWindow(window) end)
    end
    if ok then
        TA.state.lastAttemptTick = TA.state.tick
        markCoreTraversal(npc, "window", targetSq)
        log("window climb started reason=" .. tostring(reason))
        return true
    end
    return false
end

local function attemptLowFence(npc, dir, targetSq, reason)
    if cfg("nativeLowFenceEnabled") ~= true then return false end
    if not npc or not dir or not targetSq then return false end
    if not safeNpcTarget(npc) then return false end
    if squareDangerBlocked(targetSq, cfg("dangerZombieBlockRadius")) then return false end
    hardStopForTraversal(npc, true)
    if npc.setDir then safe("npc:setDir", function() npc:setDir(dir) end) end

    local ok = false
    if npc.climbOverFence then
        ok = safe("npc:climbOverFence", function() npc:climbOverFence(dir) end)
    end
    -- v0.2.4: no raw ClimbOverFenceState singleton fallback.
    -- Use native npc:climbOverFence(...) only.
    if ok then
        TA.state.lastAttemptTick = TA.state.tick
        markCoreTraversal(npc, "low-fence", targetSq)
        log("low-fence native climb started reason=" .. tostring(reason))
        return true
    end
    return false
end

local function scheduleTallFenceFinish(npc, dir, targetSq, reason)
    if cfg("tallFenceFinishAssistEnabled") ~= true then return false end
    if not safeNpcTarget(npc) then return false end
    if not safeLandingSquare(targetSq, cfg("dangerZombieBlockRadius")) then return false end
    TA.state.pendingTallFence = {
        npc = npc,
        dir = dir,
        targetSq = targetSq,
        startSqKey = squareKey(squareOf(npc)),
        stillSqKey = squareKey(squareOf(npc)),
        stillSinceTick = TA.state.tick,
        targetX = targetSq:getX() + 0.5,
        targetY = targetSq:getY() + 0.5,
        targetZ = targetSq:getZ(),
        startedTick = TA.state.tick,
        earliestTick = TA.state.tick + (tonumber(cfg("tallFenceFinishDelayTicks") or 20) or 20),
        deadline = TA.state.tick + (tonumber(cfg("tallFenceFinishDeadlineTicks") or 260) or 260),
        reason = tostring(reason or "tall-fence")
    }
    markCoreTraversal(npc, "tall-fence", targetSq)
    return true
end

local function attemptTallFence(npc, dir, targetSq, reason, fenceObject)
    if cfg("nativeTallFenceEnabled") ~= true then return false end
    if not npc or not dir or not targetSq then return false end
    if not safeNpcTarget(npc) then return false end
    if squareDangerBlocked(targetSq, cfg("dangerZombieBlockRadius")) then return false end

    hardStopForTraversal(npc, true)
    if npc.setDir then safe("npc:setDir", function() npc:setDir(dir) end) end
    if npc.faceLocation then safe("npc:faceLocation", function() npc:faceLocation(targetSq:getX() + 0.5, targetSq:getY() + 0.5) end) end
    if npc.setClimbOverWallSuccess then safe("setClimbOverWallSuccess", function() npc:setClimbOverWallSuccess(true) end) end
    if npc.setClimbOverWallStruggle then safe("setClimbOverWallStruggle", function() npc:setClimbOverWallStruggle(false) end) end

    local ok = false

    -- v0.3.2: prefer the vanilla timed action wrapper when we have the actual
    -- tall-hoppable object.  It owns facing/turning first, then calls
    -- character:climbOverWall(dir) from perform(), which is closer to the player
    -- action flow than firing climbOverWall while the spouse is still pathing.
    if cfg("tallFenceTimedActionFirst") == true and fenceObject and ISClimbOverFence and ISTimedActionQueue then
        local isTallObj = false
        safe("fenceObject:isTallHoppable", function()
            if fenceObject.isTallHoppable then isTallObj = fenceObject:isTallHoppable() == true end
        end)
        if isTallObj == true then
            local called = safe("ISClimbOverFence timed action first", function()
                ISTimedActionQueue.clear(npc)
                ISTimedActionQueue.add(ISClimbOverFence:new(npc, fenceObject, dir))
            end)
            ok = called == true
        end
    end

    -- Direct native fallback: same primitive ProjectRemnants uses, but only after
    -- the edge-gate has confirmed the spouse is already on the correct near-side
    -- square.  Calling this from several tiles away returns without an animation.
    if ok ~= true and cfg("tallFenceDirectNativeFallback") ~= false and cfg("tallFencePreferNativeDirect") ~= false and npc.climbOverWall then
        local called, value = safe("npc:climbOverWall", function() return npc:climbOverWall(dir) end)
        ok = called == true and value ~= false
    end

    -- Older fallback order: timed action second.  Kept only if explicitly enabled
    -- and the timed-action-first path did not run.
    if ok ~= true and cfg("nativeFenceTimedActionFallback") == true and cfg("tallFenceTimedActionFirst") ~= true and fenceObject and ISClimbOverFence and ISTimedActionQueue then
        local called = safe("ISClimbOverFence timed action", function()
            ISTimedActionQueue.clear(npc)
            ISTimedActionQueue.add(ISClimbOverFence:new(npc, fenceObject, dir))
        end)
        ok = called == true
    end

    if ok then
        TA.state.lastAttemptTick = TA.state.tick
        scheduleTallFenceFinish(npc, dir, targetSq, reason)
        if cfg("tallFenceEventDebugPrint") == true then
            print((TA.TAG or "[TDDUP NativeTraversal]") .. " tall fence climb requested reason=" .. tostring(reason) .. " target=" .. tostring(squareKey(targetSq)))
        else
            log("tall-fence native climb requested reason=" .. tostring(reason))
        end
        return true
    end

    if scheduleTallFenceFinish(npc, dir, targetSq, tostring(reason or "tall-fence") .. "-native-unavailable") then
        TA.state.lastAttemptTick = TA.state.tick
        log("tall-fence native unavailable; scheduled guarded finish assist reason=" .. tostring(reason))
        return true
    end
    return false
end



local function attemptTallFenceFromPlayerEdge(npc, startSq, targetSq, dir, reason, fenceObject)
    if not npc or not startSq or not targetSq or not dir then return false end
    if cfg("tallFenceRequireEdgeSquareBeforeNative") == true then
        local edgeDistance = tonumber(cfg("tallFenceEdgeAttemptDistance") or 1.10) or 1.10
        local startDist = distCharacterToSquare(npc, startSq)
        if startDist > edgeDistance then
            if cfg("tallFenceApproachPathEnabled") ~= false then
                return tryPathTo(npc, startSq, tostring(reason or "tall-fence") .. "-approach-edge", false)
            end
            return false
        end
    end
    return attemptTallFence(npc, dir, targetSq, reason, fenceObject)
end

local function classifyPlayerCrossing(fromSq, toSq)
    if not fromSq or not toSq then return nil end
    local dx = toSq:getX() - fromSq:getX()
    local dy = toSq:getY() - fromSq:getY()
    if fromSq:getZ() ~= toSq:getZ() then
        return { kind = "stairs", fromSq = fromSq, toSq = toSq, dir = nil, tick = TA.state.tick }
    end
    if math.abs(dx) + math.abs(dy) ~= 1 then return nil end
    local dir = dirFromDelta(dx, dy)
    if not dir then return nil end

    local tall, tallObj = hasTallFenceBetween(fromSq, toSq)
    if tall then return { kind = "tall-fence", fromSq = fromSq, toSq = toSq, dir = dir, object = tallObj, tick = TA.state.tick } end

    -- Door before window, and both use strict edge queries. This prevents a window
    -- object near a doorway from stealing the player's door crossing/action.
    local door = getDoorBetween(fromSq, toSq)
    if door then return { kind = "door", fromSq = fromSq, toSq = toSq, dir = dir, object = door, tick = TA.state.tick } end

    local window = getWindowBetween(fromSq, toSq, true)
    if window then return { kind = "window", fromSq = fromSq, toSq = toSq, dir = dir, object = window, tick = TA.state.tick } end

    local low = hasLowFenceBetween(fromSq, toSq)
    if low then return { kind = "low-fence", fromSq = fromSq, toSq = toSq, dir = dir, tick = TA.state.tick } end

    return nil
end

-- PERF05: distance-to-target is not sufficient to prove an obstacle crossing.
-- From the near-side tile, the actor is already only ~1 tile from the center of the
-- far-side tile, so the old <=1.45 check could release traversal ownership early.
local function spouseHasCrossedEventEdge(npcSq, event)
    if not npcSq or not event or not event.fromSq or not event.toSq then return false end

    local fx, fy, fz = event.fromSq:getX(), event.fromSq:getY(), event.fromSq:getZ()
    local tx, ty, tz = event.toSq:getX(), event.toSq:getY(), event.toSq:getZ()
    local nx, ny, nz = npcSq:getX(), npcSq:getY(), npcSq:getZ()

    if fz ~= tz then
        -- Stairs/z transitions: require arrival on the destination z-level.
        return nz == tz
    end
    if nz ~= tz then return false end

    local dx, dy = tx - fx, ty - fy
    if dx == 1 and dy == 0 then return nx >= tx end
    if dx == -1 and dy == 0 then return nx <= tx end
    if dy == 1 and dx == 0 then return ny >= ty end
    if dy == -1 and dx == 0 then return ny <= ty end

    -- Fallback for an unusual event shape: exact destination tile only.
    return nx == tx and ny == ty and nz == tz
end


local function applyRecentPlayerEvent(npc, brain, player, event)
    if not event then
        setDoorMovementOwner(npc, false, "no-event")
        return false
    end
    if TA.state.tick - (event.tick or -9999) > (tonumber(cfg("recentPlayerEventTicks") or 160) or 160) then
        if TA.state.lastPlayerEvent == event then TA.state.lastPlayerEvent = nil end
        -- An expired traversal breadcrumb may still own a stale approach path.
        -- Neutralize it once instead of handing that stale running/path state back.
        if event.kind == "door" then
            return beginPostTraversalHandoff(npc, "door", "door-event-expired")
        end
        clearCoreTraversal(npc)
        return false
    end

    local npcSq = squareOf(npc)
    if not npcSq then return false end

    local startSq = event.fromSq
    local targetSq = event.toSq
    local dir = event.dir
    local startDist = distCharacterToSquare(npc, startSq)
    local targetDist = distCharacterToSquare(npc, targetSq)

    -- The event is one-way: spouse follows the player's fromSq -> toSq crossing.
    -- PERF05 requires proof that the spouse is physically on/past the far side of
    -- the crossed edge.  The old distance <= 1.45 test could succeed while she was
    -- still standing on the near-side tile.
    if spouseHasCrossedEventEdge(npcSq, event) then
        if TA.state.lastPlayerEvent == event then TA.state.lastPlayerEvent = nil end
        return beginPostTraversalHandoff(npc, event.kind, "event-edge-crossed")
    end

    if event.kind == "stairs" then
        if cfg("stairsPathRefreshEnabled") == true then
            return tryPathTo(npc, squareOf(player) or event.toSq, "recent-stairs-event", false)
        end
        return false
    end

    if event.kind == "door" then
        if squareOf(player) and distCharacters(npc,player) <= 14 and npcSq:getZ()==squareOf(player):getZ() then
            TA.state.lastPlayerEvent=nil
            setDoorMovementOwner(npc,false,"hf93-local-door-route")
            return false
        end
        setDoorMovementOwner(npc, true, "recent-player-door")
        local drift = distCharacterToSquare(player, targetSq)
        if drift > (tonumber(cfg("doorEventMaxPlayerDrift") or 6.0) or 6.0) then
            if TA.state.lastPlayerEvent == event then TA.state.lastPlayerEvent = nil end
            return beginPostTraversalHandoff(npc, "door", "door-event-player-moved-on")
        end

        local door = event.object or getDoorBetween(startSq, targetSq)
        if door and not isDoorOpen(door) then
            if startDist <= (tonumber(cfg("maxObstacleApproachDistance") or 2.35) or 2.35) then
                attemptDoorOpen(npc, door, "recent-player-door")
                return true
            end
            -- Traversal owns the doorway approach.  CompanionCore Follow is held
            -- while this path is active so the queue is not cleared underneath it.
            local refresh = tonumber(cfg("doorCrossingPathRefreshTicks") or 48) or 48
            if not event.spouseDoorPathTick or TA.state.tick - event.spouseDoorPathTick >= refresh then
                event.spouseDoorPathTick = TA.state.tick
                tryPathTo(npc, startSq, "approach-door-owner", true)
            end
            return true
        end

        -- Door is open: cross to the exact far-side square and retain ownership
        -- until targetDist says the spouse actually crossed.  Do not clear the
        -- event merely because the door toggled open.
        local refresh = tonumber(cfg("doorCrossingPathRefreshTicks") or 48) or 48
        if not event.spouseDoorPathTick or TA.state.tick - event.spouseDoorPathTick >= refresh then
            event.spouseDoorPathTick = TA.state.tick
            tryPathTo(npc, targetSq, "door-crossing-owner", true)
        end
        return true
    else
        setDoorMovementOwner(npc, false, "non-door-event")
    end

    local approachDistance = tonumber(cfg("maxObstacleApproachDistance") or 2.35) or 2.35
    if startDist > approachDistance then
        if event.kind == "tall-fence" and cfg("eventApproachTallFenceEnabled") == true then
            return tryPathTo(npc, startSq, "approach-tall-fence", false)
        end
        if event.kind == "window" and cfg("eventApproachWindowEnabled") == true then
            return tryPathTo(npc, startSq, "approach-window", false)
        end
        -- Avoid stale breadcrumbing to old window/door/counter-style squares.
        return false
    end

    if event.kind == "window" then
        local window = event.object or getWindowBetween(startSq, targetSq, true)
        if window then return attemptWindowOpenOrClimb(npc, window, targetSq, "recent-player-window") end
    elseif event.kind == "low-fence" then
        local low = hasLowFenceBetween(startSq, targetSq)
        if low then return attemptLowFence(npc, dir, targetSq, "recent-player-low-fence") end
    elseif event.kind == "tall-fence" then
        local tall, obj = hasTallFenceBetween(startSq, targetSq)
        if tall then return attemptTallFenceFromPlayerEdge(npc, startSq, targetSq, dir, "recent-player-tall-fence", obj) end
    end
    return false
end

local function tryImmediateObstacleBetweenNpcAndPlayer(npc, player)
    local npcSq = squareOf(npc)
    local playerSq = squareOf(player)
    if not npcSq or not playerSq then return false end
    local d = distCharacters(npc, player)
    if d > (tonumber(cfg("maxAssistDistance") or 7.0) or 7.0) then return false end
    if npcSq:getZ() ~= playerSq:getZ() then
        if cfg("stairsPathRefreshEnabled") == true then return tryPathTo(npc, playerSq, "z-mismatch-stairs-refresh", false) end
        return false
    end

    local dir = dirToward(npcSq, playerSq)
    if not dir then return false end
    local nextSq = adjacentSquare(npcSq, dir)
    if not nextSq then return false end

    local tall, obj = hasTallFenceBetween(npcSq, nextSq)
    if tall and cfg("immediateTallFenceAssistEnabled") == true then
        return attemptTallFence(npc, dir, nextSq, "local-tall-fence", obj)
    end

    -- Adjacent closed-door helper only. No path cancellation and no breadcrumbing.
    -- This gives her a chance to open the door she is already stuck at without
    -- sending her back to old doorway squares.
    if cfg("localDoorOpenAssistEnabled") == true then
        local door = getDoorBetween(npcSq, nextSq)
        if door and not isDoorOpen(door) then
            return attemptDoorOpen(npc, door, "local-adjacent-door")
        end
    end

    if cfg("localWindowAssistEnabled") == true then
        local window = getWindowBetween(npcSq, nextSq, true)
        if window then return attemptWindowOpenOrClimb(npc, window, nextSq, "local-window") end
    end

    if cfg("immediateObstacleAssistEnabled") ~= true then
        return false
    end

    local low = hasLowFenceBetween(npcSq, nextSq)
    if low then return attemptLowFence(npc, dir, nextSq, "local-low-fence") end

    return false
end
local function completePendingWindowOpen()
    local p = TA.state.pendingWindowOpen
    if not p then return false end
    if not isValidCharacter(p.npc) or not p.window or not p.targetSq then
        TA.state.pendingWindowOpen = nil
        return false
    end
    if TA.state.tick > (p.deadline or 0) then
        clearCoreTraversal(p.npc)
        TA.state.pendingWindowOpen = nil
        return false
    end
    if isTraversalState(p.npc) then return true end
    if isWindowOpenOrDestroyed(p.window) then
        local ok = attemptWindowOpenOrClimb(p.npc, p.window, p.targetSq, p.reason .. "-after-open")
        if ok then TA.state.pendingWindowOpen = nil end
        return ok
    end
    return true
end

local function completePendingTallFence()
    local p = TA.state.pendingTallFence
    if not p then return false end
    if not isValidCharacter(p.npc) or not p.targetSq then
        TA.state.pendingTallFence = nil
        return false
    end

    local dist = distCharacterToSquare(p.npc, p.targetSq)
    if dist <= 0.85 then
        clearCoreTraversal(p.npc)
        TA.state.pendingTallFence = nil
        return false
    end

    -- Do not let the fallback teleport beat the native climb animation.  If the
    -- character is already in a climb state, the native animation owns the actor.
    if isTraversalState(p.npc) then
        p.deadline = math.max(tonumber(p.deadline or 0) or 0, TA.state.tick + 90)
        return true
    end

    -- Track whether she is actually stuck at the fence.  v0.3.0 placed her after
    -- a fixed delay, which made tall fences look like pure teleporting.
    local sq = squareOf(p.npc)
    local sqKey = squareKey(sq)
    if sqKey ~= p.stillSqKey then
        p.stillSqKey = sqKey
        p.stillSinceTick = TA.state.tick
    end

    if TA.state.tick < (p.earliestTick or 0) then return true end
    if TA.state.tick > (p.deadline or 0) then
        clearCoreTraversal(p.npc)
        TA.state.pendingTallFence = nil
        return false
    end

    if cfg("tallFenceFinishAssistEnabled") ~= true then return false end
    if dist > (tonumber(cfg("tallFenceFinishMaxDistance") or 4.0) or 4.0) then return true end
    if not safeLandingSquare(p.targetSq, cfg("dangerZombieBlockRadius")) then return true end

    if cfg("tallFenceFallbackRequireStuck") == true then
        local stuckTicks = tonumber(cfg("tallFenceFallbackStuckTicks") or 70) or 70
        if (TA.state.tick - (tonumber(p.stillSinceTick or TA.state.tick) or TA.state.tick)) < stuckTicks then
            return true
        end
    end

    clearManualMovement(p.npc)
    safe("tallFence:setX", function() p.npc:setX(p.targetX) end)
    safe("tallFence:setY", function() p.npc:setY(p.targetY) end)
    safe("tallFence:setZ", function() p.npc:setZ(p.targetZ) end)
    safe("tallFence:setLx", function() if p.npc.setLx then p.npc:setLx(p.targetX) end end)
    safe("tallFence:setLy", function() if p.npc.setLy then p.npc:setLy(p.targetY) end end)
    safe("tallFence:setLz", function() if p.npc.setLz then p.npc:setLz(p.targetZ) end end)
    safe("tallFence:setCurrent", function() if p.npc.setCurrent then p.npc:setCurrent(p.targetSq) end end)
    clearCoreTraversal(p.npc)
    TA.state.pendingTallFence = nil
    TA.state.lastRescueTick = TA.state.tick
    log("tall-fence finish assist placed spouse on far side after native failure/stall reason=" .. tostring(p.reason))
    return true
end

local function updateStuckTracker(npc)
    local sq = squareOf(npc)
    if not sq then return end
    local key = squareKey(sq)
    local running = false
    safe("npc:isRunning", function() if npc.isRunning then running = npc:isRunning() == true end end)
    local moving = false
    safe("npc:isJustMoved", function() if npc.isJustMoved then moving = npc:isJustMoved() == true end end)
    if key ~= TA.state.stuckSqKey or (running ~= true and moving ~= true) then
        TA.state.stuckSqKey = key
        TA.state.stuckSinceTick = TA.state.tick
    end
end

local function tryDoorExitFollowReacquire(npc, brain, player)
    if cfg("doorExitReacquireEnabled") ~= true then return false end
    if not npc or not player or not safeNpcTarget(npc) then return false end
    local ev = TA.state.lastPlayerEvent
    if not ev or ev.kind ~= "door" then return false end
    local windowTicks = tonumber(cfg("doorExitReacquireWindowTicks") or 240) or 240
    if TA.state.tick - (ev.tick or -9999) > windowTicks then return false end

    local pSq = squareOf(player)
    local nSq = squareOf(npc)
    if not pSq or not nSq then return false end
    -- This recovery is specifically for "she made it out the door, then jogged
    -- in place outside."  Indoor-side door approach remains normal pathing/opening.
    if not squareIsOutside(pSq) or not squareIsOutside(nSq) then return false end

    local d = distCharacters(npc, player)
    if d < (tonumber(cfg("doorExitReacquireDistance") or 5.0) or 5.0) then return false end

    local stuckTicks = tonumber(cfg("doorExitReacquireStuckTicks") or 36) or 36
    if not TA.state.stuckSinceTick or (TA.state.tick - TA.state.stuckSinceTick) < stuckTicks then
        return false
    end

    TA.state.lastPlayerEvent = nil
    TA.state.lastAttemptTick = -9999
    TA.state.lastPathRefreshTick = -9999
    -- PERF05: a detected post-door run-in-place stall gets a hard neutral reset,
    -- then Follow reacquires after the short handoff window.  Immediate reacquire
    -- can simply resurrect the same stale path/run state.
    return beginPostTraversalHandoff(npc, "door", "door-exit-stall-reset")
end


local function lineOfSightClear(a, b)
    if not a or not b or not LosUtil then return true end
    local ax, ay, az = a:getX(), a:getY(), a:getZ()
    local bx, by, bz = b:getX(), b:getY(), b:getZ()
    local ok, value = safe("LosUtil.lineClear", function() return LosUtil.lineClear(getCell(), ax, ay, az, bx, by, bz, false) end)
    if ok then
        local result = tostring(value)
        return value == true or result == "Clear" or result == "ClearThroughOpenDoor"
    end
    return false
end

local function rearDirVector(player)
    local dx, dy = 0, 1
    local dir = nil
    safe("player:getForwardIsoDirection", function() if player.getForwardIsoDirection then dir = player:getForwardIsoDirection() end end)
    if dir == IsoDirections.N then dx, dy = 0, 1
    elseif dir == IsoDirections.S then dx, dy = 0, -1
    elseif dir == IsoDirections.E then dx, dy = -1, 0
    elseif dir == IsoDirections.W then dx, dy = 1, 0
    else
        local angle = nil
        safe("player:getAngle", function() if player.getAngle then angle = player:getAngle() end end)
        if angle and angle.x and angle.y then
            dx, dy = -angle.x, -angle.y
        end
    end
    return dx, dy
end

local function chooseRearOutdoorSquare(player, npc)
    local pSq = squareOf(player)
    if not pSq or not getCell then return nil end
    local dx, dy = rearDirVector(player)
    local bestVisible = nil
    local minTiles = tonumber(cfg("outdoorRescueRearMinTiles") or 5) or 5
    local maxTiles = tonumber(cfg("outdoorRescueRearMaxTiles") or 6) or 6
    for dist = minTiles, maxTiles do
        local x = floorNum(player:getX() + dx * dist)
        local y = floorNum(player:getY() + dy * dist)
        for ox = -1, 1 do
            for oy = -1, 1 do
                local sq = getCell():getGridSquare(x + ox, y + oy, pSq:getZ())
                if sq and squareIsOutside(sq) and safeLandingSquare(sq, cfg("outdoorRescueZombieBlockRadius")) then
                    local visible = lineOfSightClear(pSq, sq)
                    if visible ~= true then return sq end
                    if not bestVisible then bestVisible = sq end
                end
            end
        end
    end
    if cfg("outdoorRescueAllowRearVisibleFallback") == true then return bestVisible end
    return nil
end

local function tryOutdoorRescue(npc, player, reason)
    if cfg("outdoorRescueEnabled") ~= true then return false end
    if not safeNpcTarget(npc) then return false end
    if TA.state.tick - (TA.state.lastRescueTick or -9999) < (tonumber(cfg("outdoorRescueCooldownTicks") or 180) or 180) then return false end
    local pSq = squareOf(player)
    local nSq = squareOf(npc)
    if not pSq or not nSq then return false end
    if not squareIsOutside(pSq) then return false end
    local d = distCharacters(npc, player)
    local npcInside = not squareIsOutside(nSq)
    local minD = npcInside and (tonumber(cfg("outdoorRescueInteriorMinDistance") or 7.5) or 7.5) or (tonumber(cfg("outdoorRescueMinDistance") or 10.0) or 10.0)
    if d < minD then return false end

    local eventOK = false
    local ev = TA.state.lastPlayerEvent
    if ev and TA.state.tick - (ev.tick or -9999) <= (tonumber(cfg("recentPlayerEventTicks") or 160) or 160) then
        -- Do not use the outdoor rescue to skip tall-fence animation.  Tall fences
        -- have their own delayed native-failure fallback.
        if ev.kind == "tall-fence" then
            eventOK = cfg("outdoorRescueAfterTallFenceEvent") == true and TA.state.pendingTallFence == nil
        else
            eventOK = (ev.kind == "window" or ev.kind == "stairs")
        end
    end
    local stuckOK = false
    if npcInside and TA.state.stuckSinceTick and (TA.state.tick - TA.state.stuckSinceTick) >= (tonumber(cfg("outdoorRescueStuckTicks") or 120) or 120) then
        stuckOK = true
    end
    if not eventOK and not stuckOK then return false end

    local dest = chooseRearOutdoorSquare(player, npc)
    if not dest then return false end
    clearManualMovement(npc)
    safe("rescue:setX", function() npc:setX(dest:getX() + 0.5) end)
    safe("rescue:setY", function() npc:setY(dest:getY() + 0.5) end)
    safe("rescue:setZ", function() npc:setZ(dest:getZ()) end)
    safe("rescue:setLx", function() if npc.setLx then npc:setLx(dest:getX() + 0.5) end end)
    safe("rescue:setLy", function() if npc.setLy then npc:setLy(dest:getY() + 0.5) end end)
    safe("rescue:setLz", function() if npc.setLz then npc:setLz(dest:getZ()) end end)
    safe("rescue:setCurrent", function() if npc.setCurrent then npc:setCurrent(dest) end end)
    clearCoreTraversal(npc)
    TA.state.pendingTallFence = nil
    TA.state.pendingWindowOpen = nil
    TA.state.lastRescueTick = TA.state.tick
    log("outdoor safe rescue placed spouse behind player reason=" .. tostring(reason))
    return true
end

local function updatePlayerHistory(player)
    local sq = squareOf(player)
    if not sq then return end

    if TA.state.lastPlayerSq and TA.state.lastPlayerSq ~= sq then
        local ev = classifyPlayerCrossing(TA.state.lastPlayerSq, sq)
        if ev then
            TA.state.lastPlayerEvent = ev
            log("player traversal event=" .. tostring(ev.kind) .. " from=" .. tostring(squareKey(ev.fromSq)) .. " to=" .. tostring(squareKey(ev.toSq)))
        else
            local wasInside = TA.state.lastPlayerInside == true
            local nowInside = not squareIsOutside(sq)
            if wasInside and not nowInside then
                TA.state.lastPlayerEvent = { kind = "stairs", fromSq = TA.state.lastPlayerSq, toSq = sq, dir = nil, tick = TA.state.tick, interiorExit = true }
            end
        end
    end

    TA.state.lastPlayerSq = sq
    TA.state.lastPlayerInside = not squareIsOutside(sq)
end


local function textContainsAny(text, needles)
    text = tostring(text or ""):lower()
    for _, needle in ipairs(needles) do
        if text:find(needle, 1, true) then return true end
    end
    return false
end

local function weaponLooksLikeSpear(item)
    if not item then return false end
    local parts = {}

    local function addValue(label, fn)
        local ok, value = safe(label, fn)
        if ok and value ~= nil then table.insert(parts, tostring(value)) end
    end

    addValue("weapon:getFullType", function() if item.getFullType then return item:getFullType() end return nil end)
    addValue("weapon:getType", function() if item.getType then return item:getType() end return nil end)
    addValue("weapon:getName", function() if item.getName then return item:getName() end return nil end)
    addValue("weapon:getDisplayName", function() if item.getDisplayName then return item:getDisplayName() end return nil end)
    addValue("weapon:getCategory", function() if item.getCategory then return item:getCategory() end return nil end)
    addValue("weapon:getSubCategory", function() if item.getSubCategory then return item:getSubCategory() end return nil end)
    addValue("weapon:getSwingAnim", function() if item.getSwingAnim then return item:getSwingAnim() end return nil end)

    local okScript, scriptItem = safe("weapon:getScriptItem", function()
        if item.getScriptItem then return item:getScriptItem() end
        return nil
    end)
    if okScript and scriptItem then
        addValue("script:getName", function() if scriptItem.getName then return scriptItem:getName() end return nil end)
        addValue("script:getFullName", function() if scriptItem.getFullName then return scriptItem:getFullName() end return nil end)
        addValue("script:getDisplayName", function() if scriptItem.getDisplayName then return scriptItem:getDisplayName() end return nil end)
        local okCats, cats = safe("script:getCategories", function()
            if scriptItem.getCategories then return scriptItem:getCategories() end
            return nil
        end)
        if okCats and cats then
            if type(cats) == "table" then
                for _, cat in ipairs(cats) do table.insert(parts, tostring(cat)) end
            else
                local count = 0
                safe("categories:size", function() if cats.size then count = cats:size() end end)
                for i = 0, math.max(0, count - 1) do
                    local okCat, cat = safe("categories:get", function() return cats:get(i) end)
                    if okCat and cat ~= nil then table.insert(parts, tostring(cat)) end
                end
            end
        end
    end

    local combined = table.concat(parts, " "):lower()
    -- Keep this intentionally narrow. We only want long thrusting weapons to
    -- poke across fence edges; normal melee should not punch/slash through fences.
    return textContainsAny(combined, { "spear", "javelin", "pike", "polearm" })
end

local function npcHasSpearEquipped(npc)
    if not npc then return false end
    local item = nil
    safe("npc:getPrimaryHandItem", function()
        if npc.getPrimaryHandItem then item = npc:getPrimaryHandItem() end
    end)
    if weaponLooksLikeSpear(item) then return true end

    local secondary = nil
    safe("npc:getSecondaryHandItem", function()
        if npc.getSecondaryHandItem then secondary = npc:getSecondaryHandItem() end
    end)
    return weaponLooksLikeSpear(secondary)
end

local function combatEdgeBlockReason(aSq, bSq, npc)
    if not aSq or not bSq then return nil end
    if aSq:getZ() ~= bSq:getZ() then return "z-level" end

    local door = getDoorBetween(aSq, bSq)
    if door and cfg("blockCombatThroughClosedDoors") == true and not isDoorOpen(door) then
        return "closed-door"
    end

    if cfg("blockCombatThroughWindows") == true then
        local window = getWindowBetween(aSq, bSq, true)
        if window then return "window" end
        local okIsWindow, isWindowEdge = safe("square:isWindowTo", function()
            if aSq.isWindowTo then return aSq:isWindowTo(bSq) end
            return false
        end)
        if okIsWindow and isWindowEdge == true then return "window-edge" end
    end

    if cfg("blockCombatThroughFencesWithoutSpear") == true then
        local tall = hasTallFenceBetween(aSq, bSq)
        local low = hasLowFenceBetween(aSq, bSq)
        if tall or low then
            return tall and "tall-fence-hf92" or "fence-hf92"
        end
    end

    -- v0.3.4: if the fence/wall object lookup misses, fall back to vanilla square
    -- blocking/vision APIs.  This catches attacks through ordinary walls and many
    -- see-through fence sprites that are not exposed as Hoppable edge objects in Lua.
    if cfg("combatBlockThroughWalls") == true then
        local okWall, isWall = safe("square:isWallTo", function()
            if aSq.isWallTo then return aSq:isWallTo(bSq) end
            return false
        end)
        if okWall and isWall == true then return "wall" end

        local okTransparent, transparentWall = safe("square:getTransparentWallTo", function()
            if aSq.getTransparentWallTo then return aSq:getTransparentWallTo(bSq) end
            return nil
        end)
        if okTransparent and transparentWall then return "transparent-wall" end
    end

    if cfg("combatBlockIfSquareBlocked") == true then
        local okBlocked, blocked = safe("square:isBlockedTo", function()
            if aSq.isBlockedTo then return aSq:isBlockedTo(bSq) end
            return false
        end)
        if okBlocked and blocked == true then return "blocked-edge" end
    end

    -- HF67G3M31 / Build 42.21 compatibility:
    -- CalculateVisionBlocked is exposed to Lua with an incompatible argument
    -- contract in 42.21 and throws "expected 2 arguments, got 1" even inside
    -- pcall, flooding the log once combat starts.  Do not call it here.
    --
    -- Combat remains structurally gated above by:
    --   closed doors, windows, fences, walls/transparent walls, and isBlockedTo().
    -- This preserves the anti-attack-through-obstacles behavior without invoking
    -- the unstable vision-overload bridge.

    return nil
end

local function signum(v)
    v = tonumber(v or 0) or 0
    if v > 0 then return 1 end
    if v < 0 then return -1 end
    return 0
end

local function combatObstacleAlongGridPath(aSq, bSq, npc, preferX)
    if not aSq or not bSq or not getCell then return nil end
    local cx, cy, z = aSq:getX(), aSq:getY(), aSq:getZ()
    local tx, ty = bSq:getX(), bSq:getY()
    local guard = 0

    while (cx ~= tx or cy ~= ty) and guard < 8 do
        guard = guard + 1
        local nx, ny = cx, cy

        if preferX == true then
            if cx ~= tx then
                nx = cx + signum(tx - cx)
            elseif cy ~= ty then
                ny = cy + signum(ty - cy)
            end
        else
            if cy ~= ty then
                ny = cy + signum(ty - cy)
            elseif cx ~= tx then
                nx = cx + signum(tx - cx)
            end
        end

        local current = getCell():getGridSquare(cx, cy, z)
        local nextSq = getCell():getGridSquare(nx, ny, z)
        if not current or not nextSq then return nil end

        local reason = combatEdgeBlockReason(current, nextSq, npc)
        if reason then return reason end

        cx, cy = nx, ny
    end

    return nil
end

local function npcCanActuallySeeZombie(npc, zombie)
    if cfg("combatRequireNpcCanSeeTarget") ~= true then return true end
    if not npc or not zombie then return true end
    if npc.CanSee then
        local ok, canSee = safe("npc:CanSee(zombie)", function() return npc:CanSee(zombie) end)
        if ok then return canSee == true end
    end
    return true
end

local function combatObstacleBetweenCharacters(npc, zombie)
    if not npc or not zombie or not getCell then return nil end
    local aSq = squareOf(npc)
    local bSq = squareOf(zombie)
    if not aSq or not bSq then return "unknown-square" end
    if aSq:getZ() ~= bSq:getZ() then return "z-level" end
    local core = TDDUPCompanionCore and TDDUPCompanionCore.Private
    if core and core.supportSameCombatBuilding and not core.supportSameCombatBuilding(aSq,bSq) then return "building-boundary" end

    local dx = bSq:getX() - aSq:getX()
    local dy = bSq:getY() - aSq:getY()
    local manhattan = math.abs(dx) + math.abs(dy)
    if manhattan == 0 then return nil end

    -- Only police close melee intent. Longer-distance firearms/ranged systems
    -- are outside this traversal add-on and were removed from active spouse firing.
    if manhattan > 5 then return nil end

    -- Direct edge check first for adjacent melee. This is the most important case
    -- for windows, fences and closed doors.
    if manhattan == 1 then
        local reason = combatEdgeBlockReason(aSq, bSq, npc)
        if reason then return reason end
    else
        -- For diagonal/nearby targets, test both axis orders.  This is deliberately
        -- conservative: if either reasonable close-melee path crosses a wall/fence,
        -- the target should not be treated as a valid swing target.
        local reasonX = combatObstacleAlongGridPath(aSq, bSq, npc, true)
        if reasonX then return reasonX end
        local reasonY = combatObstacleAlongGridPath(aSq, bSq, npc, false)
        if reasonY then return reasonY end
    end

    -- HF13 support-combat integration:
    -- P.findSupportZombie() already performs the authoritative short structural route
    -- check for the selected support target.  The spouse is an intentionally
    -- unregistered IsoPlayer shell, so CanSee/LOS can be false even when an adjacent
    -- melee target is physically valid.  Keep all structural edge checks above, but
    -- do not double-reject that exact already-approved support target on visibility.
    local supportApproved = false
    pcall(function()
        local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
        supportApproved =
            st
            and st.supportCombatEnabled == true
            and st.supportTargetZombieRef == zombie
    end)
    if supportApproved == true then
        return nil
    end

    if cfg("blockCombatWhenCloseLOSBlocked") == true then
        local maxLos = tonumber(cfg("combatCloseLOSBlockRadius") or 3) or 3
        if manhattan <= maxLos and lineOfSightClear(aSq, bSq) ~= true then
            return "close-los-blocked"
        end
    end

    if npcCanActuallySeeZombie(npc, zombie) ~= true then
        return "npc-cannot-see"
    end

    return nil
end

local function combatGuardLog(line)
    if cfg("combatObstacleGuardDebug") == true then
        print((TA.TAG or "[TDDUP NativeTraversal]") .. " " .. tostring(line))
    end
end

local function clearCoreTargetBecauseBlocked(npc, brain, zombie, reason)
    if TDDUPCompanionCore and TDDUPCompanionCore.state then
        TDDUPCompanionCore.state.lastTargetId = nil
        TDDUPCompanionCore.state.pendingHit = nil
        TDDUPCompanionCore.state.lastThreatInfo = {
            reason = "blocked-by-" .. tostring(reason or "obstacle"),
            traversalAssist = TA.VERSION
        }
    end
    if brain then
        brain.targetZombie = nil
        brain.attackConfirmed = false
        brain.lastAction = "combat-blocked-by-" .. tostring(reason or "obstacle")
        brain.relaxStatus = brain.lastAction
    end
    TA.state.blockedCombatUntilTick = TA.state.tick + (tonumber(cfg("blockedCombatSuppressionTicks") or 6) or 6)
    TA.state.blockedCombatTargetId = tostring(zombie or "")
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.clearHeldAttackState then
        safe("clearHeldAttackState-obstacle", function() TDDUPCompanionCore.Private.clearHeldAttackState(npc) end)
    end
    if cfg("combatObstacleGlobalClearEnabled") == true then
        safe("combatBlocked:globalClear", function()
            if type(TDDUPCompanionCombatClear) == "function" then TDDUPCompanionCombatClear(npc) end
        end)
    end
    if cfg("combatObstacleHardClearActions") == true then
        safe("combatBlocked:stopActionQueue", function()
            if npc and npc.StopAllActionQueue then npc:StopAllActionQueue() end
        end)
        safe("combatBlocked:exitCombatStance", function()
            if npc and npc.exitCombatStance then npc:exitCombatStance() end
        end)
    end
    combatGuardLog("blocked spouse combat through " .. tostring(reason) .. " zombie=" .. tostring(zombie))
end

local function clearCoreTargetBecauseDead(npc, brain, zombie, reason)
    if TDDUPCompanionCore and TDDUPCompanionCore.state then
        TDDUPCompanionCore.state.lastTargetId = nil
        TDDUPCompanionCore.state.pendingHit = nil
        TDDUPCompanionCore.state.lastThreatInfo = {
            reason = "dead-target-" .. tostring(reason or "corpse"),
            traversalAssist = TA.VERSION
        }
    end
    if brain then
        brain.targetZombie = nil
        brain.attackConfirmed = false
        brain.lastAction = "combat-dead-target-cleanup"
        brain.relaxStatus = nil
    end
    TA.state.blockedCombatUntilTick = TA.state.tick + (tonumber(cfg("deadTargetCleanupTicks") or 48) or 48)
    TA.state.blockedCombatTargetId = tostring(zombie or "")
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.clearHeldAttackState then
        safe("clearHeldAttackState-dead-target", function() TDDUPCompanionCore.Private.clearHeldAttackState(npc) end)
    end
    -- Unlike obstacle blocking, corpse cleanup should interrupt the currently queued
    -- swing.  This specifically fixes the 3-4 extra swings after a killed zombie has
    -- already become a floor sprite.
    safe("deadTarget:stopActionQueue", function()
        if npc and npc.StopAllActionQueue and not isTraversalState(npc) then npc:StopAllActionQueue() end
    end)
    safe("deadTarget:exitCombatStance", function()
        if npc and npc.exitCombatStance and not isTraversalState(npc) then npc:exitCombatStance() end
    end)
    combatGuardLog("cleared dead/corpse target zombie=" .. tostring(zombie) .. " reason=" .. tostring(reason))
end


local function coreObjectIdSafe(obj)
    if not obj then return nil end
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.objectIdSafe then
        local ok, id = safe("core:objectIdSafe", function() return TDDUPCompanionCore.Private.objectIdSafe(obj) end)
        if ok and id ~= nil then return tostring(id) end
    end
    local id = nil
    safe("object:getOnlineID", function() if obj.getOnlineID then id = obj:getOnlineID() end end)
    if id ~= nil then return tostring(id) end
    safe("object:getID", function() if obj.getID then id = obj:getID() end end)
    if id ~= nil then return tostring(id) end
    return tostring(obj)
end

local function getZombieListForGuard()
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.getZombieListSafe then
        local ok, list = safe("core:getZombieListSafe", function() return TDDUPCompanionCore.Private.getZombieListSafe() end)
        if ok and list then return list end
    end
    local cell = getCell and getCell() or nil
    if cell and cell.getZombieList then
        local ok, list = safe("cell:getZombieList", function() return cell:getZombieList() end)
        if ok and list then return list end
    end
    return nil
end

local function listSizeAny(list)
    if not list then return 0 end
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.listSizeSafe then
        local ok, size = safe("core:listSizeSafe", function() return TDDUPCompanionCore.Private.listSizeSafe(list) end)
        if ok and size then return tonumber(size) or 0 end
    end
    local size = 0
    safe("list:size", function() if list.size then size = list:size() end end)
    return tonumber(size) or 0
end

local function listGetAny(list, index)
    if not list then return nil end
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.listGetSafe then
        local ok, value = safe("core:listGetSafe", function() return TDDUPCompanionCore.Private.listGetSafe(list, index) end)
        if ok and value then return value end
    end
    local obj = nil
    safe("list:get", function() if list.get then obj = list:get(index) end end)
    return obj
end

local function zombieCombatTargetAlive(zombie)
    if not zombie then return false end
    local core = TDDUPCompanionCore and TDDUPCompanionCore.Private
    if core and core.isDraggedCorpseProxy and core.isDraggedCorpseProxy(zombie) then return false end

    local dead = false
    safe("zombie:isDead", function()
        if zombie.isDead then dead = zombie:isDead() == true end
    end)
    if dead == true then return false end

    local alive = nil
    safe("zombie:isAlive", function()
        if zombie.isAlive then alive = zombie:isAlive() == true end
    end)
    if alive == false then return false end

    local health = nil
    safe("zombie:getHealth", function()
        if zombie.getHealth then health = zombie:getHealth() end
    end)
    if health ~= nil and tonumber(health) and tonumber(health) <= 0 then return false end

    -- When a killed zombie has already become a corpse/sprite, the old IsoZombie
    -- reference can briefly remain in brain.targetZombie.  It may still have a
    -- square, so the checks above are the important authority.
    if not squareOf(zombie) then return false end

    return true
end

local function zombieLooksValid(zombie)
    if (TDDUPCompat and TDDUPCompat.NPCProtection and TDDUPCompat.NPCProtection.isStayWithMe and TDDUPCompat.NPCProtection.isStayWithMe(zombie)) then return false end
    if cfg("deadTargetCleanupEnabled") == true then
        return zombieCombatTargetAlive(zombie)
    end
    if not zombie then return false end
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.zombieIsValid then
        local ok, value = safe("core:zombieIsValid", function() return TDDUPCompanionCore.Private.zombieIsValid(zombie) end)
        if ok then return value == true end
    end
    return zombieCombatTargetAlive(zombie)
end


local function traversalBreadcrumbActive(npc)
    if TA.state.lastPlayerEvent ~= nil then return true end
    if TA.state.pendingWindowOpen ~= nil then return true end
    if TA.state.pendingTallFence ~= nil then return true end
    local md = modData(npc)
    if md and md.TDDUPTraversalAssistNativeBusy == true then return true end
    local recentPathTicks = tonumber(cfg("pathRefreshCooldownTicks") or 9) or 9
    if TA.state.lastPathRefreshTick and (TA.state.tick - TA.state.lastPathRefreshTick) <= math.max(24, recentPathTicks * 4) then
        return true
    end
    return false
end

local function findImmediateOpenThreat(npc, player)
    if cfg("yieldTraversalForImmediateThreats") ~= true then return nil, nil end
    if not npc or not safeNpcTarget(npc) then return nil, nil end
    local list = getZombieListForGuard()
    if not list then return nil, nil end

    local perf = rawget(_G, "WolfBondPerf")
    local perfStarted = perf and perf.Begin and perf.Begin("scan.zombie.traversalImmediateThreat") or nil
    local spouseRadius = tonumber(cfg("threatYieldSpouseRadius") or 3.25) or 3.25
    local playerRadius = tonumber(cfg("threatYieldPlayerRadius") or 2.25) or 2.25
    local size = math.min(listSizeAny(list), 120)
    if perf and perf.Units then perf.Units("scan.zombie.traversalImmediateThreat", size) end
    local bestZombie, bestDist = nil, 9999

    for i = 0, size - 1 do
        local zombie = listGetAny(list, i)
        if zombieLooksValid(zombie) then
            local dNpc = distCharacters(npc, zombie)
            local dPlayer = player and distCharacters(player, zombie) or 9999
            if dNpc <= spouseRadius or dPlayer <= playerRadius then
                -- Only yield traversal/follow breadcrumbs for a real open threat.
                -- Zombies behind windows/doors/fences are handled by the attack-through-obstacle veto.
                local blockedReason = combatObstacleBetweenCharacters(npc, zombie)
                if not blockedReason then
                    local d = math.min(dNpc, dPlayer)
                    if d < bestDist then
                        bestZombie = zombie
                        bestDist = d
                    end
                end
            end
        end
    end

    if perf and perf.Finish then perf.Finish("scan.zombie.traversalImmediateThreat", perfStarted) end
    return bestZombie, bestDist
end

local function yieldTraversalForImmediateThreat(npc, brain, player, reason)
    if cfg("yieldTraversalForImmediateThreats") ~= true then return false end
    if isTraversalState(npc) then return false end

    local activeBreadcrumb = traversalBreadcrumbActive(npc)
    if cfg("threatYieldOnlyWhenTraversalActive") == true and not activeBreadcrumb then
        return false
    end

    local zombie, dist = findImmediateOpenThreat(npc, player)
    if not zombie then
        if TA.state.threatYieldUntilTick and TA.state.tick > TA.state.threatYieldUntilTick then
            TA.state.threatYieldUntilTick = -9999
        end
        return false
    end

    local alreadyYielding = TA.state.threatYieldUntilTick and TA.state.tick <= TA.state.threatYieldUntilTick
    TA.state.threatYieldUntilTick = TA.state.tick + (tonumber(cfg("threatYieldWindowTicks") or 36) or 36)
    TA.state.lastThreatYieldTick = TA.state.tick

    -- Drop only TraversalAssist ownership and stale breadcrumb targets.  Do not
    -- call followPlayer here; that was the source of the "keep following path
    -- while being attacked" behavior.
    TA.state.lastPlayerEvent = nil
    TA.state.pendingWindowOpen = nil
    TA.state.pendingTallFence = nil
    TA.state.lastAttemptTick = -9999
    clearCoreTraversal(npc)

    if cfg("threatYieldCancelPath") == true and not alreadyYielding then
        cancelPathOnly(npc)
    end

    if brain then
        brain.lastAction = "combat-priority-yield"
        brain.relaxStatus = nil
    end

    combatGuardLog("yielded traversal breadcrumb for immediate open threat dist=" .. tostring(dist) .. " reason=" .. tostring(reason))
    return true
end

local function findNearbyBlockedObstacleThreat(npc, player)
    if cfg("combatObstacleAuthorityGuard") ~= true then return nil, nil end
    if not npc or not safeNpcTarget(npc) then return nil, nil end
    local list = getZombieListForGuard()
    if not list then return nil, nil end
    local perf = rawget(_G, "WolfBondPerf")
    local perfStarted = perf and perf.Begin and perf.Begin("scan.zombie.traversalBlockedObstacle") or nil
    local maxRadius = tonumber(cfg("combatObstacleGuardRadius") or 3.25) or 3.25
    local size = math.min(listSizeAny(list), 120)
    if perf and perf.Units then perf.Units("scan.zombie.traversalBlockedObstacle", size) end
    local bestBlocked, bestBlockedReason, bestBlockedDist = nil, nil, 9999
    local bestOpenDist = 9999

    for i = 0, size - 1 do
        local zombie = listGetAny(list, i)
        if zombieLooksValid(zombie) then
            local dNpc = distCharacters(npc, zombie)
            local dPlayer = player and distCharacters(player, zombie) or 9999
            local d = math.min(dNpc, dPlayer)
            local closeToSpouse = dNpc <= maxRadius
            local closeToPlayer = player and dPlayer <= (maxRadius + 0.75)
            if closeToSpouse or closeToPlayer then
                local reason = combatObstacleBetweenCharacters(npc, zombie)
                if reason then
                    if d < bestBlockedDist then
                        bestBlocked = zombie
                        bestBlockedReason = reason
                        bestBlockedDist = d
                    end
                else
                    if d < bestOpenDist then bestOpenDist = d end
                end
            end
        end
    end

    -- If a real open threat is present, do not let the obstacle guard stall
    -- JavaAuthority.  It can engage the open zombie.  Only suppress authority when
    -- the nearby attractive target set is blocked/invisible.
    if cfg("combatObstacleGuardOnlyWhenNoOpenThreat") == true and bestOpenDist <= (bestBlockedDist + 0.35) then
        if perf and perf.Finish then perf.Finish("scan.zombie.traversalBlockedObstacle", perfStarted) end
        return nil, nil
    end

    if perf and perf.Finish then perf.Finish("scan.zombie.traversalBlockedObstacle", perfStarted) end
    return bestBlocked, bestBlockedReason
end

local function enforceActiveCombatObstacleGuard(npc, brain, player)
    -- v0.3.1: disabled by default.  The broad active scan was safe but too heavy:
    -- it could repeatedly steal follow/combat ownership when any nearby zombie was
    -- behind a window, door, or fence.  Wrappers below still block actual attack
    -- attempts through obstacles.
    if cfg("activeCombatObstacleGuardEnabled") ~= true then return false end
    local zombie, reason = findNearbyBlockedObstacleThreat(npc, player)
    if not zombie or not reason then return false end
    clearCoreTargetBecauseBlocked(npc, brain, zombie, reason)
    if TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.followPlayer and player then
        safe("followPlayer-after-active-combat-obstacle", function() TDDUPCompanionCore.Private.followPlayer(npc, brain, player) end)
    end
    return true
end

local function installCombatObstacleGuard()
    if TA.state.combatObstacleGuardInstalled == true then return true end
    if not TDDUPCompanionCore or not TDDUPCompanionCore.Private then return false end
    local Pcore = TDDUPCompanionCore.Private

    if type(Pcore.threatScore) == "function" and not Pcore.TDDUPTraversalAssistNative_ThreatScore_v034 then
        Pcore.TDDUPTraversalAssistNative_ThreatScore_v034 = Pcore.threatScore
        Pcore.threatScore = function(npc, player, zombie, roe, attackRange)
            if cfg("deadTargetCleanupEnabled") == true and not zombieCombatTargetAlive(zombie) then
                clearCoreTargetBecauseDead(npc, TDDUPCompanionCore.state and TDDUPCompanionCore.state.brain or nil, zombie, "threatScore")
                return nil
            end
            local reason = combatObstacleBetweenCharacters(npc, zombie)
            if reason then
                clearCoreTargetBecauseBlocked(npc, TDDUPCompanionCore.state and TDDUPCompanionCore.state.brain or nil, zombie, reason)
                return nil
            end
            return Pcore.TDDUPTraversalAssistNative_ThreatScore_v034(npc, player, zombie, roe, attackRange)
        end
    end

    if type(Pcore.attackZombie) == "function" and not Pcore.TDDUPTraversalAssistNative_AttackZombie_v034 then
        Pcore.TDDUPTraversalAssistNative_AttackZombie_v034 = Pcore.attackZombie
        Pcore.attackZombie = function(npc, brain, zombie, zd)
            if cfg("deadTargetCleanupEnabled") == true and not zombieCombatTargetAlive(zombie) then
                clearCoreTargetBecauseDead(npc, brain, zombie, "attackZombie")
                return
            end
            local reason = combatObstacleBetweenCharacters(npc, zombie)
            if reason then
                clearCoreTargetBecauseBlocked(npc, brain, zombie, reason)
                local player = brain and brain.targetPlayer or activePlayer()
                if cfg("combatObstacleFollowAfterBlockEnabled") == true and player and Pcore.followPlayer then
                    safe("followPlayer-after-combat-obstacle", function() Pcore.followPlayer(npc, brain, player) end)
                end
                return
            end
            return Pcore.TDDUPTraversalAssistNative_AttackZombie_v034(npc, brain, zombie, zd)
        end
    end

    if type(Pcore.javaCombatTick) == "function" and not Pcore.TDDUPTraversalAssistNative_JavaCombatTick_v034 then
        Pcore.TDDUPTraversalAssistNative_JavaCombatTick_v034 = Pcore.javaCombatTick
        Pcore.javaCombatTick = function(npc, brain, zombie, weapon, zd)
            if cfg("deadTargetCleanupEnabled") == true and not zombieCombatTargetAlive(zombie) then
                clearCoreTargetBecauseDead(npc, brain, zombie, "javaCombatTick")
                return false, "traversal-dead-target-cleanup"
            end
            local reason = combatObstacleBetweenCharacters(npc, zombie)
            if reason then
                clearCoreTargetBecauseBlocked(npc, brain, zombie, reason)
                return false, "traversal-obstacle-combat-blocked:" .. tostring(reason)
            end
            return Pcore.TDDUPTraversalAssistNative_JavaCombatTick_v034(npc, brain, zombie, weapon, zd)
        end
    end

    if cfg("combatObstacleShouldSuppressHookEnabled") == true then
        if type(Pcore.shouldSuppressCombat) == "function" and not Pcore.TDDUPTraversalAssistNative_ShouldSuppressCombat_v034 then
            Pcore.TDDUPTraversalAssistNative_ShouldSuppressCombat_v034 = Pcore.shouldSuppressCombat
            Pcore.shouldSuppressCombat = function(npc, brain)
                if TA.state.blockedCombatUntilTick and TA.state.tick <= TA.state.blockedCombatUntilTick then
                    if npc and safeNpcTarget(npc) then return true end
                end
                return Pcore.TDDUPTraversalAssistNative_ShouldSuppressCombat_v034(npc, brain)
            end
        elseif type(Pcore.shouldSuppressCombat) ~= "function" then
            Pcore.shouldSuppressCombat = function(npc, _brain)
                return npc and safeNpcTarget(npc) and TA.state.blockedCombatUntilTick and TA.state.tick <= TA.state.blockedCombatUntilTick
            end
        end
    end

    if type(Pcore.javaCompanionAuthorityTick) == "function" and not Pcore.TDDUPTraversalAssistNative_JavaAuthority_v034 then
        Pcore.TDDUPTraversalAssistNative_JavaAuthority_v034 = Pcore.javaCompanionAuthorityTick
        Pcore.javaCompanionAuthorityTick = function(npc, brain, player, protectOverride)
            if protectOverride == false then
                return Pcore.TDDUPTraversalAssistNative_JavaAuthority_v034(npc, brain, player, false)
            end
            local heldTarget = brain and brain.targetZombie or nil
            if cfg("deadTargetCleanupEnabled") == true and heldTarget and not zombieCombatTargetAlive(heldTarget) then
                clearCoreTargetBecauseDead(npc, brain, heldTarget, "javaAuthority-held-target")
                return true, "traversal-dead-target-cleanup"
            end
            if heldTarget then
                local heldReason = combatObstacleBetweenCharacters(npc, heldTarget)
                if heldReason then
                    clearCoreTargetBecauseBlocked(npc, brain, heldTarget, heldReason)
                    return true, "traversal-obstacle-held-target-blocked:" .. tostring(heldReason)
                end
            end

            local zombie, reason = findNearbyBlockedObstacleThreat(npc, player)
            if zombie and reason then
                clearCoreTargetBecauseBlocked(npc, brain, zombie, reason)
                if cfg("combatObstacleFollowAfterBlockEnabled") == true and player and Pcore.followPlayer then
                    safe("followPlayer-authority-obstacle", function() Pcore.followPlayer(npc, brain, player) end)
                end
                return true, "traversal-obstacle-combat-blocked:" .. tostring(reason)
            end
            return Pcore.TDDUPTraversalAssistNative_JavaAuthority_v034(npc, brain, player, protectOverride)
        end
    end

    TA.state.combatObstacleGuardInstalled = true
    return true
end



local function cleanupDeadHeldCombatTarget(npc, brain)
    if cfg("deadTargetCleanupEnabled") ~= true then return false end
    if not brain then return false end
    local zombie = brain.targetZombie
    if zombie and not zombieCombatTargetAlive(zombie) then
        clearCoreTargetBecauseDead(npc, brain, zombie, "onTick-held-target")
        return true
    end
    return false
end


-- HF94: bounded, door-only local routing. Coalesce clear route segments;
-- never select a window/fence as an ordinary walking shortcut.
local nav = { leases = setmetatable({}, {__mode="k"}), retry = setmetatable({}, {__mode="k"}) }
local navDirs = {{1,0},{-1,0},{0,1},{0,-1}}
local function navQueue(npc)
    local ok, q = pcall(function() return ISTimedActionQueue.getTimedActionQueue(npc).queue end)
    if ok and type(q) == "table" then return q end
    return nil
end
local function navStop(npc)
    local l = nav.leases[npc]
    if not l then return end
    nav.leases[npc] = nil
    if not safeNpcTarget(npc) then return end
    local q = navQueue(npc)
    -- Do not clear another module's action queue or the controlled player's queue.
    if l.manual then
        if q and #q==0 then
            pcall(function() if type(TDDUPCompanionManualMove)=="function" then TDDUPCompanionManualMove(npc,0.0,0.0,false,false,true) end end)
            clearManualMovement(npc)
            pcall(function() if npc.setVariable then npc:setVariable("TDDUP_ManualMovement",false) end end)
        end
        return
    end
    if q and #q == 1 and q[1] == l.action then
        pcall(function() ISTimedActionQueue.clear(npc) end)
        cancelPathOnly(npc)
    end
end
TA.releaseLocalFollow = navStop
function TA.ownsLocalFollow(npc)
    local l = nav.leases[npc]
    local q = l and navQueue(npc)
    return l~=nil and q~=nil and ((l.manual and #q==0) or (not l.manual and q[1]==l.action))
end
-- HF94 R3: actual vehicle footprints, not bounding boxes or collision toggles.
-- The cache is reset per Follow evaluation; moving vehicles never leave stale tiles.
local function navVehicleContext(a)
    nav.vehicleTiles, nav.vehicles = {}, {}
    local x,y,z=a:getX(),a:getY(),a:getZ()
    if a.isVehicleIntersecting then return end
    local function add(v)
        if v and math.abs(v:getX()-x)<=24 and math.abs(v:getY()-y)<=24
            and math.abs(v:getZ()-z)<0.5 then nav.vehicles[#nav.vehicles+1]=v end
    end
    pcall(function()
        local list=getCell():getVehicles()
        local inspected = 0
        local maxVehicles = 96
        if list.iterator then
            local it=list:iterator()
            while it:hasNext() and inspected < maxVehicles do
                inspected = inspected + 1
                add(it:next())
            end
        elseif list.size and list.get then
            local count = math.min(list:size(), maxVehicles)
            for i=0,count-1 do
                inspected = inspected + 1
                add(list:get(i))
            end
        end
    end)
end
local function navVehicleBlocked(sq)
    if not sq then return false end
    local k=squareKey(sq)
    if nav.vehicleTiles[k]~=nil then return nav.vehicleTiles[k] end
    if sq.isVehicleIntersecting then
        local ok,hit=pcall(function() return sq:isVehicleIntersecting() end)
        if ok and type(hit)=="boolean" then nav.vehicleTiles[k]=hit; return hit end
    end
    local function intersects(v)
        if not v then return false end
        local ok,hit=pcall(function() return v:isIntersectingSquare(sq) end)
        if not ok then ok,hit=pcall(function() return v:isIntersectingSquare(sq:getX(),sq:getY(),sq:getZ()) end) end
        return ok and hit==true
    end
    local blocked=false
    local ok,v=pcall(function() return sq:getVehicleContainer() end)
    if ok and v then blocked=intersects(v) end
    if not blocked then
        for _,vehicle in ipairs(nav.vehicles) do
            if intersects(vehicle) then blocked=true; break end
        end
    end
    nav.vehicleTiles[k]=blocked
    return blocked
end
-- Detect only obstructions on the direct lane, so ordinary outdoor Follow stays native.
local function navVehicleLane(a,b)
    local x,y,z=a:getX(),a:getY(),a:getZ()
    local dx,dy=b:getX()-x,b:getY()-y
    local n=math.max(math.abs(dx),math.abs(dy))*2
    if n==0 then return false end
    local cell=getCell()
    local px,py=x,y
    for i=1,n do
        local nx,ny=math.floor(x+0.5+dx*i/n),math.floor(y+0.5+dy*i/n)
        if navVehicleBlocked(cell:getGridSquare(nx,ny,z)) then return true end
        if nx~=px and ny~=py and (navVehicleBlocked(cell:getGridSquare(nx,py,z)) or navVehicleBlocked(cell:getGridSquare(px,ny,z))) then return true end
        px,py=nx,ny
    end
    return false
end
local function navEdge(a,b)
    if not a or not b or not squareLooksUsable(b,false) or navVehicleBlocked(b) then return false end
    if getWindowBetween(a,b,true) or hasTallFenceBetween(a,b) or hasLowFenceBetween(a,b) then return false end
    local door = getDoorBetween(a,b)
    if door then
        if not isDoorOpen(door) then
            if isDoorLocked(door) then return false end
            return true, door
        end
        local ok,clear=pcall(function() return a:isBlockedTo(b)==false and b:isBlockedTo(a)==false end)
        return ok and clear==true
    end
    local core = TDDUPCompanionCore and TDDUPCompanionCore.Private
    if not core or not core.supportEdgeBlocked or core.supportEdgeBlocked(a,b) then return false end
    return true
end
-- Clear direct grid lane, including furniture squares and both diagonal corners.
local function navDirect(a,b)
    if not a or not b or a:getZ() ~= b:getZ() then return false end
    local x,y,z = a:getX(),a:getY(),a:getZ()
    local tx,ty = b:getX(),b:getY()
    local dx,dy = math.abs(tx-x),math.abs(ty-y)
    local sx,sy = tx>x and 1 or -1,ty>y and 1 or -1
    local err = dx-dy
    local cell = getCell()
    local function edge(u,v)
        local ok,door = navEdge(u,v)
        return ok and not door
    end
    while x~=tx or y~=ty do
        local e=2*err
        local nx,ny=x,y
        if e > -dy then err=err-dy; nx=x+sx end
        if e < dx then err=err+dx; ny=y+sy end
        local c=cell:getGridSquare(x,y,z)
        local n=cell:getGridSquare(nx,ny,z)
        if nx~=x and ny~=y then
            local xs,ys=cell:getGridSquare(nx,y,z),cell:getGridSquare(x,ny,z)
            if not edge(c,xs) or not edge(c,ys) or not edge(xs,n) or not edge(ys,n) then return false end
        elseif not edge(c,n) then return false end
        x,y=nx,ny
    end
    return true
end
local function navSameArea(a,b)
    local core=TDDUPCompanionCore and TDDUPCompanionCore.Private
    return core and core.supportSameCombatBuilding and core.supportSameCombatBuilding(a,b)==true
end
-- Reconstruct the bounded route, then coalesce contiguous clear movement.
-- A closed door is always a separate adjacent interaction; no window/fence shortcut.
local function navSegment(a,node)
    local path={}
    while node and node.parent do
        path[#path+1]=node
        node=node.parent
    end
    local first=path[#path]
    if not first then return nil end
    if first.door then return first.sq,first.door end
    local best=first.sq
    for i=#path-1,math.max(1,#path-5),-1 do
        local step=path[i]
        if step.door or not navDirect(a,step.sq) then break end
        best=step.sq
    end
    return best,nil
end
local function navPlan(a,b)
    local cell=getCell()
    local x,y,z=a:getX(),a:getY(),a:getZ()
    local tx,ty=b:getX(),b:getY()
    local queue, seen={{sq=a}}, {[squareKey(a)]=true}
    local head=1
    -- Hard cap the synchronous grid search. If a complex interior exceeds
    -- this budget, the caller yields to the normal PathFindBehavior2 Follow
    -- controller instead of monopolizing the game's main thread.
    local maxExpandedNodes = 192
    local maxQueuedNodes = 224
    while head<=#queue and head<=maxExpandedNodes do
        local node=queue[head]; head=head+1
        local s=node.sq
        local dx,dy=s:getX()-tx,s:getY()-ty
        if node.parent and dx*dx+dy*dy<=4 and navSameArea(s,b) and navDirect(s,b) then
            return navSegment(a,node)
        end
        for _,d in ipairs(navDirs) do
            local nx,ny=s:getX()+d[1],s:getY()+d[2]
            if math.abs(nx-x)<=12 and math.abs(ny-y)<=12 and #queue<maxQueuedNodes then
                local n=cell:getGridSquare(nx,ny,z)
                local k=n and squareKey(n)
                if k and not seen[k] then
                    local ok,door=navEdge(s,n)
                    if ok then
                        seen[k]=true
                        queue[#queue+1]={sq=n,parent=node,door=door}
                    end
                end
            end
        end
    end
    return nil
end
-- Match ordinary Follow's catch-up thresholds outdoors; preserve indoor pace.
local function navRun(player,d,outdoor)
    local running,sprinting,sneaking=false,false,false
    pcall(function() running=player:isRunning()==true end)
    pcall(function() sprinting=player:isSprinting()==true end)
    pcall(function() if player.isSneaking then sneaking=player:isSneaking()==true end end)
    if sneaking then return false end
    if not outdoor then return d>=5.5 or ((running or sprinting) and d>=3.5) end
    local defaults=TDDUPCompanionCore and TDDUPCompanionCore.DEFAULTS or {}
    local follow=tonumber(defaults.followDistance) or 2.7
    local run=tonumber(defaults.followRunDistance) or 3.4
    return d>run or (running and d>follow+0.35) or (sprinting and d>follow+0.25)
end
local function navPace(npc,player,d,outdoor)
    pcall(function() npc:setRunning(navRun(player,d,outdoor)) end)
    pcall(function() npc:setSprinting(false) end)
end
local function navSteer(npc,player,d,x,y)
    local p=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if not p or not p.applyAISteerToward or type(TDDUPCompanionManualMove)~="function" then return false end
    pcall(function() npc:setBlockMovement(false) end)
    local ok,result=pcall(p.applyAISteerToward,npc,x,y,navRun(player,d,true),false)
    return ok and result==true
end
local function navRemaining(npc,l)
    local x,y=npc:getX()-l.x,npc:getY()-l.y
    return math.sqrt(x*x+y*y)
end
function TA.updateLocalFollow(npc,brain,player)
    if not npc or not player or not safeNpcTarget(npc) or inVehicle(npc) or inVehicle(player) then
        if npc then navStop(npc) end
        return false
    end
    local a,b=squareOf(npc),squareOf(player)
    if not a or not b or a:getZ()~=b:getZ() then navStop(npc); return false end
    local d=distCharacters(npc,player)
    local interior=not squareIsOutside(a) or not squareIsOutside(b)
    if d<=14 then navVehicleContext(a) end
    local vehicleLane = d<=14 and navVehicleLane(a,b)
    local l=nav.leases[npc]
    local md=modData(npc)
    if md and (md.TDDUPTraversalDoorOwner==true or md.TDDUPTraversalAssistNativeBusy==true) then
        navStop(npc); return true
    end
    local core=TDDUPCompanionCore and TDDUPCompanionCore.state
    local now=tonumber(core and core.tick or TA.state.tick) or 0
    if md and now <= (tonumber(md.TDDUPTraversalPostFollowHoldUntilCoreTick) or -9999) then navStop(npc); return true end
    -- Explicit player crossing takes precedence over ordinary walking.
    local ev=TA.state.lastPlayerEvent
    if ev and (ev.kind=="window" or ev.kind=="tall-fence" or ev.kind=="low-fence" or ev.kind=="stairs")
        and TA.state.tick-(ev.tick or -9999)<= (tonumber(cfg("recentPlayerEventTicks")) or 160)
        and not spouseHasCrossedEventEdge(a,ev) then navStop(npc); return false end
    if d>14 or (not interior and not vehicleLane and (d>8 or navDirect(a,b))) then navStop(npc); return false end
    if d<=2.40 and navSameArea(a,b) and navDirect(a,b) then
        navStop(npc); clearManualMovement(npc)
        if brain then brain.lastAction="hf94-local-follow-hold" end
        return true
    end
    local q=navQueue(npc)
    if l then
        local remaining=navRemaining(npc,l)
        if remaining < l.best-0.12 then l.best=remaining; l.progress=now end
        local moved=math.abs(b:getX()-l.px)+math.abs(b:getY()-l.py)
        local stale=now-l.tick>=24 and moved>=5
        local owned=q and ((l.manual and #q==0) or (not l.manual and q[1]==l.action))
        local goal=getCell():getGridSquare(math.floor(l.x),math.floor(l.y),a:getZ())
        local blockedNow=not goal or navVehicleLane(a,goal) or (l.manual and not navDirect(a,goal))
        if owned and (not l.manual or remaining>0.60) and not blockedNow and now-l.progress<90 and now-l.tick<360 and not stale then
            if l.manual then
                if not interior and navSteer(npc,player,d,l.x,l.y) then
                    if brain then brain.lastAction="hf94-r4-vehicle-detour-steer" end
                    return true
                end
            else
                navPace(npc,player,d,not interior)
                if brain then brain.lastAction="hf94-local-follow-segment" end
                return true
            end
        end
        navStop(npc)
        -- Completed segments and moving targets can replan immediately. Back off
        -- only on a genuine stalled/failed action, not every completed tile.
        nav.retry[npc]=now+((remaining>0.85 and not stale) and 12 or 0)
        q=navQueue(npc)
    end
    -- A populated action queue belongs to its existing action owner. If the
    -- queue cannot be read, this helper has no proof that it owns movement and
    -- must yield rather than falsely reporting that it handled Follow.
    if not q then return false end
    if #q>0 then return true end
    clearManualMovement(npc)
    pcall(function()
        if npc.playerMoveDir then npc.playerMoveDir.x=0; npc.playerMoveDir.y=0 end
    end)
    if now<(nav.retry[npc] or -9999) then
        -- This door-only helper has no active route to own during backoff.
        -- Yield to the normal Follow controller instead of freezing the spouse
        -- in place for the entire retry window.
        return false
    end
    local step,door=navPlan(a,b)
    if not step then
        nav.retry[npc]=now+60
        if brain then brain.lastAction=vehicleLane and "hf94-vehicle-route-wait" or "hf94-local-follow-no-door-route" end
        return false
    end
    if door and not isDoorOpen(door) then
        attemptDoorOpen(npc,door,"hf94-route-door")
        nav.retry[npc]=now+12
        return true
    end
    if not interior and vehicleLane and not door and navDirect(a,step) then
        local x,y=step:getX()+0.5,step:getY()+0.5
        if navSteer(npc,player,d,x,y) then
            local l={manual=true,tick=now,progress=now,x=x,y=y,px=b:getX(),py=b:getY()}
            l.best=navRemaining(npc,l)
            nav.leases[npc]=l
            if brain then brain.lastAction="hf94-r4-vehicle-detour-steer" end
            return true
        end
    end
    if not ISPathFindAction or not ISTimedActionQueue then return false end
    local ok,action=pcall(function()
        local p=ISPathFindAction:pathToLocationF(npc,step:getX()+0.5,step:getY()+0.5,step:getZ())
        if not p then return nil end
        navPace(npc,player,d,not interior)
        ISTimedActionQueue.add(p)
        return p
    end)
    if ok and action then
        local x,y=step:getX()+0.5,step:getY()+0.5
        local l={action=action,tick=now,progress=now,x=x,y=y,px=b:getX(),py=b:getY()}
        l.best=navRemaining(npc,l)
        nav.leases[npc]=l
        if brain then brain.lastAction=vehicleLane and "hf94-vehicle-detour-issued" or "hf94-local-follow-issued" end
    else nav.retry[npc]=now+30 end
    return true
end

local function onTick()
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("traversal.OnTick.invoke", 1) end
    if cfg("enabled") ~= true then return end
    TA.state.tick = (TA.state.tick or 0) + 1
    installCombatObstacleGuard()

    local stride = tonumber(cfg("tickStride") or 3) or 3
    local player = activePlayer()
    if not player then return end
    updatePlayerHistory(player)

    local npc, brain = getCompanion()
    if not isValidCharacter(npc) or not safeNpcTarget(npc) or npc == player then return end
    if not shouldRunForOrder(npc, brain) then
        setDoorMovementOwner(npc, false, "order-not-follow")
        return
    end
    if perf and perf.Active then perf.Active("traversal.OnTick.followActive", 1) end
    if not TA.state.lastPlayerEvent or TA.state.lastPlayerEvent.kind ~= "door" then
        setDoorMovementOwner(npc, false, "no-active-door-event")
    end
    if inVehicle(player) or inVehicle(npc) then
        setDoorMovementOwner(npc, false, "blocked-or-vehicle")
        return
    end

    updateStuckTracker(npc)

    if cleanupDeadHeldCombatTarget(npc, brain) then return end

    if yieldTraversalForImmediateThreat(npc, brain, player, "pre-door-event") then return end

    if tryDoorExitFollowReacquire(npc, brain, player) then return end

    if enforceActiveCombatObstacleGuard(npc, brain, player) then return end

    if completePendingWindowOpen() then return end
    if completePendingTallFence() then return end

    if (TA.state.tick % stride) ~= 0 then return end
    if isTraversalState(npc) then
        -- Keep the follow controller from pushing against the native climb/window state.
        clearManualMovement(npc)
        markCoreTraversal(npc, "native-state", squareOf(npc))
        recoverStaleTraversalState(npc)
        return
    end
    if recoverLingeringVisualCrouchIfStale(npc) then return end
    TA.state.traversalStateSqKey = nil
    TA.state.traversalStateSinceTick = nil
    clearCoreTraversal(npc)

    if TA.state.tick - (TA.state.lastAttemptTick or -9999) < (tonumber(cfg("attemptCooldownTicks") or 36) or 36) then
        tryOutdoorRescue(npc, player, "cooldown-rescue-check")
        return
    end

    -- Stairs are handled by vanilla pathing; we only refresh the path when z-levels diverge.
    local pSq = squareOf(player)
    local nSq = squareOf(npc)
    if pSq and nSq and pSq:getZ() ~= nSq:getZ() and cfg("stairsPathRefreshEnabled") == true then
        tryPathTo(npc, pSq, "stairs-or-z-level-follow", false)
    end

    if applyRecentPlayerEvent(npc, brain, player, TA.state.lastPlayerEvent) then return end
    if TA.ownsLocalFollow(npc) then return end
    if (not squareIsOutside(squareOf(npc)) or not squareIsOutside(squareOf(player)))
        and distCharacters(npc,player)<=14 and squareOf(npc) and squareOf(player)
        and squareOf(npc):getZ()==squareOf(player):getZ() then return end
    if tryImmediateObstacleBetweenNpcAndPlayer(npc, player) then return end
    tryOutdoorRescue(npc, player, "tick-rescue-check")
end

Events.OnTick.Add(onTick)
if cfg("loadBannerEnabled") == true or cfg("debug") == true then
    print((TA.TAG or "[TDDUP NativeTraversal]") .. " loaded " .. tostring(TA.VERSION) .. " native traversal, finished quiet release b421VisionCompat=true directCalculateVisionBlocked=false")
end

print("[TDDUP HF13] support combat traversal integration active protectOverrideForwarded=true supportStructuralGateAuthoritative=true supportDoubleLOSBlock=false")

print("[TDDUP HF94 Navigation] coalesced door-only segments; progress watchdog; gap-aware pace")
