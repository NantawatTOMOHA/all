-- WolfBond R14P9A2
-- Surgical wrapper around R13X7B PassivePartner.
-- R13X7B itself is intentionally left byte-identical.
--
-- Evidence from R14P9A:
--   PASSIVE_PARTNER_START queue=0
--   later FOLLOW_WAIT queue=1 reason=preexisting_action
--   distance then expanded to 22.93 tiles before Follow could retarget.
--
-- Rule:
--   * A timed action already present AT THE MOMENT OF SWITCH is preserved.
--   * Once that initial queue drains, reciprocal Follow owns the inactive actor.
--   * Any later unexpected timed-action queue while Follow does not own its path
--     is cleared as a stale/foreign movement lease, then Follow retargets next tick.

WolfBond = WolfBond or {}
local PP = WolfBond.PassivePartner
if not PP or PP._R14P9A2QueueGuardInstalled == true then
    return
end

local G = {
    VERSION = "r14p9a2-passive-follow-unexpected-queue-guard",
    preserveInitialQueue = false,
    initialQueueSize = 0,
    actor = nil,
}

local function perfCount(name, amount)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then
        pcall(perf.Count, name, amount or 1)
    end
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

local function currentTick()
    local core = rawget(_G, "TDDUPCompanionCore")
    return tonumber(core and core.state and core.state.tick or 0) or 0
end

local function clearUnexpectedQueue(actor, s)
    if not actor then return end

    if ISTimedActionQueue and ISTimedActionQueue.clear then
        pcall(function() ISTimedActionQueue.clear(actor) end)
    end

    pcall(function()
        if actor.getPathFindBehavior2 then
            local behavior = actor:getPathFindBehavior2()
            if behavior and behavior.cancel then behavior:cancel() end
        end
    end)
    pcall(function() if actor.setPath2 then actor:setPath2(nil) end end)

    pcall(function()
        if type(TDDUPCompanionManualMove) == "function" then
            TDDUPCompanionManualMove(actor, 0.0, 0.0, false, false, true)
        end
    end)

    local core = rawget(_G, "TDDUPCompanionCore")
    local private = core and core.Private or nil
    if private and type(private.clearAIControls) == "function" then
        pcall(private.clearAIControls, actor)
    end

    pcall(function() if actor.setAutoWalk then actor:setAutoWalk(false) end end)
    pcall(function() if actor.setRunning then actor:setRunning(false) end end)
    pcall(function() if actor.setSprinting then actor:setSprinting(false) end end)
    pcall(function() if actor.setJustMoved then actor:setJustMoved(false) end end)

    if s then
        s.ownsMovement = false
        s.ownsPathAction = false
        s.waitingForActionLogged = false
        s.lastPathTick = -9999
        s.lastTargetX = nil
        s.lastTargetY = nil
        s.lastProgressTick = currentTick()
        s.pathCooldownUntil = currentTick() + 1
        if s.brain then
            s.brain.lastAction = "r14p9a2-unexpected-queue-cleared"
        end
    end
end

local originalStart = PP.start
local originalUpdate = PP.update
local originalStop = PP.stop

PP.start = function(actor, target, sourceOrder, reason)
    local initial = queueSize(actor)
    local ok, mode = originalStart(actor, target, sourceOrder, reason)
    if ok == true then
        G.actor = actor
        G.initialQueueSize = initial
        G.preserveInitialQueue = initial > 0
        if initial > 0 then
            perfCount("passiveFollow.initialQueuePreserved", 1)
            print("[WolfBond PassiveQueueGuard R14P9A2] preserving initial action queue actor="
                .. actorName(actor) .. " queue=" .. tostring(initial))
        end
    end
    return ok, mode
end

PP.update = function(activeControlledActor)
    local s = PP.state

    if s and s.active == true and s.mode == "follow" and s.actor then
        local q = queueSize(s.actor)

        if G.preserveInitialQueue == true then
            if q <= 0 then
                G.preserveInitialQueue = false
                perfCount("passiveFollow.initialQueueDrained", 1)
                print("[WolfBond PassiveQueueGuard R14P9A2] initial action queue drained actor="
                    .. actorName(s.actor) .. "; reciprocal Follow now owns movement")
            else
                perfCount("passiveFollow.initialQueueWait", 1)
            end
        elseif q > 0 and s.ownsPathAction ~= true and not (TDDUPTraversalAssistNative and TDDUPTraversalAssistNative.ownsLocalFollow and TDDUPTraversalAssistNative.ownsLocalFollow(s.actor)) then
            -- Because the queue was empty when this passive Follow session started,
            -- this cannot be a user action inherited at the handoff.  Do not let a
            -- foreign/stale action freeze Follow on an old destination.
            perfCount("passiveFollow.unexpectedQueueDetected", 1)
            perfCount("passiveFollow.unexpectedQueueCleared", 1)
            print("[WolfBond PassiveQueueGuard R14P9A2] cleared unexpected follow queue actor="
                .. actorName(s.actor)
                .. " queue=" .. tostring(q)
                .. " action=" .. tostring(s.brain and s.brain.lastAction or "nil"))
            clearUnexpectedQueue(s.actor, s)
            return
        end
    end

    return originalUpdate(activeControlledActor)
end

PP.stop = function(reason)
    G.preserveInitialQueue = false
    G.initialQueueSize = 0
    G.actor = nil
    return originalStop(reason)
end

PP._R14P9A2QueueGuardInstalled = true
PP.QueueGuardVersion = G.VERSION

print("[WolfBond PassiveQueueGuard R14P9A2] loaded " .. G.VERSION
    .. " protectedBaseline=" .. tostring(PP.VERSION)
    .. " behavior=preserve_initial_queue_clear_later_unexpected_queue")
