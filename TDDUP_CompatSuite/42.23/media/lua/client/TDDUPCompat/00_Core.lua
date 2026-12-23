-- TDDUP Compatibility Suite P1 | Build 42.21 | isolated, optional bridge
-- Does not modify or replace any upstream mod files or TDDUP files.
TDDUPCompat = TDDUPCompat or {}
if TDDUPCompat.__P7CoreLoaded then return end
TDDUPCompat.__P7CoreLoaded = true
local C = TDDUPCompat
C.VERSION = "0.16.21.7-B42.23-RC4"
C.Config = C.Config or {
    CoolSitAcceptGuardPosition = true, -- Wheel Stay Here maps to guardposition in Farm P1 source
    Debug = false,
    TheodoreAmbientCare = true, -- R2 automatic nearby family dialogue
    TheodoreFamilyIntegration = true, -- optional P16.20 stationary watch and read-only assessment
    ShowCompatibilityContextMenu = false, -- opt-in; hidden does not disable autonomous care
    MicroAlign = true,         -- one small one-time alignment for PlayerGreetings' paired clips
    MaxAlignTiles = 0.46,      -- never move either actor further than this amount
    MaxGreetingDistance = 0.95, -- start within one tile; strict gate BEFORE dialogue or bond awards
    NativeActions = true,      -- original third-party timed actions, SP TEST ONLY
    NatureNeeds = true,        -- NaturesCall's native need simulation for inactive spouse (SP)
    ThreatDistance = 8,
    UseTDDUPAffection = true,  -- WBA kiss/hug -> PG; hold_hands -> stationary SilesCarry
    RenameWheelSlice = true,   -- add separate Slow Dance beside original Hold Hands
    AutoCareStay = true,       -- P9: bounded live-spouse Stay personal care (no snapshot action playback)
    AutoInventoryNeeds = true, -- TDDUP SurvivalSelfCare (real food and drinks in inventory)
    AutoWashNeed = true,       -- TDDUP Household wash using a reachable water source
    AutoBrushCare = false,     -- manual toothbrushing proven; auto only after user opts in
    CoordinatedStayCare = true, -- replaces P8 EveryOneMinute autocare check
    AutoToiletFill = 70,      -- Nature's Call: warning threshold is 70 / 120
    AutoBrushHygiene = 70,    -- Lifestyle: higher means dirtier
    AutoShowerGrime = 70,     -- TABAS: higher means dirtier
    ExperimentalTABASShower = false, -- risky animation-owned action: opt-in
    AutoTABASShower = true, -- P16 safe light shower/bath when TABAS grime reaches threshold
    AutoCoolSitStay = true,      -- P4: requested Stay ambient rest is ON; menu can toggle per session
    CoolSitRadius = 6,            -- same-building, same-floor scan radius in tiles
    CoolSitStayDelayMs = 5000,    -- wait after entering Stay before seeking rest
    CoolSitRetryMs = 45000,      -- no repeated scans on failure
    CoolSitMaxPathMs = 22000,    -- stop after a failed/stalled path
    CoolSitAllowBed = false,      -- bed anchors need a more thorough safety pass
    CoolSitAlignOnce = false,    -- NO spouse position snapping by default
    CoolSitAlignMax = 0.45,     -- hard one-time max if consciously enabled
    CoolSitCouchAlignOnce = true, -- P8: test ONLY for couches; one bounded seating correction, never repeated
    CoolSitCouchAlignMax = 0.85,  -- P8 hard limit in tiles, smaller than CoolSit's 1.0 snap
    CareSupplyRadius = 7, -- loaded, same-building supply scan; no cross-building looting
    CareSupplyMaxPathMs = 18000,
    CareSupplySettleMs = 850,
    SimulatedTABASHygiene = true, -- bounded timed wash; never TABAS player-owned bath session
    CareSearchRadius = 7,   -- P4: toilet discovery distance for Stay-owned pathfinding
    CareMaxPathMs = 22000,  -- P4: abort stalled bathroom approach
    CareArrivalSettleMs = 850, -- P15: require full stop before toilet timed action
    CareArrivalStillDelta = 0.025, -- P15: tolerate harmless character microdrift
    GreetingStartDelayMs = 850, -- P15: let Relationship radial close and animations return to idle
    GreetingStartTimeoutMs = 2800, -- P15: abort rather than trigger paired emote during a busy transition
    CareRadius = 2,         -- already beside fixture only; no Stay path changes
    CareRetryMs = 90000,   -- do not repeatedly interrupt rest for an unavailable facility
    CareReturnDelayMs = 1600, -- pause after self care, then nearest available CoolSit spot
    AutoClearHandsForPaired = true, -- P12: save/clear BOTH hand slots, then restore when paired action ends
    EnableSilesStationaryHands = true, -- optional only if ORIGINAL SilesCarryB42 mod is enabled
    StationaryHandsGap = 0.63, -- SilesCarry v0.5.11 handhold anchor gap
    StationaryHandsMaxAlign = 0.32, -- tiny ONE-TIME movement of spouse only; no per-tick movement
    StationaryHandsHoldMs = 5600, -- time for stationary linked-hands pose
    AutoBedtimeSpouse = true, -- SP visual sleep only; no simulated/offscreen sleep changes
    BedtimeSearchRadius = 3, -- player & spouse both near a real bed
    BedtimeMaxAlign = 0.9, -- one-time bed alignment; never repeat or exceed this
    BedtimeAllowFollow = true, -- player sleeping: allow a nearby following spouse to seek the bed temporarily

}
-- P7: use unfiltered logger: TDDUP's QuietConsole intentionally hides [TDDUP*] lines.
-- The companion mod's own quiet-console controls remain unchanged.
function C.trace(message)
    local out = (TDDUP and TDDUP.Console and TDDUP.Console.originalPrint) or print
    out("[CompatSuite P16] " .. tostring(message))
end
C.trace("CORE READY: autoRest="..tostring(C.Config.AutoCoolSitStay)
    .."; delayMs="..tostring(C.Config.CoolSitStayDelayMs))
C.active = nil
C._tick = 0
C._lastError = nil

local function call(obj, method, ...)
    if not obj then return nil end
    local f = obj[method]
    if type(f) ~= "function" and not f then return nil end
    local ok, result = pcall(f, obj, ...)
    if ok then return result end
    return nil
end
C.call = call
function C.log(s)
    if C.Config.Debug then C.trace(s) end
end
function C.warn(s)
    C._lastError = tostring(s)
    C.trace(s)
end
-- User-facing messages are only for actionable refusal/error/supply warnings.
-- Keep diagnostics in the console; never render the old "Compat:" status prefix.
function C.msg(p, message)
    local text = tostring(message or "Interaction unavailable")
    if p then
        local shown = false
        if HaloTextHelper and HaloTextHelper.addText then
            shown = pcall(function() HaloTextHelper.addText(p, text) end)
        end
        if not shown and p.setHaloNote then
            pcall(function() p:setHaloNote(text) end)
        end
    end
    C.log(text)
end
-- Normal completion, manual stops and successful handoffs are not gameplay warnings.
local function failedInteraction(reason)
    local text = tostring(reason or "")
    if text=="" then return false end
    if text=="Interaction finished" or text=="Interaction stopped" or
       text=="Native action completed" or text=="Handholding completed" then return false end
    return true
end
function C.hasMod(id)
    if id=="NC_NaturesCall" and NaturesCall and NaturesCall.State then
        local mods=getActivatedMods and getActivatedMods();if mods and mods:contains("WF_SurvivalImmersion") then return true end
    elseif id=="TakeABathAndShowerNew" then
        local mods=getActivatedMods and getActivatedMods();if mods and mods:contains("WF_SurvivalImmersion") then return true end
    end
    local mods = getActivatedMods and getActivatedMods() or nil
    if not mods or not mods.contains then return false end
    local ok, found = pcall(function() return mods:contains(id) end)
    return ok and found == true
end
function C.showCompatibilityContextMenu()
    local mode = nil
    local Opt = WolfBond and WolfBond.DialogueOptions or nil
    if Opt and type(Opt.getCommandUIMode)=='function' then
        local ok, result=pcall(Opt.getCommandUIMode)
        if ok then mode=result end
    end
    if not mode then
        local sv=SandboxVars and (SandboxVars.TDDUP or SandboxVars.TDDUPMarriageCompanion) or nil
        local value=sv and sv.SpouseCommandUIMode or 1
        mode=(value==2 or value=='2') and 'context' or ((value==3 or value=='3') and 'both' or 'radial')
    end
    if mode~='context' and mode~='both' then return false end
    local sv=SandboxVars and (SandboxVars.TDDUP or SandboxVars.TDDUPMarriageCompanion) or nil
    local visible=sv and sv.ShowCompatibilityContextMenu
    if visible~=nil then return visible==true or visible==1 or visible=='true' end
    return C.Config.ShowCompatibilityContextMenu == true
end
function C.isSP()
    return not ((isClient and isClient()) or (isServer and isServer()))
end
function C.getControl()
    return getSpecificPlayer and getSpecificPlayer(0) or nil
end
function C.getPartner(p)
    p = p or C.getControl()
    if not p or not WolfBond or not WolfBond.BondIdentity then return nil end
    local bi = WolfBond.BondIdentity
    if not bi.getActivePairRecord or not bi.findCharacterByKey or not WolfBond.getCharacterKey then return nil end
    local ok, pair = pcall(bi.getActivePairRecord)
    if not ok or not pair then return nil end
    local key = WolfBond.getCharacterKey(p)
    local otherKey = nil
    if key == tostring(pair.spouseAKey or "") then otherKey = pair.spouseBKey end
    if key == tostring(pair.spouseBKey or "") then otherKey = pair.spouseAKey end
    if not otherKey then return nil end
    local other = bi.findCharacterByKey(otherKey)
    if not other or other == p then return nil end
    -- Only the actual other half of the adult bonded pair; never a child or unpaired survivor.
    if bi.isFamilyOrProtectedEntity then
        local ok2, protected = pcall(bi.isFamilyOrProtectedEntity, other)
        if ok2 and protected then return nil end
    end
    return other
end
-- Shared stationary-state check. The Farm P1 wheel implements Stay Here
-- with guardposition, NOT wolfCompanionStayMode. Keep both orders intact.
function C.stationaryMode(b)
    local md=b and C.call(b,"getModData") or nil
    if not md then return nil end
    local S=TDDUPCompanionCore and TDDUPCompanionCore.state
    if md.TDDUPPassiveOrderSuspended==true or (S and (S.directControlActive==true or S.passiveOrderSuspended==true)) then return nil end
    if md.wolfCompanionRelaxActive==true then return nil end
    if md.wolfCompanionGuardPositionActive==true or md.wolfCompanionCommand=="guardposition" then
        return C.Config.CoolSitAcceptGuardPosition~=false and "guardposition" or nil
    end
    if md.wolfCompanionStayMode==true or md.wolfCompanionCommand=="stay" then return "stay" end
    return nil
end
function C.isLiveSpouse(b)
    if not b or not C.call(b,"getCurrentSquare") then return false end
    local S=TDDUPCompanionCore
    if S and type(S.IsPassiveOrderSuspended)=="function" then
        local ok,suspended=pcall(S.IsPassiveOrderSuspended,b)
        if ok and suspended==true then return false end
    end
    local md=C.call(b,"getModData")
    if md and md.TDDUPPassiveOrderSuspended==true then return false end
    local st=S and S.state
    if st and (st.passiveOrderSuspended==true or st.directControlActive==true) then return false end
    return true
end
function C.ready(p, b, distance)
    if not C.isSP() then return false, "Singleplayer test build only" end
    if C.active or (C.FamilyLeisure and C.FamilyLeisure.active) then return false, "An interaction is already active" end
    if not p or not b or p == b then return false, "No bonded spouse found" end
    if call(p, "isDead") or call(b, "isDead") then return false, "A character is incapacitated" end
    if call(p, "isAsleep") or call(b, "isAsleep") then return false, "Wake up first" end
    if call(p, "getVehicle") or call(b, "getVehicle") then return false, "Exit the vehicle" end
    if math.floor(p:getZ()) ~= math.floor(b:getZ()) then return false, "Different floors" end
    local dx, dy = p:getX()-b:getX(), p:getY()-b:getY()
    local d = math.sqrt(dx*dx + dy*dy)
    if d > (distance or 2.0) then return false, "Move closer to your spouse" end
    if call(p, "isPlayerMoving") or call(b, "isPlayerMoving") then return false, "Both characters must be still" end
    if call(p, "isAiming") or call(b, "isAiming") then return false, "Lower your weapon" end
    if call(p, "isPerformingAnAction") or call(b, "isPerformingAnAction") then return false, "Finish your current action first" end
    local md = call(b, "getModData")
    if not md then return false, "Spouse has no mod data" end
    local cmd = tostring(md.wolfCompanionCommand or "")
    if cmd ~= "" and cmd ~= "follow" and cmd ~= "stay" and cmd ~= "guardposition" then
        return false, "Spouse is on another order (use Follow or Stay Here)"
    end
    -- A small one-time zombie scan, never performed every frame.
    local cell = getCell and getCell() or nil
    local zs = cell and cell.getZombieList and cell:getZombieList() or nil
    if zs then
        local r2 = (C.Config.ThreatDistance or 8)^2
        for i=0,zs:size()-1 do
            local z = zs:get(i)
            if z and not call(z, "isDead") and math.abs(z:getZ()-p:getZ()) < 0.5 then
                local x,y = z:getX()-p:getX(), z:getY()-p:getY()
                if x*x+y*y < r2 and not (C.NPCProtection and C.NPCProtection.protected(z)) then return false, "Zombies are too close" end
            end
        end
    end
    return true
end
function C.hold(b)
    if not b or not WolfCompanion or not WolfCompanion.commandStay then
        return nil, "TDDUP spouse command API unavailable"
    end
    local md = b:getModData()
    local original = {
        follow = md.wolfCompanionCommand == "follow" or md.roamFollow ~= nil,
        leader = md.roamFollow or md.wolfCompanionCommandTarget,
        wasStay = md.wolfCompanionStayMode == true,
    }
    original.wasGuard = md.wolfCompanionGuardPositionActive==true or md.wolfCompanionCommand=="guardposition"
    if not original.wasStay and not original.wasGuard then
        local ok, err = pcall(function() WolfCompanion.commandStay(b) end)
        if not ok then return nil, err end
    end
    return original
end
function C.release(b, original)
    if not b or not original then return end
    if original.follow and WolfCompanion and WolfCompanion.commandFollow then
        local leader = original.leader or C.getControl()
        if leader then
            local ok, err = pcall(function() WolfCompanion.commandFollow(b, leader) end)
            if not ok then C.warn("Unable to restore Follow: "..tostring(err)) end
        end
    end
    -- If the spouse was on Stay or idle, leave them on Stay; do not overwrite
    -- an unrelated TDDUP Relax/Guard/Household/Farm order.
end
function C.startNative(name, p, b, factory, options)
    if not C.Config.NativeActions then return false, "Native actions are disabled" end
    local care = options and options.care == true
    local cycleStarted=false
    if care and C.stationaryMode(b) and C.CareCycle and C.CareCycle.begin then
        cycleStarted=C.CareCycle.begin(b, name) == true
    elseif care and C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==b then
        C.AmbientRest.stop(name.." takes priority")
    end
    local function refuse(reason)
        if cycleStarted and C.CareCycle then C.CareCycle.abort("native refused: "..tostring(reason)) end
        return false,reason
    end
    local ok, reason
    if care and C.readyCare then
        ok, reason = C.readyCare(p, b, options.auto == true)
    else
        ok, reason = C.ready(p, b, 3.0)
    end
    if not ok then return refuse(reason) end
    if not ISTimedActionQueue or not ISTimedActionQueue.add then return refuse("Timed-action queue unavailable") end
    local created, act = pcall(factory)
    if not created or not act then return refuse("Original action constructor unavailable: " .. tostring(act)) end
    if act.isValid then
        local validOk, valid = pcall(function() return act:isValid() end)
        if not validOk or valid == false then return refuse("Original mod rejected this action") end
    end
    local hold, holdErr = C.hold(b)
    if not hold then return refuse(tostring(holdErr)) end
    local ownLane=false
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if care and C.stationaryMode(b) then
        if state and state.householdTaskActive and state.householdTaskName~="compat-native-care" then
            C.release(b,hold);return refuse("Another spouse movement task is active")
        end
        if state then
            state.householdTaskActive=true;state.householdTaskNpc=b;state.householdTaskName="compat-native-care"
            ownLane=true
        end
        pcall(function() b:setBlockMovement(false) end)
    end
    local queued, err = pcall(function() ISTimedActionQueue.add(act) end)
    if not queued then
        if ownLane and state and state.householdTaskName=="compat-native-care" then
            state.householdTaskActive=false;state.householdTaskNpc=nil;state.householdTaskName=nil
        end
        C.release(b, hold)
        return refuse("Native queue failed: "..tostring(err))
    end
    C.active = {
        kind = "native", name = name, a = p, b = b, original = hold,
        careLane=ownLane, action = act, started = false, t = getTimestampMs(), maxDuration = 180000,
    }
    -- Queueing is normal progress, not an on-screen warning.
    C.trace("queued native action: " .. name)
    return true
end

-- P15: native-to-native handoff without releasing Follow/Stay between actions.
-- Used only when the first action has FINISHED; never clear source mod queues.
function C.queueNativeFollowup(previous, name, factory)
    if not previous or C.active~=previous or previous.kind~="native" then return false end
    if not ISTimedActionQueue or not ISTimedActionQueue.add then return false end
    if not C.isLiveSpouse(previous.b) then return false end
    local made, action=pcall(factory)
    if not made or not action then
        C.warn("native follow-up constructor unavailable: "..tostring(action));return false
    end
    if type(action.isValid)=="function" then
        local valid,res=pcall(function() return action:isValid() end)
        if not valid or res~=true then
            C.warn("native follow-up rejected: "..tostring(name).." valid="..tostring(res));return false
        end
    end
    local queued,err=pcall(function() ISTimedActionQueue.add(action) end)
    if not queued then C.warn("native follow-up queue failed: "..tostring(err));return false end
    C.active={kind="native",name=name,a=previous.a,b=previous.b,original=previous.original,
        careLane=previous.careLane,action=action,started=false,t=getTimestampMs(),maxDuration=120000}
    C.trace("NATIVE FOLLOWUP QUEUED: "..tostring(name))
    return true
end

function C.stop(reason, cancel)
    local a = C.active
    if not a then return end
    C.active = nil
    if a.kind == "pg" then
        -- Only release animation variables owned by us, never other timed actions.
        for i, char in ipairs({a.a,a.b}) do
            if char then
                local e = i == 1 and a.emoteA or a.emoteB
                local cur = call(char, "getVariableString", "emote")
                if cur == e or not cur or cur == "" then
                    pcall(function() char:setVariable("EmotePlaying", false) end)
                end
                if a.solid then
                    pcall(function() char:setSolid(a.solid[i]) end)
                end
                if a.blocked and a.blocked[i]~=nil and char.setBlockMovement then
                    pcall(function() char:setBlockMovement(a.blocked[i]) end)
                end
            end
        end
    elseif a.kind == "native" and cancel and ISTimedActionQueue then
        -- Explicit cancel only. Never clear an action on normal completion.
        pcall(function() ISTimedActionQueue.clear(a.b) end)
    end
    if a.careLane then
        local S=TDDUPCompanionCore and TDDUPCompanionCore.state
        if S and S.householdTaskName=="compat-native-care" and S.householdTaskNpc==a.b then
            S.householdTaskActive=false;S.householdTaskNpc=nil;S.householdTaskName=nil
            local mode=C.stationaryMode(a.b)
            if mode then pcall(function() a.b:setBlockMovement(true) end) end
        end
    end
    C.release(a.b, a.original)
    if a.gear and C.Gear then C.Gear.restore(a.gear, reason) end
    C.trace("interaction ended: "..tostring(a.name).." reason="..tostring(reason))
    if failedInteraction(reason) then C.msg(a.a,reason) end
    C.log("end " .. tostring(a.name))
    if a.kind=="native" and C.CareSupplies and C.CareSupplies.afterNativeStop then
        pcall(C.CareSupplies.afterNativeStop,a,reason,cancel==true)
    end
end
function C.update()
    local a = C.active
    if not a then return end
    local now = getTimestampMs()
    if not a.a or not a.b or call(a.a,"isDead") or call(a.b,"isDead") then
        C.stop("Interrupted", true); return
    end
    if call(a.a, "getVehicle") or call(a.b, "getVehicle") then
        C.stop("Interrupted by vehicle", true); return
    end
    if a.kind == "native" then
        if not C.isLiveSpouse(a.b) then C.stop("Spouse entered snapshot/offscreen state",true);return end
        if now - a.t > a.maxDuration then C.stop("Native action timed out", true); return end
        local doing = false
        pcall(function() doing = ISTimedActionQueue.isPlayerDoingAction(a.b) == true end)
        if doing and not a.started then a.started = true; C.warn("native action started: "..a.name) end
        if a.started and not doing then
            -- P15: a completed native action can request a strictly bounded native
            -- follow-up (e.g. Nature's Call's real flush animation). Keep ownership
            -- until that follow-up finishes; never release Stay then immediately walk.
            if type(a.onNativeComplete)=="function" then
                local chained,ok=pcall(a.onNativeComplete,a)
                if not chained then C.warn("native completion hook failed: "..tostring(ok)) end
                if chained and ok==true and C.active~=a then return end
            end
            C.stop("Native action completed")
            return
        end
        if not a.started and now - a.t > 12000 then C.warn("native action did NOT start: "..a.name); C.stop("Spouse queue did not start (unsupported NPC timed action)", true); return end
        return
    end
    if C.updatePG then C.updatePG(a, now) end
end
Events.OnTick.Add(function()
    if not C.active then return end
    C._tick = C._tick + 1
    if C._tick % 5 == 0 then
        local ok, err = pcall(C.update)
        if not ok then C.warn("update error: "..tostring(err)); C.stop("Interaction stopped after error", true) end
    end
end)
Events.OnGameStart.Add(function() print("[CompatSuite P16] " .. C.VERSION .. " loaded (singleplayer test; optional external mod adapters)") end)
