-- Dual Companion shared world-resource lease coordinator (B42.23).
-- Runtime-only arbitration; leases are intentionally rebuilt after load/chunk loss.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local W = D.WorldCoordinator or {}
D.WorldCoordinator = W
W.VERSION = 1
W.DEFAULT_LEASE_MS = 30000
W.MAX_LEASE_MS = 300000
W.MAX_TARGET_KEY = 256
W.MAX_OWNER_ID = 128
W.MAX_TASK_ID = 128
if type(W._leases) ~= "table" then W._leases = {} end
if type(W._byOwner) ~= "table" then W._byOwner = {} end

local function id(value, max)
    local kind = type(value)
    -- Resource ownership must use stable primitive IDs. tostring(table/userdata)
    -- produces process-local addresses that can alias or change after reload.
    if kind ~= "string" and kind ~= "number" then return nil end
    if kind == "number" and (value ~= value or value == math.huge
            or value == -math.huge or value < 0) then
        return nil
    end
    local s = tostring(value)
    if s == "" or #s > max then return nil end
    return s
end

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function clock()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    if not ok or not finite(value) or value < 0 then return nil end
    return value
end

-- One canonical validator is shared by pruning and traversal-preservation paths.
-- This prevents the cleanup exception from accepting records that normal pruning
-- would reject (or vice versa).
local function validLeaseRecord(key, lease, expectedOwner, expectedToken)
    if type(key) ~= "string" or id(key, W.MAX_TARGET_KEY) ~= key
            or type(lease) ~= "table" then
        return false
    end
    local ownerId, taskId = lease.ownerId, lease.taskId
    local acquiredAt, expiresAt, token = lease.acquiredAt, lease.expiresAt, lease.token
    if type(ownerId) ~= "string" or id(ownerId, W.MAX_OWNER_ID) ~= ownerId
            or type(taskId) ~= "string" or id(taskId, W.MAX_TASK_ID) ~= taskId
            or not finite(acquiredAt) or acquiredAt < 0
            or not finite(expiresAt) or expiresAt <= acquiredAt
            or not finite(token) or token < 1 or token ~= math.floor(token) then
        return false
    end
    if expectedOwner ~= nil and ownerId ~= expectedOwner then return false end
    if expectedToken ~= nil and token ~= expectedToken then return false end
    return true
end

local function ensureState()
    if type(W._leases) ~= "table" then return false end
    if type(W._byOwner) ~= "table" then W._byOwner = {} end
    return true
end

local function removeLease(key, lease)
    if not ensureState() or W._leases[key] ~= lease then return false end
    W._leases[key] = nil
    local ownerId = type(lease) == "table" and lease.ownerId or nil
    local ownerSet = type(ownerId) == "string" and W._byOwner[ownerId] or nil
    -- The secondary index is a cache only. Corrupt index entries must never
    -- prevent authoritative lease removal or throw during actor cleanup.
    if type(ownerSet) == "table" then
        ownerSet[key] = nil
        if next(ownerSet) == nil then W._byOwner[ownerId] = nil end
    elseif ownerId ~= nil then
        W._byOwner[ownerId] = nil
    end
    return true
end

function W.prune(at)
    if not ensureState() then return 0 end
    if at == nil then
        at = clock()
    end
    -- Explicit timestamps are trusted only when callers supply a finite number;
    -- numeric strings must not be coerced into authority over lease expiry.
    -- Without a trustworthy monotonic timestamp, expiry cannot be established.
    -- Keep existing leases reserved rather than expiring them at an invented time.
    if not finite(at) or at < 0 then return 0 end
    local expired = 0
    for key, lease in pairs(W._leases) do
        local expiresAt = type(lease) == "table" and lease.expiresAt or nil
        if not validLeaseRecord(key, lease) or expiresAt <= at then
            if removeLease(key, lease) then expired = expired + 1 end
        end
    end
    return expired
end

function W.acquire(targetKey, ownerId, taskId, durationMs)
    if not ensureState() then return false, "coordinator lease table is corrupt" end
    targetKey, ownerId, taskId = id(targetKey, W.MAX_TARGET_KEY), id(ownerId, W.MAX_OWNER_ID), id(taskId, W.MAX_TASK_ID)
    if not targetKey or not ownerId or not taskId then return false, "invalid target, owner, or task identity" end
    if durationMs == nil then durationMs = W.DEFAULT_LEASE_MS end
    -- Lease duration is an internal millisecond count, not user text. Do not
    -- coerce numeric strings or fractional values into authority over expiry.
    if not finite(durationMs) or durationMs < 1000 or durationMs > W.MAX_LEASE_MS
            or durationMs ~= math.floor(durationMs) then
        return false, "lease duration outside safe bounds"
    end
    local at = clock()
    if not finite(at) or at < 0 then
        return false, "monotonic clock unavailable; refusing a lease with unbounded lifetime"
    end
    W.prune(at)
    local expiresAt = at + durationMs
    if not finite(expiresAt) or expiresAt <= at then
        return false, "lease deadline outside monotonic clock range"
    end
    local existing = W._leases[targetKey]
    if existing then
        if existing.ownerId == ownerId and existing.taskId == taskId then
            if not finite(existing.token) or existing.token < 1 or existing.token ~= math.floor(existing.token) then
                removeLease(targetKey, existing)
            else
                existing.expiresAt = at + durationMs
                if type(W._byOwner[ownerId]) ~= "table" then W._byOwner[ownerId] = {} end
                W._byOwner[ownerId][targetKey] = true
                return true, "renewed", existing.token
            end
        else
            return false, "target already reserved", existing.ownerId
        end
        return false, "target already reserved", existing.ownerId
    end
    local nextToken = finite(W._nextToken) and W._nextToken or nil
    if nextToken == nil or nextToken < 0 or nextToken ~= math.floor(nextToken) then
        -- Recover the counter above every still-live token; never reuse an active token.
        nextToken = 0
        for _, active in pairs(W._leases) do
            local activeToken = type(active) == "table" and active.token or nil
            if not finite(activeToken) or activeToken < 1 or activeToken ~= math.floor(activeToken) then
                return false, "active lease token is corrupt"
            end
            if activeToken > nextToken then nextToken = activeToken end
        end
    end
    if nextToken >= 9007199254740991 then return false, "lease token space exhausted" end
    W._nextToken = nextToken + 1
    local lease = {
        ownerId = ownerId, taskId = taskId, acquiredAt = at,
        expiresAt = expiresAt, token = W._nextToken,
    }
    W._leases[targetKey] = lease
    if type(W._byOwner[ownerId]) ~= "table" then W._byOwner[ownerId] = {} end
    W._byOwner[ownerId][targetKey] = true
    return true, "acquired", lease.token
end

function W.release(targetKey, ownerId, taskId, token)
    if not ensureState() then return false, "coordinator lease table is corrupt" end
    targetKey, ownerId, taskId = id(targetKey, W.MAX_TARGET_KEY), id(ownerId, W.MAX_OWNER_ID), id(taskId, W.MAX_TASK_ID)
    if not targetKey or not ownerId or not taskId
            or not finite(token) or token < 1 or token ~= math.floor(token) then
        return false, "valid lease identity and token are required"
    end
    local lease = W._leases[targetKey]
    if not lease or lease.ownerId ~= ownerId or lease.taskId ~= taskId or lease.token ~= token then
        return false, "lease ownership mismatch"
    end
    return removeLease(targetKey, lease)
end

function W.releaseOwner(ownerId)
    if not ensureState() then return 0 end
    ownerId = id(ownerId, W.MAX_OWNER_ID)
    if not ownerId then return 0 end
    -- Scan the authoritative lease table rather than trusting the secondary index;
    -- a damaged/missing index must not strand an actor's reservations.
    local keys = {}
    for key, lease in pairs(W._leases) do
        if type(lease) == "table" and lease.ownerId == ownerId then keys[#keys + 1] = key end
    end
    local count = 0
    for _, key in ipairs(keys) do
        local lease = W._leases[key]
        if lease and lease.ownerId == ownerId and removeLease(key, lease) then count = count + 1 end
    end
    return count
end

-- During an engine-owned climb, retain only that exact traversal reservation.
-- A broad owner cleanup would otherwise preserve unrelated combat/job leases too.
function W.releaseOwnerExcept(ownerId, keepTargetKey, keepToken)
    if not ensureState() then return 0, false end
    ownerId = id(ownerId, W.MAX_OWNER_ID)
    keepTargetKey = id(keepTargetKey, W.MAX_TARGET_KEY)
    local keepValid = ownerId ~= nil and keepTargetKey ~= nil
        and finite(keepToken) and keepToken >= 1 and keepToken == math.floor(keepToken)
    local keepLease = keepValid and W._leases[keepTargetKey] or nil
    local now = clock()
    local expiry = type(keepLease) == "table" and keepLease.expiresAt or nil
    local keepLeaseReadable = validLeaseRecord(keepTargetKey, keepLease, ownerId, keepToken)
    -- Preserve only a structurally valid, exact traversal reservation. If the clock
    -- is readable, an expired lease is not active and must not survive owner cleanup.
    -- If the clock is unavailable, expiry is unknown: retain this exact reservation
    -- conservatively rather than risk allowing another actor into an active climb.
    local kept = keepLeaseReadable and (not finite(now) or now < expiry)
    if not ownerId then return 0, false end
    local keys = {}
    for key, lease in pairs(W._leases) do
        if type(lease) == "table" and lease.ownerId == ownerId
                and not (kept and key == keepTargetKey and lease.token == keepToken) then
            keys[#keys + 1] = key
        end
    end
    local count = 0
    for _, key in ipairs(keys) do
        local lease = W._leases[key]
        if lease and lease.ownerId == ownerId and removeLease(key, lease) then count = count + 1 end
    end
    return count, kept == true
end

function W.makeTargetKey(kind, x, y, z, objectId)
    kind = id(kind, 32)
    -- Coordinates originate from engine square APIs and must remain numeric.
    -- Coercing strings here would let malformed external payloads become valid
    -- world-resource identities and potentially reserve the wrong square.
    if not kind or not finite(x) or not finite(y) or not finite(z) then
        return nil, "invalid world target coordinates or kind"
    end
    local maxExactInteger = 9007199254740991
    if math.abs(x) > maxExactInteger or math.abs(y) > maxExactInteger
            or math.abs(z) > maxExactInteger then
        return nil, "world target coordinates exceed exact integer range"
    end
    if x ~= math.floor(x) or y ~= math.floor(y) or z ~= math.floor(z) then
        return nil, "world target coordinates must be integer squares"
    end
    local suffix = "square"
    if objectId ~= nil then
        suffix = id(objectId, 96)
        if suffix == nil then return nil, "invalid world object identity" end
    end
    local key = kind .. ":" .. tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z) .. ":" .. suffix
    if #key > W.MAX_TARGET_KEY then return nil, "world target identity too long" end
    return key
end

function W.isReserved(targetKey)
    if not ensureState() then return true, nil, nil, nil end
    targetKey = id(targetKey, W.MAX_TARGET_KEY)
    if not targetKey then return false end
    local at = clock()
    if finite(at) and at >= 0 then W.prune(at) end
    local lease = W._leases[targetKey]
    if not lease then return false end
    return true, lease.ownerId, lease.taskId, lease.expiresAt, lease.token
end

function W.snapshot()
    if not ensureState() then return {} end
    local at = clock()
    if finite(at) and at >= 0 then W.prune(at) end
    local out = {}
    for key, lease in pairs(W._leases) do
        if type(lease) == "table" then
            out[#out + 1] = { targetKey=key, ownerId=lease.ownerId, taskId=lease.taskId,
                acquiredAt=lease.acquiredAt, expiresAt=lease.expiresAt, token=lease.token }
        end
    end
    return out
end

print("[DualCompanion] world-resource coordinator loaded (v" .. tostring(W.VERSION) .. ")")
