print("[WolfBond DirectControl v1.1.8] loaded hotbarOwnership=true hotbarUISlotMemory=true reciprocalIdle=true")
WolfBond = WolfBond or {}
WolfBond.DirectControl = WolfBond.DirectControl or {}
local D = WolfBond.DirectControl
D.VERSION = "hf99-rail-household-handoff"
D.active = D.active == true
D.originalPlayer = D.originalPlayer or nil
D.controlledSpouse = D.controlledSpouse or nil
D.bondedSpouse = D.bondedSpouse or nil
D.partnerOrderAtSwitch = D.partnerOrderAtSwitch or nil
D.uiSettle = D.uiSettle or nil
D.passivePartnerFault = D.passivePartnerFault or false
D.inheritedLease = D.inheritedLease or {
    active = false,
    order = nil,
    queueAtSwitch = 0,
    fullAPI = false,
    fullAPIPipeline = false,
    functionalLocations = false,
    functionalRest = false,
    homeChores = false,
    manualPath = false,
    draggingCorpse = false,
    cancelReason = nil,
}

local function log(msg)
    print("[WolfBond DirectControl R13X] " .. tostring(msg))
end

local function classAvailable(name)
    local value = rawget(_G, name)
    return value ~= nil, value
end

local function player0()
    local p=nil
    pcall(function()
        if getSpecificPlayer then p=getSpecificPlayer(0) end
        if not p and getPlayer then p=getPlayer() end
    end)
    return p
end

local function partnerLike(ch)
    if not ch or not ch.getModData then return false end
    local ok, md = pcall(function() return ch:getModData() end)
    if not ok or not md then return false end
    return md.TDDUP_IsPartnerNPC == true
        or md.TDDUP_CompanionActor == true
        or md.TDDUP_AdoptedExternalSpouse == true
        or md.wolfCompanionFrameworkAdopted == true
        or md.tddupCompanionMember == true
        or md.TDDUP_BrainId ~= nil
        or (md.tddupCompanionId ~= nil
            and tostring(md.tddupCompanionId) ~= "wolfcompanion_original_player")
end

local function spouse()
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if state and state.npc then
        D.bondedSpouse = state.npc
        return state.npc
    end

    if D.bondedSpouse then return D.bondedSpouse end
    if D.active and D.controlledSpouse then return D.controlledSpouse end

    local current=player0()

    if WolfCompanion and type(WolfCompanion.members)=="table" then
        for i=1,#WolfCompanion.members do
            local candidate=WolfCompanion.members[i]
            if candidate and candidate~=current and partnerLike(candidate) then
                D.bondedSpouse=candidate
                return candidate
            end
        end
    end

    pcall(function()
        if IsoPlayer and IsoPlayer.getPlayers then
            local players=IsoPlayer.getPlayers()
            if players and players.size then
                for i=0,players:size()-1 do
                    local candidate=players:get(i)
                    if candidate and candidate~=current and partnerLike(candidate) then
                        D.bondedSpouse=candidate
                        return
                    end
                end
            end
        end
    end)

    return D.bondedSpouse
end

local function actorName(ch)
    if not ch then return "nil" end
    local value=nil
    pcall(function()
        if ch.getDescriptor and ch:getDescriptor() and ch:getDescriptor().getForename then
            value=ch:getDescriptor():getForename()
        end
        if (not value or value=="") and ch.getUsername then value=ch:getUsername() end
    end)
    return tostring(value or ch)
end

local function getVehicle(ch)
    local v=nil
    pcall(function()
        if ch and ch.getVehicle then v=ch:getVehicle() end
    end)
    return v
end

local function dist2(a,b)
    if not a or not b then return 999999 end
    local dx=a:getX()-b:getX()
    local dy=a:getY()-b:getY()
    local dz=a:getZ()-b:getZ()
    return dx*dx+dy*dy+25*dz*dz
end

local function clearActions(ch)
    if not ch then return end
    pcall(function()
        if ISTimedActionQueue and ISTimedActionQueue.clear then
            ISTimedActionQueue.clear(ch)
        end
    end)
end

local function timedQueueSize(ch)
    if not ch or not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then return 0 end
    local q=nil
    pcall(function() q=ISTimedActionQueue.getTimedActionQueue(ch) end)
    if q and q.queue and type(q.queue)=="table" then return #q.queue end
    return 0
end

local function isDraggingCorpse(ch)
    local value=false
    pcall(function()
        if ch and ch.isDraggingCorpse then value=ch:isDraggingCorpse()==true end
    end)
    return value
end

-- HF97: only stable, stopped vehicle ownership handoffs; never move seats.
local function markReciprocal(actor, enabled)
    if not actor then return end
    pcall(function() actor:getModData().TDDUP_HF97_ReciprocalPartner = enabled and true or nil end)
end

local function actorReady(ch)
    if not ch then return false end
    local ok, ready = pcall(function()
        if ch:isDead() then return false end
        if ch.isClimbing and ch:isClimbing() then return false end
        if ch.isAsleep and ch:isAsleep() then return false end
        return true
    end)
    return ok and ready == true
end

local function vehicleHandoff(a,b,allowMixed)
    if not actorReady(a) or not actorReady(b) then return false,"actor_unavailable" end
    local rr=rawget(_G,"RR")
    if rr and rr.Household and rr.Household.prepareSwap then
        local ok,why,snap=rr.Household.prepareSwap(a,b)
        if not ok then return false,why end
        if snap then return true,"rail_ready",snap end
    elseif rr and ((rr.Ride and rr.Ride.current) or (rr.LocoWalkClient and rr.LocoWalkClient.cur) or (rr.CarInteriorClient and (rr.CarInteriorClient.cur or rr.CarInteriorClient.climb))) then
        return false,"rail_household_adapter_required"
    end
    local va,vb=getVehicle(a),getVehicle(b)
    if not va and not vb then return true,"on_foot",nil end
    if va and vb and va~=vb then return false,"different_vehicles" end
    if (not va or not vb) and not allowMixed then return false,"both_must_be_seated" end
    local v=va or vb
    local C=TDDUPCompanionCore
    if not C or not C.vehicleStoppedVerified or not C.vehicleSeatSafe then return false,"vehicle_api_missing" end
    if not C.vehicleStoppedVerified(v) then return false,"stop_vehicle_first" end
    if timedQueueSize(a)>0 or timedQueueSize(b)>0 then return false,"finish_vehicle_action_first" end
    local sa=va and C.vehicleSeatSafe(v,a) or -1
    local sb=vb and C.vehicleSeatSafe(v,b) or -1
    if (va and sa<0) or (vb and sb<0) or (va and vb and sa==sb) then return false,"seat_not_verified" end
    if (not va or not vb) and dist2(a,b)>64 then return false,"spouse_too_far" end
    return true,"vehicle_ready",{vehicle=v,a=a,b=b,va=va,vb=vb,sa=sa,sb=sb}
end

local function seatsUnchanged(snapshot)
    if not snapshot then return true end
    if snapshot.rail then return RR and RR.Household and RR.Household.commitSwap(snapshot)==true end
    local C=TDDUPCompanionCore
    if getVehicle(snapshot.a)~=snapshot.va or getVehicle(snapshot.b)~=snapshot.vb then return false end
    return (not snapshot.va or C.vehicleSeatSafe(snapshot.vehicle,snapshot.a)==snapshot.sa)
       and (not snapshot.vb or C.vehicleSeatSafe(snapshot.vehicle,snapshot.b)==snapshot.sb)
end

local function snapshotInheritedWork(ch)
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    local brain=state and state.brain or nil
    local lease=D.inheritedLease
    local order=string.lower(tostring(brain and brain.order or ""))
    if order=="relax" then order="stay" end -- legacy save migration
    lease.order=order
    D.partnerOrderAtSwitch=lease.order
    lease.queueAtSwitch=timedQueueSize(ch)
    lease.draggingCorpse=isDraggingCorpse(ch)
    lease.cancelReason=nil
    lease.active = lease.queueAtSwitch>0 or lease.draggingCorpse==true
    if state then state.directControlCarryTask=lease.active end
    log("INHERITED LEASE snapshot"
        .." active="..tostring(lease.active)
        .." order="..tostring(lease.order)
        .." queue="..tostring(lease.queueAtSwitch)
        .." draggingCorpse="..tostring(lease.draggingCorpse))
    return lease.active
end

local function inheritedWorkStillActive(ch)
    local lease=D.inheritedLease
    if lease.active~=true then return false end
    if timedQueueSize(ch)>0 then return true end
    if isDraggingCorpse(ch) then return true end
    return false
end

local function releaseInheritedLease(reason)
    local lease=D.inheritedLease
    if lease.active~=true then return false end
    lease.active=false
    lease.cancelReason=tostring(reason or "finished")
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if state then state.directControlCarryTask=false end
    log("INHERITED LEASE released reason="..tostring(lease.cancelReason))
    return true
end

local function cancelInheritedLease(reason)
    local ch=D.controlledSpouse
    if D.inheritedLease.active~=true then return false end
    pcall(function()
        if ch and ISTimedActionQueue and ISTimedActionQueue.clear then
            ISTimedActionQueue.clear(ch)
        end
    end)
    return releaseInheritedLease("player_intent_"..tostring(reason))
end

local function settleInventoryOwnership(active, partner, reason)
    local okRebind, rebindWhy = false, "inventory_module_missing"
    local okHotbar, hotbarWhy = false, "hotbar_rebind_missing"
    local okPartner = false

    if TDDUPCompanionCore and type(TDDUPCompanionCore.RebindLocalPlayerInventoryUI)=="function" then
        local ok, a, b = pcall(
            TDDUPCompanionCore.RebindLocalPlayerInventoryUI,
            0, active, reason
        )
        okRebind = ok and a == true
        rebindWhy = ok and tostring(b) or tostring(a)
    end

    if TDDUPCompanionCore and type(TDDUPCompanionCore.RebindLocalPlayerHotbar)=="function" then
        local ok, a, b = pcall(
            TDDUPCompanionCore.RebindLocalPlayerHotbar,
            0, active, reason
        )
        okHotbar = ok and a == true
        hotbarWhy = ok and tostring(b) or tostring(a)
    end

    if TDDUPCompanionCore and type(TDDUPCompanionCore.RetargetPartnerInventory)=="function" then
        local ok, result = pcall(
            TDDUPCompanionCore.RetargetPartnerInventory,
            0, partner, reason
        )
        okPartner = ok and result ~= false
    end

    log("UI_SETTLE active="..actorName(active)
        .." partner="..actorName(partner)
        .." rebind="..tostring(okRebind)
        .." rebindWhy="..tostring(rebindWhy)
        .." hotbar="..tostring(okHotbar)
        .." hotbarWhy="..tostring(hotbarWhy)
        .." partnerRetarget="..tostring(okPartner)
        .." reason="..tostring(reason))

    return okRebind and okHotbar
end

local function scheduleUISettle(active, partner, reason)
    D.uiSettle = {
        active = active,
        partner = partner,
        reason = tostring(reason or "handoff"),
        remaining = 4,
    }
    settleInventoryOwnership(active, partner, tostring(reason or "handoff")..":immediate")
end

local function processUISettle(ch)
    local s = D.uiSettle
    if not s or (tonumber(s.remaining) or 0) <= 0 then return end
    if ch ~= s.active then return end

    settleInventoryOwnership(
        s.active, s.partner,
        tostring(s.reason)..":retry"..tostring(5 - (tonumber(s.remaining) or 0))
    )

    s.remaining = (tonumber(s.remaining) or 0) - 1
    if s.remaining <= 0 then
        D.uiSettle = nil
    end
end

local function monitorControlledPlayer(ch)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("directControl.OnPlayerUpdate.invoke", 1) end
    local settleBefore = D.uiSettle and tonumber(D.uiSettle.remaining) or 0
    processUISettle(ch)
    if settleBefore > 0 and perf and perf.Active then perf.Active("directControl.uiSettle.retry", 1) end

    if D.active~=true or ch~=D.controlledSpouse then return end
    if perf and perf.Active then perf.Active("directControl.OnPlayerUpdate.active", 1) end

    -- R13X7A: do not use the later-declared passive-controller helper here. It is
    -- declared later in this file, so R13X7's earlier monitor closure resolved
    -- it as nil and threw every OnPlayerUpdate after a successful switch.
    local PP = WolfBond and WolfBond.PassivePartner or nil
    if D.passivePartnerFault ~= true and PP and type(PP.update)=="function" then
        local previousPathTick = PP.state and PP.state.lastPathTick or nil
        local perfStarted = perf and perf.Begin and perf.Begin("passiveFollow.update") or nil
        local ok, err = pcall(PP.update, ch)
        if perf and perf.Finish then perf.Finish("passiveFollow.update", perfStarted) end
        local currentPathTick = PP.state and PP.state.lastPathTick or nil
        if currentPathTick ~= nil and currentPathTick ~= previousPathTick and perf and perf.Count then
            perf.Count("passiveFollow.pathRefresh", 1)
        end
        if not ok then
            D.passivePartnerFault = true
            log("PASSIVE_PARTNER UPDATE DISABLED reason=" .. tostring(err))
            pcall(function()
                if PP and type(PP.stop)=="function" then
                    PP.stop("update_error_fail_closed")
                end
            end)
        end
    end

    if D.inheritedLease.active~=true then return end

    local aiming=false
    local attacking=false
    pcall(function() if ch.isAiming then aiming=ch:isAiming()==true end end)
    pcall(function() if ch.isAttacking then attacking=ch:isAttacking()==true end end)

    if aiming then
        cancelInheritedLease("aim")
        return
    end
    if attacking then
        cancelInheritedLease("attack")
        return
    end

    -- Vanilla timed actions already own their normal movement/action cancellation.
    -- Do not interpret inherited AI/path movement as player intent here.
    if inheritedWorkStillActive(ch)~=true then
        releaseInheritedLease("inherited_work_completed")
    end
end

if Events and Events.OnPlayerUpdate and D._leasePlayerUpdateInstalled~=true then
    D._leasePlayerUpdateInstalled=true
    Events.OnPlayerUpdate.Add(monitorControlledPlayer)
end

function WolfBondCancelInheritedTask()
    return cancelInheritedLease("manual_cancel")
end

local function pauseCompanion(ch)
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if state then
        state.directControlActive=true
        state.directControlNpc=ch
        state.pendingHit=nil
    end

    -- Household commands are one-shot AI jobs and never carry into player control.
    pcall(function()
        if TDDUPHousehold and type(TDDUPHousehold.cancel)=="function" then
            TDDUPHousehold.cancel(ch,"direct_control",true)
        end
    end)
    snapshotInheritedWork(ch)
end

local function resumeCompanion()
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if state then
        state.directControlActive=false
        state.directControlNpc=nil
    end
end

local function ownershipSnapshot(label, expected)
    local slot=nil
    local instance=nil
    local camera=nil
    local localFlag=nil

    pcall(function() slot=getSpecificPlayer and getSpecificPlayer(0) or nil end)
    pcall(function()
        if IsoPlayer and IsoPlayer.getInstance then instance=IsoPlayer.getInstance() end
    end)
    pcall(function()
        if IsoCamera and IsoCamera.getCameraCharacter then camera=IsoCamera.getCameraCharacter() end
    end)
    pcall(function()
        if expected and expected.isLocalPlayer then localFlag=expected:isLocalPlayer() end
    end)

    log(tostring(label)
        .. " slot0=" .. actorName(slot)
        .. " instance=" .. actorName(instance)
        .. " camera=" .. actorName(camera)
        .. " expected=" .. actorName(expected)
        .. " expectedIsLocal=" .. tostring(localFlag)
        .. " slotMatch=" .. tostring(slot==expected)
        .. " instanceMatch=" .. tostring(instance==expected)
        .. " cameraMatch=" .. tostring(camera==expected))

    return slot==expected, instance==expected, camera==expected, localFlag==true
end

local function applyLocalOwnership(ch)
    local hasPlayerClass = rawget(_G,"IsoPlayer") ~= nil
    local hasCameraClass = rawget(_G,"IsoCamera") ~= nil

    if not hasPlayerClass then return false,"global_IsoPlayer_missing" end
    if not hasCameraClass then return false,"global_IsoCamera_missing" end
    if type(IsoPlayer.setLocalPlayer)~="function" then return false,"IsoPlayer.setLocalPlayer_missing" end
    if type(IsoPlayer.setInstance)~="function" then return false,"IsoPlayer.setInstance_missing" end
    if type(IsoCamera.setCameraCharacter)~="function" then return false,"IsoCamera.setCameraCharacter_missing" end

    local before=player0()
    log("ownership apply begin"
        .. " beforeSlot0=" .. actorName(before)
        .. " target=" .. actorName(ch)
        .. " IsoPlayerGlobal=" .. tostring(IsoPlayer)
        .. " IsoCameraGlobal=" .. tostring(IsoCamera))

    local ok,err=pcall(function()
        IsoPlayer.setLocalPlayer(0,ch)
        IsoPlayer.setInstance(ch)
        IsoCamera.setCameraCharacter(ch)
    end)
    if not ok then
        return false,"ownership_call_error:"..tostring(err)
    end

    local slotOK,instanceOK,cameraOK,localOK=ownershipSnapshot("ownership verify",ch)
    if slotOK~=true then return false,"slot0_not_replaced" end
    if instanceOK~=true then return false,"singleton_not_replaced" end
    if cameraOK~=true then return false,"camera_not_replaced" end
    if localOK~=true then return false,"target_not_local_player" end

    return true,"ownership_verified"
end

local function neutralizeDemotedPlayerMotion(ch)
    if not ch then return end
    pcall(function() if ch.setAutoWalk then ch:setAutoWalk(false) end end)
    pcall(function() if ch.setMoving then ch:setMoving(false) end end)
    pcall(function() if ch.setRunning then ch:setRunning(false) end end)
    pcall(function() if ch.setSprinting then ch:setSprinting(false) end end)
    pcall(function() if ch.setMoveDelta then ch:setMoveDelta(0.0) end end)
    pcall(function() if ch.setIgnoreMovement then ch:setIgnoreMovement(false) end end)
    pcall(function() if ch.setBlockMovement then ch:setBlockMovement(false) end end)
end

local function rearmPartnerOrder(target, leader)
    if not target or not leader then return false,"missing_actor" end

    local order=string.lower(tostring(D.partnerOrderAtSwitch
        or (D.inheritedLease and D.inheritedLease.order)
        or "follow"))

    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    local brain=state and state.brain or nil
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private or nil

    if state then
        state.npc=target
        state.npcSquare=target.getSquare and target:getSquare() or state.npcSquare
    end

    if getVehicle(target) or (RR and RR.Household and RR.Household.isHeld(target)) then
        -- Do not cancel/reissue a walking path while the former player is seated.
        if brain then
            brain.order=order~="" and order or "follow"
            brain.requestedOrder=brain.order
            brain.targetPlayer=leader
            brain.path=nil; brain.pathTarget=nil; brain.targetZombie=nil
        end
        return true,"seated_order_rearmed"
    end
    if order=="follow" or order=="" then
        -- Switching a local IsoPlayer back to AI can leave an old player movement
        -- vector, combat target, or completed path lease even though brain.order
        -- still says "follow". Re-arm the intent without clearing vanilla queues.
        if P and type(P.resetFollowPathLease)=="function" then
            pcall(P.resetFollowPathLease,target,"direct-control-switch-back",true)
        end
        if P and type(P.clearHeldAttackState)=="function" then
            pcall(P.clearHeldAttackState,target)
        end

        if state then
            state.pendingHit=nil
            state.lastTargetId=nil
            state.lastTargetZombieRef=nil
            state.directControlFollowRearmUntilTick=(tonumber(state.tick or 0) or 0)+180
        end

        if brain then
            brain.order="follow"
            brain.requestedOrder="follow"
            brain.targetPlayer=leader
            brain.targetZombie=nil
            brain.path=nil
            brain.pathTarget=nil
            brain.currentTask=nil
            brain.lastAction="direct-control-follow-rearm"
        end

        pcall(function()
            if WolfCompanion and WolfCompanion.setHardMovementLock then
                WolfCompanion.setHardMovementLock(target,false)
            end
        end)

        pcall(function()
            if WolfCompanion and WolfCompanion.setCommand then
                WolfCompanion.setCommand(target,"follow",leader)
            elseif WolfCompanion and WolfCompanion.commandFollow then
                WolfCompanion.commandFollow(target)
            end
        end)

        log("FOLLOW_REARM target="..actorName(target)
            .." leader="..actorName(leader)
            .." order=follow"
            .." leaseActive="..tostring(D.inheritedLease and D.inheritedLease.active==true))
        return true,"follow_rearmed"

    elseif order=="stay" or order=="guard" then
        if D.inheritedLease and D.inheritedLease.active==true then
            log("ORDER_RESTORE deferred order="..order.." reason=inherited_lease")
            return true,"deferred"
        end
        pcall(function()
            if order=="guard" and WolfCompanion and WolfCompanion.commandGuardPosition then
                WolfCompanion.commandGuardPosition(target)
            elseif WolfCompanion and WolfCompanion.commandStay then
                WolfCompanion.commandStay(target)
            end
        end)
        log("ORDER_RESTORE target="..actorName(target).." order="..order)
        return true,order.."_rearmed"

    elseif order=="relax" then
        -- Legacy saves may still carry this string; Relax was removed in v1.1.
        pcall(function()
            if WolfCompanion and WolfCompanion.commandStay then
                WolfCompanion.commandStay(target)
            end
        end)
        D.partnerOrderAtSwitch="stay"
        log("ORDER_RESTORE migrated legacy relax -> stay target="..actorName(target))
        return true,"legacy_relax_migrated_to_stay"
    end

    return false,"unknown_order:"..order
end

local function restoreCharacterFlags(original,target)
    pcall(function()
        if original then
            original:setNpc(false)
            original:setBlockMovement(false)
            if original.setZombiesDontAttack then original:setZombiesDontAttack(false) end
        end
        if target then
            target:setNpc(true)
            target:setBlockMovement(false)
        end
    end)
end

local function restoreBondedSpouse(target, reason)
    if not target then return false end
    D.bondedSpouse=target

    local Q=WolfCompanion and WolfCompanion.PlayerIdentityQuarantine or nil
    if Q and type(Q.repairDirectControlIdentity)=="function" then
        pcall(Q.repairDirectControlIdentity,target,reason or "direct_control")
    end

    local state=TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if state then
        state.npc=target
        pcall(function()
            if target.getSquare then state.npcSquare=target:getSquare() end
        end)
    end

    if WolfCompanion then
        WolfCompanion.members=WolfCompanion.members or {}
        local found=false
        for i=1,#WolfCompanion.members do
            if WolfCompanion.members[i]==target then found=true break end
        end
        if not found then table.insert(WolfCompanion.members,target) end
    end

    return true
end

function D.canSwitch()
    if D.active==true then return false,"already_active" end
    if isClient and isClient() then return false,"multiplayer_not_supported" end

    local original=player0()
    local target=spouse()

    if not original or not target or original==target then
        return false,"player_or_spouse_missing"
    end
    local safe, why, snapshot=vehicleHandoff(original,target,false)
    if not safe then return false,why end
    if not snapshot and dist2(original,target)>64 then return false,"spouse_too_far" end

    return true,"ready",original,target,snapshot
end

local function passivePartnerController()
    return WolfBond and WolfBond.PassivePartner or nil
end

local function startPassiveOriginal(original, controlled, reason)
    local PP = passivePartnerController()
    if not PP or type(PP.start) ~= "function" then
        log("PASSIVE_PARTNER unavailable")
        return false, "controller_missing"
    end

    -- The original player's passive order is independent from the spouse's AI
    -- order.  First use defaults to Follow; later direct-control sessions remember
    -- whichever reciprocal Stay/Follow command was last given to this actor.
    local order = "follow"
    pcall(function()
        local md = original.getModData and original:getModData() or nil
        local saved = md and string.lower(tostring(md.WolfBondPassivePartnerOrder or "")) or ""
        if saved == "stay" or saved == "follow" then order = saved end
    end)

    local ok, result, why = pcall(PP.start, original, controlled, order, reason)
    if not ok then
        log("PASSIVE_PARTNER start error=" .. tostring(result))
        return false, tostring(result)
    end

    log("PASSIVE_PARTNER start result=" .. tostring(result)
        .. " mode=" .. tostring(why)
        .. " sourceOrder=" .. tostring(order))
    return result == true, why
end

local function stopPassiveOriginal(reason)
    local PP = passivePartnerController()
    if not PP or type(PP.stop) ~= "function" then return false, "controller_missing" end
    local ok, result, why = pcall(PP.stop, reason)
    if not ok then
        log("PASSIVE_PARTNER stop error=" .. tostring(result))
        return false, tostring(result)
    end
    return result == true, why
end

function D.setPassivePartnerOrder(order)
    if D.active ~= true then return false, "direct_control_inactive" end
    local PP = passivePartnerController()
    if not PP or type(PP.setOrder) ~= "function" then
        return false, "passive_partner_order_api_missing"
    end
    local ok, result, why = pcall(PP.setOrder, order, "direct_control_wheel")
    if not ok then
        log("PASSIVE_ORDER command error=" .. tostring(result))
        return false, tostring(result)
    end
    return result == true, why
end

function D.getPassivePartnerOrder()
    local PP = passivePartnerController()
    if not PP or type(PP.getOrder) ~= "function" then return nil end
    local ok, result = pcall(PP.getOrder)
    if ok then return result end
    return nil
end

local function captureHotbarAssignments(actor, reason)
    if TDDUPCompanionCore and type(TDDUPCompanionCore.CaptureLocalPlayerHotbarAssignments) == "function" then
        local ok, captured, count = pcall(
            TDDUPCompanionCore.CaptureLocalPlayerHotbarAssignments,
            0, actor, reason
        )
        log("HOTBAR_CAPTURE actor=" .. actorName(actor)
            .. " ok=" .. tostring(ok and captured == true)
            .. " count=" .. tostring(ok and count or 0)
            .. " reason=" .. tostring(reason))
    end
end

function D.switchToSpouse()
    local ready,why,original,target,seatSnapshot=D.canSwitch()
    if ready~=true then
        log("SWITCH BLOCKED reason="..tostring(why))
        return false,why
    end

    ownershipSnapshot("before switch",original)
    captureHotbarAssignments(original, "switch_to_spouse:pre_handoff")

    D.originalPlayer=original
    D.controlledSpouse=target
    D.bondedSpouse=target
    D.passivePartnerFault=false
    restoreBondedSpouse(target,"before_switch_to_spouse")

    markReciprocal(original,true)
    pauseCompanion(target)
    -- Ownership change is not an action-cancel event. Preserve original player's
    -- current vanilla queue as well; reciprocal AI will be added separately.

    pcall(function()
        original:setBlockMovement(true)
        original:setNpc(true)
        if original.setZombiesDontAttack then original:setZombiesDontAttack(true) end

        target:setNpc(false)
        target:setBlockMovement(false)
        if target.setAutoWalk then target:setAutoWalk(false) end
    end)

    local ok,swapWhy=applyLocalOwnership(target)
    if ok and not seatsUnchanged(seatSnapshot) then ok=false; swapWhy="seat_changed_during_handoff" end
    if ok~=true then
        log("SWITCH FAILED reason="..tostring(swapWhy).." rollingBack=true")
        local rollbackOK,rollbackWhy=applyLocalOwnership(original)
        restoreCharacterFlags(original,target)
        markReciprocal(original,false)
        resumeCompanion()
        D.originalPlayer=nil
        D.controlledSpouse=nil
        D.active=false
        log("ROLLBACK result="..tostring(rollbackOK).." reason="..tostring(rollbackWhy))
        return false,swapWhy
    end

    D.active=true
    restoreBondedSpouse(target,"after_switch_to_spouse")
    startPassiveOriginal(original,target,"switch_to_spouse")
    scheduleUISettle(target, original, "switch_to_spouse")
    log("SWITCHED TO SPOUSE target="..actorName(target)
        .." original="..actorName(original)
        .." verified=true")
    return true,"switched_to_spouse"
end

function D.switchBack()
    if D.active~=true then return false,"not_active" end

    local original=D.originalPlayer
    local target=D.controlledSpouse
    if not original or not target then return false,"saved_actor_missing" end
    -- Returning is allowed if one actor has already exited the stopped vehicle nearby.
    local safe,why,seatSnapshot=vehicleHandoff(target,original,true)
    if not safe then return false,why end

    ownershipSnapshot("before switch back",target)
    captureHotbarAssignments(target, "switch_back:pre_handoff")

    -- The original player may currently be walking under the reciprocal passive
    -- controller. Release that movement owner before making the actor local again.
    stopPassiveOriginal("switch_back_pre_handoff")

    -- Switching back also preserves whatever vanilla action the controlled spouse
    -- is still performing. Companion ownership resumes after the handoff.
    local ok,why=applyLocalOwnership(original)
    if ok and not seatsUnchanged(seatSnapshot) then ok=false; why="seat_changed_during_handoff" end
    if ok~=true then
        local restored,restoreWhy=applyLocalOwnership(target)
        log("SWITCH BACK FAILED reason="..tostring(why)
            .." rollback="..tostring(restored).." rollbackReason="..tostring(restoreWhy))
        if restored then startPassiveOriginal(original,target,"switch_back_failed_restore") end
        return false,why
    end

    local hadInheritedLease = D.inheritedLease and D.inheritedLease.active == true

    if not hadInheritedLease then
        neutralizeDemotedPlayerMotion(target)
    end

    restoreCharacterFlags(original,target)
    markReciprocal(original,false)
    restoreBondedSpouse(target,"switch_back")
    resumeCompanion()

    -- Re-arm the exact behavioral order after local-player ownership has returned.
    -- Follow needs an explicit path/target reset because brain.order alone is not
    -- enough after a local-player round trip.
    rearmPartnerOrder(target,original)

    releaseInheritedLease("switch_back_preserve_action")

    D.active=false
    D.originalPlayer=nil
    D.controlledSpouse=nil
    D.bondedSpouse=target

    -- Run one post-handoff repair after active-player identity is Baylon again.
    restoreBondedSpouse(target,"switch_back_post_local")
    scheduleUISettle(original, target, "switch_back")

    log("SWITCHED BACK original="..actorName(original)
        .." spouseAIResumed=true verified=true")
    return true,"switched_back"
end

function WolfBondSwitchToSpouse() return D.switchToSpouse() end
function WolfBondSwitchBack() return D.switchBack() end
function WolfBondSetPassivePartnerOrder(order) return D.setPassivePartnerOrder(order) end
function WolfBondGetPassivePartnerOrder() return D.getPassivePartnerOrder() end
function WolfBondDirectControlStatus()
    local target=D.active and D.controlledSpouse or player0()
    ownershipSnapshot("manual status",target)
    log("manual status leaseActive="..tostring(D.inheritedLease.active)
        .." leaseOrder="..tostring(D.inheritedLease.order)
        .." queue="..tostring(timedQueueSize(target)))
    local PP = passivePartnerController()
    if PP and type(PP.status)=="function" then pcall(PP.status) end
    return D.active==true
end

local function repairPreviousR13Pollution()
    local Q=WolfCompanion and WolfCompanion.PlayerIdentityQuarantine or nil
    if Q and type(Q.repairAnyPartnerIdentity)=="function" then
        local ok,repaired,why=pcall(Q.repairAnyPartnerIdentity,"r13x2_module_load")
        log("identity repair scan ok="..tostring(ok)
            .." repaired="..tostring(repaired)
            .." reason="..tostring(why))
    end
    local candidate=spouse()
    if candidate then restoreBondedSpouse(candidate,"r13x2_module_load") end
end

pcall(repairPreviousR13Pollution)
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() pcall(repairPreviousR13Pollution) end)
end

local playerOK=rawget(_G,"IsoPlayer")~=nil
local cameraOK=rawget(_G,"IsoCamera")~=nil
log("loaded "..D.VERSION
    .." globalIsoPlayer="..tostring(playerOK)
    .." globalIsoCamera="..tostring(cameraOK)
    .." luajavaRequired=false identitySafe=true vehiclePolicy=verified_stopped_seats")

-- HF98: configurable native binding; existing ownership/vehicle guards unchanged.
local H = require "TDDUP_Hotkeys"
local function switchHotkey(key)
    if not H.matches("swap", key) then return end
    local actor=player0()
    if not actor then return end
    if isClient and isClient() then return end
    local paused=false
    pcall(function() if isGamePaused then paused=isGamePaused() end end)
    if paused or D._hf97SwitchBusy then return end
    D._hf97SwitchBusy=true
    local ok,result,why=pcall(function()
        if D.active then return D.switchBack() end
        return D.switchToSpouse()
    end)
    D._hf97SwitchBusy=false
    local messages={stop_vehicle_first="Stop the vehicle first.",both_must_be_seated="Both characters must be seated in the same vehicle.",different_vehicles="Characters are in different vehicles.",finish_vehicle_action_first="Finish the current vehicle action first.",seat_not_verified="Vehicle seat could not be verified.",spouse_too_far="Partner is too far away.",player_or_spouse_missing="No spouse available.",actor_unavailable="Character is unavailable."}
    if not ok or result~=true then
        pcall(function() actor:Say(messages[why] or "Cannot switch characters right now.") end)
        log("HF98 HOTKEY blocked "..tostring(why or result))
    else
        log("HF98 HOTKEY PASS "..tostring(why))
    end
end
if Events and Events.OnKeyPressed and not D._hf97SwitchHotkeyInstalled then
    D._hf97SwitchHotkeyInstalled=true
    Events.OnKeyPressed.Add(switchHotkey)
end
