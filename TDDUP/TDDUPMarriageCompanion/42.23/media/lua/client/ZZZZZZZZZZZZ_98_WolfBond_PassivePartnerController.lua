-- WolfBond R13X7
-- Lightweight reciprocal controller for the temporarily inactive original player.
-- It is deliberately NOT registered as a WolfCompanion member/brain.

WolfBond = WolfBond or {}
WolfBond.PassivePartner = WolfBond.PassivePartner or {}
local PP = WolfBond.PassivePartner

PP.VERSION = "r13x8-reciprocal-passive-stay-follow"
PP.state = PP.state or {
    active = false,
    actor = nil,
    target = nil,
    mode = nil,
    sourceOrder = nil,
    brain = nil,
    lastUpdateTick = -9999,
    lastPathTick = -9999,
    lastTargetX = nil,
    lastTargetY = nil,
    lastActorX = nil,
    lastActorY = nil,
    lastProgressTick = -9999,
    pathCooldownUntil = -9999,
    ownsMovement = false,
    ownsPathAction = false,
    waitingForActionLogged = false,
    followEngaged = false,
    lastHoldLogTick = -9999,
}

local function log(msg)
    print("[WolfBond PassivePartner R13X7] " .. tostring(msg))
end

local function actorName(ch)
    if not ch then return "nil" end
    local value = nil
    pcall(function()
        local d = ch.getDescriptor and ch:getDescriptor() or nil
        if d and d.getForename then value = d:getForename() end
        if (not value or value == "") and ch.getUsername then value = ch:getUsername() end
    end)
    return tostring(value or ch)
end

local function coreState()
    return TDDUPCompanionCore and TDDUPCompanionCore.state or nil
end

local function privateAPI()
    return TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
end

local function currentTick()
    local st = coreState()
    return tonumber(st and st.tick or 0) or 0
end

local function queueSize(ch)
    if not ch or not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then
        return 0
    end
    local q = nil
    pcall(function() q = ISTimedActionQueue.getTimedActionQueue(ch) end)
    if q and q.queue and type(q.queue) == "table" then
        return #q.queue
    end
    return 0
end

local function distance(a, b)
    local P = privateAPI()
    if P and type(P.dist2) == "function" then
        local value = nil
        pcall(function() value = P.dist2(a, b) end)
        if tonumber(value) then return tonumber(value) end
    end
    if not a or not b then return 9999 end
    local ax, ay, bx, by = 0, 0, 0, 0
    pcall(function()
        ax, ay = a:getX(), a:getY()
        bx, by = b:getX(), b:getY()
    end)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function cancelOwnedMovement(reason)
    local s = PP.state
    local actor = s.actor
    if not actor then return end

    local P = privateAPI()

    if s.ownsPathAction == true and ISTimedActionQueue and ISTimedActionQueue.clear then
        -- Only clear the queue when this controller itself issued the path action.
        pcall(function() ISTimedActionQueue.clear(actor) end)
    end

    pcall(function()
        if actor.getPathFindBehavior2 then
            local behavior = actor:getPathFindBehavior2()
            if behavior and behavior.cancel then behavior:cancel() end
        end
    end)
    pcall(function() if actor.setPath2 then actor:setPath2(nil) end end)

    -- The normal follower uses the Java manual-movement bridge when available.
    -- Clearing only Lua AI vars does NOT clear Java's playerMoveDir. A zero vector
    -- is the bridge's native stop command and clears playerMoveDir/strafe/justMoved.
    pcall(function()
        if type(TDDUPCompanionManualMove) == "function" then
            TDDUPCompanionManualMove(actor, 0.0, 0.0, false, false, true)
        end
    end)

    if P and type(P.clearAIControls) == "function" then
        pcall(P.clearAIControls, actor)
    end

    pcall(function() if actor.setAutoWalk then actor:setAutoWalk(false) end end)
    pcall(function() if actor.setMoving then actor:setMoving(false) end end)
    pcall(function() if actor.setRunning then actor:setRunning(false) end end)
    pcall(function() if actor.setSprinting then actor:setSprinting(false) end end)
    pcall(function() if actor.setJustMoved then actor:setJustMoved(false) end end)
    pcall(function() if actor.setMoveDelta then actor:setMoveDelta(0.0) end end)
    pcall(function() if actor.setVariable then actor:setVariable("bMoving", false) end end)
    pcall(function() if actor.setVariable then actor:setVariable("bRunning", false) end end)
    pcall(function() if actor.setVariable then actor:setVariable("bSprinting", false) end end)
    pcall(function() if actor.setVariable then actor:setVariable("TDDUP_ManualMovement", false) end end)

    s.ownsMovement = false
    s.ownsPathAction = false
    s.lastPathTick = -9999
    s.pathCooldownUntil = currentTick() + 5

    log("movement released actor=" .. actorName(actor)
        .. " reason=" .. tostring(reason or "unknown"))
end

local function sourceMode(order)
    order = string.lower(tostring(order or "follow"))
    if order == "relax" or order == "stay" or order == "hold"
        or order == "guard" or order == "stay_hold" then
        return "stay_hold"
    end
    return "follow"
end

local function savedPassiveOrder(actor)
    if not actor or not actor.getModData then return nil end
    local value = nil
    pcall(function()
        local md = actor:getModData()
        value = md and md.WolfBondPassivePartnerOrder or nil
    end)
    value = string.lower(tostring(value or ""))
    if value == "stay" or value == "follow" then return value end
    return nil
end

local function persistPassiveOrder(actor, order)
    if not actor or not actor.getModData then return end
    pcall(function()
        local md = actor:getModData()
        if md then md.WolfBondPassivePartnerOrder = order end
    end)
end

function PP.start(actor, target, sourceOrder, reason)
    if not actor or not target then return false, "missing_actor" end

    if PP.state.active == true then
        PP.stop("restart")
    end

    local s = PP.state
    local remembered = savedPassiveOrder(actor)
    if remembered then sourceOrder = remembered end

    s.active = true
    s.hf97VehicleHeld = false
    s.actor = actor
    s.target = target
    s.sourceOrder = string.lower(tostring(sourceOrder or "follow"))
    s.mode = sourceMode(s.sourceOrder)
    local initialOrder = s.mode == "stay_hold" and "stay" or "follow"
    s.brain = {
        order = initialOrder,
        requestedOrder = initialOrder,
        targetPlayer = target,
        targetZombie = nil,
        path = nil,
        pathTarget = nil,
        currentTask = nil,
        lastAction = "reciprocal-passive-start",
    }
    s.lastUpdateTick = -9999
    s.lastPathTick = -9999
    s.lastTargetX = nil
    s.lastTargetY = nil
    s.lastActorX = nil
    s.lastActorY = nil
    s.lastProgressTick = currentTick()
    s.pathCooldownUntil = -9999
    s.ownsMovement = false
    s.ownsPathAction = false
    s.waitingForActionLogged = false
    s.followEngaged = false
    s.lastHoldLogTick = -9999

    pcall(function()
        actor:setNpc(true)
        if actor.setIgnoreMovement then actor:setIgnoreMovement(false) end
        if actor.setZombiesDontAttack then actor:setZombiesDontAttack(true) end
    end)

    if s.mode == "follow" then
        pcall(function() actor:setBlockMovement(false) end)
    else
        -- A legacy Relax order is migrated to a simple Stay-like reciprocal hold.
        if queueSize(actor) <= 0 then
            pcall(function() actor:setBlockMovement(true) end)
        else
            pcall(function() actor:setBlockMovement(false) end)
        end
    end

    log("PASSIVE_PARTNER_START actor=" .. actorName(actor)
        .. " target=" .. actorName(target)
        .. " sourceOrder=" .. tostring(s.sourceOrder)
        .. " mode=" .. tostring(s.mode)
        .. " queue=" .. tostring(queueSize(actor))
        .. " reason=" .. tostring(reason or "switch"))

    return true, s.mode
end

function PP.setOrder(order, reason)
    local s = PP.state
    if s.active ~= true or not s.actor or not s.target then
        return false, "passive_partner_inactive"
    end

    local normalized = string.lower(tostring(order or "follow"))
    if normalized == "hold" or normalized == "guard" or normalized == "stay_hold" or normalized == "relax" then
        normalized = "stay"
    elseif normalized ~= "follow" and normalized ~= "stay" then
        return false, "unsupported_order:" .. tostring(normalized)
    end

    local nextMode = normalized == "stay" and "stay_hold" or "follow"
    if nextMode ~= s.mode and (s.ownsMovement == true or s.ownsPathAction == true) then
        cancelOwnedMovement("passive_order_change")
    end

    s.sourceOrder = normalized
    s.mode = nextMode
    s.followEngaged = false
    s.waitingForActionLogged = false
    s.pathCooldownUntil = currentTick() + 2
    persistPassiveOrder(s.actor, normalized)

    if s.brain then
        s.brain.order = normalized
        s.brain.requestedOrder = normalized
        s.brain.targetPlayer = s.target
        s.brain.targetZombie = nil
        s.brain.path = nil
        s.brain.pathTarget = nil
        s.brain.currentTask = nil
        s.brain.lastAction = normalized == "stay" and "reciprocal-stay" or "reciprocal-follow"
    end

    if normalized == "stay" then
        -- Do not clear a vanilla action/state.  If the inactive partner is sitting,
        -- resting, reading, etc., Stay simply prevents AI locomotion from replacing it.
        if queueSize(s.actor) <= 0 then
            pcall(function() s.actor:setBlockMovement(true) end)
        else
            pcall(function() s.actor:setBlockMovement(false) end)
        end
        pcall(function()
            if s.actor.setRunning then s.actor:setRunning(false) end
            if s.actor.setSprinting then s.actor:setSprinting(false) end
        end)
    else
        pcall(function() s.actor:setBlockMovement(false) end)
    end

    log("PASSIVE_ORDER actor=" .. actorName(s.actor)
        .. " target=" .. actorName(s.target)
        .. " order=" .. normalized
        .. " mode=" .. tostring(s.mode)
        .. " queue=" .. tostring(queueSize(s.actor))
        .. " reason=" .. tostring(reason or "command"))

    return true, normalized
end

function PP.getOrder()
    local s = PP.state
    if s.active ~= true then return nil end
    return s.mode == "stay_hold" and "stay" or "follow"
end

function PP.stop(reason)
    local s = PP.state
    if s.active ~= true then return false, "not_active" end

    local actor = s.actor
    local nav=rawget(_G,"TDDUPTraversalAssistNative")
    if nav and nav.releaseLocalFollow and actor then nav.releaseLocalFollow(actor) end
    if s.ownsMovement == true or s.ownsPathAction == true then
        cancelOwnedMovement(reason or "stop")
    else
        local P = privateAPI()
        if P and actor and type(P.clearAIControls) == "function" then
            pcall(P.clearAIControls, actor)
        end
    end

    pcall(function()
        if actor then
            actor:setBlockMovement(false)
            if actor.setZombiesDontAttack then actor:setZombiesDontAttack(false) end
        end
    end)

    log("PASSIVE_PARTNER_STOP actor=" .. actorName(actor)
        .. " target=" .. actorName(s.target)
        .. " mode=" .. tostring(s.mode)
        .. " reason=" .. tostring(reason or "stop"))

    s.active = false
    s.actor = nil
    s.target = nil
    s.mode = nil
    s.sourceOrder = nil
    s.brain = nil
    s.ownsMovement = false
    s.ownsPathAction = false
    s.waitingForActionLogged = false
    s.followEngaged = false
    s.lastHoldLogTick = -9999
    return true, "stopped"
end

local function updateStayHold()
    local s = PP.state
    local actor = s.actor
    if not actor then return end

    local q = queueSize(actor)
    if q > 0 then
        -- Preserve anything the former player was already doing.
        pcall(function() actor:setBlockMovement(false) end)
        return
    end

    if s.ownsMovement == true or s.ownsPathAction == true then
        cancelOwnedMovement("stay_hold")
    end

    pcall(function()
        actor:setBlockMovement(true)
        if actor.setRunning then actor:setRunning(false) end
        if actor.setSprinting then actor:setSprinting(false) end
    end)
end

local function updateFollow()
    local s = PP.state
    local actor = s.actor
    local target = s.target
    local P = privateAPI()
    local st = coreState()
    if not actor or not target or not P or not st then return end

    local nav=rawget(_G,"TDDUPTraversalAssistNative")
    if nav and nav.updateLocalFollow and (queueSize(actor)==0 or nav.ownsLocalFollow(actor)) then
        local ok,handled=pcall(nav.updateLocalFollow,actor,s.brain,target)
        if ok and handled then return end
        if not ok and nav.releaseLocalFollow then nav.releaseLocalFollow(actor) end
    end
    pcall(function() actor:setBlockMovement(false) end)

    -- Ownership swap itself must never erase a real action the former player
    -- was performing. Wait for it, then start the tether.
    local q = queueSize(actor)
    if q > 0 and s.ownsPathAction ~= true then
        if s.waitingForActionLogged ~= true then
            s.waitingForActionLogged = true
            log("FOLLOW_WAIT actor=" .. actorName(actor)
                .. " queue=" .. tostring(q)
                .. " reason=preexisting_action")
        end
        return
    end
    if q <= 0 then s.waitingForActionLogged = false end

    local tick = currentTick()
    local defaults = TDDUPCompanionCore.DEFAULTS or {}

    -- R13X7B hysteresis:
    --   start following only after the partner is clearly outside the comfort band;
    --   once moving, stop a little closer than the old followDistance.
    -- This prevents 2.70 <-> 2.71 threshold chatter/orbiting.
    local desiredDistance = tonumber(defaults.followDistance or 2.70) or 2.70
    local stopDistance = math.max(1.75, desiredDistance - 0.30)
    local startDistance = math.max(stopDistance + 0.75, desiredDistance + 0.65)
    local runDistance = math.max(
        startDistance + 0.35,
        tonumber(defaults.followRunDistance or 4.25) or 4.25
    )
    local pathOnlyDistance = tonumber(defaults.followPathOnlyDistance or 6.00) or 6.00
    local d = distance(actor, target)

    local ax, ay = nil, nil
    pcall(function() ax, ay = actor:getX(), actor:getY() end)
    if ax and ay then
        if s.lastActorX == nil or math.abs(ax - s.lastActorX) > 0.15
            or math.abs(ay - s.lastActorY) > 0.15 then
            s.lastActorX, s.lastActorY = ax, ay
            s.lastProgressTick = tick
        end
    end

    -- Not currently following: remain completely still until the target leaves
    -- the wider start boundary. This is the dead band.
    if s.followEngaged ~= true then
        if d <= startDistance then
            if s.ownsMovement == true or s.ownsPathAction == true then
                cancelOwnedMovement("follow_hold")
            else
                -- Keep Java's manual movement vector pinned to zero while holding.
                pcall(function()
                    if type(TDDUPCompanionManualMove) == "function" then
                        TDDUPCompanionManualMove(actor, 0.0, 0.0, false, false, true)
                    end
                end)
                if type(P.clearAIControls) == "function" then
                    pcall(P.clearAIControls, actor)
                end
                pcall(function()
                    if actor.setRunning then actor:setRunning(false) end
                    if actor.setSprinting then actor:setSprinting(false) end
                    if actor.setJustMoved then actor:setJustMoved(false) end
                end)
            end

            s.brain.lastAction = "follow-hold"

            if tick - (tonumber(s.lastHoldLogTick or -9999) or -9999) >= 180 then
                s.lastHoldLogTick = tick
                log("HOLD actor=" .. actorName(actor)
                    .. " target=" .. actorName(target)
                    .. " d=" .. string.format("%.2f", d)
                    .. " start=" .. string.format("%.2f", startDistance)
                    .. " stop=" .. string.format("%.2f", stopDistance))
            end
            return
        end

        s.followEngaged = true
        log("FOLLOW_ENGAGE actor=" .. actorName(actor)
            .. " target=" .. actorName(target)
            .. " d=" .. string.format("%.2f", d)
            .. " start=" .. string.format("%.2f", startDistance))
    end

    -- Once engaged, walk all the way into the inner stop band before releasing.
    if d <= stopDistance then
        if s.ownsMovement == true or s.ownsPathAction == true then
            cancelOwnedMovement("follow_band_reached")
        else
            pcall(function()
                if type(TDDUPCompanionManualMove) == "function" then
                    TDDUPCompanionManualMove(actor, 0.0, 0.0, false, false, true)
                end
            end)
            if type(P.clearAIControls) == "function" then
                pcall(P.clearAIControls, actor)
            end
        end

        s.followEngaged = false
        s.pathCooldownUntil = tick + 10
        s.brain.lastAction = "follow-hold"
        log("FOLLOW_HOLD actor=" .. actorName(actor)
            .. " target=" .. actorName(target)
            .. " d=" .. string.format("%.2f", d)
            .. " reengage=" .. string.format("%.2f", startDistance))
        return
    end

    if tick < (tonumber(s.pathCooldownUntil or -9999) or -9999) then
        return
    end

    local running = d > runDistance
    local targetRunning = false
    local targetSprinting = false
    pcall(function()
        if target.isRunning then targetRunning = target:isRunning() == true end
        if target.isSprinting then targetSprinting = target:isSprinting() == true end
    end)
    running = running or targetRunning or targetSprinting

    local tx, ty, tz = nil, nil, nil
    pcall(function()
        tx, ty, tz = target:getX(), target:getY(), target:getZ()
    end)
    if not tx or not ty or not tz then return end

    local pathOnly = d > pathOnlyDistance
    local steered = false

    if not pathOnly and type(P.applyAISteerToward) == "function" then
        local ok, result = pcall(
            P.applyAISteerToward, actor, tx, ty, running, false
        )
        steered = ok and result == true
        if steered then
            s.ownsMovement = true
            s.ownsPathAction = false
            s.brain.lastAction = running and "run-follow-manual" or "manual-follow"
        end
    end

    if pathOnly or not steered then
        local targetDrift = 9999
        if s.lastTargetX ~= nil and s.lastTargetY ~= nil then
            targetDrift = math.max(
                math.abs(tx - s.lastTargetX),
                math.abs(ty - s.lastTargetY)
            )
        end

        local age = tick - (tonumber(s.lastPathTick or -9999) or -9999)
        local noProgress = tick - (tonumber(s.lastProgressTick or tick) or tick)

        if s.ownsPathAction == true and noProgress >= 45 then
            cancelOwnedMovement("follow_no_progress")
            s.pathCooldownUntil = tick + 9
            s.brain.lastAction = "path-stall-reset"
            return
        end

        if s.ownsPathAction ~= true or targetDrift >= 2.0 or age >= 30 then
            if type(P.tryPathToLocation) == "function" then
                local ok, result = pcall(
                    P.tryPathToLocation, actor, tx, ty, tz, running, false
                )
                if ok and result == true then
                    s.ownsMovement = true
                    s.ownsPathAction = true
                    s.lastPathTick = tick
                    s.lastTargetX, s.lastTargetY = tx, ty
                    s.lastProgressTick = tick
                    s.brain.lastAction = "path-follow"
                end
            end
        end
    end

    if (tick - (tonumber(s.lastUpdateTick or -9999) or -9999)) >= 90 then
        s.lastUpdateTick = tick
        log("FOLLOW actor=" .. actorName(actor)
            .. " target=" .. actorName(target)
            .. " d=" .. string.format("%.2f", d)
            .. " running=" .. tostring(running)
            .. " pathOnly=" .. tostring(pathOnly)
            .. " action=" .. tostring(s.brain.lastAction))
    end
end

function PP.update(activeControlledActor)
    local s = PP.state
    if s.active ~= true then return end
    if RR and RR.Household and RR.Household.isHeld(s.actor) then return end

    if activeControlledActor and s.target ~= activeControlledActor then
        return
    end

    local av,tv=nil,nil
    pcall(function() av=s.actor and s.actor:getVehicle(); tv=s.target and s.target:getVehicle() end)
    if av or tv then
        -- Reciprocal controller has no boarding/exit pipeline. Do not path into a vehicle.
        if not s.hf97VehicleHeld then
            local nav=rawget(_G,"TDDUPTraversalAssistNative")
            if nav and nav.releaseLocalFollow and s.actor then pcall(nav.releaseLocalFollow,s.actor) end
            if s.ownsMovement or s.ownsPathAction then cancelOwnedMovement("vehicle_hold") end
            s.hf97VehicleHeld=true
        end
        return
    end
    if s.hf97VehicleHeld then
        s.hf97VehicleHeld=false
        s.followEngaged=false
    end
    if s.mode == "stay_hold" then
        local nav=rawget(_G,"TDDUPTraversalAssistNative")
        if nav and nav.releaseLocalFollow and s.actor then nav.releaseLocalFollow(s.actor) end
        updateStayHold()
    else
        updateFollow()
    end
end

function PP.status()
    local s = PP.state
    log("STATUS active=" .. tostring(s.active)
        .. " actor=" .. actorName(s.actor)
        .. " target=" .. actorName(s.target)
        .. " mode=" .. tostring(s.mode)
        .. " sourceOrder=" .. tostring(s.sourceOrder)
        .. " ownsMovement=" .. tostring(s.ownsMovement)
        .. " ownsPathAction=" .. tostring(s.ownsPathAction)
        .. " followEngaged=" .. tostring(s.followEngaged)
        .. " queue=" .. tostring(queueSize(s.actor)))
    return s.active == true
end

function WolfBondPassivePartnerStatus()
    return PP.status()
end

log("loaded " .. PP.VERSION
    .. " reciprocalFollow=true"
    .. " reciprocalStay=true"
    .. " hysteresis=true"
    .. " javaManualStop=true"
    .. " legacyRelaxMigratesToStay=true"
    .. " stayMode=hold_preserve_action"
    .. " companionRegistry=false"
    .. " combat=false"
    .. " vehicle=hold_no_path")
