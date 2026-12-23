-- P13: optional Lifestyle: Hobbies animation-asset adapter for live spouse/child bodies.
-- Uses Lifestyle AnimSets in a bounded ISBaseTimedAction; NOT the Lifestyle player
-- dance/ambition controller (which assumes an active local player + LSMoodles).
-- Does not replace TDDUP child command paths, Lifestyle files, or paired affection.
require "TDDUPCompat/00_Core"
require "TimedActions/ISBaseTimedAction"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["80_FamilyLeisure"] then return end
C.__P7LoadedModules["80_FamilyLeisure"] = true
local L = {active=nil, nextAuto=0, tick=0, lastAuto=setmetatable({}, {__mode="k"}), lastReason="not_started"}
C.FamilyLeisure = L
C.Config.LifestyleFamilyAutoSpouse = C.Config.LifestyleFamilyAutoSpouse ~= false
C.Config.LifestyleFamilyAutoChild = C.Config.LifestyleFamilyAutoChild ~= false
C.Config.LifestyleFamilyCooldownMs = C.Config.LifestyleFamilyCooldownMs or 180000
C.Config.LifestyleFamilyToyMs = C.Config.LifestyleFamilyToyMs or 7400
C.Config.LifestyleFamilyDanceMs = C.Config.LifestyleFamilyDanceMs or 8500

local function safe(fn,default)
    local ok,v=pcall(fn)
    return ok and v or default
end
local function now() return tonumber(safe(function() return getTimestampMs() end,0)) or 0 end
local function md(actor) return actor and safe(function() return actor:getModData() end) or nil end
local function near(a,b,r)
    if not a or not b then return false end
    local pos=safe(function() return {a:getX(),a:getY(),a:getZ(),b:getX(),b:getY(),b:getZ()} end)
    if not pos or math.floor(pos[3])~=math.floor(pos[6]) then return false end
    local dx,dy=pos[1]-pos[4],pos[2]-pos[5]
    return dx*dx+dy*dy<=r*r
end
local function childFlag(actor)
    local d=md(actor)
    return d and (d.WolfBondFamilyRole=="child" or d.familyRole=="child"
      or d.WolfBondChildActor==true or d.WolfBondChildID~=nil or d.WolfBondChildId~=nil
      or d.WolfBondP35JPartyStyleChild==true or d.TDDUPHF67GAutoChild==true)
end
function L.resolveChild()
    local U=TDDUPChildLocomotion
    if U and type(U.ResolveChild)=="function" then
        local b=safe(function() return U.ResolveChild() end)
        if childFlag(b) then return b end
    end
    local H=TDDUPChildHousehold
    if H and type(H.ResolveChild)=="function" then
        local b=safe(function() return H.ResolveChild() end)
        if childFlag(b) then return b end
    end
    return nil
end
local function stage(child)
    if not childFlag(child) then return nil end
    local d=md(child)
    local r=d and (d.WolfBondChildhood or d.WolfBondChildRecord) or nil
    local age=tonumber(r and (r.ageYears or r.debugAgeYears) or (d and d.TDDUPGrowthMorphDebugAge))
    if not age then return nil end -- never infer a child's age from appearance or default age
    if age < 3 then return "baby" end
    if age >= 18 then return nil end -- never enable adult systems for child record
    if WolfBondChildhood and WolfBondChildhood.AgeStages and WolfBondChildhood.AgeStages.Resolve then
        local st=safe(function() return WolfBondChildhood.AgeStages.Resolve(age) end)
        if st and st.id then return st.id end
    end
    if age<3 then return "baby" elseif age<=5 then return "toddler"
    elseif age<=8 then return "young_child" elseif age<=12 then return "older_child"
    elseif age<=15 then return "young_teen" elseif age<=17 then return "older_teen" end
    return nil
end
local function allowed(actor,kind)
    if not childFlag(actor) then return true end
    local s=stage(actor)
    if not s or s=="baby" then return false end
    if kind=="toy" then return s=="toddler" or s=="young_child" or s=="older_child" end
    if kind=="dance" then return s=="toddler" or s=="young_child" or s=="older_child" or s=="young_teen" or s=="older_teen" end
    return false
end
local PLUSH={
    ["Base.Spiffo"]="Spiffo",["Base.SpiffoBig"]="SpiffoBig",
    ["Base.BorisBadger"]="Plushies",["Base.JacquesBeaver"]="Plushies",
    ["Base.FluffyfootBunny"]="Plushies",["Base.FreddyFox"]="Plushies",
    ["Base.PancakeHedgehog"]="Plushies",["Base.MoleyMole"]="Plushies",
    ["Base.FurbertSquirrel"]="Plushies",
}
function L.findToy(actor)
    local inv=safe(function() return actor:getInventory() end)
    local list=inv and safe(function() return inv:getItems() end)
    if not list then return nil end
    local n=tonumber(safe(function() return list:size() end,0)) or 0
    for i=0,math.min(n-1,300) do
        local item=safe(function() return list:get(i) end)
        local t=item and safe(function() return item:getFullType() end)
        if t and PLUSH[t] then return item, PLUSH[t] end
    end
    return nil
end
local DANCES={"Bob_DancingChicken","Bob_DancingSideToSide","Bob_DancingSillyA","Bob_DancingHandWave"}
local TEEN_DANCES={"Bob_DancingSideToSide","Bob_DancingHandWave","Bob_DancingClubVibing","Bob_DancingSillyA"}
local function pickDance(actor)
    local pool=childFlag(actor) and stage(actor)~="young_teen" and stage(actor)~="older_teen" and DANCES or TEEN_DANCES
    return pool[ZombRand(#pool)+1]
end
local function playingMusic(actor,player)
    local a=md(actor) or {}
    if a.IsListeningToJukebox==true or a.IsListeningToDJ==true then return true end
    local p=md(player) or {}
    -- Only share the player's known Lifestyle music source at short range.
    return near(actor,player,5) and (p.IsListeningToJukebox==true or p.IsListeningToDJ==true)
end
local function threat(actor)
    local cell=getCell and getCell()
    local zombies=cell and safe(function() return cell:getZombieList() end)
    if not zombies then return false end
    local sz=tonumber(safe(function() return zombies:size() end,0)) or 0
    for i=0,sz-1 do
        local z=safe(function() return zombies:get(i) end)
        if z and safe(function() return not z:isDead() end,false) and near(actor,z,9) and not (C.NPCProtection and C.NPCProtection.protected(z)) then return true end
    end
    return false
end
local function protected(it)
    return it and WolfBondAffectionBridge and type(WolfBondAffectionBridge.IsBabyItem)=="function"
       and safe(function() return WolfBondAffectionBridge.IsBabyItem(it) end,false)
end
local function itemInInventory(actor,item)
    local inv=safe(function() return actor:getInventory() end)
    if not inv or not item then return false end
    return safe(function() return inv:contains(item) end,false)
       or safe(function() return item:getContainer()==inv end,false)
end
local function emptyHands(actor)
    local p=safe(function() return actor:getPrimaryHandItem() end)
    local s=safe(function() return actor:getSecondaryHandItem() end)
    if protected(p) or protected(s) then return nil,"Cannot set aside a carried baby" end
    if (p and not itemInInventory(actor,p)) or (s and not itemInInventory(actor,s)) then
        return nil,"Held equipment is not safely in inventory"
    end
    local tx={actor=actor,primary=p,secondary=s}
    local ok=pcall(function()
        if p then actor:setPrimaryHandItem(nil) end
        if s then actor:setSecondaryHandItem(nil) end
    end)
    if not ok then
        if p then pcall(function() actor:setPrimaryHandItem(p) end) end
        if s then pcall(function() actor:setSecondaryHandItem(s) end) end
        return nil,"Unable to set aside held items"
    end
    return tx
end
local function restoreHands(tx)
    if not tx or tx.done then return end
    tx.done=true
    local a=tx.actor
    if not a or safe(function() return a:isDead() end,false) then return end
    local p,s=tx.primary,tx.secondary
    local cp=safe(function() return a:getPrimaryHandItem() end)
    local cs=safe(function() return a:getSecondaryHandItem() end)
    if p and p==s then
        if not cp and not cs and itemInInventory(a,p) then
            pcall(function() a:setPrimaryHandItem(p); a:setSecondaryHandItem(p) end)
        end
    else
        if p and not cp and itemInInventory(a,p) then pcall(function() a:setPrimaryHandItem(p) end) end
        if s and not cs and itemInInventory(a,s) then pcall(function() a:setSecondaryHandItem(s) end) end
    end
    pcall(function() if a.resetModelNextFrame then a:resetModelNextFrame() end end)
end
local function ready(actor,player,kind,auto)
    if not C.isSP() or not C.hasMod("LifestyleHobbies") then return false,"Lifestyle: Hobbies is not enabled" end
    if L.active or C.active then return false,"Another interaction is active" end
    if not actor or not player or actor==player then return false,"No live family member" end
    if not allowed(actor,kind) then return false,"Activity unavailable for this child's age" end
    if not C.call(actor,"getCurrentSquare") or not C.call(player,"getCurrentSquare") then return false,"Actor is not loaded" end
    if not near(actor,player,auto and 10 or 4.5) then return false,"Move closer to the family member" end
    if C.call(actor,"isDead") or C.call(actor,"isAsleep") or C.call(actor,"getVehicle") then return false,"Actor is unavailable" end
    if C.call(actor,"isPlayerMoving") or C.call(actor,"isPerformingAnAction")
      or C.call(actor,"hasTimedActions") then return false,"Actor is already moving or busy" end
    if C.call(actor,"isAiming") or C.call(actor,"isSitOnGround") then return false,"Actor must be standing and not aiming" end
    local d=md(actor) or {}
    if d.TDDUPPassiveOrderSuspended==true or d.WolfBondChildActorPolicy=="p10_presentation_shell_no_ai_no_registration" then return false,"Actor is in snapshot/presentation mode" end
    if not childFlag(actor) and not C.isLiveSpouse(actor) then return false,"Spouse is not active" end
    if childFlag(actor) then
        local H=TDDUPChildHousehold
        if H and H.state and H.state.active then return false,"Child has another household activity" end
    else
        local R=C.Bedtime
        if R and R.active then return false,"Spouse is preparing for bed" end
        local K=C.CareCycle
        if K and K.active then return false,"Spouse is performing self-care" end
    end
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and state.householdTaskActive and not childFlag(actor) then
        local rest=C.AmbientRest and C.AmbientRest.active
        if not (rest and rest.spouse==actor and state.householdTaskName=="compat-coolsit-stay") then
            return false,"Another spouse household task is active"
        end
    end
    local busy=safe(function() return ISTimedActionQueue.isPlayerDoingAction(actor) end,false)
    if busy then return false,"Character has a timed action already" end
    if threat(actor) then return false,"Zombies are too close" end
    if kind=="toy" and not L.findToy(actor) then return false,"Put a plush toy in that character's inventory" end
    return true
end
local Action=ISBaseTimedAction:derive("TDDUPCompatFamilyLeisureAction")
function Action:isValid()
    return self.character and C.hasMod("LifestyleHobbies") and L.active and L.active.action==self
end
function Action:waitToStart() return false end
function Action:start()
    local a=L.active
    if not a or a.action~=self then return end
    a.started=true;a.phase=0;a.startedAt=now()
    if self.action and self.action.setUseProgressBar then self.action:setUseProgressBar(false) end
    self:setOverrideHandModels(nil,nil)
    self:setActionAnim(self.anim)
    if self.toy then
        local model=safe(function() return self.toy:getWorldStaticItem() end)
        if model then self:setOverrideHandModels(model,nil) end
    end
    C.trace("LIFESTYLE START: "..self.kind.." actor="..tostring(self.character).." anim="..self.anim)
end
function Action:update()
    local a=L.active
    if not a or a.action~=self then self:forceStop();return end
    local elapsed=now()-a.startedAt
    if elapsed>=self.duration then self:forceComplete();return end
    if self.kind=="toy" then
        local frac=elapsed/self.duration
        local phase=frac>=0.65 and 2 or (frac>=0.25 and 1 or 0)
        if phase~=a.phase then
            a.phase=phase
            local name=self.toyGroup=="SpiffoBig" and "SpiffoBig" or self.toyGroup=="Spiffo" and "Spiffo" or "Plushies"
            self:setActionAnim(phase==1 and ("Bob_"..name.."_Cuddle") or ("Bob_"..name.."_HoldFar"))
        end
    end
end
local function finish(action,complete)
    local a=L.active
    if not a or a.action~=action or a.cleaned then return end
    a.cleaned=true;L.active=nil
    restoreHands(a.gear)
    if a.ownerLane then
        local lane=TDDUPCompanionCore and TDDUPCompanionCore.state
        if lane and lane.householdTaskName=="compat-lifestyle-leisure" and lane.householdTaskNpc==a.actor then
            lane.householdTaskActive=false
            lane.householdTaskNpc=nil
            lane.householdTaskName=nil
        end
    end
    local actor=a.actor
    if a.wasSpouse and actor and C.AmbientRest then
        if a.restPaused and C.AmbientRest.resumeAfterCare then C.AmbientRest.resumeAfterCare(actor) end
    end
    L.lastReason=(complete and "completed" or "stopped").." "..a.kind
    C.trace("LIFESTYLE "..(complete and "COMPLETE" or "STOP")..": "..a.kind.." actor="..tostring(actor))
    if complete then
        local bd=safe(function() return actor:getBodyDamage() end)
        if bd then
            -- Small real boredom benefit; no fake Lifestyle dance XP or ambition claims.
            pcall(function()
                local old=bd:getBoredomLevel()
                bd:setBoredomLevel(math.max(0,old-3))
            end)
        end
        L.lastAuto[actor]=now()
    end
end
function Action:stop()
    finish(self,false)
    ISBaseTimedAction.stop(self)
end
function Action:perform()
    finish(self,true)
    ISBaseTimedAction.perform(self)
end
function Action:complete() return true end
function Action:new(actor,kind,anim,toy,group,duration)
    local o={}
    setmetatable(o,self)
    self.__index=self
    o.character=actor;o.kind=kind;o.anim=anim;o.toy=toy;o.toyGroup=group
    o.duration=duration;o.maxTime=1600;o.ignoreDynamicTime=true
    o.stopOnWalk=true;o.stopOnRun=true
    return o
end
function L.start(player,actor,kind,auto)
    local ok,why=ready(actor,player,kind,auto)
    if not ok then L.lastReason=tostring(why); return false,why end
    local toy,group=nil,nil
    if kind=="toy" then toy,group=L.findToy(actor) end
    local anim=kind=="toy" and ("Bob_"..(group or "Plushies").."_Hold") or pickDance(actor)
    local gear,err=emptyHands(actor)
    if not gear then return false,err end
    local restPaused=false
    if not childFlag(actor) and C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==actor then
        restPaused=C.AmbientRest.pauseForCare("Lifestyle leisure",actor)==true
    end
    local ownerLane=false
    local lane=TDDUPCompanionCore and TDDUPCompanionCore.state
    if not childFlag(actor) and lane and not lane.householdTaskActive then
        lane.householdTaskActive=true
        lane.householdTaskNpc=actor
        lane.householdTaskName="compat-lifestyle-leisure"
        ownerLane=true
    end
    local action=Action:new(actor,kind,anim,toy,group,kind=="toy" and C.Config.LifestyleFamilyToyMs or C.Config.LifestyleFamilyDanceMs)
    L.active={actor=actor,action=action,kind=kind,gear=gear,wasSpouse=not childFlag(actor),
        restPaused=restPaused,ownerLane=ownerLane,initialOrder=tostring((md(actor) or {}).wolfCompanionCommand or ""),
        childWasStay=tostring((md(actor) or {}).TDDUPHF67G3FollowMode or "") == "stay",
        queuedAt=now(),started=false,cleaned=false}
    local queued,whyQueue=pcall(function() ISTimedActionQueue.add(action) end)
    if not queued then
        finish(action,false)
        return false,"Unable to queue family hobby: "..tostring(whyQueue)
    end
    C.trace("LIFESTYLE QUEUED: "..kind.." mode="..(auto and "auto" or "manual").." ageStage="..tostring(stage(actor)))
    return true
end
function L.stop(reason)
    local a=L.active
    if not a then return end
    C.trace("LIFESTYLE CANCEL: "..tostring(reason))
    if a.action and a.started and a.action.forceStop then
        local ok=pcall(a.action.forceStop,a.action)
        if ok and not L.active then return end
    end
    -- Do not clear the actor's entire timed-action queue; only relinquish our state.
    finish(a.action,false)
end
local function update()
    local a=L.active
    local t=now()
    if a then
        local actor=a.actor
        if not a.started and t-a.queuedAt>12000 then L.stop("action did not start")
        elseif not actor or C.call(actor,"isDead") or not C.call(actor,"getCurrentSquare")
          or C.call(actor,"isAsleep") or C.call(actor,"getVehicle") or C.call(actor,"isAiming")
          or (a.wasSpouse and not C.isLiveSpouse(actor))
          or (not a.wasSpouse and not childFlag(actor))
          or threat(actor) then L.stop("interrupted")
        elseif a.wasSpouse and tostring((md(actor) or {}).wolfCompanionCommand or "")~=a.initialOrder then
            L.stop("spouse order changed")
        elseif not a.wasSpouse and (md(actor) or {}).TDDUPHF67G3FollowMode=="spouse" and a.childWasStay then
            L.stop("child was ordered to follow")
        elseif a.started and t-a.startedAt>math.max(20000,a.action.duration+6000) then L.stop("timeout") end
        return
    end
    if t<L.nextAuto then return end
    L.nextAuto=t+24000
    if not C.Config.LifestyleFamilyAutoSpouse and not C.Config.LifestyleFamilyAutoChild then return end
    if not C.hasMod("LifestyleHobbies") or C.active then return end
    local player=C.getControl()
    if not player or C.call(player,"isAsleep") or C.call(player,"isDead") then return end
    -- Spouse only when they have been asked to Stay or Relax, not during Follow.
    if C.Config.LifestyleFamilyAutoSpouse then
        local spouse=C.getPartner(player)
        local m=md(spouse) or {}
        if spouse and (C.stationaryMode(spouse) or m.wolfCompanionRelaxActive==true)
           and (t-(L.lastAuto[spouse] or 0)>C.Config.LifestyleFamilyCooldownMs) then
            if playingMusic(spouse,player) then
                if L.start(player,spouse,"dance",true) then return end
            elseif L.findToy(spouse) and ZombRand(100)<13 then
                if L.start(player,spouse,"toy",true) then return end
            end
        end
    end
    if C.Config.LifestyleFamilyAutoChild then
        local child=L.resolveChild()
        local state=TDDUPChildHousehold and TDDUPChildHousehold.state
        local d=md(child) or {}
        if child and state and state.relaxEnabled==true
           and tostring(d.TDDUPHF67G3FollowMode or "spouse")=="stay"
           and (t-(L.lastAuto[child] or 0)>C.Config.LifestyleFamilyCooldownMs) then
            if playingMusic(child,player) and allowed(child,"dance") then
                L.start(player,child,"dance",true)
            elseif L.findToy(child) and allowed(child,"toy") and ZombRand(100)<35 then
                L.start(player,child,"toy",true)
            end
        end
    end
end
if Events and Events.OnTick then Events.OnTick.Add(function()
    L.tick=L.tick+1
    if L.tick%30~=0 then return end
    local ok,err=pcall(update)
    if not ok then C.warn("LIFESTYLE tick error: "..tostring(err));L.stop("error") end
end) end
local function addChildMenu(playerNum,context,worldobjects,test)
    if test or not context or not C.isSP() or not C.hasMod("LifestyleHobbies") then return end
    if not (C.showCompatibilityContextMenu and C.showCompatibilityContextMenu()) then return end
    local p=getSpecificPlayer and getSpecificPlayer(playerNum)
    if not p or p~=C.getControl() then return end
    local child=L.resolveChild()
    if not child or not near(p,child,4.5) then return end
    if not allowed(child,"toy") and not allowed(child,"dance") then return end
    local root=context:addOption("TDDUP: Child Lifestyle hobbies",worldobjects,nil)
    local sub=ISContextMenu:getNew(context);context:addSubMenu(root,sub)
    if allowed(child,"toy") then
        sub:addOption("Play with carried plush toy",worldobjects,function()
            local ok,reason=L.start(p,child,"toy",false)
            if not ok then C.msg(p,reason) end
        end)
    end
    if allowed(child,"dance") then
        sub:addOption("Dance a little (stationary)",worldobjects,function()
            local ok,reason=L.start(p,child,"dance",false)
            if not ok then C.msg(p,reason) end
        end)
    end
    sub:addOption(C.Config.LifestyleFamilyAutoChild and "Disable child Relax hobbies" or "Enable child Relax hobbies",worldobjects,function()
        C.Config.LifestyleFamilyAutoChild=not C.Config.LifestyleFamilyAutoChild
        C.trace("Child autonomous hobbies "..(C.Config.LifestyleFamilyAutoChild and "enabled" or "disabled"))
    end)
    if L.active and L.active.actor==child then sub:addOption("Stop child's current hobby",worldobjects,function() L.stop("manual stop") end) end
end
if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(function(...)
        local ok,err=pcall(addChildMenu,...)
        if not ok then C.warn("LIFESTYLE child menu: "..tostring(err)) end
    end)
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    L.active=nil;L.nextAuto=now()+75000
    C.trace("LIFESTYLE P13 READY: installed="..tostring(C.hasMod("LifestyleHobbies"))
      .." spouseAuto="..tostring(C.Config.LifestyleFamilyAutoSpouse)
      .." childAuto="..tostring(C.Config.LifestyleFamilyAutoChild))
end) end
L.nextAuto=now()+75000
C.trace("LIFESTYLE P13 MODULE: family toy play + short solo dance; no Lifestyle player-slot control")
