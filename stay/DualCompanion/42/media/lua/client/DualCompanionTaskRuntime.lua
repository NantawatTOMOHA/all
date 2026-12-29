-- Actor-owned job lifecycle runtime for Stay With Me - Dual Companion (B42.23).
-- This is an execution boundary, not a port of upstream BridgeTask/BridgeChores.
-- No upstream singleton is called here. A task kind becomes executable only when
-- an audited actor-safe handler is explicitly registered by a later adapter.

DualCompanion = DualCompanion or {}
local D = DualCompanion
local RT = D.TaskRuntime or {}
D.TaskRuntime = RT

RT.VERSION = 6
RT.MAX_QUEUE = 8
RT.DEFAULT_TIMEOUT_MS = 600000
RT.MIN_TIMEOUT_MS = 1000
RT.MAX_TIMEOUT_MS = 3600000
RT.LEASE_MS = 30000
RT.CLEANUP_RETRY_MS = 1000
RT.MAX_PAYLOAD_DEPTH = 6
RT.MAX_PAYLOAD_NODES = 128
RT.MAX_PAYLOAD_STRING = 512
RT.MAX_PAYLOAD_KEY = 128
RT._handlers = type(RT._handlers) == "table" and RT._handlers or {}
RT._nextId = type(RT._nextId) == "number" and RT._nextId or 0

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function safeErrorText(value)
    local ok, message = pcall(tostring, value)
    if ok and type(message) == "string" then
        if #message > 256 then return message:sub(1, 256) end
        return message
    end
    return "unprintable callback error"
end

local function nowMs()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    if not ok or not finite(value) or value < 0 then return nil end
    return value
end

local function stableId(value, max)
    local kind = type(value)
    if kind ~= "string" and kind ~= "number" then return nil end
    if kind == "number" and (not finite(value) or value < 0) then return nil end
    local text = tostring(value)
    if text == "" or #text > max then return nil end
    return text
end

local function validText(value, max)
    return type(value) == "string" and #value > 0 and #value <= max
        and value:match("^[%w_:%-%.]+$") ~= nil
end


-- Snapshot caller-owned payloads before enqueue. Handlers receive plain data,
-- never a live reference that external code can mutate after validation.
local function clonePayload(value)
    if value == nil then return nil, nil end
    if type(value) ~= "table" then return nil, "task payload must be a table" end
    local seen, nodes = {}, 0
    local function clone(item, depth)
        local kind = type(item)
        nodes = nodes + 1
        if nodes > RT.MAX_PAYLOAD_NODES then return nil, "task payload exceeds node limit" end
        if kind == "nil" or kind == "boolean" then return item, nil end
        if kind == "number" then
            if not finite(item) then return nil, "task payload contains a non-finite number" end
            return item, nil
        end
        if kind == "string" then
            if #item > RT.MAX_PAYLOAD_STRING then return nil, "task payload string is too long" end
            return item, nil
        end
        if kind ~= "table" then return nil, "task payload contains an unsupported value" end
        if depth >= RT.MAX_PAYLOAD_DEPTH then return nil, "task payload is too deeply nested" end
        if getmetatable(item) ~= nil then return nil, "task payload metatables are not allowed" end
        if seen[item] then return nil, "task payload contains a cycle" end
        seen[item] = true
        local copy = {}
        for key, child in pairs(item) do
            local keyType = type(key)
            if keyType == "string" then
                if #key == 0 or #key > RT.MAX_PAYLOAD_KEY then
                    seen[item] = nil
                    return nil, "task payload contains an invalid key"
                end
            elseif keyType == "number" then
                if not finite(key) then
                    seen[item] = nil
                    return nil, "task payload contains a non-finite key"
                end
            else
                seen[item] = nil
                return nil, "task payload keys must be strings or finite numbers"
            end
            local copied, err = clone(child, depth + 1)
            if err ~= nil then
                seen[item] = nil
                return nil, err
            end
            copy[key] = copied
        end
        seen[item] = nil
        return copy, nil
    end
    return clone(value, 0)
end

local function timeoutValue(value)
    if value == nil then return RT.DEFAULT_TIMEOUT_MS end
    if not finite(value) or value < RT.MIN_TIMEOUT_MS or value > RT.MAX_TIMEOUT_MS then
        return nil
    end
    return math.floor(value)
end

local function actor(slot, persistentId, generation)
    local stablePersistentId = stableId(persistentId, 128)
    if slot ~= 2 or stablePersistentId == nil or not finite(generation)
            or generation < 1 or generation ~= math.floor(generation) then
        return nil, nil, "invalid secondary actor identity"
    end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, nil, "actor registry unavailable"
    end
    local resolveOK, record, status = pcall(registry.resolve, slot)
    if not resolveOK then return nil, nil, "actor registry resolution threw" end
    if status ~= "loaded" or type(record) ~= "table" then
        return nil, nil, "actor is not loaded"
    end
    -- Treat Registry records and context tables as hostile extension boundaries.
    -- A metatable may throw or redirect reads after Registry.resolve succeeds.
    local recordOK, body, recordId, recordGeneration = pcall(function()
        return record.body, record.persistentId, record.generation
    end)
    if not recordOK or body == nil then
        return nil, nil, "actor record is unreadable"
    end
    local identityOK = pcall(function()
        return stableId(recordId, 128) == stablePersistentId
            and recordGeneration == generation
    end)
    local identityMatches = false
    if identityOK then
        local checkOK, matches = pcall(function()
            return stableId(recordId, 128) == stablePersistentId
                and recordGeneration == generation
        end)
        identityMatches = checkOK and matches == true
    end
    if not identityMatches then
        return nil, nil, "actor identity or generation changed"
    end
    local contextOK, context, contextGeneration, contextId =
        pcall(registry.getContext, slot, persistentId, generation)
    if not contextOK or type(context) ~= "table" then
        return nil, nil, "actor task context unavailable"
    end
    local fieldsOK, task, identity = pcall(function()
        return rawget(context, "task"), rawget(context, "identity")
    end)
    if not fieldsOK or type(task) ~= "table" or type(identity) ~= "table" then
        return nil, nil, "actor task context unavailable"
    end
    local identityReadOK, matches = pcall(function()
        return contextGeneration == generation
            and stableId(contextId, 128) == stablePersistentId
            and stableId(rawget(identity, "persistentId"), 128) == stablePersistentId
            and rawget(identity, "generation") == generation
            and rawget(identity, "slot") == 2
    end)
    if not identityReadOK or matches ~= true then
        return nil, nil, "actor context identity mismatch"
    end
    return record, context, nil
end

local function validDenseQueue(queue)
    if type(queue) ~= "table" then return false end
    local count, highest = 0, 0
    for key, value in pairs(queue) do
        if type(key) ~= "number" or not finite(key) or key < 1
                or key ~= math.floor(key) or type(value) ~= "table" then
            return false
        end
        count = count + 1
        if key > highest then highest = key end
    end
    return count == highest and highest <= RT.MAX_QUEUE
end

local function taskState(context)
    local task = context.task
    if not validDenseQueue(task.jobQueue) then
        task.jobQueue = {}
        task.jobStatus = "corrupt-queue-cleared"
        task.jobRevision = (finite(task.jobRevision) and task.jobRevision or 0) + 1
    end
    if type(task.jobRevision) ~= "number" or not finite(task.jobRevision)
            or task.jobRevision < 0 or task.jobRevision ~= math.floor(task.jobRevision) then
        task.jobRevision = 0
    end
    if task.activeJob ~= nil and type(task.activeJob) ~= "table" then
        task.activeJob = nil
        task.jobStatus = "corrupt-active-cleared"
        task.jobRevision = task.jobRevision + 1
    end
    return task
end

local function ownerId(context)
    local identity = context.identity
    if type(identity) ~= "table" then return nil end
    return stableId(identity.persistentId, 128)
end

local function coordinator()
    local value = D.WorldCoordinator
    if type(value) ~= "table" or type(value.acquire) ~= "function"
            or type(value.release) ~= "function" then return nil end
    return value
end

local function validLeaseToken(token)
    return finite(token) and token >= 1 and token == math.floor(token)
end

local function releaseLease(job, context)
    if type(job) ~= "table" or job.targetKey == nil then return true end
    if not validLeaseToken(job.leaseToken) then return false end
    local world = coordinator()
    local owner = ownerId(context)
    if world == nil or owner == nil then return false end
    local callOK, ok, detail = pcall(world.release,
        job.targetKey, owner, job.id, job.leaseToken)
    if callOK and ok == true then
        job.leaseToken = nil
        return true
    end
    if callOK and detail == "lease ownership mismatch" then
        -- The exact lease is no longer ours (expired, removed, or replaced).
        -- Handler rollback has already settled before this point; do not try to
        -- release a replacement owner's lease or retain an impossible cleanup.
        job.leaseToken = nil
        job.leaseLost = true
        return true
    end
    return false
end

-- Handlers receive a detached job view. Runtime identity, lease and deadline
-- fields are never shared with adapter code; only bounded plain-data state is
-- copied back after start/update. Payload remains immutable intent.
local function handlerJobView(job)
    local payload, payloadError = clonePayload(job.payload)
    if payloadError ~= nil then return nil, payloadError end
    local state, stateError = clonePayload(job.handlerState or {})
    if stateError ~= nil or type(state or {}) ~= "table" then
        return nil, stateError or "handler state must be a table"
    end
    return {
        id = job.id, kind = job.kind, targetKey = job.targetKey,
        payload = payload, enqueuedAt = job.enqueuedAt, timeoutMs = job.timeoutMs,
        startedAt = job.startedAt, deadline = job.deadline, status = job.status,
        state = state or {},
    }, nil
end

-- The handler gets the actor's public identity and non-task controller
-- references, but never the live task table or mutable registry identity.
-- Per-job progress belongs in job.state, not context.task.
local function handlerContextView(context)
    local view = {}
    for key, value in pairs(context) do
        if key ~= "identity" and key ~= "task" then view[key] = value end
    end
    local identity = context.identity
    view.identity = {
        slot = identity.slot,
        persistentId = identity.persistentId,
        generation = identity.generation,
    }
    local task = context.task
    view.task = {
        jobStatus = task.jobStatus,
        jobRevision = task.jobRevision,
    }
    return view
end

local function invokeHandler(handler, method, record, context, job, reason, persistState)
    if type(handler) ~= "table" or type(handler[method]) ~= "function" then
        return false, "task handler callback unavailable"
    end
    local view, viewError = handlerJobView(job)
    if view == nil then return false, viewError end
    local actorView = handlerContextView(context)
    local ok, result, detail = pcall(handler[method], record.body, actorView, view, reason)
    -- Persist a valid detached state snapshot even when the callback throws.
    -- start/update may have already performed a world or actor side effect before
    -- the exception; cancel() needs the latest rollback intent to undo it safely.
    -- Never copy malformed state back, and never let a state-copy failure mask a
    -- successful callback as a valid lifecycle transition.
    if persistState then
        if type(view.state) ~= "table" then
            return false, ok and "handler state must remain a table"
                or (safeErrorText(result) .. "; handler state must remain a table")
        end
        local stateCopy, stateError = clonePayload(view.state)
        if stateError ~= nil or type(stateCopy) ~= "table" then
            local reasonText = stateError or "handler state is invalid"
            return false, ok and reasonText or (safeErrorText(result) .. "; " .. reasonText)
        end
        job.handlerState = stateCopy
    end
    return ok, result, detail
end

local function safeCancel(handler, record, context, job, reason)
    if type(handler) ~= "table" or type(handler.cancel) ~= "function" then return true end
    -- cancel() is itself a stateful rollback transaction. If it partially
    -- restores the world and then throws/returns false, the next cleanup retry
    -- must receive its latest progress marker, just as start/update retries do.
    local ok, result = invokeHandler(handler, "cancel", record, context, job, reason, true)
    return ok and result ~= false
end

local function scheduleCleanupRetry(job)
    local at = nowMs()
    if at == nil then
        job.cleanupRetryAt = nil
        return
    end
    local deadline = at + RT.CLEANUP_RETRY_MS
    job.cleanupRetryAt = finite(deadline) and deadline > at and deadline or nil
end

local function finish(task, record, context, job, status, reason, callCancel)
    -- Cleanup is a two-phase operation: settle the handler first, then release
    -- its exclusive world lease. Never clear activeJob or unlock the target
    -- while rollback is still failing.
    if job.cleanupPending ~= true then
        job.cleanupTerminalStatus = status
        job.cleanupReason = reason
        job.cleanupNeedsCancel = callCancel == true
    end

    if job.cleanupNeedsCancel == true then
        local handler = RT._handlers[job.kind]
        if not safeCancel(handler, record, context, job, job.cleanupReason) then
            job.cleanupPending = true
            scheduleCleanupRetry(job)
            job.status = "cleanup-pending"
            task.activeJob = job
            task.jobStatus = "cancel-callback-failed"
            task.jobRevision = task.jobRevision + 1
            return false
        end
        -- A successful rollback is not repeated if lease release subsequently
        -- fails. Handler cancel callbacks must be idempotent for crash recovery.
        job.cleanupNeedsCancel = false
    end

    if not releaseLease(job, context) then
        job.cleanupPending = true
        scheduleCleanupRetry(job)
        job.status = "cleanup-pending"
        task.activeJob = job
        task.jobStatus = "lease-release-failed"
        task.jobRevision = task.jobRevision + 1
        return false
    end

    job.cleanupPending = nil
    job.cleanupNeedsCancel = nil
    job.cleanupRetryAt = nil
    job.status = job.cleanupTerminalStatus or status
    job.reason = job.cleanupReason
    job.finishedAt = nowMs()
    job.cleanupTerminalStatus = nil
    job.cleanupReason = nil
    task.activeJob = nil
    task.jobStatus = job.status
    task.jobRevision = task.jobRevision + 1
    return true
end

local function callbackResult(ok, result)
    if not ok then return "failed", safeErrorText(result) end
    if result == "completed" then return "completed", nil end
    if result == true or result == "running" then return "running", nil end
    if result == false then return "failed", "handler rejected task" end
    return "failed", "handler returned an invalid lifecycle result"
end

function RT.register(kind, handler)
    if not validText(kind, 64) or type(handler) ~= "table"
            or type(rawget(handler, "start")) ~= "function"
            or type(rawget(handler, "update")) ~= "function"
            or type(rawget(handler, "cancel")) ~= "function" then
        return false, "handler requires a valid kind, start, update, and cancel functions"
    end
    if rawget(RT._handlers, kind) ~= nil then return false, "task handler already registered" end
    RT._handlers[kind] = {
        start = rawget(handler, "start"),
        update = rawget(handler, "update"),
        cancel = rawget(handler, "cancel"),
        validate = type(rawget(handler, "validate")) == "function" and rawget(handler, "validate") or nil,
    }
    return true
end

function RT.enqueue(slot, persistentId, generation, kind, targetKey, payload, options)
    local record, context, actorError = actor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    if not validText(kind, 64) or RT._handlers[kind] == nil then
        return false, "unsupported task kind"
    end
    if targetKey ~= nil and (type(targetKey) ~= "string" or targetKey == "" or #targetKey > 256) then
        return false, "invalid task target key"
    end
    if payload ~= nil and type(payload) ~= "table" then return false, "task payload must be a table" end
    local payloadCopy, payloadError = clonePayload(payload)
    if payloadError ~= nil then return false, payloadError end
    if options ~= nil and type(options) ~= "table" then return false, "task options must be a table" end
    local timeout = timeoutValue(options ~= nil and options.timeoutMs or nil)
    if timeout == nil then return false, "task timeout outside safe bounds" end
    local now = nowMs()
    if now == nil then return false, "monotonic clock unavailable" end

    local task = taskState(context)
    if task.jobCancelling == true then return false, "task cancellation is active" end
    if task.jobUpdating == true then return false, "task update is active" end
    if ownerId(context) == nil then return false, "stable actor owner unavailable" end
    if #task.jobQueue >= RT.MAX_QUEUE then return false, "task queue full" end
    if type(task.activeJob) == "table" and targetKey ~= nil
            and task.activeJob.targetKey == targetKey then
        return false, "target already queued or active for this actor"
    end
    for i = 1, #task.jobQueue do
        local queued = task.jobQueue[i]
        if type(queued) ~= "table" then return false, "task queue is corrupt" end
        if targetKey ~= nil and queued.targetKey == targetKey then
            return false, "target already queued or active for this actor"
        end
    end

    if not finite(RT._nextId) or RT._nextId < 0 or RT._nextId ~= math.floor(RT._nextId) then
        return false, "task ID counter is corrupt"
    end
    if RT._nextId >= 9007199254740000 then return false, "task ID space exhausted" end
    RT._nextId = RT._nextId + 1
    -- Owner identity is carried separately by the lease; keep task IDs bounded
    -- even if a future persistent identity format becomes longer than an integer.
    local jobId = tostring(generation) .. ":job:" .. tostring(RT._nextId)
    task.jobQueue[#task.jobQueue + 1] = {
        id = jobId, kind = kind, targetKey = targetKey,
        payload = payloadCopy, handlerState = {}, enqueuedAt = now, timeoutMs = timeout,
        status = "queued",
    }
    task.jobStatus = "queued"
    task.jobRevision = task.jobRevision + 1
    return true, jobId
end

function RT.cancel(slot, persistentId, generation, jobId, reason)
    local record, context, actorError = actor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    local task = taskState(context)
    if task.jobUpdating == true or task.jobCancelling == true then
        return false, "task callback is active"
    end
    reason = validText(reason or "user", 64) and (reason or "user") or "cancelled"
    -- Cancellation hooks are external callbacks. Block recursive cancel and
    -- enqueue attempts until the active rollback and queue mutation are complete.
    task.jobCancelling = true
    local callOK, result, detail = pcall(function()
        local activeResult = true
        if type(task.activeJob) == "table"
                and (jobId == nil or task.activeJob.id == jobId) then
            local active = task.activeJob
            activeResult = finish(task, record, context, active, "cancelled", reason, true)
            if jobId ~= nil then return activeResult end
        end
        if type(task.jobQueue) ~= "table" then return false, "task queue is corrupt" end
        if jobId == nil then
            if #task.jobQueue > 0 then
                task.jobQueue = {}
                task.jobRevision = task.jobRevision + 1
            end
            if activeResult and task.jobStatus ~= "idle" then
                task.jobStatus = "idle"
                task.jobRevision = task.jobRevision + 1
            end
            -- Preserve the precise cleanup failure set by finish(); do not collapse
            -- a failed handler rollback into the unrelated lease-release status.
            return activeResult, "cancelled"
        end
        for i = #task.jobQueue, 1, -1 do
            local queued = task.jobQueue[i]
            if type(queued) == "table" and queued.id == jobId then
                table.remove(task.jobQueue, i)
                task.jobRevision = task.jobRevision + 1
                task.jobStatus = #task.jobQueue > 0 and "queued" or "idle"
                return true
            end
        end
        return false, "job not found"
    end)
    task.jobCancelling = nil
    if not callOK then
        task.jobStatus = "cancel-runtime-error"
        task.jobRevision = task.jobRevision + 1
        return false, safeErrorText(result)
    end
    return result, detail
end

local function updateJob(slot, persistentId, generation)
    local record, context = actor(slot, persistentId, generation)
    if record == nil then return false, "actor unavailable" end
    local task = taskState(context)
    local now = nowMs()
    if now == nil then return false, "monotonic clock unavailable" end
    local active = task.activeJob

    if active == nil then
        if #task.jobQueue == 0 then
            if task.jobStatus ~= "idle" then
                task.jobStatus = "idle"
                task.jobRevision = task.jobRevision + 1
            end
            return false, "idle"
        end
        local nextJob = table.remove(task.jobQueue, 1)
        if type(nextJob) ~= "table" or not validText(nextJob.id, 128)
                or not validText(nextJob.kind, 64) then
            task.jobStatus = "corrupt-queue-entry"
            task.jobRevision = task.jobRevision + 1
            return false, "corrupt queue entry discarded"
        end
        local handler = rawget(RT._handlers, nextJob.kind)
        if handler == nil then
            task.jobStatus = "unsupported-handler"
            task.jobRevision = task.jobRevision + 1
            return false, "task handler disappeared"
        end
        local owner = ownerId(context)
        if owner == nil then
            task.jobStatus = "invalid-owner"
            task.jobRevision = task.jobRevision + 1
            return false, "stable actor owner unavailable"
        end
        local timeout = timeoutValue(nextJob.timeoutMs)
        local deadline = timeout ~= nil and finite(nextJob.enqueuedAt)
            and (nextJob.enqueuedAt + timeout) or nil
        if not finite(nextJob.enqueuedAt) or nextJob.enqueuedAt < 0
                or nextJob.enqueuedAt > now or deadline == nil or not finite(deadline)
                or now >= deadline then
            nextJob.status = "rejected"
            task.jobStatus = "task-queue-timeout-or-invalid-timing"
            task.jobRevision = task.jobRevision + 1
            return false, "task expired in queue or timing is outside monotonic clock range"
        end
        nextJob.timeoutMs = timeout
        if nextJob.targetKey ~= nil then
            local world = coordinator()
            if world == nil then
                task.jobQueue[#task.jobQueue + 1] = nextJob
                task.jobStatus = "coordinator-unavailable"
                task.jobRevision = task.jobRevision + 1
                return false, "world coordinator unavailable"
            end
            local acquireOK, claimed, leaseStatus, token = pcall(world.acquire,
                nextJob.targetKey, owner, nextJob.id, RT.LEASE_MS)
            if not acquireOK or not claimed then
                task.jobQueue[#task.jobQueue + 1] = nextJob
                task.jobStatus = "waiting-resource"
                task.jobRevision = task.jobRevision + 1
                return false, "target unavailable: " .. safeErrorText(acquireOK and leaseStatus or claimed)
            end
            nextJob.leaseToken = token
            if not validLeaseToken(token) then
                local released = releaseLease(nextJob, context)
                nextJob.status = "rejected"
                task.jobStatus = released and "invalid-lease-token" or "lease-release-failed"
                task.jobRevision = task.jobRevision + 1
                return false, "coordinator returned an invalid lease token"
            end
        end
        if handler.validate ~= nil then
            local validOK, validResult, validReason =
                invokeHandler(handler, "validate", record, context, nextJob, nil, false)
            if not validOK or validResult ~= true then
                local released = releaseLease(nextJob, context)
                nextJob.status = "rejected"
                -- Validation rejection is not a clean rollback if the acquired
                -- world-object lease could not be released. Keep that failure
                -- visible so callers never mistake a stranded lease for a safe
                -- validation-only rejection.
                task.jobStatus = released and "validation-failed" or "lease-release-failed"
                task.jobRevision = task.jobRevision + 1
                return false, validOK and (validReason or "task validation rejected") or safeErrorText(validResult)
            end
        end
        nextJob.startedAt = now
        nextJob.deadline = deadline
        task.activeJob = nextJob
        task.jobStatus = "starting"
        local startCallOK, startResult, startDetail =
            invokeHandler(handler, "start", record, context, nextJob, nil, true)
        local startStatus, startReason = callbackResult(startCallOK, startResult)
        if startCallOK and startDetail ~= nil and startStatus == "failed" then
            startReason = startDetail
        end
        if task.activeJob ~= nextJob then
            releaseLease(nextJob, context)
            return false, "task invalidated during start callback"
        end
        if startStatus == "completed" then
            local finishOK = finish(task, record, context, nextJob, "completed", nil, false)
            if not finishOK then
                return false, task.jobStatus or "task completion cleanup failed"
            end
            return true, "completed"
        elseif startStatus ~= "running" then
            finish(task, record, context, nextJob, "failed", startReason, true)
            return false, startReason
        end
        nextJob.status = "running"
        task.jobStatus = "running"
        task.jobRevision = task.jobRevision + 1
        return true, "started"
    end

    if type(active) == "table" and active.cleanupPending == true then
        if finite(active.cleanupRetryAt) and now < active.cleanupRetryAt then
            return false, "cleanup retry deferred"
        end
        local cleanupStatus = active.cleanupTerminalStatus or "cancelled"
        local cleanupReason = active.cleanupReason
        local cleanupNeedsCancel = active.cleanupNeedsCancel == true
        local settled = finish(task, record, context, active,
            cleanupStatus, cleanupReason, cleanupNeedsCancel)
        return false, settled and cleanupStatus or (task.jobStatus or "cleanup pending")
    end

    if type(active) ~= "table" or not validText(active.id, 128)
            or not validText(active.kind, 64) then
        task.activeJob = nil
        task.jobStatus = "corrupt-active-cleared"
        task.jobRevision = task.jobRevision + 1
        return false, "corrupt active job cleared"
    end
    if not finite(active.deadline) or now >= active.deadline then
        finish(task, record, context, active, "failed", "task timeout", true)
        return false, "task timeout"
    end
    if task.activeJob ~= active then return false, "active task changed during update" end
    local handler = rawget(RT._handlers, active.kind)
    if handler == nil then
        finish(task, record, context, active, "failed", "task handler unavailable", false)
        return false, "task handler unavailable"
    end
    if active.targetKey ~= nil then
        local world = coordinator()
        if world == nil then
            finish(task, record, context, active, "failed", "world coordinator unavailable", true)
            return false, "world coordinator unavailable"
        end
        local renewOK, renewed, leaseStatus, token = pcall(world.acquire,
            active.targetKey, ownerId(context), active.id, RT.LEASE_MS)
        if not renewOK or not renewed or token ~= active.leaseToken then
            finish(task, record, context, active, "failed", "world resource lease lost", true)
            return false, "world resource lease lost"
        end
    end
    local updateCallOK, updateResult, updateDetail =
        invokeHandler(handler, "update", record, context, active, nil, true)
    local updateStatus, updateReason = callbackResult(updateCallOK, updateResult)
    if updateCallOK and updateDetail ~= nil and updateStatus == "failed" then
        updateReason = updateDetail
    end
    if task.activeJob ~= active then return false, "task invalidated during update callback" end
    if updateStatus == "completed" then
        local finishOK = finish(task, record, context, active, "completed", nil, false)
        if not finishOK then
            return false, task.jobStatus or "task completion cleanup failed"
        end
        return true, "completed"
    elseif updateStatus ~= "running" then
        finish(task, record, context, active, "failed", updateReason, true)
        return false, updateReason
    end
    return true, "running"
end


function RT.update(slot, persistentId, generation)
    local record, context, actorError = actor(slot, persistentId, generation)
    if context == nil then return false, actorError end
    local task = taskState(context)
    if task.jobUpdating == true then return false, "task update is reentrant" end
    if task.jobCancelling == true then return false, "task cancellation is active" end
    task.jobUpdating = true
    local ok, result, reason = pcall(updateJob, slot, persistentId, generation)
    task.jobUpdating = nil
    if not ok then
        -- An unexpected runtime exception must not leave an active handler and
        -- its world lease alive while the caller resumes Follow movement.
        -- The actor was resolved immediately before this synchronous update;
        -- cleanup is still protected because corrupted state must fail closed.
        local cleanupOK = pcall(function()
            local active = task.activeJob
            if type(active) == "table" then
                finish(task, record, context, active, "failed",
                    "task runtime exception: " .. safeErrorText(result), true)
            else
                task.jobStatus = "runtime-error"
                task.jobRevision = task.jobRevision + 1
            end
        end)
        if not cleanupOK then
            -- Preserve the active record and its lease if even the cleanup
            -- coordinator throws. The lease TTL is the final recovery boundary;
            -- dropping the record here could expose a still-mutating resource.
            pcall(function()
                task.jobStatus = "runtime-error-cleanup-pending"
                task.jobRevision = (finite(task.jobRevision) and task.jobRevision or 0) + 1
            end)
        end
        return false, safeErrorText(result)
    end
    return result, reason
end

function RT.onActorInvalidated(slot, context)
    if slot ~= 2 or type(context) ~= "table" or type(context.task) ~= "table" then return false end
    local task = context.task
    local active = task.activeJob
    local retainedLease = false
    if type(active) == "table" and active.targetKey ~= nil then
        -- A stale Java body must never receive handler.cancel. But releasing its
        -- world lease here would be equally unsafe: the handler may have changed
        -- the world and still require rollback. Stop renewing the exact lease and
        -- let the coordinator's bounded TTL expire it; the next acquire prunes it.
        task.invalidatedLease = {
            targetKey = type(active.targetKey) == "string" and active.targetKey or nil,
            ownerId = ownerId(context),
            taskId = type(active.id) == "string" and active.id or nil,
            token = validLeaseToken(active.leaseToken) and active.leaseToken or nil,
            retainedAt = nowMs(),
            expiresByCoordinatorTTL = true,
        }
        retainedLease = true
    end
    task.activeJob = nil
    task.jobQueue = {}
    task.jobStatus = retainedLease and "actor-invalidated-lease-retained" or "actor-invalidated"
    task.jobRevision = (finite(task.jobRevision) and task.jobRevision or 0) + 1
    return true
end

function RT.snapshot(slot, persistentId, generation)
    local _, context, err = actor(slot, persistentId, generation)
    if context == nil then return nil, err end
    local task = taskState(context)
    local active = task.activeJob
    return {
        status = tostring(task.jobStatus or "idle"),
        queued = #task.jobQueue,
        activeId = type(active) == "table" and active.id or nil,
        activeKind = type(active) == "table" and active.kind or nil,
        revision = task.jobRevision,
    }
end


-- First audited upstream task adapter: direct, adjacent IsoLightSwitch toggles.
-- This intentionally does not port BridgeTask.U.openingUpdate or its singleton
-- route/queue state. The adapter only performs one already-reachable switch.
local function lightFiniteInteger(value, minimum, maximum)
    return finite(value) and value == math.floor(value)
        and value >= minimum and value <= maximum
end


local function worldSquareLists(x, y, z, label)
    if not lightFiniteInteger(x, -1000000, 1000000)
            or not lightFiniteInteger(y, -1000000, 1000000)
            or not lightFiniteInteger(z, -8, 32) then
        return nil, "invalid " .. label .. " coordinates"
    end
    if type(getCell) ~= "function" or type(instanceof) ~= "function" then
        return nil, "world object inspection API unavailable"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return nil, "world cell unavailable" end
    local squareOK, square = pcall(function() return cell:getGridSquare(x, y, z) end)
    if not squareOK or square == nil then return nil, label .. " square unavailable" end

    local lists = {}
    for _, method in ipairs({ "getObjects", "getSpecialObjects", "getWorldObjects" }) do
        local listOK, list = pcall(function() return square[method](square) end)
        if not listOK then return nil, label .. " object list read failed: " .. method end
        if list ~= nil then
            local sizeOK, size = pcall(function() return list:size() end)
            if not sizeOK or not finite(size) or size < 0
                    or size ~= math.floor(size) or size > 128 then
                return nil, label .. " object list is unreadable or oversized"
            end
            lists[#lists + 1] = { list = list, size = size }
        end
    end
    return lists, nil
end

local function uniqueWorldObject(lists, predicate, label)
    local found = nil
    for i = 1, #lists do
        local entry = lists[i]
        for index = 0, entry.size - 1 do
            local itemOK, object = pcall(function() return entry.list:get(index) end)
            if not itemOK then return nil, label .. " object enumeration failed" end
            if object ~= nil then
                local matchOK, matches = pcall(predicate, object)
                if not matchOK then return nil, label .. " type inspection failed" end
                if matches == true then
                    if found ~= nil and found ~= object then
                        return nil, "multiple " .. label .. " targets on one square"
                    end
                    found = object
                end
            end
        end
    end
    if found == nil then return nil, "no " .. label .. " on target square" end
    return found, nil
end

local function inspectLiveObject(object, label)
    local stateOK, objectIndex, destroyed = pcall(function()
        return object:getObjectIndex(), object:isDestroyed()
    end)
    if not stateOK or not finite(objectIndex) or objectIndex < 0 or destroyed ~= false then
        return false, label .. " object is stale or unreadable"
    end
    return true, nil
end

local function lightResolve(x, y, z)
    local lists, listError = worldSquareLists(x, y, z, "light")
    if lists == nil then return nil, listError end
    local object, objectError = uniqueWorldObject(lists, function(candidate)
        return instanceof(candidate, "IsoLightSwitch") == true
    end, "light switch")
    if object == nil then return nil, objectError end
    local live, liveError = inspectLiveObject(object, "light")
    if not live then return nil, liveError end
    local onOK, isOn = pcall(function() return object:isActivated() end)
    if not onOK or type(isOn) ~= "boolean" then
        return nil, "light activation state is unreadable"
    end
    local powerOK, canSwitch = pcall(function() return object:canSwitchLight() end)
    if not powerOK or type(canSwitch) ~= "boolean" then
        return nil, "light power state is unreadable"
    end
    return object, isOn, canSwitch
end

local function curtainResolve(x, y, z)
    local lists, listError = worldSquareLists(x, y, z, "curtain")
    if lists == nil then return nil, listError end
    local found = nil
    for i = 1, #lists do
        local entry = lists[i]
        for index = 0, entry.size - 1 do
            local itemOK, candidate = pcall(function() return entry.list:get(index) end)
            if not itemOK then return nil, "curtain object enumeration failed" end
            if candidate ~= nil then
                local curtainOK, isCurtain = pcall(instanceof, candidate, "IsoCurtain")
                if not curtainOK then return nil, "curtain type inspection failed" end
                local curtain = nil
                if isCurtain == true then
                    curtain = candidate
                else
                    local parentOK, isParent = pcall(function()
                        return instanceof(candidate, "IsoWindow") or instanceof(candidate, "IsoDoor")
                    end)
                    if not parentOK then return nil, "curtain parent type inspection failed" end
                    if isParent then
                        local hasOK, attached = pcall(function() return candidate:HasCurtains() end)
                        if not hasOK then return nil, "curtain parent inspection failed" end
                        if attached ~= nil then
                            local attachedOK, attachedIsCurtain =
                                pcall(instanceof, attached, "IsoCurtain")
                            if not attachedOK or attachedIsCurtain ~= true then
                                return nil, "curtain parent returned an invalid curtain object"
                            end
                            curtain = attached
                        end
                    end
                end
                if curtain ~= nil then
                    if found ~= nil and found ~= curtain then
                        return nil, "multiple curtain targets on one square"
                    end
                    found = curtain
                end
            end
        end
    end
    if found == nil then return nil, "no curtain on target square" end
    local live, liveError = inspectLiveObject(found, "curtain")
    if not live then return nil, liveError end
    local doors = rawget(_G, "BridgeDoors")
    if type(doors) ~= "table" or type(doors.curtainOpen) ~= "function"
            or type(doors.curtainBlocked) ~= "function" then
        return nil, "curtain state adapter unavailable"
    end
    local openOK, isOpen = pcall(doors.curtainOpen, found)
    if not openOK or type(isOpen) ~= "boolean" then
        return nil, "curtain open state is unreadable"
    end
    local blockedOK, blocked = pcall(doors.curtainBlocked, found)
    if not blockedOK or blocked ~= nil then return nil, "curtain is blocked or stale" end
    local move = rawget(_G, "BridgeMove")
    if type(move) ~= "table" or type(move.toggleCurtain) ~= "function" then
        return nil, "curtain toggle adapter unavailable"
    end
    return found, isOpen, true
end

local function lightActorInReach(body, x, y, z)
    if body == nil then return false end
    local ok, bx, by, bz = pcall(function()
        return body:getX(), body:getY(), body:getZ()
    end)
    if not ok or not finite(bx) or not finite(by) or not finite(bz) then return false end
    local dx, dy = bx - (x + 0.5), by - (y + 0.5)
    return math.abs(bz - z) <= 0.75 and (dx * dx + dy * dy) <= 2.25
end

local function lightActorNeutral(body)
    if body == nil then return false end
    local ok, action, vehicle, asleep, dead = pcall(function()
        return tostring(body:getActionStateName()):lower(),
            body:getVehicle(), body:isAsleep(), body:isDead()
    end)
    return ok and action == "idle" and vehicle == nil and asleep == false and dead == false
end

-- One shared transaction state machine handles both lights and curtains. The
-- object-specific resolver and toggle are injected; lifecycle/rollback logic
-- remains single-source and cannot drift between on/off or open/close variants.
local function makeWorldToggleHandler(label, prefix, resolve, toggle, desiredState)
    return {
        validate = function(body, _, job)
            local payload = type(job) == "table" and job.payload or nil
            if type(payload) ~= "table" or payload.desiredState ~= desiredState
                    or not lightFiniteInteger(payload.x, -1000000, 1000000)
                    or not lightFiniteInteger(payload.y, -1000000, 1000000)
                    or not lightFiniteInteger(payload.z, -8, 32)
                    or job.targetKey ~= (prefix .. ":" .. tostring(payload.x) .. ":"
                        .. tostring(payload.y) .. ":" .. tostring(payload.z)) then
                return false, "invalid " .. label .. " task payload or target key"
            end
            if not lightActorNeutral(body) then
                return false, label .. " task requires a live, awake, vehicle-free idle actor"
            end
            if not lightActorInReach(body, payload.x, payload.y, payload.z) then
                return false, label .. " is not within adjacent interaction range"
            end
            local object, state, canSwitch = resolve(payload.x, payload.y, payload.z, body)
            if object == nil then return false, state end
            if state ~= desiredState and canSwitch ~= true then
                return false, label .. " cannot be toggled"
            end
            return true
        end,
        start = function(body, _, job)
            local payload = job.payload
            local object, state, canSwitch = resolve(payload.x, payload.y, payload.z, body)
            if object == nil then return false, state end
            if not lightActorNeutral(body) then
                return false, "actor action state changed before " .. label .. " interaction"
            end
            if not lightActorInReach(body, payload.x, payload.y, payload.z) then
                return false, "actor moved out of " .. label .. " interaction range"
            end
            if state == desiredState then return "completed" end
            if canSwitch ~= true then return false, label .. " cannot be toggled" end

            -- Persist rollback intent before the first world mutation. If the
            -- engine partially mutates and the post-state read fails, cancel()
            -- can restore the exact original boolean state.
            job.state.x, job.state.y, job.state.z = payload.x, payload.y, payload.z
            job.state.originalState = state
            job.state.desiredState = desiredState
            job.state.changedByJob = true
            local toggleOK, toggleResult = pcall(toggle, body, object)
            local afterObject, afterState = resolve(payload.x, payload.y, payload.z, body)
            if afterObject ~= nil and afterState == desiredState then return "completed" end
            return false, toggleOK and (label .. " did not reach requested state")
                or (label .. " toggle failed: " .. safeErrorText(toggleResult))
        end,
        update = function(body, _, job)
            local state = job.state
            if type(state) ~= "table" or not lightActorNeutral(body)
                    or not lightActorInReach(body, state.x, state.y, state.z) then
                return false, label .. " actor or state became invalid"
            end
            local object, currentState = resolve(state.x, state.y, state.z, body)
            if object ~= nil and currentState == desiredState then return "completed" end
            return false, label .. " state changed before completion"
        end,
        cancel = function(body, _, job)
            local state = type(job) == "table" and job.state or nil
            if type(state) ~= "table" or state.changedByJob ~= true then return true end
            if not lightActorNeutral(body) then return false, "actor is not neutral for " .. label .. " rollback" end
            if type(state.originalState) ~= "boolean" or type(state.desiredState) ~= "boolean"
                    or state.originalState == state.desiredState then
                return false
            end
            local object, currentState, canSwitch = resolve(state.x, state.y, state.z, body)
            if object == nil then return false end
            if currentState == state.originalState then
                state.changedByJob = false
                return true
            end
            if currentState ~= state.desiredState or canSwitch ~= true then return false end
            local toggleOK = pcall(toggle, body, object)
            local verifyObject, restoredState = resolve(state.x, state.y, state.z, body)
            if verifyObject ~= nil and restoredState == state.originalState then
                state.changedByJob = false
                return true
            end
            return false, toggleOK and (label .. " rollback could not be verified")
                or (label .. " rollback call failed")
        end,
    }
end

local function toggleLightObject(_, object)
    return object:toggle()
end

local function toggleCurtainObject(body, object)
    local move = rawget(_G, "BridgeMove")
    if type(move) ~= "table" or type(move.toggleCurtain) ~= "function" then return false end
    return move.toggleCurtain(body, object) == true
end

local lightOnRegistered = RT._handlers.lightsOn ~= nil
if not lightOnRegistered then
    lightOnRegistered = RT.register("lightsOn",
        makeWorldToggleHandler("light", "light", lightResolve, toggleLightObject, true)) == true
end
local lightOffRegistered = RT._handlers.lightsOff ~= nil
if not lightOffRegistered then
    lightOffRegistered = RT.register("lightsOff",
        makeWorldToggleHandler("light", "light", lightResolve, toggleLightObject, false)) == true
end
local curtainOpenRegistered = RT._handlers.openCurtains ~= nil
if not curtainOpenRegistered then
    curtainOpenRegistered = RT.register("openCurtains",
        makeWorldToggleHandler("curtain", "curtain", curtainResolve, toggleCurtainObject, true)) == true
end
local curtainCloseRegistered = RT._handlers.closeCurtains ~= nil
if not curtainCloseRegistered then
    curtainCloseRegistered = RT.register("closeCurtains",
        makeWorldToggleHandler("curtain", "curtain", curtainResolve, toggleCurtainObject, false)) == true
end
RT.BUILTIN_WORLD_ACTION_ADAPTERS = {
    lightsOn = lightOnRegistered, lightsOff = lightOffRegistered,
    openCurtains = curtainOpenRegistered, closeCurtains = curtainCloseRegistered,
}
RT.BUILTIN_LIGHT_ADAPTERS = {
    lightsOn = lightOnRegistered, lightsOff = lightOffRegistered,
}

-- Door/window adapters deliberately use the supplied secondary body directly.
-- BridgeMove.toggleDoor is not safe here: its upstream implementation may read
-- the primary-player owner helper for the interaction actor. Double and
-- garage doors are excluded because their static engine toggles have no actor
-- parameter and their multi-tile/vehicle semantics need a separate controller.
local function doorResolve(x, y, z, body)
    local lists, listError = worldSquareLists(x, y, z, "door")
    if lists == nil then return nil, listError end
    local object, objectError = uniqueWorldObject(lists, function(candidate)
        return instanceof(candidate, "IsoDoor") == true
    end, "simple door")
    if object == nil then return nil, objectError end
    local live, liveError = inspectLiveObject(object, "door")
    if not live then return nil, liveError end

    local isoDoor = rawget(_G, "IsoDoor")
    if type(isoDoor) ~= "table" or type(isoDoor.getDoubleDoorIndex) ~= "function"
            or type(isoDoor.getGarageDoorIndex) ~= "function" then
        return nil, "door kind inspection API unavailable"
    end
    local kindOK, doubleIndex, garageIndex = pcall(function()
        return isoDoor.getDoubleDoorIndex(object), isoDoor.getGarageDoorIndex(object)
    end)
    if not kindOK or not finite(doubleIndex) or not finite(garageIndex) then
        return nil, "door kind is unreadable"
    end
    if doubleIndex ~= -1 or garageIndex ~= -1 then
        return nil, "double and garage doors require the dedicated traversal controller"
    end

    local stateOK, isOpen, destroyed, obstructed, barricaded =
        pcall(function()
            return object:IsOpen(), object:isDestroyed(), object:isObstructed(), object:isBarricaded()
        end)
    if not stateOK or type(isOpen) ~= "boolean" or type(destroyed) ~= "boolean"
            or type(obstructed) ~= "boolean" or type(barricaded) ~= "boolean" then
        return nil, "door state is unreadable"
    end
    if destroyed then return nil, "door is destroyed" end
    if obstructed then return nil, "door is obstructed" end
    if barricaded then return nil, "barricaded doors are not handled by the leaf adapter" end

    local doors = rawget(_G, "BridgeDoors")
    if type(doors) ~= "table" or type(doors.isLockedAny) ~= "function"
            or type(doors.canOpen) ~= "function" then
        return nil, "door safety adapter unavailable"
    end
    local lockOK, locked = pcall(doors.isLockedAny, object)
    if not lockOK or type(locked) ~= "boolean" then return nil, "door lock state is unreadable" end
    if locked then return nil, "locked doors are not handled by the leaf adapter" end
    local bodyOK, actorSquare = pcall(function()
        return body ~= nil and body:getCurrentSquare() or nil
    end)
    if not bodyOK or actorSquare == nil then return nil, "secondary actor square unavailable" end
    local canOpenOK, canOpen = pcall(doors.canOpen, object, actorSquare)
    if not canOpenOK or canOpen ~= true then return nil, "door cannot be safely opened" end
    return object, isOpen, true
end

local function windowResolve(x, y, z)
    local lists, listError = worldSquareLists(x, y, z, "window")
    if lists == nil then return nil, listError end
    local object, objectError = uniqueWorldObject(lists, function(candidate)
        return instanceof(candidate, "IsoWindow") == true
    end, "window")
    if object == nil then return nil, objectError end
    local live, liveError = inspectLiveObject(object, "window")
    if not live then return nil, liveError end
    local stateOK, isOpen, destroyed, smashed, barricaded, locked, permanentlyLocked =
        pcall(function()
            return object:IsOpen(), object:isDestroyed(), object:isSmashed(),
                object:isBarricaded(), object:isLocked(), object:isPermaLocked()
        end)
    if not stateOK or type(isOpen) ~= "boolean" or type(destroyed) ~= "boolean"
            or type(smashed) ~= "boolean" or type(barricaded) ~= "boolean"
            or type(locked) ~= "boolean" or type(permanentlyLocked) ~= "boolean" then
        return nil, "window state is unreadable"
    end
    if destroyed or smashed then return nil, "destroyed or smashed windows are not handled" end
    if barricaded then return nil, "barricaded windows are not handled by the leaf adapter" end
    local canToggle = isOpen or (not locked and not permanentlyLocked)
    return object, isOpen, canToggle
end

local function toggleDoorForActor(body, object)
    if body == nil or object == nil then return false end
    local toggleMethod = object.ToggleDoor
    if type(toggleMethod) ~= "function" then return false end
    return toggleMethod(object, body)
end

local function toggleWindowForActor(body, object)
    if body == nil or object == nil then return false end
    local toggleMethod = object.ToggleWindow
    if type(toggleMethod) ~= "function" then return false end
    return toggleMethod(object, body)
end

local doorOpenRegistered = RT._handlers.openDoors ~= nil
if not doorOpenRegistered then
    doorOpenRegistered = RT.register("openDoors",
        makeWorldToggleHandler("door", "door", doorResolve, toggleDoorForActor, true)) == true
end
local doorCloseRegistered = RT._handlers.closeDoors ~= nil
if not doorCloseRegistered then
    doorCloseRegistered = RT.register("closeDoors",
        makeWorldToggleHandler("door", "door", doorResolve, toggleDoorForActor, false)) == true
end
local windowOpenRegistered = RT._handlers.openWindows ~= nil
if not windowOpenRegistered then
    windowOpenRegistered = RT.register("openWindows",
        makeWorldToggleHandler("window", "window", windowResolve, toggleWindowForActor, true)) == true
end
local windowCloseRegistered = RT._handlers.closeWindows ~= nil
if not windowCloseRegistered then
    windowCloseRegistered = RT.register("closeWindows",
        makeWorldToggleHandler("window", "window", windowResolve, toggleWindowForActor, false)) == true
end
RT.BUILTIN_DOOR_WINDOW_ADAPTERS = {
    openDoors = doorOpenRegistered, closeDoors = doorCloseRegistered,
    openWindows = windowOpenRegistered, closeWindows = windowCloseRegistered,
}
RT.BUILTIN_WORLD_ACTION_ADAPTERS.openDoors = doorOpenRegistered
RT.BUILTIN_WORLD_ACTION_ADAPTERS.closeDoors = doorCloseRegistered
RT.BUILTIN_WORLD_ACTION_ADAPTERS.openWindows = windowOpenRegistered
RT.BUILTIN_WORLD_ACTION_ADAPTERS.closeWindows = windowCloseRegistered

local function enqueueWorldToggleTask(slot, x, y, z, desiredState, prefix, onKind, offKind)
    if slot ~= 2 then return false, "only companion slot 2 is managed by this addon" end
    if type(desiredState) ~= "boolean" then
        return false, prefix .. " task requires a boolean desired state"
    end
    if not lightFiniteInteger(x, -1000000, 1000000)
            or not lightFiniteInteger(y, -1000000, 1000000)
            or not lightFiniteInteger(z, -8, 32) then
        return false, prefix .. " task requires bounded integer world coordinates"
    end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function" then
        return false, "actor registry unavailable"
    end
    local resolveOK, current, status = pcall(registry.resolve, slot)
    if not resolveOK or status ~= "loaded" or type(current) ~= "table" then
        return false, "secondary actor is not loaded"
    end
    local record, _, actorError = actor(slot, current.persistentId, current.generation)
    if record == nil then return false, actorError or "secondary actor unavailable" end
    local kind = desiredState and onKind or offKind
    if RT._handlers[kind] == nil then return false, prefix .. " task adapter unavailable" end
    local targetKey = prefix .. ":" .. tostring(x) .. ":" .. tostring(y) .. ":" .. tostring(z)
    return RT.enqueue(slot, record.persistentId, record.generation, kind, targetKey, {
        x = x, y = y, z = z, desiredState = desiredState,
    })
end

function RT.enqueueLightTask(slot, x, y, z, turnOn)
    return enqueueWorldToggleTask(slot, x, y, z, turnOn, "light", "lightsOn", "lightsOff")
end

function RT.enqueueCurtainTask(slot, x, y, z, open)
    return enqueueWorldToggleTask(slot, x, y, z, open, "curtain", "openCurtains", "closeCurtains")
end

function RT.enqueueDoorTask(slot, x, y, z, open)
    return enqueueWorldToggleTask(slot, x, y, z, open, "door", "openDoors", "closeDoors")
end

function RT.enqueueWindowTask(slot, x, y, z, open)
    return enqueueWorldToggleTask(slot, x, y, z, open, "window", "openWindows", "closeWindows")
end

D.queueLightTask = RT.enqueueLightTask
D.queueCurtainTask = RT.enqueueCurtainTask
D.queueDoorTask = RT.enqueueDoorTask
D.queueWindowTask = RT.enqueueWindowTask
