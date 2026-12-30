-- Stay With Me - Dual Companion: opt-in, actor-owned Sim Life scheduler (B42.23)
-- The scheduler intentionally starts with autonomy disabled. Enabling it is an
-- explicit per-companion choice; verified chair-rest and own-inventory eating adapters are dispatched.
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

local function readGameClock()
    local getter = rawget(_G, "getGameTime")
    if type(getter) ~= "function" then return nil, nil end
    local gameOK, gameTime = pcall(getter)
    if not gameOK or gameTime == nil then return nil, nil end
    local hourOK, hour = pcall(function() return gameTime:getTimeOfDay() end)
    local nightOK, night = pcall(function() return gameTime:getNightsSurvived() end)
    if not hourOK or not finite(hour) or hour < 0 or hour >= 24
            or not nightOK or not finite(night) or night < 0 or night ~= math.floor(night) then
        return nil, nil
    end
    local ageOK, worldAgeHours = pcall(function() return gameTime:getWorldAgeHours() end)
    if not ageOK or not finite(worldAgeHours) or worldAgeHours < 0 then
        worldAgeHours = nil
    end
    return hour, tostring(night), worldAgeHours
end

-- Shared by actor-owned adapters so GameTime is read through one guarded API.
Scheduler.readGameClock = readGameClock

local function resolveActor(slot, persistentId, generation)
    if slot ~= 2 then return nil, nil, "only Companion 2 has an autonomous scheduler" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, nil, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, slot)
    if not ok or status ~= "loaded" or type(record) ~= "table" then
        return nil, nil, "secondary actor is not uniquely loaded"
    end
    -- Engine wrappers and extension tables are not assumed to have harmless
    -- indexers. Snapshot every identity-bearing field behind pcall before use.
    local recordReadOK, recordBody, recordGeneration, recordPersistentId = pcall(
        function() return record.body, record.generation, record.persistentId end)
    if not recordReadOK or recordBody == nil then
        return nil, nil, "secondary actor record unavailable"
    end
    if recordGeneration ~= generation then
        return nil, nil, "secondary actor identity or generation changed"
    end
    local contextOK, context, contextGeneration, contextId = pcall(
        registry.getContext, slot, persistentId, generation)
    if not contextOK or type(context) ~= "table" or contextGeneration ~= generation then
        return nil, nil, "secondary actor context unavailable"
    end
    local contextReadOK, task, identity = pcall(function()
        return context.task, context.identity
    end)
    if not contextReadOK or type(task) ~= "table" or type(identity) ~= "table" then
        return nil, nil, "secondary actor context unavailable"
    end
    local identityReadOK, identitySlot, identityGeneration, identityPersistentId = pcall(
        function() return identity.slot, identity.generation, identity.persistentId end)
    if not identityReadOK then
        return nil, nil, "secondary actor context identity unreadable"
    end

    -- Registry.getContext is the authoritative identity boundary. Do not trust
    -- only the returned record: a stale/replaced context must never receive a
    -- scheduler tick for a different actor generation or persistent identity.
    local expectedIdOK, expectedId = pcall(tostring, persistentId)
    local recordIdOK, recordId = pcall(tostring, recordPersistentId)
    local contextIdOK, returnedId = pcall(tostring, contextId)
    local identityIdOK, identityId = pcall(tostring, identityPersistentId)
    if not expectedIdOK or not recordIdOK or not contextIdOK or not identityIdOK
            or expectedId == "" or recordId ~= expectedId or returnedId ~= expectedId
            or identitySlot ~= 2 or identityGeneration ~= generation or identityId ~= expectedId then
        return nil, nil, "secondary actor context identity mismatch"
    end
    return record, context, nil, task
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

-- Recover scheduler ownership after a transient scheduler-state reset. Only
-- adopt a unique, well-formed task of the requested kind from this actor's own
-- TaskRuntime state; ambiguous duplicates fail closed instead of enqueueing a
-- second activity or cancelling an unrelated task.
local function taskByKind(task, kind)
    local found, location = nil, nil
    local function consider(job, where)
        if type(job) ~= "table" or job.kind ~= kind then return true end
        if type(job.id) ~= "string" or job.id == "" or #job.id > 128 then
            return false, "actor task has an invalid " .. kind .. " identity"
        end
        if found ~= nil then
            return false, "multiple actor tasks share the " .. kind .. " kind"
        end
        found, location = job.id, where
        return true
    end
    if type(task) ~= "table" then return nil, nil, "actor task state unavailable" end
    if task.activeJob ~= nil then
        local ok, reason = consider(task.activeJob, "active")
        if not ok then return nil, nil, reason end
    end
    if type(task.jobQueue) ~= "table" then
        return nil, nil, "actor task queue unavailable"
    end
    for i = 1, #task.jobQueue do
        local ok, reason = consider(task.jobQueue[i], "queued")
        if not ok then return nil, nil, reason end
    end
    return found, location, nil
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
local function updateActorInternal(slot, persistentId, generation, mode, threatSafe, canStart)
    local record, context, actorError, task = resolveActor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    local profile, profileError = SL.getProfile(slot)
    if profile == nil then return false, profileError end
    -- Context is an extension boundary. Use raw access after the protected
    -- identity snapshot so a hostile/replaced __index or __newindex cannot
    -- redirect scheduler state or task ownership after validation.
    local state = rawget(context, "simLifeScheduler")
    if type(state) ~= "table" then
        state = {lastDecisionAt=0}
        rawset(context, "simLifeScheduler", state)
    end
    local runtime = D.TaskRuntime
    local seats = D.SeatResolver
    local now = nowMs()
    if now == nil then return false, "monotonic clock unavailable" end

    -- Simulate profile needs from world age only while the player has explicitly
    -- enabled Companion 2 autonomy. This is profile data, not vanilla health or
    -- moodle mutation; a verified sitting phase changes only energy recovery.
    if profile.autonomyEnabled == true then
        local _, _, worldAgeHours = readGameClock()
        if worldAgeHours ~= nil and type(SL.advanceNeeds) == "function" then
            local active = task.activeJob
            local handlerState = type(active) == "table"
                and type(active.handlerState) == "table" and active.handlerState or nil
            local isResting = type(active) == "table" and active.kind == "sitSeat"
                and handlerState ~= nil and handlerState.phase == "sitting"
            local advanced = SL.advanceNeeds(slot, worldAgeHours, isResting)
            if advanced == true then
                profile = SL.getProfile(slot) or profile
            end
        end
    end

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
                -- Freeze the first reason for leaving. A threat/mode/autonomy
                -- interruption must never turn into a completed rest merely because
                -- the world becomes safe again while TaskRuntime rollback is pending.
                if state.phase ~= "standing" then
                    local completed = profile.autonomyEnabled == true and mode == "stay"
                        and threatSafe == true and state.startedAt ~= nil
                        and now - state.startedAt >= Scheduler.REST_DURATION_MS
                    state.phase = "standing"
                    state.requestedOutcome = completed and "completed" or "interrupted"
                    state.standRevisionBefore = finite(task.jobRevision) and task.jobRevision or 0
                end
                local stood, detail = seats.stand(slot)
                if stood == true then
                    -- SeatResolver.stand() reports that a stand request was accepted
                    -- even when its TaskRuntime cancellation is still pending. Never
                    -- infer completion from that boolean: re-read the exact actor
                    -- context and require activeJob removal + cancelled status +
                    -- a newer job revision (the TaskRuntime lease-release boundary).
                    local settledRecord, settledContext, settledError, settledTask =
                        resolveActor(slot, persistentId, generation)
                    local settled = settledRecord ~= nil and settledError == nil
                        and type(settledTask) == "table"
                        and settledTask.activeJob == nil
                        and settledTask.jobStatus == "cancelled"
                        and finite(settledTask.jobRevision)
                        and finite(state.standRevisionBefore)
                        and settledTask.jobRevision > state.standRevisionBefore
                    if not settled then
                        return true, detail or "stand-up accepted; TaskRuntime cleanup/lease settlement pending"
                    end
                    local outcome = state.requestedOutcome
                    local note = outcome == "completed"
                        and "actor-owned chair rest completed and stand-up postcondition verified"
                        or "chair rest ended early; stand-up postcondition verified"
                    local recorded, recordError = SL.recordActivity(slot, "resting", outcome, note)
                    if not recorded then return false, recordError end
                    if outcome == "completed" then
                        state.lastRestNight = state.nightKey
                        local marked, markError = SL.markRestNight(slot, state.nightKey)
                        if marked ~= true then
                            return false, markError or "rest night persistence failed"
                        end
                    end
                    state.lastDecisionAt = now
                    clearState(state)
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
        local settledRest = state.activity == "resting" and state.phase ~= "queued"
        local settledOutcome = state.requestedOutcome
        if settledRest then
            local completed = standSettled and settledOutcome == "completed"
                and profile.autonomyEnabled == true and mode == "stay" and threatSafe == true
            local recorded, recordError = SL.recordActivity(slot, "resting",
                completed and "completed" or "interrupted",
                completed and "actor-owned chair rest completed; TaskRuntime confirmed stand rollback and lease release"
                    or "rest task ended without a verified completed-rest transaction")
            if not recorded then return false, recordError end
            if completed then
                state.lastRestNight = state.nightKey
                local marked, markError = SL.markRestNight(slot, state.nightKey)
                if marked ~= true then
                    return false, markError or "rest night persistence failed"
                end
            end
        end
        state.lastDecisionAt = now
        clearState(state)
        if settledRest then
            return true, standSettled and settledOutcome == "completed"
                and "rest completed after TaskRuntime settlement"
                or "rest interruption settled"
        end
    end

    -- Brush Teeth is a separate actor-owned sink task. Recover a unique
    -- already-queued/active task after scheduler-state recreation before making
    -- another hygiene decision; TaskRuntime remains the sole queue authority.
    if state.brushTaskId == nil then
        local recoveredId, _, recoverError = taskByKind(task, "brushTeeth")
        if recoverError ~= nil then return false, recoverError end
        if recoveredId ~= nil then
            state.brushTaskId = recoveredId
            state.brushRevisionBefore = finite(task.jobRevision) and task.jobRevision or 0
        end
    end
    if state.brushTaskId ~= nil then
        local present, location = taskContains(task, state.brushTaskId)
        if present then
            local active = task.activeJob
            if location == "active" and (type(active) ~= "table" or active.kind ~= "brushTeeth") then
                return false, "scheduler Brush Teeth task ownership mismatch"
            end
            if profile.autonomyEnabled ~= true or mode ~= "stay" or threatSafe ~= true then
                if type(runtime) ~= "table" or type(runtime.cancel) ~= "function" then
                    return true, "Brush Teeth cancellation adapter unavailable"
                end
                local cancelled = runtime.cancel(slot, persistentId, generation, state.brushTaskId,
                    mode ~= "stay" and "mode-changed" or "brush-interrupted")
                if cancelled ~= true then return true, "Brush Teeth rollback/cleanup pending" end
                state.brushTaskId, state.brushRevisionBefore = nil, nil
                return true, "Brush Teeth task cancelled safely"
            end
            return true, location == "queued" and "Brush Teeth task queued"
                or "Brush Teeth task owns Companion 2"
        end
        local settled = task.activeJob == nil and finite(task.jobRevision)
            and finite(state.brushRevisionBefore) and task.jobRevision > state.brushRevisionBefore
        local completed = settled and task.jobStatus == "completed"
        state.brushTaskId, state.brushRevisionBefore = nil, nil
        if completed then
            state.lastDecisionAt = now
            return true, "Brush Teeth completed after TaskRuntime settlement"
        end
    end

    -- Recover a unique existing Eat task as well, so scheduler state loss
    -- cannot produce a duplicate food-consumption job.
    if state.eatTaskId == nil then
        local recoveredId, _, recoverError = taskByKind(task, "eatFood")
        if recoverError ~= nil then return false, recoverError end
        if recoveredId ~= nil then
            state.eatTaskId = recoveredId
            state.eatRevisionBefore = finite(task.jobRevision) and task.jobRevision or 0
            state.eatStarted = task.activeJob ~= nil and task.activeJob.id == recoveredId
        end
    end
    -- Eating is a separate actor-owned job from chair rest. It may consume
    -- only an exact safe food item already inside Companion 2's own inventory.
    if state.eatTaskId ~= nil then
        local present, location = taskContains(task, state.eatTaskId)
        if present then
            local active = task.activeJob
            if location == "active" and (type(active) ~= "table" or active.kind ~= "eatFood") then
                return false, "scheduler Eat task ownership mismatch"
            end
            if profile.autonomyEnabled ~= true or mode ~= "stay" or threatSafe ~= true then
                if type(runtime) ~= "table" or type(runtime.cancel) ~= "function" then
                    return true, "Eat task cancellation adapter unavailable"
                end
                local cancelled = runtime.cancel(slot, persistentId, generation, state.eatTaskId,
                    mode ~= "stay" and "mode-changed" or "eat-interrupted")
                if cancelled ~= true then return true, "Eat task rollback/cleanup pending" end
                if location == "queued" then
                    state.eatTaskId, state.eatRevisionBefore, state.eatStarted = nil, nil, nil
                    return true, "queued Eat task cancelled"
                end
                if state.eatStarted == true then
                    local recorded, recordError = SL.recordActivity(slot, "eating", "interrupted",
                        "eating was interrupted; actor-owned animation cleanup settled")
                    if not recorded then return false, recordError end
                end
                state.eatTaskId, state.eatRevisionBefore, state.eatStarted = nil, nil, nil
                return true, "Eat task cancelled safely"
            end
            if location == "active" then state.eatStarted = true end
            return true, location == "queued" and "Eat task queued" or "Eat task owns Companion 2"
        end

        local settled = task.activeJob == nil and finite(task.jobRevision)
            and finite(state.eatRevisionBefore) and task.jobRevision > state.eatRevisionBefore
        if settled then
            local status = task.jobStatus
            local outcome = status == "completed" and "completed"
                or status == "failed" and "failed" or "interrupted"
            if state.eatStarted == true or outcome == "completed" then
                local recorded, recordError = SL.recordActivity(slot, "eating", outcome,
                    outcome == "completed" and "Companion 2 consumed a verified safe inventory food item"
                        or "actor-owned eating task ended before verified completion")
                if not recorded then return false, recordError end
            end
            state.eatTaskId, state.eatRevisionBefore, state.eatStarted = nil, nil, nil
            if outcome == "completed" then
                state.lastDecisionAt = now
                return true, "eating completed after TaskRuntime settlement"
            end
        else
            -- An invalidated generation or a corrupt/missing job is not proof
            -- that food was consumed. Drop only this transient scheduler pointer.
            state.eatTaskId, state.eatRevisionBefore, state.eatStarted = nil, nil, nil
        end
    end

    if profile.autonomyEnabled ~= true then
        rawset(context, "simLifeScheduler", nil)
        return false, "autonomous Sim Life activity is disabled"
    end
    if mode ~= "stay" or threatSafe ~= true or canStart ~= true then
        return false, "autonomous Sim Life activity is not currently eligible"
    end
    if now < (finite(state.lastDecisionAt) and state.lastDecisionAt or 0)
            or now - (finite(state.lastDecisionAt) and state.lastDecisionAt or 0)
                < Scheduler.DECISION_INTERVAL_MS then
        return false, "decision interval not elapsed"
    end
    local hour, nightKey, worldAgeHours = readGameClock()
    if hour == nil or nightKey == nil then return false, "in-game clock unavailable" end

    local lowHunger = type(profile.needs) == "table"
        and finite(profile.needs.hunger) and profile.needs.hunger < 45
    local eatAdapter = D.EatAdapter
    if lowHunger and type(eatAdapter) == "table"
            and type(eatAdapter.hasFood) == "function" and type(eatAdapter.enqueue) == "function" then
        local foodOK, hasFood = pcall(eatAdapter.hasFood, slot)
        if foodOK and hasFood == true then
            local decision, decisionError = SL.chooseActivity(slot, {
                safe=true, hour=hour, available={eating=true},
            })
            if type(decision) == "table" and decision.activity == "eating" then
                local revisionBefore = finite(task.jobRevision) and task.jobRevision or 0
                local queued, taskId = eatAdapter.enqueue(slot)
                if queued == true and type(taskId) == "string" and taskId ~= "" then
                    state.lastDecisionAt = now
                    state.eatTaskId = taskId
                    state.eatRevisionBefore = revisionBefore
                    state.eatStarted = false
                    return true, "Eat task queued"
                end
                state.lastDecisionAt = now
                return false, taskId or decisionError or "actor-owned Eat task could not be queued"
            end
        end
    end

    local lowHygiene = type(profile.needs) == "table"
        and finite(profile.needs.hygiene) and profile.needs.hygiene < 45
    local brushAdapter = D.BrushAdapter
    if lowHygiene and type(brushAdapter) == "table"
            and type(brushAdapter.hasBrush) == "function"
            and type(brushAdapter.enqueue) == "function" then
        local readyOK, ready = pcall(brushAdapter.hasBrush, slot)
        if readyOK and ready == true then
            local decision, decisionError = SL.chooseActivity(slot, {
                safe=true, hour=hour, available={brushing_teeth=true},
            })
            if type(decision) == "table" and decision.activity == "brushing_teeth" then
                local revisionBefore = finite(task.jobRevision) and task.jobRevision or 0
                local queued, taskId = brushAdapter.enqueue(slot)
                if queued == true and type(taskId) == "string" and taskId ~= "" then
                    state.lastDecisionAt = now
                    state.brushTaskId = taskId
                    state.brushRevisionBefore = revisionBefore
                    return true, "Brush Teeth task queued"
                end
                state.lastDecisionAt = now
                return false, taskId or decisionError or "actor-owned Brush Teeth task could not be queued"
            end
        end
    end

    local lowEnergy = type(profile.needs) == "table"
        and finite(profile.needs.energy) and profile.needs.energy < 25
    local bedtime = hour >= 22 or hour < 6
    if not bedtime and not lowEnergy then
        return false, "rest is not due at this time or energy level"
    end
    if profile.lastRestNight == nightKey then
        return false, "rest already completed during this in-game night"
    end
    state.lastDecisionAt = now

    local decision, decisionError = SL.chooseActivity(slot, {
        safe=true, hour=hour, available={resting=true},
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
    state.nightKey = nightKey
    state.reason = decision.reason
    return true, "rest queued"
end

-- Scheduler callbacks may call back into the actor update path (for example
-- profile persistence hooks or optional integrations). Serialize the whole
-- decision/settlement pass per actor so a nested tick cannot enqueue a second
-- activity or clear the state owned by the outer tick.
function SL.updateActor(slot, persistentId, generation, mode, threatSafe, canStart)
    local record, context, actorError = resolveActor(slot, persistentId, generation)
    if record == nil then return false, actorError end
    -- Keep the lock on the actor context, not the replaceable scheduler
    -- state table. rawget/rawset prevent extension metamethods from redirecting
    -- lock ownership after the actor identity has been validated.
    if rawget(context, "simLifeSchedulerUpdating") == true then
        return false, "scheduler update already active"
    end
    rawset(context, "simLifeSchedulerUpdating", true)
    local ok, result, detail = pcall(updateActorInternal,
        slot, persistentId, generation, mode, threatSafe, canStart)
    rawset(context, "simLifeSchedulerUpdating", nil)
    if not ok then
        local messageOK, message = pcall(tostring, result)
        if not messageOK then message = "unprintable callback error" end
        return false, "scheduler update callback failed: " .. message
    end
    return result, detail
end

print("[DualCompanion] opt-in Sim Life scheduler loaded (v" .. tostring(Scheduler.VERSION) .. ")")
