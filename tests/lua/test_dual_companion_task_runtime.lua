-- Lua 5.1 regression tests for the actor-owned Dual Companion task runtime.
local now = 10000
getTimestampMs = function() return now end

local context = {
    identity = { slot = 2, persistentId = 22, generation = 4 },
    task = { queue = {}, active = nil, status = "idle", revision = 0 },
}
local body = { id = 22 }
body.getActionStateName = function() return body.action or "idle" end
body.getVehicle = function() return body.vehicle end
body.isAsleep = function() return body.asleep == true end
body.isDead = function() return body.dead == true end
local record = { slot = 2, persistentId = 22, generation = 4, status = "loaded", body = body }
local invalid = false
DualCompanion = {
    Registry = {
        resolve = function(slot)
            if invalid or slot ~= 2 then return nil, "unloaded" end
            return record, "loaded"
        end,
        getContext = function(slot, id, generation)
            if invalid or id ~= 22 or generation ~= 4 then return nil, "stale" end
            return context, 4, 22
        end,
    },
    WorldCoordinator = {
        _leases = {},
        _next = 0,
        acquire = function(key, owner, task, ttl)
            local existing = DualCompanion.WorldCoordinator._leases[key]
            if existing and type(existing.expires) == "number" and existing.expires <= now then
                DualCompanion.WorldCoordinator._leases[key] = nil
                existing = nil
            end
            if existing and (existing.owner ~= owner or existing.task ~= task) then
                return false, "target already reserved"
            end
            if existing then return true, "renewed", existing.token end
            DualCompanion.WorldCoordinator._next = DualCompanion.WorldCoordinator._next + 1
            local token = DualCompanion.WorldCoordinator._next
            DualCompanion.WorldCoordinator._leases[key] = {
                owner = owner, task = task, token = token, expires = now + ttl,
            }
            return true, "acquired", token
        end,
        release = function(key, owner, task, token)
            local lease = DualCompanion.WorldCoordinator._leases[key]
            if not lease or lease.owner ~= owner or lease.task ~= task or lease.token ~= token then
                return false, "lease ownership mismatch"
            end
            DualCompanion.WorldCoordinator._leases[key] = nil
            return true
        end,
    },
}
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionTaskRuntime.lua")
local RT = DualCompanion.TaskRuntime
assert(RT.VERSION == 6, "Task Runtime API must be version 6")

assert(RT.enqueue(1, 22, 4, "test", nil, {}) == false, "slot 1 must never be controlled")

local originalContextId, originalContextGeneration = context.identity.persistentId, context.identity.generation
context.identity.persistentId = 23
assert(RT.snapshot(2, 22, 4) == nil,
    "context persistent ID must match the registry identity")
context.identity.persistentId = originalContextId
context.identity.persistentId = {}
assert(RT.snapshot(2, 22, 4) == nil,
    "table-address persistent IDs must be rejected as unstable actor identities")
context.identity.persistentId = originalContextId
context.identity.generation = 5
assert(RT.snapshot(2, 22, 4) == nil,
    "context generation must match the registry generation")
context.identity.generation = originalContextGeneration

-- Hostile Registry record/context wrappers must fail closed before queue mutation.
local originalRecord = record
record = setmetatable({}, {__index=function() error("hostile actor record index") end})
assert(RT.snapshot(2, 22, 4) == nil,
    "throwing actor record indexer must be rejected")
record = setmetatable({slot=2,persistentId=22,generation=5,status="loaded",body=body},
    {__index=function() error("hostile record generation index") end})
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == false,
    "record generation mismatch must reject enqueue")
record = originalRecord
local originalIdentity = context.identity
context.identity = setmetatable({slot=2,persistentId=22,generation=4},
    {__index=function() error("hostile identity index") end})
local revisionBeforeHostile = context.task.revision
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == true,
    "raw identity fields must remain readable despite hostile identity metamethod")
assert(context.task.revision == revisionBeforeHostile + 1,
    "valid raw identity must permit exactly one enqueue revision")
assert(RT.cancel(2, 22, 4, nil, "hostile-identity-test") == true)
context.identity = originalIdentity
local originalTask = context.task
context.task = nil
setmetatable(context, {__index=function(_, key)
    if key == "task" then error("task must not be sourced from __index") end
end})
assert(RT.snapshot(2, 22, 4) == nil,
    "task state supplied only through a hostile context metatable must be rejected")
setmetatable(context, nil)
context.task = originalTask

assert(RT.enqueue(2, 22, 4, "missing", nil, {}) == false, "unregistered task kinds fail closed")
assert(RT.register("bad kind", { start = function() end, update = function() end }) == false)
assert(RT.register("bad", { start = function() end }) == false)
assert(RT.register("missing-cancel", {
    start = function() return "running" end,
    update = function() return "running" end,
}) == false, "handlers without an explicit rollback callback must not register")

local started, updated, cancelled = 0, 0, 0
assert(RT.register("work", {
    validate = function(actorBody, actorContext, job)
        return actorBody == body and actorContext ~= context
            and actorContext.identity.persistentId == context.identity.persistentId
            and actorContext.task ~= context.task
            and (job.targetKey == nil or job.targetKey == "tree:1" or job.targetKey == "tree:2"
                or job.targetKey == "tree:4" or job.targetKey == "tree:6")
    end,
    start = function(actorBody, actorContext, job)
        assert(actorBody == body and actorContext ~= context)
        assert(actorContext.identity.persistentId == context.identity.persistentId)
        assert(actorContext.task ~= context.task)
        started = started + 1
        return "running"
    end,
    update = function(actorBody, actorContext, job)
        updated = updated + 1
        return updated >= 2 and "completed" or "running"
    end,
    cancel = function(actorBody, actorContext, job, reason)
        cancelled = cancelled + 1
        return true
    end,
}) == true)
assert(RT.register("work", {
    start = function() end, update = function() end, cancel = function() return true end,
}) == false,
    "duplicate handler registration must not replace a live handler")


-- Enqueued payloads are bounded, plain-data snapshots rather than caller-owned
-- tables. Mutating the original object after enqueue must not alter queued work.
local callerPayload = { tool = "axe", options = { quality = 2 } }
assert(RT.enqueue(2, 22, 4, "work", nil, callerPayload) == true)
local queuedPayload = context.task.jobQueue[1].payload
callerPayload.tool = "changed"
callerPayload.options.quality = 99
assert(queuedPayload.tool == "axe" and queuedPayload.options.quality == 2,
    "queued payload must be isolated from later caller mutation")
assert(RT.cancel(2, 22, 4, nil, "payload-test") == true)

local cyclicPayload = {}
cyclicPayload.self = cyclicPayload
assert(RT.enqueue(2, 22, 4, "work", nil, cyclicPayload) == false,
    "cyclic payloads must be rejected")
assert(RT.enqueue(2, 22, 4, "work", nil, setmetatable({}, {})) == false,
    "metatable payloads must be rejected")
assert(RT.enqueue(2, 22, 4, "work", nil, { callback = function() end }) == false,
    "function values must be rejected")
assert(RT.enqueue(2, 22, 4, "work", nil, { value = 0/0 }) == false,
    "non-finite payload numbers must be rejected")
local deepPayload = { a = { b = { c = { d = { e = { f = { g = true } } } } } } }
assert(RT.enqueue(2, 22, 4, "work", nil, deepPayload) == false,
    "over-depth payloads must be rejected")
local widePayload = {}
for i = 1, RT.MAX_PAYLOAD_NODES do widePayload[i] = i end
assert(RT.enqueue(2, 22, 4, "work", nil, widePayload) == false,
    "oversized payloads must be rejected")

assert(RT.enqueue(2, 22, 4, "work", "tree:1", { tool = "axe" }) == true)
assert(RT.enqueue(2, 22, 4, "work", "tree:1", {}) == false,
    "same actor must not queue duplicate work on the same target")
local snap = assert(RT.snapshot(2, 22, 4))
assert(snap.queued == 1 and snap.status == "queued")
assert(RT.update(2, 22, 4) == true, "job should start")
assert(started == 1 and context.task.activeJob ~= nil)
assert(DualCompanion.WorldCoordinator._leases["tree:1"] ~= nil,
    "target must be leased before task execution")
assert(RT.update(2, 22, 4) == true, "job should continue")
assert(updated == 1)
now = now + 100
assert(RT.update(2, 22, 4) == true, "job should complete")
assert(updated == 2 and context.task.activeJob == nil)
assert(DualCompanion.WorldCoordinator._leases["tree:1"] == nil,
    "completed job must release only its own target lease")


-- A coordinator that claims success without returning a valid ownership token
-- must never allow a handler to start or be reported as safely released.
local realAcquire = DualCompanion.WorldCoordinator.acquire
DualCompanion.WorldCoordinator.acquire = function() return true, "acquired", nil end
assert(RT.enqueue(2, 22, 4, "work", "tree:bad-token", {}) == true)
assert(RT.update(2, 22, 4) == false,
    "successful lease acquisition without a token must reject activation")
assert(context.task.activeJob == nil)
assert(context.task.jobStatus == "lease-release-failed",
    "missing lease token must not be reported as a successful release")
DualCompanion.WorldCoordinator.acquire = realAcquire

-- Validation rejection must report a failed rollback if the acquired world
-- lease cannot be released; it must not silently look like an ordinary reject.
local realRelease = DualCompanion.WorldCoordinator.release
DualCompanion.WorldCoordinator.release = function() return false end
assert(RT.enqueue(2, 22, 4, "work", "tree:validation-release", {}) == true)
assert(RT.update(2, 22, 4) == false, "invalid task target must fail validation")
assert(context.task.activeJob == nil)
assert(context.task.jobStatus == "lease-release-failed",
    "failed lease rollback after validation rejection must remain observable")
local stranded = DualCompanion.WorldCoordinator._leases["tree:validation-release"]
assert(type(stranded) == "table", "failed release fixture must retain the exact lease")
DualCompanion.WorldCoordinator.release = realRelease
assert(realRelease("tree:validation-release", stranded.owner, stranded.task, stranded.token) == true,
    "test must explicitly clean up the deliberately stranded lease")

-- A handler cannot report successful completion while its exact target lease
-- remains stranded. Cover both immediate completion in start() and deferred
-- completion in update().
assert(RT.register("complete-at-start", {
    validate = function() return true end,
    start = function() return "completed" end,
    update = function() return "completed" end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "complete-at-start", "tree:complete-at-start", {}) == true)
DualCompanion.WorldCoordinator.release = function() return false end
local startCompleteOK = RT.update(2, 22, 4)
assert(startCompleteOK == false, "start completion must fail if lease release fails")
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true
    and context.task.jobStatus == "lease-release-failed",
    "completed start must remain active until its lease is released")
local startStranded = DualCompanion.WorldCoordinator._leases["tree:complete-at-start"]
assert(type(startStranded) == "table")
DualCompanion.WorldCoordinator.release = realRelease
assert(RT.update(2, 22, 4) == false and context.task.activeJob ~= nil,
    "completed start cleanup must respect its retry backoff")
now = now + RT.CLEANUP_RETRY_MS
assert(RT.update(2, 22, 4) == false,
    "completed start cleanup retry must settle without invoking the handler again")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:complete-at-start"] == nil)

assert(RT.register("complete-at-update", {
    validate = function() return true end,
    start = function() return "running" end,
    update = function() return "completed" end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "complete-at-update", "tree:complete-at-update", {}) == true)
assert(RT.update(2, 22, 4) == true, "update completion fixture must start")
local updateStranded
local realReleaseForUpdate = DualCompanion.WorldCoordinator.release
DualCompanion.WorldCoordinator.release = function() return false end
local updateCompleteOK = RT.update(2, 22, 4)
assert(updateCompleteOK == false, "update completion must fail if lease release fails")
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true
    and context.task.jobStatus == "lease-release-failed",
    "completed update must remain active until its lease is released")
updateStranded = DualCompanion.WorldCoordinator._leases["tree:complete-at-update"]
assert(type(updateStranded) == "table")
DualCompanion.WorldCoordinator.release = realReleaseForUpdate
assert(RT.update(2, 22, 4) == false and context.task.activeJob ~= nil,
    "completed update cleanup must respect its retry backoff")
now = now + RT.CLEANUP_RETRY_MS
assert(RT.update(2, 22, 4) == false,
    "completed update cleanup retry must not invoke update again")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:complete-at-update"] == nil)


-- A foreign actor's lease blocks activation without dropping the queued task.
DualCompanion.WorldCoordinator._leases["tree:2"] = {
    owner = "other", task = "other-job", token = 99,
}
assert(RT.enqueue(2, 22, 4, "work", "tree:2", {}) == true)
local okBlocked = RT.update(2, 22, 4)
assert(okBlocked == false and context.task.jobQueue[1].targetKey == "tree:2",
    "contended job remains queued for retry")
DualCompanion.WorldCoordinator._leases["tree:2"] = nil
assert(RT.update(2, 22, 4) == true, "queued job should start after lease becomes available")
assert(RT.enqueue(2, 22, 4, "work", "tree:1", {}) == true,
    "a second job should remain queued behind the active job")
assert(RT.cancel(2, 22, 4, nil, "user") == true)
assert(context.task.activeJob == nil and #context.task.jobQueue == 0,
    "cancel without an ID must cancel the active job and clear queued jobs")
assert(cancelled == 1, "active handler cancellation must run exactly once")
assert(DualCompanion.WorldCoordinator._leases["tree:2"] == nil,
    "cancel must release the exact active lease")



-- Cancellation hooks must not recursively cancel or enqueue into the same actor
-- while cancel-all is still rolling back and clearing its queue.
local nestedCancelResult, nestedEnqueueResult, nestedUpdateResult
assert(RT.register("cancel-reentrant", {
    start = function() return "running" end,
    update = function() return "running" end,
    cancel = function()
        nestedCancelResult = RT.cancel(2, 22, 4, nil, "nested")
        nestedEnqueueResult = RT.enqueue(2, 22, 4, "work", nil, {})
        nestedUpdateResult = RT.update(2, 22, 4)
        return true
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "cancel-reentrant", "tree:cancel-reentrant", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == true)
assert(RT.cancel(2, 22, 4, nil, "user") == true)
assert(nestedCancelResult == false, "nested cancellation must be rejected")
assert(nestedEnqueueResult == false, "enqueue during cancellation must be rejected")
assert(nestedUpdateResult == false, "update during cancellation must be rejected")
assert(context.task.activeJob == nil and #context.task.jobQueue == 0,
    "reentrant callbacks must not leave active or queued jobs")

-- Cancellation rollback failure must retain the active job and exact lease;
-- a later successful idempotent cancel settles rollback before lease release.
local cancelFailAttempts = 0
assert(RT.register("cancel-fails", {
    start = function() return "running" end,
    update = function() return "running" end,
    cancel = function()
        cancelFailAttempts = cancelFailAttempts + 1
        return cancelFailAttempts > 1
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "cancel-fails", "tree:cancel-fails", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == true,
    "cancel-all regression must include queued work behind the active job")
local cancelResult = RT.cancel(2, 22, 4, nil, "user")
assert(cancelResult == false, "failed handler rollback must be reported to the caller")
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true
    and context.task.activeJob.cleanupNeedsCancel == true,
    "failed rollback must retain the active job for safe retry")
assert(#context.task.jobQueue == 0, "cancel-all must still clear queued work after rollback failure")
assert(context.task.jobStatus == "cancel-callback-failed",
    "failed rollback status must remain visible while its lease is retained")
assert(type(DualCompanion.WorldCoordinator._leases["tree:cancel-fails"]) == "table",
    "failed rollback must retain the exact world lease")
assert(RT.update(2, 22, 4) == false and cancelFailAttempts == 1,
    "cleanup retry backoff must prevent per-frame rollback callback spam")
now = now + RT.CLEANUP_RETRY_MS
assert(RT.update(2, 22, 4) == false,
    "retry tick must settle rollback without advancing ordinary task work")
assert(cancelFailAttempts == 2 and context.task.activeJob == nil,
    "successful rollback retry must clear the active job")
assert(DualCompanion.WorldCoordinator._leases["tree:cancel-fails"] == nil,
    "failed rollback lease must release only after rollback succeeds")

-- A throwing cancel callback follows the same retry/backoff path as an explicit
-- false result; the active lease must remain held until rollback succeeds.
local throwingCancelAttempts = 0
assert(RT.register("cancel-throws-once", {
    start = function() return "running" end,
    update = function() error("ordinary update must not run during cleanup") end,
    cancel = function()
        throwingCancelAttempts = throwingCancelAttempts + 1
        if throwingCancelAttempts == 1 then error("injected cancel exception") end
        return true
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "cancel-throws-once", "tree:cancel-throws", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.cancel(2, 22, 4, nil, "throwing-cancel") == false)
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true
    and DualCompanion.WorldCoordinator._leases["tree:cancel-throws"] ~= nil,
    "throwing cancel must retain active job and lease")
assert(RT.update(2, 22, 4) == false and throwingCancelAttempts == 1,
    "throwing cancel retry must observe backoff")
now = now + RT.CLEANUP_RETRY_MS
assert(RT.update(2, 22, 4) == false and throwingCancelAttempts == 2,
    "throwing cancel must be retried after backoff")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:cancel-throws"] == nil,
    "successful cancel retry must release its exact lease")

-- A cancel callback can itself partially roll back and then throw. Its updated
-- state must survive so the retry resumes from the rollback checkpoint rather
-- than repeating the already-applied world mutation.
local cancelProgressAttempts = 0
local cancelProgressObserved = false
assert(RT.register("cancel-progress-throws", {
    start = function(_, _, job)
        job.state.rollbackStep = 0
        return "running"
    end,
    update = function() return "running" end,
    cancel = function(_, _, job)
        cancelProgressAttempts = cancelProgressAttempts + 1
        if cancelProgressAttempts == 1 then
            assert(job.state.rollbackStep == 0,
                "first cancel must receive the initial rollback checkpoint")
            job.state.rollbackStep = 1
            error("injected failure after partial rollback")
        end
        cancelProgressObserved = job.state.rollbackStep == 1
        return cancelProgressObserved
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "cancel-progress-throws", "tree:cancel-progress", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.cancel(2, 22, 4, nil, "partial-rollback") == false)
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true
    and DualCompanion.WorldCoordinator._leases["tree:cancel-progress"] ~= nil,
    "partial cancel failure must retain its job and exact resource lease")
assert(context.task.activeJob.handlerState.rollbackStep == 1,
    "partial cancel state must be committed even when the callback throws")
now = now + RT.CLEANUP_RETRY_MS
assert(RT.update(2, 22, 4) == false)
assert(cancelProgressAttempts == 2 and cancelProgressObserved,
    "cancel retry must resume from the persisted rollback checkpoint")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:cancel-progress"] == nil,
    "successful rollback continuation must release its exact lease")

-- Handler exceptions and malformed callback return values fail closed and clean up.
assert(RT.register("throws", {
    start = function() error("injected start failure") end,
    update = function() return true end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "throws", "tree:3", {}) == true)
assert(RT.update(2, 22, 4) == false)
assert(DualCompanion.WorldCoordinator._leases["tree:3"] == nil)

-- Update callback exceptions must terminate the active job and release its
-- exact lease instead of leaving a dead handler holding a world resource.
assert(RT.register("throws-update", {
    start = function() return "running" end,
    update = function() error("injected update failure") end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "throws-update", "tree:update-error", {}) == true)
assert(RT.update(2, 22, 4) == true, "throwing-update job should start")
assert(context.task.activeJob ~= nil)
assert(RT.update(2, 22, 4) == false, "update exception must fail the job")
assert(context.task.activeJob == nil, "update exception must clear active job")
assert(DualCompanion.WorldCoordinator._leases["tree:update-error"] == nil,
    "update exception must release its exact target lease")

-- A start/update callback may mutate the world and then throw. The detached
-- handler state must still be committed before cancel() runs, otherwise the
-- rollback callback cannot identify the side effect it must undo.
local startRollbackStateSeen = false
assert(RT.register("start-mutates-then-throws", {
    start = function(_, _, job)
        job.state.mutationApplied = true
        error("injected start failure after mutation")
    end,
    update = function() error("failed start must never update") end,
    cancel = function(_, _, job)
        startRollbackStateSeen = job.state.mutationApplied == true
        return startRollbackStateSeen
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "start-mutates-then-throws", "tree:start-mutated", {}) == true)
assert(RT.update(2, 22, 4) == false)
assert(startRollbackStateSeen,
    "start exception must preserve the latest handler state for rollback")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:start-mutated"] == nil,
    "start exception rollback must settle before releasing its exact lease")

local updateRollbackStateSeen = false
assert(RT.register("update-mutates-then-throws", {
    start = function() return "running" end,
    update = function(_, _, job)
        job.state.mutationApplied = "partial-update"
        error("injected update failure after mutation")
    end,
    cancel = function(_, _, job)
        updateRollbackStateSeen = job.state.mutationApplied == "partial-update"
        return updateRollbackStateSeen
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "update-mutates-then-throws", "tree:update-mutated", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.update(2, 22, 4) == false)
assert(updateRollbackStateSeen,
    "update exception must preserve the latest handler state for rollback")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:update-mutated"] == nil,
    "update exception rollback must settle before releasing its exact lease")

assert(RT.register("invalid-result", {
    start = function() return "maybe" end,
    update = function() return true end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "invalid-result", nil, {}) == true)
assert(RT.update(2, 22, 4) == false, "unknown handler results must not be treated as success")

-- Timeout and invalid clock must not run arbitrary handler code.
assert(RT.enqueue(2, 22, 4, "work", "tree:1", {}, { timeoutMs = 1000 }) == true)
assert(RT.update(2, 22, 4) == true)
now = now + 1001
assert(RT.update(2, 22, 4) == false, "expired task must stop")
assert(context.task.activeJob == nil)

-- The timeout budget includes time spent waiting for another actor's resource
-- lease; a permanently blocked target must not occupy a queue slot forever.
DualCompanion.WorldCoordinator._leases["tree:wait-timeout"] = {
    owner = "foreign-owner", task = "foreign-task", token = 900, expires = now + 50000,
}
assert(RT.enqueue(2, 22, 4, "work", "tree:wait-timeout", {}, { timeoutMs = 1000 }) == true)
local waitRevision = context.task.jobRevision
assert(RT.update(2, 22, 4) == false, "foreign lease should keep the job queued")
assert(context.task.jobRevision > waitRevision,
    "resource-wait requeue/status transitions must advance the observable task revision")
assert(#context.task.jobQueue == 1 and context.task.activeJob == nil)
now = now + 1001
assert(RT.update(2, 22, 4) == false, "queue-wait timeout must discard an expired job")
assert(#context.task.jobQueue == 0 and context.task.activeJob == nil)
assert(DualCompanion.WorldCoordinator._leases["tree:wait-timeout"].owner == "foreign-owner",
    "expired waiting job must not release another actor's lease")
DualCompanion.WorldCoordinator._leases["tree:wait-timeout"] = nil

local beforeQueue = #context.task.jobQueue
getTimestampMs = function() error("clock failure") end
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == false, "unreadable clock must reject enqueue")
assert(RT.update(2, 22, 4) == false, "unreadable clock must stop task progression")
assert(#context.task.jobQueue == beforeQueue, "clock failure must not consume queued tasks")
getTimestampMs = function() return now end

-- Actor invalidation must not call cancel on a stale Java wrapper or release
-- a lease while the handler's side effects may still require rollback. The
-- coordinator TTL is the safe recovery boundary after the actor stops renewing.
local invalidationEnqueueOK, invalidationEnqueueReason = RT.enqueue(2, 22, 4, "work", "tree:4", {})
assert(invalidationEnqueueOK == true, "actor invalidation setup enqueue failed: " .. tostring(invalidationEnqueueReason))
assert(RT.update(2, 22, 4) == true)
local cancelsBeforeInvalidation = cancelled
assert(RT.onActorInvalidated(2, context) == true)
assert(context.task.activeJob == nil and #context.task.jobQueue == 0)
assert(context.task.jobStatus == "actor-invalidated-lease-retained")
assert(type(context.task.invalidatedLease) == "table"
    and context.task.invalidatedLease.targetKey == "tree:4"
    and context.task.invalidatedLease.token ~= nil)
assert(DualCompanion.WorldCoordinator._leases["tree:4"] ~= nil,
    "actor invalidation must retain the active lease until its bounded coordinator TTL")
assert(cancelled == cancelsBeforeInvalidation,
    "invalidation must not call handler.cancel on a stale actor")
local retainedInvalidationLease = DualCompanion.WorldCoordinator._leases["tree:4"]
now = now + RT.LEASE_MS + 1
assert(RT.enqueue(2, 22, 4, "work", "tree:4", {}) == true)
assert(RT.update(2, 22, 4) == true,
    "a new actor task may acquire the target after the orphaned lease TTL expires")
local reacquiredInvalidationLease = DualCompanion.WorldCoordinator._leases["tree:4"]
assert(reacquiredInvalidationLease ~= nil
    and reacquiredInvalidationLease.token ~= retainedInvalidationLease.token,
    "expired invalidation lease must be pruned before a new owner token is issued")
assert(RT.cancel(2, 22, 4, nil, "invalidation-ttl-recovery") == true,
    "test must release the newly acquired lease after TTL recovery")

-- If rollback is already pending when the actor unloads, invalidation must
-- still retain the resource lease; it must not convert a failed rollback into
-- an immediately available target.
local invalidationCancelCalls = 0
assert(RT.register("invalidation-pending", {
    start = function() return "running" end,
    update = function() return "running" end,
    cancel = function()
        invalidationCancelCalls = invalidationCancelCalls + 1
        return false
    end,
}) == true)
assert(RT.enqueue(2, 22, 4, "invalidation-pending", "tree:invalidate-pending", {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.cancel(2, 22, 4, nil, "rollback-pending") == false)
assert(context.task.activeJob ~= nil and context.task.activeJob.cleanupPending == true)
local pendingLease = DualCompanion.WorldCoordinator._leases["tree:invalidate-pending"]
assert(pendingLease ~= nil and invalidationCancelCalls == 1)
assert(RT.onActorInvalidated(2, context) == true)
assert(DualCompanion.WorldCoordinator._leases["tree:invalidate-pending"] == pendingLease
    and context.task.jobStatus == "actor-invalidated-lease-retained",
    "invalidating a cleanup-pending actor must preserve the exact unrolled-back resource lease")
assert(invalidationCancelCalls == 1,
    "actor invalidation must not retry rollback against a stale Java body")
assert(RT.register("invalidation-recovery", {
    validate = function() return true end,
    start = function() return "running" end,
    update = function() return "running" end,
    cancel = function() return true end,
}) == true)
now = now + RT.LEASE_MS + 1
assert(RT.enqueue(2, 22, 4, "invalidation-recovery", "tree:invalidate-pending", {}) == true)
assert(RT.update(2, 22, 4) == true,
    "cleanup-pending orphan lease must become reusable only after coordinator TTL")
assert(RT.cancel(2, 22, 4, nil, "pending-ttl-recovery") == true)

invalid = true
assert(RT.update(2, 22, 4) == false, "stale generation must not execute a handler")
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == false)



invalid = false

-- Queue capacity is bounded even when tasks have no exclusive world target.
for i = 1, RT.MAX_QUEUE do
    assert(RT.enqueue(2, 22, 4, "work", nil, { sequence = i }) == true)
end
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == false, "queue overflow must be rejected")
assert(RT.cancel(2, 22, 4, nil, "queue-test") == true, "queued work must be cancellable")

-- Losing an active lease must stop the handler and must not release a replacement
-- lease owned by another actor.
assert(RT.enqueue(2, 22, 4, "work", "tree:6", {}) == true)
assert(RT.update(2, 22, 4) == true)
local originalLease = DualCompanion.WorldCoordinator._leases["tree:6"]
assert(originalLease ~= nil)
DualCompanion.WorldCoordinator._leases["tree:6"] = {
    owner = "foreign-owner", task = "foreign-task", token = originalLease.token + 1,
}
assert(RT.update(2, 22, 4) == false, "stolen job lease must stop execution")
assert(context.task.activeJob == nil and context.task.jobStatus == "failed",
    "a job whose lease was stolen must settle as failed after handler rollback")
assert(DualCompanion.WorldCoordinator._leases["tree:6"].owner == "foreign-owner",
    "cleanup must not release a replacement lease owned by another actor")
DualCompanion.WorldCoordinator._leases["tree:6"] = nil

-- Static boundary check: the new runtime must not invoke or impersonate the
-- upstream primary singleton; only explicit actor-safe handlers can execute.
local runtimeFile = assert(io.open(
    "stay/DualCompanion/42/media/lua/client/DualCompanionTaskRuntime.lua", "rb"))
local runtimeSource = runtimeFile:read("*a")
runtimeFile:close()
assert(not runtimeSource:find("BridgeTask.start(", 1, true))
assert(not runtimeSource:find("BridgeTask.update(", 1, true))
assert(not runtimeSource:find("BridgeTask.cancel(", 1, true))
assert(not runtimeSource:find("Bridge.body", 1, true))

-- Reentrant callbacks cannot recursively advance the same actor task state.
invalid = false
local nestedResult, nestedEnqueueResult
assert(RT.register("reentrant", {
    start = function() return "running" end,
    update = function()
        local ok, reason = RT.update(2, 22, 4)
        nestedResult = { ok, reason }
        local enqueueOK, enqueueReason = RT.enqueue(2, 22, 4, "work", nil, {})
        nestedEnqueueResult = { enqueueOK, enqueueReason }
        return "completed"
    end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "reentrant", nil, {}) == true)
assert(RT.update(2, 22, 4) == true)
assert(RT.update(2, 22, 4) == true)
local completedRevision = context.task.jobRevision
assert(RT.update(2, 22, 4) == false, "completed task should settle to idle on the next tick")
assert(context.task.jobRevision > completedRevision,
    "completed-to-idle status transition must advance the observable task revision")
assert(nestedResult ~= nil and nestedResult[1] == false
    and nestedResult[2] == "task update is reentrant",
    "nested update must be rejected without corrupting the outer task")
assert(nestedEnqueueResult ~= nil and nestedEnqueueResult[1] == false
    and nestedEnqueueResult[2] == "task update is active",
    "update callback must not enqueue work into the actor queue it is currently advancing")
assert(#context.task.jobQueue == 0 and context.task.activeJob == nil,
    "reentrant update callback must leave no hidden queued or active work")

-- Sparse or keyed queue corruption is discarded rather than relying on Lua's
-- undefined length operator behavior for a non-dense table.
context.task.jobQueue = { [2] = { id = "gap", kind = "work" }, unexpected = {} }
local repaired = assert(RT.snapshot(2, 22, 4))
assert(repaired.queued == 0 and repaired.status == "corrupt-queue-cleared",
    "malformed queue keys must be cleared before counting or execution")

-- A non-finite sequence counter must fail closed instead of producing reusable
-- or malformed task IDs.
RT._nextId = 0/0
assert(RT.enqueue(2, 22, 4, "work", nil, {}) == false,
    "corrupt task sequence must not generate an ID")
RT._nextId = 0

-- Finite-but-near-maximum monotonic timestamps can overflow when a timeout is
-- added. Such a job must be rejected before acquiring a world lease or starting.
now = 1.7976931348623157e308
assert(RT.enqueue(2, 22, 4, "work", "tree:clock-overflow", {}) == true)
assert(RT.update(2, 22, 4) == false,
    "deadline overflow must reject the task instead of creating an infinite lease")
assert(context.task.activeJob == nil)
assert(DualCompanion.WorldCoordinator._leases["tree:clock-overflow"] == nil,
    "deadline overflow must not reserve a world target")

-- Cancel-all must publish a revision when it settles a non-idle empty queue.
context.task.jobStatus = "stale-status"
local staleStatusRevision = context.task.jobRevision
assert(RT.cancel(2, 22, 4, nil, "idle-settle") == true)
assert(context.task.jobStatus == "idle" and context.task.jobRevision > staleStatusRevision,
    "cancel-all idle settlement must advance the observable task revision")

-- The previous clock-overflow fixture intentionally leaves a near-maximum
-- timestamp. Restore an ordinary monotonic time before exercising new jobs.
now = 200000

-- Handler callbacks must not receive the runtime's live job record. Mutating
-- their detached view cannot redirect a lease release, rewrite immutable intent,
-- or corrupt the runtime deadline/identity. Only bounded state is persisted.
local handlerSeenState = 0
assert(RT.register("detached-view", {
    validate = function(_, _, job)
        job.targetKey = "tree:forged-by-validate"
        job.payload.value = "forged-by-validate"
        return true
    end,
    start = function(_, actorContext, job)
        assert(job.targetKey == "tree:detached-view")
        assert(job.payload.value == "original")
        job.targetKey = "tree:forged-by-start"
        job.leaseToken = 999999
        job.deadline = 0
        job.payload.value = "forged-by-start"
        job.state.count = (job.state.count or 0) + 1
        actorContext.identity.persistentId = "forged-context-id"
        actorContext.task.activeJob = nil
        actorContext.task.jobQueue = {}
        actorContext.task.jobRevision = -999
        return "running"
    end,
    update = function(_, _, job)
        assert(job.targetKey == "tree:detached-view")
        assert(job.payload.value == "original")
        assert(job.state.count == 1, "handler state must persist between callbacks")
        job.targetKey = "tree:forged-by-update"
        job.state.count = job.state.count + 1
        handlerSeenState = job.state.count
        return "completed"
    end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "detached-view", "tree:detached-view",
    { value = "original" }) == true)
assert(RT.update(2, 22, 4) == true, "detached-view task should start")
local detachedActive = context.task.activeJob
assert(detachedActive.targetKey == "tree:detached-view")
assert(detachedActive.payload.value == "original")
assert(context.identity.persistentId == 22,
    "handler context must not mutate the registry-bound actor identity")
assert(context.task.activeJob == detachedActive and context.task.jobRevision >= 0,
    "handler context must not mutate Task Runtime's live queue or active-job state")
assert(detachedActive.leaseToken ~= 999999 and detachedActive.deadline > now)
assert(DualCompanion.WorldCoordinator._leases["tree:detached-view"] ~= nil)
assert(DualCompanion.WorldCoordinator._leases["tree:forged-by-start"] == nil)
assert(RT.update(2, 22, 4) == true, "detached-view task should complete")
assert(handlerSeenState == 2)
assert(context.task.activeJob == nil)
assert(DualCompanion.WorldCoordinator._leases["tree:detached-view"] == nil,
    "runtime must release the original exact target lease after callback mutation")
assert(DualCompanion.WorldCoordinator._leases["tree:forged-by-update"] == nil)


-- Built-in upstream lightsOn/lightsOff leaf adapters are actor-owned and only
-- operate on an already-adjacent IsoLightSwitch. They never call BridgeTask.
assert(RT.BUILTIN_LIGHT_ADAPTERS.lightsOn == true
    and RT.BUILTIN_LIGHT_ADAPTERS.lightsOff == true,
    "both audited light task kinds must register")
body.getX = function() return 10.5 end
body.getY = function() return 10.5 end
body.getZ = function() return 0 end
local function objectList(items)
    return {
        size = function() return #items end,
        get = function(_, index) return items[index + 1] end,
    }
end
local light = {
    __light = true, on = false, toggles = 0, canSwitch = true,
    badReadOnce = false,
}
function light:getObjectIndex() return 0 end
function light:isDestroyed() return false end
function light:isActivated()
    if self.badReadOnce then self.badReadOnce = false; return nil end
    return self.on
end
function light:canSwitchLight() return self.canSwitch end
function light:toggle()
    self.on = not self.on
    self.toggles = self.toggles + 1
    if self.failReadAfterToggle then
        self.failReadAfterToggle = false
        self.badReadOnce = true
    end
end
local squareObjects = { light }
local lightSquare = {
    getObjects = function() return objectList(squareObjects) end,
    getSpecialObjects = function() return objectList({}) end,
    getWorldObjects = function() return objectList({}) end,
}
getCell = function()
    return {
        getGridSquare = function(_, x, y, z)
            if x == 10 and y == 10 and z == 0 then return lightSquare end
            return nil
        end,
    }
end
instanceof = function(object, className)
    return className == "IsoLightSwitch" and object ~= nil and object.__light == true
end

assert(RT.enqueueLightTask(1, 10, 10, 0, true) == false,
    "light adapter must reject primary actor slot")
assert(RT.enqueueLightTask(2, "10", 10, 0, true) == false,
    "light adapter must reject numeric-string coordinates")
assert(RT.enqueueLightTask(2, 10, 10, 0, "on") == false,
    "light adapter must require a boolean desired state")
assert(DualCompanion.queueLightTask == RT.enqueueLightTask,
    "the public addon API must expose the exact Task Runtime light enqueue entry point")

-- Multiple switches on one tile are ambiguous and must not select the first
-- object based on iteration order.
local secondLight = {
    __light = true,
    getObjectIndex = function() return 0 end,
    isDestroyed = function() return false end,
    isActivated = function() return false end,
    canSwitchLight = function() return true end,
    toggle = function() error("ambiguous light must never be toggled") end,
}
local originalSpecialList = lightSquare.getSpecialObjects
lightSquare.getSpecialObjects = function() return objectList({ secondLight }) end
local beforeAmbiguous = light.toggles
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeAmbiguous,
    "multiple light switches on one square must fail closed")
lightSquare.getSpecialObjects = originalSpecialList

-- A throwing object-list getter is not silently ignored even if another list
-- already contains a switch.
local originalWorldList = lightSquare.getWorldObjects
lightSquare.getWorldObjects = function() error("injected world-object list failure") end
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeAmbiguous,
    "unreadable light object list must fail closed")
lightSquare.getWorldObjects = originalWorldList

-- Normal on/off actions complete only after the engine state can be read back.
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
local lightOnOK, lightOnStatus = RT.update(2, 22, 4)
assert(lightOnOK == true and lightOnStatus == "completed" and light.on == true,
    "lightsOn must verify the actual engine state")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["light:10:10:0"] == nil,
    "completed light task must release its exact target lease")
local toggleCount = light.toggles
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == true and light.toggles == toggleCount,
    "already-on light must complete idempotently without a second toggle")
assert(RT.enqueueLightTask(2, 10, 10, 0, false) == true)
local lightOffOK, lightOffStatus = RT.update(2, 22, 4)
assert(lightOffOK == true and lightOffStatus == "completed" and light.on == false,
    "lightsOff must verify the actual engine state")

-- A foreign lease prevents the light side effect; the task waits and may run
-- only after the exact foreign lease has been removed.
local foreignLightLease = DualCompanion.WorldCoordinator.acquire(
    "light:10:10:0", "foreign-light-owner", "foreign-light-task", RT.LEASE_MS)
assert(foreignLightLease == true)
local beforeForeignToggle = light.toggles
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeForeignToggle,
    "foreign light lease must block the mutation")
assert(#context.task.jobQueue == 1 and context.task.activeJob == nil)
DualCompanion.WorldCoordinator._leases["light:10:10:0"] = nil
assert(RT.update(2, 22, 4) == true and light.on == true,
    "waiting light task must execute after resource ownership becomes available")

-- If the engine mutates the switch but its immediate post-state read fails,
-- start() reports failure and cancel() restores only the exact prior state.
assert(RT.cancel(2, 22, 4, nil, "prepare-partial-light-test") == true)
light.on = false
light.failReadAfterToggle = true
local beforePartialToggle = light.toggles
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false,
    "unverified partial light mutation must fail closed")
assert(light.toggles == beforePartialToggle + 2 and light.on == false,
    "failed light mutation must be rolled back and verified")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["light:10:10:0"] == nil,
    "verified light rollback must settle the active job and exact lease")

-- Unpowered switches and actors outside the interaction radius are rejected
-- before any world mutation.
light.canSwitch = false
local beforeNoPower = light.toggles
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "unpowered light must not be toggled")
light.canSwitch = true
body.action = "climbwindow"
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "light task must yield to an active climb/foreign action")
body.action = nil
body.vehicle = {}
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "light task must reject an actor inside a vehicle")
body.vehicle = nil
body.asleep = true
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "light task must reject a sleeping actor")
body.asleep = nil
body.dead = true
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "light task must reject a dead actor")
body.dead = nil
body.getX = function() return 30.5 end
assert(RT.enqueueLightTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and light.toggles == beforeNoPower,
    "distant light target must be rejected without path teleport or mutation")
body.getX = function() return 10.5 end

-- Curtain leaf adapters share the same transaction/rollback state machine.
-- Both direct IsoCurtain objects and parent-window HasCurtains() lookup work.
assert(RT.BUILTIN_WORLD_ACTION_ADAPTERS.openCurtains == true
    and RT.BUILTIN_WORLD_ACTION_ADAPTERS.closeCurtains == true,
    "both curtain task kinds must register")
local curtain = {
    __curtain = true, open = false, toggles = 0, badReadOnce = false,
}
function curtain:getObjectIndex() return 0 end
function curtain:isDestroyed() return false end
function curtain:IsOpen()
    if self.badReadOnce then self.badReadOnce = false; return nil end
    return self.open
end
function curtain:ToggleDoor(actorBody)
    assert(actorBody == body, "curtain action must use the exact secondary actor")
    self.open = not self.open
    self.toggles = self.toggles + 1
    if self.failReadAfterToggle then
        self.failReadAfterToggle = false
        self.badReadOnce = true
    end
end
BridgeDoors = {
    curtainOpen = function(object) return object:IsOpen() end,
    curtainBlocked = function(object) return object:isDestroyed() and "gone" or nil end,
    isLockedAny = function(object) return object.locked == true end,
    canOpen = function(object, fromSquare)
        return fromSquare ~= nil and object.canOpen ~= false
    end,
}
BridgeMove = {
    toggleCurtain = function(actorBody, object)
        object:ToggleDoor(actorBody)
        return true
    end,
    toggleDoor = function() error("unsafe primary-owner door helper must never be called") end,
}
local function isTestInstance(object, className)
    if className == "IsoLightSwitch" then return object ~= nil and object.__light == true end
    if className == "IsoCurtain" then return object ~= nil and object.__curtain == true end
    if className == "IsoWindow" then return object ~= nil and object.__window == true end
    if className == "IsoDoor" then return object ~= nil and object.__door == true end
    return false
end
instanceof = isTestInstance
squareObjects = { curtain }
assert(RT.enqueueCurtainTask(1, 10, 10, 0, true) == false,
    "curtain adapter must reject primary slot")
assert(RT.enqueueCurtainTask(2, "10", 10, 0, true) == false,
    "curtain adapter must reject numeric-string coordinates")
assert(RT.enqueueCurtainTask(2, 10, 10, 0, 1) == false,
    "curtain adapter must require a boolean desired state")
assert(DualCompanion.queueCurtainTask == RT.enqueueCurtainTask,
    "public addon API must expose the exact curtain enqueue entry point")
assert(RT.enqueueCurtainTask(2, 10, 10, 0, true) == true)
local curtainOpenOK, curtainOpenStatus = RT.update(2, 22, 4)
assert(curtainOpenOK == true and curtainOpenStatus == "completed" and curtain.open == true,
    "openCurtains must verify the actual curtain state")
local curtainToggleCount = curtain.toggles
assert(RT.enqueueCurtainTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == true and curtain.toggles == curtainToggleCount,
    "already-open curtain must complete idempotently")
assert(RT.enqueueCurtainTask(2, 10, 10, 0, false) == true)
local curtainCloseOK, curtainCloseStatus = RT.update(2, 22, 4)
assert(curtainCloseOK == true and curtainCloseStatus == "completed" and curtain.open == false,
    "closeCurtains must verify the actual curtain state")

-- Parent-window lookup must resolve the exact attached curtain and reject
-- ambiguous multiple curtains instead of picking by Java-list iteration order.
local parent = {
    __window = true,
    HasCurtains = function() return curtain end,
}
squareObjects = { parent }
assert(RT.enqueueCurtainTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == true and curtain.open == true,
    "curtain adapter must resolve a curtain attached to an IsoWindow")
local otherCurtain = {
    __curtain = true, open = false,
    getObjectIndex = function() return 0 end,
    isDestroyed = function() return false end,
    IsOpen = function() return false end,
    ToggleDoor = function() error("ambiguous curtain must never be toggled") end,
}
squareObjects = { curtain, otherCurtain }
local beforeAmbiguousCurtain = curtain.toggles
assert(RT.enqueueCurtainTask(2, 10, 10, 0, false) == true)
assert(RT.update(2, 22, 4) == false and curtain.toggles == beforeAmbiguousCurtain,
    "multiple curtains on one square must fail closed")

-- If a curtain toggles but its immediate state read fails, the shared handler
-- transaction must restore and verify the original state before releasing lease.
squareObjects = { curtain }
curtain.open = false
curtain.failReadAfterToggle = true
local beforeCurtainRollback = curtain.toggles
assert(RT.enqueueCurtainTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false,
    "unverified curtain mutation must fail closed")
assert(curtain.toggles == beforeCurtainRollback + 2 and curtain.open == false,
    "failed curtain mutation must roll back and verify the original state")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["curtain:10:10:0"] == nil,
    "verified curtain rollback must settle its exact resource lease")
-- Door/window adapters are intentionally narrow leaf operations. They use
-- ToggleDoor(body)/ToggleWindow(body) with the exact secondary actor and never
-- call BridgeMove.toggleDoor (which can select BridgeData.owner()).
body.getCurrentSquare = function() return lightSquare end
IsoDoor = {
    getDoubleDoorIndex = function(object) return object.doubleIndex or -1 end,
    getGarageDoorIndex = function(object) return object.garageIndex or -1 end,
}
assert(RT.BUILTIN_DOOR_WINDOW_ADAPTERS.openDoors == true
    and RT.BUILTIN_DOOR_WINDOW_ADAPTERS.closeDoors == true
    and RT.BUILTIN_DOOR_WINDOW_ADAPTERS.openWindows == true
    and RT.BUILTIN_DOOR_WINDOW_ADAPTERS.closeWindows == true,
    "all four simple door/window task kinds must register")

local door = {
    __door = true, open = false, toggles = 0, canOpen = true,
    locked = false, doubleIndex = -1, garageIndex = -1,
}
function door:getObjectIndex() return 0 end
function door:isDestroyed() return false end
function door:IsOpen() return self.open end
function door:isObstructed() return false end
function door:isBarricaded() return false end
function door:ToggleDoor(actorBody)
    assert(actorBody == body, "door interaction must use the exact secondary actor")
    self.open = not self.open
    self.toggles = self.toggles + 1
    if self.failReadAfterToggle then self.failReadAfterToggle = false; self.badReadOnce = true end
end
local originalDoorIsOpen = door.IsOpen
door.IsOpen = function(self)
    if self.badReadOnce then self.badReadOnce = false; return nil end
    return originalDoorIsOpen(self)
end
squareObjects = { door }
assert(RT.enqueueDoorTask(1, 10, 10, 0, true) == false,
    "door adapter must reject primary slot")
assert(RT.enqueueDoorTask(2, "10", 10, 0, true) == false,
    "door adapter must reject numeric-string coordinates")
assert(RT.enqueueDoorTask(2, 10, 10, 0, 1) == false,
    "door adapter must require boolean desired state")
assert(DualCompanion.queueDoorTask == RT.enqueueDoorTask,
    "public door API must expose the actor-owned runtime entry point")
assert(RT.enqueueDoorTask(2, 10, 10, 0, true) == true)
local doorOpenOK, doorOpenStatus = RT.update(2, 22, 4)
assert(doorOpenOK == true and doorOpenStatus == "completed" and door.open == true,
    "openDoors must verify the actual door state")
assert(RT.enqueueDoorTask(2, 10, 10, 0, false) == true)
local doorCloseOK, doorCloseStatus = RT.update(2, 22, 4)
assert(doorCloseOK == true and doorCloseStatus == "completed" and door.open == false,
    "closeDoors must verify the actual door state")
local beforeLockedDoor = door.toggles
door.locked = true
assert(RT.enqueueDoorTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and door.toggles == beforeLockedDoor,
    "locked doors must be rejected without mutation")
door.locked = false
door.doubleIndex = 0
assert(RT.enqueueDoorTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and door.toggles == beforeLockedDoor,
    "double doors must be rejected until their multi-tile controller exists")
door.doubleIndex = -1
door.failReadAfterToggle = true
local beforeDoorRollback = door.toggles
assert(RT.enqueueDoorTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and door.open == false
    and door.toggles == beforeDoorRollback + 2,
    "unverified partial door mutation must rollback with the exact secondary actor")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["door:10:10:0"] == nil,
    "door rollback must settle the exact resource lease")
local secondDoor = {
    __door = true, open = false, doubleIndex = -1, garageIndex = -1,
    getObjectIndex = function() return 0 end, isDestroyed = function() return false end,
    IsOpen = function() return false end, isObstructed = function() return false end,
    isBarricaded = function() return false end,
    ToggleDoor = function() error("ambiguous door must never be toggled") end,
}
squareObjects = { door, secondDoor }
local beforeAmbiguousDoor = door.toggles
assert(RT.enqueueDoorTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and door.toggles == beforeAmbiguousDoor,
    "multiple doors on one tile must fail closed")

local window = {
    __window = true, open = false, toggles = 0,
    locked = false, permanentlyLocked = false, barricaded = false, smashed = false,
}
function window:getObjectIndex() return 0 end
function window:isDestroyed() return false end
function window:IsOpen() return self.open end
function window:isSmashed() return self.smashed end
function window:isBarricaded() return self.barricaded end
function window:isLocked() return self.locked end
function window:isPermaLocked() return self.permanentlyLocked end
function window:ToggleWindow(actorBody)
    assert(actorBody == body, "window interaction must use the exact secondary actor")
    self.open = not self.open
    self.toggles = self.toggles + 1
    if self.failReadAfterToggle then self.failReadAfterToggle = false; self.badReadOnce = true end
end
local originalWindowIsOpen = window.IsOpen
window.IsOpen = function(self)
    if self.badReadOnce then self.badReadOnce = false; return nil end
    return originalWindowIsOpen(self)
end
squareObjects = { window }
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
local windowOpenOK, windowOpenStatus = RT.update(2, 22, 4)
assert(windowOpenOK == true and windowOpenStatus == "completed" and window.open == true,
    "openWindows must verify the actual window state")
assert(RT.enqueueWindowTask(2, 10, 10, 0, false) == true)
local windowCloseOK, windowCloseStatus = RT.update(2, 22, 4)
assert(windowCloseOK == true and windowCloseStatus == "completed" and window.open == false,
    "closeWindows must verify the actual window state")
local beforeLockedWindow = window.toggles
window.locked = true
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.toggles == beforeLockedWindow,
    "locked windows must not be opened")
window.locked = false
window.permanentlyLocked = true
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.toggles == beforeLockedWindow,
    "permanently locked windows must not be opened")
window.permanentlyLocked = false
window.barricaded = true
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.toggles == beforeLockedWindow,
    "barricaded windows must not be toggled")
window.barricaded = false
window.smashed = true
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.toggles == beforeLockedWindow,
    "smashed windows must not be toggled")
window.smashed = false
window.failReadAfterToggle = true
local beforeWindowRollback = window.toggles
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.open == false
    and window.toggles == beforeWindowRollback + 2,
    "unverified partial window mutation must rollback with the exact secondary actor")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["window:10:10:0"] == nil,
    "window rollback must settle the exact resource lease")
local secondWindow = {
    __window = true, open = false,
    getObjectIndex = function() return 0 end, isDestroyed = function() return false end,
    IsOpen = function() return false end, isSmashed = function() return false end,
    isBarricaded = function() return false end, isLocked = function() return false end,
    isPermaLocked = function() return false end,
    ToggleWindow = function() error("ambiguous window must never be toggled") end,
}
squareObjects = { window, secondWindow }
local beforeAmbiguousWindow = window.toggles
assert(RT.enqueueWindowTask(2, 10, 10, 0, true) == true)
assert(RT.update(2, 22, 4) == false and window.toggles == beforeAmbiguousWindow,
    "multiple windows on one tile must fail closed")

-- Static boundary check: adapters may not route through the primary task
-- singleton or mutate Bridge.body.
local runtimeAgain = assert(io.open(
    "stay/DualCompanion/42/media/lua/client/DualCompanionTaskRuntime.lua", "rb"))
local runtimeTextAgain = runtimeAgain:read("*a")
runtimeAgain:close()
assert(not runtimeTextAgain:find("BridgeTask.start(", 1, true))
assert(not runtimeTextAgain:find("BridgeTask.update(", 1, true))
assert(not runtimeTextAgain:find("BridgeTask.cancel(", 1, true))
assert(not runtimeTextAgain:find("Bridge.body", 1, true))
assert(not runtimeTextAgain:find("BridgeMove.toggleDoor(", 1, true))
assert(not runtimeTextAgain:find("BridgeData.owner(", 1, true))

-- Error objects may have a hostile __tostring metamethod. Error reporting
-- must never throw while trying to handle the original callback exception.
local hostileError = setmetatable({}, {
    __tostring = function() error("injected tostring failure") end,
})
assert(RT.register("hostile-error-object", {
    start = function() return "running" end,
    update = function() error(hostileError) end,
    cancel = function() return true end,
}) == true)
assert(RT.enqueue(2, 22, 4, "hostile-error-object", "tree:hostile-error", {}) == true)
assert(RT.update(2, 22, 4) == true, "hostile error fixture must start")
local hostileCallOK, hostileResult = pcall(RT.update, 2, 22, 4)
assert(hostileCallOK == true and hostileResult == false,
    "hostile error stringification must not escape the Task Runtime boundary")
assert(context.task.activeJob == nil
    and DualCompanion.WorldCoordinator._leases["tree:hostile-error"] == nil,
    "hostile error object must still settle handler rollback and exact lease cleanup")

print("PASS: actor-owned task queue, leases, lifecycle, light/curtain/door/window adapters, timeout, exception and invalidation")
