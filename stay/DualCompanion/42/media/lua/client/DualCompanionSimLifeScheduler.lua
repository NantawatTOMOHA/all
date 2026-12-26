-- Stay With Me - Dual Companion: opt-in, actor-owned Sim Life scheduler (B42.23)
-- The scheduler intentionally starts with autonomy disabled. Enabling it is an
-- explicit per-companion choice; only the verified chair-rest adapter is dispatched.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local SL = D.SimLife or {}
D.SimLife = SL
local Scheduler = SL.Scheduler or {}
SL.Scheduler = Scheduler

Scheduler.VERSION = 1
Scheduler.REST_DURATION_MS = 90000
Scheduler.DECISION_INTERVAL_MS = 30000
Scheduler.SEAT_RADIUS = 5

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function nowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        if ok and finite(value) and value >= 0 then return value end
    end
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and tonumber(bridge.tick) or nil
    if finite(tick) and tick >= 0 then return tick * 16 end
    return nil
end

local function resolveActor(slot, persistentId, generation)
    if slot ~= 2 then return nil, nil, "only Companion 2 has an autonomous scheduler" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, nil, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, slot)
    if not ok or status ~= "loaded" or type(record) ~= "table" or record.body == nil then
        return nil, nil, "secondary actor is not uniquely loaded"
    end
    if tostring(record.persistentId) ~= tostring(persistentId)
            or record.generation ~= generation then
        return nil, nil, "secondary actor identity or generation changed"
    end
    local contextOK, context, contextGeneration = pcall(
        registry.getContext, slot, persistentId, generation)
    if not contextOK or type(context) ~= "table" or contextGeneration ~= generation
            or type(context.task) ~= "table" then
        return nil, nil, "secondary actor context unavailable"
    end
    return record, context, nil
end

local function taskContains(task, id)
    if type(task.activeJob) == "table" and task.activeJob.id == id then return true, "active" end
    if type(task.jobQueue) == "table" then
        for i = 1, #task.jobQueue do
            local job = task.jobQueue[i]
            if type(job) == "table" and job.id == id then return true, "queued" end
        end
    end
    return false, nil
end

local function clearState(state)
    state.phase = nil
    state.taskId = nil
    state.startedAt = nil
    state.activity = nil
    state.requestedOutcome = nil
    state.standRevisionBefore = nil
end

function SL.setAutonomy(slot, enabled)
    if slot ~= 2 then return false, "autonomy can only be configured for Companion 2" end
    if type(enabled) ~= "boolean" then return false, "enabled must be boolean" end
    local profile, err = SL.getProfile(slot)
    if profile == nil then return false, err end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return false, "Stay With Me save store unavailable"
    end
    local id = bridge.store.dualCompanionBodyId
    local root = bridge.store.dualCompanionSimLife
    if id == nil or type(root) ~= "table" or type(root.profiles) ~= "table"
            or type(root.profiles[tostring(id)]) ~= "table" then
        return false, "Companion 2 Sim Life profile unavailable"
    end
    root.profiles[tostring(id)].autonomyEnabled = enabled
    root.profiles[tostring(id)].updatedAt = nowMs() or root.profiles[tostring(id)].updatedAt
    return true, enabled
end

-- threatSafe is supplied by the actor update hook after a bounded nearby-zombie
-- scan. canStart is a separate gate so a seated companion is not mistaken for
-- an unsafe/foreign action merely because its sit animation is active.
function SL.updateActor(slot, persistentId, generation, mode, threatSafe, canStart)
    local record, context, actorError = resolveActor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    local profile, profileError = SL.getProfile(slot)
    if profile == nil then return false, profileError end
    local state = context.simLifeScheduler
    if type(state) ~= "table" then
        state = {lastDecisionAt=0}
        context.simLifeScheduler = state
    end
    local task = context.task
    local runtime = D.TaskRuntime
    local seats = D.SeatResolver
    local now = nowMs()
    if now == nil then return false, "monotonic clock unavailable" end

    if state.taskId ~= nil then
        local present, location = taskContains(task, state.taskId)
        if present then
            local active = task.activeJob
            if location == "active" and (type(active) ~= "table" or active.kind ~= "sitSeat") then
                clearState(state)
                return false, "scheduler task ownership mismatch"
            end
            if location == "active" then
                local handlerState = type(active.handlerState) == "table" and active.handlerState or nil
                if handlerState ~= nil and handlerState.phase == "sitting" then
                    if state.startedAt == nil then
                        state.startedAt = finite(handlerState.seatedAt) and handlerState.seatedAt or now
                        state.phase = "sitting"
                    end
                elseif handlerState ~= nil and state.phase ~= "standing" then
                    state.phase = handlerState.phase
                end
            end
            if profile.autonomyEnabled ~= true or mode ~= "stay" or threatSafe ~= true
                    or (state.startedAt ~= nil and now - state.startedAt >= Scheduler.REST_DURATION_MS) then
                if location == "queued" then
                    if type(runtime) ~= "table" or type(runtime.cancel) ~= "function" then
                        return true, "queued rest cancellation adapter unavailable"
                    end
                    local cancelled = runtime.cancel(slot, persistentId, generation, state.taskId,
                        mode ~= "stay" and "mode-changed" or "rest-interrupted")
                    if cancelled == true then
                        state.lastDecisionAt = now
                        clearState(state)
                    end
                    return true, "queued rest cancellation pending"
                end
                if type(seats) ~= "table" or type(seats.stand) ~= "function" then
                    return true, "chair stand adapter unavailable; retaining task ownership"
                end
                local completed = profile.autonomyEnabled == true and mode == "stay"
                    and threatSafe == true and state.startedAt ~= nil
                    and now - state.startedAt >= Scheduler.REST_DURATION_MS
                state.phase = "standing"
                state.requestedOutcome = completed and "completed" or "interrupted"
                state.standRevisionBefore = finite(task.jobRevision) and task.jobRevision or 0
                local stood, detail = seats.stand(slot)
                if stood == true then
                    local outcome = state.requestedOutcome
                    local note = outcome == "completed"
                        and "actor-owned chair rest completed and stand-up postcondition verified"
                        or "chair rest ended early; stand-up postcondition verified"
                    local recorded, recordError = SL.recordActivity(slot, "resting", outcome, note)
                    state.lastDecisionAt = now
                    clearState(state)
                    if not recorded then return false, recordError end
                    return true, outcome == "completed" and (detail or "rest completed")
                        or "rest interrupted safely"
                end
                return true, detail or "stand-up cleanup pending"
            end
            return true, "rest task owns Companion 2"
        end
        -- A missing task is not proof of completion. A scheduler-requested
        -- stand is complete only when TaskRuntime confirms its cancel transaction
        -- and lease release by advancing the revision into the cancelled state.
        local standSettled = state.phase == "standing"
            and task.jobStatus == "cancelled"
            and finite(task.jobRevision) and finite(state.standRevisionBefore)
            and task.jobRevision > state.standRevisionBefore
        if state.activity == "resting" and state.phase ~= "queued" then
            local completed = standSettled and state.requestedOutcome == "completed"
                and profile.autonomyEnabled == true and mode == "stay" and threatSafe == true
            SL.recordActivity(slot, "resting", completed and "completed" or "interrupted",
                completed and "actor-owned chair rest completed; TaskRuntime confirmed stand rollback and lease release"
                    or "rest task ended without a verified completed-rest transaction")
        end
        state.lastDecisionAt = now
        clearState(state)
    end

    if profile.autonomyEnabled ~= true then
        context.simLifeScheduler = nil
        return false, "autonomous rest is disabled"
    end
    if mode ~= "stay" or threatSafe ~= true or canStart ~= true then
        return false, "autonomous rest is not currently eligible"
    end
    if now < (finite(state.lastDecisionAt) and state.lastDecisionAt or 0)
            or now - (finite(state.lastDecisionAt) and state.lastDecisionAt or 0)
                < Scheduler.DECISION_INTERVAL_MS then
        return false, "decision interval not elapsed"
    end
    state.lastDecisionAt = now

    local decision, decisionError = SL.chooseActivity(slot, {
        safe=true, available={resting=true},
    })
    if type(decision) ~= "table" or decision.activity ~= "resting" then
        return false, decisionError or "no supported safe Sim Life activity"
    end
    if type(seats) ~= "table" or type(seats.enqueueSitSeat) ~= "function" then
        return false, "actor-owned chair rest adapter unavailable"
    end
    local queued, taskId = seats.enqueueSitSeat(slot, Scheduler.SEAT_RADIUS)
    if queued ~= true or type(taskId) ~= "string" or taskId == "" then
        return false, taskId or "chair rest task could not be queued"
    end
    state.phase = "queued"
    state.taskId = taskId
    state.startedAt = nil -- start the duration only after the handler verifies phase=sitting
    state.activity = "resting"
    state.reason = decision.reason
    return true, "rest queued"
end

print("[DualCompanion] opt-in Sim Life scheduler loaded (v" .. tostring(Scheduler.VERSION) .. ")")
