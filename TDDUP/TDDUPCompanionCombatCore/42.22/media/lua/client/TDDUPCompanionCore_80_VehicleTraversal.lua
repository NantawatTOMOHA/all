-- vehicle passenger bridge and fence stuck rescue
-- v28bx: follow-only vehicle bridge, post-exit crouch reset, RV-safe fence-stuck guard, render world-attach helper
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private

-- v28bl guard: VehicleTraversal was calling helper aliases that older
-- helper modules did not actually export. Define local safe fallbacks here
-- so the OnTick bridge cannot create an error storm if optional helpers are absent.
local function TDDUP_v28bl_getCharacterVehicleSafe(character)
    if character == nil then return nil end
    local vehicle = nil

    pcall(function()
        if character.getVehicle then
            vehicle = character:getVehicle()
        end
    end)
    if vehicle ~= nil then return vehicle end

    pcall(function()
        if character.getCurrentVehicle then
            vehicle = character:getCurrentVehicle()
        end
    end)
    if vehicle ~= nil then return vehicle end

    pcall(function()
        if character.isInVehicle and character:isInVehicle() and character.getVehicle then
            vehicle = character:getVehicle()
        end
    end)

    return vehicle
end

if type(P.getCharacterVehicleSafe) ~= "function" then
    function P.getCharacterVehicleSafe(character)
        return TDDUP_v28bl_getCharacterVehicleSafe(character)
    end
end

if type(P.clearActionQueueForNPC) ~= "function" then
    function P.clearActionQueueForNPC(npc)
        if npc == nil then return end
        pcall(function()
            if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end
        end)
        pcall(function()
            if npc.getCharacterActions and npc:getCharacterActions() then
                npc:getCharacterActions():clear()
            end
        end)
        pcall(function()
            if npc.StopAllActionQueue then npc:StopAllActionQueue() end
        end)
    end
end

if type(P.clearHeldAttackState) ~= "function" then
    function P.clearHeldAttackState(npc)
        if npc == nil then return end
        pcall(function() npc:setVariable("TDDUP_HeldAttack", false) end)
        pcall(function() npc:setVariable("TDDUP_AttackHold", false) end)
    end
end

if type(P.applyAISteerToward) ~= "function" then
    function P.applyAISteerToward()
        return false
    end
end

-- v28bt: RV/interior teleports can put the player/spouse in map_distanciado
-- coordinates while Project RV Interior is performing its own transition.  Core
-- stuck-rescue must not relocate or square-search during that transition.
local function TDDUP_v28bt_xyz(character)
    local x, y, z = nil, nil, nil
    pcall(function()
        if character and character.getX then x = tonumber(character:getX()) end
        if character and character.getY then y = tonumber(character:getY()) end
        if character and character.getZ then z = tonumber(character:getZ()) end
    end)
    return x, y, z or 0
end

local function TDDUP_v28bt_isRVInteriorCoordinate(character)
    local x, y = TDDUP_v28bt_xyz(character)
    -- Project RV Interior's own B42 client code treats x > 22500 and y > 12000
    -- as "inside RV".  Keep this generic so we do not require the mod's globals.
    return x ~= nil and y ~= nil and x > 22500 and y > 12000
end

function TDDUPCompanionCore.isRVInteriorContext(player, npc)
    if TDDUP_v28bt_isRVInteriorCoordinate(player) or TDDUP_v28bt_isRVInteriorCoordinate(npc) then
        return true
    end

    local rvActive = false
    pcall(function()
        if ModData and ModData.getOrCreate and player and player.getModData then
            local md = player:getModData()
            local pid = md and md.projectRV_playerId
            if pid then
                local rv = ModData.getOrCreate("modPROJECTRVInterior")
                if rv and rv.Players and rv.Players[pid] and rv.Players[pid].ActualRoom ~= nil then
                    rvActive = true
                end
            end
        end
    end)
    return rvActive == true
end

local function TDDUP_v28bt_squareUsable(sq)
    if not sq then return false end
    local blocked = false
    pcall(function()
        if sq.isSolid and sq:isSolid() then blocked = true end
        if sq.isSolidTrans and sq:isSolidTrans() then blocked = true end
    end)
    return blocked ~= true
end

if type(TDDUPCompanionCore.findUsableSquareNear) ~= "function" then
    function TDDUPCompanionCore.findUsableSquareNear(x, y, z, radius)
        x = math.floor(tonumber(x or 0) or 0)
        y = math.floor(tonumber(y or 0) or 0)
        z = math.floor(tonumber(z or 0) or 0)
        radius = math.floor(tonumber(radius or 3) or 3)
        if radius < 0 then radius = 0 end
        if radius > 8 then radius = 8 end

        local cell = getCell and getCell() or nil
        if not cell then return nil end

        for r = 0, radius do
            for dx = -r, r do
                for dy = -r, r do
                    if math.abs(dx) == r or math.abs(dy) == r then
                        local sq = nil
                        pcall(function() sq = cell:getGridSquare(x + dx, y + dy, z) end)
                        if TDDUP_v28bt_squareUsable(sq) then
                            return sq, (x + dx) + 0.5, (y + dy) + 0.5, z
                        end
                    end
                end
            end
        end

        return nil
    end
end


-- v28bx: Build 42/RV map-space can accept x/y relocation while leaving a non-active IsoPlayer
-- out of the cell moving-object lists used for rendering/processing.  Keep this helper local and
-- exposed so Bring/auto-tether can reattach the existing spouse shell without spawning clones.
local function TDDUP_v28bx_attachMovingObjectToWorld(npc, sq, reason)
    if not npc then return false, "missing_npc" end
    local okAny = false
    local cell = nil
    pcall(function() if npc.getCell then cell = npc:getCell() end end)
    if not cell then pcall(function() if getCell then cell = getCell() end end) end

    pcall(function()
        if cell and cell.getRemoveList and cell:getRemoveList() then
            cell:getRemoveList():remove(npc)
        end
    end)
    pcall(function()
        if cell and cell.addMovingObject then
            cell:addMovingObject(npc)
            okAny = true
        end
    end)
    pcall(function()
        if cell and cell.getObjectList and cell.getAddList then
            local objects = cell:getObjectList()
            local adds = cell:getAddList()
            local inObjects = objects and objects:contains(npc)
            local inAdds = adds and adds:contains(npc)
            if adds and not inObjects and not inAdds then
                adds:add(npc)
                okAny = true
            end
        end
    end)
    pcall(function()
        if cell and cell.addToProcessIsoObject then
            cell:addToProcessIsoObject(npc)
            okAny = true
        end
    end)

    if sq then
        pcall(function()
            if sq.AddMovingObject then sq:AddMovingObject(npc); okAny = true end
        end)
        pcall(function()
            if sq.getMovingObjects and sq:getMovingObjects() and not sq:getMovingObjects():contains(npc) then
                sq:getMovingObjects():add(npc)
                okAny = true
            end
        end)
    end

    pcall(function() if npc.addToWorld then npc:addToWorld(); okAny = true end end)
    pcall(function() if npc.ensureOnTile then npc:ensureOnTile() end end)
    pcall(function() if npc.setMovingSquareNow then npc:setMovingSquareNow() end end)
    pcall(function() if npc.updateLightInfo then npc:updateLightInfo() end end)
    pcall(function() if npc.resetModelNextFrame then npc:resetModelNextFrame() end end)
    pcall(function() if npc.resetModel then npc:resetModel() end end)

    local md = nil
    pcall(function() if npc.getModData then md = npc:getModData() end end)
    if md then
        md.TDDUP_LastWorldAttachReason = tostring(reason or "unknown")
        md.TDDUP_LastWorldAttachTick = tostring(TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick or 0)
    end

    return okAny == true, okAny and "attached" or "attach_attempted"
end

function TDDUPCompanionCore.attachNpcToWorldForRender(npc, sq, reason)
    return TDDUP_v28bx_attachMovingObjectToWorld(npc, sq, reason)
end

function TDDUPCompanionCore.npcWorldAttachStatus(npc, sq)
    local status = { inObjects = false, inAdds = false, inRemove = false, inSquareMoving = false, hasSquare = false }
    if not npc then return status end
    local cell = nil
    pcall(function() if npc.getCell then cell = npc:getCell() end end)
    if not cell then pcall(function() if getCell then cell = getCell() end end) end
    pcall(function()
        if cell and cell.getObjectList and cell:getObjectList() then
            status.inObjects = cell:getObjectList():contains(npc) == true
        end
    end)
    pcall(function()
        if cell and cell.getAddList and cell:getAddList() then
            status.inAdds = cell:getAddList():contains(npc) == true
        end
    end)
    pcall(function()
        if cell and cell.getRemoveList and cell:getRemoveList() then
            status.inRemove = cell:getRemoveList():contains(npc) == true
        end
    end)
    pcall(function()
        if not sq and npc.getSquare then sq = npc:getSquare() end
    end)
    pcall(function()
        if not sq and npc.getCurrentSquare then sq = npc:getCurrentSquare() end
    end)
    status.hasSquare = sq ~= nil
    pcall(function()
        if sq and sq.getMovingObjects and sq:getMovingObjects() then
            status.inSquareMoving = sq:getMovingObjects():contains(npc) == true
        end
    end)
    return status
end


if type(TDDUPCompanionCore.placeNpcOnSquareSoft) ~= "function" then
    function TDDUPCompanionCore.placeNpcOnSquareSoft(npc, sq, x, y, z)
        if not npc or not sq then return false end
        local ok = pcall(function()
            x = tonumber(x) or (sq:getX() + 0.5)
            y = tonumber(y) or (sq:getY() + 0.5)
            z = tonumber(z) or sq:getZ() or 0
            if npc.removeFromSquare then npc:removeFromSquare() end
            if npc.setX then npc:setX(x) end
            if npc.setY then npc:setY(y) end
            if npc.setZ then npc:setZ(z) end
            if npc.setLx then npc:setLx(x) end
            if npc.setLy then npc:setLy(y) end
            if npc.setLz then npc:setLz(z) end
            if sq.AddMovingObject then sq:AddMovingObject(npc) end
            if npc.setCurrent then npc:setCurrent(sq) end
            if npc.setSquare then npc:setSquare(sq) end
            if npc.setCurrentSquare then npc:setCurrentSquare(sq) end
            if npc.setCurrentSquareFromPosition then npc:setCurrentSquareFromPosition(x, y, z) end
            TDDUP_v28bx_attachMovingObjectToWorld(npc, sq, "placeNpcOnSquareSoft")
            if npc.ensureOnTile then npc:ensureOnTile() end
        end)
        return ok == true
    end
end


-- v28bq: vehicle assist is an extension of Follow only.
-- Relax/Guard/Stay must not be interrupted just because the player enters a car.
local function TDDUP_v28bq_orderText(brain)
    if not brain then return "" end
    return string.lower(tostring(brain.order or brain.requestedOrder or brain.state or ""))
end

function TDDUPCompanionCore.isVehicleBridgeFollowOrder(brain)
    return TDDUP_v28bq_orderText(brain) == "follow"
end

function TDDUPCompanionCore.resetNpcPostVehicleStance(npc, reason)
    if not npc then return false end

    -- Build 42 can leave IsoPlayer shells visually crouched/sneaking after direct
    -- vehicle placement/exit. Reset only movement/stance flags; do not touch
    -- clothing, visuals, combat ownership, order, or animation experiments.
    pcall(function() if npc.setSneaking then npc:setSneaking(false) end end)
    pcall(function() if npc.setSprinting then npc:setSprinting(false) end end)
    pcall(function() if npc.setRunning then npc:setRunning(false) end end)
    pcall(function() if npc.setSneakLimpSpeedScale then npc:setSneakLimpSpeedScale(1.0) end end)

    pcall(function() npc:setVariable("sneaking", false) end)
    pcall(function() npc:setVariable("Sneaking", false) end)
    pcall(function() npc:setVariable("isSneaking", false) end)
    pcall(function() npc:setVariable("nearWallCrouching", false) end)
    pcall(function() npc:setVariable("crouching", false) end)
    pcall(function() npc:setVariable("Crouching", false) end)
    pcall(function() npc:setVariable("isCrouching", false) end)
    pcall(function() npc:setVariable("bCrawling", false) end)
    pcall(function() npc:setVariable("IsCrawling", false) end)
    pcall(function() npc:setVariable("VehiclePassenger", false) end)

    pcall(function() npc:PlayAnim("Idle") end)

    local md = nil
    pcall(function() md = npc:getModData() end)
    if md then
        md.TDDUP_LastVehicleStanceResetReason = tostring(reason or "unknown")
        md.TDDUP_LastVehicleStanceResetTick = tostring(TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick or 0)
    end

    return true
end

print("[TDDUP VehicleTraversal] loaded v28bx-hf61-seat-door-close getCharacterVehicleSafe=true followOnly=true directEnterExit=true seatDoorClose=true secondaryDoorClose=true exitCrouchReset=true rvInteriorSafe=true renderWorldAttach=true")


function TDDUPCompanionCore.vehicleSeatSafe(vehicle, character)
    local seat = -1
    pcall(function()
        if vehicle and vehicle.getSeat then seat = vehicle:getSeat(character) end
    end)
    return tonumber(seat or -1) or -1
end

function TDDUPCompanionCore.vehicleMaxPassengersSafe(vehicle)
    local maxPassengers = 0
    pcall(function()
        if vehicle and vehicle.getMaxPassengers then maxPassengers = vehicle:getMaxPassengers() end
    end)
    return tonumber(maxPassengers or 0) or 0
end

function TDDUPCompanionCore.vehicleSeatUsableForFollower(vehicle, npc, seat)
    if not vehicle or not npc or seat == nil or seat < 0 then return false end
    local ok = true

    pcall(function()
        if vehicle.isSeatInstalled and not vehicle:isSeatInstalled(seat) then ok = false end
    end)
    pcall(function()
        if vehicle.isSeatOccupied and vehicle:isSeatOccupied(seat) then ok = false end
    end)
    pcall(function()
        if ok and vehicle.isEnterBlocked and vehicle:isEnterBlocked(npc, seat) then ok = false end
    end)

    return ok == true
end

-- HF92: per-actor saved hold; applies to both normal and reciprocal Follow.
function TDDUPCompanionCore.vehicleBoardHold(actor, value)
    if not actor then return false end
    local ok, result = pcall(function()
        local md = actor:getModData()
        if value ~= nil then md.TDDUP_HF92VehicleHold = value == true and true or nil end
        return md.TDDUP_HF92VehicleHold == true
    end)
    return ok and result == true
end

function TDDUPCompanionCore.vehicleExitClear(vehicle, actor, seat)
    if not vehicle or not actor or not seat or seat < 0 then return false end
    local ok, blocked = pcall(function() return vehicle:isExitBlocked(actor, seat) end)
    return ok and blocked == false
end

function TDDUPCompanionCore.vehicleStoppedVerified(vehicle)
    local ok, stopped = pcall(function() return vehicle:isStopped() end)
    return ok and stopped == true
end

function TDDUPCompanionCore.chooseFollowerSeat(vehicle, npc, player)
    if not vehicle then return -1 end
    local maxPassengers = TDDUPCompanionCore.vehicleMaxPassengersSafe(vehicle)
    if maxPassengers <= 0 then return -1 end

    local playerSeat = TDDUPCompanionCore.vehicleSeatSafe(vehicle, player)

    -- Preserve an escape seat when the controlled actor's own door is blocked.
    if TDDUPCompanionCore.vehicleBoardHold(npc) then return -1 end
    if playerSeat >= 0 and not TDDUPCompanionCore.vehicleExitClear(vehicle, player, playerSeat) then
        return -1
    end

    -- Prefer passenger seats. Never take the driver seat from the player.
    for seat = 1, maxPassengers - 1 do
        if seat ~= playerSeat and TDDUPCompanionCore.vehicleSeatUsableForFollower(vehicle, npc, seat) then
            return seat
        end
    end

    -- Last resort only for non-driving edge cases.
    if playerSeat ~= 0 and TDDUPCompanionCore.vehicleSeatUsableForFollower(vehicle, npc, 0) then
        return 0
    end

    return -1
end

function TDDUPCompanionCore.vehicleDistanceToCharacter(vehicle, character)
    local d = 999999
    pcall(function()
        if vehicle and character and vehicle.DistTo then d = vehicle:DistTo(character) end
    end)
    if d == 999999 and vehicle and character and vehicle.getX then
        d = P.dist2(vehicle, character)
    end
    return tonumber(d or 999999) or 999999
end

function TDDUPCompanionCore.tryPathToVehicleSeat(npc, vehicle, seat)
    if not npc or not vehicle or seat == nil or seat < 0 then return false end

    local okAction = false
    if TDDUPCompanionCore.state.usePathActions and ISPathFindAction and ISTimedActionQueue then
        okAction = pcall(function()
            ISTimedActionQueue.clear(npc)
            ISTimedActionQueue.add(ISPathFindAction:pathToVehicleSeat(npc, vehicle, seat))
        end)
        if okAction then
            P.once("vehicle_path_action_ok", "ISPathFindAction:pathToVehicleSeat accepted the IsoPlayer NPC.")
            return true
        end
    end

    local okDirect = pcall(function()
        if npc.getPathFindBehavior2 and npc:getPathFindBehavior2() then
            npc:getPathFindBehavior2():pathToVehicleSeat(vehicle, seat)
        end
    end)
    if okDirect then
        P.once("vehicle_path_direct_ok", "pathToVehicleSeat accepted through PathFindBehavior2.")
        return true
    end

    return false
end

function TDDUPCompanionCore.safeClearVehicleTimedActions(npc)
    if not npc then return end
    pcall(function() if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end end)
    pcall(function()
        if npc.getCharacterActions and npc:getCharacterActions() then
            npc:getCharacterActions():clear()
        end
    end)
    pcall(function()
        if npc.StopAllActionQueue then npc:StopAllActionQueue() end
    end)
end

local function closeFollowerDoorPart(vehicle, part, reason)
    if not vehicle or not part then return false, "no_part" end
    local door = nil
    pcall(function() if part.getDoor then door = part:getDoor() end end)
    if not door then return false, "no_door" end

    local isOpen = false
    pcall(function() if door.isOpen then isOpen = door:isOpen() == true end end)
    if not isOpen then return true, "already_closed" end

    local okClose = pcall(function() door:setOpen(false) end)
    if not okClose then return false, "set_open_failed" end

    -- Mirror vanilla vehicle door replication.  Direct spouse vehicle traversal
    -- intentionally skips ISOpen/ISCloseVehicleDoor timed actions, so it must
    -- explicitly transmit the resulting door state itself.
    pcall(function() if vehicle.transmitPartDoor then vehicle:transmitPartDoor(part) end end)
    return true, "closed"
end

function TDDUPCompanionCore.closeFollowerVehicleSeatDoors(vehicle, seat, reason)
    if not vehicle or seat == nil or seat < 0 then return false end
    local changed = false
    local seen = {}
    local parts = {}

    local function addPart(part)
        if not part then return end
        local key = tostring(part)
        pcall(function() if part.getId then key = tostring(part:getId()) end end)
        if seen[key] ~= true then
            seen[key] = true
            parts[#parts + 1] = part
        end
    end

    local primary = nil
    pcall(function() if vehicle.getPassengerDoor then primary = vehicle:getPassengerDoor(seat) end end)
    addPart(primary)

    local secondary = nil
    pcall(function() if vehicle.getPassengerDoor2 then secondary = vehicle:getPassengerDoor2(seat) end end)
    addPart(secondary)

    for _, part in ipairs(parts) do
        local ok, why = closeFollowerDoorPart(vehicle, part, reason)
        if ok and why == "closed" then changed = true end
    end

    if changed and P and P.log then
        P.log("Vehicle bridge closed spouse seat door seat=" .. tostring(seat)
            .. " reason=" .. tostring(reason or "direct-traversal"))
    end
    return changed
end

function TDDUPCompanionCore.directEnterVehicle(npc, brain, vehicle, seat)
    if not npc or not vehicle or seat == nil or seat < 0 then return false end
    if TDDUPCompanionCore.vehicleBoardHold(npc) then return false end
    if not TDDUPCompanionCore.vehicleSeatUsableForFollower(vehicle, npc, seat) then return false end

    TDDUPCompanionCore.state.pendingHit = nil
    TDDUPCompanionCore.state.attackHoldUntil = -9999
    P.clearHeldAttackState(npc)
    P.clearAIControls(npc)
    P.clearActionQueueForNPC(npc)
    TDDUPCompanionCore.safeClearVehicleTimedActions(npc)
    TDDUPCompanionCore.resetNpcPostVehicleStance(npc, "before-enter-vehicle")

    local currentVehicle = P.getCharacterVehicleSafe(npc)
    if currentVehicle and currentVehicle ~= vehicle then
        -- Guarded cleanup only; do not queue vanilla exit actions for the spouse shell.
        local oldSeat = TDDUPCompanionCore.vehicleSeatSafe(currentVehicle, npc)
        pcall(function() currentVehicle:exit(npc) end)
        if oldSeat and oldSeat >= 0 then
            TDDUPCompanionCore.closeFollowerVehicleSeatDoors(currentVehicle, oldSeat, "switch-vehicle-exit")
        end
    end

    local okEnter, result = pcall(function() return vehicle:enter(seat, npc) end)
    if not okEnter or result == false then return false end

    pcall(function() vehicle:setCharacterPosition(npc, seat, "inside") end)
    pcall(function() vehicle:transmitCharacterPosition(seat, "inside") end)
    TDDUPCompanionCore.closeFollowerVehicleSeatDoors(vehicle, seat, "direct-enter")
    pcall(function() vehicle:playPassengerAnim(seat, "idle") end)
    pcall(function() npc:setCollidable(false) end)
    pcall(function() npc:setVariable("TDDUP_InFollowerVehicle", true) end)
    pcall(function() npc:setVariable("TDDUP_VehicleSeat", tostring(seat)) end)
    -- Do not trigger vanilla OnEnterVehicle for this shell; 10h showed vanilla
    -- vehicle timed actions can later receive nil seat/character state.
    TDDUPCompanionCore.safeClearVehicleTimedActions(npc)

    TDDUPCompanionCore.state.followerVehicleSeat = seat
    if brain then
        brain.targetZombie = nil
        brain.currentTask = nil
        brain.relaxStatus = "in-vehicle"
        brain.lastAction = "entered-player-vehicle-seat-" .. tostring(seat)
    end
    return true
end

function TDDUPCompanionCore.placeNpcNearPlayerAfterVehicle(npc, player)
    if not npc or not player then return false end
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local cell = getWorld() and getWorld():getCell() or nil
    local candidates = {
        { px + 1, py, pz }, { px - 1, py, pz }, { px, py + 1, pz }, { px, py - 1, pz },
        { px + 1, py + 1, pz }, { px - 1, py - 1, pz },
    }
    for _, c in ipairs(candidates) do
        local sq = nil
        pcall(function() if cell then sq = cell:getGridSquare(math.floor(c[1]), math.floor(c[2]), math.floor(c[3])) end end)
        if sq then
            local ok = pcall(function()
                if npc.setX then npc:setX(c[1]) end
                if npc.setY then npc:setY(c[2]) end
                if npc.setZ then npc:setZ(c[3]) end
                if npc.setLx then npc:setLx(c[1]) end
                if npc.setLy then npc:setLy(c[2]) end
                if npc.setLz then npc:setLz(c[3]) end
                if npc.setCurrent then npc:setCurrent(sq) end
                if npc.setSquare then npc:setSquare(sq) end
                if npc.setCurrentSquare then npc:setCurrentSquare(sq) end
                if npc.setCurrentSquareFromPosition then npc:setCurrentSquareFromPosition(c[1], c[2], c[3]) end
                if npc.setNoClip then npc:setNoClip(false) end
                if npc.setCollidable then npc:setCollidable(true) end
                if npc.setSceneCulled then npc:setSceneCulled(false) end
                if npc.setAlphaAndTarget then npc:setAlphaAndTarget(1.0) end
                if npc.setAlpha then npc:setAlpha(1.0) end
                if npc.setTargetAlpha then npc:setTargetAlpha(1.0) end
                if npc.setVariable then
                    npc:setVariable("TDDUP_RenderHidden", false)
                    npc:setVariable("TDDUP_CorpseProxyHiddenBody", false)
                    npc:setVariable("TDDUP_InFollowerVehicle", false)
                end
                if npc.ensureOnTile then npc:ensureOnTile() end
                if npc.setMovingSquareNow then npc:setMovingSquareNow() end
                if npc.updateLightInfo then npc:updateLightInfo() end
                if npc.resetModelNextFrame then npc:resetModelNextFrame() end
                if npc.resetModel then npc:resetModel() end
            end)
            if ok then return true end
        end
    end
    return false
end

function TDDUPCompanionCore.directExitVehicle(npc, brain, vehicle, reason)
    if not npc or not vehicle then return false end
    if not TDDUPCompanionCore.vehicleStoppedVerified(vehicle) then return false end
    local exitSeat = TDDUPCompanionCore.vehicleSeatSafe(vehicle, npc)
    if not TDDUPCompanionCore.vehicleExitClear(vehicle, npc, exitSeat) then return false end

    TDDUPCompanionCore.safeClearVehicleTimedActions(npc)
    P.clearHeldAttackState(npc)
    P.clearAIControls(npc)
    TDDUPCompanionCore.resetNpcPostVehicleStance(npc, "before-exit-vehicle:" .. tostring(reason))

    local seat = TDDUPCompanionCore.vehicleSeatSafe(vehicle, npc)
    local okExit = false
    if seat and seat >= 0 then
        local okCall, result = pcall(function() return vehicle:exit(npc) end)
        local checkOK, vacant = pcall(function()
            local current = vehicle:getSeat(npc)
            return type(current)=="number" and current<0 and npc:getVehicle()==nil
        end)
        okExit = okCall == true and result ~= false and checkOK and vacant==true
        if not okExit then return false end
        pcall(function() vehicle:setCharacterPosition(npc, seat, "outside") end)
        pcall(function() vehicle:transmitCharacterPosition(seat, "outside") end)
        TDDUPCompanionCore.closeFollowerVehicleSeatDoors(vehicle, seat, "direct-exit")
    end

    if not okExit then return false end

    TDDUPCompanionCore.resetNpcPostVehicleStance(npc, "after-exit-vehicle:" .. tostring(reason))
    pcall(function() npc:PlayAnim("Idle") end)
    pcall(function() npc:setCollidable(true) end)
    pcall(function() npc:setVariable("TDDUP_InFollowerVehicle", false) end)
    pcall(function() npc:setVariable("TDDUP_VehicleSeat", "") end)
    -- Do not trigger vanilla OnExitVehicle; avoid ISExitVehicle.stop nil-seat path.
    TDDUPCompanionCore.safeClearVehicleTimedActions(npc)

    TDDUPCompanionCore.state.followerVehicleSeat = -1

    if brain then
        brain.relaxStatus = "exited-vehicle"
        brain.lastAction = "exited-vehicle:" .. tostring(reason)
    end
    return true
end

-- Manual command target must be the inactive bonded adult (resolved by UI).
function TDDUPCompanionCore.vehicleCommand(actor, player, command)
    local C = TDDUPCompanionCore
    if not actor or not player or actor == player then return false, "No inactive spouse." end
    local vehicle = P.getCharacterVehicleSafe(actor)
    local pv = P.getCharacterVehicleSafe(player)
    if command == "vehicle_board" then
        if not pv then return false, "Enter a vehicle first." end
        C.vehicleBoardHold(actor, false)
        return true, "Boarding enabled; use Follow if needed."
    end
    if not vehicle or vehicle ~= pv then return false, "Spouse is not in your vehicle." end
    if not C.vehicleStoppedVerified(vehicle) then return false, "Stop the vehicle first." end
    local old = C.vehicleSeatSafe(vehicle, actor)
    local playerSeat = C.vehicleSeatSafe(vehicle, player)
    if old < 0 or playerSeat < 0 then return false, "Seat state unavailable." end
    local function changeSeat(requireExit)
        for seat = (requireExit and 0 or 1), C.vehicleMaxPassengersSafe(vehicle) - 1 do
            if seat ~= old and seat ~= playerSeat then
                local ok, free = pcall(function()
                    return vehicle:isSeatInstalled(seat) and not vehicle:isSeatOccupied(seat)
                end)
                if ok and free == true and (not requireExit or C.vehicleExitClear(vehicle, actor, seat)) then
                    local moved = pcall(function() vehicle:switchSeat(actor, seat) end)
                    if moved and C.vehicleSeatSafe(vehicle, actor) == seat then
                        pcall(function() vehicle:setCharacterPosition(actor, seat, "inside") end)
                        pcall(function() actor:setVariable("TDDUP_VehicleSeat", tostring(seat)) end)
                        return true
                    end
                end
            end
        end
        return false
    end
    if command == "vehicle_switch" then
        if changeSeat(false) then return true, "Seat changed." end
        return false, "No free passenger seat."
    end
    if command ~= "vehicle_exit" then return false, "Unknown vehicle order." end
    local priorHold = C.vehicleBoardHold(actor)
    C.vehicleBoardHold(actor, true)
    if not C.vehicleExitClear(vehicle, actor, old) then changeSeat(true) end
    if C.directExitVehicle(actor, nil, vehicle, "HF92-manual-exit") then
        print("[TDDUP HF92 Vehicle] manual exit verified; boarding held")
        return true, "Spouse exited. Boarding paused."
    end
    C.vehicleBoardHold(actor, priorHold)
    return false, "All tested exits blocked. Try another seat or clear the obstruction."
end

function TDDUPCompanionCore.updateVehicleBridge(npc, brain, player)
    if not TDDUPCompanionCore.state.vehicleBridgeEnabled then return false end
    if not npc or not brain or not player then return false end

    local playerVehicle = P.getCharacterVehicleSafe(player)
    local npcVehicle = P.getCharacterVehicleSafe(npc)
    local vehicleFollowOrder = TDDUPCompanionCore.isVehicleBridgeFollowOrder(brain)
    if TDDUPCompanionCore.vehicleBoardHold(npc) then
        if playerVehicle then
            P.clearAIControls(npc)
            brain.lastAction = "HF92-vehicle-board-hold"
            return true
        elseif not npcVehicle then
            TDDUPCompanionCore.vehicleBoardHold(npc, false)
        end
    end

    if not vehicleFollowOrder then
        -- Do not let player vehicle entry steal Relax/Guard/Stay. If a stale
        -- vehicle shell from an earlier Follow session remains after the player
        -- has left the vehicle, perform a guarded cleanup exit; otherwise leave
        -- the active order untouched and let the normal Relax/Guard/Stay code run.
        if npcVehicle and not playerVehicle then
            if (TDDUPCompanionCore.state.tick or 0) - (TDDUPCompanionCore.state.lastVehicleExitAttemptTick or -9999) >= 60 then
                TDDUPCompanionCore.state.lastVehicleExitAttemptTick = TDDUPCompanionCore.state.tick or 0
                TDDUPCompanionCore.directExitVehicle(npc, brain, npcVehicle, "non-follow-order-stale-passenger-cleanup")
            end
            return true
        end

        TDDUPCompanionCore.state.followerVehicleSeat = -1
        pcall(function() npc:setVariable("TDDUP_InFollowerVehicle", false) end)
        pcall(function() npc:setVariable("TDDUP_VehicleSeat", "") end)
        return false
    end

    if playerVehicle then
        TDDUPCompanionCore.state.pendingHit = nil
        TDDUPCompanionCore.state.attackHoldUntil = -9999
        P.clearHeldAttackState(npc)
        P.clearAIControls(npc)
        brain.targetZombie = nil
        brain.currentTask = nil

        if npcVehicle == playerVehicle then
            local seat = TDDUPCompanionCore.vehicleSeatSafe(playerVehicle, npc)
            TDDUPCompanionCore.state.followerVehicleSeat = seat
            brain.relaxStatus = "vehicle-passenger"
            brain.lastAction = "vehicle-passenger-seat-" .. tostring(seat)
            pcall(function() npc:setVariable("TDDUP_InFollowerVehicle", true) end)
            pcall(function() npc:setCollidable(false) end)
            return true
        end

        if npcVehicle and npcVehicle ~= playerVehicle then
            TDDUPCompanionCore.directExitVehicle(npc, brain, npcVehicle, "player-entered-different-vehicle")
            return true
        end

        local seat = TDDUPCompanionCore.chooseFollowerSeat(playerVehicle, npc, player)
        if seat < 0 then
            brain.relaxStatus = "vehicle-no-open-seat"
            brain.lastAction = "vehicle-no-open-seat"
            return true
        end

        local d = TDDUPCompanionCore.vehicleDistanceToCharacter(playerVehicle, npc)
        if d <= (TDDUPCompanionCore.state.vehicleBoardingDistance or 6.0) then
            if (TDDUPCompanionCore.state.tick or 0) - (TDDUPCompanionCore.state.lastVehicleEnterAttemptTick or -9999) >= (TDDUPCompanionCore.state.vehicleEnterRetryTicks or 40) then
                TDDUPCompanionCore.state.lastVehicleEnterAttemptTick = TDDUPCompanionCore.state.tick or 0
                if TDDUPCompanionCore.directEnterVehicle(npc, brain, playerVehicle, seat) then
                    P.log("Vehicle bridge boarded spouse into player vehicle seat " .. tostring(seat))
                else
                    brain.relaxStatus = "vehicle-enter-failed"
                    brain.lastAction = "vehicle-enter-failed-seat-" .. tostring(seat)
                end
            end
            return true
        end

        if (TDDUPCompanionCore.state.tick or 0) - (TDDUPCompanionCore.state.lastVehiclePathTick or -9999) >= (TDDUPCompanionCore.state.vehiclePathRefreshTicks or 44) then
            TDDUPCompanionCore.state.lastVehiclePathTick = TDDUPCompanionCore.state.tick or 0
            TDDUPCompanionCore.tryPathToVehicleSeat(npc, playerVehicle, seat)
        end
        pcall(function() npc:setRunning(true) end)
        P.applyAISteerToward(npc, playerVehicle:getX(), playerVehicle:getY(), true)
        brain.relaxStatus = "vehicle-boarding"
        brain.lastAction = "pathing-to-player-vehicle-seat-" .. tostring(seat)
        return true
    end

    if npcVehicle then
        -- Once the player leaves the vehicle, bring the spouse out too. No vehicle
        -- combat or passenger autonomy in this foundation branch.
        if (TDDUPCompanionCore.state.tick or 0) - (TDDUPCompanionCore.state.lastVehicleExitAttemptTick or -9999) >= 60 then
            TDDUPCompanionCore.state.lastVehicleExitAttemptTick = TDDUPCompanionCore.state.tick or 0
            TDDUPCompanionCore.directExitVehicle(npc, brain, npcVehicle, "player-left-vehicle")
        end
        P.clearAIControls(npc)
        P.clearHeldAttackState(npc)
        brain.targetZombie = nil
        brain.relaxStatus = "vehicle-exiting"
        return true
    end

    return false
end


function TDDUPCompanionCore.updateFenceStuckRescue(npc, brain, player, statusText)
    if TDDUPCompanionCore.state.stuckRescueEnabled ~= true then return false end
    if not npc or not brain or not player then return false end
    if P.getCharacterVehicleSafe(npc) ~= nil then
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        return false
    end

    local status = tostring(statusText or brain.relaxStatus or brain.lastAction or "")
    local order = tostring(brain.order or "follow")
    local relevant = order == "follow"
        or status:find("follow", 1, true) ~= nil
        or status:find("pursue", 1, true) ~= nil
        or status:find("combat", 1, true) ~= nil
        or status:find("melee", 1, true) ~= nil

    if not relevant then
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        return false
    end

    local nx, ny, nz = nil, nil, nil
    local px, py, pz = nil, nil, nil
    pcall(function() nx, ny, nz = npc:getX(), npc:getY(), npc:getZ() end)
    pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
    if not nx or not ny or not px or not py then return false end

    if TDDUPCompanionCore.isRVInteriorContext and TDDUPCompanionCore.isRVInteriorContext(player, npc) then
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        TDDUPCompanionCore.state.stuckRescueLastX = nx
        TDDUPCompanionCore.state.stuckRescueLastY = ny
        return false
    end

    local dxp, dyp = nx - px, ny - py
    local distToPlayer = math.sqrt(dxp * dxp + dyp * dyp)
    if distToPlayer < (tonumber(TDDUPCompanionCore.state.stuckRescueMinPlayerDistance or 2.75) or 2.75)
            and status:find("pursue", 1, true) == nil then
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        TDDUPCompanionCore.state.stuckRescueLastX = nx
        TDDUPCompanionCore.state.stuckRescueLastY = ny
        return false
    end

    local lx = TDDUPCompanionCore.state.stuckRescueLastX
    local ly = TDDUPCompanionCore.state.stuckRescueLastY
    TDDUPCompanionCore.state.stuckRescueLastX = nx
    TDDUPCompanionCore.state.stuckRescueLastY = ny

    local moved = 999
    if lx and ly then
        local mdx, mdy = nx - lx, ny - ly
        moved = math.sqrt(mdx * mdx + mdy * mdy)
    end

    if moved <= 0.035 then
        TDDUPCompanionCore.state.stuckRescueTicks =
            (tonumber(TDDUPCompanionCore.state.stuckRescueTicks or 0) or 0) + 6
    else
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        return false
    end

    local threshold = tonumber(TDDUPCompanionCore.state.stuckRescueNoProgressTicks or 240) or 240
    if TDDUPCompanionCore.state.stuckRescueTicks < threshold then return false end

    local tick = TDDUPCompanionCore.state.tick or 0
    local cooldown = tonumber(TDDUPCompanionCore.state.stuckRescueCooldownTicks or 900) or 900
    if (tick - (TDDUPCompanionCore.state.stuckRescueLastNudgeTick or -9999)) < cooldown then return false end

    if type(TDDUPCompanionCore.findUsableSquareNear) ~= "function"
            or type(TDDUPCompanionCore.placeNpcOnSquareSoft) ~= "function" then
        TDDUPCompanionCore.state.stuckRescueTicks = math.floor(threshold / 2)
        if P.once then
            P.once("missing_stuck_rescue_square_helpers", "Fence/stuck rescue skipped; square helper is unavailable.")
        elseif P.log then
            P.log("Fence/stuck rescue skipped; square helper is unavailable.")
        end
        return false
    end

    local sq, tx, ty, tz = TDDUPCompanionCore.findUsableSquareNear(nx, ny, nz or pz or 0, 3)
    if not sq and player then
        sq, tx, ty, tz = TDDUPCompanionCore.findUsableSquareNear(px, py, pz or nz or 0, 3)
    end
    if not sq then
        TDDUPCompanionCore.state.stuckRescueTicks = math.floor(threshold / 2)
        P.log("Fence/stuck rescue could not find a safe nearby square.")
        return false
    end

    P.clearActionQueueForNPC(npc)
    P.clearHeldAttackState(npc)
    P.clearAIControls(npc)
    if TDDUPCompanionCore.placeNpcOnSquareSoft(npc, sq, tx, ty, tz) then
        TDDUPCompanionCore.state.stuckRescueLastNudgeTick = tick
        TDDUPCompanionCore.state.stuckRescueTicks = 0
        brain.currentTask = nil
        brain.targetZombie = nil
        brain.relaxStatus = "stuck-rescue-nudge"
        brain.lastAction = "stuck-rescue-nudge"
        P.log("Fence/stuck rescue nudged spouse from "
            .. tostring(math.floor(nx)) .. "," .. tostring(math.floor(ny))
            .. " to " .. tostring(math.floor(tx)) .. "," .. tostring(math.floor(ty))
            .. " status=" .. tostring(status))
        return true
    end

    return false
end

P.validateCore = function()
    local npc = TDDUPCompanionCore.state.npc
    local brain = TDDUPCompanionCore.state.brain
    if not npc or not brain then return nil, nil, nil end

    local player = brain.targetPlayer or getPlayer()
    if not player then return nil, nil, nil end

    local okSquare, sq = pcall(function() return npc:getSquare() end)
    if not okSquare or not sq then
        P.once("no_square", "Core NPC has no square; render/world registration may have failed.")
    end

    return npc, brain, player
end

-- HF92 rescue shortcut: works independently of emote/context menus.
-- Shift+F10 only, stationary same-vehicle partner only; no forced teleport.
if Events and Events.OnKeyPressed and not TDDUPCompanionCore._hf92VehicleKeyHook then
    TDDUPCompanionCore._hf92VehicleKeyHook = true
    Events.OnKeyPressed.Add(function(key)
        if not Keyboard or key ~= Keyboard.KEY_F10 or not isKeyDown then return end
        local shifted = isKeyDown(Keyboard.KEY_LSHIFT) or isKeyDown(Keyboard.KEY_RSHIFT)
        if not shifted then return end
        local C = TDDUPCompanionCore
        local player = P.getPlayerSafe(0)
        local actor = C.state and C.state.npc
        local D = WolfBond and WolfBond.DirectControl
        if D and D.active == true then
            player = D.bondedSpouse or player
            local ps = WolfBond.PassivePartner and WolfBond.PassivePartner.state
            actor = (ps and ps.actor) or D.originalPlayer
        end
        if not player or not actor or actor == player then return end
        local v = P.getCharacterVehicleSafe(player)
        if not v or P.getCharacterVehicleSafe(actor) ~= v then return end
        local ok, result, msg = pcall(C.vehicleCommand, actor, player, "vehicle_exit")
        print("[TDDUP HF92 Vehicle] shortcut result=" .. tostring(ok and result) .. " " .. tostring(msg or result))
        pcall(function() player:Say(ok and tostring(msg) or "Vehicle exit command failed.") end)
    end)
end
print("[TDDUP HF92 Vehicle] exit/switch/board commands; Shift+F10 exit fallback; saved reboard hold")
