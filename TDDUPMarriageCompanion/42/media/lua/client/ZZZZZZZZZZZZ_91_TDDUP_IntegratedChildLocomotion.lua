-- HF67G3G migration guard: integrated into TDDUPMarriageCompanion.
local function _TDDUPIntegratedModActive(id)
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods or not mods.contains then return false end
    local okHas, has = pcall(function() return mods:contains(id) end)
    return okHas and has == true
end
if _TDDUPIntegratedModActive("TDDUPChildLocomotion") then
    print("[TDDUP HF67G3G] standalone TDDUPChildLocomotion is still enabled; "
        .. "integrated ChildLocomotion client owner will defer to standalone for this run. "
        .. "Disable/delete the standalone module before release use.")
    return
end

-- TDDUPChildLocomotion M6
-- Reuses the PROVEN spouse IsoPlayer-NPC movement mechanism:
-- ISPathFindAction:pathToLocationF + ISTimedActionQueue + path lease.
--
-- HF67C2 still blocks only the child's PLAYER INPUT.
-- No teleport, no direct coordinate writes, no animation ownership.

TDDUPChildLocomotion = TDDUPChildLocomotion or {}
local L = TDDUPChildLocomotion

L.VERSION = "0.6.2-m6.2-run-scope-fix"
L.enabled = true
L.holdDistance = 1.65
-- Match the proven spouse catch-up thresholds instead of making the child walk
-- until the gap is already large.
L.runDistance = 3.40
-- PERF-style lease semantics: do not throw away a progressing child route every
-- time the spouse moves a little. This was the main source of visible choppiness.
L.retargetDistance = 2.00
L.minRetargetLeaseAge = 30
L.stallTicks = 60
L.reissueCooldownTicks = 9
L._ticks = 0
L._installed = false
L._lastChild = nil
L._lastSpouse = nil
L._lease = nil
L._cooldownUntil = -99999
L._lastLogKey = ""
L._lastLogTick = -99999
L._lastRunDiagTick = -99999
L._lastRunDiagKey = ""

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUPChildLocomotion] " .. tostring(label)
        .. " failed: " .. tostring(a))
    return fallback
end

local function md(a)
    if not a or not a.getModData then return nil end
    return safe("getModData", function() return a:getModData() end, nil)
end

local function isChild(a)
    local m = md(a)
    return m and (
        m.WolfBondFamilyRole == "child"
        or m.familyRole == "child"
        or m.WolfBondChildActor == true
        or m.WolfBondDescendant == true
        or m.WolfBondP35JPartyStyleChild == true
        or m.WolfBondChildID ~= nil
        or m.WolfBondChildId ~= nil
        or m.TDDUPHF67GAutoChild == true
    ) or false
end

local function actorName(a)
    if not a then return "nil" end
    if a.getDescriptor then
        local d = safe("descriptor", function() return a:getDescriptor() end, nil)
        if d then
            local f = d.getForename
                and safe("forename", function() return d:getForename() end, "")
                or ""
            local s = d.getSurname
                and safe("surname", function() return d:getSurname() end, "")
                or ""
            local n = tostring(f or "")
            if tostring(s or "") ~= "" then n = n .. " " .. tostring(s) end
            if n ~= "" then return n end
        end
    end
    return tostring(a)
end

local function pos(a)
    if not a then return nil,nil,nil end
    local x = a.getX
        and tonumber(tostring(safe("x", function() return a:getX() end, nil)))
        or nil
    local y = a.getY
        and tonumber(tostring(safe("y", function() return a:getY() end, nil)))
        or nil
    local z = a.getZ
        and tonumber(tostring(safe("z", function() return a:getZ() end, 0)))
        or 0
    return x,y,z
end

local function distance(a,b)
    local ax,ay,az = pos(a)
    local bx,by,bz = pos(b)
    if not ax or not ay or not bx or not by then return math.huge end
    if math.floor(az or 0) ~= math.floor(bz or 0) then return math.huge end
    local dx,dy = ax-bx, ay-by
    return math.sqrt(dx*dx + dy*dy)
end

local function tileKey(a)
    if not a or not a.getSquare then return nil end
    local sq = safe("getSquare", function() return a:getSquare() end, nil)
    if not sq then return nil end
    return tostring(sq:getX()) .. ":"
        .. tostring(sq:getY()) .. ":"
        .. tostring(sq:getZ())
end

function L.ResolveChild()
    if L._lastChild and isChild(L._lastChild) then
        return L._lastChild, "cached"
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local a = TDDUPMorph.GetLastActor()
        if isChild(a) then
            L._lastChild = a
            return a, "GrowthMorph.lastActor"
        end
    end

    local C = WolfBondChildhood or {}
    local a = C.P35JPartyStyleChildCreatorAdoptionProbe
        and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor
        or nil
    if isChild(a) then
        L._lastChild = a
        return a, "P35J.lastActor"
    end

    local D = C.P35DChildIsoPlayerLaneShellRetirement
    a = D and D.activeChildActor or nil
    if isChild(a) then
        L._lastChild = a
        return a, "P35D.activeChildActor"
    end

    return nil, "child_not_found"
end

function L.ResolveSpouse()
    if L._lastSpouse and not isChild(L._lastSpouse) then
        return L._lastSpouse, "cached"
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            local a = WolfCompanion.members[i]
            if a and not isChild(a) then
                local localPlayer = a.isLocalPlayer
                    and safe("isLocalPlayer",
                        function() return a:isLocalPlayer() end, false) == true
                    or false
                if not localPlayer then
                    L._lastSpouse = a
                    return a, "WolfCompanion.members." .. tostring(i)
                end
            end
        end
    end

    return nil, "spouse_not_found"
end

local function javaReady()
    local f = rawget(_G, "TDDUPChildInputAvailable")
    if type(f) ~= "function" then return false, "global_missing" end
    local ok,v,status = pcall(f)
    if not ok then return false, tostring(v) end
    return v == true, tostring(status or "")
end

local function blockPlayerInput(child, blocked)
    local f = rawget(_G, "TDDUPChildInputBlock")
    if type(f) ~= "function" then return false, "global_missing" end
    local ok,v,status = pcall(f, child, blocked == true)
    if not ok then return false, tostring(v) end
    return v == true, tostring(status or "")
end

local function timedActionAvailable()
    return ISPathFindAction ~= nil
        and ISTimedActionQueue ~= nil
        and type(ISPathFindAction.pathToLocationF) == "function"
end

local function queueSize(child)
    if not child or not ISTimedActionQueue then return -1 end
    local q = nil
    safe("queue_getTimedActionQueue", function()
        if ISTimedActionQueue.getTimedActionQueue then
            q = ISTimedActionQueue.getTimedActionQueue(child)
        end
        return true
    end, false)
    if not q then return -1 end
    if q.queue and type(q.queue) == "table" then return #q.queue end
    return -1
end

local function clearPathOwner(child, reason)
    if not child then return end

    safe("clear_timed_actions", function()
        if ISTimedActionQueue then
            ISTimedActionQueue.clear(child)
        end
        return true
    end, false)

    safe("cancel_path_behavior", function()
        if child.getPathFindBehavior2 then
            local pf = child:getPathFindBehavior2()
            if pf and pf.cancel then pf:cancel() end
            if pf and pf.reset then pf:reset() end
        end
        return true
    end, false)

    if child.setPath2 then
        safe("setPath2(nil)", function() child:setPath2(nil) return true end, false)
    end
    if child.setPathing then
        safe("setPathing(false)", function() child:setPathing(false) return true end, false)
    end
    if child.setPathfindRunning then
        safe("setPathfindRunning(false)",
            function() child:setPathfindRunning(false) return true end, false)
    end
    if child.setRunning then
        safe("setRunning(false)", function() child:setRunning(false) return true end, false)
    end
    if child.setSprinting then
        safe("setSprinting(false)", function() child:setSprinting(false) return true end, false)
    end

    L._lease = nil
    print("[TDDUPChildLocomotion M5] path owner cleared reason="
        .. tostring(reason))
end

local function prepareChild(child, spouse, running)
    local ready, why = javaReady()
    if not ready then
        if child.setBlockMovement then
            safe("failClosedBlock",
                function() child:setBlockMovement(true) return true end, false)
        end
        return false, "java_input_gate_unavailable:" .. tostring(why)
    end

    local blocked, status = blockPlayerInput(child, true)
    if not blocked then
        if child.setBlockMovement then
            safe("failClosedBlock",
                function() child:setBlockMovement(true) return true end, false)
        end
        return false, "java_input_registration_failed:" .. tostring(status)
    end

    -- Match the spouse IsoPlayer-NPC path setup as closely as possible.
    if child.setNpc then
        safe("setNpc(true)", function() child:setNpc(true) return true end, false)
    end
    if child.setBlockMovement then
        safe("setBlockMovement(false)",
            function() child:setBlockMovement(false) return true end, false)
    end
    if child.setIgnoreMovement then
        safe("setIgnoreMovement(false)",
            function() child:setIgnoreMovement(false) return true end, false)
    end
    if child.setNoClip then
        safe("setNoClip(false)",
            function() child:setNoClip(false) return true end, false)
    end
    if child.setRunning then
        safe("setRunning", function() child:setRunning(running == true) return true end, false)
    end
    if child.setPathfindRunning then
        safe("setPathfindRunning",
            function() child:setPathfindRunning(running == true) return true end, false)
    end
    if child.setSprinting then
        safe("setSprinting(false)", function() child:setSprinting(false) return true end, false)
    end
    if spouse and child.setFollowingTarget then
        safe("setFollowingTarget",
            function() child:setFollowingTarget(spouse) return true end, false)
    end

    return true, status
end

local shouldRun

local function issueTimedAction(child, spouse)
    if not timedActionAvailable() then
        return false, "ISPathFindAction_unavailable"
    end

    local sx,sy,sz = pos(spouse)
    if not sx or not sy then return false, "spouse_position_missing" end

    local d = distance(child, spouse)
    local running = select(1, shouldRun(child, spouse, d))

    local prepared, why = prepareChild(child, spouse, running)
    if not prepared then return false, why end

    local ok, err = pcall(function()
        ISTimedActionQueue.clear(child)
        local action = ISPathFindAction:pathToLocationF(
            child,
            sx, sy, sz or 0
        )
        if not action then
            error("ISPathFindAction:pathToLocationF returned nil")
        end
        ISTimedActionQueue.add(action)
        -- B42 may reset path-running when a new path action is installed.
        -- Reassert it after queue ownership is established.
        if child.setPathfindRunning then child:setPathfindRunning(running == true) end
        if child.setRunning then child:setRunning(running == true) end
    end)

    if not ok then
        return false, "timed_action_issue_failed:" .. tostring(err)
    end

    local tk = tileKey(child)
    L._lease = {
        targetX = sx,
        targetY = sy,
        targetZ = sz or 0,
        issuedTick = L._ticks,
        lastProgressTick = L._ticks,
        lastTileKey = tk,
        lastDistance = d,
        running = running,
    }

    return true, "ISPathFindAction:pathToLocationF"
end

local function followMode(child)
    local m = md(child)
    return m and tostring(m.TDDUPHF67G3FollowMode or "") == "stay"
        and "stay"
        or "spouse"
end

-- HF67G3M0.25: match spouse Follow catch-up intent.
-- Distance alone still triggers running, but a spouse who is already running
-- asks the child to run sooner so the gap does not have to grow first.
shouldRun = function(child, spouse, d)
    d = d or distance(child, spouse)
    if d >= L.runDistance then return true, "distance" end

    local spouseRunning = false
    local spouseSprinting = false
    if spouse then
        if spouse.isRunning then
            spouseRunning = safe("spouse:isRunning",
                function() return spouse:isRunning() == true end, false) == true
        elseif spouse.IsRunning then
            spouseRunning = safe("spouse:IsRunning",
                function() return spouse:IsRunning() == true end, false) == true
        end
        if spouse.isSprinting then
            spouseSprinting = safe("spouse:isSprinting",
                function() return spouse:isSprinting() == true end, false) == true
        end
    end

    if spouseSprinting and d > (L.holdDistance + 0.25) then
        return true, "spouse_sprinting"
    end
    if spouseRunning and d > (L.holdDistance + 0.35) then
        return true, "spouse_running"
    end
    return false, "walk_band"
end

local function leaseStatus(child, spouse)
    local lease = L._lease
    if not lease then return "none", false end

    local tk = tileKey(child)
    local d = distance(child, spouse)

    if tk and tk ~= lease.lastTileKey then
        lease.lastTileKey = tk
        lease.lastProgressTick = L._ticks
        lease.lastDistance = d
    elseif d + 0.20 < (tonumber(lease.lastDistance or d) or d) then
        -- Progress can occur inside one tile; keep the lease alive.
        lease.lastProgressTick = L._ticks
        lease.lastDistance = d
    end

    local sx,sy,sz = pos(spouse)
    local drift = math.huge
    if sx and sy then
        local dx = sx - (tonumber(lease.targetX) or sx)
        local dy = sy - (tonumber(lease.targetY) or sy)
        drift = math.sqrt(dx*dx + dy*dy)
    end

    local noProgress = L._ticks - (tonumber(lease.lastProgressTick) or L._ticks)
    local age = L._ticks - (tonumber(lease.issuedTick) or L._ticks)

    if noProgress >= L.stallTicks then
        return "stalled", false
    end

    -- Same principle as spouse Follow PERF05: if the path is progressing, let it
    -- live long enough to produce smooth locomotion. Retarget only after both
    -- meaningful target drift and a minimum lease age.
    if drift >= L.retargetDistance and age >= L.minRetargetLeaseAge then
        return "target_moved", false
    end

    return "leased", true
end

local function stateLine(child, spouse, why)
    local d = (child and spouse) and distance(child, spouse) or nil
    local lease = L._lease
    return "[TDDUPChildLocomotion M5]"
        .. " child=" .. actorName(child)
        .. " spouse=" .. actorName(spouse)
        .. " distance=" .. tostring(d)
        .. " why=" .. tostring(why)
        .. " queueSize=" .. tostring(queueSize(child))
        .. " lease=" .. tostring(lease ~= nil)
        .. " leaseAge=" .. tostring(
            lease and (L._ticks - (lease.issuedTick or L._ticks)) or -1)
        .. " noProgressTicks=" .. tostring(
            lease and (L._ticks - (lease.lastProgressTick or L._ticks)) or -1)
        .. " target="
            .. tostring(lease and lease.targetX or "nil") .. ","
            .. tostring(lease and lease.targetY or "nil")
        .. " teleport=false"
end

local function quietLog(child, spouse, why, force)
    local key = tostring(why)
        .. "|" .. tostring(L._lease ~= nil)
        .. "|" .. tostring(queueSize(child))

    if force
        or key ~= L._lastLogKey
        or (L._ticks - L._lastLogTick) >= 600 then
        L._lastLogKey = key
        L._lastLogTick = L._ticks
        print(stateLine(child, spouse, why))
    end
end

-- HF67G3M0.25: path actions can overwrite IsoPlayer run flags after they
-- are queued. Keep the requested run state alive every frame while M6 owns a
-- progressing Follow lease. This changes only locomotion flags; it does not
-- write coordinates, animation variables, or path speed.
local function maintainRunState()
    local lease = L._lease
    if not lease then return end

    local child = select(1, L.ResolveChild())
    local spouse = select(1, L.ResolveSpouse())
    if not child or not spouse then return end

    local cmd = md(child)
    if cmd and (cmd.TDDUPChildSafetyEscapeActive == true
            or cmd.TDDUPChildActivityActive == true
            or cmd.TDDUPChildVehicleBridgeActive == true
            or cmd.TDDUPChildTraversalActive == true) then
        return
    end
    if followMode(child) == "stay" then return end

    local d = distance(child, spouse)
    local running, runReason = shouldRun(child, spouse, d)

    if child.setRunning then
        safe("persist.setRunning",
            function() child:setRunning(running == true) return true end, false)
    end
    if child.setPathfindRunning then
        safe("persist.setPathfindRunning",
            function() child:setPathfindRunning(running == true) return true end, false)
    end
    if child.setSprinting then
        safe("persist.setSprinting(false)",
            function() child:setSprinting(false) return true end, false)
    end

    lease.running = running == true

    local observedRunning = "na"
    local observedPathRun = "na"
    if child.isRunning then
        observedRunning = safe("readback.isRunning",
            function() return child:isRunning() == true end, "error")
    elseif child.IsRunning then
        observedRunning = safe("readback.IsRunning",
            function() return child:IsRunning() == true end, "error")
    end
    if child.isPathfindRunning then
        observedPathRun = safe("readback.isPathfindRunning",
            function() return child:isPathfindRunning() == true end, "error")
    end

    local key = tostring(running) .. "|" .. tostring(observedRunning)
        .. "|" .. tostring(observedPathRun) .. "|" .. tostring(runReason)
    if key ~= L._lastRunDiagKey
        or (L._ticks - (L._lastRunDiagTick or -99999)) >= 120 then
        L._lastRunDiagKey = key
        L._lastRunDiagTick = L._ticks
        print("[TDDUPChildLocomotion M6.1] run-state child=" .. actorName(child)
            .. " spouse=" .. actorName(spouse)
            .. " distance=" .. tostring(d)
            .. " requested=" .. tostring(running)
            .. " reason=" .. tostring(runReason)
            .. " observedRunning=" .. tostring(observedRunning)
            .. " observedPathfindRunning=" .. tostring(observedPathRun)
            .. " lease=true"
            .. " teleport=false")
    end
end

function L.Pulse(reason)
    if not L.enabled then return false, "disabled" end

    local child = select(1, L.ResolveChild())
    if not child then return false, "child_not_found" end

    local cmd = md(child)
    if cmd and cmd.TDDUPChildSafetyEscapeActive == true then
        return true, "child_safety_evasion_owner"
    end
    if cmd and cmd.TDDUPChildActivityActive == true then
        return true, "child_activity_owner"
    end
    if cmd and cmd.TDDUPChildVehicleBridgeActive == true then
        if L._lease then clearPathOwner(child, "child_vehicle_owner") end
        return true, "child_vehicle_owner"
    end
    if cmd and cmd.TDDUPChildTraversalActive == true then
        if L._lease then clearPathOwner(child, "child_traversal_owner") end
        return true, "child_traversal_owner"
    end

    local spouse = select(1, L.ResolveSpouse())
    if not spouse then return false, "spouse_not_found" end

    if followMode(child) == "stay" then
        if L._lease then clearPathOwner(child, "stay") end
        return true, "stay"
    end

    local d = distance(child, spouse)

    if d <= L.holdDistance then
        prepareChild(child, spouse, false)
        if L._lease then clearPathOwner(child, "hold_distance") end
        quietLog(child, spouse, "holding", reason == "manual")
        return true, "holding"
    end

    local leaseWhy, keepLease = leaseStatus(child, spouse)
    if keepLease then
        -- Keep the locomotion speed state live while the existing path action owns
        -- movement. B42 can otherwise drop back to walk after the action begins.
        prepareChild(child, spouse, select(1, shouldRun(child, spouse, d)))
        quietLog(child, spouse, leaseWhy, reason == "manual")
        return true, leaseWhy
    end

    if L._lease then
        clearPathOwner(child, leaseWhy)
        L._cooldownUntil = L._ticks + L.reissueCooldownTicks
        quietLog(child, spouse, leaseWhy .. "_reset", true)
        return false, leaseWhy .. "_reset"
    end

    if L._ticks < (L._cooldownUntil or -99999) then
        return false, "cooldown"
    end

    local ok, why = issueTimedAction(child, spouse)
    quietLog(child, spouse, why, true)
    return ok, why
end

function L.SetFollow(child, enabled)
    child = child or select(1, L.ResolveChild())
    if not child then return false, "child_not_found" end

    local m = md(child)
    if m then
        m.TDDUPHF67G3FollowMode = enabled == false and "stay" or "spouse"
        m.TDDUPChildLocomotionVersion = L.VERSION
    end

    if enabled == false then
        clearPathOwner(child, "manual_stay")
        print("[TDDUPChildLocomotion M5] manual stay child="
            .. actorName(child))
        return true, "stay"
    end

    -- Follow command must own the queue immediately, not wait for scheduler.
    if L._lease then
        clearPathOwner(child, "manual_follow_reissue")
    end
    L._cooldownUntil = -99999

    local spouse = select(1, L.ResolveSpouse())
    local ok, why = issueTimedAction(child, spouse)
    quietLog(child, spouse, "manual:" .. tostring(why), true)

    print("[TDDUPChildLocomotion M5] manual follow"
        .. " child=" .. actorName(child)
        .. " ok=" .. tostring(ok)
        .. " why=" .. tostring(why))

    return ok, why
end

function L.Install()
    local G = WolfBond and WolfBond.HF67G3Child or nil
    if not G then return false, "HF67G3Child_missing" end
    if G.__TDDUPChildLocomotionM5 then
        L._installed = true
        return true, "already"
    end

    G.SetFollow = function(child, enabled)
        return L.SetFollow(child, enabled)
    end

    -- Retire all earlier short-step/direct-path pulses.
    G.FollowPulse = function()
        return true, "m5_owns_scheduler"
    end

    G.ComeToSpouse = function(child)
        return L.SetFollow(child, true)
    end

    TDDUP_HF67G3_ChildFollow = function()
        return L.SetFollow(nil, true)
    end
    TDDUP_HF67G3_ChildCome = function()
        return L.SetFollow(nil, true)
    end
    TDDUP_HF67G3_ChildStay = function()
        return L.SetFollow(nil, false)
    end

    G.__TDDUPChildLocomotionM5 = true
    G.TDDUPChildLocomotionVersion = L.VERSION
    L._installed = true

    print("[TDDUPChildLocomotion] installed " .. L.VERSION
        .. " owner=ISPathFindAction"
        .. " queue=ISTimedActionQueue"
        .. " lease=spouse_perf_style"
        .. " runDistance=" .. tostring(L.runDistance)
        .. " spouseRunPropagation=true"
        .. " runStateEveryTick=true"
        .. " pathfindRunning=true"
        .. " vehicleBridge=child_parity"
        .. " traversalBridge=fence_event"
        .. " target=spouse"
        .. " javaInputGate=HF67C2"
        .. " teleport=false"
        .. " animationOwnership=false")

    return true, "installed"
end

function L.SuspendForActivity(reason)
    local child = select(1, L.ResolveChild())
    if not child then return false, "child_not_found" end
    clearPathOwner(child, reason or "child_activity")
    L._cooldownUntil = -99999
    return true, "suspended"
end

function L.ResumeAfterActivity(reason)
    L._lease = nil
    L._cooldownUntil = -99999
    print("[TDDUPChildLocomotion M5.1] activity released reason=" .. tostring(reason or "complete"))
    return true
end

function TDDUP_ChildPathing_Status()
    local child, cs = L.ResolveChild()
    local spouse, ss = L.ResolveSpouse()
    print(stateLine(
        child,
        spouse,
        "status childSource=" .. tostring(cs)
            .. " spouseSource=" .. tostring(ss)
    ))

    local f = rawget(_G, "TDDUPChildInputStatus")
    if type(f) == "function" then
        local ok, status = pcall(f, child)
        if ok then
            print("[TDDUPChildLocomotion M5] javaInput="
                .. tostring(status))
        end
    end

    return child, spouse
end

function TDDUP_ChildPathing_Follow()
    return L.SetFollow(nil, true)
end

function TDDUP_ChildPathing_Stay()
    return L.SetFollow(nil, false)
end

function TDDUP_ChildPathing_Probe()
    local child = select(1, L.ResolveChild())
    local spouse = select(1, L.ResolveSpouse())
    if not child or not spouse then
        print("[TDDUPChildLocomotion M5] PROBE missing child/spouse")
        return false
    end

    if L._lease then clearPathOwner(child, "probe_reset") end
    local ok, why = issueTimedAction(child, spouse)
    print(stateLine(child, spouse, "probe:" .. tostring(why)))
    return ok, why
end

function TDDUP_ChildPathing_Off()
    L.enabled = false

    local child = select(1, L.ResolveChild())
    if child then
        clearPathOwner(child, "module_off")

        local f = rawget(_G, "TDDUPChildInputClear")
        if type(f) == "function" then pcall(f, child) end

        if child.setBlockMovement then
            safe("blockMovement(true)",
                function() child:setBlockMovement(true) return true end, false)
        end
    end

    return true
end

local function tick()
    L._ticks = L._ticks + 1
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end

    if L._installed and L.enabled then
        if L._lease then maintainRunState() end
        if L._ticks % 12 == 0 then
            L.Pulse("tick")
        end
    end
end

if Events and Events.OnTick then
    Events.OnTick.Add(tick)
end

local retry = 0
local function retryInstall()
    retry = retry + 1
    if L.Install() or retry >= 300 then
        Events.OnTick.Remove(retryInstall)
    end
end

if not L.Install() and Events and Events.OnTick then
    Events.OnTick.Add(retryInstall)
end
