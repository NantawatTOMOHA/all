-- Stay With Me - Dual Companion: actor-owned pose/resource reservation core (B42.23)
-- This module deliberately does not play animations or mutate collision/pose flags.
-- It establishes the identity-bound reservation lifecycle required before Sit/Lay
-- adapters can safely invoke verified engine actions.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local PC = D.PoseController or {}
D.PoseController = PC
PC.VERSION = 1
PC.LEASE_MS = 30000
PC.ACTION_TTL_MS = 30000

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function validInteger(value)
    return finite(value) and value == math.floor(value)
        and math.abs(value) <= 9007199254740991
end

local function actor(slot, persistentId, generation)
    if slot ~= 2 or persistentId == nil or type(generation) ~= "number"
            or generation < 1 or generation ~= math.floor(generation) then
        return nil, nil, nil, "invalid addon actor identity"
    end
    if type(D.Registry) ~= "table" or type(D.Registry.resolve) ~= "function"
            or type(D.Registry.getContext) ~= "function" then
        return nil, nil, nil, "actor registry unavailable"
    end
    local resolveOK, record, status = pcall(D.Registry.resolve, slot)
    if not resolveOK or type(record) ~= "table" or status ~= "loaded" or record.body == nil
            or tostring(record.persistentId) ~= tostring(persistentId)
            or record.generation ~= generation then
        return nil, nil, nil, "actor identity or generation is no longer current"
    end
    local contextOK, context, contextGeneration = pcall(
        D.Registry.getContext, slot, persistentId, generation)
    if not contextOK or type(context) ~= "table" or contextGeneration ~= generation
            or type(context.pose) ~= "table" then
        return nil, nil, nil, "actor pose context unavailable"
    end
    return record, context, record.body, nil
end

local function safeNowMs()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    return ok and finite(value) and value >= 0 and value or nil
end

local function clearPose(context, token, result)
    local pose = context and context.pose
    if type(pose) ~= "table" or pose.actionToken ~= token then return false end
    pose.last = {
        kind = pose.kind, targetKey = pose.targetKey,
        status = result, closedAt = safeNowMs(),
    }
    pose.phase = "idle"
    pose.kind, pose.targetKey, pose.objectId = nil, nil, nil
    pose.x, pose.y, pose.z = nil, nil, nil
    pose.actionToken, pose.leaseToken, pose.taskId = nil, nil, nil
    pose.startedAt, pose.expiresAt = nil, nil
    return true
end

-- Public read-only actor resolver for sibling pose-target adapters. It returns
-- the exact record/body but never exposes the mutable context table.
function PC.resolveActor(slot, persistentId, generation)
    if slot ~= 2 then return nil, nil, "only addon-owned slot 2 is supported" end
    if persistentId == nil or generation == nil then
        local registry = D.Registry
        if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
            return nil, nil, "actor registry unavailable"
        end
        local ok, record, status = pcall(registry.resolve, slot)
        if not ok or type(record) ~= "table" or status ~= "loaded" then
            return nil, nil, "secondary actor is not loaded"
        end
        persistentId, generation = record.persistentId, record.generation
    end
    local record, _, body, reason = actor(slot, persistentId, generation)
    if record == nil then return nil, nil, reason end
    return record, body, nil
end

function PC.reserve(slot, persistentId, generation, kind, x, y, z, objectId)
    local record, context, _, actorError = actor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    if kind ~= "seat" and kind ~= "bed" then return false, "unsupported pose resource kind" end
    if not validInteger(x) or not validInteger(y) or not validInteger(z) then
        return false, "pose target must use finite integer square coordinates"
    end
    if type(objectId) ~= "string" and type(objectId) ~= "number" then
        return false, "stable world-object identity is required"
    end
    local objectText = tostring(objectId)
    if objectText == "" or #objectText > 96 then return false, "invalid world-object identity" end
    local pose = context.pose
    if pose.phase ~= "idle" then return false, "actor already owns a pose reservation" end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.makeTargetKey) ~= "function"
            or type(world.acquire) ~= "function" or type(world.release) ~= "function" then
        return false, "world-resource coordinator unavailable"
    end
    local keyOK, targetKey, keyError = pcall(world.makeTargetKey, kind, x, y, z, objectText)
    if not keyOK or type(targetKey) ~= "string" or targetKey == "" then
        return false, keyError or "invalid pose target"
    end
    local ownerId = tostring(record.persistentId)
    local nextId = type(pose.nextReservationId) == "number" and pose.nextReservationId or 0
    if not validInteger(nextId) or nextId < 0 or nextId >= 9007199254740000 then
        return false, "pose reservation counter is corrupt or exhausted"
    end
    nextId = nextId + 1
    pose.nextReservationId = nextId
    local taskId = "pose:" .. tostring(generation) .. ":" .. tostring(nextId)
    local leaseCallOK, leaseOK, leaseStatus, leaseToken = pcall(
        world.acquire, targetKey, ownerId, taskId, PC.LEASE_MS)
    if not leaseCallOK or leaseOK ~= true or not validInteger(leaseToken) or leaseToken < 1 then
        return false, "pose resource reservation failed: " .. tostring(leaseCallOK and leaseStatus or leaseOK)
    end
    local actionCallOK, actionOK, actionToken = pcall(
        D.Registry.beginAction, slot, persistentId, generation,
        "pose-controller", "pose_" .. kind, PC.ACTION_TTL_MS)
    if not actionCallOK or actionOK ~= true or type(actionToken) ~= "string" then
        pcall(world.release, targetKey, ownerId, taskId, leaseToken)
        return false, "actor action reservation failed: " .. tostring(actionCallOK and actionToken or actionOK)
    end
    pose.phase = "reserved"
    pose.kind, pose.targetKey, pose.objectId = kind, targetKey, objectText
    pose.x, pose.y, pose.z = x, y, z
    pose.actionToken, pose.leaseToken, pose.taskId = actionToken, leaseToken, taskId
    pose.startedAt = safeNowMs()
    pose.expiresAt = nil
    return true, actionToken
end

function PC.validate(slot, persistentId, generation, actionToken)
    local record, context, _, actorError = actor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    local pose = context.pose
    if pose.phase ~= "reserved" or pose.actionToken ~= actionToken
            or type(pose.targetKey) ~= "string" or not validInteger(pose.leaseToken) then
        return false, "pose reservation identity mismatch"
    end
    local actionCallOK, actionOK, action = pcall(
        D.Registry.validateAction, slot, persistentId, generation,
        actionToken, "pose-controller")
    if not actionCallOK or actionOK ~= true then
        return false, actionCallOK and action or "actor action validation threw"
    end
    local world = D.WorldCoordinator
    local leaseCallOK, reserved, ownerId, taskId, _, leaseToken =
        pcall(world.isReserved, pose.targetKey)
    if not leaseCallOK or reserved ~= true or ownerId ~= tostring(persistentId)
            or taskId ~= pose.taskId or leaseToken ~= pose.leaseToken then
        return false, "pose world-resource lease is no longer owned"
    end
    return true, {
        phase = pose.phase, kind = pose.kind, targetKey = pose.targetKey,
        objectId = pose.objectId, x = pose.x, y = pose.y, z = pose.z,
        actionToken = pose.actionToken, leaseToken = pose.leaseToken,
    }
end

function PC.renew(slot, persistentId, generation, actionToken)
    local valid, snapshot = PC.validate(slot, persistentId, generation, actionToken)
    if not valid then return false, snapshot end
    local record, context = actor(slot, persistentId, generation)
    if record == nil then return false, "actor identity changed during pose renewal" end
    local world = D.WorldCoordinator
    local pose = context.pose
    local ownerId = tostring(record.persistentId)
    local leaseCallOK, leaseOK, leaseStatus, leaseToken = pcall(
        world.acquire, snapshot.targetKey, ownerId, pose.taskId, PC.LEASE_MS)
    if not leaseCallOK or leaseOK ~= true or leaseToken ~= pose.leaseToken then
        -- If the old lease expired and acquire created a replacement token, release
        -- that exact replacement before closing the actor action. Never leak it.
        if leaseCallOK and leaseOK == true and validInteger(leaseToken) then
            pcall(world.release, snapshot.targetKey, ownerId, pose.taskId, leaseToken)
        end
        pcall(D.Registry.cancelAction, slot, persistentId, generation,
            actionToken, "pose-controller")
        clearPose(context, actionToken, "lease-lost")
        return false, "pose world-resource lease renewal failed: "
            .. tostring(leaseCallOK and leaseStatus or leaseOK)
    end
    local actionCallOK, actionOK, actionError = pcall(
        D.Registry.renewAction, slot, persistentId, generation,
        actionToken, "pose-controller", PC.ACTION_TTL_MS)
    if not actionCallOK or actionOK ~= true then
        pcall(world.release, snapshot.targetKey, ownerId, pose.taskId, pose.leaseToken)
        pcall(D.Registry.cancelAction, slot, persistentId, generation,
            actionToken, "pose-controller")
        clearPose(context, actionToken, "action-renewal-failed")
        return false, "pose actor action renewal failed: "
            .. tostring(actionCallOK and actionError or actionOK)
    end
    return true
end

function PC.release(slot, persistentId, generation, actionToken, result)
    result = result or "cancelled"
    if result ~= "cancelled" and result ~= "completed" and result ~= "failed" then
        return false, "invalid pose reservation result"
    end
    local valid, snapshot = PC.validate(slot, persistentId, generation, actionToken)
    if not valid then return false, snapshot end
    local record, context = actor(slot, persistentId, generation)
    local pose = context.pose
    local world = D.WorldCoordinator
    local releaseCallOK, released, releaseError = pcall(
        world.release, pose.targetKey, tostring(record.persistentId), pose.taskId, pose.leaseToken)
    if not releaseCallOK or released ~= true then
        return false, "pose lease release failed: "
            .. tostring(releaseCallOK and releaseError or released)
    end
    local closeFn = result == "completed" and D.Registry.finishAction or D.Registry.cancelAction
    local closeCallOK, closed, closeError = pcall(
        closeFn, slot, persistentId, generation, actionToken, "pose-controller")
    if not closeCallOK or closed ~= true then
        -- The exact world lease is already released. Try the cancellation path if
        -- completion failed, then clear local ownership; action TTL is the final guard.
        if result == "completed" then
            pcall(D.Registry.cancelAction, slot, persistentId, generation,
                actionToken, "pose-controller")
        end
        clearPose(context, actionToken, "action-close-failed")
        return false, "actor action lock could not be closed: "
            .. tostring(closeCallOK and closeError or closed)
    end
    clearPose(context, actionToken, result)
    return true
end

function PC.snapshot(slot, persistentId, generation)
    local _, context, _, actorError = actor(slot, persistentId, generation)
    if context == nil then return nil, actorError end
    local pose = context.pose
    return {
        phase = pose.phase, kind = pose.kind, targetKey = pose.targetKey,
        objectId = pose.objectId, x = pose.x, y = pose.y, z = pose.z,
        last = type(pose.last) == "table" and {
            kind = pose.last.kind, targetKey = pose.last.targetKey,
            status = pose.last.status, closedAt = pose.last.closedAt,
        } or nil,
    }
end

print("[DualCompanion] actor-owned pose reservation controller loaded (v" .. tostring(PC.VERSION) .. ")")
