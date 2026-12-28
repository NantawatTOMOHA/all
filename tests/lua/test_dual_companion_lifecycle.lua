-- Standalone Lua 5.1 lifecycle tests for Stay With Me - Dual Companion.
-- Run from repository root: lua5.1 tests/lua/test_dual_companion_lifecycle.lua

local clock = 10000
local gameHour, gameNight, worldAgeHours = 23, 1, 0
getTimestampMs = function() return clock end
getGameTime = function()
    return {
        getTimeOfDay = function() return gameHour end,
        getNightsSurvived = function() return gameNight end,
        getWorldAgeHours = function() return worldAgeHours end,
    }
end

local world = {}
local nextId = 2
local function javaList(items)
    return {
        size = function() return #items end,
        get = function(_, index) return items[index + 1] end,
    }
end

local function makeBody(id, x, y)
    local body = {
        id = id, x = x or 10, y = y or 10, z = 0,
        dead = false, square = {}, data = {}, humanized = false,
        pathCalls = 0, pathUpdates = 0, pathCancels = 0, pathResets = 0, pathDetaches = 0, variables = {}, removed = false,
        inventoryItems = {}, bumpType = "", eatCalls = 0, removeCalls = 0,
        hp = 100, protection = { shootable = nil, invulnerable = nil, godMode = nil, avoidDamage = nil },
    }
    body.inventory = {
        getItems = function() return javaList(body.inventoryItems) end,
        Remove = function(_, item)
            for i = #body.inventoryItems, 1, -1 do
                if body.inventoryItems[i] == item then
                    table.remove(body.inventoryItems, i)
                    item.container = nil
                    body.removeCalls = body.removeCalls + 1
                    return
                end
            end
        end,
    }
    local path = {
        pathToLocationF = function(_, gx, gy, gz)
            body.pathCalls = body.pathCalls + 1
            body.lastGoal = { gx, gy, gz }
        end,
        update = function()
            body.pathUpdates = body.pathUpdates + 1
            return "Working"
        end,
        cancel = function() body.pathCancels = body.pathCancels + 1 end,
        reset = function() body.pathResets = body.pathResets + 1 end,
    }
    body.isDead = function() return body.dead end
    body.getCurrentSquare = function() return body.square end
    body.getModData = function() return body.data end
    body.getPersistentOutfitID = function() return body.id end
    body.getX = function() return body.x end
    body.getY = function() return body.y end
    body.getZ = function() return body.z end
    body.getHealth = function() return body.hp end
    body.isOnKillDone = function() return false end
    body.setHealth = function(_, value) body.hp = value end
    body.setShootable = function(_, value) body.protection.shootable = value end
    body.setInvulnerable = function(_, value) body.protection.invulnerable = value end
    body.setGodMod = function(_, value) body.protection.godMode = value end
    body.setAvoidDamage = function(_, value) body.protection.avoidDamage = value end
    body.getActionStateName = function() return body.action or "idle" end
    body.getBumpType = function() return body.bumpType end
    body.setBumpType = function(_, value) body.bumpType = value end
    body.getInventory = function() return body.inventory end
    body.Eat = function() body.eatCalls = body.eatCalls + 1; return true end
    body.CanSee = function(self, target) return target ~= nil and target.visible ~= false end
    body.climbOverFence = function(self, direction)
        self.lastClimbDirection = direction
        self.action = "climbfence"
    end
    body.climbThroughWindow = function(self, window)
        self.lastClimbWindow = window
        self.action = "climbwindow"
    end
    body.getVehicle = function() return nil end
    body.getPrimaryHandItem = function() return nil end
    body.getSecondaryHandItem = function() return nil end
    body.isAsleep = function() return false end
    body.getPathFindBehavior2 = function() return path end
    body.setPath2 = function(_, pathValue)
        if pathValue == nil then body.pathDetaches = body.pathDetaches + 1 end
    end
    body.setVariable = function(_, name, value) body.variables[name] = value end
    body.setWalkType = function() end
    body.setSpeedTypeFromWalkType = function() end
    body.setDressInRandomOutfit = function() end
    body.dressInRandomOutfit = function() end
    body.resetModelNextFrame = function() end
    body.removeFromSquare = function() body.square = nil end
    body.removeFromWorld = function()
        body.removed = true
        for i = #world, 1, -1 do
            if world[i] == body then table.remove(world, i) end
        end
    end
    return body
end

local primary = makeBody(1, 10, 10)
world[1] = primary
local player = makeBody(99, 10, 10)
player.getForwardDirection = function() return { getX = function() return 0 end, getY = function() return 1 end } end
player.isRunning = function() return false end
player.isSprinting = function() return false end
player.getVariableFloat = function(_, _, default) return default or 1 end

local square = { x = 0, y = 0, z = 0 }
square.getX = function(self) return self.x end
square.getY = function(self) return self.y end
square.getZ = function(self) return self.z end
local cell = {
    getGridSquare = function(_, x, y, z)
        square.x, square.y, square.z = x, y, z
        return square
    end,
    getZombieList = function() return javaList(world) end,
}
getCell = function() return cell end
getSpecificPlayer = function() return player end

local callbacks = { create = {}, start = {}, tick = {} }
local function event(list)
    return { Add = function(fn) list[#list + 1] = fn end }
end
Events = {
    OnZombieCreate = event(callbacks.create),
    OnGameStart = event(callbacks.start),
    OnTick = event(callbacks.tick),
}

local originalUpdateCalls = 0
local originalAdoptCalls = 0
local cleanupProbe = primary
local originalForeign = function(body) return body == primary end
BridgeData = {
    owner = function() return player end,
    isFemale = function() return false end,
    isZombie = function(target) return target ~= nil and target.kind == "zombie" end,
    harmless = function(target) return target ~= nil and target.harmless == true end,
    friendlyNpc = function(target) return target ~= nil and target.friendly == true end,
    dragged = function(target) return target ~= nil and target.dragged == true end,
    foreign = originalForeign,
}
BridgeCompanion = {
    bodies = function()
        local out = { primary }
        for _, body in ipairs(world) do
            if body ~= primary and body.data.notAloneBody == true then out[#out + 1] = body end
        end
        return out
    end,
    isBody = function(body) return body == primary or body.data.notAloneBody == true end,
    reset = function() end,
}
Bridge = {
    body = primary, mp = false, mortal = false, tick = 1, time = 0, creating = false, applied = {},
    keepHealthCalls = 0,
    keepHealth = function(body) Bridge.keepHealthCalls = Bridge.keepHealthCalls + 1; if body:getHealth() < 100 then body:setHealth(100) end; return true end,
    store = { bodyId = 1 }, alive = function() return true end,
    standSquareOk = function() return true end,
    humanize = function(body) body.humanized = true; body.data.notAloneBody = true end,
    unhumanize = function(body) body.humanized = false; body.data.notAloneBody = nil end,
    hideBody = function() end,
    companionBodies = function()
        local out = { { z = primary } }
        for _, body in ipairs(world) do
            if body ~= primary and body.data.notAloneBody == true then out[#out + 1] = { z = body } end
        end
        return out
    end,
    adoptServerBody = function(zombie) originalAdoptCalls = originalAdoptCalls + 1; Bridge.body = zombie; return Bridge.companionBodies() end,
    sweepStaleBodies = function() return BridgeData.foreign(cleanupProbe) end,
    restartPass = function() return true end,
    dropStale = function() return 1 end,
    onZombieUpdate = function() originalUpdateCalls = originalUpdateCalls + 1 end,
}
BridgeRadial = {
    ICONS = {},
    topEntries = function() return {} end,
    ringEntries = function() return {} end,
    showRing = function() end,
}
addZombiesInOutfit = function()
    nextId = nextId + 1
    local body = makeBody(nextId, 11, 11)
    world[#world + 1] = body
    return javaList({ body })
end

dofile("stay/DualCompanion/42/media/lua/client/DualCompanion.lua")
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSocial.lua")
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionWorldCoordinator.lua")
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionTaskRuntime.lua")
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSimLife.lua")
dofile("stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionPoseController.lua")
dofile("stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionSeatResolver.lua")
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSimLifeScheduler.lua")
dofile("stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionEatAdapter.lua")
local addon = DualCompanion
local social = DualCompanion.Social
assert(type(addon) == "table" and addon.VERSION == "0.6.17", "addon must load")
assert(addon.EatAdapter.registered == true, "actor-owned eating handler must register after TaskRuntime")
BridgeDoors = {
    key = function(object) return object.key end,
    isDoor = function(object) return object.kind == "door" end,
    isLockedAny = function(object) return object.locked == true end,
    hasKey = function(object, body, fresh) return object.hasKey == true end,
    unlock = function(object)
        if object.hasKey == true then object.locked = false end
        return object.locked ~= true
    end,
}
IsoDoor = {
    getDoubleDoorIndex = function() return -1 end,
    getGarageDoorIndex = function() return -1 end,
}
IsoDirections = { N = 0, E = 2, S = 4, W = 6 }

for _, fn in ipairs(callbacks.tick) do fn() end
assert(addon.lifecycleGuardInstalled == true, "lifecycle guard must install")
assert(addon.adoptGuardInstalled == true, "adoption guard must install")
assert(addon.cleanupGuardsInstalled == true, "cleanup guards must install")

local originalPrimary = Bridge.body
do
    local originalPrimaryGetX = primary.getX
    primary.getX = function() error("simulated spawn primary coordinate JNI failure") end
    local spawnWithUnreadablePrimary, spawnFailureMessage = addon.spawnSecond()
    assert(spawnWithUnreadablePrimary == false,
        "spawn must fail closed when primary coordinates cannot be read")
    assert(Bridge.store.dualCompanionBodyId == nil,
        "failed spawn position validation must not persist a secondary identity")
    assert(Bridge.body == originalPrimary,
        "failed spawn position validation must not mutate the primary body")
    primary.getX = originalPrimaryGetX
end
local ok, message = addon.spawnSecond()
assert(ok == true, "spawnSecond failed: " .. tostring(message))
local secondaryId = Bridge.store.dualCompanionBodyId
assert(secondaryId ~= nil and secondaryId ~= 0, "spawn must persist a nonzero secondary ID")
assert(Bridge.body == originalPrimary, "spawn must not replace primary Bridge.body")
local secondary
for _, body in ipairs(world) do if body ~= primary then secondary = body end end
assert(secondary ~= nil and secondary.humanized == true, "spawn must humanize exactly one secondary")

assert(social.syncIdentities() == true, "social graph must bind both exact saved companion identities")
assert(Bridge.store.dualCompanionSlot1SocialId == "1", "social slot 1 must bind to the existing primary identity")
assert(Bridge.store.dualCompanionSlot2SocialId == tostring(secondaryId), "social slot 2 must bind to the new secondary identity")
assert(social.recordEvent("player:0", tostring(secondaryId), "verified_rescue", {trust=5, friendship=5}) == true, "secondary social route must accept events")

-- The identity registry must resolve exact persistent IDs and expose actor
-- contexts only while uniqueness, liveness and loaded-square checks all pass.
local primaryRecord, primaryStatus = addon.Registry.resolve(1)
assert(primaryStatus == "loaded" and primaryRecord.persistentId == 1 and primaryRecord.body == primary,
    "primary identity must resolve to its exact loaded body")
local secondaryRecord, secondaryStatus = addon.Registry.resolve(2)
assert(secondaryStatus == "loaded" and secondaryRecord.persistentId == secondaryId
    and secondaryRecord.body == secondary, "secondary identity must resolve to its exact loaded body")
local staleGeneration = secondaryRecord.generation
local actorContext, actorGeneration = addon.Registry.getContext(2, secondaryId, staleGeneration)
assert(actorContext ~= nil and actorGeneration == staleGeneration,
    "actor context must require the exact persistent identity and generation")
local function runPoseSeatRegressionTests(addon, secondary, secondaryRecord)
-- Actor-owned pose reservation foundation: exact identity/generation, exclusive
-- world lease, action token, safe close and no engine pose mutation.
local poseController = assert(addon.PoseController)
assert(poseController.VERSION == 1, "pose reservation controller must load")
local poseActorRecord, poseActorBody, poseActorError = poseController.resolveActor(2)
assert(poseActorRecord ~= nil and poseActorBody == secondary and poseActorError == nil,
    "pose sibling adapters must reuse the canonical exact actor resolver")
local primaryPoseRecord, primaryPoseBody = poseController.resolveActor(1)
assert(primaryPoseRecord == nil and primaryPoseBody == nil,
    "public pose actor resolver must never expose primary actor context")
local poseOK, poseToken = poseController.reserve(
    2, secondaryRecord.persistentId, secondaryRecord.generation,
    "seat", 20, 21, 0, "fixture-seat-01")
assert(poseOK == true and type(poseToken) == "string",
    "slot 2 must reserve a seat using its exact actor identity")
local poseSnapshot = assert(poseController.snapshot(2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(poseSnapshot.phase == "reserved" and poseSnapshot.kind == "seat"
    and poseSnapshot.objectId == "fixture-seat-01",
    "pose snapshot must expose a detached actor-owned reservation")
local duplicatePose, duplicatePoseReason = poseController.reserve(
    2, secondaryRecord.persistentId, secondaryRecord.generation,
    "seat", 20, 21, 0, "fixture-seat-01")
assert(duplicatePose == false and tostring(duplicatePoseReason):find("already owns", 1, true) ~= nil,
    "one actor cannot acquire overlapping pose actions")
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, poseToken) == true,
    "exact actor action and world lease must validate")
local poseLease = addon.WorldCoordinator._leases[poseSnapshot.targetKey]
assert(type(poseLease) == "table" and poseLease.token ~= nil,
    "pose reservation must retain the exact coordinator lease")
local originalPoseLeaseToken = poseLease.token
poseLease.token = originalPoseLeaseToken + 1
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, poseToken) == false,
    "pose validation must reject a replaced resource lease token")
poseLease.token = originalPoseLeaseToken
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, poseToken) == true,
    "pose validation must recover after exact lease token is restored")
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation + 1, poseToken) == false,
    "pose action must reject stale actor generations")
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, "wrong-token") == false,
    "pose action must reject a foreign action token")
local invalidPose, invalidPoseReason = poseController.reserve(
    2, secondaryRecord.persistentId, secondaryRecord.generation,
    "bed", 20.5, 21, 0, "fixture-bed-01")
assert(invalidPose == false and tostring(invalidPoseReason):find("integer square", 1, true) ~= nil,
    "pose targets must reject fractional world coordinates")
local poseReleased, poseReleaseReason = poseController.release(
    2, secondaryRecord.persistentId, secondaryRecord.generation, poseToken, "completed")
assert(poseReleased == true, "pose reservation must release exact lease and action: " .. tostring(poseReleaseReason))
local closedPose = assert(poseController.snapshot(2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(closedPose.phase == "idle" and closedPose.targetKey == nil
    and closedPose.last.status == "completed",
    "completed pose action must leave no active target or token")
local bedOK, bedToken = poseController.reserve(
    2, secondaryRecord.persistentId, secondaryRecord.generation,
    "bed", 22, 23, 0, "fixture-bed-01")
assert(bedOK == true, "slot 2 must also reserve a bed resource")
assert(poseController.renew(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedToken) == true,
    "pose controller must renew both the actor action and exact world lease")
assert(poseController.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedToken) == true,
    "renewed pose action must remain valid")
assert(poseController.release(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedToken, "cancelled") == true,
    "pose reservation must support exact cancellation cleanup")
local cancelledPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(cancelledPose.phase == "idle" and cancelledPose.last.status == "cancelled",
    "cancelled pose action must leave no active reservation")
local wrongSlotPose = poseController.reserve(1, 1, 1, "seat", 1, 1, 0, "primary-seat")
assert(wrongSlotPose == false, "pose controller must never mutate primary slot")

-- Actor-scoped seat discovery: real square/object identity, engine adjacent
-- position, occupancy revalidation, exact lease and slot-2-only ownership.
local seatResolver = assert(addon.SeatResolver)
assert(seatResolver.VERSION == 1, "seat resolver must load")
local savedGetCell, savedSeatingManager, savedVector3f = getCell, SeatingManager, Vector3f
local savedIsoFlagType, savedInstanceof = IsoFlagType, instanceof
local seatSquares = {}
local function testSquare(x, y, z)
    local sq = {x=x,y=y,z=z,objects=javaList({}),movers=javaList({})}
    sq.getX = function(self) return self.x end
    sq.getY = function(self) return self.y end
    sq.getZ = function(self) return self.z end
    sq.getObjects = function(self) return self.objects end
    sq.getMovingObjects = function(self) return self.movers end
    sq.isFree = function() return true end
    sq.isSolidFloor = function() return true end
    sq.HasStairs = function() return false end
    sq.isWallTo = function() return false end
    sq.getDoorTo = function() return nil end
    sq.getWindowTo = function() return nil end
    sq.isHoppableTo = function() return false end
    seatSquares[x .. ":" .. y .. ":" .. z] = sq
    return sq
end
local actorSquare = testSquare(10, 10, 0)
local standSquare = testSquare(11, 10, 0)
local seatSquare = testSquare(12, 10, 0)
secondary.square = actorSquare
local seatOccupied = false
local seatSprite = {
    getName = function() return "furniture_seat_test" end,
    getSpriteGrid = function() return nil end,
}
local seatProperties = {
    has = function(_, flag) return false end,
    get = function() return nil end,
}
local seatReserved = false
local seatObject
seatObject = {
    getSprite = function() return seatSprite end,
    getProperties = function() return seatProperties end,
    getSquare = function() return seatSquare end,
    isFurnitureOccupied = function(_, body)
        return seatOccupied or (seatReserved and not (body == secondary and secondary.sitObject == seatObject))
    end,
    setSatChair = function(_, value) seatReserved = value == true end,
}
seatSquare.objects = javaList({seatObject})
getCell = function()
    return {
        getGridSquare = function(_, x, y, z)
            return seatSquares[x .. ":" .. y .. ":" .. z]
        end,
    }
end
Vector3f = {
    new = function()
        local value = {px=11.5,py=10.5}
        value.x = function(self) return self.px end
        value.y = function(self) return self.py end
        return value
    end,
}
SeatingManager = {
    getInstance = function()
        return {
            getTilePositionCount = function(_, object) return object == seatObject and 1 or 0 end,
            getAdjacentPosition = function(_, body, object, direction, side, stateName, animation, position)
                position.px, position.py = 11.5, 10.5
                return body == secondary and object == seatObject
            end,
        }
    end,
}
IsoFlagType = {bed="bed"}
instanceof = function() return false end
local seatCandidate, seatFindError, seatCount = seatResolver.findNearest(2, 4)
assert(seatCandidate ~= nil and seatFindError == nil and seatCount == 1,
    "seat resolver must find one safe nearby chair without touching Bridge.body")
assert(seatCandidate.objectId:find("furniture_seat_test", 1, true) ~= nil
    and seatCandidate.standSquareX == 11 and seatCandidate.standSquareY == 10,
    "seat candidate must retain exact object identity and a valid adjacent stand square")
local seatReserveOK, seatReservation = seatResolver.reserveNearest(2, 4)
assert(seatReserveOK == true and type(seatReservation.actionToken) == "string",
    "seat resolver must reserve the exact candidate through PoseController")
assert(seatResolver.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, seatReservation.actionToken) == true,
    "seat reservation must re-resolve the exact object and stand square")
seatOccupied = true
assert(seatResolver.validate(2, secondaryRecord.persistentId,
    secondaryRecord.generation, seatReservation.actionToken) == false,
    "seat reservation must fail closed when the real furniture becomes occupied")
seatOccupied = false
assert(seatResolver.release(2, secondaryRecord.persistentId,
    secondaryRecord.generation, seatReservation.actionToken, "cancelled") == true,
    "seat resolver must release the exact reservation on cancellation")
local originalSeatOccupancy = seatObject.isFurnitureOccupied
local seatOccupancyReads = 0
seatObject.isFurnitureOccupied = function()
    seatOccupancyReads = seatOccupancyReads + 1
    return seatOccupancyReads >= 2
end
local racedSeatReserve = seatResolver.reserveNearest(2, 4)
assert(racedSeatReserve == false,
    "seat resolver must recheck occupancy after discovery and before acquiring a lease")
seatObject.isFurnitureOccupied = originalSeatOccupancy
seatObject.isFurnitureOccupied = function() return nil end
assert(seatResolver.findNearest(2, 4) == nil,
    "chair discovery must reject a non-boolean occupancy result")
seatObject.isFurnitureOccupied = function() error("injected chair occupancy JNI failure") end
assert(seatResolver.findNearest(2, 4) == nil,
    "chair discovery must reject an occupancy API exception")
seatObject.isFurnitureOccupied = originalSeatOccupancy
local bedStandSquare = testSquare(13, 10, 0)
local bedSquare = testSquare(14, 10, 0)
local bedFootSquare = testSquare(15, 10, 0)
local bedOccupiedFlag = false
local bedGrid = {
    getWidth = function() return 2 end,
    getHeight = function() return 1 end,
    getSpriteGridPosX = function() return 0 end,
    getSpriteGridPosY = function() return 0 end,
}
local bedSprite = {
    getName = function() return "beds_test_head" end,
    getSpriteGrid = function() return bedGrid end,
}
local bedFacing = "E"
local bedProperties = {
    has = function(_, flag) return flag == IsoFlagType.bed end,
    get = function(_, key) if key == "Facing" then return bedFacing end return nil end,
}
local bedObject = {
    getSprite = function() return bedSprite end,
    getProperties = function() return bedProperties end,
    getSquare = function() return bedSquare end,
    isFurnitureOccupied = function() return bedOccupiedFlag end,
}
bedSquare.objects = javaList({bedObject})
bedFacing = nil
assert(seatResolver.findNearestBed(2, 4) == nil,
    "bed discovery must reject unknown facing instead of guessing head/foot orientation")
bedFacing = "E"
local bedCandidate, bedFindError, bedCount = seatResolver.findNearestBed(2, 4)
assert(bedCandidate ~= nil and bedFindError == nil and bedCount == 1,
    "bed resolver must find a multi-tile bed through sprite-grid geometry")
assert(bedCandidate.x == 14 and bedCandidate.y == 10
    and bedCandidate.standSquareX == 13 and bedCandidate.standSquareY == 10,
    "bed resolver must identify the head tile and a safe adjacent approach square")
local bedReserveOK, bedReservation = seatResolver.reserveNearestBed(2, 4)
assert(bedReserveOK == true and type(bedReservation.actionToken) == "string",
    "bed resolver must reserve the exact head tile through PoseController")
assert(seatResolver.validateBed(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedReservation.actionToken) == true,
    "bed reservation must re-resolve the multi-tile bed identity")
bedOccupiedFlag = true
assert(seatResolver.validateBed(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedReservation.actionToken) == false,
    "bed reservation must fail closed when the bed becomes occupied")
bedOccupiedFlag = false
local bedFootOccupant = makeBody(888, 15, 10)
instanceof = function(object) return object == bedFootOccupant end
bedFootSquare.movers = javaList({bedFootOccupant})
assert(seatResolver.validateBed(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedReservation.actionToken) == false,
    "bed reservation must reject a character occupying any sprite-grid tile")
bedFootSquare.movers = javaList({})
assert(seatResolver.validateBed(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedReservation.actionToken) == true,
    "bed reservation must revalidate after all sprite-grid tiles are clear")
assert(seatResolver.releaseBed(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedReservation.actionToken, "cancelled") == true,
    "bed resolver must release the exact bed reservation")
local originalBedOccupancy = bedObject.isFurnitureOccupied
local bedOccupancyReads = 0
bedObject.isFurnitureOccupied = function()
    bedOccupancyReads = bedOccupancyReads + 1
    return bedOccupancyReads >= 2
end
local racedBedReserve = seatResolver.reserveNearestBed(2, 4)
assert(racedBedReserve == false,
    "bed resolver must recheck full-grid occupancy after discovery and before acquiring a lease")
bedObject.isFurnitureOccupied = originalBedOccupancy
local originalBedObjects = bedSquare.objects
bedSquare.objects = javaList({})
local wrongGridFootSquare = testSquare(17, 10, 0)
local wrongGridNeighborSquare = testSquare(16, 10, 0)
local wrongGridFoot = {
    getSprite = function()
        return {getName=function() return "beds_wrong_grid_foot" end,
            getSpriteGrid=function() return {getWidth=function() return 2 end,
                getHeight=function() return 1 end,
                getSpriteGridPosX=function() return 1 end,
                getSpriteGridPosY=function() return 0 end} end}
    end,
    getProperties = function() return {
        has=function(_,flag) return flag == IsoFlagType.bed end,
        get=function(_,key) if key=="Facing" then return "E" end return nil end,
    } end,
    getSquare = function() return wrongGridFootSquare end,
    isFurnitureOccupied = function() return false end,
}
local wrongGridNeighbor = {
    getSprite = function()
        return {getName=function() return "beds_neighbor_other_grid" end,
            getSpriteGrid=function() return bedGrid end}
    end,
    getProperties = function() return bedProperties end,
    getSquare = function() return wrongGridNeighborSquare end,
    isFurnitureOccupied = function() return true end,
}
wrongGridFootSquare.objects = javaList({wrongGridFoot})
wrongGridNeighborSquare.objects = javaList({wrongGridNeighbor})
local falseBedMatch = seatResolver.findNearestBed(2, 8)
assert(falseBedMatch == nil,
    "bed resolver must not join adjacent bed objects from different sprite-grid identities")
bedSquare.objects = originalBedObjects

-- Furniture occupancy must be an explicit boolean. JNI exceptions and malformed
-- return values are not interpreted as "free"; incomplete multi-tile beds fail closed.
local savedBedOccupancy = bedObject.isFurnitureOccupied
bedObject.isFurnitureOccupied = function() error("injected bed occupancy JNI failure") end
assert(seatResolver.findNearestBed(2, 4) == nil,
    "bed discovery must reject an occupancy API exception")
bedObject.isFurnitureOccupied = function() return nil end
assert(seatResolver.findNearestBed(2, 4) == nil,
    "bed discovery must reject a non-boolean occupancy result")
bedObject.isFurnitureOccupied = savedBedOccupancy
local savedFootSquare = seatSquares["15:10:0"]
seatSquares["15:10:0"] = nil
assert(seatResolver.findNearestBed(2, 4) == nil,
    "bed discovery must reject a partially unloaded sprite-grid tile")
seatSquares["15:10:0"] = savedFootSquare
local savedBedGridWidth = bedGrid.getWidth
bedGrid.getWidth = function() return 65 end
assert(seatResolver.findNearestBed(2, 4) == nil,
    "bed discovery must reject an unreasonable sprite-grid footprint")
bedGrid.getWidth = savedBedGridWidth

assert(seatResolver.APPROACH_SEAT_REGISTERED == true,
    "SeatResolver must register its actor-owned approach task exactly once")
local savedPathGetter = secondary.getPathFindBehavior2
local savedSetX, savedSetY, savedSetZ, savedSetCollidable =
    secondary.setX, secondary.setY, secondary.setZ, secondary.setCollidable
local savedSecondaryX, savedSecondaryY, savedSecondaryZ = secondary.x, secondary.y, secondary.z
local approachTarget, holdApproach, pathCancelCount = nil, false, 0
local directPositionWrites, collisionWrites = 0, 0
local observedApproachOwners, observedStopOwners = {}, {}
local originalApproachSecondary, originalStopSecondary =
    addon.approachSecondary, addon.stopSecondaryPath
addon.approachSecondary = function(slot, persistentId, generation, x, y, z, distance, ownerToken)
    observedApproachOwners[#observedApproachOwners + 1] = ownerToken
    return originalApproachSecondary(slot, persistentId, generation, x, y, z, distance, ownerToken)
end
addon.stopSecondaryPath = function(slot, persistentId, generation, ownerToken)
    if ownerToken ~= nil then observedStopOwners[#observedStopOwners + 1] = ownerToken end
    return originalStopSecondary(slot, persistentId, generation, ownerToken)
end
secondary.setX = function(self, value)
    directPositionWrites = directPositionWrites + 1
    if type(savedSetX) == "function" then return savedSetX(self, value) end
    self.x = value
end
secondary.setY = function(self, value)
    directPositionWrites = directPositionWrites + 1
    if type(savedSetY) == "function" then return savedSetY(self, value) end
    self.y = value
end
secondary.setZ = function(self, value)
    directPositionWrites = directPositionWrites + 1
    if type(savedSetZ) == "function" then return savedSetZ(self, value) end
    self.z = value
end
secondary.setCollidable = function() collisionWrites = collisionWrites + 1 end
local approachPath = {
    pathToLocationF = function(_, x, y, z) approachTarget = {x=x,y=y,z=z} end,
    update = function()
        assert(approachTarget ~= nil, "approach path must be requested before update")
        if holdApproach then
            secondary.action = "pathfind"
            return "Working"
        end
        secondary.x, secondary.y, secondary.z = approachTarget.x, approachTarget.y, approachTarget.z
        secondary.action = "idle"
        return "Succeeded"
    end,
    cancel = function()
        pathCancelCount = pathCancelCount + 1
        secondary.action = "idle"
    end,
    reset = function() approachTarget = nil end,
}
secondary.getPathFindBehavior2 = function() return approachPath end
secondary.action = "idle"
secondary.x, secondary.y, secondary.z = 10, 10, 0
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true,
    "approach test must begin with the actor-owned path state safely neutralized")
local approachQueued, approachJobId = seatResolver.enqueueApproachSeat(2, 4)
assert(approachQueued == true and type(approachJobId) == "string",
    "seat approach must enqueue through the existing TaskRuntime and exact world lease")
local approachStartOK, approachStartStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(approachStartOK == true and approachStartStatus == "started",
    "seat approach task must validate its target lease and start")
local approachDone, approachDoneStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(approachDone == true and approachDoneStatus == "completed",
    "seat approach task must advance the actor-owned route and complete at the SeatingManager position")
assert(observedApproachOwners[#observedApproachOwners] == approachJobId,
    "SeatResolver must pass its exact TaskRuntime job ID as the path ownership token")
assert(math.abs(secondary.x - 11.5) < 0.01 and math.abs(secondary.y - 10.5) < 0.01,
    "seat approach must use PathFindBehavior2 to reach the exact engine-derived chair position")
local approachPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(approachPose.phase == "idle" and approachPose.targetKey == nil,
    "completed seat approach must release actor pose state")

-- Secondary approach routes are token-owned. A stale or foreign task token
-- cannot take over or stop the active route, even for the same actor generation.
local pathOwnerA, pathOwnerB = "brush-owner-a", "brush-owner-b"
secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
holdApproach = true
local pathA, pathAStatus = addon.approachSecondary(2, secondaryRecord.persistentId,
    secondaryRecord.generation, 11.5, 10.5, 0, 0.25, pathOwnerA)
assert(pathA == false and pathAStatus == "moving",
    "first token must acquire and start the secondary approach route")
local cancelCountBeforeForeign = pathCancelCount
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true,
    "unscoped path stop must be an idempotent no-op")
assert(pathCancelCount == cancelCountBeforeForeign,
    "unscoped path stop must not cancel a route without an exact owner token")
local pathB, pathBStatus = addon.approachSecondary(2, secondaryRecord.persistentId,
    secondaryRecord.generation, 11.5, 10.5, 0, 0.25, pathOwnerB)
assert(pathB == false and pathBStatus == "path-owned-by-other-task",
    "a second task token must not take over an active secondary route")
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation, pathOwnerB) == true,
    "foreign token stop must be an idempotent no-op")
assert(pathCancelCount == cancelCountBeforeForeign,
    "foreign token must not cancel the active route")
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation, pathOwnerA) == true,
    "owning token must be able to stop its route")
local cancelCountAfterOwner = pathCancelCount
secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
local pathB2, pathB2Status = addon.approachSecondary(2, secondaryRecord.persistentId,
    secondaryRecord.generation, 11.5, 10.5, 0, 0.25, pathOwnerB)
assert(pathB2 == false and pathB2Status == "moving",
    "new task token must acquire route after previous owner cleanup")
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation, pathOwnerA) == true,
    "late cleanup from the previous task must not stop the newer route")
assert(pathCancelCount == cancelCountAfterOwner,
    "late cleanup must leave the newer route active")
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation, pathOwnerB) == true,
    "new owner token must settle its own route")
assert(pathCancelCount > cancelCountAfterOwner,
    "new owner cleanup must cancel the route it actually owns")
holdApproach = false

secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
local interruptedQueued, interruptedJobId = seatResolver.enqueueApproachSeat(2, 4)
assert(interruptedQueued == true, "seat approach must be queueable after prior completion")
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true,
    "interrupted seat approach must start")
holdApproach = true
local interruptedMoving, interruptedMovingStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(interruptedMoving == true and interruptedMovingStatus == "running",
    "seat approach must retain its lease while the actor is moving: "
        .. tostring(interruptedMoving) .. "/" .. tostring(interruptedMovingStatus))
seatOccupied = true
local interruptedUpdate = addon.TaskRuntime.update(2,
    secondaryRecord.persistentId, secondaryRecord.generation)
assert(interruptedUpdate == false,
    "seat approach must abort when the reserved furniture becomes occupied")
assert(pathCancelCount > 0,
    "occupancy interruption must cancel the active actor-owned PathFindBehavior2 route")
holdApproach, seatOccupied = false, false
local interruptedPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(interruptedPose.phase == "idle" and interruptedPose.targetKey == nil,
    "failed seat approach must roll back actor pose ownership")
secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
local cancelQueued, cancelJobId = seatResolver.enqueueApproachSeat(2, 4)
assert(cancelQueued == true, "seat approach must be queueable after occupancy rollback")
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true,
    "cancellable seat approach must start")
holdApproach = true
local cancelMoving, cancelMovingStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(cancelMoving == true and cancelMovingStatus == "running",
    "cancellable seat approach must own a live route before cancellation")
local cancelCountBefore = pathCancelCount
assert(addon.TaskRuntime.cancel(2, secondaryRecord.persistentId,
    secondaryRecord.generation, cancelJobId, "regression-cancel") == true,
    "TaskRuntime cancellation must invoke the seat approach rollback")
assert(pathCancelCount > cancelCountBefore,
    "explicit cancellation must stop the active actor-owned route")
holdApproach = false
local cancelledApproachPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(cancelledApproachPose.phase == "idle" and cancelledApproachPose.targetKey == nil,
    "cancelled seat approach must clear only its own actor pose state")
local actionContext, actionContextGeneration = addon.Registry.getContext(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(actionContext ~= nil and actionContextGeneration == secondaryRecord.generation,
    "action arbiter regression must resolve the exact secondary context")
local previousAction = actionContext.control.action
actionContext.control.action = {owner="regression-other-action"}
local arbiterBlockedQueued = seatResolver.enqueueApproachSeat(2, 4)
assert(arbiterBlockedQueued == true,
    "approach may queue while another action owns the actor; it must validate before start")
local arbiterBlockedStart = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(arbiterBlockedStart == false,
    "approach must fail closed when the Registry action arbiter belongs to another operation")
actionContext.control.action = previousAction
local arbiterBlockedPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(arbiterBlockedPose.phase == "idle" and arbiterBlockedPose.targetKey == nil,
    "arbiter rejection must not leak a pose reservation")
assert(seatResolver.APPROACH_BED_REGISTERED == true,
    "SeatResolver must register its actor-owned bed approach task")
assert(addon.TaskRuntime._handlers.layBed == nil
    and addon.TaskRuntime._handlers.getUpBed == nil,
    "unverified IsoZombie bed Lay/GetUp transitions must remain unavailable")
secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
local bedApproachQueued, bedApproachJobId = seatResolver.enqueueApproachBed(2, 4)
assert(bedApproachQueued == true and type(bedApproachJobId) == "string",
    "bed approach must enqueue through TaskRuntime with an exact head-tile lease")
local bedApproachStart, bedApproachStartStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(bedApproachStart == true and bedApproachStartStatus == "started",
    "bed approach task must validate and start")
local bedApproachDone, bedApproachDoneStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(bedApproachDone == true and bedApproachDoneStatus == "completed",
    "bed approach task must reuse the actor-owned route and complete at the bed stand square")
assert(math.abs(secondary.x - 13.5) < 0.01 and math.abs(secondary.y - 10.5) < 0.01,
    "bed approach must reach the engine-derived adjacent square without direct teleport")
local bedApproachPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(bedApproachPose.phase == "idle" and bedApproachPose.targetKey == nil,
    "completed bed approach must release actor pose ownership")
-- Bed approach cancellation must stop the exact secondary path before releasing
-- its pose lease; it must not leave a stale route running after user cancellation.
secondary.x, secondary.y, secondary.z, secondary.action = 10, 10, 0, "idle"
holdApproach = true
local bedCancelQueued, bedCancelJobId = seatResolver.enqueueApproachBed(2, 4)
assert(bedCancelQueued == true and type(bedCancelJobId) == "string",
    "bed approach must be queueable for cancellation regression")
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true,
    "bed approach cancellation regression must start")
local bedCancelRunning, bedCancelRunningStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(bedCancelRunning == true and bedCancelRunningStatus == "running",
    "bed approach cancellation regression must own a live path")
local bedCancelCountBefore = pathCancelCount
assert(addon.TaskRuntime.cancel(2, secondaryRecord.persistentId,
    secondaryRecord.generation, bedCancelJobId, "bed-cancel-regression") == true,
    "bed approach cancellation must complete its path rollback")
assert(pathCancelCount > bedCancelCountBefore,
    "bed approach cancellation must stop PathFindBehavior2 before releasing ownership")
assert(observedStopOwners[#observedStopOwners] == bedCancelJobId,
    "BedResolver cancellation must stop only the path owned by its exact TaskRuntime job ID")
holdApproach = false
local bedCancelledPose = assert(poseController.snapshot(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(bedCancelledPose.phase == "idle" and bedCancelledPose.targetKey == nil,
    "cancelled bed approach must clear its exact actor pose reservation")
assert(directPositionWrites == 0,
    "chair/bed approach must never teleport by calling setX/setY/setZ")
assert(collisionWrites == 0,
    "chair/bed approach must never mutate collision state")
secondary.getPathFindBehavior2 = savedPathGetter
secondary.setX, secondary.setY, secondary.setZ, secondary.setCollidable = savedSetX, savedSetY, savedSetZ, savedSetCollidable
secondary.x, secondary.y, secondary.z = savedSecondaryX, savedSecondaryY, savedSecondaryZ
secondary.action = nil

-- Actor-owned chair Sit/Stand lifecycle: the exact slot-2 body receives the
-- engine pose flags, collision remains untouched, and cancellation waits for
-- stand animation + actor-owned path exit before releasing the chair.
local savedIsoDirections = IsoDirections
local savedSeatPathGetter = secondary.getPathFindBehavior2
local savedPoseMethods = {
    setSitOnFurnitureObject=secondary.setSitOnFurnitureObject,
    isSitOnFurnitureObject=secondary.isSitOnFurnitureObject,
    setSitOnFurnitureDirection=secondary.setSitOnFurnitureDirection,
    setIsResting=secondary.setIsResting, setBed=secondary.setBed, getBed=secondary.getBed,
    setSittingOnFurniture=secondary.setSittingOnFurniture,
    isSittingOnFurniture=secondary.isSittingOnFurniture,
    setBumpType=secondary.setBumpType, getBumpType=secondary.getBumpType,
    getVariableBoolean=secondary.getVariableBoolean, clearVariable=secondary.clearVariable,
}
secondary.sitObject, secondary.sitting, secondary.bed, secondary.bumpType = nil, false, nil, ""
secondary.setSitOnFurnitureObject = function(self, object) self.sitObject = object end
secondary.isSitOnFurnitureObject = function(self, object) return self.sitObject == object end
secondary.setSitOnFurnitureDirection = function(self, direction) self.sitDirection = direction end
secondary.setIsResting = function(self, value) self.resting = value == true end
secondary.setBed = function(self, object) self.bed = object end
secondary.getBed = function(self) return self.bed end
secondary.setSittingOnFurniture = function(self, value) self.sitting = value == true end
secondary.isSittingOnFurniture = function(self) return self.sitting end
secondary.setBumpType = function(self, value) self.bumpType = value end
secondary.getBumpType = function(self) return self.bumpType end
secondary.getVariableBoolean = function(self, name) return self.variables[name] == true end
secondary.clearVariable = function(self, name) self.variables[name] = nil end
IsoDirections = {N=0,E=2,S=4,W=6}
local sitPathTarget
local sitPath = {
    pathToLocationF=function(_, x, y, z) sitPathTarget={x=x,y=y,z=z} end,
    update=function()
        assert(sitPathTarget ~= nil, "sit/stand path must be requested before update")
        secondary.x, secondary.y, secondary.z = sitPathTarget.x, sitPathTarget.y, sitPathTarget.z
        secondary.action = "idle"
        return "Succeeded"
    end,
    cancel=function() secondary.pathCancels = secondary.pathCancels + 1 end,
    reset=function() sitPathTarget=nil end,
}
secondary.getPathFindBehavior2 = function() return sitPath end
secondary.action = "idle"
secondary.x, secondary.y, secondary.z = 10, 10, 0
assert(seatResolver.SIT_SEAT_REGISTERED == true,
    "actor-owned chair sit handler must register once through TaskRuntime")
local originalSetBed = secondary.setBed
local failSetBedOnce = true
secondary.setBed = function(self, object)
    if object ~= nil and failSetBedOnce then
        failSetBedOnce = false
        error("simulated B42.23 bed/seat binding failure")
    end
    return originalSetBed(self, object)
end
clock = clock + 2000
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true, "partial sit test must begin with a neutral actor route")
local partialSitQueued = seatResolver.enqueueSitSeat(2, 4)
assert(partialSitQueued == true, "partial chair pose failure case must enqueue")
local partialSitStart, partialSitStartStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(partialSitStart == true, "partial chair pose task must start: "
    .. tostring(partialSitStart) .. "/" .. tostring(partialSitStartStatus))
local partialSitOK, partialSitStatus
for _ = 1, 5 do
    clock = clock + 2000
    partialSitOK, partialSitStatus = addon.TaskRuntime.update(
        2, secondaryRecord.persistentId, secondaryRecord.generation)
    if failSetBedOnce == false then break end
end
assert(partialSitOK == false and failSetBedOnce == false,
    "a mid-transaction Java setter exception must fail the sit action: "
        .. tostring(partialSitOK) .. "/" .. tostring(partialSitStatus)
        .. "/setterStillPending=" .. tostring(failSetBedOnce))
assert(secondary.sitObject == nil and secondary.sitting == false
    and secondary.bed == nil and seatReserved == false,
    "partial sit failure must roll back actor bindings and release the chair only after cleanup")
local partialPoseContext = assert(addon.Registry.getContext(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(partialPoseContext.pose.phase == "idle",
    "partial sit failure must not leak actor pose ownership")
secondary.setBed = originalSetBed
secondary.action = "idle"
secondary.x, secondary.y, secondary.z = 10, 10, 0
clock = clock + 2000
assert(addon.stopSecondaryPath(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true, "normal sit test must begin with a neutral actor route")
local sitQueued, sitJobId = seatResolver.enqueueSitSeat(2, 4)
assert(sitQueued == true and type(sitJobId) == "string",
    "chair sit must enqueue through the existing actor-owned task runtime")
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId,
    secondaryRecord.generation) == true, "chair sit task must start")
local sitApproach, sitApproachStatus
for _ = 1, 5 do
    clock = clock + 2000
    sitApproach, sitApproachStatus = addon.TaskRuntime.update(
        2, secondaryRecord.persistentId, secondaryRecord.generation)
    if secondary.bumpType == "SitChairDown" then break end
end
assert(sitApproach == true and sitApproachStatus == "running"
    and secondary.bumpType == "SitChairDown",
    "chair sit task must approach the exact SeatingManager target before changing pose")
assert(observedApproachOwners[#observedApproachOwners] == sitJobId,
    "chair Sit/Stand lifecycle must pass its exact TaskRuntime job ID to the approach controller")
assert(secondary.sitObject == seatObject and secondary.sitting == true
    and secondary.bed == seatObject and secondary.resting == true
    and secondary.bumpType == "SitChairDown" and seatReserved == true,
    "chair sit must bind only the secondary actor and reserve the exact chair")
assert(collisionWrites == 0 and directPositionWrites == 0,
    "chair sit must not change collision or teleport actor coordinates")
secondary.action = "bumped"
secondary.variables.BumpAnimFinished = true
local sitAnimation, sitAnimationStatus = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(sitAnimation == true and sitAnimationStatus == "running"
    and secondary.bumpType == "SitChair",
    "chair sit-down animation must settle into the seated pose only after the engine reports completion")
local sitContext = assert(addon.Registry.getContext(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(sitContext.pose.phase == "sitting" and seatReserved == true,
    "seated actor must retain its actor-owned pose and exact chair reservation")
local function radialHas(label)
    local entries = BridgeRadial.ringEntries("dualcompanion", 0)
    for _, entry in ipairs(entries) do
        if type(entry) == "table" and entry.label == label then return true end
    end
    return false
end
assert(radialHas("Stand up"),
    "Companion 2 radial menu must expose Stand up while its actor-owned sit task is active")
local standStarted, standMessage = seatResolver.stand(2)
assert(standStarted == true and tostring(standMessage):find("cleanup is pending", 1, true) ~= nil
    and secondary.bumpType == "SitChairUp",
    "stand request must report acceptance while the engine animation and path cleanup retain the lease")
secondary.action = "bumped"
secondary.variables.BumpAnimFinished = true
clock = clock + 1001
local standAnimation = addon.TaskRuntime.update(
    2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(standAnimation == false and secondary.sitting == false
    and secondary.sitObject == nil and secondary.bed == nil,
    "completed stand animation must clear actor-owned Java pose bindings before path exit")
secondary.action = "idle"
clock = clock + 1001
addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation)
local finalSitContext = assert(addon.Registry.getContext(
    2, secondaryRecord.persistentId, secondaryRecord.generation))
assert(finalSitContext.pose.phase == "idle" and seatReserved == false,
    "chair reservation must release only after the actor-owned exit path completes")
assert(observedApproachOwners[#observedApproachOwners] == sitJobId,
    "chair exit-path request must retain the original Sit task ownership token")
assert(radialHas("Sit on nearest chair"),
    "Companion 2 radial menu must return to Sit on nearest chair after stand cleanup")
assert(collisionWrites == 0 and directPositionWrites == 0,
    "chair Sit/Stand must never disable collision or write actor coordinates directly")
addon.approachSecondary, addon.stopSecondaryPath = originalApproachSecondary, originalStopSecondary
secondary.getPathFindBehavior2 = savedSeatPathGetter
secondary.setSitOnFurnitureObject, secondary.isSitOnFurnitureObject =
    savedPoseMethods.setSitOnFurnitureObject, savedPoseMethods.isSitOnFurnitureObject
secondary.setSitOnFurnitureDirection = savedPoseMethods.setSitOnFurnitureDirection
secondary.setIsResting, secondary.setBed, secondary.getBed =
    savedPoseMethods.setIsResting, savedPoseMethods.setBed, savedPoseMethods.getBed
secondary.setSittingOnFurniture, secondary.isSittingOnFurniture =
    savedPoseMethods.setSittingOnFurniture, savedPoseMethods.isSittingOnFurniture
secondary.setBumpType, secondary.getBumpType =
    savedPoseMethods.setBumpType, savedPoseMethods.getBumpType
secondary.getVariableBoolean, secondary.clearVariable =
    savedPoseMethods.getVariableBoolean, savedPoseMethods.clearVariable
IsoDirections = savedIsoDirections
secondary.sitObject, secondary.sitting, secondary.bed, secondary.bumpType = nil, false, nil, ""

local noSeat, noSeatReason = seatResolver.findNearest(1, 4)
assert(noSeat == nil and tostring(noSeatReason):find("slot 2", 1, true) ~= nil,
    "seat resolver must never discover or control the primary companion")
assert(seatResolver.findNearest(2, 0) == nil,
    "seat resolver must reject an unsafe search radius")
getCell, SeatingManager, Vector3f = savedGetCell, savedSeatingManager, savedVector3f
IsoFlagType, instanceof = savedIsoFlagType, savedInstanceof
secondary.square = {}
local seatContextAfter = assert(addon.getControllerState(2))
assert(seatContextAfter.control.hasActiveAction == false,
    "seat cancellation must leave no active actor action token")


end
runPoseSeatRegressionTests(addon, secondary, secondaryRecord)

local postPoseTaskControllerState = assert(addon.getControllerState(2))
assert(type(postPoseTaskControllerState.task.jobs) == "table"
    and postPoseTaskControllerState.task.jobs.status == "cancelled"
    and postPoseTaskControllerState.task.jobs.queued == 0
    and postPoseTaskControllerState.task.jobs.revision > 0,
    "controller diagnostics must expose the settled actor-owned sit/stand job without merging waypoint queue state")
assert(type(postPoseTaskControllerState.movement) == "table"
    and postPoseTaskControllerState.movement.pathActive == false
    and postPoseTaskControllerState.movement.pathAbortPending == false,
    "controller diagnostics must expose the cleaned actor-owned path state without returning mutable context")
local savedTaskContext = actorContext.task
actorContext.task = false
local corruptSnapshot, corruptSnapshotReason = addon.getControllerState(2)
assert(corruptSnapshot == nil
    and tostring(corruptSnapshotReason):find("actor diagnostic snapshot failed", 1, true) ~= nil,
    "malformed actor diagnostics must return a contained error instead of throwing")
actorContext.task = savedTaskContext
assert(addon.getControllerState(2) ~= nil,
    "diagnostic snapshots must recover when the actor context is restored")
assert(addon.Registry.getContext(2, secondaryId + 1000, staleGeneration) == nil,
    "actor context must reject a mismatched persistent identity")
assert(addon.Registry.getContext(2, secondaryId, staleGeneration + 1) == nil,
    "actor context must reject a stale generation")
assert(addon.Registry.getContext(1) == nil,
    "primary context must remain owned by upstream Stay With Me")
assert(addon.Registry.getContext(2) == nil,
    "mutable context must not be exposed without a pinned identity and generation")

-- The public cancelTasks command must cancel both movement waypoints and the
-- actor-owned job runtime, using the exact loaded slot-2 identity/generation.
local cancelledByPublicCommand = 0
assert(addon.TaskRuntime.register("public-cancel-probe", {
    start = function() return "running" end,
    update = function() return "running" end,
    cancel = function() cancelledByPublicCommand = cancelledByPublicCommand + 1; return true end,
}) == true)
assert(addon.TaskRuntime.enqueue(2, secondaryRecord.persistentId, secondaryRecord.generation,
    "public-cancel-probe", nil, {}) == true)
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == true)
assert(addon.queueMoveTask(2, secondary:getX() + 5, secondary:getY(), secondary:getZ(), "cancel-probe") == true)
local beforeCancelContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(beforeCancelContext.task.queue[1] ~= nil and beforeCancelContext.task.activeJob ~= nil)
local publicCancelOK = addon.cancelTasks(2)
assert(publicCancelOK == true, "public cancelTasks must cancel both task systems")
local afterCancelContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(afterCancelContext.task.queue[1] == nil and afterCancelContext.task.activeJob == nil,
    "public cancelTasks must clear movement and actor-owned queues")
assert(cancelledByPublicCommand == 1, "public cancelTasks must invoke the active handler rollback exactly once")

-- A failed handler rollback must retain both the active job and its exact
-- resource lease. The next actor tick retries rollback before any new work.
local rollbackAttempts = 0
local rollbackTarget = "task:rollback-probe:12:12:0"
assert(addon.TaskRuntime.register("cancel-retry-lease-probe", {
    start = function() return "running" end,
    update = function() error("update must not run while cleanup is pending") end,
    cancel = function()
        rollbackAttempts = rollbackAttempts + 1
        return rollbackAttempts > 1
    end,
}) == true)
assert(addon.TaskRuntime.enqueue(2, secondaryRecord.persistentId, secondaryRecord.generation,
    "cancel-retry-lease-probe", rollbackTarget, {}) == true)
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == true,
    "rollback probe must start and acquire its target lease")
local rollbackLeaseHeld = addon.WorldCoordinator.isReserved(rollbackTarget)
assert(rollbackLeaseHeld == true, "active rollback probe must hold its world lease")
local rollbackCancelOK = addon.TaskRuntime.cancel(2, secondaryRecord.persistentId,
    secondaryRecord.generation, nil, "test-rollback")
assert(rollbackCancelOK == false and rollbackAttempts == 1,
    "failed cancellation must report pending cleanup")
local rollbackContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(rollbackContext.task.activeJob ~= nil
    and rollbackContext.task.activeJob.cleanupPending == true
    and rollbackContext.task.activeJob.cleanupNeedsCancel == true,
    "failed rollback must retain the active job as cleanup-pending")
local stillReserved, stillOwner = addon.WorldCoordinator.isReserved(rollbackTarget)
assert(stillReserved == true and stillOwner == tostring(secondaryRecord.persistentId),
    "failed rollback must not release the exclusive target lease")
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == false
    and rollbackAttempts == 1,
    "cleanup retry backoff must prevent per-frame rollback callback spam")
clock = clock + addon.TaskRuntime.CLEANUP_RETRY_MS
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == false,
    "cleanup retry tick must not advance ordinary task work")
local settledContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(rollbackAttempts == 2 and settledContext.task.activeJob == nil,
    "successful rollback retry must clear the active job exactly once")
assert(addon.WorldCoordinator.isReserved(rollbackTarget) == false,
    "resource lease must release only after rollback succeeds")

-- If rollback succeeds but the coordinator release API fails, the runtime
-- retries only lease release; it must not repeat an already-settled cancel.
local releaseCancelAttempts = 0
local releaseTarget = "task:release-retry-probe:13:12:0"
assert(addon.TaskRuntime.register("release-retry-probe", {
    start = function() return "running" end,
    update = function() error("update must not run while lease cleanup is pending") end,
    cancel = function() releaseCancelAttempts = releaseCancelAttempts + 1; return true end,
}) == true)
assert(addon.TaskRuntime.enqueue(2, secondaryRecord.persistentId, secondaryRecord.generation,
    "release-retry-probe", releaseTarget, {}) == true)
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == true,
    "lease-release probe must start")
local originalLeaseRelease = addon.WorldCoordinator.release
addon.WorldCoordinator.release = function(targetKey, ownerId, taskId, token)
    if targetKey == releaseTarget then error("simulated coordinator release failure") end
    return originalLeaseRelease(targetKey, ownerId, taskId, token)
end
assert(addon.TaskRuntime.cancel(2, secondaryRecord.persistentId,
    secondaryRecord.generation, nil, "test-release") == false,
    "failed lease release must remain pending")
local releasePendingContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(releaseCancelAttempts == 1 and releasePendingContext.task.activeJob ~= nil
    and releasePendingContext.task.activeJob.cleanupPending == true
    and releasePendingContext.task.activeJob.cleanupNeedsCancel == false,
    "successful rollback must be remembered while lease release is pending")
local releaseStillReserved = addon.WorldCoordinator.isReserved(releaseTarget)
assert(releaseStillReserved == true, "failed lease release must retain the resource reservation")
addon.WorldCoordinator.release = originalLeaseRelease
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == false
    and releaseCancelAttempts == 1,
    "lease cleanup retry must respect backoff and never repeat settled rollback")
clock = clock + addon.TaskRuntime.CLEANUP_RETRY_MS
assert(addon.TaskRuntime.update(2, secondaryRecord.persistentId, secondaryRecord.generation) == false,
    "lease-only cleanup retry must not run task update")
local releaseSettledContext = addon.Registry.getContext(2, secondaryRecord.persistentId, secondaryRecord.generation)
assert(releaseCancelAttempts == 1 and releaseSettledContext.task.activeJob == nil,
    "lease retry must not repeat the successful handler rollback")
assert(addon.WorldCoordinator.isReserved(releaseTarget) == false,
    "lease must release after the coordinator becomes available")

assert(addon.Registry.isCurrent(2, secondaryId, nil, secondary) == false,
    "current-body validation must require a generation token")

-- Keep the large traversal regression suite in its own Lua 5.1 function scope.
;(function()
-- Door and window actions are actor-owned, leased, and verified after interaction.
local traversalRecord, traversalStatus = addon.Registry.resolve(2)
assert(traversalStatus == "loaded", "secondary must be loaded before traversal test")
local function worldSquare(x, y, z)
    return {
        getX = function() return x end,
        getY = function() return y end,
        getZ = function() return z end,
        getRoom = function() return nil end,
    }
end
local doorSquare = worldSquare(11, 12, 0)
local function setDoorMetadata(object, forceLocked, customLocked)
    object.getProperties = function()
        return { has = function(_, property) return property == "forceLocked" and forceLocked == true end }
    end
    object.hasModData = function() return customLocked == true end
    object.getModData = function()
        return customLocked == true and { CustomLock = true } or nil
    end
end
local door = {
    kind = "door", key = "front-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
door.getSquare = function(self) return self.square end
door.getObjectIndex = function() return 4 end
door.IsOpen = function(self) return self.open end
door.isBarricaded = function() return false end
door.isObstructed = function() return false end
door.ToggleDoor = function(self, actor) self.open = true end
door.ToggleDoorSilent = function(self) self.open = true end
door.syncIsoObject = function() end
setDoorMetadata(door, false, false)
local doorStarted, doorToken = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", door)
assert(doorStarted == true and type(doorToken) == "string", "secondary door action must start")
local doorResourceKey = "door:11:12:0:front-door"
assert(addon.WorldCoordinator.isReserved(doorResourceKey) == true,
    "door interaction must reserve the exact shared world object")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
assert(addon.Traversal.update(2, secondaryId, traversalRecord.generation) == true,
    "door traversal update must process the action")
assert(door.open == true, "door must be verified open before traversal completes")
assert(addon.WorldCoordinator.isReserved(doorResourceKey) == false,
    "completed door action must release its resource lease")
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation,
    doorToken, "traversal:door") == false, "completed door token must no longer be valid")

BridgeMove = { doorAct = { door = door } }
local primaryConflict = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", door)
assert(primaryConflict == false, "secondary must yield when primary owns the same door")
BridgeMove = nil
secondary.action = "attack"
local busyTraversal = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", door)
assert(busyTraversal == false, "traversal must not replace a foreign combat action")
secondary.action = nil

local lockedDoor = {
    kind = "door", key = "locked-front-door", square = doorSquare, open = false,
    locked = true, hasKey = false,
}
lockedDoor.getSquare = door.getSquare
lockedDoor.getObjectIndex = function() return 5 end
lockedDoor.IsOpen = function(self) return self.open end
lockedDoor.isBarricaded = door.isBarricaded
lockedDoor.isObstructed = door.isObstructed
lockedDoor.ToggleDoor = function(self) self.open = true end
lockedDoor.ToggleDoorSilent = function(self) self.open = true end
lockedDoor.syncIsoObject = function() end
setDoorMetadata(lockedDoor, false, false)
local lockedStarted, lockedToken = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", lockedDoor)
assert(lockedStarted == true, "locked door interaction may begin its verified attempt")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(lockedDoor.open == false and lockedDoor.locked == true,
    "locked door without companion key must remain closed and locked")
assert(addon.WorldCoordinator.isReserved("door:11:12:0:locked-front-door") == false,
    "failed locked-door attempt must release its lease")

local keyedDoor = {
    kind = "door", key = "keyed-front-door", square = doorSquare, open = false,
    locked = true, hasKey = true,
}
keyedDoor.getSquare = door.getSquare
keyedDoor.getObjectIndex = function() return 6 end
keyedDoor.IsOpen = function(self) return self.open end
keyedDoor.isBarricaded = door.isBarricaded
keyedDoor.isObstructed = door.isObstructed
keyedDoor.ToggleDoor = function(self) self.open = true end
keyedDoor.ToggleDoorSilent = function(self) self.open = true end
keyedDoor.syncIsoObject = function() end
setDoorMetadata(keyedDoor, false, false)
local keyedStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", keyedDoor)
assert(keyedStarted == true, "door with companion-owned key may begin traversal")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(keyedDoor.open == true and keyedDoor.locked == false,
    "door key check and unlock must use the secondary inventory")

-- An unlock adapter that reports success without clearing the engine lock
-- must not let traversal fall through to the silent door-toggle fallback.
_dualTestLyingUnlock = {
    kind = "door", key = "lying-unlock-door", square = doorSquare, open = false,
    locked = true, hasKey = true,
}
_dualTestLyingUnlock.getSquare = door.getSquare
_dualTestLyingUnlock.getObjectIndex = function() return 61 end
_dualTestLyingUnlock.IsOpen = function(self) return self.open end
_dualTestLyingUnlock.isBarricaded = door.isBarricaded
_dualTestLyingUnlock.isObstructed = door.isObstructed
_dualTestLyingUnlock.ToggleDoor = function(self) self.open = true end
_dualTestLyingUnlock.ToggleDoorSilent = function(self) self.open = true end
_dualTestLyingUnlock.syncIsoObject = function() end
setDoorMetadata(_dualTestLyingUnlock, false, false)
_dualTestOriginalUnlock = BridgeDoors.unlock
BridgeDoors.unlock = function() return true end
_dualTestLyingUnlockStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", _dualTestLyingUnlock)
assert(_dualTestLyingUnlockStarted == true, "lying-unlock test must enter guarded validation")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(_dualTestLyingUnlock.open == false and _dualTestLyingUnlock.locked == true,
    "adapter success without clearing the lock must never open the door")
assert(addon.WorldCoordinator.isReserved("door:11:12:0:lying-unlock-door") == false,
    "failed post-unlock verification must release its resource lease")
BridgeDoors.unlock = _dualTestOriginalUnlock
_dualTestLyingUnlock, _dualTestOriginalUnlock, _dualTestLyingUnlockStarted = nil, nil, nil

local forceLockedDoor = {
    kind = "door", key = "force-locked-door", square = doorSquare, open = false,
    locked = false, hasKey = true,
}
forceLockedDoor.getSquare = door.getSquare
forceLockedDoor.getObjectIndex = function() return 9 end
forceLockedDoor.IsOpen = function(self) return self.open end
forceLockedDoor.isBarricaded = door.isBarricaded
forceLockedDoor.isObstructed = door.isObstructed
setDoorMetadata(forceLockedDoor, true, false)
forceLockedDoor.ToggleDoor = function(self) self.open = true end
local forceLockedStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", forceLockedDoor)
assert(forceLockedStarted == true, "force-locked door may enter validation")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(forceLockedDoor.open == false, "force-locked door must remain closed even with a normal key")

local customLockedDoor = {
    kind = "door", key = "custom-locked-door", square = doorSquare, open = false,
    locked = false, hasKey = true,
}
customLockedDoor.getSquare = door.getSquare
customLockedDoor.getObjectIndex = function() return 10 end
customLockedDoor.IsOpen = function(self) return self.open end
customLockedDoor.isBarricaded = door.isBarricaded
customLockedDoor.isObstructed = door.isObstructed
setDoorMetadata(customLockedDoor, false, true)
customLockedDoor.ToggleDoor = function(self) self.open = true end
local customLockedStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", customLockedDoor)
assert(customLockedStarted == true, "custom-locked door may enter validation")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(customLockedDoor.open == false, "custom lock must not be bypassed by a normal key")

local garageDoor = {
    kind = "door", key = "garage-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
garageDoor.getSquare = door.getSquare
garageDoor.getObjectIndex = function() return 8 end
garageDoor.IsOpen = function(self) return self.open end
garageDoor.isBarricaded = door.isBarricaded
garageDoor.isObstructed = door.isObstructed
garageDoor.ToggleDoor = function(self) self.open = true end
garageDoor.ToggleDoorSilent = function(self) self.open = true end
garageDoor.syncIsoObject = function() end
setDoorMetadata(garageDoor, false, false)
IsoDoor.getGarageDoorIndex = function() return 0 end
local garageStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", garageDoor)
assert(garageStarted == true, "garage door action may enter validation")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(garageDoor.open == false,
    "garage door must remain untouched until vehicle-clearance logic exists")
assert(addon.WorldCoordinator.isReserved("door:11:12:0:garage-door") == false,
    "unsupported garage door must release its resource lease")
IsoDoor.getGarageDoorIndex = function() return -1 end

local window = {
    key = "front-window", square = doorSquare, open = false, smashed = false,
}
window.getSquare = door.getSquare
window.getObjectIndex = function() return 7 end
window.IsOpen = function(self) return self.open end
window.isSmashed = function(self) return self.smashed end
window.isBarricaded = function() return false end
window.isPermaLocked = function() return false end
window.ToggleWindow = function(self, actor) self.open = true end
local windowStarted, windowToken = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "window", window)
assert(windowStarted == true and type(windowToken) == "string", "secondary window action must start")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(window.open == true, "window action must be verified open")
assert(addon.WorldCoordinator.isReserved("window:11:12:0:front-window") == false,
    "completed window action must release its resource lease")

-- Keep this fixture in a separate Lua function to avoid exhausting the
-- lifecycle test chunk's 200-register local-variable limit.
;(function()
-- A JNI coordinate failure during traversal must not escape the update hook.
local unreadablePositionWindow = {
    key = "unreadable-position-window", square = doorSquare,
    open = true, smashed = false,
}
unreadablePositionWindow.getSquare = function(self) return self.square end
unreadablePositionWindow.getObjectIndex = function() return 31 end
unreadablePositionWindow.IsOpen = function(self) return self.open end
unreadablePositionWindow.isSmashed = function(self) return self.smashed end
unreadablePositionWindow.canClimbThrough = function() return true end
local unreadableStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "window_climb", unreadablePositionWindow)
assert(unreadableStarted == true, "position-failure traversal fixture must start")
local originalSecondaryGetX = secondary.getX
secondary.getX = function() error("simulated JNI coordinate failure") end
local unreadableUpdateOK, unreadableUpdateResult = pcall(
    addon.Traversal.update, 2, secondaryId, traversalRecord.generation)
assert(unreadableUpdateOK == true and unreadableUpdateResult == false,
    "unreadable traversal coordinates must fail closed without escaping the update hook")
assert(addon.getControllerState(2).traversal.lastResult == "actor_position_unreadable",
    "traversal diagnostics must identify the unreadable actor position")
assert(addon.WorldCoordinator.isReserved("window:11:12:0:unreadable-position-window") == false,
    "pre-climb position failure must release only its own traversal lease")
secondary.getX = originalSecondaryGetX

-- The coordinator adapter itself may throw during a chunk/registry transition.
-- The controller must fail closed and release only the reservation it already owns.
secondary.x, secondary.y, secondary.z = 11, 11, 0
secondary.square = worldSquare(11, 11, 0)
local throwingCoordinatorWindow = {
    key = "throwing-coordinator-window", square = doorSquare,
    open = true, smashed = false,
}
throwingCoordinatorWindow.getSquare = function(self) return self.square end
throwingCoordinatorWindow.IsOpen = function(self) return self.open end
throwingCoordinatorWindow.canClimbThrough = function() return true end
local coordinatorFailureStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "window_climb", throwingCoordinatorWindow)
assert(coordinatorFailureStarted == true, "coordinator-failure traversal fixture must start")
local originalAcquire = addon.WorldCoordinator.acquire
addon.WorldCoordinator.acquire = function() error("simulated coordinator adapter failure") end
local coordinatorUpdateOK, coordinatorUpdateResult = pcall(
    addon.Traversal.update, 2, secondaryId, traversalRecord.generation)
addon.WorldCoordinator.acquire = originalAcquire
assert(coordinatorUpdateOK == true and coordinatorUpdateResult == false,
    "coordinator acquisition exceptions must not escape traversal update")
assert(addon.getControllerState(2).traversal.lastResult == "coordinator_error",
    "traversal diagnostics must identify coordinator adapter exceptions")
assert(addon.WorldCoordinator.isReserved("window:11:12:0:throwing-coordinator-window") == false,
    "coordinator exception must release the traversal lease already owned by this action")
end)()

-- Low fences and intact open windows use engine-owned climb actions. The addon
-- only tracks identity, lease, action state and completion; it never disables
-- collision or teleports the body.
secondary.x, secondary.y, secondary.z = 11, 11, 0
secondary.square = worldSquare(11, 11, 0)
local lowFence = {
    key = "low-fence", square = worldSquare(11, 12, 0),
}
lowFence.getSquare = function(self) return self.square end
lowFence.getObjectIndex = function() return 15 end
lowFence.getProperties = function()
    return { has = function(_, property) return property == "FenceTypeLow" end }
end
lowFence.isHoppable = function() return true end
lowFence.isTallHoppable = function() return false end
local fenceStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "fence", lowFence)
assert(fenceStarted == true, "low fence traversal must start")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
assert(addon.Traversal.update(2, secondaryId, traversalRecord.generation) == true,
    "low fence update must start the engine climb action")
assert(secondary.action == "climbfence" and secondary.lastClimbDirection == IsoDirections.S,
    "low fence must use the engine climb action with the correct direction")
assert(addon.Traversal.cancel(2, secondaryId, traversalRecord.generation, "test") == false,
    "active engine climb animation must not be cancelled unsafely")
assert(addon.WorldCoordinator.isReserved("fence:11:12:0:low-fence") == true,
    "active climb must retain its obstacle lease until a safe completion point")
assert(addon.getControllerState(2).traversal.phase == "climbing",
    "low fence action must remain owned while the engine animation runs")
assert(addon.setMode(2, "wait") == true, "Wait mode must be accepted during an engine climb")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(secondary)
assert(addon.getControllerState(2).traversal.phase == "climbing",
    "Wait mode must continue observing an active engine climb")
secondary.x, secondary.y = 11.5, 12.5
secondary.square = worldSquare(11, 12, 0)
secondary.action = "idle"
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(secondary)
assert(addon.getControllerState(2).traversal.lastResult == "completed",
    "low fence traversal must complete only after the actor crosses to the other square")
assert(addon.WorldCoordinator.isReserved("fence:11:12:0:low-fence") == false,
    "completed low fence traversal must release its lease")
assert(addon.setMode(2, "follow") == true, "secondary must resume Follow after climb test")

local highFence = {
    key = "high-fence", square = worldSquare(11, 12, 0),
}
highFence.getSquare = function(self) return self.square end
highFence.getObjectIndex = function() return 17 end
highFence.getProperties = function()
    return { has = function(_, property) return property == "FenceTypeHigh" end }
end
highFence.isHoppable = function() return true end
highFence.isTallHoppable = function() return true end
local highFenceStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "fence", highFence)
assert(highFenceStarted == true, "high fence may enter safe validation")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(secondary.action == "idle", "high fence must not invoke the low-fence climb action")
assert(addon.WorldCoordinator.isReserved("fence:11:12:0:high-fence") == false,
    "unsupported high fence must release its lease")

local climbWindow = {
    key = "intact-open-window", square = worldSquare(11, 13, 0), open = true, smashed = false,
}
climbWindow.getSquare = function(self) return self.square end
climbWindow.getObjectIndex = function() return 16 end
climbWindow.IsOpen = function(self) return self.open end
climbWindow.isSmashed = function(self) return self.smashed end
climbWindow.canClimbThrough = function(self, body) return true end
local windowClimbStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "window_climb", climbWindow)
assert(windowClimbStarted == true, "intact open window climb must start")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(secondary.action == "climbwindow", "window climb must use the engine climb animation")
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
secondary.x, secondary.y = 11.5, 13.5
secondary.square = worldSquare(11, 13, 0)
secondary.action = "idle"
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(addon.getControllerState(2).traversal.lastResult == "completed",
    "window climb must complete only after crossing the window")
assert(addon.WorldCoordinator.isReserved("window:11:13:0:intact-open-window") == false,
    "completed window climb must release its lease")

-- If identity becomes unreadable mid-climb, revoke control immediately but keep
-- the obstacle lease until the engine animation can no longer collide with it.
secondary.x, secondary.y, secondary.z = 11.5, 13.5, 0
secondary.square = worldSquare(11, 13, 0)
local invalidatedClimbWindow = {
    key = "identity-loss-window", square = worldSquare(11, 14, 0), open = true, smashed = false,
}
invalidatedClimbWindow.getSquare = function(self) return self.square end
invalidatedClimbWindow.getObjectIndex = function() return 18 end
invalidatedClimbWindow.IsOpen = function(self) return self.open end
invalidatedClimbWindow.isSmashed = function(self) return self.smashed end
invalidatedClimbWindow.canClimbThrough = function() return true end
local invalidatedClimbStarted, invalidatedClimbToken = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "window_climb", invalidatedClimbWindow)
assert(invalidatedClimbStarted == true, "identity-loss climb must start")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
addon.Traversal.update(2, secondaryId, traversalRecord.generation)
assert(secondary.action == "climbwindow", "identity-loss scenario must be in engine climb animation")
local invalidatedClimbKey = "window:11:14:0:identity-loss-window"
local savedIdReader = secondary.getPersistentOutfitID
secondary.getPersistentOutfitID = function() error("identity lost during climb") end
local _, invalidatedClimbStatus = addon.Registry.resolve(2)
assert(invalidatedClimbStatus == "unreadable", "identity loss must block controller access")
assert(addon.WorldCoordinator.isReserved(invalidatedClimbKey) == true,
    "identity loss during climb must retain a short-lived obstacle lease")
secondary.getPersistentOutfitID = savedIdReader
local climbRecovered, climbRecoveredStatus = addon.Registry.resolve(2)
assert(climbRecoveredStatus == "loaded" and climbRecovered.generation > traversalRecord.generation,
    "actor identity must recover with a new generation after climb")
traversalRecord = climbRecovered
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation,
    invalidatedClimbToken, "traversal:window") == false,
    "identity loss must revoke the old climb action token")
assert(addon.Traversal.start(2, secondaryId, climbRecovered.generation,
    "window_climb", invalidatedClimbWindow) == false,
    "controller must not start another action while the engine is still climbing")
secondary.action = "idle"
secondary.x, secondary.y = 11.5, 14.5
secondary.square = worldSquare(11, 14, 0)
addon.WorldCoordinator.release(invalidatedClimbKey, tostring(secondaryId), "traversal:window",
    addon.WorldCoordinator._leases[invalidatedClimbKey].token)
secondary.x, secondary.y, secondary.z = 11, 11, 0
secondary.square = {}

local yieldDoor = {
    kind = "door", key = "yield-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
yieldDoor.getSquare = door.getSquare
yieldDoor.getObjectIndex = function() return 12 end
yieldDoor.IsOpen = function(self) return self.open end
yieldDoor.isBarricaded = door.isBarricaded
yieldDoor.isObstructed = door.isObstructed
yieldDoor.ToggleDoor = function(self) self.open = true end
setDoorMetadata(yieldDoor, false, false)
local yieldStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", yieldDoor)
assert(yieldStarted == true, "yield test traversal must start")
secondary.action = "attack"
assert(addon.Traversal.update(2, secondaryId, traversalRecord.generation) == false,
    "traversal must yield when a foreign action takes control")
secondary.action = nil
assert(yieldDoor.open == false, "yielded traversal must not mutate the door")
assert(addon.WorldCoordinator.isReserved("door:11:12:0:yield-door") == false,
    "yielded traversal must release its own lease")

local movedDoor = {
    kind = "door", key = "moved-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
movedDoor.getSquare = function(self) return self.square end
movedDoor.getObjectIndex = function() return 13 end
movedDoor.IsOpen = function(self) return self.open end
movedDoor.isBarricaded = door.isBarricaded
movedDoor.isObstructed = door.isObstructed
movedDoor.ToggleDoor = function(self) self.open = true end
setDoorMetadata(movedDoor, false, false)
local movedStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", movedDoor)
assert(movedStarted == true, "moving-target test traversal must start")
movedDoor.square = worldSquare(12, 12, 0)
assert(addon.Traversal.update(2, secondaryId, traversalRecord.generation) == false,
    "traversal must cancel if the target changes square")
assert(movedDoor.open == false, "changed target must not be toggled")
assert(addon.WorldCoordinator.isReserved("door:11:12:0:moved-door") == false,
    "changed target must release its lease")

do
local leaseDoor = {
    kind = "door", key = "lease-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
leaseDoor.getSquare = door.getSquare
leaseDoor.getObjectIndex = function() return 14 end
leaseDoor.IsOpen = function(self) return self.open end
leaseDoor.isBarricaded = door.isBarricaded
leaseDoor.isObstructed = door.isObstructed
leaseDoor.ToggleDoor = function(self) self.open = true end
setDoorMetadata(leaseDoor, false, false)
local leaseStarted = addon.Traversal.start(
    2, secondaryId, traversalRecord.generation, "door", leaseDoor)
assert(leaseStarted == true, "lease-steal test traversal must start")
local leaseDoorKey = "door:11:12:0:lease-door"
addon.WorldCoordinator._leases[leaseDoorKey].expiresAt = clock - 1
local foreignLeaseOK, _, foreignLeaseToken = addon.WorldCoordinator.acquire(
    leaseDoorKey, "other-actor", "other-task", 5000)
assert(foreignLeaseOK == true and foreignLeaseToken ~= nil,
    "test actor must acquire an expired traversal resource")
assert(addon.Traversal.update(2, secondaryId, traversalRecord.generation) == false,
    "secondary must cancel when another actor owns the renewed resource lease")
local stillReserved, reservedOwner = addon.WorldCoordinator.isReserved(leaseDoorKey)
assert(stillReserved == true and reservedOwner == "other-actor",
    "secondary cleanup must never release another actor's lease")
addon.WorldCoordinator.release(leaseDoorKey, "other-actor", "other-task", foreignLeaseToken)
end

assert(addon.Traversal.start(1, 1, 1, "door", door) == false,
    "primary slot must remain outside addon-owned traversal")

-- Action ownership is bound to persistent ID + generation + unique token.
local actionOK, actionToken = addon.Registry.beginAction(
    2, secondaryId, traversalRecord.generation, "job:cleanup", "cleanup", 5000)
assert(actionOK == true and type(actionToken) == "string", "actor action must start")
assert(addon.Registry.beginAction(2, nil, nil, "combat", "attack", 5000) == false,
    "action start must reject an unpinned actor identity")
assert(addon.Registry.validateAction(2, nil, nil, actionToken, "job:cleanup") == false,
    "action validation must reject an unpinned actor identity")
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation, actionToken, "job:cleanup") == true,
    "exact action owner must validate")
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation, actionToken) == false,
    "action validation must require its owning controller")
assert(addon.Registry.beginAction(2, secondaryId, traversalRecord.generation, "combat", "attack", 5000) == false,
    "one actor must not own conflicting simultaneous primary actions")
assert(addon.Registry.finishAction(2, secondaryId, traversalRecord.generation, actionToken, "combat") == false,
    "another controller must not finish an action it does not own")
assert(addon.Registry.finishAction(2, secondaryId, traversalRecord.generation, actionToken .. ":spoof", "job:cleanup") == false,
    "a forged action token must not finish the active action")
local renewed, renewedUntil = addon.Registry.renewAction(
    2, secondaryId, traversalRecord.generation, actionToken, "job:cleanup", 6000)
assert(renewed == true and renewedUntil > clock, "action owner must be able to renew its lease")
assert(addon.Registry.finishAction(2, secondaryId, traversalRecord.generation, actionToken, "job:cleanup") == true,
    "exact owner must finish its own action")
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation, actionToken, "job:cleanup") == false,
    "completed action token must not be reusable")
local expiringOK, expiringToken = addon.Registry.beginAction(
    2, secondaryId, traversalRecord.generation, "traversal:door", "open_door", 250)
assert(expiringOK == true, "bounded action timeout must be accepted")
clock = clock + 251
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation, expiringToken, "traversal:door") == false,
    "expired action token must be rejected")
assert(addon.getControllerState(2).control.lastActionStatus == "expired",
    "expired action must be visible in diagnostic snapshot")
assert(addon.Registry.beginAction(1, 1, 1, "test", "primary", 1000) == false,
    "upstream primary must reject addon-owned actions")

-- A throwing engine timestamp API must not escape the controller update path.
do
local originalTimestampReader, originalBridgeTick = getTimestampMs, Bridge.tick
getTimestampMs = function() error("simulated timestamp API failure") end
Bridge.tick = 100
local fallbackActionOK, fallbackActionToken = addon.Registry.beginAction(
    2, secondaryId, traversalRecord.generation, "clock:fallback", "guard_test", 5000)
assert(fallbackActionOK == true, "controller clock must fall back to a valid engine tick")
assert(addon.Registry.validateAction(2, secondaryId, traversalRecord.generation,
    fallbackActionToken, "clock:fallback") == true,
    "fallback clock must keep action validation coherent")
assert(addon.Registry.finishAction(2, secondaryId, traversalRecord.generation,
    fallbackActionToken, "clock:fallback") == true,
    "fallback-clock action must finish normally")
getTimestampMs, Bridge.tick = originalTimestampReader, originalBridgeTick
end

-- Action leases must fail closed when both monotonic clocks are unavailable.
do
    local originalTimestampReader, originalBridgeTick = getTimestampMs, Bridge.tick
    local heldOK, heldToken = addon.Registry.beginAction(
        2, secondaryId, traversalRecord.generation, "clock:strict", "guard_test", 5000)
    assert(heldOK == true, "strict-clock test must acquire its initial action")
    getTimestampMs = function() error("simulated unavailable timestamp API") end
    Bridge.tick = nil
    local noClockOK, noClockReason = addon.Registry.beginAction(
        2, secondaryId, traversalRecord.generation, "clock:missing", "guard_test", 5000)
    assert(noClockOK == false and noClockReason == "monotonic clock unavailable",
        "action acquisition must fail closed without either monotonic clock")
    local validateOK, validateReason = addon.Registry.validateAction(
        2, secondaryId, traversalRecord.generation, heldToken, "clock:strict")
    assert(validateOK == false and validateReason == "monotonic clock unavailable",
        "action validation must not treat a missing clock as time zero")
    assert(addon.getControllerState(2).control.hasActiveAction == true,
        "unreadable time must not silently expire or erase an existing action lock")
    getTimestampMs, Bridge.tick = originalTimestampReader, originalBridgeTick
    assert(addon.Registry.finishAction(2, secondaryId, traversalRecord.generation,
        heldToken, "clock:strict") == true,
        "the exact action owner must be able to close the preserved lock after clock recovery")
end

-- Corrupt or exhausted action token counters must not be coerced/reset into reuse.
do
    local context = addon.Registry.getContext(2, secondaryId, traversalRecord.generation)
    local originalCounter = context.control.nextActionToken
    context.control.nextActionToken = 1 / 0
    local badCounterOK, badCounterReason = addon.Registry.beginAction(
        2, secondaryId, traversalRecord.generation, "counter:bad", "guard_test", 5000)
    assert(badCounterOK == false and badCounterReason == "action token counter is corrupt",
        "non-finite action token counters must fail closed")
    assert(context.control.action == nil,
        "counter corruption must not create an action with a reused token")
    context.control.nextActionToken = 9007199254740000
    local exhaustedOK, exhaustedReason = addon.Registry.beginAction(
        2, secondaryId, traversalRecord.generation, "counter:full", "guard_test", 5000)
    assert(exhaustedOK == false and exhaustedReason == "action token space exhausted",
        "exhausted action token space must not lose integer precision or reuse tokens")
    context.control.nextActionToken = originalCounter
end

-- Corrupt actor action state and coercible clock strings must fail closed.
do
    local context = addon.Registry.getContext(2, secondaryId, traversalRecord.generation)
    context.control = nil
    local corruptGeneration = traversalRecord.generation
    local noControlOK, noControlReason = addon.Registry.beginAction(
        2, secondaryId, corruptGeneration, "context:missing", "guard_test", 5000)
    assert(noControlOK == false and noControlReason == "unreadable",
        "corrupt actor control context must invalidate safely instead of throwing")
    local recoveredRecord, recoveredStatus = addon.Registry.resolve(2)
    assert(recoveredStatus == "loaded" and recoveredRecord.generation > corruptGeneration,
        "corrupt actor control context must recover only under a fresh generation")
    traversalRecord = recoveredRecord
    context = addon.Registry.getContext(2, secondaryId, traversalRecord.generation)
    assert(type(context.control) == "table" and context.control.action == nil,
        "recovered actor must receive a fresh action context without stale locks")

    context.identity = false
    local badIdentityRecord, badIdentityStatus = addon.Registry.resolve(2)
    assert(badIdentityStatus == "unreadable" and badIdentityRecord.body == nil,
        "non-table actor identity metadata must invalidate instead of being indexed")
    local recoveredIdentityRecord, recoveredIdentityStatus = addon.Registry.resolve(2)
    assert(recoveredIdentityStatus == "loaded"
        and recoveredIdentityRecord.generation > traversalRecord.generation,
        "malformed identity metadata must recover only with a fresh generation")
    traversalRecord = recoveredIdentityRecord
    context = addon.Registry.getContext(2, secondaryId, traversalRecord.generation)
    assert(type(context.identity) == "table" and context.identity.slot == 2,
        "identity recovery must rebuild the canonical actor identity table")

    local originalTimestampReader, originalBridgeTick = getTimestampMs, Bridge.tick
    getTimestampMs = function() return "123456" end
    Bridge.tick = "10"
    local stringClockOK, stringClockReason = addon.Registry.beginAction(
        2, secondaryId, traversalRecord.generation, "clock:string", "guard_test", 5000)
    assert(stringClockOK == false and stringClockReason == "monotonic clock unavailable",
        "numeric strings must not be accepted as monotonic clock authority")
    getTimestampMs, Bridge.tick = originalTimestampReader, originalBridgeTick
end

-- A JNI identity read failure must block control instead of guessing.
local originalSecondaryIdReader = secondary.getPersistentOutfitID
secondary.getPersistentOutfitID = function() error("simulated identity JNI failure") end
local unreadableRecord, unreadableStatus = addon.Registry.resolve(2)
assert(unreadableStatus == "unreadable" and unreadableRecord.body == nil,
    "unreadable identity must fail closed")
secondary.getPersistentOutfitID = originalSecondaryIdReader
local readableAgain, readableStatus = addon.Registry.resolve(2)
assert(readableStatus == "loaded" and readableAgain.body == secondary
    and readableAgain.generation > staleGeneration,
    "identity recovery must issue a fresh generation token")

-- Identity invalidation must revoke actor actions and all target leases for that
-- exact owner, then permit a fresh action after the same identity is readable.
local leaseKey = "door:21:22:0:front-door"
local leaseOK = addon.WorldCoordinator.acquire(leaseKey, tostring(secondaryId), "traversal:door", 5000)
assert(leaseOK == true, "secondary must be able to reserve a world target")
local activeActionOK, activeActionToken = addon.Registry.beginAction(
    2, secondaryId, readableAgain.generation, "traversal:door", "open_door", 5000)
assert(activeActionOK == true, "secondary traversal action must start")
local failingIdReader = secondary.getPersistentOutfitID
secondary.getPersistentOutfitID = function() error("temporary JNI identity failure") end
local failedResolve, failedStatus = addon.Registry.resolve(2)
assert(failedStatus == "unreadable" and failedResolve.body == nil,
    "identity read failure must invalidate the loaded actor")
assert(addon.WorldCoordinator.isReserved(leaseKey) == false,
    "identity invalidation must release all world leases owned by that actor")
assert(addon.Registry.validateAction(2, secondaryId, readableAgain.generation,
    activeActionToken, "traversal:door") == false,
    "identity invalidation must revoke the active action token")
secondary.getPersistentOutfitID = failingIdReader
local recoveredIdentity, recoveredIdentityStatus = addon.Registry.resolve(2)
assert(recoveredIdentityStatus == "loaded" and recoveredIdentity.generation > readableAgain.generation,
    "identity recovery must create a fresh generation")
local freshActionOK, freshActionToken = addon.Registry.beginAction(
    2, secondaryId, recoveredIdentity.generation, "traversal:door", "open_door", 5000)
assert(freshActionOK == true, "invalidated action must not block a fresh action after recovery")
assert(addon.Registry.cancelAction(2, secondaryId, recoveredIdentity.generation,
    freshActionToken, "traversal:door") == true, "fresh recovery action must cancel cleanly")

-- A stale wrapper reporting dead without a loaded square is not proof of death.
local originalPrimarySquare = primary.square
primary.dead = true
primary.square = nil
local staleDeadRecord, staleDeadStatus = addon.Registry.resolve(1)
assert(staleDeadStatus == "saved-unloaded" and staleDeadRecord.body == nil,
    "dead stale wrapper without a loaded square must not be confirmed dead")
assert(Bridge.store.bodyId == 1, "unconfirmed stale-wrapper death must retain primary identity")
primary.dead = false
primary.square = originalPrimarySquare
assert(addon.Registry.resolve(1) ~= nil, "primary identity must recover after its square returns")

local originalSecondarySquare = secondary.square
secondary.dead = true
local deadRecord, deadStatus = addon.Registry.resolve(2)
assert(deadStatus == "dead-confirmed" and deadRecord.body == nil,
    "dead body with an exact ID and loaded square must be confirmed dead")
assert(Bridge.store.dualCompanionBodyId == secondaryId,
    "registry death classification must not clear the saved secondary ID")
secondary.dead = false
secondary.square = originalSecondarySquare
local revivedRecord, revivedStatus = addon.Registry.resolve(2)
assert(revivedStatus == "loaded" and revivedRecord.body == secondary,
    "readable live identity must recover after a transient dead-state test")

-- A secondary ID that collides with the primary must never bind to the primary.
local originalSecondarySavedId = Bridge.store.dualCompanionBodyId
Bridge.store.dualCompanionBodyId = Bridge.store.bodyId
local crossSlotRecord, crossSlotStatus = addon.Registry.resolve(2)
assert(crossSlotStatus == "ambiguous" and crossSlotRecord.body == nil,
    "cross-slot persistent identity collision must fail closed")
Bridge.store.dualCompanionBodyId = originalSecondarySavedId
local collisionRecovered, collisionRecoveredStatus = addon.Registry.resolve(2)
assert(collisionRecoveredStatus == "loaded" and collisionRecovered.body == secondary,
    "restoring the exact secondary ID must recover its own body")
local preUnloadActionOK, preUnloadActionToken = addon.Registry.beginAction(
    2, secondaryId, collisionRecovered.generation, "jobs:cleanup", "clean", 5000)
assert(preUnloadActionOK == true, "actor action must start before chunk unload")

-- Each companion receives a distinct controller context. The public inspection
-- API returns copies, not mutable references into either controller.
local primaryControllers = addon.getControllerState(1)
local secondaryControllers = addon.getControllerState(2)
assert(primaryControllers ~= nil and primaryControllers.role == "primary-readonly", "primary context must be inspection-only")
assert(primaryControllers.mode == "stock", "primary snapshot must not inherit secondary mode")
assert(primaryControllers.formation.slot == "stock", "primary formation must remain stock-owned")
assert(secondaryControllers ~= nil and secondaryControllers.role == "secondary", "secondary context must be independently owned")
assert(primaryControllers.combat ~= secondaryControllers.combat, "combat snapshots must not alias")
assert(primaryControllers.task ~= secondaryControllers.task, "task snapshots must not alias")
assert(primaryControllers.inventory ~= secondaryControllers.inventory, "inventory snapshots must not alias")
assert(primaryControllers.appearance ~= secondaryControllers.appearance, "appearance snapshots must not alias")
assert(primaryControllers.traversal ~= secondaryControllers.traversal, "traversal snapshots must not alias")
assert(primaryControllers.formation ~= secondaryControllers.formation, "formation snapshots must not alias")
primaryControllers.combat.mode = "aggressive"
primaryControllers.formation.slot = "left"
local secondaryControllersAgain = addon.getControllerState(2)
assert(secondaryControllersAgain.combat.mode == "defend", "primary combat snapshot mutation must not affect secondary")
assert(secondaryControllersAgain.formation.slot == "right", "primary formation snapshot mutation must not affect secondary")
assert(addon.setFormationSlot(1, "left") == false, "addon must not change primary formation")
assert(addon.setFormationSlot(2, "left") == true, "secondary left formation must be accepted")
assert(addon.getControllerState(2).formation.slot == "left", "left formation must be visible in secondary context")
assert(addon.setFormationSlot(2, "rear") == true, "secondary rear formation must be accepted")
assert(addon.getControllerState(2).formation.slot == "rear", "rear formation must be visible in secondary context")
assert(Bridge.store.dualCompanionFormationSlot == "rear", "formation selection must persist in primary save store")
assert(addon.setFormationSlot(2, "invalid") == false, "invalid formation slot must be rejected")

assert(addon.setMode(2, "wait") == true, "Wait mode must persist")
local beforeOriginal = originalUpdateCalls
Bridge.onZombieUpdate(secondary)
assert(originalUpdateCalls == beforeOriginal, "secondary update must bypass singleton primary AI")
assert(Bridge.onZombieUpdate(primary) == nil, "primary update must still reach original handler")
assert(originalUpdateCalls == beforeOriginal + 1, "primary update must reach original exactly once")

-- Ordinary zombies must not pay a persistent-ID JNI lookup on every update.
local unrelated = makeBody(500, 15, 15)
local unrelatedIdReads = 0
unrelated.getPersistentOutfitID = function()
    unrelatedIdReads = unrelatedIdReads + 1
    return unrelated.id
end
local beforeUnrelatedUpdate = originalUpdateCalls
Bridge.onZombieUpdate(unrelated)
assert(originalUpdateCalls == beforeUnrelatedUpdate + 1, "unregistered zombie must retain original update routing")
assert(unrelatedIdReads == 0, "ordinary zombie update must not query persistent outfit ID")

assert(addon.setMode(2, "follow") == true, "Follow mode must resume")
Bridge.onZombieUpdate(secondary)
local updates = secondary.pathUpdates
Bridge.onZombieUpdate(secondary)
assert(secondary.pathUpdates == updates, "secondary path behavior must not update twice in one Bridge tick")
secondary.action = "climb"
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(secondary)
assert(secondary.pathUpdates == updates, "Follow must yield to a climb/action state")
secondary.action = "idle"
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(secondary)
assert(secondary.pathUpdates == updates + 1, "secondary path behavior must advance after the action yields")


-- Formation endpoint selection must use the engine stand-square validator and
-- maintain clearance from both the owner and the primary companion.
do
    local goal = secondary.lastGoal
    assert(type(goal) == "table", "Follow must establish a formation destination")
    local ownerDistance = math.sqrt((goal[1] - player.x)^2 + (goal[2] - player.y)^2)
    local primaryDistance = math.sqrt((goal[1] - primary.x)^2 + (goal[2] - primary.y)^2)
    assert(ownerDistance >= 1.0, "formation goal must not overlap the player")
    assert(primaryDistance >= 1.45, "formation goal must preserve primary-companion clearance")
    local originalStandValidator = Bridge.standSquareOk
    local beforeBlockedCalls = secondary.pathCalls
    Bridge.standSquareOk = function() return false end
    Bridge.tick = Bridge.tick + 1
    local blockedOK, blockedError = pcall(Bridge.onZombieUpdate, secondary)
    assert(blockedOK == true, "blocked formation candidate scan must not throw: " .. tostring(blockedError))
    assert(secondary.pathCalls == beforeBlockedCalls,
        "formation must not request a path when every stand square is rejected")
    assert(addon.getControllerState(2).formation.lastGoalFailure == "no safe formation stand square",
        "formation diagnostics must expose the no-safe-square condition")
    Bridge.standSquareOk = function() error("simulated stand-square JNI failure") end
    Bridge.tick = Bridge.tick + 1
    local unreadableOK, unreadableError = pcall(Bridge.onZombieUpdate, secondary)
    assert(unreadableOK == true,
        "throwing stand-square validation must not escape the update hook: " .. tostring(unreadableError))
    assert(secondary.pathCalls == beforeBlockedCalls,
        "unreadable stand-square validation must not issue a path")
    Bridge.standSquareOk = originalStandValidator
    Bridge.tick = Bridge.tick + 1
    Bridge.onZombieUpdate(secondary)
    assert(secondary.pathCalls > beforeBlockedCalls,
        "Follow must recover when the engine stand-square validator becomes readable")

    -- A faulty/stale grid lookup must not accept a square from another floor.
    local beforeWrongFloorCalls = secondary.pathCalls
    local originalGridLookup = cell.getGridSquare
    cell.getGridSquare = function(_, x, y, z)
        square.x, square.y, square.z = x, y, z + 1
        return square
    end
    Bridge.tick = Bridge.tick + 1
    local wrongFloorOK, wrongFloorError = pcall(Bridge.onZombieUpdate, secondary)
    assert(wrongFloorOK == true,
        "wrong-floor candidate rejection must not throw: " .. tostring(wrongFloorError))
    assert(secondary.pathCalls == beforeWrongFloorCalls,
        "formation must not route to a grid square returned from another floor")
    assert(addon.getControllerState(2).formation.lastGoalFailure == "no safe formation stand square",
        "wrong-floor lookup must produce a safe no-square diagnostic")

    -- A lookup that returns a neighboring tile at the requested floor is
    -- equally invalid; validate coordinates, not only the Z level.
    cell.getGridSquare = function(_, x, y, z)
        square.x, square.y, square.z = x + 1, y, z
        return square
    end
    Bridge.tick = Bridge.tick + 1
    local wrongTileOK, wrongTileError = pcall(Bridge.onZombieUpdate, secondary)
    assert(wrongTileOK == true,
        "wrong-tile candidate rejection must not throw: " .. tostring(wrongTileError))
    assert(secondary.pathCalls == beforeWrongFloorCalls,
        "formation must not route to a square returned for a neighboring tile")
    assert(addon.getControllerState(2).formation.lastGoalFailure == "no safe formation stand square",
        "wrong-tile lookup must produce a safe no-square diagnostic")

    -- The primary is only a horizontal collision constraint when it shares
    -- the owner's floor; vertically separated bodies must not block each other.
    cell.getGridSquare = originalGridLookup
    local originalPrimaryZ = primary.z
    primary.z = 1
    Bridge.tick = Bridge.tick + 1
    local otherFloorOK, otherFloorError = pcall(Bridge.onZombieUpdate, secondary)
    assert(otherFloorOK == true,
        "different-floor primary handling must not throw: " .. tostring(otherFloorError))
    assert(secondary.pathCalls > beforeWrongFloorCalls,
        "a primary on another floor must not block a valid formation square")
    primary.z = originalPrimaryZ
end


do
-- Formation must fail closed rather than throw or issue a path when either
-- actor position becomes unreadable during a chunk/JNI transition.
local originalSecondaryGetX = secondary.getX
local pathUpdatesBeforeBadFormation = secondary.pathUpdates
secondary.getX = function() error("simulated secondary position JNI failure") end
Bridge.tick = Bridge.tick + 1
local badFormationOK, badFormationError = pcall(Bridge.onZombieUpdate, secondary)
assert(badFormationOK == true,
    "unreadable secondary position must not escape the update hook: " .. tostring(badFormationError))
assert(secondary.pathUpdates == pathUpdatesBeforeBadFormation,
    "formation must not advance a route when the secondary position is unreadable")
assert(string.find(addon.getControllerState(2).formation.lastGoalFailure or "", "secondary", 1, true) ~= nil,
    "formation diagnostic snapshot must expose the secondary position failure")
secondary.getX = originalSecondaryGetX

local originalPlayerGetX = player.getX
local pathUpdatesBeforeBadOwner = secondary.pathUpdates
player.getX = function() error("simulated owner position JNI failure") end
Bridge.tick = Bridge.tick + 1
local badOwnerFormationOK, badOwnerFormationError = pcall(Bridge.onZombieUpdate, secondary)
assert(badOwnerFormationOK == true,
    "unreadable owner position must not escape the update hook: " .. tostring(badOwnerFormationError))
assert(secondary.pathUpdates == pathUpdatesBeforeBadOwner,
    "formation must not advance a route when the owner position is unreadable")
assert(string.find(addon.getControllerState(2).formation.lastGoalFailure or "", "owner", 1, true) ~= nil,
    "formation diagnostic snapshot must expose the owner position failure")
player.getX = originalPlayerGetX
end

do
-- An unreadable primary lifecycle state must never be treated as permission
-- to ignore primary-companion collision clearance during Follow.
local originalPrimaryIsDead = primary.isDead
local originalPrimaryGetX = primary.getX
local beforeUnknownPrimaryLifecycle = secondary.pathUpdates
primary.isDead = function() error("simulated primary lifecycle JNI failure during formation") end
Bridge.tick = Bridge.tick + 1
local unknownPrimaryLifeOK, unknownPrimaryLifeError = pcall(Bridge.onZombieUpdate, secondary)
assert(unknownPrimaryLifeOK == true,
    "unknown primary lifecycle during formation must not escape update hook: " .. tostring(unknownPrimaryLifeError))
assert(secondary.pathUpdates == beforeUnknownPrimaryLifecycle,
    "formation must not advance a path when primary lifecycle is unreadable")
assert(addon.getControllerState(2).formation.lastGoalFailure == "primary lifecycle unreadable",
    "formation must report unreadable primary lifecycle instead of silently ignoring it")
primary.isDead = originalPrimaryIsDead

local beforeUnknownPrimarySquare = secondary.pathUpdates
primary.getCurrentSquare = function() error("simulated primary square JNI failure during formation") end
Bridge.tick = Bridge.tick + 1
local unknownPrimarySquareOK, unknownPrimarySquareError = pcall(Bridge.onZombieUpdate, secondary)
assert(unknownPrimarySquareOK == true,
    "unknown primary square during formation must not escape update hook: " .. tostring(unknownPrimarySquareError))
assert(secondary.pathUpdates == beforeUnknownPrimarySquare,
    "formation must not advance a path when primary square is unreadable")
assert(addon.getControllerState(2).formation.lastGoalFailure == "primary square unreadable",
    "formation must expose primary square read failure")
primary.getCurrentSquare = function() return primary.square end

local beforeUnknownPrimaryPosition = secondary.pathUpdates
primary.getX = function() error("simulated primary coordinate JNI failure during formation") end
Bridge.tick = Bridge.tick + 1
local unknownPrimaryPositionOK, unknownPrimaryPositionError = pcall(Bridge.onZombieUpdate, secondary)
assert(unknownPrimaryPositionOK == true,
    "unknown primary coordinates during formation must not escape update hook: " .. tostring(unknownPrimaryPositionError))
assert(secondary.pathUpdates == beforeUnknownPrimaryPosition,
    "formation must not advance a path when primary coordinates are unreadable")
assert(addon.getControllerState(2).formation.lastGoalFailure == "primary position unreadable",
    "formation must expose primary coordinate read failure")
primary.getX = originalPrimaryGetX
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(secondary)
assert(secondary.pathUpdates > beforeUnknownPrimaryPosition,
    "formation must resume after primary lifecycle/square/coordinates recover")

-- A confirmed-dead primary that still has a loaded square remains a physical
-- clearance constraint until its world object is actually removed.
primary.dead = true
Bridge.tick = Bridge.tick + 1
local deadPrimaryOK, deadPrimaryError = pcall(Bridge.onZombieUpdate, secondary)
assert(deadPrimaryOK == true,
    "confirmed-dead primary with a loaded square must not break formation: " .. tostring(deadPrimaryError))
local deadPrimaryGoal = secondary.lastGoal
assert(type(deadPrimaryGoal) == "table"
        and math.sqrt((deadPrimaryGoal[1] - primary.x)^2 + (deadPrimaryGoal[2] - primary.y)^2) >= 1.45,
    "confirmed-dead primary still present in the world must retain stand-square clearance")
primary.dead = false

-- The primary position is sampled once per Follow update and reused by goal,
-- overlap and stand-square arbitration. This avoids repeated JNI reads and
-- inconsistent coordinates if the primary moves between helper calls.
local primaryCoordinateReads = 0
local sampledPrimaryGetX = primary.getX
primary.getX = function()
    primaryCoordinateReads = primaryCoordinateReads + 1
    return sampledPrimaryGetX()
end
Bridge.tick = Bridge.tick + 1
local snapshotTickOK, snapshotTickError = pcall(Bridge.onZombieUpdate, secondary)
assert(snapshotTickOK == true,
    "single-snapshot formation update must not escape update hook: " .. tostring(snapshotTickError))
assert(primaryCoordinateReads == 1,
    "formation must reuse one primary coordinate snapshot per secondary update")
primary.getX = sampledPrimaryGetX
end

local adoptBefore = originalAdoptCalls
assert(Bridge.adoptServerBody(secondary) == false, "secondary must never enter the singleton adoption pipeline")
assert(Bridge.body == originalPrimary, "attempted secondary adoption must not replace the primary body")
assert(originalAdoptCalls == adoptBefore, "blocked secondary adoption must not call the original adopter")
local filtered = Bridge.adoptServerBody(primary)
assert(#filtered == 1 and filtered[1].z == primary, "adoption guard must hide only the exact secondary")
assert(Bridge.body == originalPrimary, "normal primary adoption must remain functional")
cleanupProbe = secondary
assert(Bridge.sweepStaleBodies() == true, "cleanup wrapper must preserve original return")
assert(BridgeData.foreign == originalForeign, "cleanup wrapper must restore foreign predicate")
assert(Bridge.dropStale(secondaryId, nil, nil, nil, nil) == 0, "dropStale must protect saved secondary ID")

-- Unknown vehicle state must fail closed and leave the body and saved ID intact.
secondary.getVehicle = function() error("simulated JNI read failure") end
local removed, removeMessage = addon.removeSecond()
assert(removed == false, "removal must fail when vehicle state is unreadable")
assert(Bridge.store.dualCompanionBodyId == secondaryId, "failed removal must retain saved identity")
assert(secondary.removed == false, "failed removal must not remove the body")
secondary.getVehicle = function() return nil end

-- Simulate an unloaded chunk and a recreated Java wrapper with the same saved ID.
assert(addon.setMode(2, "wait") == true, "Wait mode must survive a chunk transition")
for i = #world, 1, -1 do
    if world[i] == secondary then table.remove(world, i) end
end
secondary.square = nil
assert(addon.spawnSecond() == false, "an off-chunk saved identity must block duplicate spawning")
local unloadedRecord, unloadedStatus = addon.Registry.resolve(2)
assert(unloadedStatus == "saved-unloaded" and unloadedRecord.body == nil,
    "unloaded identity must be retained without selecting a stale Java wrapper")
assert(addon.Registry.getContext(2, secondaryId, staleGeneration) == nil,
    "chunk unload must invalidate the prior actor generation")
assert(addon.Registry.validateAction(2, secondaryId, collisionRecovered.generation,
    preUnloadActionToken, "jobs:cleanup") == false,
    "chunk unload must invalidate active action callbacks")

local reloaded = makeBody(secondaryId, 11, 11)
reloaded.data.notAloneBody = true
world[#world + 1] = reloaded
for _, fn in ipairs(callbacks.create) do fn(reloaded) end
assert(reloaded.data.DualCompanionSecondary == true, "OnZombieCreate must restore the exact secondary marker")
assert(reloaded.data.DualCompanionMode == "wait", "OnZombieCreate must restore the saved mode")
local reloadedRecord, reloadedStatus = addon.Registry.resolve(2)
assert(reloadedStatus == "loaded" and reloadedRecord.body == reloaded,
    "registry must bind the recreated wrapper by exact persistent ID")
assert(reloadedRecord.generation > staleGeneration,
    "recreated wrapper must receive a new generation token")
assert(addon.Registry.validateAction(2, secondaryId, collisionRecovered.generation,
    preUnloadActionToken, "jobs:cleanup") == false,
    "old action callback must remain invalid after wrapper recreation")
assert(addon.Registry.isCurrent(2, secondaryId, reloadedRecord.generation, reloaded) == true,
    "current actor generation must validate")
assert(addon.Registry.isCurrent(2, secondaryId, staleGeneration, reloaded) == false,
    "stale actor generation must not validate")
assert(addon.setMode(2, "follow") == true, "recreated secondary must resume before path arbitration test")

-- Duplicate IDs must block control instead of selecting whichever body is first.
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCalls > 0, "secondary should have an active path before duplicate-identity test")
local routeSnapshot = addon.getControllerState(2).movement
assert(routeSnapshot.ownerSlot == 2 and routeSnapshot.ownerGeneration == reloadedRecord.generation,
    "live route must be bound to the exact secondary actor generation")
assert(routeSnapshot.routeStatus == "moving" and routeSnapshot.routeRevision >= 1,
    "successful engine path request must advance the actor-owned route state machine")
local Movement = addon.MovementController
local routeProbe = { active = false, abortPending = false }
local routeOwner = { slot = 2, persistentId = secondaryId, generation = reloadedRecord.generation }
assert(Movement.bind(routeProbe, { slot = 1, persistentId = secondaryId,
    generation = reloadedRecord.generation }) == false,
    "route controller must reject the primary actor slot")
assert(Movement.bind(routeProbe, { slot = 2, persistentId = secondaryId,
    generation = tostring(reloadedRecord.generation) }) == false,
    "route controller must reject numeric-string actor generations")
assert(Movement.bind(routeProbe, routeOwner) == true, "route controller must bind a valid actor identity")
assert(Movement.owns(routeProbe, routeOwner) == true, "route ownership must validate exact actor generation")
assert(Movement.requested(routeProbe, clock) == false and routeProbe.active == false,
    "route controller must not activate an engine route before a destination is committed")
assert(Movement.setGoal(routeProbe, 10, 11, 0.5) == false,
    "route controller must reject fractional floor coordinates")
assert(Movement.setGoal(routeProbe, 10, 11, 0 / 0) == false,
    "route controller must reject NaN floor coordinates")
assert(Movement.setGoal(routeProbe, "10", 11, 0) == false,
    "route controller must reject numeric-string world coordinates")
assert(Movement.requested(routeProbe, tostring(clock)) == false,
    "route controller must reject numeric-string request timestamps")
assert(Movement.setGoal(routeProbe, 10, 11, 0) == true, "route controller must accept finite world coordinates")
assert(Movement.requested(routeProbe, clock) == true, "route controller must accept a finite request timestamp")
assert(Movement.retry(routeProbe, clock + 10, "1500", "invalid retry") == false
    and routeProbe.retryAt == nil and routeProbe.active == true,
    "route controller must reject numeric-string retry delays without changing active state")
assert(Movement.shouldRepath(routeProbe, 10.2, 11.1, clock + 10) == false,
    "small goal drift inside the configured tolerance must not force a repath")
assert(Movement.shouldRepath(routeProbe, "corrupt", 11, clock + 10) == false,
    "invalid route goal input must fail closed instead of coercing arbitrary values")
assert(Movement.shouldRepath(routeProbe, 12, 11, clock + 10) == true,
    "meaningful goal movement must request a new route")
assert(Movement.retry(routeProbe, clock + 20, 1500, "test retry") == true
    and routeProbe.abortPending == false and routeProbe.routeStatus == "retry",
    "a route retry deadline must not falsely claim that engine cleanup is pending")
assert(routeProbe.retryAt == clock + 1520, "route retry must preserve its exact deadline")
assert(Movement.completed(routeProbe, clock + 2000, 200) == false,
    "a retrying inactive route cannot be marked completed")
assert(Movement.requested(routeProbe, clock + 1600) == true,
    "a retrying route must be re-requested before it can complete")
assert(Movement.completed(routeProbe, clock + 2000, 200) == true
    and routeProbe.routeStatus == "arrived" and routeProbe.active == false,
    "route completion must settle actor-owned route state")
assert(Movement.retry(routeProbe, 1e308, 1500, "precision boundary") == false
    and routeProbe.retryAt == math.huge and routeProbe.routeStatus == "clock-unrepresentable",
    "unrepresentable retry deadlines must block automatic retries instead of hot-looping")
assert(Movement.cleaned(routeProbe) == true, "precision-boundary route must be explicitly settled")
assert(Movement.completed({}, 1e308, 200) == false,
    "completion must reject an unbound route")
assert(Movement.bind(routeProbe, routeOwner) == true
    and Movement.setGoal(routeProbe, 10, 11, 0) == true
    and Movement.requested(routeProbe, clock + 2500) == true,
    "completion precision test must establish a fresh bound route")
assert(Movement.completed(routeProbe, 1e308, 200) == true
    and routeProbe.retryAt == math.huge and routeProbe.routeStatus == "clock-unrepresentable",
    "unrepresentable arrival backoff must block repeated path requests")
local routeProbe2 = { active = false, abortPending = false }
local routeOwner2 = { slot = 2, persistentId = secondaryId, generation = reloadedRecord.generation }
local wrongOwner = { slot = 2, persistentId = secondaryId, generation = reloadedRecord.generation + 1 }
assert(Movement.bind(routeProbe2, routeOwner2) == true
    and Movement.setGoal(routeProbe2, 15, 16, 0) == true
    and Movement.requested(routeProbe2, clock + 3000) == true,
    "second route fixture must establish an active route before identity handoff")
assert(Movement.bind(routeProbe2, wrongOwner) == false and routeProbe2.abortPending == true
    and routeProbe2.routeStatus == "identity-mismatch",
    "an active route must not be rebound to another actor generation")
assert(Movement.owns(routeProbe2, wrongOwner) == false,
    "a stale route generation must never retain movement authority")
assert(Movement.cleaned(routeProbe2) == true, "test route cleanup must settle before generation handoff")
assert(Movement.bind(routeProbe2, wrongOwner) == true and Movement.owns(routeProbe2, wrongOwner) == true,
    "a new actor generation may bind only after the previous route is fully cleaned")
local deferredRoute = { active = false, abortPending = false }
assert(Movement.bind(deferredRoute, wrongOwner) == true
    and Movement.setGoal(deferredRoute, 18, 19, 0) == true
    and Movement.requested(deferredRoute, clock + 4000) == true,
    "deferred route fixture must establish a valid route")
assert(Movement.deferAbort(deferredRoute) == true
    and deferredRoute.active == false and deferredRoute.abortPending == true
    and deferredRoute.routeStatus == "aborting" and deferredRoute.retryAt == nil,
    "deferred cleanup must clear route intent but retain an explicit abort lease")
assert(Movement.cleaned(deferredRoute) == true and deferredRoute.abortPending == false
    and deferredRoute.routeStatus == "idle",
    "only confirmed cleanup may clear the deferred abort state")
local cancelsBeforeAmbiguousIdentity = reloaded.pathCancels
-- A foreign action owns the actor during identity invalidation. Route cleanup
-- must be deferred instead of cancelling an attack or silently forgetting PathFindBehavior2.
reloaded.action = "attack"
local duplicate = makeBody(secondaryId, 12, 12)
duplicate.data.notAloneBody = true
world[#world + 1] = duplicate
local ambiguousRecord, ambiguousStatus = addon.Registry.resolve(2)
assert(ambiguousStatus == "ambiguous" and ambiguousRecord.body == nil,
    "duplicate persistent IDs must fail closed as ambiguous")
-- Every public state-changing entry point must use the same unique-identity
-- proof. A weak-registry iteration must never pick one duplicate arbitrarily.
assert(addon.setMode(2, "wait") == false,
    "mode changes must fail closed while the saved identity is duplicated")
assert(addon.setFormationSlot(2, "left") == false,
    "formation changes must fail closed while the saved identity is duplicated")
assert(addon.queueMoveTask(2, 20, 20, 0, "ambiguous") == false,
    "task enqueue must fail closed while the saved identity is duplicated")
local removeAmbiguous, removeAmbiguousReason = addon.removeSecond()
assert(removeAmbiguous == false,
    "removal must fail closed while the saved identity is duplicated")
local ambiguousStatusText = addon.status()
assert(string.find(ambiguousStatusText, "secondary=ambiguous", 1, true) ~= nil
    and string.find(ambiguousStatusText, "duplicate-id:2", 1, true) ~= nil,
    "status must expose duplicate identity instead of reporting an arbitrary body as registered")
assert(Bridge.body == originalPrimary,
    "ambiguous secondary resolution must never replace or mutate primary Bridge.body")
local pathsBeforeAmbiguousIdentity = reloaded.pathUpdates
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathUpdates == pathsBeforeAmbiguousIdentity,
    "secondary movement must stop while persistent identity is ambiguous")
assert(reloaded.pathCancels == cancelsBeforeAmbiguousIdentity,
    "identity invalidation must not cancel a foreign attack action")
table.remove(world, #world)
local recoveredRecord, recoveredStatus = addon.Registry.resolve(2)
assert(recoveredStatus == "loaded" and recoveredRecord.body == reloaded,
    "removing the duplicate must restore exact-ID resolution")
assert(recoveredRecord.generation > reloadedRecord.generation,
    "recovery after ambiguity must invalidate stale controller callbacks")
assert(addon.getControllerState(2).movement.pathAbortPending == true,
    "identity invalidation during a foreign action must retain deferred route cleanup")
local originalResolveForStatus = addon.Registry.resolve
addon.Registry.resolve = function() return nil, "unreadable" end
local unreadableStatusText = addon.status()
assert(string.find(unreadableStatusText, "secondary=unverified", 1, true) ~= nil
    and string.find(unreadableStatusText, "world=one-match", 1, true) ~= nil,
    "status must distinguish an unreadable registry from an unloaded secondary")
addon.Registry.resolve = originalResolveForStatus

-- The new generation cannot inherit the previous generation's route until
-- deferred engine cleanup succeeds after the foreign action yields.
reloaded.action = "idle"
local pathsBeforeIdentityCleanup = reloaded.pathCalls
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCancels > cancelsBeforeAmbiguousIdentity,
    "deferred identity cleanup must retry after the actor returns to neutral")
assert(addon.getControllerState(2).movement.pathAbortPending == false,
    "successful deferred identity cleanup must clear the abort marker")
assert(reloaded.pathCalls == pathsBeforeIdentityCleanup,
    "identity cleanup retry must not issue a route for the new generation prematurely")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
local reboundMovement = addon.getControllerState(2).movement
assert(reboundMovement.ownerGeneration == recoveredRecord.generation
    and reboundMovement.routeStatus == "moving",
    "the new generation may issue a route only after old-generation cleanup is complete")

-- Live secondary movement must detect and open a door without calling the
-- primary BridgeMove/BridgeRoute singleton.
local autoDoor = {
    kind = "door", key = "auto-follow-door", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
autoDoor.getSquare = door.getSquare
autoDoor.getObjectIndex = function() return 11 end
autoDoor.IsOpen = function(self) return self.open end
autoDoor.isBarricaded = door.isBarricaded
autoDoor.isObstructed = door.isObstructed
autoDoor.ToggleDoor = function(self, actor) self.open = true end
autoDoor.ToggleDoorSilent = function(self) self.open = true end
autoDoor.syncIsoObject = function() end
setDoorMetadata(autoDoor, false, false)
local currentSquare = worldSquare(11, 11, 0)
currentSquare.getDoorTo = function() return autoDoor end
reloaded.square = currentSquare
reloaded.getForwardDirection = function()
    return { getX = function() return 0 end, getY = function() return 1 end }
end
local originalGridLookup = cell.getGridSquare
cell.getGridSquare = function(_, x, y, z)
    if x == 11 and y == 12 then return doorSquare end
    return square
end
local pathCallsBeforeAutoTraversal = reloaded.pathCalls
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
local firstMoveSnapshot, firstMoveReason = addon.getControllerState(2)
assert(firstMoveSnapshot ~= nil,
    "controller state unavailable after path update: " .. tostring(firstMoveReason))
assert(reboundMovement.ownerGeneration == recoveredRecord.generation
    and reboundMovement.routeStatus == "moving",
    "secondary must establish its actor-owned route before traversal arbitration")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
local doorTraversalSnapshot, doorTraversalReason = addon.getControllerState(2)
assert(doorTraversalSnapshot ~= nil,
    "controller state unavailable after door detection: " .. tostring(doorTraversalReason))
assert(doorTraversalSnapshot.traversal.phase == "interacting",
    "secondary update must enter its own traversal state on a closed forward door")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(autoDoor.open == true, "secondary update must complete the door interaction")
assert(addon.getControllerState(2).traversal.lastResult == "completed",
    "live door interaction must record a verified completion")

local autoFence = {
    key = "auto-follow-low-fence", square = doorSquare,
}
autoFence.getSquare = function(self) return self.square end
autoFence.getObjectIndex = function() return 19 end
autoFence.getProperties = function()
    return { has = function(_, property) return property == "FenceTypeLow" end }
end
autoFence.isHoppable = function() return true end
autoFence.isTallHoppable = function() return false end
doorSquare.getObjects = function() return javaList({ autoFence }) end
clock = clock + 201
local pathCallsBeforeAutoFence = reloaded.pathCalls
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCalls > pathCallsBeforeAutoFence,
    "secondary must resume pathing before detecting a fence")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(addon.getControllerState(2).traversal.phase == "interacting",
    "secondary movement must detect a low fence on its path")
clock = clock + addon.Traversal.ACTION_DELAY_MS + 1
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.action == "climbfence",
    "live secondary update must start the low-fence engine action")
reloaded.x, reloaded.y = 11.5, 12.5
reloaded.square = doorSquare
reloaded.action = "idle"
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(addon.getControllerState(2).traversal.lastResult == "completed",
    "live low-fence action must complete after crossing")
cell.getGridSquare = originalGridLookup
clock = clock + 201

assert(addon.getControllerState(2).formation.slot == "rear", "formation slot must survive recreated Java wrapper recovery")
assert(addon.setMode(2, "follow") == true, "recreated secondary must be controllable by its saved identity")

-- Companion 2 has a bounded, independent movement-task queue. It uses only
-- the secondary PathFindBehavior2 and never routes through BridgeMove.
local queued, queueMessage = addon.queueMoveTask(2, 14, 14, 0, "test waypoint")
assert(queued == true, "secondary move task must queue: " .. tostring(queueMessage))
assert(addon.getControllerState(2).task.queueCount == 1, "move task must appear in secondary task snapshot")
assert(addon.getControllerState(1).task.queueCount == 0, "secondary task must not appear in primary snapshot")
Bridge.tick = Bridge.tick + 1
local pathsBeforeTask = reloaded.pathCalls
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCalls > pathsBeforeTask, "queued move task must issue a secondary path request")
assert(addon.getControllerState(2).task.status == "moving", "queued move task must enter moving state")
reloaded.x, reloaded.y = 14, 14
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(addon.getControllerState(2).task.queueCount == 0, "arrived move task must leave the queue")
assert(addon.getControllerState(2).task.status == "completed", "arrived move task must be marked completed")
assert(addon.queueMoveTask(2, 20, 20, 1, "wrong floor") == false,
    "move task must reject an unsupported floor transition")
assert(addon.queueMoveTask(2, 0/0, 20, 0) == false, "move task must reject NaN coordinates")
assert(addon.queueMoveTask(2, 20, 20, 0, "pause me") == true, "second move task must queue")
Bridge.tick = Bridge.tick + 1
assert(addon.setMode(2, "wait") == true, "Wait must be accepted while a move task is queued")
local pathsBeforePause = reloaded.pathCalls
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCalls == pathsBeforePause, "Wait must pause the queued movement task")
assert(addon.getControllerState(2).task.status == "paused", "Wait must expose paused task status")
assert(addon.setMode(2, "follow") == true, "Follow must resume a paused movement task")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(reloaded.pathCalls > pathsBeforePause, "Follow must resume the queued movement task")
assert(addon.cancelTasks(2) == true, "secondary task cancellation must succeed")
assert(addon.getControllerState(2).task.queueCount == 0, "cancel must empty only the secondary task queue")
assert(addon.getControllerState(1).task.queueCount == 0, "cancel must leave primary task state untouched")

do
-- A coordinate accessor may succeed during obstacle detection and fail again
-- immediately before traversal acquisition. This second read must not escape
-- the zombie-update hook or corrupt another traversal/action lease.
assert(addon.queueMoveTask(2, 21, 21, 0, "traversal JNI race") == true,
    "traversal JNI race fixture must queue")
local raceDoor = {
    kind = "door", key = "traversal-jni-race", square = doorSquare, open = false,
    locked = false, hasKey = false,
}
raceDoor.getSquare = function(self) return self.square end
raceDoor.getObjectIndex = function() return 29 end
raceDoor.IsOpen = function(self) return self.open end
raceDoor.isBarricaded = function() return false end
raceDoor.isObstructed = function() return false end
raceDoor.ToggleDoor = function(self) self.open = true end
raceDoor.ToggleDoorSilent = function(self) self.open = true end
raceDoor.syncIsoObject = function() end
setDoorMetadata(raceDoor, false, false)
currentSquare.getDoorTo = function() return raceDoor end
cell.getGridSquare = function() return square end
local originalSecondaryGetX = reloaded.getX
local secondaryXReads = 0
reloaded.getX = function()
    secondaryXReads = secondaryXReads + 1
    if secondaryXReads == 2 then error("simulated transient JNI failure between obstacle probes") end
    return reloaded.x
end
Bridge.tick = Bridge.tick + 1
local traversalRaceTickOK, traversalRaceError = pcall(Bridge.onZombieUpdate, reloaded)
assert(traversalRaceTickOK == true,
    "transient coordinate failure during traversal start must not escape update hook: "
        .. tostring(traversalRaceError))
assert(addon.getControllerState(2).task.queueCount == 1,
    "traversal coordinate failure must preserve the queued movement intent")
assert(addon.getControllerState(2).traversal.phase == "idle",
    "failed traversal start must not leave a phantom interacting/climbing state")
reloaded.getX = originalSecondaryGetX
raceDoor.open = true
currentSquare.getDoorTo = function() return nil end
cell.getGridSquare = originalGridLookup
assert(addon.cancelTasks(2) == true,
    "queued movement must remain cancellable after a traversal coordinate failure")
end

do
-- A transient JNI failure while reading the primary must pause, not crash or
-- discard, the secondary's queued move. Recovery must resume the same task.
assert(addon.queueMoveTask(2, 25, 25, 0, "primary position failure") == true,
    "primary-position failure fixture must queue")
local originalPrimaryGetX = primary.getX
primary.getX = function() error("simulated primary JNI coordinate failure") end
local pathsBeforePrimaryReadFailure = reloaded.pathCalls
Bridge.tick = Bridge.tick + 1
local primaryReadTickOK, primaryReadTickResult = pcall(Bridge.onZombieUpdate, reloaded)
assert(primaryReadTickOK == true, "primary coordinate JNI failure must not escape the secondary update hook")
assert(addon.getControllerState(2).task.status == "primary-position-unreadable",
    "secondary task must expose unreadable primary position diagnostics")
assert(addon.getControllerState(2).task.queueCount == 1,
    "temporary primary coordinate failure must preserve the queued move")
assert(reloaded.pathCalls == pathsBeforePrimaryReadFailure,
    "secondary must not issue a route while primary separation cannot be verified")
primary.getX = originalPrimaryGetX
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(addon.getControllerState(2).task.status == "moving",
    "queued move must resume after primary coordinates become readable")
assert(reloaded.pathCalls > pathsBeforePrimaryReadFailure,
    "queued move recovery must issue its secondary-owned path")
assert(addon.cancelTasks(2) == true, "recovered failure fixture task must cancel cleanly")

-- An exception while reading primary lifecycle state is also unknown, not proof
-- that the primary can be ignored for separation purposes.
assert(addon.queueMoveTask(2, 26, 26, 0, "primary state failure") == true,
    "primary-state failure fixture must queue")
local originalPrimaryIsDead = primary.isDead
primary.isDead = function() error("simulated primary lifecycle/JNI failure") end
Bridge.tick = Bridge.tick + 1
local primaryStateTickOK = pcall(Bridge.onZombieUpdate, reloaded)
assert(primaryStateTickOK == true, "primary lifecycle failure must not escape secondary update")
assert(addon.getControllerState(2).task.status == "primary-state-unreadable",
    "unknown primary lifecycle state must pause queued movement")
assert(addon.getControllerState(2).task.queueCount == 1,
    "unknown primary lifecycle state must preserve the queued task")
primary.isDead = originalPrimaryIsDead
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(reloaded)
assert(addon.getControllerState(2).task.status == "moving",
    "queued task must recover after primary lifecycle state becomes readable")
assert(addon.cancelTasks(2) == true, "primary-state failure fixture task must cancel cleanly")
end

do
    assert(addon.queueMoveTask(2, 22, 22, 0, "path request failure") == true,
        "path request failure test task must queue")
    local originalGetPath = reloaded.getPathFindBehavior2
    reloaded.getPathFindBehavior2 = function() error("simulated path request API failure") end
    Bridge.tick = Bridge.tick + 1
    local requestHookOK = pcall(Bridge.onZombieUpdate, reloaded)
    assert(requestHookOK and addon.getControllerState(2).task.status == "path-retry",
        "path request API failure must be caught and place only the secondary task into retry")
    reloaded.getPathFindBehavior2 = originalGetPath
    assert(addon.cancelTasks(2) == true, "failed path request task must be cancellable")
    clock = clock + 1600
    -- Clear the first API-failure abort in a neutral Wait state before injecting
    -- a separate partial pathToLocationF failure below.
    assert(addon.setMode(2, "wait") == true, "Wait must accept pending path-abort cleanup")
    Bridge.tick = Bridge.tick + 1
    Bridge.onZombieUpdate(reloaded)
    assert(addon.getControllerState(2).movement.pathAbortPending == false,
        "the first path API failure must be fully cleaned before the next scenario")
    assert(addon.setMode(2, "follow") == true, "Follow must resume after path cleanup")

    -- A pathToLocationF implementation may mutate engine state and then throw.
    -- The addon must cancel/reset that partial request instead of only clearing
    -- its Lua-side active flag and leaving an unowned engine path running.
    assert(addon.queueMoveTask(2, 22.5, 22.5, 0, "partial path request failure") == true,
        "partial path request test task must queue")
    local path = reloaded.getPathFindBehavior2()
    local originalPathTo, originalCancel = path.pathToLocationF, path.cancel
    local cancelsBeforePartial, resetsBeforePartial, detachesBeforePartial =
        reloaded.pathCancels, reloaded.pathResets, reloaded.pathDetaches
    local cleanupAttempts = 0
    path.pathToLocationF = function()
        reloaded.pathCalls = reloaded.pathCalls + 1
        error("simulated path request failed after partial mutation")
    end
    path.cancel = function()
        cleanupAttempts = cleanupAttempts + 1
        if cleanupAttempts == 1 then error("simulated engine cancel failure") end
        return originalCancel()
    end
    Bridge.tick = Bridge.tick + 1
    local partialRequestHookOK = pcall(Bridge.onZombieUpdate, reloaded)
    path.pathToLocationF = originalPathTo
    assert(partialRequestHookOK, "partial path request failure must not escape the update hook")
    assert(cleanupAttempts == 1 and reloaded.pathCancels == cancelsBeforePartial,
        "failed engine cancellation must not be reported as successful cleanup")
    assert(reloaded.pathResets > resetsBeforePartial and reloaded.pathDetaches > detachesBeforePartial,
        "a throwing cancel must not short-circuit reset or engine path detachment")
    assert(reloaded.variables.bPathfind == false and reloaded.variables.bMoving == false,
        "a throwing cancel must not short-circuit stale locomotion-flag cleanup")
    assert(addon.getControllerState(2).movement.pathAbortPending == true,
        "failed engine cancellation must retain a pending abort marker")
    path.cancel = originalCancel
    local retryAtBeforeCleanup = addon.getControllerState(2).movement.pathRetryAt
    assert(type(retryAtBeforeCleanup) == "number" and retryAtBeforeCleanup > clock,
        "failed path request must retain a future retry deadline")
    local pathsBeforeCleanupRetry = reloaded.pathCalls
    clock = clock + 100
    Bridge.tick = Bridge.tick + 1
    local cleanupRetryHookOK = pcall(Bridge.onZombieUpdate, reloaded)
    assert(cleanupRetryHookOK and reloaded.pathCancels > cancelsBeforePartial
        and reloaded.pathResets > resetsBeforePartial,
        "engine path cancellation must be retried until cleanup succeeds")
    assert(addon.getControllerState(2).movement.pathAbortPending == false,
        "successful retry must clear the pending path abort marker")
    assert(addon.getControllerState(2).movement.pathRetryAt == retryAtBeforeCleanup,
        "deferred abort must retain the exact original retry deadline")
    assert(reloaded.pathCalls == pathsBeforeCleanupRetry,
        "cleanup retry must preserve the original path failure backoff (before="
            .. tostring(pathsBeforeCleanupRetry) .. ", after=" .. tostring(reloaded.pathCalls)
            .. ", cancels=" .. tostring(reloaded.pathCancels) .. ")")
    assert(reloaded.variables.bPathfind == false and reloaded.variables.bMoving == false,
        "partial path request cleanup must clear only secondary locomotion flags")
    assert(addon.cancelTasks(2) == true, "partial path request task must be cancellable")
    clock = clock + 1600

    assert(addon.queueMoveTask(2, 23, 23, 0, "path update failure") == true,
        "path update failure test task must queue")
    local path = reloaded.getPathFindBehavior2()
    local originalUpdate = path.update
    local cancelsBeforeUpdateFailure = reloaded.pathCancels
    path.update = function()
        reloaded.action = "attack"
        error("simulated path update failure during foreign action handoff")
    end
    Bridge.tick = Bridge.tick + 1
    local updateHookOK = pcall(Bridge.onZombieUpdate, reloaded)
    assert(updateHookOK and addon.getControllerState(2).task.status == "path-retry",
        "path update failure must be caught and place only the secondary task into retry")
    assert(reloaded.pathCancels == cancelsBeforeUpdateFailure,
        "failed path update must defer engine cancellation while a non-neutral action owns the actor")
    assert(addon.getControllerState(2).movement.pathAbortPending == true,
        "deferred path cleanup must be visible in the defensive movement snapshot")
    path.update = originalUpdate
    reloaded.action = "idle"
    assert(addon.setMode(2, "wait") == true,
        "Wait mode must remain available while deferred path cleanup is pending")
    local pathsBeforeDeferredAbort = reloaded.pathCalls
    clock = clock + 100
    Bridge.tick = Bridge.tick + 1
    local deferredAbortHookOK = pcall(Bridge.onZombieUpdate, reloaded)
    assert(deferredAbortHookOK and reloaded.pathCancels > cancelsBeforeUpdateFailure,
        "Wait mode must apply deferred path abort once the actor returns to a neutral state")
    assert(addon.getControllerState(2).movement.pathAbortPending == false,
        "successful deferred cleanup must clear its pending marker")
    assert(reloaded.pathCalls == pathsBeforeDeferredAbort,
        "deferred cleanup must preserve retry backoff instead of immediately reissuing the failed path")
    assert(reloaded.variables.bPathfind == false and reloaded.variables.bMoving == false,
        "deferred path abort must clear stale locomotion flags")
    assert(addon.cancelTasks(2) == true, "failed path update task must be cancellable")
    -- The update-failure scenario has its own retry deadline; let that backoff
    -- expire before exercising fresh, independent cleanup-failure fixtures.
    clock = clock + 1600

    -- The preceding foreign-action scenario deliberately leaves the actor in
    -- Wait. Restore Follow before injecting fresh path requests in this matrix.
    assert(addon.setMode(2, "follow") == true,
        "cleanup failure matrix must resume Follow after the Wait handoff")

    -- Each cleanup API is isolated: one failure must not short-circuit later
    -- cleanup steps, and the pending abort must retry without bypassing backoff.
    local function exerciseCleanupFailure(label, installFailure, restoreFailure, verifyFailure)
        assert(addon.queueMoveTask(2, 24, 24, 0, label) == true,
            label .. " task must queue")
        local path = reloaded.getPathFindBehavior2()
        local originalPathTo = path.pathToLocationF
        path.pathToLocationF = function()
            error("simulated request failure for " .. label)
        end
        installFailure(path, reloaded)
        Bridge.tick = Bridge.tick + 1
        local hookOK = pcall(Bridge.onZombieUpdate, reloaded)
        path.pathToLocationF = originalPathTo
        assert(hookOK and addon.getControllerState(2).movement.pathAbortPending == true,
            label .. " failure must retain pending cleanup")
        verifyFailure(path, reloaded)
        restoreFailure(path, reloaded)
        local retryAt = addon.getControllerState(2).movement.pathRetryAt
        assert(type(retryAt) == "number" and retryAt > clock,
            label .. " failure must preserve a future path retry deadline")
        local callsBeforeRetry = reloaded.pathCalls
        clock = clock + 100
        Bridge.tick = Bridge.tick + 1
        local retryOK = pcall(Bridge.onZombieUpdate, reloaded)
        local snapshot = addon.getControllerState(2)
        assert(retryOK and snapshot.movement.pathAbortPending == false,
            label .. " cleanup must succeed on the next safe update")
        assert(snapshot.movement.pathRetryAt == retryAt,
            label .. " cleanup retry must preserve the original retry deadline")
        assert(reloaded.pathCalls == callsBeforeRetry,
            label .. " cleanup retry must not issue a new path request")
        assert(addon.cancelTasks(2) == true, label .. " task must remain cancellable")
        clock = clock + 1600
    end

    exerciseCleanupFailure("PathFindBehavior2 getter failure",
        function(_, body)
            local original = body.getPathFindBehavior2
            local calls = 0
            body._pathDetachesBeforeFailure = body.pathDetaches
            body.getPathFindBehavior2 = function(...)
                calls = calls + 1
                if calls == 2 then error("simulated cleanup getter failure") end
                return original(...)
            end
            body._restorePathGetter = function() body.getPathFindBehavior2 = original end
        end,
        function(_, body) body._restorePathGetter(); body._restorePathGetter = nil end,
        function(_, body)
            assert(body.pathDetaches > body._pathDetachesBeforeFailure,
                "getter failure must not prevent independent path detachment")
            body._pathDetachesBeforeFailure = nil
        end)

    exerciseCleanupFailure("PathFindBehavior2 reset failure",
        function(path, body)
            local original = path.reset
            body._pathDetachesBeforeFailure = body.pathDetaches
            path.reset = function() error("simulated reset failure") end
            path._restoreReset = function() path.reset = original end
        end,
        function(path) path._restoreReset(); path._restoreReset = nil end,
        function(_, body)
            assert(body.pathDetaches > body._pathDetachesBeforeFailure and body.variables.bPathfind == false
                and body.variables.bMoving == false,
                "reset failure must not prevent detach or locomotion flag cleanup")
            body._pathDetachesBeforeFailure = nil
        end)

    exerciseCleanupFailure("setPath2 detach failure",
        function(_, body)
            local original = body.setPath2
            local failed = false
            body.setPath2 = function(self, value)
                if value == nil and not failed then
                    failed = true
                    error("simulated path detach failure")
                end
                return original(self, value)
            end
            body._restoreSetPath2 = function() body.setPath2 = original end
        end,
        function(_, body) body._restoreSetPath2(); body._restoreSetPath2 = nil end,
        function(_, body)
            assert(body.variables.bPathfind == false and body.variables.bMoving == false,
                "detach failure must not prevent locomotion flag cleanup")
        end)

    exerciseCleanupFailure("bPathfind flag failure",
        function(_, body)
            local original = body.setVariable
            local failed = false
            body.setVariable = function(self, name, value)
                if name == "bPathfind" and value == false and not failed then
                    failed = true
                    error("simulated bPathfind flag failure")
                end
                return original(self, name, value)
            end
            body._restoreSetVariable = function() body.setVariable = original end
        end,
        function(_, body) body._restoreSetVariable(); body._restoreSetVariable = nil end,
        function(_, body)
            assert(body.variables.bMoving == false,
                "bPathfind failure must not prevent bMoving cleanup")
        end)

    exerciseCleanupFailure("bMoving flag failure",
        function(_, body)
            local original = body.setVariable
            local failed = false
            body.setVariable = function(self, name, value)
                if name == "bMoving" and value == false and not failed then
                    failed = true
                    error("simulated bMoving flag failure")
                end
                return original(self, name, value)
            end
            body._restoreSetVariable = function() body.setVariable = original end
        end,
        function(_, body) body._restoreSetVariable(); body._restoreSetVariable = nil end,
        function(_, body)
            assert(body.variables.bPathfind == false,
                "bMoving failure must not prevent bPathfind cleanup")
        end)
end

local revisionBeforeCancel = addon.getControllerState(2).task.revision
assert(addon.cancelTasks(2) == true, "repeated cancellation must remain idempotent")
assert(addon.getControllerState(2).task.revision > revisionBeforeCancel,
    "every cancellation must advance task revision to invalidate stale callbacks")
local originalGetZ = reloaded.getZ
reloaded.getZ = function() error("simulated JNI floor read failure") end
assert(addon.queueMoveTask(2, 21, 21, 0, "unreadable floor") == false,
    "move task must fail closed when the actor floor cannot be read")
reloaded.getZ = originalGetZ
Bridge.mp = true
assert(addon.cancelTasks(2) == false, "task cancellation must remain disabled in multiplayer")
Bridge.mp = false

reloaded.action = "climb"
removed, removeMessage = addon.removeSecond()
assert(removed == false, "removal must yield during a climb/action state")
assert(Bridge.store.dualCompanionBodyId == secondaryId, "busy-state removal must retain saved identity")
assert(reloaded.removed == false, "busy-state removal must not remove the active body")
reloaded.action = "idle"

removed, removeMessage = addon.removeSecond()
assert(removed == true, "verified removal after chunk reload failed: " .. tostring(removeMessage))
assert(Bridge.store.dualCompanionBodyId == nil, "verified removal must clear saved identity")
assert(Bridge.store.dualCompanionFormationSlot == nil, "verified removal must clear stale formation settings")
assert(Bridge.store.dualCompanionSlot2SocialId == nil, "verified removal must clear the secondary social identity binding")
assert(social.getRelationship("player:0", tostring(secondaryId)).friendship == 5, "removing a body must not erase its saved relationship history")
assert(reloaded.removed == true, "verified removal must remove the recreated secondary wrapper")
assert(secondary.removed == false, "unloaded stale Java wrapper must not be mistaken for the current body")
assert(Bridge.body == originalPrimary, "remove must not mutate primary Bridge.body")

-- Register an existing marked companion without changing the primary.
local existing = makeBody(77, 12, 10)
existing.data.notAloneBody = true
existing.humanized = true
world[#world + 1] = existing
assert(addon.spawnSecond() == false, "a third companion must be rejected when two live bodies already exist")
existing.id = 1
local duplicateRegistration, duplicateRegistrationReason = addon.registerSecond()
assert(duplicateRegistration == false,
    "registerSecond must reject a candidate whose persistent ID collides with the primary")
assert(Bridge.store.dualCompanionBodyId == nil,
    "failed duplicate registration must not persist an ambiguous secondary ID")
existing.id = 77
local registered, registerMessage = addon.registerSecond()
assert(registered == true, "registerSecond failed: " .. tostring(registerMessage))
assert(Bridge.store.dualCompanionBodyId == 77, "register must persist exact existing identity")
assert(Bridge.body == originalPrimary, "register must not replace primary Bridge.body")

-- Combat target ownership is actor-local and uses stable target identity plus a
-- shared lease. It does not call the upstream singleton melee or gun controller.
local oldMove, oldFight, oldGunfight = BridgeMove, BridgeFight, BridgeGunfight
BridgeMove = { lineClear = function() return true end }
BridgeFight, BridgeGunfight = { ownerRisen = function() return false end }, nil
local function makeCombatTarget(id, x, y)
    local target = {
        kind = "zombie", id = id, x = x, y = y, z = 0,
        health = 100, dead = false, visible = true, data = {},
    }
    target.getOnlineID = function(self) return self.id end
    target.getX = function(self) return self.x end
    target.getY = function(self) return self.y end
    target.getZ = function(self) return self.z end
    target.getCurrentSquare = function(self)
        return worldSquare(math.floor(self.x), math.floor(self.y), math.floor(self.z))
    end
    target.getHealth = function(self) return self.health end
    target.isDead = function(self) return self.dead == true end
    target.isOnKillDone = function() return false end
    return target
end
do
    local originalGetModData = existing.getModData
    existing.getModData = function()
        return setmetatable({}, { __newindex = function() error("simulated ModData write failure") end })
    end
    local modeRestoreOK, modeRestoreError = pcall(Bridge.onZombieUpdate, existing)
    assert(modeRestoreOK,
        "a failing ModData marker write must not throw through the secondary update hook")
    existing.getModData = originalGetModData
    local savedMode = Bridge.store.dualCompanionMode
    Bridge.store.dualCompanionMode = nil
    existing.getModData = function()
        return setmetatable({}, { __index = function() error("simulated ModData read failure") end })
    end
    local modeReadOK = pcall(Bridge.onZombieUpdate, existing)
    assert(modeReadOK,
        "a failing ModData mode read must not throw through the secondary update hook")
    existing.getModData = originalGetModData
    Bridge.store.dualCompanionMode = savedMode
end

local combatRecord, combatStatus = addon.Registry.resolve(2)
assert(combatStatus == "loaded" and combatRecord.persistentId == 77,
    "combat tests require the registered secondary actor")
do
    local context = addon.Registry.getContext(2, 77, combatRecord.generation)
    local savedCombatContext = context.combat
    context.combat = false
    local brokenFind, brokenFindReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(brokenFind == false and brokenFindReason == "actor combat context unavailable",
        "combat APIs must fail closed when an actor context is corrupted")
    assert(addon.Combat.setMode(2, 77, combatRecord.generation, "passive") == false,
        "combat mode changes must reject a corrupted actor context")
    context.combat = savedCombatContext
end
local combatTargetA = makeCombatTarget(1001, 13, 10)
local combatOK, combatTargetId = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, combatTargetA)
assert(combatOK == true and combatTargetId == "zombie:1001",
    "secondary must acquire a stable actor-owned combat target")
local combatKeyA = "combat-target:0:0:0:zombie:1001"
local combatReserved, combatOwner = addon.WorldCoordinator.isReserved(combatKeyA)
assert(combatReserved == true and combatOwner == "77",
    "combat target lease must be owned by the exact secondary persistent ID")
do
    local originalMeleeTTL = addon.Combat.MELEE_ACTION_TTL_MS
    addon.Combat.MELEE_ACTION_TTL_MS = addon.Combat.LEASE_MS
    local invalidTimingOK, invalidTimingReason = addon.Combat.beginMeleeAction(
        2, 77, combatRecord.generation)
    assert(invalidTimingOK == false
        and invalidTimingReason == "invalid melee action/target lease timing",
        "melee action TTL must remain shorter than the target lease TTL")
    addon.Combat.MELEE_ACTION_TTL_MS = originalMeleeTTL

    local beginOK, actionToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(beginOK == true and type(actionToken) == "string",
        "melee action must reserve an actor-owned token against the current target")
    local snapshot = addon.getControllerState(2)
    assert(snapshot.combat.melee.phase == "reserved"
        and snapshot.combat.melee.actionToken == actionToken
        and snapshot.combat.melee.targetId == "zombie:1001",
        "melee action reservation must be visible in the defensive actor snapshot")
    local duplicateOK, duplicateReason = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(duplicateOK == false and duplicateReason == "melee action already active",
        "an actor must not reserve a second melee action while one is active")
    local actionValid, actionTarget = addon.Combat.validateMeleeAction(
        2, 77, combatRecord.generation, actionToken)
    assert(actionValid == true and actionTarget == combatTargetA,
        "melee action validation must revalidate its actor, target and action token")
    local beforeRenew = addon.getControllerState(2).control.activeActionExpiresAt
    clock = clock + 500
    local renewedOK, renewedUntil = addon.Combat.renewMeleeAction(
        2, 77, combatRecord.generation, actionToken)
    assert(renewedOK == true and renewedUntil > beforeRenew,
        "an active melee executor must renew its exact token after revalidating the target")
    assert(addon.Combat.finishMeleeAction(2, 77, combatRecord.generation, actionToken) == true,
        "valid melee action reservation must finish through the shared action arbiter")
    assert(addon.Combat.validateMeleeAction(2, 77, combatRecord.generation, actionToken) == false,
        "a finished melee action token must never be reusable")
    local cancelOK, cancelToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(cancelOK == true and cancelToken ~= nil, "cancellation test must reserve an action")
    assert(addon.Combat.validateMeleeAction(2, 77, combatRecord.generation, "wrong-token") == false,
        "a mismatched action token must not validate")
    assert(addon.getControllerState(2).control.hasActiveAction == true,
        "a wrong token must not clear another action's ownership")
    assert(addon.Combat.cancelMeleeAction(
        2, 77, combatRecord.generation, cancelToken, "test_interrupt") == true,
        "the exact actor-owned melee token must be cancellable")
    local cancelledSnapshot = addon.getControllerState(2)
    assert(cancelledSnapshot.control.hasActiveAction == false
        and cancelledSnapshot.control.lastActionStatus == "cancelled"
        and cancelledSnapshot.combat.melee.phase == "idle",
        "melee cancellation must close and record only its exact action")
end

do
    local activeOK, activeToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(activeOK == true, "target-release test must reserve a melee action")
    assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "target_release_test") == true,
        "releasing a target must succeed while a melee action reservation exists")
    local snapshot = addon.getControllerState(2)
    assert(snapshot.control.hasActiveAction == false and snapshot.combat.melee.phase == "idle",
        "target release must close the exact melee action and prevent an orphan control.action")
    assert(addon.WorldCoordinator.isReserved(combatKeyA) == false,
        "target release must release the corresponding target lease")
    assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, combatTargetA) == true,
        "melee action expiry test must reacquire the same valid target")
    local expOK, expToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(expOK == true and expToken ~= nil, "expiry test must reserve a new melee action")
    clock = clock + addon.Combat.MELEE_ACTION_TTL_MS + 1
    local expiredOK, expiredReason = addon.Combat.validateMeleeAction(
        2, 77, combatRecord.generation, expToken)
    assert(expiredOK == false and expiredReason == "action expired",
        "melee action must expire instead of remaining owned indefinitely")
    snapshot = addon.getControllerState(2)
    assert(snapshot.control.hasActiveAction == false and snapshot.combat.melee.phase == "idle",
        "expired melee action must clear only its action state")
    assert(addon.WorldCoordinator.isReserved(combatKeyA) == true,
        "expiring a swing reservation must not silently discard a still-valid target lease")
    assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "expiry_cleanup") == true,
        "expiry test must explicitly release the still-valid target")
end

do
    assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, combatTargetA) == true,
        "stale-reservation recovery test must acquire a target")
    local firstOK, firstToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(firstOK == true, "stale-reservation recovery test must start its first action")
    clock = clock + addon.Combat.MELEE_ACTION_TTL_MS + 1
    local recoveredOK, recoveredToken = addon.Combat.beginMeleeAction(
        2, 77, combatRecord.generation)
    assert(recoveredOK == true and recoveredToken ~= firstToken,
        "beginMeleeAction must clean an expired reservation and issue a fresh token")
    assert(addon.Combat.cancelMeleeAction(
        2, 77, combatRecord.generation, recoveredToken, "recovery_test") == true,
        "recovered action token must remain cancellable")
    assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "recovery_cleanup") == true,
        "stale-reservation recovery test must release its target")
end

assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, combatTargetA) == true,
    "combat snapshot assertion must reacquire its target after action lifecycle cleanup")
local combatSnapshot = addon.getControllerState(2)
assert(combatSnapshot.combat.targetId == "zombie:1001"
    and combatSnapshot.combat.phase == "acquired",
    "combat target state must appear in the actor-local diagnostic snapshot")
local combatValid, combatTargetRef = addon.Combat.validateTarget(2, 77, combatRecord.generation)
assert(combatValid == true and combatTargetRef == combatTargetA,
    "valid target lease must renew without changing target identity")
combatTargetA.x = 14
assert(addon.Combat.validateTarget(2, 77, combatRecord.generation) == true,
    "target movement within range must preserve its stable identity lease")
combatTargetA.x = 13
local foreignTargetLease = addon.WorldCoordinator.acquire(
    combatKeyA, "other-actor", "combat:target", 1000)
assert(foreignTargetLease == false, "a second actor must not steal an active target lease")
assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
    "secondary must release its own combat target")
assert(addon.WorldCoordinator.isReserved(combatKeyA) == false,
    "released combat target lease must become available")

do
    local changingMeleeTarget = makeCombatTarget(1091, 13, 10)
    assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, changingMeleeTarget) == true,
        "target-loss action test must acquire a stable target")
    local actionOK, actionToken = addon.Combat.beginMeleeAction(2, 77, combatRecord.generation)
    assert(actionOK == true and actionToken ~= nil,
        "target-loss action test must reserve a melee action")
    local oldTargetKey = "combat-target:0:0:0:zombie:1091"
    changingMeleeTarget.id = 1092
    local stillValid, invalidReason = addon.Combat.validateMeleeAction(
        2, 77, combatRecord.generation, actionToken)
    assert(stillValid == false,
        "a target identity change during a melee reservation must invalidate the action")
    local snapshot = addon.getControllerState(2)
    assert(snapshot.control.hasActiveAction == false and snapshot.combat.melee.phase == "idle",
        "target identity loss must close the matching melee action token")
    assert(addon.WorldCoordinator.isReserved(oldTargetKey) == false,
        "target identity loss must release the original target lease")
end

-- Target selection scans the spatial index around both the actor and player,
-- ranks threats per actor policy, and skips a target leased by another owner.
existing.x, existing.y, existing.z = 12, 10, 0
local oldZS = BridgeZS
local ownerThreat = makeCombatTarget(1020, 0, 10)
BridgeZS = {
    nearUnion = function() return javaList({ ownerThreat }) end,
}
local foundOwnerThreat, foundOwnerTarget = addon.Combat.findTarget(2, 77, combatRecord.generation)
assert(foundOwnerThreat == true and foundOwnerTarget == ownerThreat,
    "defend target selection must include a threat near the player even outside actor-only range")
assert(addon.getControllerState(2).combat.targetId == "zombie:1020",
    "target selection must store the stable target identity")
assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
    "owner-threat target must release after selection test")
local throttledFind, throttledReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
assert(throttledFind == false and throttledReason == "target scan throttled",
    "target scanning must respect its per-actor interval")
clock = clock + addon.Combat.SCAN_INTERVAL_MS
do
local leasedTargetA = makeCombatTarget(1021, 10.5, 10)
local leasedTargetB = makeCombatTarget(1022, 12.5, 10)
BridgeZS.nearUnion = function() return javaList({ leasedTargetA, leasedTargetB }) end
local leasedTargetKeyA = "combat-target:0:0:0:zombie:1021"
local leasedTargetKeyB = "combat-target:0:0:0:zombie:1022"
local leasedTargetAOK, _, leasedTargetAToken = addon.WorldCoordinator.acquire(
    leasedTargetKeyA, "other-owner", "combat:target", 5000)
assert(leasedTargetAOK == true and leasedTargetAToken ~= nil,
    "target selection test must reserve its highest-ranked target externally")
local foundFallbackTarget, fallbackTarget = addon.Combat.findTarget(2, 77, combatRecord.generation)
assert(foundFallbackTarget == true and fallbackTarget == leasedTargetB,
    "target selection must skip a reserved best target and acquire the next valid target")
local reservedA, ownerA = addon.WorldCoordinator.isReserved(leasedTargetKeyA)
local reservedB, ownerB = addon.WorldCoordinator.isReserved(leasedTargetKeyB)
assert(reservedA == true and ownerA == "other-owner" and reservedB == true and ownerB == "77",
    "target selection must preserve foreign lease ownership and own only the fallback target")
assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
    "fallback target lease must release")
addon.WorldCoordinator.release(leasedTargetKeyA, "other-owner", "combat:target", leasedTargetAToken)
end

do
    local transient = makeCombatTarget(1023, 10.25, 10)
    local stable = makeCombatTarget(1024, 11.25, 10)
    local originalGetX, reads = transient.getX, 0
    transient.getX = function(self)
        reads = reads + 1
        if reads > 1 then error("simulated JNI target invalidation") end
        return originalGetX(self)
    end
    BridgeZS.nearUnion = function() return javaList({ transient, stable }) end
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local transientSafe, transientTarget = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(transientSafe == true and transientTarget == stable,
        "target getter failure between validation and ranking must skip only that candidate")
    assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
        "fallback candidate lease must release after transient wrapper failure")
end

do
    local first = makeCombatTarget(1090, 10.5, 10)
    local reads = 0
    BridgeZS.nearUnion = function()
        return {
            size = function() return 2 end,
            get = function(_, index)
                reads = reads + 1
                if index == 0 then return first end
                error("simulated JNI list entry failure")
            end,
        }
    end
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local partialScan, partialReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(partialScan == false and partialReason == "target list entry unreadable",
        "a JNI list read failure must abort the entire target scan")
    assert(reads == 2, "the scan must stop exactly at the first unreadable list entry")
    assert(addon.WorldCoordinator.isReserved("combat-target:0:0:0:zombie:1090") == false,
        "a candidate from an incomplete source must never acquire a target lease")
end

do
    local malformedList = {
        size = function() return 0/0 end,
        get = function() error("invalid list must not be indexed") end,
    }
    BridgeZS.nearUnion = function() return malformedList end
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local malformedScan, malformedReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(malformedScan == false and malformedReason == "target list size unreadable",
        "non-finite spatial list sizes must fail closed instead of being treated as an empty source")
end

-- Spatial-index results are untrusted too: cap them before reading any
-- JNI-backed entries, not just the full-world fallback list.
do
    local reads = 0
    BridgeZS.nearUnion = function()
        return {
            size = function() return addon.Combat.MAX_SOURCE_SCAN + 1 end,
            get = function()
                reads = reads + 1
                error("oversized spatial source must not be read")
            end,
        }
    end
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local oversizedSpatial, spatialReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(oversizedSpatial == false and spatialReason == "spatial target scan cap exceeded",
        "oversized spatial-index results must fail closed")
    assert(reads == 0, "oversized spatial-index results must be rejected before JNI candidate access")
end

-- Animal and Knox providers are independent JNI/Lua sources; malformed
-- sizes, unreadable entries and sparse arrays must not be treated as empty.
do
    local oldAnimals, oldGetAnimals, oldKnox = BridgeAnimals, cell.getAnimals, BridgeKnoxNpc
    BridgeZS.nearUnion = function() return javaList({}) end
    BridgeAnimals = { wanted = true }
    cell.getAnimals = function()
        return {
            size = function() return 1 end,
            get = function() error("simulated animal JNI entry failure") end,
        }
    end
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local animalOK, animalReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(animalOK == false and animalReason == "animal target list entry unreadable",
        "an unreadable animal candidate must abort the complete scan")

    BridgeAnimals, cell.getAnimals = oldAnimals, oldGetAnimals
    BridgeKnoxNpc = {
        allowMelee = function() return true end,
        near = function() return { [1] = {}, [3] = {} } end,
    }
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local sparseOK, sparseReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(sparseOK == false and sparseReason == "NPC target list malformed",
        "sparse Knox NPC arrays must fail closed rather than use an undefined length")

    BridgeKnoxNpc = oldKnox
end

-- The combined provider budget also applies across zombie, animal and
-- Knox-NPC sources; many individually valid lists must not bypass the cap.
do
    local oldAnimals, oldKnox = BridgeAnimals, BridgeKnoxNpc
    local oldGetAnimals = cell.getAnimals
    local primaryCandidates, animalCandidates = {}, {}
    for i = 1, addon.Combat.MAX_SOURCE_SCAN do
        primaryCandidates[i] = {}
        animalCandidates[i] = {}
    end
    BridgeZS.nearUnion = function() return javaList(primaryCandidates) end
    BridgeAnimals = { wanted = true }
    cell.getAnimals = function() return javaList(animalCandidates) end
    BridgeKnoxNpc = {
        allowMelee = function() return true end,
        near = function() return { {} } end,
    }
    clock = clock + addon.Combat.SCAN_INTERVAL_MS
    local combinedOK, combinedReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
    assert(combinedOK == false and combinedReason == "combined target scan cap exceeded",
        "multiple individually bounded providers must still obey the combined candidate budget")
    BridgeAnimals, BridgeKnoxNpc = oldAnimals, oldKnox
    cell.getAnimals = oldGetAnimals
end

local originalZombieList = cell.getZombieList
local oversizedZombieList = {}
for i = 1, addon.Combat.MAX_FALLBACK_SCAN + 1 do oversizedZombieList[i] = {} end
cell.getZombieList = function() return javaList(oversizedZombieList) end
BridgeZS = nil
clock = clock + addon.Combat.SCAN_INTERVAL_MS
local oversizedScan, oversizedReason = addon.Combat.findTarget(2, 77, combatRecord.generation)
assert(oversizedScan == false and tostring(oversizedReason):find("fallback scan cap", 1, true) ~= nil,
    "fallback target scanning must fail closed instead of scanning a huge zombie list")
cell.getZombieList = originalZombieList
BridgeZS = oldZS

local primaryOwnedTarget = makeCombatTarget(1002, 13, 10)
BridgeFight = { target = primaryOwnedTarget, state = "attack", ownerRisen = function() return false end }
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, primaryOwnedTarget) == false,
    "secondary must not steal a target currently owned by primary combat")
BridgeFight = { ownerRisen = function() return false end }
local friendlyTarget = makeCombatTarget(1003, 13, 10)
friendlyTarget.friendly = true
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, friendlyTarget) == false,
    "secondary must reject friendly NPCs")
local invisibleTarget = makeCombatTarget(1004, 13, 10)
invisibleTarget.visible = false
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, invisibleTarget) == false,
    "secondary must reject targets it cannot see")
local deadTarget = makeCombatTarget(1011, 13, 10)
deadTarget.dead = true
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, deadTarget) == false,
    "secondary must reject dead targets")
do
local missingDeathApiTarget = makeCombatTarget(1019, 13, 10)
missingDeathApiTarget.isDead = nil
local missingDeathApiOK, missingDeathApiReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, missingDeathApiTarget)
assert(missingDeathApiOK == false and missingDeathApiReason == "target death state unreadable",
    "secondary must reject a target when the death-state API is absent")
local missingKillApiTarget = makeCombatTarget(1025, 13, 10)
missingKillApiTarget.isOnKillDone = nil
local missingKillApiOK, missingKillApiReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, missingKillApiTarget)
assert(missingKillApiOK == false and missingKillApiReason == "target death animation state unreadable",
    "secondary must reject a target when the kill-animation API is absent")
local invalidDeathStateTarget = makeCombatTarget(1028, 13, 10)
invalidDeathStateTarget.isDead = function() return nil end
local invalidDeathStateOK, invalidDeathStateReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, invalidDeathStateTarget)
assert(invalidDeathStateOK == false and invalidDeathStateReason == "target death state unreadable",
    "secondary must reject non-boolean death-state results")
local throwingDeathStateTarget = makeCombatTarget(1029, 13, 10)
throwingDeathStateTarget.isDead = function() error("simulated death-state JNI failure") end
local throwingDeathStateOK, throwingDeathStateReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, throwingDeathStateTarget)
assert(throwingDeathStateOK == false and throwingDeathStateReason == "target death state unreadable",
    "secondary must catch death-state JNI failures")
local invalidKillStateTarget = makeCombatTarget(1030, 13, 10)
invalidKillStateTarget.isOnKillDone = function() return nil end
local invalidKillStateOK, invalidKillStateReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, invalidKillStateTarget)
assert(invalidKillStateOK == false and invalidKillStateReason == "target death animation state unreadable",
    "secondary must reject non-boolean kill-animation state")
local throwingKillStateTarget = makeCombatTarget(1031, 13, 10)
throwingKillStateTarget.isOnKillDone = function() error("simulated kill-state JNI failure") end
local throwingKillStateOK, throwingKillStateReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, throwingKillStateTarget)
assert(throwingKillStateOK == false and throwingKillStateReason == "target death animation state unreadable",
    "secondary must catch kill-animation JNI failures")
end
do
    -- The optional upstream isBody helper may assume a zombie ModData shape.
    -- Combat must use the canonical enumerated body list instead of invoking it
    -- on every hostile target (including animals/NPC wrappers).
    local originalIsBody = BridgeCompanion.isBody
    BridgeCompanion.isBody = function() error("simulated optional helper failure") end
    local adapterFallbackTarget = makeCombatTarget(1026, 13, 10)
    local adapterFallbackOK = addon.Combat.acquireTarget(
        2, 77, combatRecord.generation, adapterFallbackTarget)
    assert(adapterFallbackOK == true,
        "combat exclusion must fall back to canonical bodies() enumeration when optional isBody helper throws")
    assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
        "fallback target lease must release after optional adapter failure")
    BridgeCompanion.isBody = originalIsBody
end
do
    local originalServer = BridgeServer
    BridgeServer = { isCompanionBody = function() error("simulated authoritative companion identity failure") end }
    local unreadableIdentityTarget = makeCombatTarget(1027, 13, 10)
    local unreadableIdentityOK, unreadableIdentityReason = addon.Combat.acquireTarget(
        2, 77, combatRecord.generation, unreadableIdentityTarget)
    assert(unreadableIdentityOK == false and unreadableIdentityReason == "companion identity unreadable",
        "combat must fail closed when the authoritative server companion check throws")
    BridgeServer = originalServer
end
local distantTarget = makeCombatTarget(1012, 40, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, distantTarget) == false,
    "secondary must reject targets outside its configured engagement range")
local otherFloorTarget = makeCombatTarget(1013, 13, 10)
otherFloorTarget.z = 1
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, otherFloorTarget) == false,
    "secondary must reject targets on another floor")
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, existing) == false,
    "secondary must never target another companion body")
local anonymousTarget = makeCombatTarget(1016, 13, 10)
anonymousTarget.getOnlineID = nil
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, anonymousTarget) == false,
    "secondary must reject targets without a stable runtime identity")
local unreadableHealthTarget = makeCombatTarget(1017, 13, 10)
unreadableHealthTarget.getHealth = nil
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, unreadableHealthTarget) == false,
    "secondary must fail closed when target health cannot be verified")
local missingOwnerStateTarget = makeCombatTarget(1032, 13, 10)
do
    local savedFight = BridgeFight
    BridgeFight = {}
    local missingOwnerStateOK, missingOwnerStateReason = addon.Combat.acquireTarget(
        2, 77, combatRecord.generation, missingOwnerStateTarget)
    assert(missingOwnerStateOK == false and missingOwnerStateReason == "owner reanimation state unreadable",
        "secondary must reject zombie targets when owner reanimation API is missing")
    BridgeFight = savedFight
end
local missingRelationshipTarget = makeCombatTarget(1033, 13, 10)
do
    local savedFriendlyCheck = BridgeData.friendlyNpc
    BridgeData.friendlyNpc = nil
    local missingRelationshipOK, missingRelationshipReason = addon.Combat.acquireTarget(
        2, 77, combatRecord.generation, missingRelationshipTarget)
    assert(missingRelationshipOK == false and missingRelationshipReason == "target relationship API unavailable",
        "secondary must reject zombie targets when a friendly-state filter is missing")
    BridgeData.friendlyNpc = savedFriendlyCheck
end
local unreadableOwnerStateTarget = makeCombatTarget(1018, 13, 10)
BridgeFight = { ownerRisen = function() error("simulated owner state API failure") end }
local ownerStateOK, ownerStateReason = addon.Combat.acquireTarget(
    2, 77, combatRecord.generation, unreadableOwnerStateTarget)
assert(ownerStateOK == false and ownerStateReason == "owner reanimation state unreadable",
    "secondary must reject zombie targets when owner reanimation state cannot be verified")
BridgeFight = { ownerRisen = function() return false end }
assert(addon.Combat.setMode(2, 77, combatRecord.generation, "teleport") == false,
    "combat controller must reject unknown modes")
local blockedTarget = makeCombatTarget(1005, 13, 10)
BridgeMove.lineClear = function() return false end
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, blockedTarget) == true,
    "target ownership must remain independent of the path/line-of-fire controller")
assert(addon.Combat.releaseTarget(2, 77, combatRecord.generation, "test") == true,
    "path-independent target test must release its lease")
BridgeMove.lineClear = function() return true end
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation - 1, blockedTarget) == false,
    "combat target acquisition must reject stale actor generations")

local changingTarget = makeCombatTarget(1006, 13, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, changingTarget) == true,
    "target identity-change test must acquire its initial target")
local changingTargetKey = "combat-target:0:0:0:zombie:1006"
changingTarget.id = 1007
assert(addon.Combat.validateTarget(2, 77, combatRecord.generation) == false,
    "target identity change must invalidate the current combat target")
assert(addon.WorldCoordinator.isReserved(changingTargetKey) == false,
    "invalid target identity must release its previous lease")

local stolenTarget = makeCombatTarget(1008, 13, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, stolenTarget) == true,
    "lease-theft test must acquire a target")
do
local stolenTargetKey = "combat-target:0:0:0:zombie:1008"
addon.WorldCoordinator._leases[stolenTargetKey].expiresAt = clock - 1
local stolenLeaseOK, _, stolenLeaseToken = addon.WorldCoordinator.acquire(
    stolenTargetKey, "other-actor", "combat:target", 1000)
assert(stolenLeaseOK == true and stolenLeaseToken ~= nil,
    "test actor must acquire the expired combat target lease")
assert(addon.Combat.validateTarget(2, 77, combatRecord.generation) == false,
    "secondary must drop target ownership when its lease is lost")
local stolenReserved, stolenOwner = addon.WorldCoordinator.isReserved(stolenTargetKey)
assert(stolenReserved == true and stolenOwner == "other-actor",
    "secondary cleanup must not release a replacement owner's target lease")
addon.WorldCoordinator.release(stolenTargetKey, "other-actor", "combat:target", stolenLeaseToken)
end

local passiveTarget = makeCombatTarget(1009, 13, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, passiveTarget) == true,
    "passive mode test must acquire a target first")
local passiveActionOK, passiveActionToken = addon.Combat.beginMeleeAction(
    2, 77, combatRecord.generation)
assert(passiveActionOK == true and passiveActionToken ~= nil,
    "passive mode transition test must own an active melee reservation")
assert(addon.Combat.setMode(2, 77, combatRecord.generation, "passive") == true,
    "passive combat mode must be accepted")
assert(addon.Combat.beginMeleeAction(2, 77, combatRecord.generation) == false,
    "passive mode must not reserve a new melee action")
assert(Bridge.store.dualCompanionCombatMode == "passive",
    "secondary combat mode must persist in its own store key")
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, makeCombatTarget(1014, 13, 10)) == false,
    "passive combat mode must not acquire a new target")
assert(addon.WorldCoordinator.isReserved("combat-target:0:0:0:zombie:1009") == false,
    "switching to passive mode must release target ownership")
local passiveSnapshot = addon.getControllerState(2)
assert(passiveSnapshot.control.hasActiveAction == false
    and passiveSnapshot.combat.melee.phase == "idle",
    "switching to passive must cancel the actor-owned melee action as well as its target lease")
assert(addon.Combat.setMode(2, 77, combatRecord.generation, "defend") == true,
    "secondary must return to defend mode")
assert(Bridge.store.dualCompanionCombatMode == "defend",
    "secondary combat mode changes must update only the secondary setting")
local waitModeTarget = makeCombatTarget(1015, 13, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, waitModeTarget) == true,
    "Wait mode target release test must acquire a target")
assert(addon.setMode(2, "wait") == true, "movement Wait mode must be accepted")
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(existing)
assert(addon.WorldCoordinator.isReserved("combat-target:0:0:0:zombie:1015") == false,
    "entering Wait mode must release the secondary combat target lease")
assert(addon.setMode(2, "follow") == true, "secondary must resume Follow after Wait-mode combat release")
local combatGenerationBeforeInvalidation = combatRecord.generation
local invalidationTarget = makeCombatTarget(1010, 13, 10)
assert(addon.Combat.acquireTarget(2, 77, combatRecord.generation, invalidationTarget) == true,
    "identity invalidation test must acquire a target")
local invalidationTargetKey = "combat-target:0:0:0:zombie:1010"
local invalidationActionOK, invalidationActionToken = addon.Combat.beginMeleeAction(
    2, 77, combatRecord.generation)
assert(invalidationActionOK == true and invalidationActionToken ~= nil,
    "actor invalidation test must own an active melee action token")
local traversalLeaseKey = "window:12:11:0:window:77"
local traversalLeaseOK, _, traversalLeaseToken = addon.WorldCoordinator.acquire(
    traversalLeaseKey, "77", "traversal:window", 5000)
assert(traversalLeaseOK and traversalLeaseToken ~= nil,
    "invalidation test must own an engine traversal lease")
local invalidationContext = addon.Registry.getContext(2, 77, combatRecord.generation)
assert(type(invalidationContext) == "table", "invalidation test needs the actor context")
invalidationContext.traversal.phase = "climbing"
invalidationContext.traversal.kind = "window"
invalidationContext.traversal.targetKey = traversalLeaseKey
invalidationContext.traversal.leaseToken = traversalLeaseToken
local oldActionStateName = existing.getActionStateName
existing.getActionStateName = function() return "climbwindow" end
assert(addon.Registry.invalidate(2, 77, combatRecord.generation) == true,
    "explicit actor invalidation must succeed")
assert(invalidationContext.control.action == nil
    and invalidationContext.combat.melee.phase == "idle"
    and invalidationContext.combat.melee.actionToken == nil,
    "actor invalidation must invalidate and clear its active melee action token")
existing.getActionStateName = oldActionStateName
assert(addon.WorldCoordinator.isReserved(invalidationTargetKey) == false,
    "actor invalidation must release its combat target lease")
assert(addon.WorldCoordinator.isReserved(traversalLeaseKey) == true,
    "actor invalidation during an engine-owned climb must preserve only its exact traversal lease")
assert(addon.WorldCoordinator.release(traversalLeaseKey, "77", "traversal:window", traversalLeaseToken) == true,
    "test must release the preserved traversal lease after verification")
combatRecord, combatStatus = addon.Registry.resolve(2)
assert(combatStatus == "loaded" and combatRecord.generation > combatGenerationBeforeInvalidation,
    "combat context must recover with a fresh actor generation")
BridgeMove, BridgeFight, BridgeGunfight = oldMove, oldFight, oldGunfight

end)()

-- Secondary immortality/protection regression. Run after the other controller
-- diagnostics so this actor tick cannot change their initial-state assertions.
local protectionRecord, protectionStatus = addon.Registry.resolve(2)
assert(protectionStatus == "loaded" and protectionRecord.body ~= nil,
    "protection test must resolve the exact secondary after generation recovery")
local protectionBody = protectionRecord.body
local protectionContext = addon.Registry.getContext(2, protectionRecord.persistentId, protectionRecord.generation)
assert(protectionContext ~= nil and type(protectionContext.protection) == "table",
    "secondary must own a dedicated protection context")
protectionContext.protection.ticks = 4 -- next actor tick is the health-guard boundary
Bridge.keepHealthCalls = 0
protectionBody.hp = 10
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(protectionBody)
assert(protectionBody.protection.shootable == false,
    "secondary protection must preserve the Original non-shootable flag")
assert(protectionBody.protection.invulnerable == true,
    "secondary protection must preserve the Original invulnerability flag")
assert(protectionBody.protection.godMode == true,
    "secondary protection must preserve the Original God Mode flag")
assert(protectionBody.protection.avoidDamage == true,
    "secondary protection must preserve the Original avoid-damage flag")
assert(protectionContext.protection.ticks == 5,
    "secondary protection cadence must be actor-local")
assert(Bridge.keepHealthCalls == 1 and protectionBody.hp == 100,
    "secondary must reuse Stay With Me Bridge.keepHealth on its bounded cadence")
Bridge.onZombieUpdate(protectionBody) -- duplicate callback for the same Bridge.tick
assert(protectionContext.protection.ticks == 5 and Bridge.keepHealthCalls == 1,
    "duplicate callbacks in one actor tick must not accelerate protection cadence")

-- If a required Original protection setter fails, the secondary must not advance
-- jobs/follow movement. Restore the API and verify the next actor tick recovers.
local originalSetInvulnerable = protectionBody.setInvulnerable
protectionBody.setInvulnerable = function() error("simulated invulnerability setter failure") end
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(protectionBody)
assert(type(addon.lastProtectionError) == "string"
    and addon.lastProtectionError:find("setInvulnerable failed", 1, true) ~= nil,
    "protection API failure must be diagnosed and fail closed")
protectionBody.setInvulnerable = originalSetInvulnerable
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(protectionBody)
assert(addon.lastProtectionError == nil,
    "secondary update must recover after the Original protection API is restored")

-- Preserve the Original mortal-policy gate exactly: the core humanized protection
-- flags remain, while avoid-damage/periodic health repair follow Bridge.mortal.
Bridge.mortal = true
protectionBody.protection.avoidDamage = nil
Bridge.keepHealthCalls = 0
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(protectionBody)
assert(protectionBody.protection.invulnerable == true
    and protectionBody.protection.godMode == true
    and protectionBody.protection.avoidDamage == nil
    and Bridge.keepHealthCalls == 0,
    "secondary protection must mirror the Original Bridge.mortal policy")
Bridge.mortal = false
Bridge.tick = Bridge.tick + 1
Bridge.onZombieUpdate(protectionBody)
assert(protectionBody.protection.avoidDamage == true,
    "non-mortal policy must restore the Original avoid-damage guard")

-- Sim Life profiles are persistent and strictly actor-local. Personality and
-- primary hobbies are generated once from the stable saved identity, not rerolled
-- when a profile is read again after load.
local simLife = assert(DualCompanion.SimLife)
local simInitOK, simInitCount = simLife.initializeSavedProfiles()
assert(simInitOK == true and simInitCount == 2,
    "game-start profile initialization must bind only the two saved companion identities")
local simOneOK = simLife.ensure(1)
local simTwoOK = simLife.ensure(2)
assert(simOneOK == true and simTwoOK == true, "both companion Sim Life profiles must initialize")
local simOne = assert(simLife.getProfile(1))
local simTwo = assert(simLife.getProfile(2))
assert(simOne.actorId ~= simTwo.actorId, "Sim Life profiles must bind to distinct persistent companion IDs")
assert(simTwo.autonomyEnabled == false, "new Sim Life profiles must default autonomous activity off")

-- Lua's "and/or" idiom must not fall through from a missing primary ID to the
-- secondary ID. Otherwise slot 1 can silently read or overwrite slot 2's profile.
local savedPrimaryActorId = Bridge.store.bodyId
Bridge.store.bodyId = nil
local missingPrimaryProfileOK = simLife.ensure(1)
assert(missingPrimaryProfileOK == false,
    "missing primary identity must not fall through to the secondary persistent ID")
Bridge.store.bodyId = savedPrimaryActorId
assert(simLife.getProfile(2).actorId == simTwo.actorId,
    "a failed primary profile lookup must leave the secondary profile identity untouched")
assert(simOne.hobbies.primary ~= nil and simTwo.hobbies.primary ~= nil,
    "each companion must receive a persistent personal hobby")
local simTwoSociable = simTwo.personality.sociable
simTwo.personality.sociable = 0
assert(simLife.getProfile(2).personality.sociable == simTwoSociable,
    "Sim Life profile reads must return detached snapshots")
assert(simLife.setMood(1, "happy", 70, 60000, "shared_meal") == true,
    "a real event may update Companion 1 mood")
assert(simLife.getProfile(2).mood.current == "neutral",
    "changing Companion 1 mood must not mutate Companion 2")
assert(simLife.setPreference(2, "exercise", "dislike") == true,
    "each companion must be able to persist a personal dislike")
local simTwoStored = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
simTwoStored.hobbies.likes.exercise = true -- simulate a conflicting/corrupt persisted preference
local conflictResolved = assert(simLife.getProfile(2))
assert(conflictResolved.hobbies.dislikes.exercise == true
    and conflictResolved.hobbies.likes.exercise == nil,
    "a conflicting persisted like/dislike must normalize with dislike precedence")
assert(simLife.recordActivity(2, "reading", "completed", "finished a chapter") == true,
    "completed activity must be recorded")
local simTwoAfter = assert(simLife.getProfile(2))
assert(simTwoAfter.habits.reading ~= nil and simTwoAfter.habits.reading.count == 1,
    "completed activity must strengthen only that actor's habit")
assert(simTwoAfter.totalActivities == 1 and #simTwoAfter.memories > 0,
    "activity completion must create bounded personal memory")

-- Explicit preferences must not manufacture learned experience. A first
-- completed activity starts at the neutral midpoint and only then learns.
simTwoStored.hobbies.affinity.conversation = nil
assert(simLife.setPreference(2, "conversation", "like") == true,
    "an explicit like must be accepted independently of learned affinity")
assert(simTwoStored.hobbies.affinity.conversation == nil,
    "setting a like must not create a zero-affinity penalty")
assert(simLife.setPreference(2, "conversation", "neutral") == true,
    "an explicit preference can be cleared")
assert(simTwoStored.hobbies.affinity.conversation == nil,
    "clearing a preference must not create learned affinity")
assert(simLife.recordActivity(2, "conversation", "interrupted") == true,
    "interrupted activities must be recorded")
assert(simTwoStored.hobbies.affinity.conversation == nil,
    "interrupted activities must not create learned affinity")
assert(simLife.recordActivity(2, "conversation", "completed") == true,
    "first completed activity must be recorded")
assert(simTwoStored.hobbies.affinity.conversation == 52,
    "first completed activity must learn from neutral affinity 50, not zero")
assert(simLife.setPreference(2, "conversation", "dislike") == true,
    "a learned activity can also receive an explicit dislike")
assert(simTwoStored.hobbies.affinity.conversation == 52,
    "changing explicit preference must preserve accumulated learned affinity")
assert(simLife.setPreference(2, "conversation", "neutral") == true,
    "explicit dislike can be cleared without resetting learning")
assert(simTwoStored.hobbies.affinity.conversation == 52,
    "clearing explicit preference must preserve accumulated learned affinity")
local choice = assert(simLife.chooseActivity(2, {
    safe=true, hour=14, indoor=true, weather="clear",
    available={"exercise","resting"},
}))
assert(choice.activity == "resting",
    "low-level preference/need scoring must avoid a disliked activity when a better option is available")
-- Activity providers may return sparse Lua arrays when optional capabilities
-- are filtered out. A hole must not hide valid activities after that index.
local sparseChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=14, indoor=true, weather="clear",
    available={[1]="exercise", [3]="resting"},
}))
assert(sparseChoice.activity == "resting",
    "sparse availability arrays must retain later valid entries instead of truncating at the first hole")
local emergencyChoice = assert(simLife.chooseActivity(2, {safe=false}))
assert(emergencyChoice.activity == "seek_safety",
    "unsafe environment must override hobby and leisure selection")
local malformedAvailability, malformedAvailabilityError = simLife.chooseActivity(2, {
    safe=true, available="all",
})
assert(malformedAvailability == nil
    and tostring(malformedAvailabilityError):find("available activities context", 1, true) ~= nil,
    "malformed availability providers must fail closed instead of enabling every activity")
local invalidHour, invalidHourError = simLife.chooseActivity(2, {safe=true, hour=24})
assert(invalidHour == nil and tostring(invalidHourError):find("hour context", 1, true) ~= nil,
    "out-of-range hours must be rejected instead of silently selecting a midday routine")
local invalidIndoor, invalidIndoorError = simLife.chooseActivity(2, {safe=true, indoor="inside"})
assert(invalidIndoor == nil and tostring(invalidIndoorError):find("indoor context", 1, true) ~= nil,
    "malformed indoor context must not silently change activity scoring")
local invalidSafety, invalidSafetyError = simLife.chooseActivity(2, {safe="false"})
assert(invalidSafety == nil and tostring(invalidSafetyError):find("safe context", 1, true) ~= nil,
    "malformed safety state must not be interpreted as a safe location")
local noActivities, noActivitiesError = simLife.chooseActivity(2, {safe=true, available={}})
assert(noActivities == nil and tostring(noActivitiesError):find("no available activity", 1, true) ~= nil,
    "an empty capability list must not fall back to unavailable activities")
local stablePersonality = simLife.getProfile(2).personality
simLife.ensure(2)
local stableAgain = simLife.getProfile(2).personality
assert(stableAgain.sociable == stablePersonality.sociable
    and stableAgain.curious == stablePersonality.curious,
    "personality must remain stable across repeated profile loads")

-- Learned affinity must affect future activity selection, while old profiles
-- without an affinity entry retain a neutral baseline instead of being penalized.
local affinityTraits = simTwoStored.personality
local savedTraits = {}
for trait, value in pairs(affinityTraits) do savedTraits[trait] = value; affinityTraits[trait] = 50 end
local savedPrimaryHobby = simTwoStored.hobbies.primary
local savedReadingAffinity = simTwoStored.hobbies.affinity.reading
local savedCookingAffinity = simTwoStored.hobbies.affinity.cooking
local savedReadingLike, savedCookingLike = simTwoStored.hobbies.likes.reading, simTwoStored.hobbies.likes.cooking
local savedReadingDislike, savedCookingDislike = simTwoStored.hobbies.dislikes.reading, simTwoStored.hobbies.dislikes.cooking
simTwoStored.hobbies.primary = "exercise"
simTwoStored.hobbies.likes.reading, simTwoStored.hobbies.likes.cooking = nil, nil
simTwoStored.hobbies.dislikes.reading, simTwoStored.hobbies.dislikes.cooking = nil, nil
simTwoStored.hobbies.affinity.reading = 100
simTwoStored.hobbies.affinity.cooking = 0
local affinityChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=false, weather="clear",
    available={"reading","cooking"},
}))
assert(affinityChoice.activity == "reading"
    and affinityChoice.reason:find("learned_affinity", 1, true) ~= nil,
    "strong learned affinity must influence the decision and explain its score")
simTwoStored.hobbies.affinity.reading = 0
simTwoStored.hobbies.affinity.cooking = 100
local reversedAffinityChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=false, weather="clear",
    available={"reading","cooking"},
}))
assert(reversedAffinityChoice.activity == "cooking",
    "changing learned affinity must be able to change the preferred activity")
simTwoStored.hobbies.likes.reading = true
local explicitLikeChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=false, weather="clear",
    available={"reading","cooking"},
}))
assert(explicitLikeChoice.activity == "reading",
    "an explicit like must outweigh the maximum learned-affinity disadvantage")
simTwoStored.hobbies.likes.reading = nil
simTwoStored.hobbies.dislikes.reading = true
local explicitDislikeChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=false, weather="clear",
    available={"reading","cooking"},
}))
assert(explicitDislikeChoice.activity == "cooking",
    "an explicit dislike must outweigh the maximum learned-affinity advantage")
simTwoStored.hobbies.dislikes.reading = nil
simTwoStored.hobbies.primary = savedPrimaryHobby
simTwoStored.hobbies.affinity.reading = savedReadingAffinity
simTwoStored.hobbies.affinity.cooking = savedCookingAffinity
simTwoStored.hobbies.likes.reading, simTwoStored.hobbies.likes.cooking = savedReadingLike, savedCookingLike
simTwoStored.hobbies.dislikes.reading, simTwoStored.hobbies.dislikes.cooking = savedReadingDislike, savedCookingDislike
for trait, value in pairs(savedTraits) do affinityTraits[trait] = value end

-- Daily routine and current mood are independent decision inputs. Use a fully
-- neutral profile snapshot so the assertions isolate the intended schedule/
-- mood modifiers, then restore the exact persisted profile after the suite.
local routineProfileSnapshot = assert(simLife.getProfile(2))
local routineProfile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
for trait in pairs(routineProfile.personality) do routineProfile.personality[trait] = 50 end
for need in pairs(routineProfile.needs) do routineProfile.needs[need] = 70 end
routineProfile.needs.stress = 20
routineProfile.hobbies.primary = "exercise"
routineProfile.hobbies.likes, routineProfile.hobbies.dislikes = {}, {}
routineProfile.hobbies.affinity = {
    cooking=50, reading=50, cleaning=50, watching_tv=50,
    resting=50, exercise=50, conversation=50,
}
routineProfile.habits, routineProfile.recentActivities = {}, {}
routineProfile.mood.current, routineProfile.mood.intensity = "neutral", 0
local breakfastChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=9, indoor=true, weather="clear", available={"cooking","reading"},
}))
assert(breakfastChoice.activity == "cooking"
    and breakfastChoice.reason:find("daily_routine", 1, true) ~= nil,
    "breakfast block must prefer cooking using the Viewpoint-inspired routine layer")
local choreChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=11, indoor=true, weather="clear", available={"cleaning","watching_tv"},
}))
assert(choreChoice.activity == "cleaning",
    "late-morning chores block must prefer cleaning over passive entertainment")
local eveningChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=20, indoor=true, weather="clear", available={"watching_tv","cleaning"},
}))
assert(eveningChoice.activity == "watching_tv",
    "evening block must prefer relaxing entertainment over chores")
local bedtimeChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=23, indoor=true, weather="clear", available={"resting","exercise"},
}))
assert(bedtimeChoice.activity == "resting",
    "bedtime block must prioritize rest over exercise")
routineProfile.needs.hunger, routineProfile.needs.order = 10, 70
local hungerChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=12, indoor=true, weather="clear", available={"cooking","reading"},
}))
assert(hungerChoice.activity == "cooking"
    and hungerChoice.reason:find("hunger_need", 1, true) ~= nil,
    "low simulated hunger must prioritize cooking/shared meals and explain the need")
routineProfile.needs.hunger, routineProfile.needs.order = 70, 10
local orderChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=11, indoor=true, weather="clear", available={"cleaning","reading"},
}))
assert(orderChoice.activity == "cleaning"
    and orderChoice.reason:find("order_need", 1, true) ~= nil,
    "low household-order need must prioritize cleaning and explain the need")
routineProfile.needs.hunger, routineProfile.needs.order = 70, 70
routineProfile.mood.current, routineProfile.mood.intensity = "bored", 100
local moodChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=true, weather="clear", available={"reading","cleaning"},
}))
assert(moodChoice.activity == "reading"
    and moodChoice.reason:find("current_mood", 1, true) ~= nil,
    "bored mood must increase a suitable leisure activity and explain the decision")
routineProfile.mood.current, routineProfile.mood.intensity = "tired", 100
local tiredChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=true, weather="clear", available={"resting","exercise"},
}))
assert(tiredChoice.activity == "resting"
    and tiredChoice.reason:find("current_mood", 1, true) ~= nil,
    "tired mood must prioritize rest over exercise and explain the decision")
routineProfile.mood.current, routineProfile.mood.intensity = "sad", 100
local sadChoice = assert(simLife.chooseActivity(2, {
    safe=true, hour=15, indoor=true, weather="clear", available={"conversation","cleaning"},
}))
assert(sadChoice.activity == "conversation"
    and sadChoice.reason:find("current_mood", 1, true) ~= nil,
    "sad mood must favor supportive social activity and explain the decision")
routineProfile.mood.current, routineProfile.mood.intensity = "neutral", 0
Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId] = routineProfileSnapshot

-- A primary hobby must come from the dedicated hobby catalog, not any activity.
local simStoredProfile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
simStoredProfile.hobbies.primary = "conversation"
local normalizedHobby = simLife.getProfile(2).hobbies.primary
local validPrimaryHobby = false
for _, hobby in ipairs({"cooking","reading","gardening","exercise","crafting",
        "music","watching_tv","collecting","fishing","animal_care"}) do
    if normalizedHobby == hobby then validPrimaryHobby = true end
end
assert(validPrimaryHobby and normalizedHobby ~= "conversation",
    "corrupt or legacy non-hobby activity must not become a companion's primary hobby")

-- Reading improves fun but consumes a small amount of energy. The old 'rest'
-- delta was silently ignored because 'rest' is not a modeled need.
simStoredProfile.needs.energy = 50
assert(simLife.recordActivity(2, "reading", "completed", "energy-delta-regression") == true)
assert(simLife.getProfile(2).needs.energy == 49,
    "reading completion must apply its declared energy cost to the modeled energy need")
assert(simLife.getProfile(2).needs.fun >= 76,
    "reading completion must continue to improve the fun need")

-- Passive needs use world-age hours, retain fractional progress, and never
-- consume Windows time or Companion 1's Original-owned profile.
do
    local profile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
    local originalNeeds = simLife.getProfile(2).needs
    local originalDrift = simLife.getProfile(2).needsDrift
    local originalNeedsWorldAge = profile.needsUpdatedAtWorldHours
    profile.needs = {energy=70, hunger=70, social=70, fun=70, hygiene=70, stress=20, order=50}
    profile.needsDrift = {energy=0, hunger=0, social=0, fun=0, hygiene=0, unknown_need=999}
    profile.needsUpdatedAtWorldHours = 10
    assert(simLife.getProfile(2).needsDrift.unknown_need == nil,
        "unknown passive-needs drift keys must be removed during profile normalization")
    local primaryBefore = simLife.getProfile(1).needs.hunger
    assert(simLife.advanceNeeds(1, 11, false) == false,
        "passive needs must not advance Original-owned Companion 1")
    profile.needsUpdatedAtWorldHours = nil
    local legacyHunger = profile.needs.hunger
    assert(simLife.advanceNeeds(2, 10, false) == true
        and profile.needsUpdatedAtWorldHours == 10 and profile.needs.hunger == legacyHunger,
        "legacy profiles must establish the first opt-in baseline without retroactive drain")
    assert(simLife.advanceNeeds(2, 10.5, false) == true)
    assert(profile.needs.hunger == 70 and profile.needsDrift.hunger == -0.5,
        "fractional hunger drift must accumulate instead of rounding away every tick")
    assert(simLife.advanceNeeds(2, 11.5, false) == true)
    assert(profile.needs.hunger == 69 and profile.needs.energy == 69,
        "awake world-age progression must apply bounded hunger and energy decay")
    assert(profile.needs.social == 70 and profile.needs.fun == 70,
        "sub-point social and fun drift must remain fractional until earned")
    local energyBeforeRest = profile.needs.energy
    profile.needsDrift.energy = 0
    assert(simLife.advanceNeeds(2, 13.5, true) == true)
    assert(profile.needs.energy == energyBeforeRest + 1,
        "verified resting state must recover energy using in-game hours")
    local beforeRollback = profile.needs.hunger
    assert(simLife.advanceNeeds(2, 12, false) == true)
    assert(profile.needs.hunger == beforeRollback and profile.needsUpdatedAtWorldHours == 12,
        "world-age rollback must reset the baseline without reversing or duplicating needs")
    for _, need in ipairs({"energy","hunger","social","fun","hygiene"}) do
        assert(profile.needsDrift[need] == 0,
            "world-age rollback must clear fractional drift for " .. need)
    end
    profile.needs = {energy=70, hunger=70, social=70, fun=70, hygiene=70, stress=20, order=50}
    profile.needsDrift = {energy=0, hunger=0, social=0, fun=0, hygiene=0}
    profile.needsUpdatedAtWorldHours = 100
    local cappedOK, cappedInfo = simLife.advanceNeeds(2, 1000, false)
    assert(cappedOK == true and cappedInfo.capped == true and cappedInfo.appliedHours == 24,
        "large world-age jumps must be capped to the documented catch-up window")
    assert(profile.needs.hunger == 46 and profile.needsUpdatedAtWorldHours == 1000,
        "capped catch-up must advance the baseline once and avoid repeated drain")
    profile.needs.hunger, profile.needsDrift.hunger = 0, 0
    assert(simLife.advanceNeeds(2, 1001, false) == true
        and profile.needs.hunger == 0 and profile.needsDrift.hunger == 0,
        "a need already at zero must not bank negative overflow")
    profile.needs.energy, profile.needsDrift.energy = 100, 0
    assert(simLife.advanceNeeds(2, 1002, true) == true
        and profile.needs.energy == 100 and profile.needsDrift.energy == 0,
        "a need already at one hundred must not bank positive overflow")
    assert(simLife.advanceNeeds(2, -1, false) == false,
        "world age must reject negative values")
    assert(simLife.advanceNeeds(2, 1001, "yes") == false,
        "resting state must require an explicit boolean")
    assert(simLife.getProfile(1).needs.hunger == primaryBefore,
        "Companion 1 profile needs must remain untouched")
    profile.needs = originalNeeds
    profile.needsDrift = originalDrift
    profile.needsUpdatedAtWorldHours = originalNeedsWorldAge
end

-- Normalize hostile/obsolete persisted collections into bounded, known catalogs.
simStoredProfile.habits.unknown_activity = {count=999, strength=100, lastAt=clock}
simStoredProfile.activityCounts.unknown_activity = 999
simStoredProfile.recentActivities = {[1]="reading", [3]="not_an_activity", [5]="music"}
simStoredProfile.memories = {
    [1]={kind="activity", activity="unknown_activity", outcome="completed", at=clock},
    [3]={kind="activity", activity="reading", outcome="completed", at=clock, note=string.rep("x", 300)},
}
local sanitizedSimProfile = assert(simLife.getProfile(2))
assert(sanitizedSimProfile.habits.unknown_activity == nil
    and sanitizedSimProfile.activityCounts.unknown_activity == nil,
    "unknown activity keys must be removed from persistent habit/count maps")
assert(#sanitizedSimProfile.recentActivities == 2
    and sanitizedSimProfile.recentActivities[1] == "reading"
    and sanitizedSimProfile.recentActivities[2] == "music",
    "recent activity history must be compacted to known activity identifiers")
assert(#sanitizedSimProfile.memories == 1
    and sanitizedSimProfile.memories[1].activity == "reading"
    and #sanitizedSimProfile.memories[1].note <= simLife.MAX_MEMORY_TEXT,
    "memory history must reject invalid records and bound retained text")

-- A profile created by a newer addon must be preserved and rejected, never
-- silently downgraded to this addon's schema.
local savedProfileSchema = simStoredProfile.schema
simStoredProfile.schema = simLife.VERSION + 1
local futureProfile, futureProfileError = simLife.getProfile(2)
assert(futureProfile == nil and tostring(futureProfileError):find("newer than this addon", 1, true) ~= nil,
    "newer profile schemas must fail closed without destructive downgrade")
assert(simStoredProfile.schema == simLife.VERSION + 1,
    "future profile schema marker must remain unchanged after rejection")
simStoredProfile.schema = savedProfileSchema
assert(simLife.getProfile(2) ~= nil,
    "profile access must recover after restoring the supported schema")
assert(simLife.setMood(1, "excited", 60, 1, "short_event") == true)
clock = clock + 2
assert(simLife.getProfile(1).mood.current == "neutral",
    "temporary mood must expire instead of persisting forever")
for i=1,60 do
    simLife.setMood(1, (i % 2 == 0) and "happy" or "relaxed", 30, 0, "bounded-memory-test")
end
assert(#simLife.getProfile(1).memories <= simLife.MAX_MEMORIES,
    "personal memories must remain bounded")

-- Sim Life autonomy is opt-in, exact-identity bound, safety-gated and only
-- awards learned experience after a verified stand-up completion.
do
    local seatResolver = assert(addon.SeatResolver)
    local originalEnqueueSitSeat, originalStand = seatResolver.enqueueSitSeat, seatResolver.stand
    local record, status = addon.Registry.resolve(2)
    assert(status == "loaded" and record ~= nil, "scheduler test requires the exact loaded secondary")
    local actorContext, actorGeneration = addon.Registry.getContext(2, record.persistentId, record.generation)
    assert(type(actorContext) == "table" and actorGeneration == record.generation,
        "scheduler test requires the exact actor context")
    local originalQueue, originalActive = actorContext.task.jobQueue, actorContext.task.activeJob
    actorContext.task.jobQueue, actorContext.task.activeJob = {}, nil

    -- Exercise the actual production threat scanner, not only the scheduler's
    -- injected boolean gate. Unknown/oversized lists and JNI failures are unsafe.
    local safety = assert(addon.SimLifeSafety)
    local originalZombieList = cell.getZombieList
    cell.getZombieList = function() return javaList({primary, secondary}) end
    actorContext.simLifeThreatCache = nil
    assert(safety.threatSafe(secondary, actorContext) == true,
        "threat scan must accept a bounded list containing only the two companions")
    local nearbyThreat = makeBody(880, secondary.x + 1, secondary.y)
    cell.getZombieList = function() return javaList({primary, secondary, nearbyThreat}) end
    actorContext.simLifeThreatCache = nil
    assert(safety.threatSafe(secondary, actorContext) == false,
        "living same-floor zombie within eight tiles must block Sim Life rest")
    nearbyThreat.dead = true
    actorContext.simLifeThreatCache = nil
    assert(safety.threatSafe(secondary, actorContext) == true,
        "dead nearby zombies must not block Sim Life rest")
    nearbyThreat.dead = false
    local originalThreatGetX = nearbyThreat.getX
    nearbyThreat.getX = function() error("simulated threat coordinate JNI failure") end
    actorContext.simLifeThreatCache = nil
    assert(safety.threatSafe(secondary, actorContext) == false,
        "unreadable nearby threat coordinates must fail closed")
    nearbyThreat.getX = originalThreatGetX
    local oversizedThreatList = {}
    for i = 1, 257 do oversizedThreatList[i] = primary end
    cell.getZombieList = function() return javaList(oversizedThreatList) end
    actorContext.simLifeThreatCache = nil
    assert(safety.threatSafe(secondary, actorContext) == false,
        "oversized nearby threat lists must fail closed before scanning")
    cell.getZombieList = originalZombieList
    actorContext.simLifeThreatCache = nil
    local standCalls, queuedCalls = 0, 0
    local standPendingOnce = true
    local pendingThreatStand = false
    seatResolver.enqueueSitSeat = function(slot, radius)
        assert(slot == 2 and radius == addon.SimLife.Scheduler.SEAT_RADIUS,
            "scheduler must enqueue only its bounded Companion 2 chair adapter")
        queuedCalls = queuedCalls + 1
        return true, "simlife-rest-job-" .. tostring(queuedCalls)
    end
    seatResolver.stand = function(slot)
        assert(slot == 2, "scheduler must stand only Companion 2")
        standCalls = standCalls + 1
        if standPendingOnce then
            standPendingOnce = false
            assert(type(actorContext.task.activeJob) == "table",
                "pending stand fixture requires the exact active actor task")
            actorContext.task.activeJob.cleanupPending = true
            actorContext.task.jobStatus = "cancel-callback-failed"
            actorContext.task.jobRevision = actorContext.task.jobRevision + 1
            -- Production SeatResolver returns true here because the request was
            -- accepted, although TaskRuntime still owns the active job and lease.
            return true, "chair stand-up started; animation/path cleanup is pending"
        end
        if pendingThreatStand then
            pendingThreatStand = false
            assert(type(actorContext.task.activeJob) == "table",
                "threat-interruption fixture requires the active actor task")
            actorContext.task.activeJob.cleanupPending = true
            actorContext.task.jobStatus = "cancel-callback-failed"
            actorContext.task.jobRevision = actorContext.task.jobRevision + 1
            return true, "chair stand-up started; animation/path cleanup is pending"
        end
        return true, "stand request accepted"
    end
    assert(simLife.setAutonomy(1, true) == false, "autonomy must never control Original-owned Companion 1")
    assert(simLife.setAutonomy(2, "true") == false, "autonomy setting must require a boolean")
    assert(simLife.setAutonomy(2, true) == true, "Companion 2 autonomy opt-in must persist")
    assert(simLife.isAutonomyEnabled(2) == true, "autonomy status must read the saved opt-in")

    -- Verify the production actor-update hook advances profile needs only while
    -- opt-in is enabled, including Follow mode, without dispatching an activity.
    local schedulerProfile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
    local savedNeeds = simLife.getProfile(2).needs
    local savedDrift = simLife.getProfile(2).needsDrift
    local savedNeedsAge = schedulerProfile.needsUpdatedAtWorldHours
    local savedWorldAge = worldAgeHours
    schedulerProfile.needs = {energy=70, hunger=70, social=70, fun=70, hygiene=70, stress=20, order=50}
    schedulerProfile.needsDrift = {energy=0, hunger=0, social=0, fun=0, hygiene=0}
    schedulerProfile.needsUpdatedAtWorldHours = 20
    worldAgeHours = 22
    local needsTick = simLife.updateActor(2, record.persistentId, record.generation,
        "follow", true, true)
    assert(needsTick == false and schedulerProfile.needs.hunger == 68
        and schedulerProfile.needs.energy == 69,
        "actor update must advance passive needs from world age without starting a Follow-mode activity")
    schedulerProfile.needs = savedNeeds
    schedulerProfile.needsDrift = savedDrift
    schedulerProfile.needsUpdatedAtWorldHours = savedNeedsAge
    worldAgeHours = savedWorldAge

    local beforeRestCount = simLife.getProfile(2).activityCounts.resting or 0
    local staleTick = simLife.updateActor(2, record.persistentId, record.generation + 1,
        "stay", true, true)
    assert(staleTick == false, "scheduler must reject a stale actor generation")
    local unsafeTick = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", false, true)
    assert(unsafeTick == false and queuedCalls == 0,
        "scheduler must not start when nearby-threat safety is false")
    local followTick = simLife.updateActor(2, record.persistentId, record.generation,
        "follow", true, true)
    assert(followTick == false and queuedCalls == 0,
        "autonomous rest must never start while Companion 2 is in Follow mode")
    local commandedTick = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(commandedTick == false and queuedCalls == 0,
        "scheduler must not pre-empt an actor with another task or command")
    clock = clock + 40000
    local savedHour = gameHour
    gameHour = 12
    local daytime = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(daytime == false and queuedCalls == 0,
        "rest must not be scheduled during the daytime without low-energy need")
    gameHour = savedHour
    local savedClockGetter = getGameTime
    local missingAgeProfile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
    local missingAgeNeeds = simLife.getProfile(2).needs
    local missingAgeBaseline = missingAgeProfile.needsUpdatedAtWorldHours
    getGameTime = nil
    local missingClock = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(missingClock == false and queuedCalls == 0,
        "unreadable in-game clock must fail closed")
    assert(missingAgeProfile.needs.hunger == missingAgeNeeds.hunger
        and missingAgeProfile.needsUpdatedAtWorldHours == missingAgeBaseline,
        "missing GameTime must not fall back to Windows time or Bridge ticks for needs")
    getGameTime = function()
        return {
            getTimeOfDay = function() return gameHour end,
            getNightsSurvived = function() return gameNight end,
        }
    end
    local noWorldAge = simLife.updateActor(2, record.persistentId, record.generation,
        "follow", true, true)
    assert(noWorldAge == false and missingAgeProfile.needs.hunger == missingAgeNeeds.hunger
        and missingAgeProfile.needsUpdatedAtWorldHours == missingAgeBaseline,
        "a GameTime object without getWorldAgeHours must skip passive progression")
    getGameTime = savedClockGetter
    local started, startReason = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(started == true and startReason == "rest queued" and queuedCalls == 1,
        "eligible opt-in Stay mode must queue the verified chair-rest adapter")
    local schedulerState = assert(actorContext.simLifeScheduler)
    actorContext.task.jobQueue = {{id=schedulerState.taskId, kind="sitSeat"}}
    local waiting = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(waiting == true and standCalls == 0,
        "queued rest must retain ownership without standing prematurely")
    actorContext.task.jobQueue = {}
    actorContext.task.activeJob = {id=schedulerState.taskId, kind="sitSeat", handlerState={phase="sitting", seatedAt=clock}}
    local active = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(active == true and standCalls == 0,
        "active chair rest must remain actor-owned until its bounded duration")
    clock = clock + simLife.Scheduler.REST_DURATION_MS + 1
    local pendingStand = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(pendingStand == true and standCalls == 1,
        "an accepted-but-pending stand-up must retain scheduler ownership")
    assert((simLife.getProfile(2).activityCounts.resting or 0) == beforeRestCount,
        "accepted stand request must not be mistaken for completed TaskRuntime cleanup")
    local revisionBeforeStand = schedulerState.standRevisionBefore
    assert(actorContext.task.activeJob.cleanupPending == true,
        "pending stand fixture must preserve the active TaskRuntime job/lease")
    actorContext.task.activeJob = nil
    actorContext.task.jobStatus = "cancelled"
    actorContext.task.jobRevision = revisionBeforeStand + 2
    local completed = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(completed == true and standCalls == 1,
        "rest completion must be recognized only after TaskRuntime settles stand rollback and lease release")
    assert((simLife.getProfile(2).activityCounts.resting or 0) == beforeRestCount + 1,
        "rest affinity/needs may advance only after verified stand-up")
    assert(simLife.getProfile(2).lastRestNight == "1",
        "completed rest night must persist in the Companion 2 profile")
    actorContext.task.activeJob = nil
    actorContext.task.jobQueue = {}
    clock = clock + simLife.Scheduler.DECISION_INTERVAL_MS + 1
    actorContext.simLifeScheduler = nil -- simulate controller/context recreation after chunk reload
    local restProfile = assert(simLife.getProfile(2))
    restProfile.needs.energy = 10
    local sameNight = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(sameNight == false and queuedCalls == 1,
        "scheduler must not repeat a completed rest in the same night even when energy remains critical")
    restProfile.needs.energy = 70
    gameNight = 2
    local secondStart = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(secondStart == true and queuedCalls == 2,
        "scheduler must permit one bounded rest decision in a later in-game night")
    schedulerState = assert(actorContext.simLifeScheduler)
    actorContext.task.activeJob = {id=schedulerState.taskId, kind="sitSeat",
        handlerState={phase="sitting", seatedAt=clock}}
    clock = clock + simLife.Scheduler.REST_DURATION_MS + 1
    pendingThreatStand = true
    local interrupted = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", false, false)
    assert(interrupted == true and standCalls == 2,
        "new nearby threat must request a safe stand-up")
    local interruptedOutcome = schedulerState.requestedOutcome
    assert(interruptedOutcome == "interrupted",
        "the first threat interruption reason must be frozen while rollback is pending")
    local safeAgain = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(safeAgain == true and schedulerState.requestedOutcome == "interrupted",
        "a later safe scan must not upgrade an already interrupted rest to completed")
    local interruptRevision = schedulerState.standRevisionBefore
    assert(actorContext.task.activeJob.cleanupPending == true,
        "interrupted stand must retain TaskRuntime ownership while rollback is pending")
    actorContext.task.activeJob = nil
    actorContext.task.jobStatus = "cancelled"
    actorContext.task.jobRevision = interruptRevision + 2
    local interruptedSettled = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(interruptedSettled == true and actorContext.simLifeScheduler.taskId == nil,
        "interrupted activity must settle only after TaskRuntime confirms cancellation and lease release")
    assert((simLife.getProfile(2).activityCounts.resting or 0) == beforeRestCount + 2,
        "interrupted rest must be recorded without granting a completed-only affinity bonus")
    actorContext.task.activeJob, actorContext.task.jobQueue = nil, {}
    assert(simLife.setAutonomy(2, false) == true and simLife.isAutonomyEnabled(2) == false,
        "autonomy must be explicitly disableable")
    local disabledProfile = Bridge.store.dualCompanionSimLife.profiles[simTwo.actorId]
    disabledProfile.needs = {energy=70, hunger=70, social=70, fun=70, hygiene=70, stress=20, order=50}
    disabledProfile.needsDrift = {energy=0, hunger=0, social=0, fun=0, hygiene=0}
    disabledProfile.needsUpdatedAtWorldHours = 40
    worldAgeHours = 42
    local disabled = simLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    assert(disabled == false and queuedCalls == 2,
        "disabled autonomy must not enqueue new activities")
    assert(disabledProfile.needs.hunger == 70 and disabledProfile.needs.energy == 70
        and disabledProfile.needsUpdatedAtWorldHours == 40,
        "disabled autonomy must not advance passive profile needs")
    local function findAutonomyEntry(expectedLabel)
        local entries = BridgeRadial.ringEntries("dualcompanion", 0)
        for _, entry in ipairs(entries) do
            if entry.label == expectedLabel then return entry end
        end
        return nil
    end
    local enableEntry = findAutonomyEntry("Enable Sim Life autonomy")
    assert(type(enableEntry) == "table" and type(enableEntry.run) == "function",
        "Companion 2 radial menu must expose an autonomy enable action")
    enableEntry.run()
    assert(simLife.isAutonomyEnabled(2) == true,
        "radial enable action must persist the autonomy setting")
    local disableEntry = findAutonomyEntry("Disable Sim Life autonomy")
    assert(type(disableEntry) == "table" and type(disableEntry.run) == "function",
        "radial menu must reflect the enabled autonomy state")
    disableEntry.run()
    assert(simLife.isAutonomyEnabled(2) == false,
        "radial disable action must persist the autonomy setting")
    seatResolver.enqueueSitSeat, seatResolver.stand = originalEnqueueSitSeat, originalStand
    actorContext.task.jobQueue, actorContext.task.activeJob = originalQueue, originalActive
end


-- Companion 2 eating: exact own-inventory item identity, safe-food filtering,
-- B42.23 Eat animation ownership, one-shot engine commit, cancellation and scheduler settlement.
do
    local savedInstanceof, savedBridgeSocial = instanceof, BridgeSocial
    local savedThreatSafe = addon.SimLifeSafety and addon.SimLifeSafety.threatSafe
    local eatThreatSafe = true
    addon.SimLifeSafety = addon.SimLifeSafety or {}
    addon.SimLifeSafety.threatSafe = function() return eatThreatSafe end
    BridgeSocial = {
        itemRotten = function(item) return item.rotten == true end,
        isRawMeat = function(item) return item.raw == true end,
    }
    local record, status = addon.Registry.resolve(2)
    assert(status == "loaded" and record ~= nil, "Eat adapter requires exact loaded Companion 2")
    local eatBody = record.body
    instanceof = function(body, className) return className == "IsoZombie" and body == eatBody end
    eatBody.inventoryItems = {}
    eatBody.bumpType = ""
    eatBody.action = nil
    local actorContext, generation = addon.Registry.getContext(2, record.persistentId, record.generation)
    assert(type(actorContext) == "table" and generation == record.generation,
        "Eat adapter test requires the exact secondary actor context")
    actorContext.task.jobQueue, actorContext.task.activeJob = {}, nil
    actorContext.task.jobStatus = "idle"
    actorContext.task.jobRevision = (actorContext.task.jobRevision or 0) + 1
    actorContext.task.jobCancelling, actorContext.task.jobUpdating = nil, nil

    local function foodItem(id, fullType, flags)
        flags = flags or {}
        local item = {
            id=id, fullType=fullType, container=eatBody.inventory,
            rotten=flags.rotten == true, raw=flags.raw == true,
            burnt=flags.burnt == true, frozen=flags.frozen == true,
            cooked=flags.cooked ~= false,
        }
        item.getID = function(self) return self.id end
        item.getCount = function(self) return flags.count or 1 end
        item.IsDrainable = function(self) return flags.drainable == true end
        item.getCurrentUses = function(self) return flags.currentUses or 1 end
        item.getFullType = function(self) return self.fullType end
        item.getContainer = function(self) return self.container end
        item.IsFood = function() return true end
        item.isRotten = function(self) return self.rotten end
        item.isBurnt = function(self) return self.burnt end
        item.isFrozen = function(self) return self.frozen end
        item.isCooked = function(self) return self.cooked end
        item.getType = function(self) return self.fullType:match("%.(.+)$") or self.fullType end
        item.getReplaceOnUse = function(self) return flags.replaceOnUse end
        item.getRequireInHandOrInventory = function(self)
            return flags.requiredItem and javaList({flags.requiredItem}) or javaList({})
        end
        return item
    end

    local rotten = foodItem(7001, "Base.CannedBeans", {rotten=true})
    local rawMeat = foodItem(7002, "Base.Steak", {raw=true,cooked=false})
    local burnt = foodItem(7003, "Base.BurntFood", {burnt=true})
    local frozen = foodItem(7004, "Base.FrozenFood", {frozen=true})
    local meal = foodItem(7005, "Base.Apple")
    eatBody.inventoryItems = {rotten, rawMeat, burnt, frozen, meal}
    local adapter = assert(addon.EatAdapter)
    local selected, selectError = adapter.findFood(eatBody)
    assert(selected ~= nil, tostring(selectError))
    assert(selected.itemId == meal.id and selected.itemFullType == meal.fullType,
        "Eat adapter must reject rotten, raw meat, burnt and frozen food")
    assert(adapter.hasFood(1) == false, "Eat adapter must never operate on Companion 1")

    local queued, eatJobId = adapter.enqueue(2)
    assert(queued == true and type(eatJobId) == "string",
        "Eat adapter must queue one exact inventory food identity")
    local started = addon.TaskRuntime.update(2, record.persistentId, record.generation)
    assert(started == true and eatBody.bumpType == "Eat" and eatBody.eatCalls == 0,
        "Eat task must start the actor-owned animation before consuming the item")
    local ageBeforeEat = worldAgeHours
    worldAgeHours = ageBeforeEat + adapter.DURATION_WORLD_HOURS + 0.0001
    local completed = addon.TaskRuntime.update(2, record.persistentId, record.generation)
    assert(completed == true and actorContext.task.jobStatus == "completed"
        and eatBody.removeCalls == 1 and eatBody.eatCalls == 0 and eatBody.bumpType == ""
        and eatBody.variables.BumpAnimFinished == true and meal.container == nil,
        "Eat task must remove only the exact actor-owned food item and clear its animation")
    addon.TaskRuntime.update(2, record.persistentId, record.generation)
    assert(eatBody.removeCalls == 1 and eatBody.eatCalls == 0,
        "completed Eat task must never remove the same item twice or mutate vanilla Eat stats")

    local cancelFood = foodItem(7006, "Base.Apple")
    eatBody.inventoryItems = {cancelFood}
    local cancelQueued, cancelJobId = adapter.enqueue(2)
    assert(cancelQueued == true)
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and eatBody.bumpType == "Eat")
    local callsBeforeCancel = eatBody.eatCalls
    assert(addon.TaskRuntime.cancel(2, record.persistentId, record.generation,
        cancelJobId, "user") == true)
    assert(eatBody.bumpType == "" and eatBody.eatCalls == 0
        and eatBody.variables.BumpAnimFinished == true
        and eatBody.removeCalls == 1 and cancelFood.container == eatBody.inventory,
        "cancelling before commit must clear only the owned Eat animation and preserve food")

    -- If another controller takes over the bump animation, Eat cleanup must
    -- preserve both that animation and its completion latch.
    local foreignAnimFood = foodItem(7015, "Base.Apple")
    eatBody.inventoryItems = {foreignAnimFood}
    local foreignQueued, foreignJobId = adapter.enqueue(2)
    assert(foreignQueued == true)
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and eatBody.bumpType == "Eat")
    eatBody.bumpType = "ClimbFence"
    eatBody.variables.BumpAnimFinished = false
    assert(addon.TaskRuntime.cancel(2, record.persistentId, record.generation,
        foreignJobId, "foreign-animation-takeover") == true)
    assert(eatBody.bumpType == "ClimbFence"
        and eatBody.variables.BumpAnimFinished == false
        and foreignAnimFood.container == eatBody.inventory and eatBody.removeCalls == 1,
        "Eat cleanup must not overwrite a foreign animation or its completion latch")

    -- A foreign animation must continue to block new Eat work until its owner
    -- releases it. Verify rejection does not enqueue a stale job, then restore
    -- the mock actor to idle to isolate the following threat-interruption case.
    local queueBeforeForeignGuard = #actorContext.task.jobQueue
    local foreignBlocked, foreignBlockReason = adapter.enqueue(2)
    assert(foreignBlocked == false and type(foreignBlockReason) == "string"
        and #actorContext.task.jobQueue == queueBeforeForeignGuard,
        "Eat adapter must refuse to enqueue while a foreign bump animation is active")
    eatBody:setBumpType("")
    eatBody:setVariable("BumpAnimFinished", true)
    assert(eatBody.bumpType == "" and eatBody.variables.BumpAnimFinished == true,
        "test fixture must restore the actor to idle after foreign animation ownership assertions")

    -- A foreign controller may finish and clear its bump before our cleanup
    -- callback runs. The empty bump does not transfer its completion latch back
    -- to Eat; preserve the foreign false latch in that race as well.
    local endedForeignFood = foodItem(7016, "Base.Apple")
    eatBody.inventoryItems = {endedForeignFood}
    local endedForeignQueued, endedForeignJobId = adapter.enqueue(2)
    assert(endedForeignQueued == true)
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and eatBody.bumpType == "Eat")
    eatBody:setBumpType("") -- foreign controller completed between adapter ticks
    eatBody:setVariable("BumpAnimFinished", false)
    assert(addon.TaskRuntime.cancel(2, record.persistentId, record.generation,
        endedForeignJobId, "foreign-animation-already-finished") == true)
    assert(eatBody.bumpType == "" and eatBody.variables.BumpAnimFinished == false
        and endedForeignFood.container == eatBody.inventory and eatBody.removeCalls == 1,
        "Eat cleanup must preserve a foreign completion latch after its bump type has cleared")
    eatBody:setVariable("BumpAnimFinished", true)

    local threatFood = foodItem(7012, "Base.Potato")
    eatBody.inventoryItems = {threatFood}
    local threatQueued, threatJobId = adapter.enqueue(2)
    assert(threatQueued == true)
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and eatBody.bumpType == "Eat")
    eatThreatSafe = false -- simulate a threat entering the scan radius during the animation
    local threatResult = addon.TaskRuntime.update(2, record.persistentId, record.generation)
    assert(threatResult == false and eatBody.bumpType == ""
        and eatBody.variables.BumpAnimFinished == true
        and eatBody.removeCalls == 1 and threatFood.container == eatBody.inventory,
        "a threat detected before commit must interrupt eating and preserve the food item")
    eatThreatSafe = true

    local lostFood = foodItem(7007, "Base.Carrots")
    eatBody.inventoryItems = {lostFood}
    local lostQueued = adapter.enqueue(2)
    assert(lostQueued == true)
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true)
    eatBody.inventoryItems = {} -- another system moved the exact item before commit
    worldAgeHours = worldAgeHours + adapter.DURATION_WORLD_HOURS + 0.0001
    local lostResult = addon.TaskRuntime.update(2, record.persistentId, record.generation)
    assert(lostResult == false and eatBody.eatCalls == 0
        and eatBody.removeCalls == 1 and eatBody.bumpType == "",
        "missing or moved food must abort without removing a replacement item")

    eatBody.inventoryItems = {rotten, rawMeat, burnt, frozen}
    local replacementFood = foodItem(7009, "Base.CannedSoup", {replaceOnUse="EmptyTinCan"})
    local requiredFood = foodItem(7010, "Base.BottleWater", {requiredItem="Base.BottleEmpty"})
    local stackedFood = foodItem(7011, "Base.Apple", {count=4})
    local drainableFood = foodItem(7013, "Base.Milk", {drainable=true,currentUses=4})
    local multiUseFood = foodItem(7014, "Base.Soup", {currentUses=3})
    eatBody.inventoryItems = {rotten, rawMeat, burnt, frozen, replacementFood, requiredFood,
        stackedFood, drainableFood, multiUseFood}
    local noSafeFood = adapter.hasFood(2)
    assert(noSafeFood == false, "unsafe, replacement-container, or hand-required-only inventory must not trigger autonomous eating")

    -- Exercise the production scheduler-to-TaskRuntime path, including the
    -- post-completion revision gate before Sim Life awards hunger/affinity.
    eatBody.inventoryItems = {foodItem(7008, "Base.Apple")}
    actorContext.task.jobQueue, actorContext.task.activeJob = {}, nil
    actorContext.task.jobStatus = "idle"
    actorContext.task.jobRevision = (actorContext.task.jobRevision or 0) + 1
    actorContext.simLifeScheduler = nil
    local profileKey = tostring(Bridge.store.dualCompanionBodyId)
    assert(profileKey == tostring(record.persistentId),
        "test profile key must match the current Companion 2 persistent identity")
    local profile = Bridge.store.dualCompanionSimLife.profiles[profileKey]
    assert(type(profile) == "table", "eating scheduler requires the persisted Companion 2 profile")
    profile.needs = {energy=70, hunger=20, social=70, fun=70, hygiene=70, stress=20, order=50}
    profile.needsDrift = {energy=0, hunger=0, social=0, fun=0, hygiene=0}
    profile.needsUpdatedAtWorldHours = worldAgeHours
    gameHour, gameNight = 12, 4
    assert(addon.SimLife.setAutonomy(2, true) == true
        and addon.SimLife.getProfile(2).autonomyEnabled == true,
        "Companion 2 autonomy must be enabled in the canonical profile before scheduler dispatch")
    clock = clock + addon.SimLife.Scheduler.DECISION_INTERVAL_MS + 1
    local eatingCount = profile.activityCounts.eating or 0
    local scanHasFood, scanFoodReason = addon.EatAdapter.hasFood(2)
    local scanDecision = addon.SimLife.chooseActivity(2, {safe=true,hour=12,available={eating=true}})
    local scheduled, scheduledReason = addon.SimLife.updateActor(2,
        record.persistentId, record.generation, "stay", true, true)
    assert(scheduled == true and scheduledReason == "Eat task queued"
        and type(actorContext.simLifeScheduler.eatTaskId) == "string",
        "low hunger plus safe own-inventory food must enqueue an autonomous Eat task; reason="
            .. tostring(scheduledReason) .. "; hasFood=" .. tostring(scanHasFood)
            .. "; foodReason=" .. tostring(scanFoodReason)
            .. "; decision=" .. tostring(type(scanDecision) == "table" and scanDecision.activity or nil)
            .. "; autonomy=" .. tostring(addon.SimLife.getProfile(2).autonomyEnabled)
            .. "; hunger=" .. tostring(addon.SimLife.getProfile(2).needs.hunger))
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and eatBody.bumpType == "Eat")
    local owned = addon.SimLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, false)
    assert(owned == true, "active Eat task must retain exclusive Companion 2 tick ownership")
    worldAgeHours = worldAgeHours + adapter.DURATION_WORLD_HOURS + 0.0001
    assert(addon.TaskRuntime.update(2, record.persistentId, record.generation) == true
        and actorContext.task.jobStatus == "completed")
    local settled = addon.SimLife.updateActor(2, record.persistentId, record.generation,
        "stay", true, true)
    local settledProfile = addon.SimLife.getProfile(2)
    assert(settled == true and (settledProfile.activityCounts.eating or 0) == eatingCount + 1
        and settledProfile.needs.hunger == 32 and eatBody.removeCalls == 2 and eatBody.eatCalls == 0,
        "Sim Life may award profile-only hunger recovery only after exact item removal and TaskRuntime completion")

    instanceof, BridgeSocial = savedInstanceof, savedBridgeSocial
    addon.SimLifeSafety.threatSafe = savedThreatSafe
end

local eatSourceFile = assert(io.open(
    "stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionEatAdapter.lua", "rb"),
    "cannot read actor-owned Eat adapter source")
local eatSource = eatSourceFile:read("*a")
eatSourceFile:close()
local executableEatSource = eatSource:gsub("%-%-[^\n]*", "")
assert(not executableEatSource:find("Bridge.body", 1, true)
    and not executableEatSource:find("BridgeTask.", 1, true)
    and not executableEatSource:find("BridgeInventory", 1, true)
    and not executableEatSource:find("BridgeCare.consume", 1, true)
    and not executableEatSource:find("setCollidable(false)", 1, true)
    and executableEatSource:find('safeCall(view.container, "Remove", item)', 1, true) ~= nil
    and executableEatSource:find('safeCall(body, "Eat"', 1, true) == nil,
    "Eat adapter must remove only the exact secondary inventory item without singleton, transfer, or vanilla Stats calls")

assert(addon.removeSecond() == true, "registered secondary must be removable")

-- Unexpected multi-body creation must roll back every readable body.
local originalAdd = addZombiesInOutfit
local worldBeforeRollback = #world
addZombiesInOutfit = function()
    local a = makeBody(901, 12, 11)
    local b = makeBody(902, 13, 11)
    world[#world + 1] = a
    world[#world + 1] = b
    return javaList({ a, b })
end
local multiOK = addon.spawnSecond()
assert(multiOK == false, "multi-body spawn result must be rejected")
assert(#world == worldBeforeRollback, "multi-body rollback must remove every returned body")
assert(Bridge.store.dualCompanionBodyId == nil, "multi-body rollback must not persist an identity")
addZombiesInOutfit = originalAdd

-- A throwing spawn API must restore the prior Bridge.creating value.
Bridge.creating = false
addZombiesInOutfit = function() error("simulated spawn API failure") end
local errorSpawnOK = addon.spawnSecond()
assert(errorSpawnOK == false, "throwing spawn API must fail safely")
assert(Bridge.creating == false, "spawn failure must restore the previous Bridge.creating state")
addZombiesInOutfit = originalAdd
Bridge.creating = false

-- Missing/invalid modes and slot selectors must be rejected without side effects.
local oldSaved = Bridge.store.dualCompanionBodyId
Bridge.mp = true
assert(addon.setFormationSlot(2, "left") == false, "formation controls must remain disabled in multiplayer")
Bridge.mp = false
assert(addon.setMode(1, "follow") == false, "slot 1 must not be controlled by the addon")
assert(addon.setMode(2, "teleport") == false, "unknown mode must be rejected")
assert(Bridge.store.dualCompanionBodyId == oldSaved, "invalid commands must not mutate saved identity")

local sourceFile = assert(io.open("stay/DualCompanion/42/media/lua/client/DualCompanion.lua", "rb"), "cannot read addon source")
local source = sourceFile:read("*a")
sourceFile:close()
assert(not source:find("bridge.body =", 1, true), "addon must never assign the singleton primary body")
assert(not source:find("Bridge.body =", 1, true), "addon must never assign the singleton primary body")
assert(not source:find("BridgeMove.", 1, true), "addon must not call the primary movement controller")
assert(not source:find("BridgeFight.", 1, true), "addon must not call the primary combat controller")
assert(not source:find("BridgeMelee.", 1, true), "addon must not invoke the primary singleton melee state machine")
assert(not source:find("BridgeGunfight.", 1, true), "addon must not invoke the primary singleton firearm state machine")
assert(not source:find("BridgeFight.hitTarget", 1, true), "addon must not route secondary damage through primary hit state")
assert(not source:find("BridgeFight.shoveResolve", 1, true), "addon must not route secondary shove through primary combat state")
assert(not source:find("setNoClip(true)", 1, true), "addon must never enable no-clip")
assert(not source:find("setCollidable(false)", 1, true), "addon must never disable collision")
assert(not source:find("setCollidable(true)", 1, true), "pose reservation foundation must not mutate collision state")
assert(not source:find("setBlockMovement(false)", 1, true), "addon must never bypass collision by disabling movement blocking")
assert(not source:find("emergencyTeleport", 1, true), "addon must never teleport a companion as a follow recovery")
assert(not source:find(":setHealth(", 1, true), "addon must not implement a competing companion health system")
assert(not source:find(":setDead(", 1, true), "addon must never mutate companion death state")
assert(not source:find(":setReanimateTimer(", 1, true), "addon must not rewrite companion reanimation/death lifecycle")
assert(source:find("bridge.keepHealth", 1, true) ~= nil,
    "secondary protection must reuse Stay With Me's original health guard")

local simLifeSourceFile = assert(io.open("stay/DualCompanion/42/media/lua/client/DualCompanionSimLife.lua", "rb"),
    "cannot read Sim Life source")
local simLifeSource = simLifeSourceFile:read("*a")
simLifeSourceFile:close()
assert(not simLifeSource:find(":setHealth(", 1, true)
    and not simLifeSource:find(":setDead(", 1, true),
    "Sim Life must not mutate engine health or death state")

-- Source-level contract: the addon runtime must not route secondary work through
-- the Original singleton or an outbound gift API that has not been verified.
local taskRuntimeSourceFile = assert(io.open("stay/DualCompanion/42/media/lua/client/DualCompanionTaskRuntime.lua", "rb"),
    "cannot read addon task runtime source")
local taskRuntimeSource = taskRuntimeSourceFile:read("*a")
taskRuntimeSourceFile:close()
assert(not taskRuntimeSource:find("BridgeTask.start", 1, true)
    and not taskRuntimeSource:find("BridgeTask.kinds", 1, true)
    and not taskRuntimeSource:find("BridgeInventory.giftHanded", 1, true),
    "actor-owned task runtime must not route work through Original singleton or unverified gift API")

local seatResolverSourceFile = assert(io.open(
    "stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionSeatResolver.lua", "rb"),
    "cannot read seat resolver source")
local seatResolverSource = seatResolverSourceFile:read("*a")
seatResolverSourceFile:close()
assert(not seatResolverSource:find("setCollidable(false)", 1, true)
    and not seatResolverSource:find("setCollidable(true)", 1, true),
    "actor-owned chair Sit/Stand must never change collision")
assert(not seatResolverSource:find(":setX(", 1, true)
    and not seatResolverSource:find(":setY(", 1, true)
    and not seatResolverSource:find(":setZ(", 1, true),
    "actor-owned chair Sit/Stand must never teleport or directly write actor coordinates")
assert(not seatResolverSource:find("BridgeTask.", 1, true)
    and not seatResolverSource:find("Bridge.body", 1, true),
    "actor-owned chair Sit/Stand must not call primary singleton handlers or body state")

local schedulerSourceFile = assert(io.open(
    "stay/DualCompanion/42/media/lua/client/DualCompanionSimLifeScheduler.lua", "rb"),
    "cannot read Sim Life scheduler source")
local schedulerSource = schedulerSourceFile:read("*a")
schedulerSourceFile:close()
assert(not schedulerSource:find("BridgeTask.", 1, true)
    and not schedulerSource:find("Bridge.body =", 1, true)
    and not schedulerSource:find("setCollidable(false)", 1, true)
    and not schedulerSource:find(":setX(", 1, true)
    and not schedulerSource:find(":setY(", 1, true)
    and not schedulerSource:find(":setZ(", 1, true),
    "Sim Life scheduler must use actor-owned adapters without singleton mutation, collision bypass or coordinate writes")

print("PASS: Dual Companion lifecycle, immortality protection, Sim Life profile isolation, social identity binding and fail-closed guards")
