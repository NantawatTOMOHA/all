-- P10 experimental, singleplayer, live-spouse visual bedtime bridge.
-- TrueSleepEverywhere exports lieInfo/planLie but its BD[] state belongs to local
-- player slots; NEVER call TS.goLie/TS.debugLieDown/vanillaSleep on the spouse.
require "TDDUPCompat/60_CoolSitStay"
-- Import the same native furniture actions that TrueSleep uses.
pcall(require,"TimedActions/ISPathFindAction")
pcall(require,"TimedActions/ISRestAction")
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules["70_Bedtime"] then return end
C.__P7LoadedModules["70_Bedtime"]=true
C.Bedtime=C.Bedtime or {}
local B=C.Bedtime
B.active=nil
B._retryAt=0
B._lastReason="not attempted"
local OWNER="compat-truesleep-bedtime"
local tick=0

local function safe(fn,fallback)
    local ok,ret=pcall(fn)
    if ok then return ret end
    return fallback
end
local function now()
    return safe(function() return getTimestampMs() end,0) or 0
end
local function building(sq)
    if not sq then return nil end
    local b=safe(function() return sq:getBuilding() end)
    if b then return b end
    return safe(function() local r=sq:getRoom();return r and r:getBuilding() end)
end
local function dist2(a,b,x,y)
    local dx=a-x;local dy=b-y;return dx*dx+dy*dy
end
local function stillPresent(p,b)
    if not C.isSP() or not p or not b or p==b or C.getPartner(p)~=b then return false end
    if not C.isLiveSpouse(b) or safe(function() return b:isDead() end,true) then return false end
    if safe(function() return b:getVehicle() end) then return false end
    if safe(function() return p:getVehicle() end) then return false end
    if math.floor(p:getZ())~=math.floor(b:getZ()) then return false end
    return true
end
local function playerSleeping(p)
    return safe(function() return p:isAsleep() end,false)==true
end
local function otherTask(b)
    if C.active or (C.CareNavigation and C.CareNavigation.active) then return true end
    if C.CareCycle and C.CareCycle.active then return true end
    local s=TDDUPCompanionCore and TDDUPCompanionCore.state
    if not s then return true end
    if s.directControlActive or s.passiveOrderSuspended or s.partnerCareTaskActive
        or s.survivalSelfCareActive then return true end
    if s.householdTaskActive and s.householdTaskName~=OWNER
       and s.householdTaskName~="compat-coolsit-stay" then return true end
    if TDDUPHousehold and TDDUPHousehold.state and TDDUPHousehold.state.active==true then return true end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if P and P.findNearestZombie and safe(function() return P.findNearestZombie(b,8) end) then return true end
    return false
end
local function eligible(p,b)
    if not C.Config.AutoBedtimeSpouse or not C.hasMod("TrueSleepEverywhere") then return false,"disabled / TrueSleep missing" end
    local TS=TrueSleepEverywhere
    if not TS or type(TS.lieInfo)~="function" or type(TS.planLie)~="function" then return false,"TrueSleep bed API unavailable" end
    if not stillPresent(p,b) then return false,"spouse not physically loaded" end
    if not playerSleeping(p) then return false,"player awake" end
    if not building(p:getCurrentSquare()) or building(p:getCurrentSquare())~=building(b:getCurrentSquare()) then
        return false,"not in same indoor building"
    end
    if otherTask(b) then return false,"another action owns spouse" end
    local mode=C.stationaryMode(b)
    if not mode and not safe(function() return b:isSittingOnFurniture() end,false)
       and not C.Config.BedtimeAllowFollow then return false,"needs Stay/Hold or an already seated spouse" end
    return true
end
local function validBedObject(o)
    if not o or not o.getSquare or not o:getSquare() then return false end
    local name=safe(function()
        local prop=o:getProperties()
        return tostring(prop:get("CustomName") or o:getName() or ""):lower()
    end,"")
    for _,bad in ipairs({"bath","toilet","sofa","couch","bench","chair","stool","seat","table","shelf","hospital chair"}) do
        if name:find(bad,1,true) then return false end
    end
    -- True Sleep validates the bed property and a multi-tile seating grid.
    return true
end
local function findBed(p,b)
    local TS=TrueSleepEverywhere
    local cell=getCell and getCell() or nil
    if not cell then return nil,"no loaded world cell" end
    local radius=math.max(2,math.min(4,tonumber(C.Config.BedtimeSearchRadius) or 3))
    local px,py,pz=p:getX(),p:getY(),math.floor(p:getZ())
    local bx,by=b:getX(),b:getY()
    local baseBuilding=building(p:getCurrentSquare())
    local seen={};local best=nil;local scanned=0;local rejected=0
    for x=math.floor(px)-radius,math.floor(px)+radius do
        for y=math.floor(py)-radius,math.floor(py)+radius do
            local sq=safe(function() return cell:getGridSquare(x,y,pz) end)
            if sq and building(sq)==baseBuilding then
                local objs=safe(function() return sq:getObjects() end)
                if objs then
                    for i=0,objs:size()-1 do
                        local obj=objs:get(i)
                        if obj and not seen[obj] and validBedObject(obj) then
                            seen[obj]=true;scanned=scanned+1
                            local info=safe(function() return TS.lieInfo(obj) end)
                            if info then
                                local plan=safe(function() return TS.planLie(info,obj) end)
                                if plan and plan.mode=="lit" and plan.x and plan.y and plan.dir and plan.tile then
                                    local ox,oy=obj:getSquare():getX()+0.5,obj:getSquare():getY()+0.5
                                    local dPlayer=dist2(px,py,ox,oy)
                                    local dSpouse=dist2(bx,by,ox,oy)
                                    local dOverlap=dist2(px,py,plan.x,plan.y)
                                    if dPlayer<=2.5*2.5 and dSpouse<=3.2*3.2
                                       and dOverlap>=0.64*0.64 then
                                        local score=dSpouse+0.35*dPlayer
                                        if not best or score<best.score then
                                            best={obj=obj,info=info,plan=plan,score=score,
                                                key=tostring(safe(function() return obj:getSprite():getName() end,"bed"))}
                                        end
                                    else rejected=rejected+1 end
                                else rejected=rejected+1 end
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then return nil,"no compatible shared bed: scanned="..scanned.." rejected="..rejected end
    return best
end
local function setVar(b,v)
    return pcall(function() b:setVariable("tsleepLie",v) end)
end
local function clearLane(a)
    local s=TDDUPCompanionCore and TDDUPCompanionCore.state
    if s and s.householdTaskName==OWNER and s.householdTaskNpc==a.spouse then
        s.householdTaskActive=false;s.householdTaskNpc=nil;s.householdTaskName=nil
        return true
    end
    return false
end
function B.stop(reason,stopQueue)
    local a=B.active
    if not a then return end
    B.active=nil
    B._lastReason=tostring(reason or "stop")
    local b=a.spouse
    if b then
        -- Never clear another mod's animation variable if it has taken ownership.
        local v=safe(function() return b:getVariableString("tsleepLie") end,"")
        if a.poseStarted and (v=="Awake" or v=="AwakeToAsleep" or v=="Asleep" or v=="AsleepToAwake") then
            setVar(b,"")
        end
        local owned=clearLane(a)
        if owned and ((stopQueue and (a.stage=="path" or a.stage=="sit"))
            or (a.seatQueued and (a.stage=="wake" or a.stage=="sleep_pose" or a.stage=="doze")))
            and ISTimedActionQueue then
            pcall(function() ISTimedActionQueue.clear(b) end)
        end
        if owned then
            local mode=C.stationaryMode(b)
            pcall(function() b:setBlockMovement(mode~=nil) end)
        end
        -- No forced NPC 'asleep' game flag: only the visual animation was owned here.
        if owned and C.AmbientRest and C.AmbientRest.resumeAfterCare and C.stationaryMode(b) then
            C.AmbientRest.resumeAfterCare(b)
        end
    end
    B._retryAt=now()+20000
    C.trace("BEDTIME END: "..B._lastReason)
end
local function faceNow(b,dir)
    pcall(function() b:setDir(dir);b:faceDirection(dir) end)
    pcall(function() b:setTargetAndCurrentDirection(dir:dx(),dir:dy()) end)
end
local function startPose(a)
    local b=a.spouse
    if not safe(function() return b:isSittingOnFurniture() end,false) then return false,"NPC did not enter furniture seat state" end
    local plan=a.bed.plan
    -- Only a single bounded correction; never teleport across the room or onto sleeping player.
    local d=math.sqrt(dist2(b:getX(),b:getY(),plan.x,plan.y))
    if d>(tonumber(C.Config.BedtimeMaxAlign) or 0.9) then
        return false,"bed seat alignment exceeded limit: "..string.format("%.2f",d)
    end
    local p=a.player
    if dist2(p:getX(),p:getY(),plan.x,plan.y)<0.64*0.64 then return false,"player occupies this sleeping spot" end
    local ok,err=pcall(function()
        faceNow(b,plan.dir)
        if d>0.02 then
            b:setX(plan.x);b:setY(plan.y)
            if b.setLastX then b:setLastX(plan.x);b:setLastY(plan.y) end
        end
        b:setVariable("tsleepLie","AwakeToAsleep")
    end)
    if not ok then return false,"could not enter bed animation: "..tostring(err) end
    a.stage="doze";a.poseStarted=true;a.phaseAt=now()
    C.trace("BEDTIME LIE START: using TrueSleep tsleepLie; seatOffset="..string.format("%.2f",d).." sprite="..a.bed.key)
    return true
end
function B.begin(p,b)
    local ok,why=eligible(p,b)
    if not ok then return false,why end
    local bed,reason=findBed(p,b)
    if not bed then return false,reason end
    if C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==b then
        C.AmbientRest.stop("player asleep; give bed priority")
    end
    local s=TDDUPCompanionCore and TDDUPCompanionCore.state
    if not s or s.householdTaskActive then return false,"movement owner was taken" end
    s.householdTaskActive=true;s.householdTaskNpc=b;s.householdTaskName=OWNER
    local md=safe(function() return b:getModData() end)
    local a={spouse=b,player=p,bed=bed,stage="sit",at=now(),poseStarted=false,
        originalOrder=md and md.TDDUPCommandUiLastExplicitOrder}
    B.active=a
    pcall(function() b:setBlockMovement(false) end)
    local seated=safe(function() return b:isSittingOnFurniture() end,false)
    local alreadyOnBed=false
    if seated then
        for _,tile in ipairs(bed.info.tiles or {}) do
            local sq=tile.sq
            if sq and dist2(b:getX(),b:getY(),sq:getX()+0.5,sq:getY()+0.5)<=0.85*0.85 then
                alreadyOnBed=true;break
            end
        end
    end
    if alreadyOnBed then
        local yes,why=startPose(a)
        if not yes then B.stop(why,false);return false,why end
        return true
    end
    -- Native seat path and sit action only; never call True Sleep's player-slot controller.
    if not ISPathFindAction or not ISPathFindAction.pathToSitOnFurniture or not ISTimedActionQueue or not ISRestAction then
        B.stop("native furniture seat actions unavailable",false)
        return false,"native seating API unavailable"
    end
    local made,action=pcall(function()
        return ISPathFindAction:pathToSitOnFurniture(b,bed.plan.tile.o,true)
    end)
    if not made or not action then
        B.stop("bed path action unavailable",false)
        return false,"could not create furniture path"
    end
    a.stage="path"
    action:setOnComplete(function()
        if B.active~=a then return end
        local reached=action.goalFurnitureObject or bed.plan.tile.o
        local newPlan=safe(function() return TrueSleepEverywhere.planLie(bed.info,reached) end)
        if newPlan and newPlan.mode=="lit" then a.bed.plan=newPlan end
        a.stage="sit";a.at=now();a.seatQueued=true
        local ok2,err2=pcall(function() ISTimedActionQueue.add(ISRestAction:new(b,reached,true)) end)
        if not ok2 then B.stop("native bed seating failed: "..tostring(err2),true) end
        C.trace("BEDTIME PATH COMPLETE: furniture seating queued")
    end)
    action:setOnFail(function()
        if B.active==a then B.stop("could not path to bed seat",false) end
    end)
    local queued,err=pcall(function() ISTimedActionQueue.add(action) end)
    if not queued then
        B.stop("native path queue failed: "..tostring(err),false)
        return false,"could not queue path"
    end
    C.trace("BEDTIME SEEK BED: spouse walking to shared bed "..bed.key)
    return true
end
local function update()
    tick=tick+1
    local p=C.getControl();local b=p and C.getPartner(p)
    local a=B.active
    if a then
        if b~=a.spouse or p~=a.player or not stillPresent(p,b) then
            B.stop("bonded spouse changed, offscreen or snapshot",true);return
        end
        if not playerSleeping(p) then
            if a.poseStarted and a.stage~="wake" then
                setVar(b,"AsleepToAwake");a.stage="wake";a.phaseAt=now()
                C.trace("BEDTIME WAKE: player woke, spouse animation ending")
            elseif a.stage~="wake" then B.stop("player woke before bed pose",true) end
        end
        if a.stage=="wake" then
            if now()-a.phaseAt>1250 then B.stop("wake transition finished",false) end
            return
        end
        local md=safe(function() return b:getModData() end)
        if md and a.originalOrder and md.TDDUPCommandUiLastExplicitOrder~=a.originalOrder then
            B.stop("new explicit spouse command",true);return
        end
        if not C.Config.BedtimeAllowFollow and not C.stationaryMode(b)
           and not safe(function() return b:isSittingOnFurniture() end,false) then
            B.stop("spouse received another order",true);return
        end
        if a.stage=="path" or a.stage=="sit" then
            if now()-a.at>18000 then B.stop("bed approach timed out",true);return end
            if a.stage=="sit" and safe(function() return b:isSittingOnFurniture() end,false) then
                local ok,why=startPose(a); if not ok then B.stop(why,true) end
            end
        elseif a.stage=="doze" and now()-a.phaseAt>=1300 then
            setVar(b,"Asleep");a.stage="sleep_pose"
            C.trace("BEDTIME ASLEEP POSE: visual TrueSleep bed animation (no NPC game sleep flag)")
        elseif a.stage=="sleep_pose" then
            local current=safe(function() return b:getVariableString("tsleepLie") end,"")
            if current~="Asleep" then B.stop("sleep pose overridden",false) end
        end
        return
    end
    if tick%60~=0 or now()<B._retryAt then return end
    if not C.Config.AutoBedtimeSpouse or not b or not playerSleeping(p) then return end
    local ok,why=B.begin(p,b)
    if not ok then
        B._lastReason=why
        B._retryAt=now()+20000
        if why and why~="another action owns spouse" and why~="needs Stay/Hold or an already seated spouse" then
            C.trace("BEDTIME SKIP: "..tostring(why))
        end
    end
end
Events.OnTick.Add(function()
    local ok,err=pcall(update)
    if not ok then
        C.warn("BEDTIME ERROR: "..tostring(err))
        B.stop("bedtime handler exception",true)
        B._retryAt=now()+30000
    end
end)
C.trace("BEDTIME READY: guarded TrueSleep NPC bed pose; SP only; no snapshot work")
