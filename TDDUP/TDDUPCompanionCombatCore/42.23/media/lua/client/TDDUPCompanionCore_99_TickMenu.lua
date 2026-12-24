-- main tick
-- v28hx: survival needs removed from OnTick; movement/combat orchestration remains tick-driven.
-- v28bu: guarded follow tick so missing/engine-shifted teleport helpers cannot storm orchestration and debug-gated menu hook
-- v1.1.0 streamlined: legacy health-state and Relax owners removed; household tasks are one-shot.
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private


-- HF67G3M51P1: shared offscreen suspension for passive spouse orders.
-- Scope is intentionally limited to Stay. Follow / Guard / combat remain live.
TDDUPCompanionCore.PassiveOrderSuspendConfig = TDDUPCompanionCore.PassiveOrderSuspendConfig or {
    suspendDistance = 36.0,
    wakeDistance = 28.0,
    zDistanceWeight = 8.0,
}

local function TDDUP_PassiveNum(v, fallback)
    local n = tonumber(v)
    if n == nil then return fallback or 0 end
    return n
end

local function TDDUP_PassiveMD(npc)
    if not npc or not npc.getModData then return nil end
    local ok, md = pcall(function() return npc:getModData() end)
    return ok and md or nil
end

local function TDDUP_PassiveDistance(npc, player)
    if not npc or not player then return 99999 end
    local nx = TDDUP_PassiveNum(npc:getX(), 0)
    local ny = TDDUP_PassiveNum(npc:getY(), 0)
    local nz = TDDUP_PassiveNum(npc:getZ(), 0)
    local px = TDDUP_PassiveNum(player:getX(), 0)
    local py = TDDUP_PassiveNum(player:getY(), 0)
    local pz = TDDUP_PassiveNum(player:getZ(), 0)
    local dzWeight = TDDUP_PassiveNum(TDDUPCompanionCore.PassiveOrderSuspendConfig.zDistanceWeight, 8)
    local dx, dy, dz = nx - px, ny - py, (nz - pz) * dzWeight
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function TDDUP_PassiveOrder(npc, brain)
    local md = TDDUP_PassiveMD(npc)
    if md and md.wolfCompanionStayMode == true then return "stay" end
    local order = tostring(brain and brain.order or "")
    if order == "stay" then return order end
    return nil
end

local function TDDUP_PassiveCopyNeeds(brain, snap)
    if not brain or type(brain.needs) ~= "table" or not snap then return end
    for _, key in ipairs({ "hunger", "thirst", "fatigue", "hygiene", "stress" }) do
        snap["need_" .. key] = TDDUP_PassiveNum(brain.needs[key], 0)
    end
end

local function TDDUP_PassiveRestoreBrainNeeds(brain, snap)
    if not brain or type(brain.needs) ~= "table" or type(snap) ~= "table" then return end
    for _, key in ipairs({ "hunger", "thirst", "fatigue", "hygiene", "stress" }) do
        local v = snap["need_" .. key]
        if v ~= nil then brain.needs[key] = TDDUP_PassiveNum(v, brain.needs[key] or 0) end
    end
end

local function TDDUP_PassiveCaptureNative(npc, snap)
    if not npc or not snap then return end
    if P and type(P.readNativeSurvivalNeed01) == "function" then
        for _, key in ipairs({ "hunger", "thirst", "fatigue" }) do
            local ok, v = pcall(function() return P.readNativeSurvivalNeed01(npc, key) end)
            if ok and v ~= nil then snap["native_" .. key] = TDDUP_PassiveNum(v, 0) * 100.0 end
        end
    end
end

function TDDUPCompanionCore.RestorePassiveOrderSnapshotNeeds(npc, brain)
    local md = TDDUP_PassiveMD(npc)
    local snap = md and md.TDDUPPassiveOrderSnapshot or nil
    if type(snap) ~= "table" or snap.active ~= true then return false end

    TDDUP_PassiveRestoreBrainNeeds(brain, snap)

    if P and type(P.writeNativeSurvivalNeedPercent) == "function" then
        for _, key in ipairs({ "hunger", "thirst", "fatigue" }) do
            local v = snap["native_" .. key]
            if v ~= nil then
                pcall(function() P.writeNativeSurvivalNeedPercent(npc, key, TDDUP_PassiveNum(v, 0)) end)
            end
        end
    end

    return true
end

function TDDUPCompanionCore.IsPassiveOrderSuspended(npc)
    local state = TDDUPCompanionCore.state
    local stateNpc = state and state.npc or nil
    npc = npc or stateNpc
    local md = TDDUP_PassiveMD(npc)
    if md and md.TDDUPPassiveOrderSuspended == true then return true end
    -- Never project one spouse's global suspension flag onto another IsoPlayer
    -- (especially the real local player, which can also exist in WolfCompanion.members).
    if npc and stateNpc and npc ~= stateNpc then return false end
    return state and state.passiveOrderSuspended == true or false
end

local function TDDUP_PassiveBegin(npc, brain, player, order, distance)
    local md = TDDUP_PassiveMD(npc)
    if not md then return false end

    local snap = md.TDDUPPassiveOrderSnapshot
    if type(snap) ~= "table" or snap.active ~= true then
        snap = {
            active = true,
            order = tostring(order or ""),
            x = TDDUP_PassiveNum(npc:getX(), 0),
            y = TDDUP_PassiveNum(npc:getY(), 0),
            z = TDDUP_PassiveNum(npc:getZ(), 0),
            suspendedAtTick = TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick or 0,
        }
        TDDUP_PassiveCopyNeeds(brain, snap)
        TDDUP_PassiveCaptureNative(npc, snap)
        md.TDDUPPassiveOrderSnapshot = snap
    else
        snap.order = tostring(order or snap.order or "")
    end

    md.TDDUPPassiveOrderSuspended = true
    md.TDDUPPassiveOrderSuspendDistance = TDDUP_PassiveNum(distance, 0)
    md.TDDUPPassiveOrderSuspendReason = "player_outside_simulation_bubble"
    if TDDUPCompanionCore.state then
        TDDUPCompanionCore.state.passiveOrderSuspended = true
        TDDUPCompanionCore.state.passiveOrderSuspendNpc = npc
    end

    if brain then
        brain.currentTask = nil
        brain.targetZombie = nil
        brain.relaxStatus = "passive-order-suspended-" .. tostring(order)
    end

    if P and type(P.clearAIControls) == "function" then
        pcall(function() P.clearAIControls(npc) end)
    end

    pcall(function()
        if npc.setAutoWalk then npc:setAutoWalk(false) end
        if npc.setRunning then npc:setRunning(false) end
        if npc.setSprinting then npc:setSprinting(false) end
        if npc.setMoving then npc:setMoving(false) end
        if npc.setBlockMovement then npc:setBlockMovement(true) end
    end)

    if md.eventQueued then md.eventQueued["walk"] = false end
    md.roamSquare = nil
    md.roamFollow = nil

    TDDUPCompanionCore.RestorePassiveOrderSnapshotNeeds(npc, brain)
    pcall(function() local f=rawget(_G,"TDDUPChildPassive_Suspend"); if type(f)=="function" then f("spouse_"..tostring(order or "passive").."_suspended") end end)

    print("[TDDUP PassiveSuspend M51P5] SUSPEND order=" .. tostring(order)
        .. " distance=" .. tostring(math.floor(TDDUP_PassiveNum(distance, 0) * 10) / 10)
        .. " bubble=" .. tostring(TDDUPCompanionCore.PassiveOrderSuspendConfig.suspendDistance))
    return true
end

local function TDDUP_PassiveWake(npc, brain, order, reason, distance)
    local md = TDDUP_PassiveMD(npc)
    if not md then return false end
    local snap = md.TDDUPPassiveOrderSnapshot

    if type(snap) == "table" and snap.active == true then
        TDDUPCompanionCore.RestorePassiveOrderSnapshotNeeds(npc, brain)
        snap.active = false
        snap.wakeReason = tostring(reason or "wake")
        snap.wakeTick = TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick or 0
    end

    md.TDDUPPassiveOrderSuspended = false
    md.TDDUPPassiveOrderSuspendReason = nil
    md.TDDUPPassiveOrderSuspendDistance = nil
    if TDDUPCompanionCore.state then
        TDDUPCompanionCore.state.passiveOrderSuspended = false
        TDDUPCompanionCore.state.passiveOrderSuspendNpc = nil
    end

    -- Logical wake also needs a render/model wake.
    -- Rehydrate the same actor at the same square; never teleport.
    local visibilityResult = "unavailable"
    pcall(function()
        local player = getSpecificPlayer and getSpecificPlayer(0) or nil
        if not player and getPlayer then player = getPlayer() end

        local repair = WolfCompanion and WolfCompanion.VisibilityRepair or nil
        if repair and type(repair.rehydrateInPlacePreserveOrder) == "function" then
            local okRepair, whyRepair = repair.rehydrateInPlacePreserveOrder(
                npc,
                player,
                "passive-order-wake:" .. tostring(order or "unknown")
            )
            visibilityResult = tostring(okRepair) .. ":" .. tostring(whyRepair)
        elseif repair and type(repair.refreshVisibleOnly) == "function" then
            local okRepair, whyRepair = repair.refreshVisibleOnly(
                npc,
                player,
                "passive-order-wake-fallback:" .. tostring(order or "unknown")
            )
            visibilityResult = "fallback:" .. tostring(okRepair) .. ":" .. tostring(whyRepair)
        end
    end)

    -- Stay remains planted after model repair.
    pcall(function()
        if npc.setBlockMovement then npc:setBlockMovement(true) end
    end)

    if brain then brain.relaxStatus = "passive-order-wake-stay" end
    pcall(function() local f=rawget(_G,"TDDUPChildPassive_Wake"); if type(f)=="function" then f("spouse_"..tostring(order or "passive").."_wake") end end)

    print("[TDDUP PassiveSuspend M51P5] WAKE order=" .. tostring(order)
        .. " reason=" .. tostring(reason or "wake")
        .. " distance=" .. tostring(math.floor(TDDUP_PassiveNum(distance, 0) * 10) / 10)
        .. " visibility=" .. tostring(visibilityResult))
    return true
end

function TDDUPCompanionCore.UpdatePassiveOrderSuspension(npc, brain, player)
    if not npc or not player then return false end
    local md = TDDUP_PassiveMD(npc)
    if not md then return false end

    local order = TDDUP_PassiveOrder(npc, brain)
    local suspended = md.TDDUPPassiveOrderSuspended == true
        or (type(md.TDDUPPassiveOrderSnapshot) == "table" and md.TDDUPPassiveOrderSnapshot.active == true)

    -- Never keep suspension across a command that is no longer passive.
    if not order then
        if suspended then
            TDDUP_PassiveWake(npc, brain, tostring(brain and brain.order or ""), "order_changed", 0)
        end
        return false
    end

    if md.WolfBondHF67DBirthPresentationActive == true then
        if suspended then TDDUP_PassiveWake(npc, brain, order, "birth_presentation", 0) end
        return false
    end

    local distance = TDDUP_PassiveDistance(npc, player)
    local suspendDistance = TDDUP_PassiveNum(TDDUPCompanionCore.PassiveOrderSuspendConfig.suspendDistance, 36)
    local wakeDistance = TDDUP_PassiveNum(TDDUPCompanionCore.PassiveOrderSuspendConfig.wakeDistance, 28)

    if suspended then
        if distance <= wakeDistance then
            TDDUP_PassiveWake(npc, brain, order, "player_returned", distance)
            return false
        end

        local rehydrate = not (TDDUPCompanionCore.state
            and TDDUPCompanionCore.state.passiveOrderSuspended == true)
        md.TDDUPPassiveOrderSuspended = true
        if TDDUPCompanionCore.state then
            TDDUPCompanionCore.state.passiveOrderSuspended = true
            TDDUPCompanionCore.state.passiveOrderSuspendNpc = npc
        end

        if rehydrate then
            if P and type(P.clearAIControls) == "function" then
                pcall(function() P.clearAIControls(npc) end)
            end
            pcall(function()
                if npc.setAutoWalk then npc:setAutoWalk(false) end
                if npc.setRunning then npc:setRunning(false) end
                if npc.setSprinting then npc:setSprinting(false) end
                if npc.setMoving then npc:setMoving(false) end
                if npc.setBlockMovement then npc:setBlockMovement(true) end
            end)
            TDDUPCompanionCore.RestorePassiveOrderSnapshotNeeds(npc, brain)
            pcall(function() local f=rawget(_G,"TDDUPChildPassive_Rehydrate"); if type(f)=="function" then f() end end)
            print("[TDDUP PassiveSuspend M51P5] REHYDRATE order=" .. tostring(order)
                .. " distance=" .. tostring(math.floor(TDDUP_PassiveNum(distance, 0) * 10) / 10))
        end
        return true
    end

    if distance >= suspendDistance then
        return TDDUP_PassiveBegin(npc, brain, player, order, distance)
    end

    return false
end

function TDDUP_PassiveOrderSuspension_Status()
    local state = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    local npc = state and state.npc or nil
    local brain = state and state.brain or nil
    local player = getSpecificPlayer and getSpecificPlayer(0) or nil
    local md = TDDUP_PassiveMD(npc)
    local order = TDDUP_PassiveOrder(npc, brain)
    local distance = npc and player and TDDUP_PassiveDistance(npc, player) or -1
    local snap = md and md.TDDUPPassiveOrderSnapshot or nil
    print("[TDDUP PassiveSuspend M51P5] STATUS order=" .. tostring(order)
        .. " suspended=" .. tostring(TDDUPCompanionCore.IsPassiveOrderSuspended(npc))
        .. " distance=" .. tostring(math.floor(TDDUP_PassiveNum(distance, -1) * 10) / 10)
        .. " snapshotActive=" .. tostring(type(snap) == "table" and snap.active == true)
        .. " H/T/F=" .. tostring(snap and snap.need_hunger or "nil") .. "/"
        .. tostring(snap and snap.need_thirst or "nil") .. "/"
        .. tostring(snap and snap.need_fatigue or "nil"))
    return snap
end

print("[TDDUP PassiveSuspend v1.1.0] loaded orders=stay suspendDistance=36 wakeDistance=28 needsSnapshot=true childFollowerSuspend=true")

function TDDUPCompanionCore.OnTick()
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("core.OnTick.invoke", 1) end
    TDDUPCompanionCore.state.tick = TDDUPCompanionCore.state.tick + 1

    -- Restore a temporary companion-only overlap escape before any early return
    -- (direct control or household hold) can bypass the normal path update hook.
    local escapeNpc = TDDUPCompanionCore.state.npc
    if escapeNpc and P and type(P.restoreFollowCollisionEscape) == "function" then
        pcall(P.restoreFollowCollisionEscape, escapeNpc)
    end

    if TDDUPCompanionCore.state.directControlActive == true then return end
    if RR and RR.Household and RR.Household.isHeld(TDDUPCompanionCore.state.npc) then return end

    -- R13X3: for a short window after demoting the spouse from local player back
    -- to AI, actively exercise the normal Follow owner. This is not a second
    -- movement system; it calls the published Follow function already used by core.
    local rearmUntil = tonumber(TDDUPCompanionCore.state.directControlFollowRearmUntilTick or -1) or -1
    if rearmUntil >= TDDUPCompanionCore.state.tick then
        local brain = TDDUPCompanionCore.state.brain
        local npc = TDDUPCompanionCore.state.npc
        if brain and npc and tostring(brain.order or "") == "follow"
            and (TDDUPCompanionCore.state.tick % 15) == 0 then
            local P = TDDUPCompanionCore.Private
            local player = P and P.getPlayerSafe and P.getPlayerSafe(0) or nil
            local nav=rawget(_G,"TDDUPTraversalAssistNative")
            if player and P and type(P.followPlayer) == "function" and not (nav and nav.ownsLocalFollow and nav.ownsLocalFollow(npc)) then
                pcall(P.followPlayer,npc,brain,player)
            end
        end
    elseif TDDUPCompanionCore.state.directControlFollowRearmUntilTick ~= nil then
        TDDUPCompanionCore.state.directControlFollowRearmUntilTick=nil
    end

    -- Keep an active Follow path moving every game tick even though the main
    -- combat/decision authority below is intentionally throttled to a 3-tick stride.
    local followPathNpc = TDDUPCompanionCore.state.npc
    local followPathBrain = TDDUPCompanionCore.state.brain
    if followPathNpc and P and type(P.tickFollowPathBehavior) == "function" then
        pcall(P.tickFollowPathBehavior, followPathNpc, followPathBrain)
    end

    -- 0.7.4: no automatic player-control watchdog; avoid read-only bDoGrapple/bDoContinueGrapple animation writes.

    -- 0.1.36a combat-vitality cadence:
    -- Java still owns follow plus melee/shove/stomp decisions; Lua only calls the
    -- bridge more often so target reacquire and threat response feel alive.
    local authorityStride = tonumber(TDDUPCompanionCore.state.combatVitalityAuthorityStride or 3) or 3
    if authorityStride < 1 then authorityStride = 1 end
    if authorityStride > 1 and TDDUPCompanionCore.state.tick % authorityStride ~= 0 then return end
    if perf and perf.Active then perf.Active("core.OnTick.authorityPass", 1) end

    -- M51P1: once suspended, reduce the authoritative wake probe to a slow cadence.
    -- This avoids validating/running the secondary IsoPlayer twenty times per second
    -- just to discover that the player is still far away.
    if TDDUPCompanionCore.state.passiveOrderSuspended == true then
        if (TDDUPCompanionCore.state.tick % 30) ~= 0 then return end
        local suspendedNpc = TDDUPCompanionCore.state.npc
        local suspendedBrain = TDDUPCompanionCore.state.brain
        local suspendedPlayer = P.getPlayerSafe and P.getPlayerSafe(0)
            or (getSpecificPlayer and getSpecificPlayer(0) or nil)
        if suspendedNpc and suspendedPlayer and TDDUPCompanionCore.UpdatePassiveOrderSuspension
            and TDDUPCompanionCore.UpdatePassiveOrderSuspension(
                suspendedNpc, suspendedBrain, suspendedPlayer) == true then
            return
        end
        -- If the wake probe cleared suspension, continue through the normal authority tick.
    end

    local npc, brain, player = P.validateCore()
    if npc and perf and perf.Active then perf.Active("core.OnTick.spouseActive", 1) end
    if npc and TDDUPCompanionCore.state.deathGuardEnabled == true
        and P.armSpouseDeathGuard
        and TDDUPCompanionCore.state.deathGuardArmedNpc ~= npc
    then
        P.armSpouseDeathGuard(npc, "validated-core")
    end
    if not npc then
        -- 10k: no periodic no-spouse bridge lifecycle polling. Startup/spawn/context
        -- checks are enough; repeated READY logs were still visible in the 10g run.
        local p = getPlayer()
        if TDDUPCompanionCore.state.tick == 4 and TDDUPCompanionCore.state.noNpcQuietLogged ~= true then
            TDDUPCompanionCore.state.noNpcQuietLogged = true
            P.log("Follow catchup: no spouse NPC yet. manualSpawnAvailable=true autoSpawn="
                .. tostring(TDDUPCompanionCore.state.autoSpawnOnGameStart)
                .. " attempted=" .. tostring(TDDUPCompanionCore.state.autoSpawnAttempted)
                .. " tick=" .. tostring(TDDUPCompanionCore.state.tick))
        end

        if TDDUPCompanionCore.state.autoSpawnOnGameStart == true
            and TDDUPCompanionCore.state.autoSpawnAttempted ~= true
            and TDDUPCompanionCore.state.tick >= (TDDUPCompanionCore.state.autoSpawnDelayTicks or 150)
            and p ~= nil then
            TDDUPCompanionCore.state.autoSpawnAttempted = true
            P.log("Follow catchup: delayed auto-spawn attempt starting.")
            local ok, err = pcall(function() TDDUPCompanionCore.Spawn(0) end)
            if ok then
                TDDUPCompanionCore.state.autoSpawnDone = TDDUPCompanionCore.state.npc ~= nil
                P.log("Follow catchup: delayed auto-spawn attempt finished. spawned=" .. tostring(TDDUPCompanionCore.state.autoSpawnDone))
            else
                P.log("Follow catchup: delayed auto-spawn ERROR: " .. tostring(err))
            end
        end
        return
    end

    if TDDUPCompanionCore.UpdatePassiveOrderSuspension
        and TDDUPCompanionCore.UpdatePassiveOrderSuspension(npc, brain, player) == true then
        return
    end

    local npcBirthMD = npc.getModData and npc:getModData() or nil
    if npcBirthMD and npcBirthMD.WolfBondHF67DBirthPresentationActive == true then
        brain.currentTask = nil
        brain.targetZombie = nil
        brain.lastAction = "birth-presentation-hold"
        brain.relaxStatus = "birth-presentation"
        if P.clearAIControls then P.clearAIControls(npc) end
        pcall(function() if npc.setRunning then npc:setRunning(false) end end)
        pcall(function() if npc.setSprinting then npc:setSprinting(false) end end)
        return
    end

    -- 0.5.8: harden/firewall calls are intentionally throttled. Running them
    -- every authority tick was safe but expensive during dense combat.
    if (TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.lastHardenTick or -9999)) >= 24 then
        TDDUPCompanionCore.state.lastHardenTick = TDDUPCompanionCore.state.tick
        P.hardenNPC(npc)
    end

    -- Keep the inactive IsoPlayer shell alive without a custom gameplay health-state layer.
    if P.maintainSpouseShellSafety then P.maintainSpouseShellSafety(npc, "core-authority") end
    if P.wcNeedDialogueTick then P.wcNeedDialogueTick(npc, brain, player) end

    local nav = rawget(_G,"TDDUPTraversalAssistNative")
    local function releaseNav()
        if nav and nav.releaseLocalFollow then nav.releaseLocalFollow(npc) end
    end
    if brain.order ~= "follow" or TDDUPCompanionCore.state.householdTaskActive == true
        or TDDUPCompanionCore.state.partnerCareTaskActive == true
        or TDDUPCompanionCore.state.survivalSelfCareActive == true then releaseNav() end
    -- One-shot household commands temporarily own locomotion. Their runtime cancels
    -- on nearby threats or direct control, then clears this flag so Core resumes.
    if TDDUPCompanionCore.state.householdTaskActive == true then
        brain.currentTask = nil
        brain.targetZombie = nil
        brain.lastAction = "household:" .. tostring(TDDUPCompanionCore.state.householdTaskName or "task")
        return
    end

    -- v1.1.3: explicit partner-care and survival self-care actions temporarily
    -- own the spouse's timed-action/movement lane.  Their modules cancel on nearby
    -- threats and clear these flags; Core then resumes normal combat/order authority.
    if TDDUPCompanionCore.state.partnerCareTaskActive == true then
        brain.currentTask = nil
        brain.lastAction = "partner-care"
        return
    end
    if TDDUPCompanionCore.state.survivalSelfCareActive == true then
        brain.currentTask = nil
        brain.lastAction = "self-care:" .. tostring(TDDUPCompanionCore.state.survivalSelfCareKind or "need")
        return
    end

    if TDDUPCompanionCore.state.attackHoldUntil > 0 and TDDUPCompanionCore.state.tick >= TDDUPCompanionCore.state.attackHoldUntil then
        TDDUPCompanionCore.state.attackHoldUntil = -9999
        P.clearHeldAttackState(npc)
    end

    local isNpc = P.isNPCMode(npc)
    if not isNpc and brain.setNPCConfirmed then
        P.once("npc_getter_false", "Warning: setNpc call succeeded but getter currently returns false.")
    end

    local vehicleBridgeHandled = false
    if type(TDDUPCompanionCore.updateVehicleBridge) == "function" then
        local okVehicleBridge, vehicleBridgeResult = pcall(function()
            return TDDUPCompanionCore.updateVehicleBridge(npc, brain, player)
        end)
        if okVehicleBridge and vehicleBridgeResult then
            releaseNav()
            return
        elseif not okVehicleBridge then
            if P.once then
                P.once("v28bm_vehicle_bridge_error_guard", "Split audit guard: vehicle bridge error suppressed once; continuing core tick. err=" .. tostring(vehicleBridgeResult))
            end
        end
    end

    if type(P.processPendingHit) == "function" then
        P.processPendingHit(npc)
    elseif TDDUPCompanionCore.state and TDDUPCompanionCore.state.pendingHit ~= nil then
        TDDUPCompanionCore.state.pendingHit = nil
        if P.once then
            P.once("v28bm_orphan_pending_hit_cleared", "Split audit guard: orphan pendingHit state cleared because P.processPendingHit is not installed.")
        end
    end

    -- HF67G3L.6: published Steam Follow baseline restored.
    -- Normal Follow once again enters the same CompanionAuthority lane used by
    -- the known-good published v28hx build. The G3L.2/G3L.4 path-every-gap,
    -- trail-anchor and hysteresis experiments are intentionally retired.
    --
    -- The published TDDUPCompanionCore_30_FollowMelee.lua is restored
    -- byte-for-byte. It remains available as the legacy fallback if the Java
    -- authority is unavailable, exactly as in the published build.
    -- Published Steam ownership: Java CompanionAuthority owns normal Follow;
    -- local Lua support scan may interrupt only for close protection combat.
    if TDDUPCompanionCore.state.useCompanionAuthority == true then
        -- HF11 support role: target acquisition is a tiny local square scan owned by Lua.
        -- Java still executes the actual melee/follow mechanics, but its broad threat
        -- selector is forced OFF so it cannot hunt, reacquire at range, or path after
        -- zombies through doors/fences/houses.
        local supportMode = TDDUPCompanionCore.state.supportCombatEnabled == true
        if supportMode and TDDUPCompanionCore.state.protect == true then
            local includePlayerBubble = brain.order ~= "stay"
            local perfSupportStarted = perf and perf.Begin and perf.Begin("scan.zombie.supportBubble") or nil
            local supportZombie, supportDistance, supportReason =
                P.findSupportZombie(npc, player, includePlayerBubble)
            if perf and perf.Finish then perf.Finish("scan.zombie.supportBubble", perfSupportStarted) end
            if supportZombie then
                releaseNav()
                brain.targetZombie = supportZombie
                brain.lastAction = tostring(supportReason or "support-engage")
                brain.relaxStatus = tostring(supportReason or "support-engage")
                P.attackZombie(npc, brain, supportZombie, supportDistance)
                brain.targetZombie = nil
                return
            end

            -- R14P7: support combat is the only normal protection owner while the
            -- broad Java selector is disabled.  If no valid/directly-unobstructed
            -- support target remains, any still-latched Java melee task is stale.
            -- Clear it now instead of letting the spouse keep swinging at a dead
            -- zombie or at the far side of a door/wall/fence.
            if P.isJavaCombatTaskActive and P.isJavaCombatTaskActive(npc) then
                if P.clearHeldAttackState then
                    P.clearHeldAttackState(npc)
                end
                TDDUPCompanionCore.state.pendingHit = nil
                TDDUPCompanionCore.state.supportTargetZombieRef = nil
                brain.targetZombie = nil
                brain.attackConfirmed = false
                brain.lastAction = "support-stale-combat-cleared"
                brain.relaxStatus = "support-stale-combat-cleared"
                if perf and perf.Count then perf.Count("combat.staleTaskCleared", 1) end
            end
        else
            TDDUPCompanionCore.state.supportTargetZombieRef = nil
        end

        if brain.order == "follow" and nav and nav.updateLocalFollow then
            local navOK, handled = pcall(nav.updateLocalFollow,npc,brain,player)
            if navOK and handled then return end
            if not navOK then
                releaseNav()
                if P.once then P.once("hf93-local-nav-error", "HF93 navigation fallback: "..tostring(handled)) end
            end
        end

        -- Normal no-threat Follow belongs to the motion-aware Lua controller.
        -- Close threats were handled above by the support-combat lane, so Java
        -- CompanionAuthority is not allowed to replace the active Follow path
        -- with its separate default movement controller on this branch.
        if brain.order == "follow" and supportMode
                and TDDUPCompanionCore.state.protect == true
                and type(P.followPlayer) == "function" then
            local okFollow, followStatus = pcall(P.followPlayer,npc,brain,player)
            if not okFollow then
                if P.clearAIControls then P.clearAIControls(npc) end
                if P.once then
                    P.once("hf94-motion-follow-error",
                        "Motion-aware Follow fallback guarded: "..tostring(followStatus))
                end
            end
            return
        end

        if perf and perf.Count then perf.Count("core.javaAuthority.calls", 1) end
        local protectOverride = nil
        if supportMode then protectOverride = false end
        local ok, status = P.javaCompanionAuthorityTick(
            npc, brain, player, protectOverride)
        brain.lastAction = tostring(status or "companion-authority")
        brain.relaxStatus = tostring(status or "companion-authority")
        brain.targetZombie = nil
        local statusText = tostring(status or "")

        -- R14P9F retained from proven R14P9E1:
        -- CompanionAuthority may set TDDUP_JavaCombat during ordinary no-target
        -- Follow. Neutralize only that marker when there is no committed melee.
        local r14p9fFollowStatus =
            statusText:find("follow", 1, true) ~= nil
            and statusText:find("melee", 1, true) == nil
            and statusText:find("combat", 1, true) == nil
        local r14p9fMeleeTask =
            P.characterBoolVarSafe and P.characterBoolVarSafe(npc, "TDDUP_MeleeTask") or false
        local r14p9fBAttacking =
            P.characterBoolVarSafe and P.characterBoolVarSafe(npc, "bAttacking") or false
        local r14p9fTDDUPAttacking =
            P.characterBoolVarSafe and P.characterBoolVarSafe(npc, "TDDUP_Attacking") or false
        local r14p9fJavaCombat =
            P.characterBoolVarSafe and P.characterBoolVarSafe(npc, "TDDUP_JavaCombat") or false
        local r14p9fNoSupportTarget =
            TDDUPCompanionCore.state.supportTargetZombieRef == nil
            and brain.targetZombie == nil
        local r14p9fNoPendingHit = TDDUPCompanionCore.state.pendingHit == nil

        if supportMode == true
            and TDDUPCompanionCore.state.protect == true
            and r14p9fNoSupportTarget == true
            and r14p9fFollowStatus == true
            and r14p9fJavaCombat == true then

            if r14p9fMeleeTask ~= true
                and r14p9fBAttacking ~= true
                and r14p9fTDDUPAttacking ~= true
                and r14p9fNoPendingHit == true then

                if perf and perf.Count then perf.Count("javaNeutralizer.applied", 1) end
                pcall(function()
                    npc:setVariable("TDDUP_JavaCombat", false)
                end)
            else
                if perf and perf.Count then perf.Count("javaNeutralizer.combatGuarded", 1) end
            end
        end

        local statusKey = statusText:match("^(companion%-authority:[^:]+:[^:]+)") or statusText:match("^([^:]+:[^:]+)") or statusText
        if statusText:find("melee%-companionTask%-start", 1, false) then
            statusKey = "combat-start"
        elseif statusText:find("melee%-companionTask%-finish", 1, false) then
            statusKey = "combat-finish"
        elseif statusText:find("melee%-pursue", 1, false) then
            statusKey = "combat-pursue"
        elseif statusText:find("melee%-ground", 1, false) then
            statusKey = "combat-ground"
        elseif statusText:find("fallback%-follow", 1, false) then
            statusKey = "local-follow"
        end
        local logEvery = tonumber(TDDUPCompanionCore.state.companionAuthorityLogEveryTicks or 3600) or 3600
        local noisyCombat =
            statusText:find("melee%-companionTask%-active", 1, false) ~= nil
            or statusText:find("melee%-companionTask%-finish", 1, false) ~= nil
            or statusText:find("melee%-cooldown", 1, false) ~= nil
            or statusText:find("melee%-fatigue", 1, false) ~= nil
            or statusText:find("melee%-pursue", 1, false) ~= nil

        -- 10k: Lua no longer mirrors every Java combat status. The 10g log showed
        -- Java and Lua printing the same combat transitions back-to-back, which is
        -- useful for diagnosis but contributes to stutter during dense melee.
        -- 10r: stale/missing bridge refusal used to print every tick when the
        -- Java agent was not updated. Treat refused/missing/error statuses as
        -- important, but throttle them the same way as quiet status heartbeats.
        if statusText:find("bridge%-refused", 1, false) or statusText:find("refused", 1, true) then
            statusKey = "bridge-refused"
        elseif statusText:find("missing", 1, true) then
            statusKey = "bridge-missing"
        elseif statusText:find("error", 1, true) then
            statusKey = "bridge-error"
        end
        local importantBridgeStatus =
            statusKey == "bridge-refused"
            or statusKey == "bridge-missing"
            or statusKey == "bridge-error"

        local shouldLogCompanion =
            (
                importantBridgeStatus
                and (
                    statusKey ~= tostring(TDDUPCompanionCore.state.lastCompanionAuthorityLogKey or "")
                    or (TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.lastCompanionAuthorityLogTick or -9999)) >= logEvery
                )
            )
            or (
                TDDUPCompanionCore.state.companionAuthorityQuiet ~= true
                and not noisyCombat
                and not importantBridgeStatus
                and (
                    statusKey ~= tostring(TDDUPCompanionCore.state.lastCompanionAuthorityLogKey or "")
                    or (TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.lastCompanionAuthorityLogTick or -9999)) >= logEvery
                )
            )
            or (
                TDDUPCompanionCore.state.companionAuthorityQuiet == true
                and not noisyCombat
                and not importantBridgeStatus
                and (TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.lastCompanionAuthorityLogTick or -9999)) >= logEvery
            )
        if shouldLogCompanion then
            TDDUPCompanionCore.state.lastCompanionAuthorityLogTick = TDDUPCompanionCore.state.tick
            TDDUPCompanionCore.state.lastCompanionAuthorityLogKey = statusKey
            P.log("CompanionAuthority status: " .. statusText .. " ok=" .. tostring(ok))
        end
        if (not ok) and importantBridgeStatus then
            -- Stale Java hooks cannot become correct until Project Zomboid is restarted
            -- with the approved ZombieBuddy bridge JAR. Disable this Java path for the rest of
            -- the run so the console does not fill with bridge-refused lines.
            TDDUPCompanionCore.state.useCompanionAuthority = false
        end
        if type(TDDUPCompanionCore.updateFenceStuckRescue) == "function" then
            local fenceOk, fenceHandled = pcall(function()
                return TDDUPCompanionCore.updateFenceStuckRescue(npc, brain, player, statusText)
            end)
            if fenceOk and fenceHandled then
                return
            elseif not fenceOk then
                TDDUPCompanionCore.state.stuckRescueEnabled = false
                if P.once then
                    P.once("fence_stuck_rescue_error_disabled_v28bt", "Fence/stuck rescue disabled after guarded error: " .. tostring(fenceHandled))
                elseif P.log then
                    P.log("Fence/stuck rescue disabled after guarded error: " .. tostring(fenceHandled))
                end
            end
        end
        if ok then
            return
        end
        -- If the exact Java function is unavailable, fall through to legacy hold/follow
        -- only so the spouse does not freeze forever. Combat remains disabled under
        -- a missing/stale bridge.
        P.clearHeldAttackState(npc)
    end

    -- Legacy TDDUP ROE fallback below is normally bypassed in 10g.
    if TDDUPCompanionCore.state.protect and not TDDUPCompanionCore.state.suppressTDDUPROE and not (P.shouldSuppressCombat and P.shouldSuppressCombat(npc, brain)) then
        local heldForScan = P.getWeapon(npc)
        local scanRadius = TDDUPCompanionCore.DEFAULTS.protectRadius
        if P.isRangedWeapon(heldForScan) then
            scanRadius = math.max(scanRadius, P.weaponAttackRange(heldForScan))
        else
            scanRadius = TDDUPCompanionCore.DEFAULTS.meleeThreatRadius or scanRadius
        end
        local zombie, zd = P.findNearestZombie(npc, scanRadius)
        if zombie and zd <= scanRadius then
            if brain.currentTask then
                brain.interruptedTask = brain.currentTask.kind
                brain.currentTask = nil
                brain.relaxStatus = "interrupted-by-zombie"
                pcall(function() if ISTimedActionQueue then ISTimedActionQueue.clear(npc) end end)
            end
            brain.targetZombie = zombie
            P.attackZombie(npc, brain, zombie, zd)
            return
        end
    end

    brain.targetZombie = nil

    if brain.order == "stay" then
        brain.currentTask = nil
        brain.relaxStatus = "stay-hold"
        P.clearAIControls(npc)
        pcall(function() npc:faceThisObject(player) end)
        return
    end

    if brain.order == "follow" then
        brain.currentTask = nil
        brain.relaxStatus = "follow"
        local okFollow, followErr = pcall(function()
            P.followPlayer(npc, brain, player)
        end)
        if okFollow ~= true then
            if P.clearAIControls then P.clearAIControls(npc) end
            if P.once then
                P.once("v28bu_follow_tick_guard",
                    "Follow tick error guarded after teleport/RV transition: " .. tostring(followErr))
            elseif P.log then
                P.log("Follow tick error guarded after teleport/RV transition: " .. tostring(followErr))
            end
        end
    else
        P.clearAIControls(npc)
    end
end

-- v28gm: active firearm combat controls remain visible only as disabled debug toggles.
function TDDUPCompanionCore.CycleCombatMode(playerNum)
    TDDUPCompanionCore.state.combatMode = "vanilla_melee_bridge"
    TDDUPCompanionCore.state.simulateDamage = false
    TDDUPCompanionCore.state.scriptedCombatDamageDisabled = true
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Combat mode is Java bridge / vanilla input in CompanionCore050.")
end

function TDDUPCompanionCore.ToggleFirearmNativeOnly(playerNum)
    TDDUPCompanionCore.state.firearmNativeOnly = true
    TDDUPCompanionCore.state.combatMode = "vanilla_melee_bridge"
    TDDUPCompanionCore.state.simulateDamage = false
    TDDUPCompanionCore.state.scriptedCombatDamageDisabled = true
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Active spouse firearm combat is disabled. Firearm support is maintenance-only.")
end

function TDDUPCompanionCore.ToggleFirearmAimGate(playerNum)
    TDDUPCompanionCore.state.firearmStrictAimGate = false
    TDDUPCompanionCore.state.firearmAimGate = nil
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Firearm aim gate is disabled because spouse firearm combat is disabled.")
end

function TDDUPCompanionCore.CycleCombatDriver(playerNum)
    TDDUPCompanionCore.state.combatDriver = "java_commit_state_probe"
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Combat driver: CompanionCore050 commit-state Java test; combat test active.")
end


function TDDUPCompanionCore.ToggleExperimentalFirearmBridge(playerNum)
    TDDUPCompanionCore.state.firearmAttackBridgeEnabled = false
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Active firearm bridge is removed. Melee is the stable combat baseline.")
end

function TDDUPCompanionCore.ToggleFinalizeDead(playerNum)
    TDDUPCompanionCore.state.finalizeDeadZombies = false
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Finalize/direct zombie death is disabled in CompanionCore050; lifecycle probe uses vanilla input only.")
end

function TDDUPCompanionCore.ForceFinalizeNearest(playerNum)
    local player = P.getPlayerSafe(playerNum)
    P.say(player, "Force-finalize is disabled in CompanionCore050; Java bridge uses vanilla input only.")
end





-- 0.7.13 compile-safety tail:
-- The old 0.7.12 tail carried extra local helper functions in this already-large
-- file and could push Kahlua over the "200 local variables" main-chunk limit.
-- Inventory/trade/equip UI now lives in TDDUPCompanionInventoryUI_Client.lua.
function TDDUPCompanionCore._AddDebugContextOption(context, label, fn)
    if context and context.addOption then
        return context:addOption(label, nil, fn)
    end
    return nil
end

function TDDUPCompanionCore.OnFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test then return end
    if not TDDUPCompanionCore or not TDDUPCompanionCore.state then return end
    if TDDUPCompanionCore.state.showFrameworkDebugContext ~= true then return end

    TDDUPCompanionCore._AddDebugContextOption(context, "TDDUP Emergency Unlock Player", function()
        TDDUPCompanionCore.UnlockPlayerControl(playerNum)
    end)

    TDDUPCompanionCore._AddDebugContextOption(context, "Spawn Spouse", function()
        TDDUPCompanionCore.Spawn(playerNum)
    end)

    if TDDUPCompanionCore.state.npc then
        TDDUPCompanionCore._AddDebugContextOption(context, "Follow", function()
            TDDUPCompanionCore.SetMode(playerNum, "follow")
        end)
        TDDUPCompanionCore._AddDebugContextOption(context, "Stay", function()
            TDDUPCompanionCore.SetMode(playerNum, "stay")
        end)
        TDDUPCompanionCore._AddDebugContextOption(context, "Equip Best Weapon", function()
            TDDUPCompanionCore.EquipBestWeapon(playerNum, "auto")
        end)

        TDDUPCompanionCore._AddDebugContextOption(context, "Dismiss Spouse", function()
            TDDUPCompanionCore.Dismiss(playerNum)
        end)
    end
end

if Events and Events.OnTick and TDDUPCompanionCore._mainBrainTickHooked ~= true then
    Events.OnTick.Add(TDDUPCompanionCore.OnTick)
    TDDUPCompanionCore._mainBrainTickHooked = true
    P.log("Main OnTick brain registered.")
end

if Events and Events.OnFillWorldObjectContextMenu and TDDUPCompanionCore._debugWorldContextHooked ~= true then
    Events.OnFillWorldObjectContextMenu.Add(TDDUPCompanionCore.OnFillWorldObjectContextMenu)
    TDDUPCompanionCore._debugWorldContextHooked = true
end

P.log("Loaded TDDUP CompanionCore v1.1.2: follow/stay/guard, melee, vehicle, shell safety, and household handoff active; legacy health-state and Relax owners removed.")
