-- Stay With Me - Dual Companion (B42.23)
-- Experimental second-body addon. The primary Bridge/BridgeMove/BridgeFight state remains untouched.
-- Companion 2 has its own spawn marker, path state, and guarded zombie-update routing.

DualCompanion = DualCompanion or {}
local D = DualCompanion
D.VERSION = "0.6.17"
D.CONTROLLER_ARCHITECTURE = 1
D.MAX_COMPANIONS = 2
D.REPATH_MS = 1250
D.REPATH_DISTANCE = 0.75
D.STOP_DISTANCE = 1.35
D.SEPARATION = 1.45
D.MIN_BODY_SEPARATION = 1.15
D.RELIEF_DISTANCE = 1.75
D.SLOT_SIDE = 1.05
D.SLOT_BACK = 1.15
D.MAX_QUEUED_MOVE_TASKS = 8
D.TASK_ARRIVAL_DISTANCE = 0.85
D.PROTECTION_HEALTH_INTERVAL = 10

local MARK = "DualCompanionSecondary"
local MODE = "DualCompanionMode"
local states = setmetatable({}, { __mode = "k" })
local registeredBodies = setmetatable({}, { __mode = "k" })
local refreshAt = -1e12
local restoreSecondaryMode

local function finiteNumber(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number == math.huge or number == -math.huge then
        return nil
    end
    return number
end

local function bodyPosition(body)
    if body == nil then return nil, nil, nil end
    local ok, x, y, z = pcall(function()
        return body:getX(), body:getY(), body:getZ()
    end)
    if not ok then return nil, nil, nil end
    x, y, z = finiteNumber(x), finiteNumber(y), finiteNumber(z)
    if x == nil or y == nil or z == nil then return nil, nil, nil end
    return x, y, z
end

local function nowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        local number = ok and finiteNumber(value) or nil
        if number ~= nil and number >= 0 then return number end
    end
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and finiteNumber(bridge.tick) or nil
    if tick ~= nil and tick >= 0 then return tick * 16 end
    -- Last-resort deterministic fallback; callers still validate actor identity.
    return 0
end

local function distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function deathState(body)
    if body == nil then return nil end
    local ok, dead = pcall(function() return body:isDead() end)
    if not ok or dead == nil then return nil end
    return dead == true
end

local function valid(body)
    if body == nil then return false end
    -- Unknown death state is not proof of liveness. Require an explicit false
    -- result and a loaded square before issuing movement or destructive actions.
    local dead = deathState(body)
    if dead ~= false then return false end
    local squareOK, square = pcall(function() return body:getCurrentSquare() end)
    return squareOK and square ~= nil
end

local function potentiallyLive(body)
    if body == nil then return false end
    local dead = deathState(body)
    if dead == true then return false end
    if dead == nil then return true end
    local ok, square = pcall(function() return body:getCurrentSquare() end)
    return ok and square ~= nil
end

local function dataOf(body)
    local ok, data = pcall(function() return body:getModData() end)
    if ok and type(data) == "table" then return data end
    return nil
end

local function persistentId(body)
    local id = nil
    pcall(function() id = body:getPersistentOutfitID() end)
    return id
end

local function clearSavedSecond(bridge, body, confirmedId)
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then return false end
    local savedId = bridge.store.dualCompanionBodyId
    local id = confirmedId ~= nil and confirmedId or persistentId(body)
    if savedId == nil or id == nil or savedId ~= id then return false end
    bridge.store.dualCompanionBodyId = nil
    bridge.store.dualCompanionMode = nil
    bridge.store.dualCompanionFormationSlot = nil
    -- Clear only the social slot binding after the exact saved body ID was verified.
    -- Relationship history remains in dualCompanionSocial; it is not deleted.
    bridge.store.dualCompanionSlot2SocialId = nil
    return true
end

local function isSavedSecondary(body, bridge)
    if body == nil or type(bridge) ~= "table" or type(bridge.store) ~= "table" then return false end
    local savedId = bridge.store.dualCompanionBodyId
    if savedId == nil then return false end
    local id = persistentId(body)
    return id ~= nil and id == savedId
end

local function refreshRegistered(force)
    local now = nowMs()
    if not force and now - refreshAt < 2000 then return end
    refreshAt = now
    local bridge = rawget(_G, "Bridge")
    local registry = rawget(_G, "BridgeCompanion")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then return end
    local bodies = {}
    if type(registry) == "table" and type(registry.bodies) == "function" then
        local ok, found = pcall(registry.bodies)
        if ok and type(found) == "table" then bodies = found end
    end
    for body in pairs(registeredBodies) do
        local dead, deathKnown = false, false
        pcall(function() dead = body:isDead() == true; deathKnown = true end)
        if deathKnown and dead then
            -- A stale Java wrapper from an unloaded chunk can report dead. Clear the
            -- persistent slot only when the dead body still has a loaded world square.
            local hasSquare = false
            pcall(function() hasSquare = body:getCurrentSquare() ~= nil end)
            if hasSquare then clearSavedSecond(bridge, body) end
            registeredBodies[body] = nil
            states[body] = nil
        else
            -- A transient ModData/JNI read failure is not proof that this body stopped
            -- belonging to the addon. Only a readable, explicitly cleared marker may
            -- release the weak registration.
            local data = dataOf(body)
            if body == bridge.body or (data ~= nil and data[MARK] ~= true and not isSavedSecondary(body, bridge)) then
                registeredBodies[body] = nil
                states[body] = nil
            end
        end
    end
    for _, body in ipairs(bodies) do
        local dead = deathState(body)
        local data = dataOf(body)
        if body ~= bridge.body and dead ~= true and isSavedSecondary(body, bridge) then
            registeredBodies[body] = true
        end
    end

    -- If the weak-key reference was collected during a chunk transition, recover the
    -- companion by its persistent outfit ID without scanning ModData on every update.
    local savedId = type(bridge.store) == "table" and bridge.store.dualCompanionBodyId or nil
    if savedId ~= nil then
        -- Discard only positively identified stale references; an unreadable ID is
        -- unknown, not proof that the object is unrelated.
        for body in pairs(registeredBodies) do
            local id = persistentId(body)
            if id ~= nil and id ~= savedId then
                registeredBodies[body] = nil
                states[body] = nil
            end
        end
        -- Recover even if a stale weak reference still exists. The saved persistent
        -- ID, not a generic marker, is the identity authority for this addon.
        pcall(function()
            local cell = getCell()
            local list = cell ~= nil and cell:getZombieList() or nil
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local body = list:get(i)
                if persistentId(body) == savedId then
                    if restoreSecondaryMode(bridge, body) ~= nil then
                        registeredBodies[body] = true
                    end
                    break
                end
            end
        end)
    end
end

local function newControllerContext(body, mode, role)
    -- Every subsystem owns a distinct state table. Never alias Bridge's singleton
    -- task/fight/inventory/appearance state into this context.
    local combatMode = "defend"
    if role ~= "primary-readonly" then
        local bridge = rawget(_G, "Bridge")
        local savedMode = type(bridge) == "table" and type(bridge.store) == "table"
            and bridge.store.dualCompanionCombatMode or nil
        if savedMode == "defend" or savedMode == "passive" then
            combatMode = savedMode
        end
    end
    return {
        body = body,
        role = role or "secondary",
        mode = mode,
        path = { active = false, abortPending = false, lastAt = 0, goalX = nil, goalY = nil, retryAt = nil },
        combat = {
            mode = combatMode, phase = "idle", status = "idle",
            target = nil, targetKind = nil, targetId = nil,
            targetGeneration = nil, targetKey = nil, targetLeaseToken = nil,
            engageRange = 10.0, engageOwnerRange = 10.0, rank = "player",
            fatigue = 0, crowd = 0,
            cooldowns = {}, blacklist = {},
            -- A melee action reservation is actor-owned, but it is not an attack
            -- executor. Animation and damage remain disabled until their upstream
            -- singleton dependencies are ported behind isolated adapters.
            melee = {
                phase = "idle", actionToken = nil, targetId = nil,
                targetGeneration = nil, startedAt = nil,
                hitConfirmed = false, animation = nil,
                swingStartAt = nil, attackAt = nil, swingEndAt = nil,
            },
            footwork = {
                owner = nil, phase = "idle", goal = nil,
                startedAt = 0, retryAt = 0, stallAt = 0,
                escape = nil, flee = nil,
            },
            weapon = {
                assignedItemId = nil, gunItemId = nil, targetId = nil,
                aimUntil = 0, nextShotAt = 0, pendingShot = nil,
                reload = {}, magazineCare = {}, ejection = {},
            },
            lastDecisionAt = 0, lastScanAt = nil,
        },
        task = { queue = {}, active = nil, status = "idle", revision = 0 },
        inventory = { revision = 0, equipped = { primary = nil, secondary = nil, clothing = {} }, snapshotAt = 0 },
        appearance = { profileId = nil, revision = 0, dirty = false },
        traversal = { phase = "idle", kind = nil, startedAt = 0, retryAt = 0 },
        formation = { slot = "right", offsetSide = D.SLOT_SIDE, offsetBack = D.SLOT_BACK,
            separationActive = false, lastGoalX = nil, lastGoalY = nil },
        control = { owner = "dual-companion", generation = 1, action = nil, nextActionToken = 0,
            lastAction = nil },
        -- Slot-2 pose/resource ownership is isolated from the primary pose globals.
        pose = { phase = "idle", nextReservationId = 0, last = nil },
        -- Protection cadence/state belongs to this exact actor, never a shared singleton.
        protection = { ticks = 0, lastError = nil },
        lastUpdateTick = nil,
    }
end

local function state(body)
    local s = states[body]
    if s == nil then
        local data = dataOf(body)
        local bridge = rawget(_G, "Bridge")
        local isPrimary = type(bridge) == "table" and body == bridge.body
        local mode = isPrimary and (type(bridge.mode) == "string" and bridge.mode or "stock") or
            (type(bridge) == "table" and type(bridge.store) == "table"
                and bridge.store.dualCompanionMode or nil)
        if not isPrimary and mode ~= "follow" and mode ~= "wait" and mode ~= "stay" then
            mode = data ~= nil and data[MODE] or "follow"
        end
        if not isPrimary and mode ~= "follow" and mode ~= "wait" and mode ~= "stay" then mode = "follow" end
        s = newControllerContext(body, mode, isPrimary and "primary-readonly" or "secondary")
        if isPrimary then
            s.formation.slot, s.formation.offsetSide, s.formation.offsetBack = "stock", 0, 0
        else
            local formationSlot = type(bridge) == "table" and type(bridge.store) == "table"
                and bridge.store.dualCompanionFormationSlot or nil
            if formationSlot ~= "left" and formationSlot ~= "right" and formationSlot ~= "rear" then
                formationSlot = data ~= nil and data.DualCompanionFormationSlot or nil
            end
            if formationSlot == "left" then
                s.formation.slot, s.formation.offsetSide = "left", -D.SLOT_SIDE
            elseif formationSlot == "rear" then
                s.formation.slot, s.formation.offsetSide, s.formation.offsetBack = "rear", 0, D.SLOT_BACK + 0.65
            else
                s.formation.slot, s.formation.offsetSide = "right", D.SLOT_SIDE
            end
        end
        states[body] = s
    end
    return s
end

local function copyControllerSnapshot(context)
    local combat, task, inventory, appearance, traversal, formation = context.combat, context.task,
        context.inventory, context.appearance, context.traversal, context.formation
    local path = type(context.path) == "table" and context.path or {}
    local queueCount = type(task.queue) == "table" and #task.queue or 0
    local jobQueueCount = type(task.jobQueue) == "table" and #task.jobQueue or 0
    local activeJob = type(task.activeJob) == "table" and task.activeJob or nil
    local jobRevision = finiteNumber(task.jobRevision)
    local clothingCount = type(inventory.equipped.clothing) == "table" and #inventory.equipped.clothing or 0
    return {
        role = context.role,
        mode = context.mode,
        combat = {
            mode = combat.mode, phase = combat.phase, status = combat.status,
            targetId = combat.targetId,
            fatigue = combat.fatigue, crowd = combat.crowd, rank = combat.rank,
            lastDecisionAt = combat.lastDecisionAt,
            melee = type(combat.melee) == "table" and {
                phase = combat.melee.phase, actionToken = combat.melee.actionToken,
                targetId = combat.melee.targetId, targetGeneration = combat.melee.targetGeneration,
                hitConfirmed = combat.melee.hitConfirmed,
            } or nil,
        },
        task = {
            active = task.active, status = task.status, queueCount = queueCount, revision = task.revision,
            jobs = {
                status = tostring(task.jobStatus or "idle"),
                queued = jobQueueCount,
                activeId = activeJob ~= nil and activeJob.id or nil,
                activeKind = activeJob ~= nil and activeJob.kind or nil,
                revision = jobRevision ~= nil and jobRevision >= 0
                    and jobRevision == math.floor(jobRevision) and jobRevision or 0,
            },
        },
        inventory = { revision = inventory.revision, primary = inventory.equipped.primary,
            secondary = inventory.equipped.secondary, clothingCount = clothingCount, snapshotAt = inventory.snapshotAt },
        appearance = { profileId = appearance.profileId, revision = appearance.revision, dirty = appearance.dirty },
        traversal = {
            phase = traversal.phase, kind = traversal.kind,
            startedAt = traversal.startedAt, retryAt = traversal.retryAt,
            lastResult = traversal.lastResult, lastFailure = traversal.lastFailure,
        },
        movement = {
            pathActive = path.active == true,
            pathAbortPending = path.abortPending == true,
            pathRetryAt = finiteNumber(path.retryAt),
            pathGoalX = finiteNumber(path.goalX),
            pathGoalY = finiteNumber(path.goalY),
            routeStatus = tostring(path.routeStatus or (path.active == true and "moving" or "idle")),
            routeRevision = finiteNumber(path.routeRevision) or 0,
            ownerSlot = path.ownerSlot,
            ownerGeneration = finiteNumber(path.ownerGeneration),
        },
        formation = { slot = formation.slot, offsetSide = formation.offsetSide, offsetBack = formation.offsetBack,
            separationActive = formation.separationActive, lastGoalX = formation.lastGoalX, lastGoalY = formation.lastGoalY,
            lastGoalFailure = formation.lastGoalFailure },
        control = {
            owner = context.control.owner,
            generation = context.control.generation,
            hasActiveAction = type(context.control.action) == "table",
            activeActionOwner = type(context.control.action) == "table" and context.control.action.owner or nil,
            activeActionKind = type(context.control.action) == "table" and context.control.action.kind or nil,
            activeActionExpiresAt = type(context.control.action) == "table" and context.control.action.expiresAt or nil,
            lastActionStatus = type(context.control.lastAction) == "table" and context.control.lastAction.status or nil,
        },
    }
end

-- Stable slot registry and actor-context generation contract.
-- This registry is deliberately fail-closed: it never chooses the first matching
-- body when identity enumeration is incomplete or duplicated.
D.Registry = D.Registry or {}
local ActorRegistry = D.Registry
local actorGeneration = { [1] = 0, [2] = 0 }
local actorBodyBySlot = {}
local actorRecordBySlot = {}

local cancelPath
local Movement

local function clearMeleeActionState(melee)
    if type(melee) ~= "table" then return end
    melee.phase = "idle"
    melee.actionToken = nil
    melee.targetId = nil
    melee.targetGeneration = nil
    melee.startedAt = nil
    melee.hitConfirmed = false
    melee.animation = nil
    melee.swingStartAt = nil
    melee.attackAt = nil
    melee.swingEndAt = nil
end

local function clearCombatTargetState(combat, status)
    if type(combat) ~= "table" then return end
    combat.target = nil
    combat.targetKind = nil
    combat.targetId = nil
    combat.targetGeneration = nil
    combat.targetKey = nil
    combat.targetLeaseToken = nil
    combat.phase = "idle"
    combat.status = tostring(status or "idle")
    clearMeleeActionState(combat.melee)
    combat.lastDecisionAt = nowMs()
end

local function invalidateActorSlot(slot, status, reason, persistentIdValue)
    local previous = actorRecordBySlot[slot]
    if previous ~= nil and previous.status == "loaded" then
        actorGeneration[slot] = actorGeneration[slot] + 1
        local context = previous.context
        local keepClimbLease = false
        local keepTraversalKey, keepTraversalToken = nil, nil
        if type(context) == "table" then
            -- Drop actor-owned job references and release only the active job lease.
            -- The task runtime must never call cancel on a stale Java body wrapper.
            local taskRuntime = D.TaskRuntime
            if slot == 2 and type(taskRuntime) == "table"
                    and type(taskRuntime.onActorInvalidated) == "function" then
                pcall(taskRuntime.onActorInvalidated, slot, context)
            end
            local tr = context.traversal
            if type(tr) == "table" and tr.phase == "climbing" and previous.body ~= nil then
                keepTraversalKey, keepTraversalToken = tr.targetKey, tr.leaseToken
                local actionName = ""
                pcall(function() actionName = tostring(previous.body:getActionStateName()):lower() end)
                local expectedAction = tr.kind == "fence" and "climbfence" or "climbwindow"
                keepClimbLease = actionName == expectedAction
            end
            -- If identity becomes ambiguous while the actor is following a path,
            -- stop only that actor's own path when its current action is neutral.
            -- Never cancel combat, traversal, recovery, or a foreign timed action.
            local pathState = context.path
            local pathActive = type(pathState) == "table"
                and (pathState.active == true or pathState.abortPending == true)
            local pathBody = previous.body
            if type(pathState) == "table" then
                if pathActive and pathBody ~= nil and type(cancelPath) == "function" then
                    local neutral, hasSquare = false, false
                    pcall(function()
                        local action = tostring(pathBody:getActionStateName()):lower()
                        neutral = action == "idle" or action == "pathfind" or action == "walktoward"
                        hasSquare = pathBody:getCurrentSquare() ~= nil
                    end)
                    if neutral and hasSquare then
                        local cleanupOK = pcall(cancelPath, pathBody, context)
                        if not cleanupOK or pathState.abortPending == true then
                            Movement.deferAbort(pathState)
                        end
                    else
                        -- Identity invalidation cannot silently forget an engine route
                        -- merely because a foreign action currently owns the actor.
                        Movement.deferAbort(pathState)
                    end
                elseif not pathActive then
                    Movement.cleaned(pathState)
                end
            end
            local active = type(context.control) == "table" and context.control.action or nil
            if type(active) == "table" then
                context.control.lastAction = {
                    token = active.token, owner = active.owner, kind = active.kind,
                    status = "invalidated", completedAt = nowMs(),
                }
                context.control.action = nil
            end
            if type(context.combat) == "table" then
                local combat = context.combat
                local coordinator = D.WorldCoordinator
                local ownerId = type(context.identity) == "table"
                    and context.identity.persistentId ~= nil
                    and tostring(context.identity.persistentId)
                    or tostring(previous.persistentId or "")
                if combat.targetKey ~= nil and type(coordinator) == "table"
                        and type(coordinator.release) == "function" then
                    pcall(coordinator.release, combat.targetKey, ownerId,
                        "combat:target", combat.targetLeaseToken)
                end
                clearCombatTargetState(combat, "invalidated")
                if type(combat.footwork) == "table" then
                    combat.footwork.owner = nil
                    combat.footwork.phase = "idle"
                    combat.footwork.goal = nil
                    combat.footwork.escape = nil
                    combat.footwork.flee = nil
                end
                if type(combat.weapon) == "table" then combat.weapon.pendingShot = nil end
            end
            if type(context.traversal) == "table" then
                context.traversal.phase = "idle"
                context.traversal.kind = nil
                context.traversal.startedAt = 0
                context.traversal.retryAt = 0
                context.traversal.target = nil
                context.traversal.targetKey = nil
                context.traversal.objectId = nil
                context.traversal.resourceKind = nil
                context.traversal.targetX, context.traversal.targetY, context.traversal.targetZ = nil, nil, nil
                context.traversal.ownerId = nil
                context.traversal.taskId = nil
                context.traversal.actionToken = nil
                context.traversal.leaseToken = nil
                context.traversal.generation = nil
                context.traversal.climbStartedAt = nil
                context.traversal.sawClimbState = nil
                context.traversal.startX, context.traversal.startY, context.traversal.startZ = nil, nil, nil
                context.traversal.startSquareX, context.traversal.startSquareY, context.traversal.startSquareZ = nil, nil, nil
            end
            if type(context.task) == "table" then
                context.task.active = nil
                context.task.status = type(context.task.queue) == "table" and #context.task.queue > 0
                    and "paused" or "idle"
            end
        end
        if slot == 2 and previous.persistentId ~= nil then
            local coordinator = D.WorldCoordinator
            if type(coordinator) == "table" then
                local ownerId = tostring(previous.persistentId)
                if keepClimbLease and type(coordinator.releaseOwnerExcept) == "function" then
                    pcall(coordinator.releaseOwnerExcept, ownerId,
                        keepTraversalKey, keepTraversalToken)
                elseif type(coordinator.releaseOwner) == "function" then
                    pcall(coordinator.releaseOwner, ownerId)
                end
            end
        end
    end
    actorBodyBySlot[slot] = nil
    local record = {
        slot = slot,
        persistentId = persistentIdValue,
        status = status,
        reason = reason,
        generation = actorGeneration[slot],
        body = nil,
        context = nil,
    }
    actorRecordBySlot[slot] = record
    return record
end

local function samePersistentId(a, b)
    return a ~= nil and b ~= nil and tostring(a) == tostring(b)
end

local function safePersistentId(body)
    if body == nil then return false, nil end
    local ok, id = pcall(function() return body:getPersistentOutfitID() end)
    if not ok or id == nil or id == 0 then return false, nil end
    return true, id
end

local function expectedSlotIdentity(bridge, slot)
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return false, nil, "persistent store unavailable"
    end
    if slot == 2 then
        local id = bridge.store.dualCompanionBodyId
        if id == nil or id == 0 then return true, nil, "slot is not configured" end
        return true, id, nil
    end
    local id = bridge.store.bodyId
    if id == nil or id == 0 then
        local ok, liveId = safePersistentId(bridge.body)
        if not ok then return false, nil, "primary persistent identity unavailable" end
        id = liveId
    end
    return true, id, nil
end

local function enumerateCompanionBodies(bridge)
    local registry = rawget(_G, "BridgeCompanion")
    if type(registry) ~= "table" or type(registry.bodies) ~= "function" then
        return false, nil, "Stay With Me body registry unavailable"
    end
    local ok, bodies = pcall(registry.bodies)
    if not ok or type(bodies) ~= "table" then
        return false, nil, "Stay With Me body registry unreadable"
    end
    local out, seen = {}, {}
    local function add(body)
        if body ~= nil and not seen[body] then
            seen[body] = true
            out[#out + 1] = body
        end
    end
    -- Include the current primary explicitly. The companion registry may rebuild
    -- its list during a chunk transition; this does not establish secondary identity.
    add(bridge.body)
    local okList = pcall(function()
        for _, body in pairs(bodies) do add(body) end
    end)
    if not okList then return false, nil, "Stay With Me body list iteration failed" end
    return true, out, nil
end

function ActorRegistry.resolve(slot)
    if slot ~= 1 and slot ~= 2 then return nil, "invalid slot" end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return invalidateActorSlot(slot, "unreadable", "Stay With Me store unavailable"), "unreadable"
    end
    local identityOK, expectedId, identityError = expectedSlotIdentity(bridge, slot)
    if not identityOK then
        return invalidateActorSlot(slot, "unreadable", identityError), "unreadable"
    end
    if expectedId == nil then
        return invalidateActorSlot(slot, "unconfigured", identityError or "slot not configured"), "unconfigured"
    end

    local listOK, bodies, listError = enumerateCompanionBodies(bridge)
    if not listOK then
        return invalidateActorSlot(slot, "unreadable", listError, expectedId), "unreadable"
    end

    local matches, identityReadFailed = {}, false
    for i = 1, #bodies do
        local candidate = bodies[i]
        local idOK, candidateId = safePersistentId(candidate)
        if not idOK then
            -- An unreadable body means uniqueness cannot be proven. Do not select
            -- another candidate and risk controlling the wrong NPC.
            identityReadFailed = true
        elseif samePersistentId(candidateId, expectedId) then
            -- Count every matching identity, including a match in the wrong slot.
            -- A primary/secondary collision is ambiguous, never silently ignored.
            matches[#matches + 1] = candidate
        end
    end
    if identityReadFailed then
        return invalidateActorSlot(slot, "unreadable",
            "one or more registered companion identities could not be read; uniqueness is unproven", expectedId),
            "unreadable"
    end
    if #matches > 1 then
        return invalidateActorSlot(slot, "ambiguous", "duplicate persistent companion identity", expectedId),
            "ambiguous"
    end
    if #matches == 0 then
        return invalidateActorSlot(slot, "saved-unloaded", "saved companion is not present in the loaded registry", expectedId),
            "saved-unloaded"
    end

    local body = matches[1]
    if (slot == 1 and body ~= bridge.body) or (slot == 2 and body == bridge.body) then
        return invalidateActorSlot(slot, "ambiguous",
            "persistent identity resolves to a body owned by the other slot", expectedId), "ambiguous"
    end
    local deadOK, dead = pcall(function() return body:isDead() end)
    if not deadOK or dead == nil then
        return invalidateActorSlot(slot, "unreadable", "companion death state unreadable", expectedId), "unreadable"
    end
    if dead == true then
        local deadSquareOK, deadSquare = pcall(function() return body:getCurrentSquare() end)
        if deadSquareOK and deadSquare ~= nil then
            return invalidateActorSlot(slot, "dead-confirmed",
                "exact persistent identity is dead in a loaded square", expectedId), "dead-confirmed"
        end
        -- A stale wrapper from an unloaded chunk can report dead. Without a loaded
        -- square this is not proof of death and must not clear or replace the slot.
        return invalidateActorSlot(slot, "saved-unloaded",
            "stale wrapper reports dead but has no loaded square; death is unconfirmed", expectedId),
            "saved-unloaded"
    end
    local squareOK, square = pcall(function() return body:getCurrentSquare() end)
    if not squareOK or square == nil then
        return invalidateActorSlot(slot, "unreadable", "live body has no verifiable loaded square", expectedId),
            "unreadable"
    end

    local priorBody = actorBodyBySlot[slot]
    if priorBody ~= body then
        actorGeneration[slot] = actorGeneration[slot] + 1
        actorBodyBySlot[slot] = body
    end
    local context = state(body)
    if type(context) ~= "table"
            or (context.identity ~= nil and type(context.identity) ~= "table")
            or type(context.control) ~= "table" then
        -- A corrupt actor control table cannot be repaired in place: doing so
        -- could silently forget an active action token. Invalidate the generation,
        -- release only this actor's owned resources, and rebuild a fresh context
        -- on the next exact-identity resolution.
        local invalidRecord = invalidateActorSlot(slot, "unreadable",
            "actor identity or control context is corrupt", expectedId)
        states[body] = nil
        return invalidRecord, "unreadable"
    end
    context.identity = context.identity or {}
    context.identity.slot = slot
    context.identity.persistentId = expectedId
    context.identity.generation = actorGeneration[slot]
    context.control.generation = actorGeneration[slot]
    local record = {
        slot = slot,
        persistentId = expectedId,
        status = "loaded",
        reason = nil,
        generation = actorGeneration[slot],
        body = body,
    }
    actorRecordBySlot[slot] = {
        slot = slot, persistentId = expectedId, status = "loaded", reason = nil,
        generation = actorGeneration[slot], body = body, context = context,
    }
    return record, "loaded"
end

local function validGeneration(value)
    return type(value) == "number" and value >= 1 and value == math.floor(value)
end

function ActorRegistry.getContext(slot, expectedPersistentId, expectedGeneration)
    if slot ~= 2 then return nil, "only addon-owned slot 2 exposes a mutable actor context" end
    if expectedPersistentId == nil or not validGeneration(expectedGeneration) then
        return nil, "persistent identity and positive generation are required"
    end
    local record, status = ActorRegistry.resolve(slot)
    if record == nil or status ~= "loaded" then
        return nil, status or "unavailable"
    end
    local internal = actorRecordBySlot[slot]
    if internal == nil or internal.context == nil then return nil, "actor context unavailable" end
    if expectedPersistentId ~= nil and not samePersistentId(record.persistentId, expectedPersistentId) then
        return nil, "identity changed"
    end
    if expectedGeneration ~= nil and record.generation ~= expectedGeneration then
        return nil, "generation changed"
    end
    return internal.context, record.generation, record.persistentId
end

function ActorRegistry.isCurrent(slot, persistentIdValue, generation, body)
    if slot ~= 2 or persistentIdValue == nil or not validGeneration(generation) or body == nil then
        return false
    end
    local record, status = ActorRegistry.resolve(slot)
    return status == "loaded" and samePersistentId(record.persistentId, persistentIdValue)
        and record.generation == generation and record.body == body
end

local function validActionField(value)
    return type(value) == "string" and #value > 0 and #value <= 64
        and value:match("^[%w_:%-%.]+$") ~= nil
end

local function actionTTL(value)
    local ttl = tonumber(value) or 10000
    if ttl ~= ttl or ttl < 250 or ttl > 60000 then return nil end
    return math.floor(ttl)
end

-- Action ownership is a safety lock, so unlike cosmetic/controller diagnostics
-- it must never invent time when both monotonic engine clocks are unavailable.
local function actionNowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        local timestamp = ok and type(value) == "number" and finiteNumber(value) or nil
        if timestamp ~= nil and timestamp >= 0 then return timestamp end
    end
    local bridge = rawget(_G, "Bridge")
    local tick = type(bridge) == "table" and type(bridge.tick) == "number"
        and finiteNumber(bridge.tick) or nil
    if tick ~= nil and tick >= 0 then
        local timestamp = finiteNumber(tick * 16)
        if timestamp ~= nil then return timestamp end
    end
    return nil
end

local function validActionCounter(value)
    return type(value) == "number" and finiteNumber(value) ~= nil
        and value >= 0 and value == math.floor(value) and value <= 9007199254740000
end

function ActorRegistry.beginAction(slot, expectedPersistentId, expectedGeneration, owner, kind, ttlMs)
    if slot ~= 2 then return false, "only addon-owned slot 2 accepts controller actions" end
    if expectedPersistentId == nil or not validGeneration(expectedGeneration) then
        return false, "persistent identity and positive generation are required"
    end
    if not validActionField(owner) or not validActionField(kind) then
        return false, "invalid action owner or kind"
    end
    local ttl = actionTTL(ttlMs)
    if ttl == nil then return false, "action timeout must be between 250 and 60000 ms" end
    local context, generation, persistentIdValue = ActorRegistry.getContext(
        slot, expectedPersistentId, expectedGeneration)
    if context == nil then return false, generation or "actor unavailable" end
    if type(context.control) ~= "table" then
        return false, "actor action context unavailable"
    end
    local now = actionNowMs()
    if now == nil then return false, "monotonic clock unavailable" end
    local expiresAt = finiteNumber(now + ttl)
    if expiresAt == nil or expiresAt <= now then
        return false, "action deadline outside monotonic clock range"
    end
    local active = context.control.action
    if type(active) == "table" then
        local activeExpiry = type(active.expiresAt) == "number"
            and finiteNumber(active.expiresAt) or nil
        if activeExpiry == nil or activeExpiry > now then
            return false, "actor already owns an active action"
        end
        context.control.lastAction = {
            token = active.token, owner = active.owner, kind = active.kind,
            status = "expired", completedAt = now,
        }
        context.control.action = nil
    end
    local counter = context.control.nextActionToken
    if not validActionCounter(counter) then
        return false, "action token counter is corrupt"
    end
    if counter >= 9007199254740000 - 1 then
        return false, "action token space exhausted"
    end
    context.control.nextActionToken = counter + 1
    local token = tostring(persistentIdValue) .. ":" .. tostring(generation) .. ":"
        .. tostring(context.control.nextActionToken)
    context.control.action = {
        token = token,
        owner = owner,
        kind = kind,
        generation = generation,
        startedAt = now,
        expiresAt = expiresAt,
    }
    return true, token, { owner = owner, kind = kind, expiresAt = expiresAt }
end

function ActorRegistry.validateAction(slot, expectedPersistentId, expectedGeneration, token, owner)
    if slot ~= 2 or type(token) ~= "string" or token == "" then return false, "invalid action token" end
    if expectedPersistentId == nil or not validGeneration(expectedGeneration) then
        return false, "persistent identity and positive generation are required"
    end
    if not validActionField(owner) then return false, "action owner is required" end
    local context = ActorRegistry.getContext(slot, expectedPersistentId, expectedGeneration)
    if context == nil then return false, "actor identity or generation is no longer current" end
    if type(context.control) ~= "table" then return false, "actor action context unavailable" end
    local active = context.control.action
    if type(active) ~= "table" or active.token ~= token
        or (owner ~= nil and active.owner ~= owner) then
        return false, "action ownership mismatch"
    end
    local now = actionNowMs()
    if now == nil then return false, "monotonic clock unavailable" end
    local expiresAt = type(active.expiresAt) == "number"
        and finiteNumber(active.expiresAt) or nil
    if expiresAt == nil or expiresAt <= now then
        context.control.lastAction = {
            token = active.token, owner = active.owner, kind = active.kind,
            status = "expired", completedAt = now,
        }
        context.control.action = nil
        return false, "action expired"
    end
    if active.generation ~= expectedGeneration then return false, "action generation mismatch" end
    return true, active
end

function ActorRegistry.renewAction(slot, expectedPersistentId, expectedGeneration, token, owner, ttlMs)
    local ttl = actionTTL(ttlMs)
    if ttl == nil then return false, "action timeout must be between 250 and 60000 ms" end
    local validAction, active = ActorRegistry.validateAction(
        slot, expectedPersistentId, expectedGeneration, token, owner)
    if not validAction then return false, active end
    local now = actionNowMs()
    if now == nil then return false, "monotonic clock unavailable" end
    local expiresAt = finiteNumber(now + ttl)
    if expiresAt == nil or expiresAt <= now then
        return false, "action deadline outside monotonic clock range"
    end
    active.expiresAt = expiresAt
    return true, active.expiresAt
end

local function closeAction(slot, expectedPersistentId, expectedGeneration, token, owner, result)
    if result ~= "completed" and result ~= "cancelled" and result ~= "failed" then
        return false, "invalid action result"
    end
    local validAction, activeOrReason = ActorRegistry.validateAction(
        slot, expectedPersistentId, expectedGeneration, token, owner)
    if not validAction then return false, activeOrReason end
    local context = ActorRegistry.getContext(slot, expectedPersistentId, expectedGeneration)
    if context == nil or type(context.control) ~= "table"
            or context.control.action ~= activeOrReason then
        return false, "action changed during completion"
    end
    context.control.lastAction = {
        token = activeOrReason.token,
        owner = activeOrReason.owner,
        kind = activeOrReason.kind,
        status = result,
        completedAt = actionNowMs(),
    }
    context.control.action = nil
    return true
end

function ActorRegistry.finishAction(slot, expectedPersistentId, expectedGeneration, token, owner)
    return closeAction(slot, expectedPersistentId, expectedGeneration, token, owner, "completed")
end

function ActorRegistry.cancelAction(slot, expectedPersistentId, expectedGeneration, token, owner)
    return closeAction(slot, expectedPersistentId, expectedGeneration, token, owner, "cancelled")
end

function ActorRegistry.snapshot(slot)
    local record, status = ActorRegistry.resolve(slot)
    if record == nil then return nil, status end
    return {
        slot = record.slot,
        persistentId = record.persistentId,
        status = record.status,
        reason = record.reason,
        generation = record.generation,
    }, status
end

function ActorRegistry.invalidate(slot, expectedPersistentId, expectedGeneration)
    if slot ~= 1 and slot ~= 2 then return false, "invalid slot" end
    local current = actorRecordBySlot[slot]
    if current ~= nil then
        if expectedPersistentId ~= nil and not samePersistentId(current.persistentId, expectedPersistentId) then
            return false, "identity mismatch"
        end
        if expectedGeneration ~= nil and current.generation ~= expectedGeneration then
            return false, "generation mismatch"
        end
    end
    invalidateActorSlot(slot, "saved-unloaded", "actor context explicitly invalidated",
        current ~= nil and current.persistentId or expectedPersistentId)
    return true
end

function D.getControllerState(slot)
    local record, status = ActorRegistry.resolve(slot)
    if record == nil or status ~= "loaded" then
        local reason = record ~= nil and record.reason or status
        return nil, tostring(status or "unavailable") .. ": " .. tostring(reason or "actor unavailable")
    end
    local internal = actorRecordBySlot[slot]
    if internal == nil or internal.context == nil then
        return nil, "actor context unavailable"
    end
    -- Return a defensive diagnostic copy only. Mutable actor contexts are
    -- available to addon controllers through Registry.getContext for slot 2.
    local snapshotOK, snapshot = pcall(copyControllerSnapshot, internal.context)
    if not snapshotOK then
        return nil, "actor diagnostic snapshot failed: " .. tostring(snapshot)
    end
    return snapshot
end

-- Actor-owned route state contract. Engine PathFindBehavior2 calls remain in this
-- controller file, but every route is bound to one immutable actor identity and
-- all request/retry/result transitions go through this small state machine.
D.MovementController = D.MovementController or {}
Movement = D.MovementController
Movement.VERSION = 1

local function movementFinite(value)
    if type(value) ~= "number" then return nil end
    return finiteNumber(value)
end

local function movementRevision(path)
    local value = movementFinite(path.routeRevision)
    if value == nil or value < 0 or value ~= math.floor(value) or value >= 9007199254740991 then
        return 1
    end
    return value + 1
end

local function movementOwnerValid(owner)
    if type(owner) ~= "table" or owner.slot ~= 2 then return false end
    local id = owner.persistentId
    local idOK = (type(id) == "string" and id ~= "")
        or (type(id) == "number" and movementFinite(id) ~= nil)
    local generation = movementFinite(owner.generation)
    return idOK and generation ~= nil and generation >= 0
        and generation == math.floor(generation)
end

function Movement.bind(path, owner)
    if type(path) ~= "table" or not movementOwnerValid(owner) then
        return false, "invalid actor route identity"
    end
    local previousId, previousGeneration = path.ownerPersistentId, path.ownerGeneration
    if previousId ~= nil or previousGeneration ~= nil then
        if previousId ~= owner.persistentId or previousGeneration ~= owner.generation
                or path.ownerSlot ~= owner.slot then
            -- A new generation may inherit the same Lua context after an
            -- ambiguity/chunk transition. Rebind only after the old engine route
            -- is proven inactive and all deferred cleanup has completed.
            local routeQuiescent = path.routeStatus == "idle"
                or path.routeStatus == "arrived" or path.routeStatus == "retry"
            if path.active ~= true and path.abortPending ~= true and routeQuiescent then
                path.ownerSlot = owner.slot
                path.ownerPersistentId = owner.persistentId
                path.ownerGeneration = owner.generation
                path.goalX, path.goalY, path.goalZ = nil, nil, nil
                path.retryAt = nil
                path.routeStatus = "idle"
                path.routeRevision = movementRevision(path)
                return true
            end
            path.active = false
            path.abortPending = true
            path.routeStatus = "identity-mismatch"
            return false, "route belongs to a different actor generation"
        end
    else
        path.ownerSlot = owner.slot
        path.ownerPersistentId = owner.persistentId
        path.ownerGeneration = owner.generation
        path.routeStatus = path.active == true and "moving" or "idle"
        path.routeRevision = 0
    end
    return true
end

local function movementBound(path)
    if type(path) ~= "table" or path.ownerSlot ~= 2 then return false end
    local id = path.ownerPersistentId
    local idOK = (type(id) == "string" and id ~= "")
        or (type(id) == "number" and movementFinite(id) ~= nil)
    local generation = movementFinite(path.ownerGeneration)
    return idOK and generation ~= nil and generation >= 0
        and generation == math.floor(generation)
end

function Movement.owns(path, owner)
    return movementBound(path) and movementOwnerValid(owner)
        and path.ownerSlot == owner.slot
        and path.ownerPersistentId == owner.persistentId
        and path.ownerGeneration == owner.generation
end

function Movement.setGoal(path, gx, gy, gz)
    if not movementBound(path) or path.abortPending == true then return false end
    gx, gy, gz = movementFinite(gx), movementFinite(gy), movementFinite(gz)
    -- PathFindBehavior2 destinations must identify one exact integer floor.
    -- Fractional/NaN floors can otherwise survive as a seemingly valid route
    -- and fail later inside the engine path update.
    if gx == nil or gy == nil or gz == nil or gz ~= math.floor(gz) then return false end
    path.goalX, path.goalY, path.goalZ = gx, gy, gz
    return true
end

function Movement.shouldRepath(path, gx, gy, now)
    if type(path) ~= "table" then return false end
    now = movementFinite(now)
    gx, gy = movementFinite(gx), movementFinite(gy)
    if now == nil or gx == nil or gy == nil then return false end
    local lastAt = movementFinite(path.lastAt)
    if path.active ~= true or path.goalX == nil or path.goalY == nil or lastAt == nil then
        return true
    end
    local oldX, oldY = movementFinite(path.goalX), movementFinite(path.goalY)
    if oldX == nil or oldY == nil then return true end
    return distance(gx, gy, oldX, oldY) >= D.REPATH_DISTANCE
        or now < lastAt or now - lastAt >= D.REPATH_MS
end

function Movement.requested(path, now)
    if not movementBound(path) or path.abortPending == true then return false end
    now = movementFinite(now)
    if now == nil then return false end
    -- Never mark an engine route active unless a complete, validated destination
    -- was committed first. This catches context corruption between setGoal()
    -- and requested(), before callers publish bPathfind=true.
    local gx, gy, gz = movementFinite(path.goalX), movementFinite(path.goalY), movementFinite(path.goalZ)
    if gx == nil or gy == nil or gz == nil or gz ~= math.floor(gz) then return false end
    path.active = true
    path.abortPending = false
    path.lastAt = now
    path.retryAt = nil
    path.routeStatus = "moving"
    path.routeRevision = movementRevision(path)
    return true
end

function Movement.retry(path, now, delay, reason)
    if not movementBound(path) then return false end
    now, delay = movementFinite(now), movementFinite(delay)
    if now == nil or delay == nil or delay < 0 then return false end
    path.active = false
    local deadline = now + delay
    if movementFinite(deadline) == nil or deadline <= now then
        -- IEEE-754 precision can make a positive delay unrepresentable at an
        -- enormous timestamp. Block automatic retries instead of hot-looping.
        path.retryAt = math.huge
        path.routeStatus = path.abortPending == true and "aborting" or "clock-unrepresentable"
        path.lastFailure = "retry deadline cannot advance the monotonic clock"
        path.routeRevision = movementRevision(path)
        return false
    end
    path.retryAt = deadline
    path.routeStatus = path.abortPending == true and "aborting" or "retry"
    path.lastFailure = tostring(reason or "path operation failed")
    path.routeRevision = movementRevision(path)
    return true
end

function Movement.deferAbort(path)
    if type(path) ~= "table" then return false end
    path.active = false
    path.abortPending = true
    path.goalX, path.goalY, path.goalZ = nil, nil, nil
    path.retryAt = nil
    path.routeStatus = "aborting"
    path.routeRevision = movementRevision(path)
    return true
end

function Movement.cleaned(path)
    if type(path) ~= "table" then return false end
    path.active = false
    path.abortPending = false
    path.goalX, path.goalY, path.goalZ = nil, nil, nil
    path.retryAt = nil
    path.approachOwnerToken = nil
    path.routeStatus = "idle"
    path.routeRevision = movementRevision(path)
    return true
end

function Movement.completed(path, now, delay)
    if not movementBound(path) or path.active ~= true or path.abortPending == true then return false end
    now, delay = movementFinite(now), movementFinite(delay)
    if now == nil or delay == nil or delay < 0 then return false end
    local deadline = now + delay
    path.active = false
    path.abortPending = false
    if movementFinite(deadline) == nil or deadline <= now then
        path.retryAt = math.huge
        path.routeStatus = "clock-unrepresentable"
        path.lastFailure = "arrival retry deadline cannot advance the monotonic clock"
    else
        path.retryAt = deadline
        path.routeStatus = "arrived"
    end
    path.routeRevision = movementRevision(path)
    return true
end

cancelPath = function(body, s, force)
    if not s.path.active and force ~= true then return end

    -- A failed path request/update can leave PathFindBehavior2 partially active.
    -- Force cleanup is allowed only while the actor is in a neutral/path locomotion
    -- state; never cancel an unrelated timed action or a foreign mod's animation.
    local canReset = true
    if force == true then
        local action = nil
        local actionOK = pcall(function()
            action = tostring(body:getActionStateName()):lower()
        end)
        canReset = actionOK and (action == "idle" or action == "pathfind" or action == "walktoward")
    end
    if canReset then
        -- Cleanup steps are independent best-effort operations. In particular,
        -- a throwing cancel() must not prevent reset(), setPath2(nil), or clearing
        -- locomotion flags. We still retain abortPending unless every required
        -- operation succeeds, because partial cleanup is not proof of a stopped path.
        local failures = {}
        local function attemptCleanupStep(label, callback)
            local stepOK, stepError = pcall(callback)
            if not stepOK then
                failures[#failures + 1] = label .. ": " .. tostring(stepError)
            end
        end
        local pf = nil
        attemptCleanupStep("getPathFindBehavior2", function()
            pf = body:getPathFindBehavior2()
        end)
        if pf ~= nil then
            attemptCleanupStep("PathFindBehavior2.cancel", function() pf:cancel() end)
            attemptCleanupStep("PathFindBehavior2.reset", function() pf:reset() end)
        end
        attemptCleanupStep("setPath2", function() body:setPath2(nil) end)
        attemptCleanupStep("bPathfind=false", function() body:setVariable("bPathfind", false) end)
        attemptCleanupStep("bMoving=false", function() body:setVariable("bMoving", false) end)
        local cleanupOK = #failures == 0
        local cleanupError = table.concat(failures, " | ")
        if cleanupOK then
            Movement.cleaned(s.path)
        else
            -- A failed cancel/reset/path detach/flag write is not proof that the
            -- engine path stopped. Retry the complete idempotent cleanup later.
            Movement.deferAbort(s.path)
            if D.lastPathAbortError ~= cleanupError then
                D.lastPathAbortError = cleanupError
                print("[DualCompanion] secondary path cleanup error: " .. cleanupError)
            end
        end
    else
        -- Keep a deferred cleanup marker. updateSecondary retries it only after
        -- busy() confirms the actor has yielded its current action.
        Movement.deferAbort(s.path)
    end
end

local function retryPendingPathAbort(body, s)
    if type(s) ~= "table" or type(s.path) ~= "table" then return false end
    if s.path.abortPending ~= true then return true end
    local retryAt = s.path.retryAt
    local cleanupOK, cleanupError = pcall(cancelPath, body, s, true)
    if not cleanupOK then
        Movement.deferAbort(s.path)
        if D.lastPathAbortError ~= tostring(cleanupError) then
            D.lastPathAbortError = tostring(cleanupError)
            print("[DualCompanion] deferred path cleanup error: " .. tostring(cleanupError))
        end
    end
    -- cancelPath clears transient route state. Preserve the exact failure
    -- backoff across both successful and failed cleanup attempts.
    s.path.retryAt = retryAt
    return cleanupOK and s.path.abortPending ~= true
end

local function busy(body)
    local action = nil
    local actionOK = pcall(function() action = tostring(body:getActionStateName()):lower() end)
    -- Only take control while the NPC is in a neutral or path-follow locomotion
    -- state. This deliberately yields to climbing, door/window, combat, hit,
    -- recovery, sitting, vehicle, and unknown action states instead of replacing
    -- their animation/state machine with a path request.
    if not actionOK or action == nil or action == "" then return true end
    if action ~= "idle" and action ~= "pathfind" and action ~= "walktoward" then return true end

    local vehicleOK, vehicle = pcall(function() return body:getVehicle() end)
    if not vehicleOK or vehicle ~= nil then return true end
    local sleepOK, asleep = pcall(function() return body:isAsleep() end)
    if not sleepOK or asleep == true then return true end
    return false
end

-- Companion 2 traversal adapter. It owns only its actor context and never
-- calls BridgeMove/BridgeRoute/BridgeLadder singleton state.
D.Traversal = D.Traversal or {}
local Traversal = D.Traversal
Traversal.VERSION = 1
Traversal.ACTION_DELAY_MS = 250
Traversal.LEASE_MS = 6000
Traversal.RETRY_MS = 1500

local function traversalNeutral(body)
    local action = nil
    local ok = pcall(function() action = tostring(body:getActionStateName()):lower() end)
    if not ok or action == nil then return false end
    if action ~= "idle" and action ~= "pathfind" and action ~= "walktoward" then return false end
    local vehicleOK, vehicle = pcall(function() return body:getVehicle() end)
    if not vehicleOK or vehicle ~= nil then return false end
    local sleepOK, asleep = pcall(function() return body:isAsleep() end)
    return sleepOK and asleep ~= true
end

local function traversalObjectSquare(object)
    local square = nil
    local ok = pcall(function() square = object:getSquare() end)
    if not ok or square == nil then return nil end
    local x, y, z = nil, nil, nil
    local coordsOK = pcall(function() x, y, z = square:getX(), square:getY(), square:getZ() end)
    if not coordsOK or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return nil end
    return square, x, y, z
end

local function traversalObjectId(kind, object)
    local key = nil
    local doors = rawget(_G, "BridgeDoors")
    if type(doors) == "table" and type(doors.key) == "function" then
        pcall(function() key = doors.key(object) end)
    end
    if key == nil or key == "?" or key == "" then
        pcall(function()
            local index = object:getObjectIndex()
            if type(index) == "number" and index >= 0 then key = kind .. "-index-" .. tostring(index) end
        end)
    end
    if key == nil or key == "?" or key == "" then return nil end
    return tostring(key)
end

local function traversalPrimaryConflict(kind, object, x, y, z)
    local move = rawget(_G, "BridgeMove")
    if type(move) ~= "table" then return false end
    if kind == "door" and type(move.doorAct) == "table" and move.doorAct.door == object then
        return true
    end
    if (kind == "window" or kind == "window_climb") and type(move.window) == "table" then
        local w = move.window
        if w.x == x and w.y == y and w.z == z then return true end
    end
    if type(move.pendingClimb) == "table" and move.pendingClimb.object == object then return true end
    return false
end

local function traversalReleaseLease(tr)
    local coordinator = D.WorldCoordinator
    if type(coordinator) == "table" and type(coordinator.release) == "function"
            and tr.targetKey ~= nil and tr.ownerId ~= nil and tr.taskId ~= nil then
        pcall(coordinator.release, tr.targetKey, tr.ownerId, tr.taskId, tr.leaseToken)
    end
end

local function traversalClear(context, result, retryMs, releaseAction, keepLease)
    local tr = context.traversal
    if type(tr) ~= "table" then return end
    local identity = context.identity or {}
    local active = context.control ~= nil and context.control.action or nil
    if releaseAction ~= false and type(active) == "table" and active.token == tr.actionToken then
        if result == "completed" then
            pcall(ActorRegistry.finishAction, 2, identity.persistentId, identity.generation,
                tr.actionToken, tr.taskId)
        else
            pcall(ActorRegistry.cancelAction, 2, identity.persistentId, identity.generation,
                tr.actionToken, tr.taskId)
        end
    end
    if keepLease ~= true then traversalReleaseLease(tr) end
    tr.phase = "idle"
    tr.kind = nil
    tr.startedAt = 0
    tr.retryAt = retryMs ~= nil and (nowMs() + retryMs) or 0
    tr.targetKey = nil
    tr.target = nil
    tr.objectId = nil
    tr.resourceKind = nil
    tr.targetX, tr.targetY, tr.targetZ = nil, nil, nil
    tr.ownerId = nil
    tr.taskId = nil
    tr.leaseToken = nil
    tr.actionToken = nil
    tr.generation = nil
    tr.climbStartedAt = nil
    tr.sawClimbState = nil
    tr.startX, tr.startY, tr.startZ = nil, nil, nil
    tr.startSquareX, tr.startSquareY, tr.startSquareZ = nil, nil, nil
    tr.lastResult = result
    if result == "completed" then tr.lastFailure = nil end
end

local function traversalDoorOpen(body, door)
    local open = false
    local stateOK = pcall(function() open = door:IsOpen() == true end)
    if not stateOK then return false, "door state unreadable" end
    if open then return true end

    local barricaded, obstructed, destroyed = false, false, false
    local checkOK = pcall(function()
        barricaded = door:isBarricaded() == true
        obstructed = door:isObstructed() == true
        if type(door.isDestroyed) == "function" then destroyed = door:isDestroyed() == true end
    end)
    if not checkOK then return false, "door obstruction state unreadable" end
    if destroyed then return false, "door destroyed" end
    if barricaded then return false, "door barricaded" end
    if obstructed then return false, "door obstructed" end

    if type(door.getProperties) ~= "function" or type(door.hasModData) ~= "function"
            or type(door.getModData) ~= "function" then
        return false, "door lock metadata API unavailable"
    end
    local forceLocked, customLocked = false, false
    local propertiesOK = pcall(function()
        local properties = door:getProperties()
        if properties ~= nil then
            if type(properties.has) ~= "function" then error("door properties.has unavailable") end
            forceLocked = properties:has("forceLocked") == true
        end
    end)
    local modDataOK = pcall(function()
        local modData = door:hasModData() and door:getModData() or nil
        customLocked = modData ~= nil and modData.CustomLock == true
    end)
    if not propertiesOK or not modDataOK then return false, "door lock metadata unreadable" end
    if forceLocked or customLocked then
        return false, forceLocked and "door force-locked" or "door custom-locked"
    end

    local doors = rawget(_G, "BridgeDoors")
    if type(doors) ~= "table" or type(doors.isLockedAny) ~= "function" then
        return false, "door lock adapter unavailable"
    end
    local locked, hasKey = false, false
    local lockOK
    lockOK, locked = pcall(doors.isLockedAny, door)
    if not lockOK or type(locked) ~= "boolean" then return false, "door lock state unreadable" end
    if locked then
        if type(doors.hasKey) ~= "function" then return false, "companion key adapter unavailable" end
        local keyOK
        keyOK, hasKey = pcall(doors.hasKey, door, body, true)
        if not keyOK or type(hasKey) ~= "boolean" then return false, "companion key inventory unreadable" end
    end
    local inRoom = false
    pcall(function()
        local square = body:getCurrentSquare()
        inRoom = square ~= nil and square:getRoom() ~= nil
    end)
    if locked and not inRoom and not hasKey then return false, "door locked; companion has no key" end
    if locked and hasKey and type(doors.unlock) == "function" then
        local unlockOK, unlocked = pcall(doors.unlock, door)
        if not unlockOK or unlocked ~= true then return false, "key unlock failed" end

        -- A successful adapter return only proves that its call completed; it
        -- does not prove the engine cleared every lock bit. Never fall through
        -- to ToggleDoorSilent while a keyed door still reports locked.
        local stillLocked = true
        local lockVerifyOK = pcall(function()
            stillLocked = doors.isLockedAny(door)
        end)
        if not lockVerifyOK or type(stillLocked) ~= "boolean" then
            return false, "door lock state unreadable after key unlock"
        end
        if stillLocked then return false, "door remained locked after key unlock" end
    end

    if IsoDoor == nil or type(IsoDoor.getDoubleDoorIndex) ~= "function"
            or type(IsoDoor.getGarageDoorIndex) ~= "function" then
        return false, "door-kind adapter unavailable"
    end
    local doubleIndex, garageIndex = -1, -1
    local kindOK = pcall(function()
        doubleIndex = IsoDoor.getDoubleDoorIndex(door)
        garageIndex = IsoDoor.getGarageDoorIndex(door)
    end)
    if not kindOK or type(doubleIndex) ~= "number" or type(garageIndex) ~= "number" then
        return false, "door kind unreadable"
    end
    if garageIndex ~= nil and garageIndex ~= -1 then
        -- Garage opening requires a vehicle-clearance scan. Do not risk closing
        -- or opening onto a vehicle until that adapter is implemented.
        return false, "garage door requires vehicle-clearance adapter"
    end
    if doubleIndex ~= nil and doubleIndex ~= -1 then
        local blocked = true
        local checkDoubleOK = pcall(function() blocked = IsoDoor.isDoubleDoorObstructed(door) == true end)
        if not checkDoubleOK or blocked then return false, "double door obstructed or unreadable" end
        local toggleOK = pcall(function() IsoDoor.toggleDoubleDoor(door, true) end)
        if not toggleOK then return false, "double door toggle failed" end
    else
        pcall(function() door:ToggleDoor(body) end)
        local nowOpen, stateReadOK = false, false
        stateReadOK = pcall(function() nowOpen = door:IsOpen() == true end)
        if not stateReadOK then return false, "door state unreadable after interaction" end
        if not nowOpen then
            -- Use the engine's silent state transition only after lock and
            -- obstruction checks have passed; never toggle twice on an unreadable
            -- post-action state.
            local fallbackOK = pcall(function() door:ToggleDoorSilent() end)
            if not fallbackOK then return false, "door toggle failed" end
            pcall(function() door:DirtySlice() end)
            if IsoGridSquare ~= nil then pcall(function() IsoGridSquare.RecalcLightTime = -1.0 end) end
            local square = nil
            pcall(function() square = door:getSquare() end)
            if square ~= nil then
                pcall(function() square:InvalidateSpecialObjectPaths() end)
                pcall(function() square:RecalcProperties() end)
            end
            local syncOK = pcall(function() door:syncIsoObject(false, 1, nil, nil) end)
            if not syncOK then return false, "door state synchronization failed" end
            if LuaEventManager ~= nil and type(LuaEventManager.triggerEvent) == "function" then
                pcall(function() LuaEventManager.triggerEvent("OnContainerUpdate") end)
            end
            if FBORenderChunk ~= nil then
                pcall(function() door:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_MODIFY) end)
            end
        end
    end
    local verified = false
    local verifyOK = pcall(function() verified = door:IsOpen() == true end)
    if not verifyOK or not verified then return false, "door did not open after interaction" end
    return true
end

local function traversalWindowOpen(body, window)
    local open, smashed = false, false
    local stateOK = pcall(function()
        open = window:IsOpen() == true
        smashed = window:isSmashed() == true
    end)
    if not stateOK then return false, "window state unreadable" end
    if open or smashed then return true end
    local barricaded, permaLocked = false, false
    local checkOK = pcall(function()
        barricaded = window:isBarricaded() == true
        permaLocked = window:isPermaLocked() == true
    end)
    if not checkOK then return false, "window lock state unreadable" end
    if barricaded then return false, "window barricaded" end
    if permaLocked then return false, "window permanently locked" end
    local toggleOK = pcall(function() window:ToggleWindow(body) end)
    if not toggleOK then return false, "window toggle failed" end
    local verified = false
    local verifyOK = pcall(function() verified = window:IsOpen() == true or window:isSmashed() == true end)
    if not verifyOK or not verified then return false, "window did not open after interaction" end
    return true
end

local function traversalStartActor(context, record, kind, object)
    if kind ~= "door" and kind ~= "window" and kind ~= "window_climb" and kind ~= "fence" then
        return false, "unsupported traversal kind"
    end
    if type(context) ~= "table" or type(record) ~= "table"
            or record.status ~= "loaded" or record.slot ~= 2 then
        return false, "actor is not loaded"
    end
    local body = record.body
    local existingTraversal = context.traversal
    if type(existingTraversal) == "table"
            and (existingTraversal.phase == "interacting" or existingTraversal.phase == "climbing") then
        return false, "actor already owns a traversal action"
    end
    if context.control ~= nil and type(context.control.action) == "table" then
        return false, "actor already owns another controller action"
    end
    if body == nil or context.body ~= body or context.identity == nil
            or context.identity.persistentId == nil or context.identity.generation ~= record.generation then
        return false, "actor identity changed"
    end
    if not traversalNeutral(body) then return false, "actor is busy" end
    local square, x, y, z = traversalObjectSquare(object)
    if square == nil then return false, "traversal target has no loaded square" end
    if kind == "door" then
        local doors = rawget(_G, "BridgeDoors")
        local isDoor = false
        if type(doors) == "table" and type(doors.isDoor) == "function" then
            local ok
            ok, isDoor = pcall(doors.isDoor, object)
            if not ok or type(isDoor) ~= "boolean" then return false, "door type unreadable" end
        else
            isDoor = type(object.IsOpen) == "function" and type(object.ToggleDoor) == "function"
        end
        if not isDoor then return false, "target is not a door" end
    elseif kind == "window" then
        if type(object.IsOpen) ~= "function" or type(object.ToggleWindow) ~= "function" then
            return false, "target is not an openable window"
        end
    elseif kind == "window_climb" then
        if type(object.IsOpen) ~= "function" or type(object.canClimbThrough) ~= "function"
                or type(body.climbThroughWindow) ~= "function" then
            return false, "window climb API unavailable"
        end
    elseif kind == "fence" then
        if type(object.getProperties) ~= "function" or type(object.isHoppable) ~= "function"
                or type(body.climbOverFence) ~= "function" then
            return false, "low-fence climb API unavailable"
        end
    end
    if traversalPrimaryConflict(kind, object, x, y, z) then
        return false, "primary companion is already interacting with this obstacle"
    end
    local coordinator = D.WorldCoordinator
    if type(coordinator) ~= "table" or type(coordinator.acquire) ~= "function"
            or type(coordinator.makeTargetKey) ~= "function" then
        return false, "world-resource coordinator unavailable"
    end
    local resourceKind = kind == "window_climb" and "window" or kind
    local objectId = traversalObjectId(resourceKind, object)
    if objectId == nil then return false, "stable obstacle identity unavailable" end
    local targetKey = coordinator.makeTargetKey(resourceKind, x, y, z, objectId)
    if targetKey == nil then return false, "invalid obstacle resource key" end
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then
        -- No resource lease or action token has been acquired at this point.
        -- Record the transient read failure without touching another traversal
        -- record or attempting cleanup through an unbound local.
        if type(context.traversal) == "table" then
            context.traversal.lastFailure = "actor_position_unreadable"
        end
        return false, "actor position unreadable"
    end
    local reach = math.sqrt((bx - (x + 0.5)) ^ 2 + (by - (y + 0.5)) ^ 2)
    if math.abs(bz - z) >= 1.0 or reach > 2.0 then
        return false, "actor is not adjacent to the traversal target"
    end
    local ownerId = tostring(context.identity.persistentId)
    local taskId = "traversal:" .. resourceKind
    local leaseOK, leaseStatus, leaseToken = coordinator.acquire(
        targetKey, ownerId, taskId, Traversal.LEASE_MS)
    if not leaseOK then return false, leaseStatus or "obstacle already reserved" end
    local actionOK, actionToken = ActorRegistry.beginAction(
        2, context.identity.persistentId, record.generation,
        taskId, kind .. "_start", Traversal.LEASE_MS)
    if not actionOK then
        pcall(coordinator.release, targetKey, ownerId, taskId, leaseToken)
        return false, actionToken or "actor action unavailable"
    end
    cancelPath(body, context)
    pcall(function() body:faceThisObject(object) end)
    local tr = context.traversal
    tr.phase = "interacting"
    tr.kind = kind
    tr.lastResult = nil
    tr.lastFailure = nil
    tr.startedAt = nowMs()
    tr.retryAt = 0
    tr.targetKey = targetKey
    tr.target = object
    tr.objectId = objectId
    tr.resourceKind = resourceKind
    tr.ownerId = ownerId
    tr.taskId = taskId
    tr.leaseToken = leaseToken
    tr.actionToken = actionToken
    tr.generation = record.generation
    tr.targetX, tr.targetY, tr.targetZ = x, y, z
    tr.climbStartedAt = nil
    tr.sawClimbState = false
    tr.startX, tr.startY, tr.startZ = body:getX(), body:getY(), body:getZ()
    local startSquare = body:getCurrentSquare()
    if startSquare ~= nil then
        pcall(function()
            tr.startSquareX, tr.startSquareY, tr.startSquareZ =
                startSquare:getX(), startSquare:getY(), startSquare:getZ()
        end)
    end
    return true, actionToken
end

local function traversalDirection(fromSquare, toSquare)
    if IsoDirections == nil then return nil end
    local fx, fy, tx, ty = nil, nil, nil, nil
    local ok = pcall(function()
        fx, fy, tx, ty = fromSquare:getX(), fromSquare:getY(), toSquare:getX(), toSquare:getY()
    end)
    if not ok then return nil end
    if tx > fx then return IsoDirections.E end
    if tx < fx then return IsoDirections.W end
    if ty > fy then return IsoDirections.S end
    if ty < fy then return IsoDirections.N end
    return nil
end

local function traversalStartClimb(body, kind, object)
    if kind == "window_climb" then
        local open, smashed, canClimb = false, false, false
        local stateOK = pcall(function()
            open = object:IsOpen() == true
            smashed = object:isSmashed() == true
            canClimb = object:canClimbThrough(body) == true
        end)
        if not stateOK then return false, "window climb state unreadable" end
        if not open or smashed or not canClimb then
            return false, "window is not safely climbable"
        end
        local primary, secondary = nil, nil
        local handsOK = pcall(function()
            primary, secondary = body:getPrimaryHandItem(), body:getSecondaryHandItem()
        end)
        if not handsOK or primary ~= nil or secondary ~= nil then
            return false, "window climb requires empty hands"
        end
        pcall(function() body:faceThisObject(object) end)
        local callOK = pcall(function() body:climbThroughWindow(object) end)
        if not callOK then return false, "window climb action rejected" end
        return true
    elseif kind == "fence" then
        local properties, low, high, hoppable, tall = nil, false, false, false, false
        local checkOK = pcall(function()
            properties = object:getProperties()
            if properties == nil or type(properties.has) ~= "function" then error("fence properties unavailable") end
            low = properties:has("FenceTypeLow") == true
            high = properties:has("FenceTypeHigh") == true
            if type(object.isHoppable) == "function" then hoppable = object:isHoppable() == true end
            if type(object.isTallHoppable) == "function" then tall = object:isTallHoppable() == true end
        end)
        if not checkOK then return false, "fence type unreadable" end
        if high or tall or (not low and not hoppable) then
            return false, "only low hoppable fences are supported"
        end
        local current, target = nil, nil
        local squaresOK = pcall(function()
            current, target = body:getCurrentSquare(), object:getSquare()
        end)
        if not squaresOK or current == nil or target == nil then
            return false, "fence square unavailable"
        end
        local direction = traversalDirection(current, target)
        if direction == nil then return false, "fence crossing direction unavailable" end
        local callOK = pcall(function()
            body:climbOverFence(direction)
        end)
        if not callOK then return false, "fence climb action rejected" end
        return true
    end
    return false, "unsupported climb kind"
end

local function traversalActorMoved(context, body)
    local tr = context.traversal
    local x, y, z = bodyPosition(body)
    if x == nil or y == nil or z == nil then return false end
    local dx, dy = x - tr.startX, y - tr.startY
    local movedDistanceSq = dx * dx + dy * dy
    if movedDistanceSq < 0.36 then return false end
    local targetDX = (tr.targetX + 0.5) - tr.startX
    local targetDY = (tr.targetY + 0.5) - tr.startY
    local progress = dx * targetDX + dy * targetDY
    if progress <= 0 then return false end
    if math.abs(z - tr.startZ) >= 0.5 then return true end
    local square = nil
    pcall(function() square = body:getCurrentSquare() end)
    if square ~= nil then
        local sx, sy = nil, nil
        local ok = pcall(function() sx, sy = square:getX(), square:getY() end)
        if ok and (sx ~= tr.startSquareX or sy ~= tr.startSquareY) then return true end
    end
    return true
end

local function traversalUpdateActor(context, record)
    local tr = context ~= nil and context.traversal or nil
    if type(tr) ~= "table" or (tr.phase ~= "interacting" and tr.phase ~= "climbing") then return false end
    if type(record) ~= "table" or record.status ~= "loaded" or record.slot ~= 2
            or record.body ~= context.body or record.generation ~= tr.generation
            or context.identity == nil or context.identity.generation ~= tr.generation then
        traversalClear(context, "invalidated", nil, false, tr.phase == "climbing")
        return false
    end
    local active = context.control ~= nil and context.control.action or nil
    if type(active) ~= "table" or active.token ~= tr.actionToken
            or active.owner ~= tr.taskId or active.generation ~= tr.generation
            or tonumber(active.expiresAt) == nil or tonumber(active.expiresAt) <= nowMs() then
        traversalClear(context, "expired", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    local body, object = context.body, tr.target
    local square, x, y, z = traversalObjectSquare(object)
    if square == nil or x ~= tr.targetX or y ~= tr.targetY or z ~= tr.targetZ
            or traversalObjectId(tr.resourceKind or tr.kind, object) ~= tr.objectId then
        traversalClear(context, "target_changed", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    if traversalPrimaryConflict(tr.kind, object, x, y, z) then
        traversalClear(context, "primary_conflict", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    -- Java/JNI coordinate access can fail during chunk unload or wrapper
    -- replacement. Never dereference the body directly from a lifecycle tick.
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then
        traversalClear(context, "actor_position_unreadable", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    local reach = math.sqrt((bx - (x + 0.5)) ^ 2 + (by - (y + 0.5)) ^ 2)
    if finiteNumber(reach) == nil then
        traversalClear(context, "actor_reach_invalid", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    if tr.phase ~= "climbing" and (math.abs(bz - z) >= 1.0 or reach > 2.25) then
        traversalClear(context, "actor_moved_away", Traversal.RETRY_MS, true)
        return false
    end
    local coordinator = D.WorldCoordinator
    if type(coordinator) ~= "table" or type(coordinator.acquire) ~= "function" then
        traversalClear(context, "coordinator_unavailable", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    local acquireOK, leaseOK, leaseStatus, leaseToken = pcall(coordinator.acquire,
        tr.targetKey, tr.ownerId, tr.taskId, Traversal.LEASE_MS)
    if not acquireOK then
        traversalClear(context, "coordinator_error", Traversal.RETRY_MS, true, tr.phase == "climbing")
        return false
    end
    if not leaseOK or finiteNumber(leaseToken) == nil or leaseToken < 1 then
        traversalClear(context, "lease_lost:" .. tostring(leaseStatus), Traversal.RETRY_MS, true)
        return false
    end
    tr.leaseToken = leaseToken

    if tr.phase == "climbing" then
        local actionName = ""
        local actionReadOK = pcall(function() actionName = tostring(body:getActionStateName()):lower() end)
        if not actionReadOK then
            traversalClear(context, "climb_state_unreadable", Traversal.RETRY_MS, true, true)
            return false
        end
        local expectedAction = tr.kind == "fence" and "climbfence" or "climbwindow"
        if actionName == expectedAction then
            tr.sawClimbState = true
        elseif actionName == "idle" or actionName == "pathfind" or actionName == "walktoward" then
            if traversalActorMoved(context, body) then
                traversalClear(context, "completed", 200, true)
                return true
            end
            if nowMs() - (tr.climbStartedAt or nowMs()) > 1500 then
                traversalClear(context, "climb_finished_without_movement", Traversal.RETRY_MS, true)
                return true
            end
        elseif nowMs() - (tr.climbStartedAt or nowMs()) > 8000 then
            traversalClear(context, "climb_timeout", Traversal.RETRY_MS, true, true)
            return true
        end
        local renewCallOK, renewOK = pcall(ActorRegistry.renewAction,
            2, context.identity.persistentId, tr.generation, tr.actionToken, tr.taskId, Traversal.LEASE_MS)
        if not renewCallOK or not renewOK then
            traversalClear(context, "climb_action_renew_failed", Traversal.RETRY_MS, true, true)
            return false
        end
        if nowMs() - (tr.climbStartedAt or nowMs()) > 8000 then
            traversalClear(context, "climb_timeout", Traversal.RETRY_MS, true)
            return true
        end
        return true
    end

    if not traversalNeutral(body) then
        traversalClear(context, "yielded", 500, true)
        return false
    end
    if nowMs() - tr.startedAt < Traversal.ACTION_DELAY_MS then return true end

    local success, why = false, nil
    if tr.kind == "door" then
        success, why = traversalDoorOpen(body, object)
    elseif tr.kind == "window" then
        success, why = traversalWindowOpen(body, object)
    elseif tr.kind == "window_climb" or tr.kind == "fence" then
        success, why = traversalStartClimb(body, tr.kind, object)
        if success then
            tr.phase = "climbing"
            tr.climbStartedAt = nowMs()
            tr.sawClimbState = false
            return true
        end
    end
    if success then
        traversalClear(context, "completed", 200, true)
        return true
    end
    tr.lastFailure = why or "traversal failed"
    traversalClear(context, "failed:" .. tostring(why), Traversal.RETRY_MS, true)
    return true
end

local function resolveSecondaryActor(slot, expectedPersistentId, expectedGeneration, system)
    system = tostring(system or "controller")
    if slot ~= 2 then return nil, nil, "only addon-owned slot 2 supports " .. system end
    local record, status = ActorRegistry.resolve(slot)
    if status ~= "loaded" or record == nil then return nil, nil, status or "actor unavailable" end
    if not samePersistentId(record.persistentId, expectedPersistentId)
            or record.generation ~= expectedGeneration then
        return nil, nil, "actor identity or generation changed"
    end
    local internal = actorRecordBySlot[slot]
    if internal == nil or internal.context == nil then return nil, nil, "actor context unavailable" end
    return record, internal.context, nil
end

function Traversal.start(slot, expectedPersistentId, expectedGeneration, kind, object)
    local record, context, actorError =
        resolveSecondaryActor(slot, expectedPersistentId, expectedGeneration, "traversal")
    if record == nil then return false, actorError end
    return traversalStartActor(context, record, kind, object)
end

function Traversal.update(slot, expectedPersistentId, expectedGeneration)
    local record, context, actorError =
        resolveSecondaryActor(slot, expectedPersistentId, expectedGeneration, "traversal")
    if record == nil then return false, actorError end
    return traversalUpdateActor(context, record)
end

function Traversal.cancel(slot, expectedPersistentId, expectedGeneration, reason)
    local record, context, actorError =
        resolveSecondaryActor(slot, expectedPersistentId, expectedGeneration, "traversal")
    if record == nil then return false, actorError end
    local tr = context.traversal
    if type(tr) ~= "table" or (tr.phase ~= "interacting" and tr.phase ~= "climbing") then
        return false, "no active traversal"
    end
    if tr.phase == "climbing" then
        local actionName = ""
        local actionOK = pcall(function() actionName = tostring(record.body:getActionStateName()):lower() end)
        if not actionOK or (actionName ~= "idle" and actionName ~= "pathfind" and actionName ~= "walktoward") then
            return false, "engine climb animation is active; wait for a safe completion point"
        end
        if traversalActorMoved(context, record.body) then
            traversalClear(context, "completed", 200, true)
            return true
        end
    end
    traversalClear(context, "cancelled:" .. tostring(reason or "requested"), nil, true)
    return true
end

-- Actor-owned combat target ownership. This is the first extraction layer;
-- it deliberately does not execute attacks until the melee/firearm state machines
-- and server response routing are independently actor-safe.
D.Combat = D.Combat or {}
local Combat = D.Combat
Combat.LEASE_MS = 1800
Combat.SCAN_INTERVAL_MS = 250
-- Bound every candidate source, not only the world-list fallback. A spatial
-- index or optional NPC/animal provider can also return a corrupt/unbounded list.
Combat.MAX_FALLBACK_SCAN = 256
Combat.MAX_SOURCE_SCAN = 256
Combat.MAX_TOTAL_SCAN = 512
Combat.MODES = { defend = true, passive = true }

local function combatOwnerPlayer()
    local data = rawget(_G, "BridgeData")
    if type(data) == "table" and type(data.owner) == "function" then
        local ok, player = pcall(data.owner)
        if ok and player ~= nil then return player end
    end
    local specific = rawget(_G, "getSpecificPlayer")
    if type(specific) == "function" then
        local ok, player = pcall(specific, 0)
        if ok and player ~= nil then return player end
    end
    local getPlayerFn = rawget(_G, "getPlayer")
    if type(getPlayerFn) == "function" then
        local ok, player = pcall(getPlayerFn)
        if ok and player ~= nil then return player end
    end
    return nil
end

local function combatTargetKind(target)
    if target == nil then return nil end
    local knox = rawget(_G, "BridgeKnoxNpc")
    if type(knox) == "table" and type(knox.isNpc) == "function" then
        local ok, yes = pcall(knox.isNpc, target)
        if ok and yes == true then return "npc" end
    end
    local animals = rawget(_G, "BridgeAnimals")
    if type(animals) == "table" then
        if type(animals.isAnimal) == "function" then
            local ok, yes = pcall(animals.isAnimal, target)
            if ok and yes == true then return "animal" end
        end
        if type(animals.hostile) == "function" then
            local ok, hostile = pcall(animals.hostile, target)
            if ok and hostile == true then return "animal" end
        end
    end
    local data = rawget(_G, "BridgeData")
    if type(data) == "table" and type(data.isZombie) == "function" then
        local ok, yes = pcall(data.isZombie, target)
        if ok and yes == true then return "zombie" end
    end
    return nil
end

local function combatTargetIdentity(target, kind)
    local id = nil
    if kind == "npc" then
        local knox = rawget(_G, "BridgeKnoxNpc")
        if type(knox) == "table" and type(knox.idOf) == "function" then
            pcall(function() id = knox.idOf(target) end)
        end
    end
    if id == nil then
        pcall(function()
            if type(target.getOnlineID) == "function" then id = target:getOnlineID() end
        end)
    end
    if id == nil or (tonumber(id) ~= nil and tonumber(id) < 0) then
        id = nil
        pcall(function()
            if type(target.getID) == "function" then id = target:getID() end
        end)
    end
    if id == nil or (tonumber(id) ~= nil and tonumber(id) < 0) then return nil end
    local value = tostring(id)
    if value == "" or #value > 96 then return nil end
    return kind .. ":" .. value
end

local function combatIsCompanion(target)
    if target == nil or target == Bridge.body then return true, nil end

    -- Companion exclusion is a safety boundary, not a best-effort hint. If any
    -- authoritative companion registry read fails, do not classify the candidate
    -- as hostile: the target may be the other companion behind a stale JNI wrapper.
    local server = rawget(_G, "BridgeServer")
    if type(server) == "table" and type(server.isCompanionBody) == "function" then
        local ok, yes = pcall(server.isCompanionBody, target)
        if not ok or type(yes) ~= "boolean" then
            return true, "companion identity unreadable"
        end
        if yes then return true, nil end
    end

    local companions = rawget(_G, "BridgeCompanion")
    if type(companions) ~= "table" or type(companions.bodies) ~= "function" then
        return true, "companion registry unavailable"
    end
    -- Use the enumerated body list as the single canonical fallback. The
    -- convenience isBody adapter is intentionally not called here: some
    -- upstream implementations assume a zombie ModData shape and can throw
    -- for valid hostile animals/NPC wrappers.
    local ok, bodies = pcall(companions.bodies)
    if not ok or type(bodies) ~= "table" then
        return true, "companion registry unreadable"
    end
    for _, body in pairs(bodies) do
        if body == nil then return true, "companion registry contains an invalid entry" end
        if body == target then return true, nil end
    end
    return false, nil
end

local function combatPrimaryOwnsTarget(target)
    local fight = rawget(_G, "BridgeFight")
    if type(fight) == "table" and fight.target == target then return true end
    local gun = rawget(_G, "BridgeGunfight")
    if type(gun) == "table" and gun.target == target then return true end
    return false
end

local function combatRange(value, fallback)
    local n = finiteNumber(value)
    if n == nil or n < 0 or n > 100 then return fallback end
    return n
end

local function combatTargetValid(body, target, context)
    if body == nil or target == nil or target == body then
        return false, "not a hostile target"
    end
    local isCompanion, companionError = combatIsCompanion(target)
    if companionError ~= nil then return false, companionError end
    if isCompanion then return false, "not a hostile target" end
    if combatPrimaryOwnsTarget(target) then return false, "primary already owns target" end
    local kind = combatTargetKind(target)
    if kind == nil then return false, "unsupported target type" end

    local data = rawget(_G, "BridgeData")
    if kind == "zombie" then
        if type(data) ~= "table" then return false, "target relationship API unavailable" end
        for _, name in ipairs({ "harmless", "friendlyNpc", "dragged" }) do
            if type(data[name]) ~= "function" then
                return false, "target relationship API unavailable"
            end
            local ok, yes = pcall(data[name], target)
            if not ok or type(yes) ~= "boolean" then
                return false, "target relationship unreadable"
            end
            if yes then return false, "friendly or unavailable target" end
        end
        local fight = rawget(_G, "BridgeFight")
        local player = combatOwnerPlayer()
        if type(fight) ~= "table" or type(fight.ownerRisen) ~= "function" or player == nil then
            return false, "owner reanimation state unreadable"
        end
        local ownerStateOK, ownerRisen = pcall(fight.ownerRisen, target, player)
        if not ownerStateOK or type(ownerRisen) ~= "boolean" then
            return false, "owner reanimation state unreadable"
        end
        if ownerRisen then return false, "owner reanimated target" end
    elseif kind == "npc" then
        local knox = rawget(_G, "BridgeKnoxNpc")
        local player = combatOwnerPlayer()
        if type(knox) ~= "table" or type(knox.hostile) ~= "function" or player == nil then
            return false, "NPC hostility API unavailable"
        end
        local ok, hostile = pcall(knox.hostile, target, player)
        if not ok or hostile ~= true then return false, "NPC is not hostile" end
    elseif kind == "animal" then
        local animals = rawget(_G, "BridgeAnimals")
        local player = combatOwnerPlayer()
        if type(animals) ~= "table" or type(animals.hostile) ~= "function" or player == nil then
            return false, "animal hostility API unavailable"
        end
        local ok, hostile = pcall(animals.hostile, target, player)
        if not ok or hostile ~= true then return false, "animal is not hostile" end
    end

    local dead, health = nil, nil
    local deadReadOK = pcall(function()
        if type(target.isDead) ~= "function" then error("target.isDead unavailable") end
        dead = target:isDead()
    end)
    if not deadReadOK or type(dead) ~= "boolean" then
        return false, "target death state unreadable"
    end
    if dead then return false, "target is dead" end
    local healthReadOK = pcall(function()
        if type(target.getHealth) == "function" then health = target:getHealth() end
    end)
    local healthValue = finiteNumber(health)
    if not healthReadOK or healthValue == nil then return false, "target health unreadable" end
    if healthValue <= 0 then return false, "target has no health" end
    local killDone = nil
    local killReadOK = pcall(function()
        if type(target.isOnKillDone) ~= "function" then error("target.isOnKillDone unavailable") end
        killDone = target:isOnKillDone()
    end)
    if not killReadOK or type(killDone) ~= "boolean" then
        return false, "target death animation state unreadable"
    end
    if killDone then return false, "target death animation complete" end

    local square, targetX, targetY, targetZ = nil, nil, nil, nil
    local squareOK = pcall(function()
        square = target:getCurrentSquare()
        targetX, targetY, targetZ = finiteNumber(target:getX()), finiteNumber(target:getY()), finiteNumber(target:getZ())
    end)
    if not squareOK or square == nil or targetX == nil or targetY == nil or targetZ == nil then
        return false, "target position unavailable"
    end
    local bodyX, bodyY, bodyZ = nil, nil, nil
    local bodyPositionOK = pcall(function()
        bodyX, bodyY, bodyZ = finiteNumber(body:getX()), finiteNumber(body:getY()), finiteNumber(body:getZ())
    end)
    if not bodyPositionOK or bodyX == nil or bodyY == nil or bodyZ == nil then
        return false, "actor position unavailable"
    end
    if math.abs(bodyZ - targetZ) >= 1.0 then return false, "target on another floor" end
    local selfDX, selfDY = targetX - bodyX, targetY - bodyY
    local selfDistanceSq = selfDX * selfDX + selfDY * selfDY
    local selfRange = combatRange(context.combat.engageRange, 10.0)
    local ownerDistanceSq = math.huge
    local player = combatOwnerPlayer()
    if player ~= nil then
        pcall(function()
            local px, py, pz = finiteNumber(player:getX()), finiteNumber(player:getY()), finiteNumber(player:getZ())
            if px ~= nil and py ~= nil and pz ~= nil and math.abs(pz - targetZ) < 1.0 then
                local odx, ody = targetX - px, targetY - py
                ownerDistanceSq = odx * odx + ody * ody
            end
        end)
    end
    local ownerRange = combatRange(context.combat.engageOwnerRange, 10.0)
    if selfDistanceSq > (selfRange * selfRange)
            and ownerDistanceSq > (ownerRange * ownerRange) then
        return false, "target out of engagement range"
    end

    local canSee = nil
    local seeOK = pcall(function() canSee = body:CanSee(target) end)
    if not seeOK or canSee ~= true then return false, "target not visible to actor" end
    local id = combatTargetIdentity(target, kind)
    if id == nil then return false, "stable target identity unavailable" end
    return true, nil, kind, id
end

local function resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    local record, context, actorError =
        resolveSecondaryActor(slot, expectedPersistentId, expectedGeneration, "combat")
    if record == nil then return nil, nil, actorError end
    if type(context.combat) ~= "table" then
        return nil, nil, "actor combat context unavailable"
    end
    return record, context, nil
end

function Combat.setMode(slot, expectedPersistentId, expectedGeneration, mode)
    if Combat.MODES[mode] ~= true then return false, "invalid combat mode" end
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    context.combat.mode = mode
    local bridge = rawget(_G, "Bridge")
    if type(bridge) == "table" and type(bridge.store) == "table" then
        bridge.store.dualCompanionCombatMode = mode
    end
    if mode == "passive" then Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, "passive") end
    return true
end

function Combat.acquireTarget(slot, expectedPersistentId, expectedGeneration, target)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local combat = context.combat
    if combat.mode == "passive" then return false, "combat mode is passive" end
    local valid, why, kind, targetId = combatTargetValid(record.body, target, context)
    if not valid then return false, why end
    local coordinator = D.WorldCoordinator
    if type(coordinator) ~= "table" or type(coordinator.makeTargetKey) ~= "function"
            or type(coordinator.acquire) ~= "function" then
        return false, "world coordinator unavailable"
    end
    local targetKey = coordinator.makeTargetKey("combat-target", 0, 0, 0, targetId)
    if targetKey == nil then return false, "target resource key invalid" end
    if combat.targetKey ~= nil and combat.targetKey ~= targetKey then
        Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, "target_changed")
    end
    local ownerId = tostring(context.identity.persistentId)
    local ok, leaseStatus, leaseToken = coordinator.acquire(
        targetKey, ownerId, "combat:target", Combat.LEASE_MS)
    if not ok then
        if combat.targetKey == targetKey then
            Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, "target_lease_lost")
        end
        return false, "target_reserved:" .. tostring(leaseStatus)
    end
    combat.target = target
    combat.targetKind = kind
    combat.targetId = targetId
    combat.targetGeneration = record.generation
    combat.targetKey = targetKey
    combat.targetLeaseToken = leaseToken
    combat.phase = "acquired"
    combat.status = "targeted"
    combat.lastDecisionAt = nowMs()
    return true, targetId
end

function Combat.validateTarget(slot, expectedPersistentId, expectedGeneration)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local combat = context.combat
    if combat.target == nil or combat.targetKey == nil
            or combat.targetGeneration ~= record.generation then
        return false, "no actor-owned target"
    end
    local valid, why, kind, targetId = combatTargetValid(record.body, combat.target, context)
    if not valid or kind ~= combat.targetKind or targetId ~= combat.targetId then
        Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, why or "target_invalid")
        return false, why or "target identity changed"
    end
    local coordinator = D.WorldCoordinator
    if type(coordinator) ~= "table" or type(coordinator.acquire) ~= "function" then
        return false, "world coordinator unavailable"
    end
    local ownerId = tostring(context.identity.persistentId)
    local ok, leaseStatus, leaseToken = coordinator.acquire(
        combat.targetKey, ownerId, "combat:target", Combat.LEASE_MS)
    if not ok then
        Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, "target_lease_lost")
        return false, "target_lease_lost:" .. tostring(leaseStatus)
    end
    combat.targetLeaseToken = leaseToken
    combat.lastDecisionAt = nowMs()
    return true, combat.target
end

local function combatListSize(list)
    if type(list) == "table" and type(list.size) ~= "function" then
        return #list, true
    end
    local ok, size = pcall(function()
        if type(list.size) ~= "function" then error("list size API unavailable") end
        return list:size()
    end)
    if not ok then return 0, false end
    local numeric = finiteNumber(size)
    if numeric == nil or numeric < 0 or numeric ~= math.floor(numeric) then
        return 0, false
    end
    return numeric, true
end

local function combatListGet(list, index)
    if type(list) == "table" and type(list.get) ~= "function" then
        return list[index + 1], true
    end
    -- JNI-backed list access can fail after size() succeeded (chunk unload or
    -- wrapper invalidation). A failed read makes the whole source incomplete;
    -- never silently fall back to a Lua index or rank a partial candidate set.
    local ok, item = pcall(function()
        if type(list.get) ~= "function" then error("list getter unavailable") end
        return list:get(index)
    end)
    if not ok then return nil, false end
    return item, true
end

local function combatArraySize(list)
    if type(list) ~= "table" then return 0, false end
    local count, highest = 0, 0
    for key in pairs(list) do
        if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
            return 0, false
        end
        count = count + 1
        if key > highest then highest = key end
    end
    -- Knox providers expose a dense Lua array. Reject holes/metadata instead of
    -- trusting the undefined length operator result for sparse tables.
    if count ~= highest then return 0, false end
    return count, true
end

function Combat.findTarget(slot, expectedPersistentId, expectedGeneration)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local combat = context.combat
    local body = record.body
    if combat.mode == "passive" then return false, "combat mode is passive" end

    local currentOK, currentTarget = Combat.validateTarget(slot, expectedPersistentId, expectedGeneration)
    if currentOK then return true, currentTarget, "current" end
    local scanNow = nowMs()
    local lastScanAt = tonumber(combat.lastScanAt)
    if lastScanAt ~= nil and scanNow >= lastScanAt
            and (scanNow - lastScanAt) < Combat.SCAN_INTERVAL_MS then
        return false, "target scan throttled"
    end
    combat.lastScanAt = scanNow

    local bx, by, bz = nil, nil, nil
    local bodyPosOK = pcall(function() bx, by, bz = finiteNumber(body:getX()), finiteNumber(body:getY()), finiteNumber(body:getZ()) end)
    if not bodyPosOK or bx == nil or by == nil or bz == nil then return false, "actor position unavailable" end
    local player = combatOwnerPlayer()
    local px, py, pz = nil, nil, nil
    if player ~= nil then
        pcall(function() px, py, pz = finiteNumber(player:getX()), finiteNumber(player:getY()), finiteNumber(player:getZ()) end)
    end
    local selfRange = combatRange(combat.engageRange, 10.0)
    local ownerRange = combatRange(combat.engageOwnerRange, 10.0)
    local maxNear = math.max(selfRange, ownerRange)
    local list, usedSpatialIndex = nil, false
    local zs = rawget(_G, "BridgeZS")
    if type(zs) == "table" then
        if px ~= nil and py ~= nil and type(zs.nearUnion) == "function" then
            local ok, nearby = pcall(zs.nearUnion, bx, by, px, py, maxNear + 0.2,
                { tag = "dual.combat" })
            if ok and nearby ~= nil then list, usedSpatialIndex = nearby, true end
        elseif type(zs.near) == "function" then
            local ok, nearby = pcall(zs.near, bx, by, maxNear + 0.2, { tag = "dual.combat" })
            if ok and nearby ~= nil then list, usedSpatialIndex = nearby, true end
        end
    end
    local cell = nil
    pcall(function() cell = getCell() end)
    if list == nil and cell ~= nil then
        pcall(function() list = cell:getZombieList() end)
    end
    if list == nil then return false, "nearby target list unavailable" end
    local primaryListSize, primarySizeReadable = combatListSize(list)
    if not primarySizeReadable then return false, "target list size unreadable" end
    if primaryListSize > Combat.MAX_SOURCE_SCAN then
        if usedSpatialIndex then
            return false, "spatial target scan cap exceeded"
        end
        return false, "spatial target index unavailable; fallback scan cap exceeded"
    end

    local candidates, seen = {}, {}
    local scannedCandidates, scanOverflow = 0, false
    local function addCandidate(target)
        if target == nil or seen[target] then return end
        seen[target] = true
        scannedCandidates = scannedCandidates + 1
        if scannedCandidates > Combat.MAX_TOTAL_SCAN then
            scanOverflow = true
            return
        end
        local valid, _, kind, targetId = combatTargetValid(body, target, context)
        if not valid then return end
        -- Target wrappers may become invalid between validation and ranking
        -- (e.g. chunk unload/JNI teardown). Never let a second getter escape.
        local tx, ty = nil, nil
        local targetPositionOK = pcall(function()
            tx, ty = finiteNumber(target:getX()), finiteNumber(target:getY())
        end)
        if not targetPositionOK or tx == nil or ty == nil then return end
        local sdx, sdy = tx - bx, ty - by
        local dSelf = math.sqrt(sdx * sdx + sdy * sdy)
        local dOwner = math.huge
        if px ~= nil and py ~= nil and pz ~= nil and math.abs(pz - bz) < 1.0 then
            local odx, ody = tx - px, ty - py
            dOwner = math.sqrt(odx * odx + ody * ody)
        end
        local focusDistance = (combat.rank == "self" or dOwner == math.huge) and dSelf or dOwner
        local speedScore = 0
        local fight = rawget(_G, "BridgeFight")
        if type(fight) == "table" and type(fight.speedScore) == "function" then
            local ok, value = pcall(fight.speedScore, target)
            local numeric = ok and finiteNumber(value) or nil
            if numeric ~= nil then speedScore = numeric end
        end
        candidates[#candidates + 1] = {
            target = target, kind = kind, targetId = targetId,
            score = focusDistance + speedScore, dSelf = dSelf,
        }
    end

    for i = 0, primaryListSize - 1 do
        local candidate, readable = combatListGet(list, i)
        if not readable then return false, "target list entry unreadable" end
        addCandidate(candidate)
        if scanOverflow then return false, "combined target scan cap exceeded" end
    end

    -- Preserve Stay With Me's optional animal and Knox NPC candidate sources when
    -- those modules are present; unsupported or non-hostile candidates fail closed.
    local animals = rawget(_G, "BridgeAnimals")
    if type(animals) == "table" and animals.wanted and cell ~= nil then
        local animalList = nil
        pcall(function() animalList = cell:getAnimals() end)
        if animalList ~= nil then
            local animalCount, animalSizeReadable = combatListSize(animalList)
            if not animalSizeReadable then return false, "animal target list size unreadable" end
            if animalCount > Combat.MAX_SOURCE_SCAN then
                return false, "animal target scan cap exceeded"
            end
            for i = 0, animalCount - 1 do
                local candidate, readable = combatListGet(animalList, i)
                if not readable then return false, "animal target list entry unreadable" end
                addCandidate(candidate)
                if scanOverflow then return false, "combined target scan cap exceeded" end
            end
        end
    end
    local knox = rawget(_G, "BridgeKnoxNpc")
    if type(knox) == "table" and type(knox.allowMelee) == "function"
            and type(knox.near) == "function" then
        local allowed = false
        pcall(function() allowed = knox.allowMelee() == true end)
        if allowed then
            local ok, npcs = pcall(knox.near, bx, by, maxNear, player)
            if ok and type(npcs) == "table" then
                local npcCount, npcArrayReadable = combatArraySize(npcs)
                if not npcArrayReadable then return false, "NPC target list malformed" end
                if npcCount > Combat.MAX_SOURCE_SCAN then
                    return false, "NPC target scan cap exceeded"
                end
                for i = 1, npcCount do
                    local candidate = rawget(npcs, i)
                    if candidate == nil then return false, "NPC target list entry unreadable" end
                    addCandidate(candidate)
                    if scanOverflow then return false, "combined target scan cap exceeded" end
                end
            end
        end
    end
    if scanOverflow then return false, "combined target scan cap exceeded" end

    table.sort(candidates, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        if a.dSelf ~= b.dSelf then return a.dSelf < b.dSelf end
        return a.targetId < b.targetId
    end)
    for i = 1, #candidates do
        local candidate = candidates[i]
        local ok = Combat.acquireTarget(slot, expectedPersistentId, expectedGeneration, candidate.target)
        if ok then return true, candidate.target, "acquired" end
    end
    return false, "no available hostile target"
end

function Combat.releaseTarget(slot, expectedPersistentId, expectedGeneration, reason)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local combat = context.combat
    if type(combat.melee) == "table" and type(combat.melee.actionToken) == "string" then
        -- Target release must also close the exact melee action reservation; an
        -- orphaned control.action would otherwise block traversal/jobs until TTL.
        pcall(ActorRegistry.cancelAction, slot, expectedPersistentId, expectedGeneration,
            combat.melee.actionToken, "combat.melee")
    end
    if combat.targetKey ~= nil then
        local coordinator = D.WorldCoordinator
        if type(coordinator) == "table" and type(coordinator.release) == "function" then
            pcall(coordinator.release, combat.targetKey, tostring(record.persistentId),
                "combat:target", combat.targetLeaseToken)
        end
    end
    clearCombatTargetState(combat, reason)
    return true
end

-- Actor-owned melee action reservation. This deliberately does not start an
-- animation or apply damage; it binds the future executor to the existing
-- per-actor action-token arbiter and exact target lease.
-- Keep the action lease shorter than the target lease; the future swing tick must renew
-- through Combat.renewMeleeAction(), which revalidates and renews target ownership too.
Combat.MELEE_ACTION_TTL_MS = 1500

local function meleeActionTTL()
    local actionTTL = finiteNumber(Combat.MELEE_ACTION_TTL_MS)
    local targetTTL = finiteNumber(Combat.LEASE_MS)
    if actionTTL == nil or targetTTL == nil or actionTTL < 250
            or actionTTL > 60000 or targetTTL < 250 or actionTTL >= targetTTL then
        return nil
    end
    return math.floor(actionTTL)
end

function Combat.beginMeleeAction(slot, expectedPersistentId, expectedGeneration)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local combat = context.combat
    if combat.mode == "passive" then return false, "combat mode is passive" end
    local actionTTL = meleeActionTTL()
    if actionTTL == nil then return false, "invalid melee action/target lease timing" end
    if type(combat.melee) ~= "table" then return false, "melee context unavailable" end
    local melee = combat.melee
    if melee.actionToken ~= nil then
        local existingValid = Combat.validateMeleeAction(
            slot, expectedPersistentId, expectedGeneration, melee.actionToken)
        if existingValid then return false, "melee action already active" end
        if melee.actionToken ~= nil then return false, "melee action cleanup incomplete" end
    end
    local targetOK, targetOrReason = Combat.validateTarget(
        slot, expectedPersistentId, expectedGeneration)
    if not targetOK then return false, targetOrReason end
    local actionOK, token = ActorRegistry.beginAction(
        slot, expectedPersistentId, expectedGeneration,
        "combat.melee", "melee-swing", actionTTL)
    if not actionOK then return false, token end
    melee.phase = "reserved"
    melee.actionToken = token
    melee.targetId = combat.targetId
    melee.targetGeneration = record.generation
    melee.startedAt = nowMs()
    melee.hitConfirmed = false
    melee.animation = nil
    melee.swingStartAt = nil
    melee.attackAt = nil
    melee.swingEndAt = nil
    return true, token, targetOrReason
end

function Combat.validateMeleeAction(slot, expectedPersistentId, expectedGeneration, token)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local melee = context.combat.melee
    if type(melee) ~= "table" or type(token) ~= "string"
            or melee.actionToken ~= token then
        return false, "melee action token mismatch"
    end
    local actionOK, actionOrReason = ActorRegistry.validateAction(
        slot, expectedPersistentId, expectedGeneration, token, "combat.melee")
    if not actionOK then
        clearMeleeActionState(melee)
        context.combat.status = "melee_action_invalid:" .. tostring(actionOrReason)
        return false, actionOrReason
    end
    if melee.targetId ~= context.combat.targetId
            or melee.targetGeneration ~= record.generation then
        ActorRegistry.cancelAction(slot, expectedPersistentId, expectedGeneration,
            token, "combat.melee")
        clearMeleeActionState(melee)
        context.combat.status = "melee_target_changed"
        return false, "melee target identity changed"
    end
    local targetOK, targetOrReason = Combat.validateTarget(
        slot, expectedPersistentId, expectedGeneration)
    if not targetOK then
        -- validateTarget releases the target and closes the action reservation.
        clearMeleeActionState(melee)
        return false, targetOrReason
    end
    return true, targetOrReason
end

function Combat.renewMeleeAction(slot, expectedPersistentId, expectedGeneration, token)
    local actionTTL = meleeActionTTL()
    if actionTTL == nil then return false, "invalid melee action/target lease timing" end
    local validAction, targetOrReason = Combat.validateMeleeAction(
        slot, expectedPersistentId, expectedGeneration, token)
    if not validAction then return false, targetOrReason end
    local renewed, expiresAt = ActorRegistry.renewAction(
        slot, expectedPersistentId, expectedGeneration, token,
        "combat.melee", actionTTL)
    if not renewed then return false, expiresAt end
    return true, expiresAt, targetOrReason
end

function Combat.finishMeleeAction(slot, expectedPersistentId, expectedGeneration, token)
    local validAction, targetOrReason = Combat.validateMeleeAction(
        slot, expectedPersistentId, expectedGeneration, token)
    if not validAction then return false, targetOrReason end
    local finished, reason = ActorRegistry.finishAction(
        slot, expectedPersistentId, expectedGeneration, token, "combat.melee")
    if not finished then return false, reason end
    local _, context = resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if context ~= nil then clearMeleeActionState(context.combat.melee) end
    return true
end

function Combat.cancelMeleeAction(slot, expectedPersistentId, expectedGeneration, token, reason)
    local record, context, actorError =
        resolveCombatActor(slot, expectedPersistentId, expectedGeneration)
    if record == nil then return false, actorError end
    local melee = context.combat.melee
    if type(melee) ~= "table" or type(token) ~= "string"
            or melee.actionToken ~= token then
        return false, "melee action token mismatch"
    end
    local cancelled, cancelReason = ActorRegistry.cancelAction(
        slot, expectedPersistentId, expectedGeneration, token, "combat.melee")
    if not cancelled then
        -- Expiry or a stale token ends this action only; keep a still-valid
        -- target lease instead of clearing target identity without releasing it.
        clearMeleeActionState(melee)
        context.combat.status = "melee_cancel_failed:" .. tostring(cancelReason)
        return false, cancelReason
    end
    clearMeleeActionState(melee)
    context.combat.status = "melee_cancelled:" .. tostring(reason or "requested")
    return true
end

local function traversalFrontObject(body, context)
    local current = nil
    pcall(function() current = body:getCurrentSquare() end)
    if current == nil or type(getCell) ~= "function" then return nil, nil end
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then return nil, nil end
    local fx, fy = nil, nil
    pcall(function()
        local direction = body:getForwardDirection()
        if direction ~= nil then fx, fy = direction:getX(), direction:getY() end
    end)
    fx, fy = finiteNumber(fx), finiteNumber(fy)
    if fx == nil or fy == nil or (math.abs(fx) + math.abs(fy)) < 0.01 then
        local gx, gy = finiteNumber(context.path.goalX), finiteNumber(context.path.goalY)
        if gx == nil or gy == nil then return nil, nil end
        fx, fy = gx - bx, gy - by
    end
    local length = math.sqrt(fx * fx + fy * fy)
    if finiteNumber(length) == nil or length < 0.01 then return nil, nil end
    fx, fy = fx / length, fy / length
    local z = math.floor(bz)
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then return nil, nil end
    local ahead = nil
    pcall(function()
        local cx, cy = current:getX(), current:getY()
        local ax, ay
        if math.abs(fx) >= math.abs(fy) then
            ax, ay = cx + (fx >= 0 and 1 or -1), cy
        else
            ax, ay = cx, cy + (fy >= 0 and 1 or -1)
        end
        ahead = cell:getGridSquare(ax, ay, z)
    end)
    if ahead == nil then return nil, nil end
    local door, window = nil, nil
    pcall(function() door = current:getDoorTo(ahead) or ahead:getDoorTo(current) end)
    pcall(function() window = current:getWindowTo(ahead) or ahead:getWindowTo(current) end)
    if door ~= nil then
        local open = false
        pcall(function() open = door:IsOpen() == true end)
        if not open then return "door", door end
    end
    if window ~= nil then
        local open, smashed = false, false
        pcall(function() open, smashed = window:IsOpen() == true, window:isSmashed() == true end)
        if not open and not smashed then return "window", window end
        if open and not smashed and type(window.canClimbThrough) == "function" then
            local canClimb = false
            pcall(function() canClimb = window:canClimbThrough(body) == true end)
            if canClimb then return "window_climb", window end
        end
    end

    -- Only low, engine-hoppable fences are handled here. High/tall fences use
    -- Stay With Me's manual collision/coordinate sequence and remain unsupported
    -- until a separately tested actor-owned animation protocol exists.
    local objects = nil
    pcall(function() objects = ahead:getObjects() end)
    if objects ~= nil then
        local count = nil
        pcall(function() count = objects:size() end)
        if type(count) == "number" and count > 0 then
            for i = 0, count - 1 do
                local object = nil
                pcall(function() object = objects:get(i) end)
                if object ~= nil and type(object.getProperties) == "function" then
                    local low, high, hoppable, tall = false, false, false, false
                    local ok = pcall(function()
                        local properties = object:getProperties()
                        if properties ~= nil and type(properties.has) == "function" then
                            low = properties:has("FenceTypeLow") == true
                            high = properties:has("FenceTypeHigh") == true
                        end
                        if type(object.isHoppable) == "function" then hoppable = object:isHoppable() == true end
                        if type(object.isTallHoppable) == "function" then tall = object:isTallHoppable() == true end
                    end)
                    if ok and not high and not tall and (low or hoppable) then
                        return "fence", object
                    end
                end
            end
        end
    end
    return nil, nil
end

local function forward(player)
    local x, y = 0, 1
    pcall(function()
        local f = player:getForwardDirection()
        if f == nil then error("forward direction unavailable") end
        x, y = f:getX(), f:getY()
    end)
    x, y = finiteNumber(x), finiteNumber(y)
    if x == nil or y == nil then return 0, 1 end
    local n = math.sqrt(x * x + y * y)
    if n < 0.001 or finiteNumber(n) == nil then return 0, 1 end
    return x / n, y / n
end

local function formationPrimaryPosition(primary)
    if primary == nil then return nil, nil, nil, "primary actor unavailable" end
    -- A failed lifecycle read is not evidence that the primary disappeared.
    -- Keep the collision constraint until lifecycle and world presence are
    -- positively readable; a confirmed-dead body with a loaded square remains
    -- a physical position that the secondary must avoid.
    local dead = deathState(primary)
    if dead == nil then return nil, nil, nil, "primary lifecycle unreadable" end
    local squareOK, square = pcall(function() return primary:getCurrentSquare() end)
    if not squareOK or square == nil then return nil, nil, nil, "primary square unreadable" end
    local x, y, z = bodyPosition(primary)
    if x == nil or y == nil or z == nil then return nil, nil, nil, "primary position unreadable" end
    return x, y, z
end

local function formationGoal(player, primaryX, primaryY, primaryZ, formation)
    local px, py, pz = bodyPosition(player)
    if px == nil then return nil, nil, nil, "owner position unreadable" end
    local fx, fy = forward(player)
    local rx, ry = fy, -fx
    local side = type(formation) == "table" and finiteNumber(formation.offsetSide) or D.SLOT_SIDE
    local back = type(formation) == "table" and finiteNumber(formation.offsetBack) or D.SLOT_BACK
    if side == nil or math.abs(side) > 4 then side = D.SLOT_SIDE end
    if back == nil or back < 0 or back > 4 then back = D.SLOT_BACK end
    local gx = px + rx * side - fx * back
    local gy = py + ry * side - fy * back
    if finiteNumber(gx) == nil or finiteNumber(gy) == nil then return nil, nil, nil, "formation goal invalid" end

    if primaryX == nil or primaryY == nil or primaryZ == nil then
        return nil, nil, nil, "primary position unreadable"
    end
    -- Horizontal separation is meaningful only on the same floor.
    if math.floor(primaryZ) == math.floor(pz) then
        local dx, dy = gx - primaryX, gy - primaryY
        local n = math.sqrt(dx * dx + dy * dy)
        if finiteNumber(n) == nil then return nil, nil, nil, "primary separation invalid" end
        if n < D.SEPARATION then
            if n < 0.01 then dx, dy, n = rx, ry, 1 end
            local push = D.SEPARATION - n
            gx, gy = gx + dx / n * push, gy + dy / n * push
        end
    end
    if finiteNumber(gx) == nil or finiteNumber(gy) == nil then return nil, nil, nil, "formation goal invalid" end
    return gx, gy, pz
end

local function relievePrimaryOverlap(body, primaryX, primaryY, primaryZ, player, gx, gy, s)
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil or primaryX == nil or primaryY == nil or primaryZ == nil then
        return nil, nil, "secondary position unreadable during formation"
    end
    local px, py, pz = primaryX, primaryY, primaryZ
    if math.floor(bz) ~= math.floor(pz) then
        s.formation.separationActive = false
        return gx, gy
    end
    local dx, dy = bx - px, by - py
    local n = math.sqrt(dx * dx + dy * dy)
    if finiteNumber(n) == nil then return nil, nil end

    -- Hysteresis prevents the goal from oscillating at the collision threshold.
    if s.formation.separationActive then
        if n >= D.RELIEF_DISTANCE then s.formation.separationActive = false end
    elseif n < D.MIN_BODY_SEPARATION then
        s.formation.separationActive = true
    end
    if not s.formation.separationActive then return gx, gy end

    -- If both companions have already converged onto the same tile, move the
    -- secondary's destination away from the primary's actual position. Use the
    -- owner's right vector as a deterministic fallback for an exact overlap.
    if n < 0.01 then
        local fx, fy = forward(player)
        dx, dy, n = fy, -fx, 1.0
    end
    local push = D.RELIEF_DISTANCE - n
    if push > 0 then
        gx = gx + (dx / n) * push
        gy = gy + (dy / n) * push
    end
    return gx, gy
end

-- Fixed deterministic offsets avoid allocating nested tables on every
-- zombie update. The scan remains capped at thirteen candidate squares.
local FORMATION_STAND_OFFSETS = {
    { 0, 0 },
    { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 },
    { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 },
    { 0, -2 }, { 2, 0 }, { 0, 2 }, { -2, 0 },
}

-- Select a bounded, engine-approved stand square for the secondary's formation
-- goal. This is endpoint arbitration only: PathFindBehavior2 still owns the
-- route, and no collision flags, teleport, or primary route state are changed.
local function resolveFormationStandGoal(body, player, primaryX, primaryY, primaryZ, gx, gy, gz)
    if finiteNumber(gx) == nil or finiteNumber(gy) == nil
            or finiteNumber(gz) == nil or gz ~= math.floor(gz) then
        return nil, nil, nil, "formation stand goal is invalid"
    end
    local cell = nil
    local cellOK = pcall(function()
        if type(getCell) ~= "function" then error("cell API unavailable") end
        cell = getCell()
    end)
    if not cellOK or cell == nil then return nil, nil, nil, "formation cell unavailable" end
    local from = nil
    local fromOK = pcall(function() from = body:getCurrentSquare() end)
    if not fromOK or from == nil then return nil, nil, nil, "secondary stand origin unavailable" end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.standSquareOk) ~= "function" then
        return nil, nil, nil, "stand-square validator unavailable"
    end
    local ownerX, ownerY, ownerZ = bodyPosition(player)
    if ownerX == nil or ownerY == nil or ownerZ == nil then
        return nil, nil, nil, "owner position unreadable during stand selection"
    end
    if math.floor(ownerZ) ~= gz then
        return nil, nil, nil, "owner floor differs from formation goal"
    end
    if primaryX == nil or primaryY == nil or primaryZ == nil then
        return nil, nil, nil, "primary position unreadable during stand selection"
    end
    local primaryOnGoalFloor = math.floor(primaryZ) == gz
    local baseX, baseY = math.floor(gx), math.floor(gy)
    local bestX, bestY, bestScore = nil, nil, nil
    for i = 1, #FORMATION_STAND_OFFSETS do
        local sx, sy = baseX + FORMATION_STAND_OFFSETS[i][1], baseY + FORMATION_STAND_OFFSETS[i][2]
        local square = nil
        local squareOK = pcall(function() square = cell:getGridSquare(sx, sy, gz) end)
        if squareOK and square ~= nil then
            -- Do not trust a non-nil grid lookup alone: chunk transitions or a
            -- broken/mock lookup must not return a square from another tile/floor.
            local coordOK, squareX, squareY, squareZ = pcall(function()
                return square:getX(), square:getY(), square:getZ()
            end)
            local exactSquare = coordOK and finiteNumber(squareX) ~= nil
                and finiteNumber(squareY) ~= nil and finiteNumber(squareZ) ~= nil
                and squareX == sx and squareY == sy and math.floor(squareZ) == gz
            if exactSquare then
                local standOK, allowed = pcall(bridge.standSquareOk, square, from)
                if standOK and allowed == true then
                    local tx, ty = sx + 0.5, sy + 0.5
                    local ownerDistance = distance(tx, ty, ownerX, ownerY)
                    local primaryDistance = primaryOnGoalFloor
                        and distance(tx, ty, primaryX, primaryY) or nil
                    local primaryClear = not primaryOnGoalFloor
                        or (finiteNumber(primaryDistance) ~= nil and primaryDistance >= D.SEPARATION)
                    if finiteNumber(ownerDistance) ~= nil and ownerDistance >= 1.0 and primaryClear then
                        local dx, dy = tx - gx, ty - gy
                        local score = dx * dx + dy * dy
                        if finiteNumber(score) ~= nil and (bestScore == nil or score < bestScore) then
                            bestX, bestY, bestScore = tx, ty, score
                        end
                    end
                end
            end
        end
    end
    if bestX == nil then return nil, nil, nil, "no safe formation stand square" end
    return bestX, bestY, gz
end

local function findSpawnSpot(player, primary)
    if type(getCell) ~= "function" then return nil end
    -- Snapshot owner coordinates once. Never let a JNI failure escape a spawn
    -- attempt or produce a candidate from partially read coordinates.
    local playerX, playerY, playerZ = bodyPosition(player)
    if playerX == nil or playerY == nil or playerZ == nil then return nil end
    local px, py, pz = math.floor(playerX), math.floor(playerY), math.floor(playerZ)
    local cell = nil
    local cellOK = pcall(function() cell = getCell() end)
    if not cellOK or cell == nil then return nil end

    local from = nil
    local fromOK = pcall(function() from = cell:getGridSquare(px, py, pz) end)
    if not fromOK or from == nil then return nil end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.standSquareOk) ~= "function" then return nil end

    local primaryX, primaryY, primaryZ
    if primary ~= nil then
        local primaryDead = deathState(primary)
        if primaryDead == nil then return nil end
        if not primaryDead then
            local squareOK, primarySquare = pcall(function() return primary:getCurrentSquare() end)
            if not squareOK or primarySquare == nil then return nil end
            primaryX, primaryY, primaryZ = bodyPosition(primary)
            if primaryX == nil or primaryY == nil or primaryZ == nil then return nil end
        end
    end
    local primaryOnSpawnFloor = primaryZ ~= nil and math.floor(primaryZ) == pz

    local candidates = { { 1, 1 } }
    for radius = 1, 3 do
        local ring = {}
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius then
                    ring[#ring + 1] = { dx, dy }
                end
            end
        end
        table.sort(ring, function(a, b)
            return a[1] * a[1] + a[2] * a[2] < b[1] * b[1] + b[2] * b[2]
        end)
        for _, offset in ipairs(ring) do candidates[#candidates + 1] = offset end
    end

    for _, offset in ipairs(candidates) do
        local sx, sy = px + offset[1], py + offset[2]
        local square = nil
        local squareOK = pcall(function() square = cell:getGridSquare(sx, sy, pz) end)
        if squareOK and square ~= nil then
            local coordOK, squareX, squareY, squareZ = pcall(function()
                return square:getX(), square:getY(), square:getZ()
            end)
            local exactSquare = coordOK and finiteNumber(squareX) ~= nil
                and finiteNumber(squareY) ~= nil and finiteNumber(squareZ) ~= nil
                and squareX == sx and squareY == sy and math.floor(squareZ) == pz
            if exactSquare then
                local standOK, allowed = pcall(bridge.standSquareOk, square, from)
                if standOK and allowed == true then
                    local tx, ty = sx + 0.5, sy + 0.5
                    local farFromPlayer = distance(tx, ty, playerX, playerY) >= 1.0
                    local farFromPrimary = not primaryOnSpawnFloor
                        or distance(tx, ty, primaryX, primaryY) >= D.SEPARATION
                    if farFromPlayer and farFromPrimary then return sx, sy, pz end
                end
            end
        end
    end
    return nil
end

local function ownerPlayer()
    local player = nil
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.owner) == "function" then player = BridgeData.owner() end
    end)
    if player == nil and type(getSpecificPlayer) == "function" then
        pcall(function() player = getSpecificPlayer(0) end)
    end
    return player
end

local function requestActorPath(body, s, gx, gy, gz, now, purpose)
    if not movementBound(s.path) or s.path.abortPending == true then
        return false
    end
    local ok = pcall(function()
        local pf = body:getPathFindBehavior2()
        if pf == nil then error("path behavior unavailable") end
        pf:pathToLocationF(gx, gy, gz)
    end)
    if ok then
        if not Movement.setGoal(s.path, gx, gy, gz)
                or not Movement.requested(s.path, now) then
            cancelPath(body, s, true)
            Movement.retry(s.path, now, 1500, "invalid route request state")
            return false
        end
        pcall(function() body:setVariable("bPathfind", true) end)
        return true
    end
    -- pathToLocationF may fail after partially mutating the engine path object.
    -- Clear that partial request now, or defer cleanup until the actor is neutral.
    cancelPath(body, s, true)
    Movement.retry(s.path, now, 1500, "path request failed")
    if purpose == "task" then s.task.status = "path-retry" end
    return false
end

local function advanceActorPath(body, s, now, purpose)
    if not movementBound(s.path) or s.path.abortPending == true then
        return false, "route ownership unavailable"
    end
    local ok, result = pcall(function()
        local pf = body:getPathFindBehavior2()
        if pf == nil then error("path behavior unavailable during update") end
        return pf:update()
    end)
    if ok then return true, result end
    -- update() may throw after the engine has retained a live path request.
    cancelPath(body, s, true)
    Movement.retry(s.path, now, 1500, result)
    local key = purpose == "task" and "lastTaskPathError" or "lastPathError"
    if D[key] ~= tostring(result) then
        D[key] = tostring(result)
        if purpose == "task" then
            print("[DualCompanion] queued move task path error: " .. tostring(result))
        else
            print("[DualCompanion] path update error: " .. tostring(result))
        end
    end
    if purpose == "task" then s.task.status = "path-retry" end
    return false, result
end

local function updateQueuedMove(body, s, bridge)
    local task = s.task.queue[1]
    if type(task) ~= "table" then
        s.task.active = nil
        s.task.status = "idle"
        return false
    end

    s.task.active = task.label
    s.task.status = "moving"
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then
        s.task.status = "position-unreadable"
        cancelPath(body, s)
        return true
    end
    -- Queue entries are persistent Lua tables and may be stale/corrupt after
    -- reload or an external mod mutation. Validate every coordinate at use time.
    local gx, gy = finiteNumber(task.x), finiteNumber(task.y)
    local taskZ = task.z == nil and bz or finiteNumber(task.z)
    if gx == nil or gy == nil or taskZ == nil or taskZ ~= math.floor(taskZ) then
        table.remove(s.task.queue, 1)
        s.task.active = nil
        s.task.status = "failed-invalid-target"
        s.task.revision = s.task.revision + 1
        cancelPath(body, s)
        return true
    end
    if math.abs(taskZ - bz) >= 1.0 then
        table.remove(s.task.queue, 1)
        s.task.active = nil
        s.task.status = "failed-floor"
        s.task.revision = s.task.revision + 1
        cancelPath(body, s)
        return true
    end

    -- Never dereference the primary Java wrapper directly from the secondary
    -- update tick. Chunk/JNI failures pause this task without discarding it.
    local primary = bridge.body
    if primary ~= nil then
        -- Distinguish a confirmed dead primary from an unreadable/stale wrapper.
        -- Unknown lifecycle or square state is not permission to ignore separation.
        local primaryDead = deathState(primary)
        if primaryDead == nil then
            s.task.status = "primary-state-unreadable"
            cancelPath(body, s)
            return true
        end
        if not primaryDead then
            local squareOK, primarySquare = pcall(function() return primary:getCurrentSquare() end)
            if not squareOK or primarySquare == nil then
                s.task.status = "primary-square-unreadable"
                cancelPath(body, s)
                return true
            end
            local primaryX, primaryY, primaryZ = bodyPosition(primary)
            if primaryX == nil or primaryY == nil or primaryZ == nil then
                s.task.status = "primary-position-unreadable"
                cancelPath(body, s)
                return true
            end
            -- Horizontal separation is meaningful only on the same floor.
            if math.floor(primaryZ) == math.floor(bz) then
                local dx, dy = gx - primaryX, gy - primaryY
                local n = math.sqrt(dx * dx + dy * dy)
                if finiteNumber(n) == nil then
                    s.task.status = "invalid-primary-separation"
                    cancelPath(body, s)
                    return true
                end
                if n < D.SEPARATION then
                    if n < 0.01 then dx, dy, n = 1, 0, 1 end
                    local push = D.SEPARATION - n
                    gx, gy = gx + dx / n * push, gy + dy / n * push
                end
            end
        end
    end
    if finiteNumber(gx) == nil or finiteNumber(gy) == nil then
        s.task.status = "invalid-adjusted-target"
        cancelPath(body, s)
        return true
    end

    local d = distance(bx, by, gx, gy)
    if d <= D.TASK_ARRIVAL_DISTANCE then
        table.remove(s.task.queue, 1)
        s.task.active = nil
        s.task.status = #s.task.queue > 0 and "queued" or "completed"
        s.task.revision = s.task.revision + 1
        cancelPath(body, s)
        return true
    end

    pcall(function()
        body:setVariable("WalkSpeed", 1.0)
        body:setWalkType("Walk")
        body:setSpeedTypeFromWalkType()
    end)

    local now = nowMs()
    if not s.path.active and s.path.retryAt ~= nil and now < s.path.retryAt then return true end
    if Movement.shouldRepath(s.path, gx, gy, now) then
        if not requestActorPath(body, s, gx, gy, tonumber(task.z) or bz, now, "task") then
            return true
        end
    end

    advanceActorPath(body, s, now, "task")
    return true
end

restoreSecondaryMode = function(bridge, body)
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then return nil end
    local data = dataOf(body)
    local mode = bridge.store.dualCompanionMode
    if mode ~= "follow" and mode ~= "wait" and mode ~= "stay" then
        local dataMode, dataReadOK = nil, true
        if data ~= nil then dataReadOK, dataMode = pcall(function() return data[MODE] end) end
        if not dataReadOK then
            if D.lastModeRestoreError ~= tostring(dataMode) then
                D.lastModeRestoreError = tostring(dataMode)
                print("[DualCompanion] ModData mode read failed: " .. tostring(dataMode))
            end
            dataMode = nil
        end
        mode = dataMode
    end
    if mode ~= "follow" and mode ~= "wait" and mode ~= "stay" then mode = "follow" end
    local storeOK, storeError = pcall(function() bridge.store.dualCompanionMode = mode end)
    if not storeOK then
        if D.lastModeRestoreError ~= tostring(storeError) then
            D.lastModeRestoreError = tostring(storeError)
            print("[DualCompanion] saved mode restore failed: " .. tostring(storeError))
        end
        return nil
    end
    if data ~= nil then
        local dataOK, dataError = pcall(function()
            data[MARK] = true
            data[MODE] = mode
        end)
        if not dataOK and D.lastModeRestoreError ~= tostring(dataError) then
            D.lastModeRestoreError = tostring(dataError)
            print("[DualCompanion] ModData mode marker write failed: " .. tostring(dataError))
        end
    end
    return mode
end

-- Companion 2 bypasses the Original single-body AI update so its actor-local
-- movement/task controller cannot mutate Bridge.body's singleton state. That also
-- means it must explicitly retain the protection that Stay With Me applies to its
-- humanized bodies. Reuse the Original health guard; do not invent a second health
-- or injury system and never write health/death state directly here.
local function maintainOriginalProtection(bridge, body, context)
    if type(bridge) ~= "table" or bridge.mp then
        return false, "original protection adapter unavailable in multiplayer"
    end
    if type(context) ~= "table" or type(context.protection) ~= "table" then
        return false, "actor protection context unavailable"
    end

    local protection = context.protection
    protection.ticks = (tonumber(protection.ticks) or 0) + 1

    local ok, err = pcall(function() body:setShootable(false) end)
    if not ok then return false, "setShootable failed: " .. tostring(err) end
    ok, err = pcall(function() body:setInvulnerable(true) end)
    if not ok then return false, "setInvulnerable failed: " .. tostring(err) end
    ok, err = pcall(function() body:setGodMod(true) end)
    if not ok then return false, "setGodMod failed: " .. tostring(err) end

    -- Match BridgeBodyAI's existing mortal-policy gate. The Original's
    -- humanize/applyLook paths still set invulnerability and God Mode above.
    if not bridge.mortal then
        ok, err = pcall(function() body:setAvoidDamage(true) end)
        if not ok then return false, "setAvoidDamage failed: " .. tostring(err) end

        if protection.ticks % D.PROTECTION_HEALTH_INTERVAL == 5 then
            if type(bridge.keepHealth) ~= "function" then
                return false, "Stay With Me Bridge.keepHealth API unavailable"
            end
            ok, err = pcall(bridge.keepHealth, body)
            if not ok then return false, "Bridge.keepHealth failed: " .. tostring(err) end
        end
    end

    protection.lastError = nil
    return true
end

-- Actor-owned approach primitive used by pose/task adapters. It reuses the
-- existing secondary PathFindBehavior2 route state and never writes actor position.
local function resolveSecondaryRoute(slot, persistentIdValue, generation)
    if slot ~= 2 then return nil, nil, "only addon-owned slot 2 may approach targets" end
    local record, status = ActorRegistry.resolve(slot)
    if status ~= "loaded" or type(record) ~= "table" or record.body == nil
            or tostring(record.persistentId) ~= tostring(persistentIdValue)
            or record.generation ~= generation then
        return nil, nil, "secondary actor identity or generation changed"
    end
    local internal = actorRecordBySlot[slot]
    if internal == nil or internal.context == nil or internal.body ~= record.body then
        return nil, nil, "secondary actor route context unavailable"
    end
    local context = internal.context
    local owner = {slot=2,persistentId=record.persistentId,generation=record.generation}
    local bound, bindError = Movement.bind(context.path, owner)
    if not bound then return nil, nil, bindError or "secondary route ownership unavailable" end
    return record, context, nil
end

function D.approachSecondary(slot, persistentIdValue, generation, gx, gy, gz, stopDistance, ownerToken)
    gx, gy, gz = finiteNumber(gx), finiteNumber(gy), finiteNumber(gz)
    stopDistance = stopDistance == nil and D.TASK_ARRIVAL_DISTANCE or finiteNumber(stopDistance)
    if gx == nil or gy == nil or gz == nil or gz ~= math.floor(gz)
            or stopDistance == nil or stopDistance < 0.1 or stopDistance > 2.0
            or type(ownerToken) ~= "string" or ownerToken == "" or #ownerToken > 128 then
        return nil, "invalid actor approach destination, owner token, or stop distance"
    end
    local record, context, actorError = resolveSecondaryRoute(
        slot, persistentIdValue, generation)
    if record == nil then return nil, actorError end
    local body, path = record.body, context.path
    if busy(body) then return false, "actor-busy" end
    if path.abortPending == true then
        if not retryPendingPathAbort(body, context) then
            return false, "path-cleanup-pending"
        end
        -- Successful engine cleanup clears any previous route owner token.
    end
    if path.approachOwnerToken ~= nil and path.approachOwnerToken ~= ownerToken then
        return false, "path-owned-by-other-task"
    end
    if path.active == true and path.approachOwnerToken ~= ownerToken then
        return false, "path-owner-unknown"
    end
    local bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then return nil, "actor position unavailable" end
    if math.floor(bz) ~= gz then return nil, "cross-floor pose approach is unsupported" end
    if distance(bx, by, gx, gy) <= stopDistance then
        cancelPath(body, context, true)
        if path.abortPending == true then return false, "path-cleanup-pending" end
        return true, "arrived"
    end
    local now = nowMs()
    if now == nil then return nil, "monotonic clock unavailable" end
    if path.retryAt ~= nil and now < path.retryAt and path.active ~= true then
        return false, "path-retry-deferred"
    end
    if Movement.shouldRepath(path, gx, gy, now) then
        if not requestActorPath(body, context, gx, gy, gz, now, "pose") then
            return false, "path-request-retry"
        end
        path.approachOwnerToken = ownerToken
    end
    local advanced, pathResult = advanceActorPath(body, context, now, "pose")
    if not advanced then return false, "path-update-retry: " .. tostring(pathResult) end
    bx, by, bz = bodyPosition(body)
    if bx == nil or by == nil or bz == nil then return nil, "actor position unreadable after path update" end
    if math.floor(bz) == gz and distance(bx, by, gx, gy) <= stopDistance then
        cancelPath(body, context, true)
        if path.abortPending == true then return false, "path-cleanup-pending" end
        return true, "arrived"
    end
    return false, "moving"
end

function D.stopSecondaryPath(slot, persistentIdValue, generation, ownerToken)
    local record, context, actorError = resolveSecondaryRoute(
        slot, persistentIdValue, generation)
    if record == nil then return false, actorError end
    local path = context.path
    if ownerToken ~= nil and (type(ownerToken) ~= "string" or ownerToken == "" or #ownerToken > 128) then
        return false, "invalid secondary path owner token"
    end
    -- A token-scoped task may stop only a route carrying that exact token.
    -- A nil token means no task-owned route is present; never infer ownership
    -- from the actor identity or from a route that another controller started.
    if ownerToken ~= nil then
        if path.approachOwnerToken ~= ownerToken then
            return true, "path is not owned by this task"
        end
    elseif path.approachOwnerToken ~= nil then
        return true, "path is owned by another task"
    end
    cancelPath(record.body, context, true)
    return context.path.abortPending ~= true,
        context.path.abortPending == true and "path cleanup remains pending" or nil
end

-- Sim Life safety gate: a bounded nearby-zombie scan is required before a
-- stationary routine may start or continue. Unknown JNI/list state is unsafe.
local function simLifeThreatSafe(body, context)
    local now = nowMs()
    if now == nil then return false end
    local cache = context.simLifeThreatCache
    if type(cache) == "table" and finiteNumber(cache.at) ~= nil
            and now >= cache.at and now - cache.at < 250
            and type(cache.safe) == "boolean" then
        return cache.safe
    end
    local function finish(safe)
        context.simLifeThreatCache = {at=now, safe=safe == true}
        return safe == true
    end
    local bridge = rawget(_G, "Bridge")
    local primary = type(bridge) == "table" and bridge.body or nil
    local bx, by, bz = nil, nil, nil
    local bodyOK = pcall(function()
        bx, by, bz = finiteNumber(body:getX()), finiteNumber(body:getY()), finiteNumber(body:getZ())
    end)
    if not bodyOK or bx == nil or by == nil or bz == nil then return finish(false) end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return finish(false) end
    local listOK, list = pcall(function() return cell:getZombieList() end)
    if not listOK or list == nil then return finish(false) end
    local sizeOK, size = pcall(function() return list:size() end)
    if not sizeOK or finiteNumber(size) == nil or size < 0 or size ~= math.floor(size)
            or size > 256 then return finish(false) end
    for index = 0, size - 1 do
        local itemOK, candidate = pcall(function() return list:get(index) end)
        if not itemOK or candidate == nil then return finish(false) end
        if candidate ~= body and candidate ~= primary then
            local deadOK, dead = pcall(function() return candidate:isDead() end)
            if not deadOK or type(dead) ~= "boolean" then return finish(false) end
            if not dead then
                local x, y, z
                local positionOK = pcall(function()
                    x, y, z = finiteNumber(candidate:getX()),
                        finiteNumber(candidate:getY()), finiteNumber(candidate:getZ())
                end)
                if not positionOK or x == nil or y == nil or z == nil then return finish(false) end
                if math.abs(z - bz) < 1.0 then
                    local dx, dy = x - bx, y - by
                    if dx * dx + dy * dy <= 64 then return finish(false) end
                end
            end
        end
    end
    return finish(true)
end

D.SimLifeSafety = D.SimLifeSafety or {}
D.SimLifeSafety.threatSafe = simLifeThreatSafe

local function updateSecondary(body)
    if not valid(body) then return end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or body == bridge.body or type(bridge.store) ~= "table" then return end
    local savedId = bridge.store.dualCompanionBodyId
    if savedId == nil or not samePersistentId(persistentId(body), savedId) then return end

    -- Resolve the exact slot on every secondary body update. This keeps the live
    -- movement path behind the same duplicate/cross-slot/JNI fail-closed gate as
    -- controller callbacks; an ambiguous identity receives no movement commands.
    local actorRecord, actorStatus = ActorRegistry.resolve(2)
    if actorStatus ~= "loaded" or actorRecord == nil or actorRecord.body ~= body then return end
    local internalActor = actorRecordBySlot[2]
    if internalActor == nil or internalActor.context == nil
        or internalActor.generation ~= actorRecord.generation then return end

    -- Restore the marker when ModData was temporarily unavailable during OnZombieCreate.
    local restoredMode = restoreSecondaryMode(bridge, body)
    if restoredMode == nil then return end

    local s = internalActor.context

    -- A newly spawned or rebound secondary gets its own persistent Sim Life
    -- profile. Failure to initialize life data must not disable core Follow.
    if s.simLifeInitialized ~= true then
        local simLife = D.SimLife
        if type(simLife) == "table" and type(simLife.ensure) == "function" then
            local lifeOK, initialized, detail = pcall(simLife.ensure, 2)
            if lifeOK and initialized == true then
                s.simLifeInitialized = true
            elseif D.lastSimLifeInitError ~= tostring(lifeOK and detail or initialized) then
                D.lastSimLifeInitError = tostring(lifeOK and detail or initialized)
                print("[DualCompanion] Sim Life profile deferred: " .. D.lastSimLifeInitError)
            end
        end
    end

    local tickKey = tonumber(bridge.tick)
    if tickKey == nil then tickKey = nowMs() end
    -- De-duplicate before incrementing actor-local protection cadence. Multiple
    -- wrappers may deliver the same actor/tick; they must not accelerate health
    -- repair or run the secondary controller twice.
    if s.control.lastUpdateTick == tickKey then return end
    s.control.lastUpdateTick = tickKey

    -- This actor deliberately bypasses Bridge.onZombieUpdate's primary singleton
    -- pipeline. Reapply the exact Original protection flags to this body and reuse
    -- Bridge.keepHealth(body) on an actor-local cadence. If the protection API fails,
    -- do not advance autonomous jobs or issue new movement commands.
    local protected, protectionError = maintainOriginalProtection(bridge, body, s)
    if not protected then
        s.protection.lastError = tostring(protectionError)
        if D.lastProtectionError ~= tostring(protectionError) then
            D.lastProtectionError = tostring(protectionError)
            print("[DualCompanion] Original protection guard blocked secondary update: "
                .. tostring(protectionError))
        end
        if not busy(body) then cancelPath(body, s) end
        return
    end
    D.lastProtectionError = nil

    local routeOwner = {
        slot = 2, persistentId = actorRecord.persistentId, generation = actorRecord.generation,
    }
    local routeBound, routeBindError = Movement.bind(s.path, routeOwner)
    if not routeBound then
        if D.lastRouteIdentityError ~= tostring(routeBindError) then
            D.lastRouteIdentityError = tostring(routeBindError)
            print("[DualCompanion] route identity guard: " .. tostring(routeBindError))
        end
        -- Do not issue new movement commands against a route from another actor
        -- generation. Existing cleanup remains deferred until a neutral action.
        if not busy(body) then cancelPath(body, s, true) end
        return
    end
    s.mode = restoredMode

    -- Actor-owned job handlers run before follow movement. A running job owns this
    -- actor's tick; the upstream BridgeTask singleton is never called for slot 2.
    local taskRuntime = D.TaskRuntime
    local taskAdvanced = false
    if type(taskRuntime) == "table" and type(taskRuntime.update) == "function" then
        local taskOK, advanced, taskStatus = pcall(
            taskRuntime.update, 2, actorRecord.persistentId, actorRecord.generation)
        taskAdvanced = taskOK and advanced == true
        if not taskOK then
            if D.lastTaskRuntimeError ~= tostring(taskAdvanced) then
                D.lastTaskRuntimeError = tostring(taskAdvanced)
                print("[DualCompanion] actor task runtime error: " .. tostring(taskAdvanced))
            end
        end
    end

    -- Opt-in Sim Life dispatches only verified chair-rest and own-inventory eating adapters.
    -- It never pre-empts a user task, queued move, combat target, traversal, or
    -- non-neutral action. Nearby threats / unreadable world state fail closed.
    local simLife = D.SimLife
    local schedulerState = s.simLifeScheduler
    local autonomyEnabled = false
    if type(simLife) == "table" and type(simLife.isAutonomyEnabled) == "function" then
        if type(schedulerState) == "table" then
            autonomyEnabled = true -- keep ticking an owned task even if autonomy was just disabled
        elseif s.mode == "stay" then
            local enabledOK, enabled = pcall(simLife.isAutonomyEnabled, 2)
            autonomyEnabled = enabledOK and enabled == true
        end
    end
    if autonomyEnabled and type(simLife.updateActor) == "function" then
        local threatSafe = s.mode == "stay" and simLifeThreatSafe(body, s) or false
        local hasQueuedMoveForLife = type(s.task.queue) == "table" and #s.task.queue > 0
        local hasTaskJob = type(s.task.activeJob) == "table"
            or (type(s.task.jobQueue) == "table" and #s.task.jobQueue > 0)
        local traversalBusy = type(s.traversal) == "table"
            and (s.traversal.phase == "interacting" or s.traversal.phase == "climbing")
        local canStart = s.mode == "stay" and not hasQueuedMoveForLife and not hasTaskJob
            and not traversalBusy and not (type(s.combat) == "table" and s.combat.targetKey ~= nil)
            and not busy(body)
        local lifeOK, lifeOwnsActor, lifeStatus = pcall(simLife.updateActor,
            2, actorRecord.persistentId, actorRecord.generation, s.mode, threatSafe, canStart)
        if lifeOK and lifeOwnsActor == true then return end
        if not lifeOK and D.lastSimLifeSchedulerError ~= tostring(lifeOwnsActor) then
            D.lastSimLifeSchedulerError = tostring(lifeOwnsActor)
            print("[DualCompanion] Sim Life scheduler deferred: " .. D.lastSimLifeSchedulerError)
        end
    end
    if taskAdvanced == true then return end

    local hasQueuedMove = type(s.task.queue) == "table" and #s.task.queue > 0
    if s.mode ~= "follow" then
        -- Wait/Stay relinquishes combat target ownership before yielding movement.
        if type(s.combat) == "table" and s.combat.targetKey ~= nil then
            Combat.releaseTarget(2, actorRecord.persistentId, actorRecord.generation, "mode_changed")
        end
        -- Wait/Stay cancels an obstacle interaction, but an engine-owned climb
        -- animation must be observed to completion before its lease is released.
        if s.traversal ~= nil and s.traversal.phase == "interacting" then
            traversalClear(s, "mode_changed", nil, true)
        elseif s.traversal ~= nil and s.traversal.phase == "climbing" then
            traversalUpdateActor(s, actorRecord)
        end
        if busy(body) then return end
        if not retryPendingPathAbort(body, s) then return end
        cancelPath(body, s)
        s.task.status = hasQueuedMove and "paused" or s.task.status
        return
    end

    -- Continue a secondary-owned door/window interaction before requesting a new
    -- path. A foreign action (combat, recovery, vehicle, or another mod) wins.
    if traversalUpdateActor(s, actorRecord) then return end

    -- Never take over an action-owned body. Queued movement resumes only after
    -- the current traversal/combat/recovery action yields control.
    if busy(body) then return end

    -- Retry a deferred engine-path abort only after the actor is neutral.
    if not retryPendingPathAbort(body, s) then return end

    local traversalRetryAt = tonumber(s.traversal.retryAt) or 0
    local traversalNeeded = s.path.active == true or hasQueuedMove == true
    pcall(function()
        if type(body.isCollidedWithDoor) == "function" and body:isCollidedWithDoor() then
            traversalNeeded = true
        elseif type(body.isCollidedThisFrame) == "function" and body:isCollidedThisFrame() then
            traversalNeeded = true
        end
    end)
    if traversalNeeded and nowMs() >= traversalRetryAt then
        local obstacleKind, obstacle = traversalFrontObject(body, s)
        if obstacleKind ~= nil and obstacle ~= nil then
            local started = traversalStartActor(s, actorRecord, obstacleKind, obstacle)
            if started then
                traversalUpdateActor(s, actorRecord)
                return
            end
        end
    end

    if hasQueuedMove then
        updateQueuedMove(body, s, bridge)
        return
    end

    local player = ownerPlayer()
    if not valid(player) then
        cancelPath(body, s)
        return
    end

    -- Match Stay With Me's vertical-floor guard. A follower on another floor
    -- must not continuously issue an impossible same-floor path request.
    local sameFloor = false
    pcall(function() sameFloor = math.abs(player:getZ() - body:getZ()) < 1.0 end)
    if not sameFloor then
        cancelPath(body, s)
        return
    end

    local primaryX, primaryY, primaryZ, primaryError = formationPrimaryPosition(bridge.body)
    if primaryX == nil or primaryY == nil or primaryZ == nil then
        s.formation.lastGoalFailure = primaryError or "primary position unreadable"
        cancelPath(body, s)
        return
    end
    local gx, gy, gz, goalError = formationGoal(player, primaryX, primaryY, primaryZ, s.formation)
    if gx == nil or gy == nil or gz == nil then
        s.formation.lastGoalFailure = goalError or "formation goal unreadable"
        cancelPath(body, s)
        return
    end
    local separationError
    gx, gy, separationError = relievePrimaryOverlap(body, primaryX, primaryY, primaryZ, player, gx, gy, s)
    if gx == nil or gy == nil then
        s.formation.lastGoalFailure = separationError or "secondary/primary body position is unreadable"
        cancelPath(body, s)
        return
    end
    local standError
    gx, gy, gz, standError = resolveFormationStandGoal(body, player, primaryX, primaryY, primaryZ, gx, gy, gz)
    if gx == nil or gy == nil or gz == nil then
        s.formation.lastGoalFailure = standError or "safe formation stand square unavailable"
        cancelPath(body, s)
        return
    end
    s.formation.lastGoalFailure = nil
    local bx, by = bodyPosition(body)
    if bx == nil or by == nil then
        s.formation.lastGoalFailure = "secondary position is unreadable"
        cancelPath(body, s)
        return
    end
    local d = distance(bx, by, gx, gy)
    if finiteNumber(d) == nil then
        s.formation.lastGoalFailure = "formation distance is invalid"
        cancelPath(body, s)
        return
    end
    if d <= D.STOP_DISTANCE then
        cancelPath(body, s)
        return
    end

    -- Match the stock guest-follow movement contract: choose gait from player
    -- movement/distance and copy the owner's WalkSpeed instead of relying on the
    -- default zombie locomotion speed.
    local ownerRuns = false
    pcall(function() ownerRuns = player:isRunning() or player:isSprinting() end)
    local ownerWalkSpeed = 1.0
    pcall(function()
        local value = player:getVariableFloat("WalkSpeed", 1.0)
        if type(value) == "number" and value >= 0.3 then ownerWalkSpeed = value end
    end)
    pcall(function()
        body:setVariable("WalkSpeed", ownerWalkSpeed)
        body:setWalkType((ownerRuns or d > 5.0) and "Run" or "Walk")
        body:setSpeedTypeFromWalkType()
    end)

    local now = nowMs()
    if not s.path.active and s.path.retryAt ~= nil and now < s.path.retryAt then return end

    if Movement.shouldRepath(s.path, gx, gy, now) then
        if not requestActorPath(body, s, gx, gy, gz, now, "follow") then return end
    end

    -- Stay With Me's movement engine advances PathFindBehavior2 every body tick.
    -- The secondary needs its own update call because its original singleton AI is bypassed.
    local updateOK, result = advanceActorPath(body, s, now, "follow")
    if not updateOK then return end

    local failed = BehaviorResult ~= nil and result == BehaviorResult.Failed
    local succeeded = BehaviorResult ~= nil and result == BehaviorResult.Succeeded
    if not failed and not succeeded then
        local resultText = tostring(result)
        failed = resultText == "Failed"
        succeeded = resultText == "Succeeded"
    end
    if failed then
        cancelPath(body, s, true)
        Movement.retry(s.path, now, 1500, "path behavior reported failure")
    elseif succeeded then
        Movement.completed(s.path, now, 200)
    end
end

local function inspectWorldIdentity(targetId, targetBody)
    if targetId == nil or targetId == 0 then return false, false, 0 end
    local ok, count, exact = pcall(function()
        local cell = getCell()
        local list = cell ~= nil and cell:getZombieList() or nil
        if list == nil then error("world zombie list unavailable") end
        local size = list:size()
        if type(size) ~= "number" or size < 0 then error("invalid world zombie list size") end
        local matches, exactMatch = 0, false
        for i = 0, size - 1 do
            local candidate = list:get(i)
            if candidate == nil then error("unreadable world zombie list entry") end
            local idOK, candidateId = pcall(function() return candidate:getPersistentOutfitID() end)
            if not idOK or candidateId == nil then error("unreadable world zombie persistent identity") end
            if candidateId == targetId then
                matches = matches + 1
                if targetBody ~= nil and candidate == targetBody then exactMatch = true end
            end
        end
        return matches, exactMatch
    end)
    if not ok then return false, false, 0 end
    return true, count, exact
end

local function removeBodyVerified(body)
    if body == nil then return true end
    -- Require a unique, currently loaded identity before touching the body.
    -- This prevents a stale Java wrapper or duplicate ID from authorizing removal.
    local targetId = persistentId(body)
    if targetId == nil or targetId == 0 then return false end
    local beforeOK, beforeCount, beforeExact = inspectWorldIdentity(targetId, body)
    if not beforeOK or beforeCount ~= 1 or not beforeExact then return false end

    pcall(function() body:removeFromSquare() end)
    pcall(function() body:removeFromWorld() end)

    local afterOK, afterCount = inspectWorldIdentity(targetId, nil)
    return afterOK and afterCount == 0
end

local function removeCreatedList(list)
    if list == nil then return true end
    local sizeOK, size = pcall(function() return list:size() end)
    if not sizeOK or type(size) ~= "number" or size < 0 then return false end

    local bodies = {}
    local allReadable = true
    for i = 0, size - 1 do
        local bodyOK, body = pcall(function() return list:get(i) end)
        if not bodyOK or body == nil then
            -- Do not abandon already-readable bodies because one Java list entry
            -- failed. Continue collecting and clean every body we can identify.
            allReadable = false
        else
            bodies[#bodies + 1] = body
        end
    end

    local allRemoved = allReadable
    for _, body in ipairs(bodies) do
        if not removeBodyVerified(body) then allRemoved = false end
    end
    return allRemoved
end

local function liveCompanionCount(bridge, registry)
    local found = {}
    if potentiallyLive(bridge.body) then found[bridge.body] = true end
    for body in pairs(registeredBodies) do if potentiallyLive(body) then found[body] = true end end

    local okBodies, bodies = pcall(registry.bodies)
    if okBodies and type(bodies) == "table" then
        for _, body in ipairs(bodies) do
            if potentiallyLive(body) then found[body] = true end
        end
    end

    pcall(function()
        local cell = getCell()
        local list = cell ~= nil and cell:getZombieList() or nil
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local body = list:get(i)
            if potentiallyLive(body) then
                local ours = false
                if type(registry.isBody) == "function" then
                    pcall(function() ours = registry.isBody(body) == true end)
                end
                if ours then found[body] = true end
            end
        end
    end)

    local count = 0
    for _ in pairs(found) do count = count + 1 end
    return count
end

local function humanizeSecondary(bridge, body)
    local previousApplied = bridge.applied
    local inventory = rawget(_G, "BridgeInventory")
    local originalGestureReset, suppressedGestureReset = nil, nil
    if type(inventory) == "table" and type(inventory.gestureReset) == "function" then
        originalGestureReset = inventory.gestureReset
        suppressedGestureReset = function() end
        inventory.gestureReset = suppressedGestureReset
    end

    local ok, err = pcall(bridge.humanize, body)

    -- Do not overwrite a different hook installed by another mod during humanization.
    if originalGestureReset ~= nil and inventory ~= nil then
        pcall(function()
            if inventory.gestureReset == suppressedGestureReset then
                inventory.gestureReset = originalGestureReset
            end
        end)
    end
    bridge.applied = previousApplied
    return ok, err
end

local function unhumanizeSecondary(bridge, body)
    local previousApplied = bridge.applied
    local ok, err = pcall(bridge.unhumanize, body)
    bridge.applied = previousApplied
    return ok, err
end

local function retainSecondaryForRecovery(bridge, body, mode)
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" or body == nil then
        return false, "persistent store or body unavailable"
    end
    local id = persistentId(body)
    if id == nil or id == 0 then return false, "persistent outfit ID unavailable" end
    local existing = bridge.store.dualCompanionBodyId
    if existing ~= nil and existing ~= id then
        return false, "another secondary identity is already saved"
    end
    -- A rollback can leave a partially humanized NPC in the world. Make one
    -- best-effort humanize recovery attempt before retaining it as a managed body.
    local humanizeOK, humanizeErr = humanizeSecondary(bridge, body)
    if not humanizeOK then
        print("[DualCompanion] WARNING: orphan humanize recovery failed: " .. tostring(humanizeErr))
    end
    local data = dataOf(body)
    if data ~= nil then
        data[MARK] = true
        data[MODE] = mode == "wait" and "wait" or "follow"
    end
    bridge.store.dualCompanionBodyId = id
    bridge.store.dualCompanionMode = mode == "wait" and "wait" or "follow"
    registeredBodies[body] = true
    states[body] = nil
    -- Best-effort reinstall. The persisted ID and weak registration remain even
    -- when an upstream API is temporarily unavailable; OnTick retries guards.
    if type(D.installLifecycleGuard) == "function" then pcall(D.installLifecycleGuard) end
    if type(D.installAdoptGuard) == "function" then pcall(D.installAdoptGuard) end
    if type(D.installCleanupGuards) == "function" then pcall(D.installCleanupGuards) end
    return true, id
end

function D.spawnSecond()
    local bridge = rawget(_G, "Bridge")
    local registry = rawget(_G, "BridgeCompanion")
    if type(bridge) ~= "table" or type(registry) ~= "table" or type(registry.bodies) ~= "function" then
        return false, "Stay With Me registry unavailable"
    end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    if type(bridge.store) ~= "table" then return false, "Stay With Me persistent store unavailable" end
    if bridge.store.dualCompanionBodyId ~= nil then
        return false, "a second companion is already saved (id " .. tostring(bridge.store.dualCompanionBodyId) .. "); load/find or remove it before spawning another"
    end
    local primaryAlive = false
    local aliveOK = type(bridge.alive) == "function"
        and pcall(function() primaryAlive = bridge.alive() == true end)
    if not aliveOK or not primaryAlive or not valid(bridge.body) then
        return false, "primary Stay With Me companion must be alive and readable first"
    end

    if type(registry.reset) == "function" then pcall(registry.reset) end
    local count = liveCompanionCount(bridge, registry)
    if count >= D.MAX_COMPANIONS then return false, "two live companions already exist" end

    if type(addZombiesInOutfit) ~= "function" then return false, "addZombiesInOutfit is unavailable" end
    if type(bridge.humanize) ~= "function" or type(bridge.unhumanize) ~= "function" then
        return false, "Stay With Me humanize API unavailable"
    end

    local player = ownerPlayer()
    if not valid(player) then return false, "owner player unavailable" end
    local vehicleOK, playerVehicle = pcall(function() return player:getVehicle() end)
    if not vehicleOK then return false, "cannot verify owner vehicle state; spawn cancelled safely" end
    if playerVehicle ~= nil then return false, "exit the vehicle before spawning companion 2" end
    local x, y, z = findSpawnSpot(player, bridge.body)
    if x == nil then return false, "no safe spawn square with enough companion spacing found near player" end

    local outfit = "Naked"
    pcall(function()
        if BridgeBanditsCompat ~= nil and type(BridgeBanditsCompat.outfit) == "function" then
            outfit = BridgeBanditsCompat.outfit() or "Naked"
        end
    end)
    local chance = 0
    pcall(function() if BridgeData ~= nil and BridgeData.isFemale(bridge.store) then chance = 100 end end)

    local list = nil
    local previousCreating = bridge.creating
    bridge.creating = true
    local addOK, addErr = pcall(function()
        list = addZombiesInOutfit(x, y, z, 1, outfit, chance, false, false, false, false, false, false, 1)
    end)
    bridge.creating = previousCreating
    if not addOK or list == nil then
        return false, "NPC creation failed: " .. tostring(addErr or "empty result")
    end

    local size = 0
    local sizeOK = pcall(function() size = list:size() end)
    if not sizeOK or size ~= 1 then
        local rolledBack = removeCreatedList(list)
        return false, rolledBack
            and "NPC creation must return exactly one body; unexpected/empty result rolled back"
            or "NPC creation returned an unexpected result; cleanup could not be verified, inspect the spawn square"
    end
    local body = nil
    local getOK = pcall(function() body = list:get(0) end)
    if not getOK or not valid(body) then
        local rolledBack = removeCreatedList(list)
        return false, rolledBack
            and "created NPC has no valid world square; spawn rolled back"
            or "created NPC is invalid and cleanup could not be verified; inspect the spawn square"
    end

    pcall(function() if BridgeVoice ~= nil and type(BridgeVoice.ensure) == "function" then BridgeVoice.ensure(body) end end)

    local humanOK, humanErr = humanizeSecondary(bridge, body)
    if not humanOK then
        unhumanizeSecondary(bridge, body)
        local rolledBack = removeBodyVerified(body)
        if not rolledBack then
            local retained, retainedId = retainSecondaryForRecovery(bridge, body, "wait")
            return false, "humanize failed; cleanup unverified; "
                .. (retained and ("orphan retained under saved ID " .. tostring(retainedId))
                    or ("recovery registration failed: " .. tostring(retainedId)))
                .. ": " .. tostring(humanErr)
        end
        return false, "humanize failed; spawned NPC rolled back: " .. tostring(humanErr)
    end

    -- The original spawn pipeline applies its saved outfit after humanize. Companion 2 has no separate
    -- appearance profile yet, so give it a normal random survivor outfit rather than leaving it naked.
    pcall(function()
        body:setDressInRandomOutfit(true)
        body:dressInRandomOutfit()
        body:setDressInRandomOutfit(false)
        body:resetModelNextFrame()
    end)

    local data = dataOf(body)
    if data == nil then
        unhumanizeSecondary(bridge, body)
        local rolledBack = removeBodyVerified(body)
        if not rolledBack then
            local retained, retainedId = retainSecondaryForRecovery(bridge, body, "wait")
            return false, "spawned NPC modData unavailable; cleanup unverified; "
                .. (retained and ("orphan retained under saved ID " .. tostring(retainedId))
                    or ("recovery registration failed: " .. tostring(retainedId)))
        end
        return false, "spawned NPC modData unavailable; spawn rolled back"
    end
    local secondId = persistentId(body)
    if secondId == nil or secondId == 0 then
        unhumanizeSecondary(bridge, body)
        local rolledBack = removeBodyVerified(body)
        return false, rolledBack and "spawned NPC has no persistent outfit ID; spawn rolled back"
            or "spawned NPC has no persistent outfit ID; cleanup unverified and cannot be safely registered"
    end
    data[MARK], data[MODE] = true, "follow"
    registeredBodies[body] = true
    states[body] = nil
    if type(registry.reset) == "function" then pcall(registry.reset) end

    local guardOK = D.installLifecycleGuard()
    local adoptOK = guardOK and D.installAdoptGuard()
    local cleanupOK = adoptOK and D.installCleanupGuards()
    if not guardOK or not adoptOK or not cleanupOK then
        unhumanizeSecondary(bridge, body)
        local rolledBack = removeBodyVerified(body)
        if rolledBack then
            data[MARK] = nil
            registeredBodies[body] = nil
            states[body] = nil
            if type(registry.reset) == "function" then pcall(registry.reset) end
            return false, "required lifecycle/adoption/cleanup guards unavailable; spawned NPC rolled back"
        end
        local retained, retainedId = retainSecondaryForRecovery(bridge, body, "wait")
        if type(registry.reset) == "function" then pcall(registry.reset) end
        return false, "required guards unavailable; cleanup unverified; "
            .. (retained and ("orphan retained under saved ID " .. tostring(retainedId))
                or ("recovery registration failed: " .. tostring(retainedId)))
    end

    bridge.store.dualCompanionBodyId = secondId
    bridge.store.dualCompanionMode = "follow"
    pcall(function() bridge.hideBody(body, false) end)
    print("[DualCompanion] second companion spawned and registered")
    return true, "second companion spawned; mode=follow"
end

function D.registerSecond()
    local bridge = rawget(_G, "Bridge")
    local registry = rawget(_G, "BridgeCompanion")
    if type(bridge) ~= "table" or type(registry) ~= "table" or type(registry.bodies) ~= "function" then
        return false, "Stay With Me registry unavailable"
    end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    if type(bridge.store) ~= "table" then return false, "Stay With Me persistent store unavailable" end
    local primaryAlive = false
    local aliveOK = type(bridge.alive) == "function"
        and pcall(function() primaryAlive = bridge.alive() == true end)
    if not aliveOK or not primaryAlive or not valid(bridge.body) then
        return false, "primary Stay With Me companion must be alive and readable before registering companion 2"
    end
    local count = liveCompanionCount(bridge, registry)
    if count ~= 2 then return false, "expected exactly two live companion bodies; found " .. tostring(count) end
    local ok, bodies = pcall(registry.bodies)
    if not ok or type(bodies) ~= "table" then return false, "could not read companion registry" end

    local candidate = nil
    for _, body in ipairs(bodies) do
        if body ~= bridge.body and valid(body) then candidate = body; break end
    end
    if candidate == nil then return false, "no second registered companion; this addon cannot spawn one" end

    local data = dataOf(candidate)
    if data == nil then return false, "second companion modData unavailable" end
    local candidateIdOK, candidateId = safePersistentId(candidate)
    if not candidateIdOK then return false, "second companion persistent outfit ID is unreadable" end
    local primaryIdOK, primaryId = safePersistentId(bridge.body)
    if not primaryIdOK or samePersistentId(candidateId, primaryId) then
        return false, "second companion identity conflicts with or cannot be compared to the primary identity"
    end
    local identityWorldOK, identityWorldCount, exactCandidate = inspectWorldIdentity(candidateId, candidate)
    if not identityWorldOK or identityWorldCount ~= 1 or not exactCandidate then
        return false, "second companion identity is not uniquely verifiable in the loaded world"
    end
    if bridge.store.dualCompanionBodyId ~= nil and not samePersistentId(bridge.store.dualCompanionBodyId, candidateId) then
        return false, "a different second companion ID is already saved"
    end
    local previousMarker, previousMode = data[MARK], data[MODE]
    data[MARK] = true
    if data[MODE] ~= "follow" and data[MODE] ~= "wait" and data[MODE] ~= "stay" then
        data[MODE] = "follow"
    end
    registeredBodies[candidate] = true
    states[candidate] = nil
    local guardOK = D.installLifecycleGuard()
    local adoptOK = guardOK and D.installAdoptGuard()
    local cleanupOK = adoptOK and D.installCleanupGuards()
    if not guardOK or not adoptOK or not cleanupOK then
        data[MARK], data[MODE] = previousMarker, previousMode
        registeredBodies[candidate] = nil
        states[candidate] = nil
        return false, "required lifecycle/adoption/cleanup guards unavailable; registration rolled back"
    end
    bridge.store.dualCompanionBodyId = candidateId
    bridge.store.dualCompanionMode = data[MODE]
    return true, "second companion registered; mode=" .. tostring(data[MODE])
end

local function resolveExactSecondary(bridge)
    if type(bridge) ~= "table" or type(bridge.store) ~= "table"
            or bridge.store.dualCompanionBodyId == nil then
        return nil, "secondary identity is not configured"
    end
    -- The actor registry proves uniqueness across the complete companion list.
    -- Never select the first matching wrapper: duplicate IDs or unreadable peers
    -- make ownership ambiguous and must block every state-changing API.
    if type(ActorRegistry) ~= "table" or type(ActorRegistry.resolve) ~= "function" then
        return nil, "actor identity registry unavailable"
    end
    local record, status = ActorRegistry.resolve(2)
    if status ~= "loaded" or type(record) ~= "table" or record.body == nil then
        return nil, "secondary identity is " .. tostring(status or "unavailable")
    end
    if record.body == bridge.body
            or not samePersistentId(record.persistentId, bridge.store.dualCompanionBodyId)
            or not valid(record.body) then
        return nil, "secondary identity validation failed"
    end
    registeredBodies[record.body] = true
    return record.body, nil, record
end

function D.setMode(slotOrBody, mode)
    if mode ~= "follow" and mode ~= "wait" and mode ~= "stay" then
        return false, "mode must be follow, wait, or stay"
    end

    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" then return false, "Stay With Me is not ready" end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    local target = slotOrBody
    if type(slotOrBody) == "number" then
        if slotOrBody ~= 2 then return false, "only companion slot 2 is managed by this addon" end
        local reason
        target, reason = resolveExactSecondary(bridge)
        if target == nil then return false, reason end
    else
        if target == nil or target == bridge.body or not isSavedSecondary(target, bridge) or not valid(target) then
            return false, "registered second companion not found; run DualCompanion.registerSecond()"
        end
        local exact, reason = resolveExactSecondary(bridge)
        if exact == nil or exact ~= target then return false, reason or "secondary identity is ambiguous" end
    end
    registeredBodies[target] = true
    local s = state(target)
    s.mode = mode
    bridge.store.dualCompanionMode = mode
    local data = dataOf(target)
    if data ~= nil then data[MODE] = mode end
    -- The update loop stops the path at the next neutral locomotion state;
    -- do not interrupt a climb/door/window action in the same tick as the command.
    return true, mode
end

function D.setFormationSlot(companionSlot, formationSlot)
    if companionSlot ~= 2 then return false, "only companion slot 2 is controlled by this addon" end
    if formationSlot ~= "left" and formationSlot ~= "right" and formationSlot ~= "rear" then
        return false, "formation slot must be left, right, or rear"
    end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return false, "Stay With Me persistent store unavailable"
    end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    if bridge.store.dualCompanionBodyId == nil then return false, "secondary companion identity is not saved" end
    local target, resolveError = resolveExactSecondary(bridge)
    if target == nil then return false, resolveError end
    local s = state(target)
    if formationSlot == "left" then
        s.formation.slot, s.formation.offsetSide, s.formation.offsetBack = "left", -D.SLOT_SIDE, D.SLOT_BACK
    elseif formationSlot == "rear" then
        s.formation.slot, s.formation.offsetSide, s.formation.offsetBack = "rear", 0, D.SLOT_BACK + 0.65
    else
        s.formation.slot, s.formation.offsetSide, s.formation.offsetBack = "right", D.SLOT_SIDE, D.SLOT_BACK
    end
    bridge.store.dualCompanionFormationSlot = formationSlot
    local data = dataOf(target)
    if data ~= nil then data.DualCompanionFormationSlot = formationSlot end
    return true, "formation=" .. formationSlot
end

-- A deliberately narrow first task executor: queued same-floor movement only.
-- It does not claim to execute Stay With Me work/jobs such as looting, farming,
-- crafting, combat, door operation, or inventory transfers.
function D.queueMoveTask(slot, x, y, z, label)
    if slot ~= 2 then return false, "only companion slot 2 is managed by this addon" end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return false, "Stay With Me persistent store unavailable"
    end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    x, y, z = finiteNumber(x), finiteNumber(y), finiteNumber(z)
    if x == nil or y == nil or z == nil
            or math.abs(x) > 1000000 or math.abs(y) > 1000000
            or z < -8 or z > 32 or z ~= math.floor(z) then
        return false, "move task requires finite world x/y and an integer floor z"
    end
    local body, resolveError = resolveExactSecondary(bridge)
    if body == nil then return false, resolveError or "secondary companion is not currently loaded" end
    local floorOK, bodyZ = pcall(function() return tonumber(body:getZ()) end)
    if not floorOK or finiteNumber(bodyZ) == nil then
        return false, "secondary floor is unreadable; move task rejected safely"
    end
    if math.abs(bodyZ - z) >= 1.0 then
        return false, "move task must target the companion's current floor; traversal is not implemented"
    end
    local s = state(body)
    if type(s) ~= "table" or type(s.task) ~= "table" or type(s.task.queue) ~= "table" then
        return false, "secondary task controller is unavailable or corrupt"
    end
    if #s.task.queue >= D.MAX_QUEUED_MOVE_TASKS then
        return false, "move task queue is full (maximum " .. tostring(D.MAX_QUEUED_MOVE_TASKS) .. ")"
    end
    s.task.queue[#s.task.queue + 1] = {
        kind = "move", x = x, y = y, z = z,
        label = type(label) == "string" and string.sub(label, 1, 48) or "Move",
    }
    s.task.revision = s.task.revision + 1
    s.task.status = "queued"
    s.mode = "follow"
    bridge.store.dualCompanionMode = "follow"
    local data = dataOf(body)
    if data ~= nil then data[MODE] = "follow" end
    return true, "queued move task (" .. tostring(#s.task.queue) .. "/" .. tostring(D.MAX_QUEUED_MOVE_TASKS) .. ")"
end

function D.cancelTasks(slot)
    if slot ~= 2 then return false, "only companion slot 2 is managed by this addon" end
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then
        return false, "Stay With Me persistent store unavailable"
    end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    local body, resolveError = resolveExactSecondary(bridge)
    if body == nil then return false, resolveError or "secondary companion is not currently loaded" end
    local s = state(body)
    if type(s) ~= "table" or type(s.task) ~= "table"
            or type(s.task.queue) ~= "table" or type(s.task.revision) ~= "number" then
        return false, "secondary task controller is unavailable or corrupt"
    end
    local actorRecord, actorStatus = ActorRegistry.resolve(2)
    if actorStatus ~= "loaded" or type(actorRecord) ~= "table" or actorRecord.body ~= body then
        return false, "secondary actor identity changed; task cancellation refused"
    end
    local runtime = D.TaskRuntime
    local runtimeCancelOK, runtimeCancelReason = true, nil
    if type(runtime) == "table" and type(runtime.cancel) == "function" then
        local callOK, cancelled, reason = pcall(runtime.cancel, 2,
            actorRecord.persistentId, actorRecord.generation, nil, "user")
        if not callOK or cancelled ~= true then
            runtimeCancelOK = false
            runtimeCancelReason = callOK and reason or cancelled
        end
    end
    -- Clear the movement queue even if an actor-owned handler reports a failed
    -- rollback. The return value still exposes that partial cleanup honestly.
    s.task.revision = s.task.revision + 1
    s.task.queue = {}
    s.task.active = nil
    s.task.status = runtimeCancelOK and "cancelled" or "cancelled-with-job-cleanup-error"
    if not busy(body) then cancelPath(body, s) end
    if not runtimeCancelOK then
        return false, "movement tasks cancelled; actor-owned job cleanup failed: "
            .. tostring(runtimeCancelReason or "unknown cancellation error")
    end
    return true, "movement and actor-owned tasks cancelled"
end

function D.removeSecond()
    local bridge = rawget(_G, "Bridge")
    local registry = rawget(_G, "BridgeCompanion")
    if type(bridge) ~= "table" then return false, "Stay With Me is not ready" end
    if type(registry) ~= "table" then registry = {} end
    if bridge.mp == true then return false, "this prototype is single-player only" end
    if type(bridge.unhumanize) ~= "function" then return false, "Stay With Me unhumanize API unavailable" end
    local target, resolveError = resolveExactSecondary(bridge)
    if target == nil then
        if type(bridge.store) == "table" and bridge.store.dualCompanionBodyId ~= nil then
            return false, resolveError or "secondary identity is not safely resolvable"
        end
        return false, "registered second companion not found"
    end
    local vehicleOK, targetVehicle = pcall(function() return target:getVehicle() end)
    if not vehicleOK then return false, "cannot verify companion vehicle state; removal cancelled safely" end
    if targetVehicle ~= nil then return false, "second companion must exit the vehicle before removal" end
    -- Do not unhumanize/remove a body while its action state is owned by
    -- climbing, doors/windows, combat, recovery, sleep, or an unreadable state.
    if busy(target) then
        return false, "second companion is busy with a non-locomotion action; removal deferred safely"
    end

    local data = dataOf(target)
    local savedId = type(bridge.store) == "table" and bridge.store.dualCompanionBodyId or nil
    local targetId = persistentId(target)
    if savedId == nil or targetId == nil or savedId ~= targetId then
        return false, "refusing removal: secondary persistent identity does not match saved identity"
    end
    local worldOK, worldCount, exactTarget = inspectWorldIdentity(targetId, target)
    if not worldOK or worldCount ~= 1 or not exactTarget then
        return false, "refusing removal: secondary is not uniquely verifiable in the loaded world"
    end
    cancelPath(target, state(target))
    local unhumanizeOK, unhumanizeErr = unhumanizeSecondary(bridge, target)
    if not unhumanizeOK then
        -- Never remove a body when Stay With Me failed to release its humanized
        -- state. Keep its saved identity and attempt to restore the human form.
        local restoreOK = humanizeSecondary(bridge, target)
        if data ~= nil then data[MARK], data[MODE] = true, "wait" end
        bridge.store.dualCompanionMode = "wait"
        registeredBodies[target] = true
        states[target] = nil
        return false, "unhumanize failed; removal cancelled; humanize rollback "
            .. (restoreOK and "succeeded" or "also failed") .. ": " .. tostring(unhumanizeErr)
    end
    pcall(function() target:removeFromSquare() end)
    pcall(function() target:removeFromWorld() end)
    -- Use the same strict identity inspector as spawn rollback. Any unreadable
    -- entry or duplicate persistent ID means removal is not proven.
    local verifyOK, remainingCount = inspectWorldIdentity(targetId, nil)
    local verified = verifyOK == true
    local present = not verified or remainingCount ~= 0
    if not verified or present then
        -- A failed world-list read can mean a chunk transition; absence is not proven.
        local restoreOK = humanizeSecondary(bridge, target)
        if not restoreOK then print("[DualCompanion] WARNING: removal rollback could not re-humanize secondary") end
        if data ~= nil then data[MARK], data[MODE] = true, "wait" end
        if type(bridge.store) == "table" then bridge.store.dualCompanionMode = "wait" end
        registeredBodies[target] = true
        states[target] = nil
        return false, "removal not verified; saved identity retained"
    end
    registeredBodies[target] = nil
    states[target] = nil
    if not clearSavedSecond(bridge, target, targetId) then
        if data ~= nil then data[MARK], data[MODE] = nil, nil end
        return false, "body removed, but saved identity could not be safely cleared; manual recovery required"
    end
    if data ~= nil then
        data[MARK], data[MODE], data.DualCompanionFormationSlot = nil, nil, nil
    end
    if type(registry.reset) == "function" then pcall(registry.reset) end
    print("[DualCompanion] second companion removed and verified absent from world list")
    return true, "second companion removed"
end

function D.status()
    local bridge = rawget(_G, "Bridge")
    local registry = rawget(_G, "BridgeCompanion")
    local total, secondary = 0, nil
    if type(bridge) == "table" then
        local registryForCount = type(registry) == "table" and registry or {}
        total = liveCompanionCount(bridge, registryForCount)
        local resolveError
        secondary, resolveError = resolveExactSecondary(bridge)
        D.lastIdentityResolutionError = secondary == nil and tostring(resolveError) or nil
    end
    local savedId = type(bridge) == "table" and type(bridge.store) == "table"
        and bridge.store.dualCompanionBodyId or nil
    local savedMode = type(bridge) == "table" and type(bridge.store) == "table"
        and bridge.store.dualCompanionMode or nil
    local mode = secondary ~= nil and state(secondary).mode or savedMode or "unregistered"
    local secondaryStatus = secondary ~= nil and "registered" or "not registered"
    local worldStatus = "no-saved-id"
    if savedId ~= nil then
        local worldOK, worldCount = inspectWorldIdentity(savedId, nil)
        if not worldOK then
            worldStatus = "unverified"
        elseif worldCount == 0 then
            worldStatus = "not-in-loaded-list"
        elseif worldCount == 1 then
            worldStatus = "one-match"
        else
            worldStatus = "duplicate-id:" .. tostring(worldCount)
        end
        if secondary == nil then
            local resolutionError = tostring(D.lastIdentityResolutionError or "")
            if worldOK and worldCount > 1
                    or resolutionError:find("ambiguous", 1, true) ~= nil then
                secondaryStatus = "ambiguous"
            elseif not worldOK
                    or resolutionError:find("unreadable", 1, true) ~= nil
                    or resolutionError:find("unavailable", 1, true) ~= nil then
                secondaryStatus = "unverified"
            else
                secondaryStatus = "saved-not-loaded"
            end
        end
    end
    local primaryId = type(bridge) == "table" and persistentId(bridge.body) or nil
    local controller = secondary ~= nil and state(secondary) or nil
    local controllerStatus = controller ~= nil and "per-body" or "not-loaded"
    return string.format("registry=%d; primaryId=%s; secondary=%s; savedId=%s; world=%s; mode=%s; controllers=%s; lifecycle=%s; adoption=%s; cleanup=%s",
        total, tostring(primaryId), secondaryStatus, tostring(savedId), worldStatus,
        mode, controllerStatus, D.lifecycleGuardInstalled == true and "on" or "off",
        D.adoptGuardInstalled == true and "on" or "off",
        D.cleanupGuardsInstalled == true and "on" or "off")
end

function D.installAdoptGuard()
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.adoptServerBody) ~= "function"
            or type(bridge.companionBodies) ~= "function" then
        return false
    end
    local original = bridge.adoptServerBody
    if original == D._adoptWrapper then
        D.adoptGuardInstalled = true
        return true
    end

    local wrapper = function(zombie, ...)
        -- A secondary body may appear in an adoption candidate path during
        -- chunk recovery or stale-body reconciliation. Never let the singleton
        -- adopter promote that exact saved identity into Bridge.body.
        if zombie ~= nil and zombie ~= bridge.body
                and (registeredBodies[zombie] == true or isSavedSecondary(zombie, bridge)) then
            D.lastAdoptBlockedId = persistentId(zombie)
            return false
        end
        local listFunction = bridge.companionBodies
        local filteredFunction = function(...)
            local list = listFunction(...)
            if type(list) ~= "table" then return list end
            local filtered = {}
            for _, record in ipairs(list) do
                local body = type(record) == "table" and record.z or nil
                -- Preserve only the exact secondary managed by this addon.
                -- A generic marker can belong to another NPC/mod.
                if body == nil or (registeredBodies[body] ~= true and not isSavedSecondary(body, bridge)) then
                    filtered[#filtered + 1] = record
                end
            end
            return filtered
        end
        bridge.companionBodies = filteredFunction
        local results = { pcall(original, zombie, ...) }
        if bridge.companionBodies == filteredFunction then bridge.companionBodies = listFunction end
        if not results[1] then error(results[2], 0) end
        local unpackFn = table.unpack or unpack
        return unpackFn(results, 2)
    end

    D._adoptOriginal = original
    D._adoptWrapper = wrapper
    bridge.adoptServerBody = wrapper
    D.adoptGuardInstalled = true
    return true
end

function D.installCleanupGuards()
    local bridge = rawget(_G, "Bridge")
    local bridgeData = rawget(_G, "BridgeData")
    if type(bridge) ~= "table" or type(bridgeData) ~= "table" then return false end
    D._cleanupWrappers = D._cleanupWrappers or {}

    local function wrapForeignCleanup(name)
        local original = bridge[name]
        if type(original) ~= "function" then return false end
        if original == D._cleanupWrappers[name] then return true end
        local wrapper = function(...)
            local originalForeign = bridgeData.foreign
            if type(originalForeign) ~= "function" then
                -- Without the foreign-body predicate we cannot prove the secondary is
                -- protected from this singleton cleanup pass. Fail closed.
                return false
            end
            local temporaryForeign = function(body, ...)
                if registeredBodies[body] == true or isSavedSecondary(body, bridge) then return true end
                return originalForeign(body, ...)
            end
            bridgeData.foreign = temporaryForeign
            local results = { pcall(original, ...) }
            -- Do not overwrite a hook installed by another mod while cleanup ran.
            if bridgeData.foreign == temporaryForeign then
                bridgeData.foreign = originalForeign
            end
            if not results[1] then error(results[2], 0) end
            local unpackFn = table.unpack or unpack
            return unpackFn(results, 2)
        end
        bridge[name] = wrapper
        D._cleanupWrappers[name] = wrapper
        return true
    end

    local function wrapDropStale()
        local original = bridge.dropStale
        if type(original) ~= "function" then return false end
        if original == D._cleanupWrappers.dropStale then return true end
        local wrapper = function(id, oid, x, y, z, ...)
            local candidates = {}
            for body in pairs(registeredBodies) do candidates[body] = true end
            local registry = rawget(_G, "BridgeCompanion")
            if type(registry) == "table" and type(registry.bodies) == "function" then
                local ok, bodies = pcall(registry.bodies)
                if ok and type(bodies) == "table" then
                    for _, body in ipairs(bodies) do
                        if registeredBodies[body] == true or isSavedSecondary(body, bridge) then candidates[body] = true end
                    end
                end
            end
            pcall(function()
                local cell = getCell()
                local list = cell ~= nil and cell:getZombieList() or nil
                if list ~= nil then
                    for i = 0, list:size() - 1 do
                        local body = list:get(i)
                        if registeredBodies[body] == true or isSavedSecondary(body, bridge) then candidates[body] = true end
                    end
                end
            end)
            -- The persisted ID is authoritative even when the weak registry and
            -- loaded-world scan temporarily cannot produce a candidate wrapper.
            -- Never let dropStale remove that exact identity by ID alone.
            local savedId = type(bridge.store) == "table" and bridge.store.dualCompanionBodyId or nil
            if savedId ~= nil and id ~= nil and id == savedId then return 0 end
            for body in pairs(candidates) do
                if valid(body) and (registeredBodies[body] == true or isSavedSecondary(body, bridge)) then
                    local bodyId, bodyOid, bx, by, bz = nil, nil, nil, nil, nil
                    pcall(function()
                        bodyId = body:getPersistentOutfitID()
                        bodyOid = body:getOnlineID()
                        bx, by, bz = body:getX(), body:getY(), body:getZ()
                    end)
                    if (id ~= nil and bodyId == id) or (oid ~= nil and bodyOid == oid) then
                        return 0
                    end
                    if x ~= nil and y ~= nil and z ~= nil and bx ~= nil
                            and math.abs(bz - z) < 1.0 and distance(bx, by, x, y) <= 2.0 then
                        -- Position fallback is ambiguous near the secondary; preserve it rather than risk deleting it.
                        return 0
                    end
                end
            end
            return original(id, oid, x, y, z, ...)
        end
        bridge.dropStale = wrapper
        D._cleanupWrappers.dropStale = wrapper
        return true
    end

    local sweepOK = wrapForeignCleanup("sweepStaleBodies")
    local restartOK = wrapForeignCleanup("restartPass")
    local dropOK = wrapDropStale()
    D.cleanupGuardsInstalled = sweepOK and restartOK and dropOK
    return D.cleanupGuardsInstalled
end

function D.installLifecycleGuard()
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.onZombieUpdate) ~= "function" then return false end
    local original = bridge.onZombieUpdate
    if original == D._lifecycleWrapper then
        D.lifecycleGuardInstalled = true
        return true
    end

    -- Keep Stay With Me's timed OnZombieUpdate event handler registered as-is.
    -- It calls Bridge.onZombieUpdate dynamically, so wrapping this function preserves
    -- the original event/profiler chain and also covers integrations calling this API.
    local wrapper = function(zombie)
        -- Do not query persistent IDs for every ordinary zombie update. Recovery
        -- is handled by OnZombieCreate and the throttled world-list refresh;
        -- the hot path must touch only bodies already registered by exact ID.
        if registeredBodies[zombie] == true and zombie ~= bridge.body then
            if valid(zombie) then
                local ok, err = pcall(updateSecondary, zombie)
                if not ok and D.lastError ~= tostring(err) then
                    D.lastError = tostring(err)
                    print("[DualCompanion] secondary update error: " .. tostring(err))
                end
                return
            end
            local dead = false
            pcall(function() dead = zombie:isDead() == true end)
            if dead then
                -- Do not erase the saved slot from a stale/de-loaded Java object.
                local hasSquare = false
                pcall(function() hasSquare = zombie:getCurrentSquare() ~= nil end)
                if hasSquare then clearSavedSecond(bridge, zombie) end
                local data = dataOf(zombie)
                if data ~= nil then data[MARK], data[MODE], data.DualCompanionFormationSlot = nil, nil, nil end
                registeredBodies[zombie] = nil
                states[zombie] = nil
                return original(zombie)
            end
            -- A live body without a loaded square is likely in a chunk transition; keep its
            -- persistent registration and do not let the singleton handler release it.
            return
        end
        return original(zombie)
    end

    D._lifecycleWrapper = wrapper
    D._lifecycleOriginal = original
    bridge.onZombieUpdate = wrapper
    D.lifecycleGuardInstalled = true
    return true
end

function D.installRadialIntegration()
    if D.radialIntegrationInstalled == true then return true end
    local radial = rawget(_G, "BridgeRadial")
    if type(radial) ~= "table" or type(radial.topEntries) ~= "function"
            or type(radial.ringEntries) ~= "function" or type(radial.showRing) ~= "function" then
        return false
    end

    local originalTop = radial.topEntries
    local originalRing = radial.ringEntries
    local topWrapper = function(playerNum)
        local topOK, entries = pcall(originalTop, playerNum)
        if not topOK then
            print("[DualCompanion] radial top-menu adapter error: " .. tostring(entries))
            entries = {}
        end
        if type(entries) ~= "table" then entries = {} end
        local bridge = rawget(_G, "Bridge")
        if type(bridge) == "table" and type(bridge.store) == "table" then
            entries[#entries + 1] = {
                label = "Companion 2",
                icon = radial.ICONS and (radial.ICONS.keep or radial.ICONS.follow) or nil,
                run = function()
                    local ok, err = pcall(radial.showRing, "dualcompanion", playerNum)
                    if not ok then print("[DualCompanion] radial submenu error: " .. tostring(err)) end
                end
            }
        end
        return entries
    end

    local function actionEntry(label, icon, action)
        return {
            label = label,
            icon = icon,
            run = function()
                local callOK, ok, message = pcall(action)
                if not callOK then
                    ok, message = false, ok
                end
                if not ok then
                    local player = ownerPlayer()
                    pcall(function()
                        if player ~= nil and HaloTextHelper ~= nil then
                            HaloTextHelper.addBadText(player, tostring(message or "Companion 2 action failed"))
                        end
                    end)
                end
                print("[DualCompanion] " .. tostring(message or (ok and "ok" or "action failed")))
            end
        }
    end

    local ringWrapper = function(ring, playerNum)
        if ring ~= "dualcompanion" then
            local ringOK, result = pcall(originalRing, ring, playerNum)
            if not ringOK then
                print("[DualCompanion] radial ring adapter error: " .. tostring(result))
                return {}
            end
            return result
        end
        local entries = {}
        local bridge = rawget(_G, "Bridge")
        local saved = type(bridge) == "table" and type(bridge.store) == "table"
            and bridge.store.dualCompanionBodyId ~= nil

        entries[#entries + 1] = actionEntry("Status",
            radial.ICONS and radial.ICONS.fallback,
            function() return true, D.status() end)

        if not saved then
            entries[#entries + 1] = actionEntry("Spawn second companion",
                radial.ICONS and radial.ICONS.call,
                function() return D.spawnSecond() end)
            entries[#entries + 1] = actionEntry("Register existing companion",
                radial.ICONS and radial.ICONS.keep,
                function() return D.registerSecond() end)
        else
            entries[#entries + 1] = actionEntry("Follow",
                radial.ICONS and radial.ICONS.follow,
                function() return D.setMode(2, "follow") end)
            entries[#entries + 1] = actionEntry("Wait",
                radial.ICONS and radial.ICONS.wait,
                function() return D.setMode(2, "wait") end)
            entries[#entries + 1] = actionEntry("Stay",
                radial.ICONS and radial.ICONS.keep,
                function() return D.setMode(2, "stay") end)
            local seatResolver = D.SeatResolver
            if type(seatResolver) == "table"
                    and type(seatResolver.enqueueSitSeat) == "function"
                    and type(seatResolver.stand) == "function" then
                local stateOK, actorState = pcall(D.getControllerState, 2)
                local jobs = stateOK and type(actorState) == "table"
                    and type(actorState.task) == "table" and actorState.task.jobs or nil
                if type(jobs) == "table" and jobs.activeKind == "sitSeat" then
                    entries[#entries + 1] = actionEntry("Stand up",
                        radial.ICONS and radial.ICONS.keep,
                        function() return seatResolver.stand(2) end)
                else
                    entries[#entries + 1] = actionEntry("Sit on nearest chair",
                        radial.ICONS and radial.ICONS.keep,
                        function() return seatResolver.enqueueSitSeat(2) end)
                end
            end
            local simLife = D.SimLife
            if type(simLife) == "table" and type(simLife.setAutonomy) == "function"
                    and type(simLife.isAutonomyEnabled) == "function" then
                local enabledOK, enabled = pcall(simLife.isAutonomyEnabled, 2)
                if enabledOK then
                    entries[#entries + 1] = actionEntry(
                        enabled and "Disable Sim Life autonomy" or "Enable Sim Life autonomy",
                        radial.ICONS and radial.ICONS.keep,
                        function() return simLife.setAutonomy(2, not enabled) end)
                end
            end
            entries[#entries + 1] = actionEntry("Formation: Left",
                radial.ICONS and radial.ICONS.follow,
                function() return D.setFormationSlot(2, "left") end)
            entries[#entries + 1] = actionEntry("Formation: Right",
                radial.ICONS and radial.ICONS.follow,
                function() return D.setFormationSlot(2, "right") end)
            entries[#entries + 1] = actionEntry("Formation: Rear",
                radial.ICONS and radial.ICONS.follow,
                function() return D.setFormationSlot(2, "rear") end)
            entries[#entries + 1] = actionEntry("Remove companion 2",
                radial.ICONS and radial.ICONS.stopWork,
                function() return D.removeSecond() end)
        end
        return entries
    end

    D._radialTopOriginal, D._radialRingOriginal = originalTop, originalRing
    D._radialTopWrapper, D._radialRingWrapper = topWrapper, ringWrapper
    radial.topEntries = topWrapper
    radial.ringEntries = ringWrapper
    D.radialIntegrationInstalled = true
    return true
end

local function patchTick()
    pcall(D.installRadialIntegration)
    refreshRegistered(false)
    -- Do not gate hook installation on a live weak registration. Stay With Me
    -- may initialize after this addon, and a saved secondary can be off-chunk;
    -- adoption/cleanup guards must still be retried before that body is seen.
    local ok, err = pcall(D.installLifecycleGuard)
    local adoptOK, adoptErr = pcall(D.installAdoptGuard)
    local cleanupOK, cleanupErr = pcall(D.installCleanupGuards)
    if (not ok or not adoptOK or not cleanupOK or not D.lifecycleGuardInstalled
            or not D.adoptGuardInstalled or not D.cleanupGuardsInstalled)
            and D.lastPatchError ~= tostring(err or adoptErr or cleanupErr or "guard unavailable") then
        D.lastPatchError = tostring(err or adoptErr or cleanupErr or "guard unavailable")
        print("[DualCompanion] lifecycle/adoption/cleanup patch error: " .. D.lastPatchError)
    end
end

local function onZombieCreate(zombie)
    local bridge = rawget(_G, "Bridge")
    if type(bridge) ~= "table" or type(bridge.store) ~= "table" then return end
    local savedId = bridge.store.dualCompanionBodyId
    if savedId == nil or persistentId(zombie) ~= savedId then return end

    local restoredMode = restoreSecondaryMode(bridge, zombie)
    if restoredMode == nil then return end
    registeredBodies[zombie] = true
    states[zombie] = nil
    pcall(D.installLifecycleGuard)
    pcall(D.installAdoptGuard)
    pcall(D.installCleanupGuards)
end

-- Install cleanup/adoption protection as soon as the original module APIs exist.
-- These wrappers also recognize the persistent ModData marker before the runtime registry is rebuilt.
pcall(D.installAdoptGuard)
pcall(D.installCleanupGuards)
pcall(D.installRadialIntegration)

if Events ~= nil then
    if Events.OnZombieCreate ~= nil then Events.OnZombieCreate.Add(onZombieCreate) end
    if Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(function()
            refreshRegistered(true)
            pcall(D.installRadialIntegration)
            local simLife = D.SimLife
            if type(simLife) == "table" and type(simLife.initializeSavedProfiles) == "function" then
                local lifeOK, initialized, detail = pcall(simLife.initializeSavedProfiles)
                if not lifeOK then
                    print("[DualCompanion] Sim Life profile initialization failed: " .. tostring(initialized))
                elseif initialized == false then
                    print("[DualCompanion] Sim Life profiles deferred: " .. tostring(detail))
                end
            end
            patchTick()
        end)
    end
    if Events.OnTick ~= nil then Events.OnTick.Add(patchTick) end
end

print("[DualCompanion] loaded " .. D.VERSION .. " (experimental B42.23 addon)")
