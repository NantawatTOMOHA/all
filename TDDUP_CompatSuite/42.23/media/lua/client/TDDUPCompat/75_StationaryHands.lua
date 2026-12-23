-- P12 stationary SilesCarry B42 handholding.  The original mod supplies its AnimSets and .x files.
-- We deliberately do NOT create a SilesCarry.Client pair or use its walk/align/server state.
-- Only own the temporary SilesCarry* animation variables on the two TDDUP IsoPlayer bodies.
require "TDDUPCompat/00_Core"
require "TDDUPCompat/15_HandEquipment"
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules["75_StationaryHands"] then return end
C.__P7LoadedModules["75_StationaryHands"]=true
local H={}
C.Handhold=H
local VARS={"SilesCarryRole","SilesCarryStyle","SilesCarryPhase","SilesCarryMoving",
   "SilesCarryRunning","SilesCarryProgress","SilesCarryRescue"}
local function clock() return getTimestampMs and getTimestampMs() or 0 end
local function safeCall(obj,fn,...)
    if not obj or type(obj[fn])~="function" then return nil end
    local ok,val=pcall(obj[fn],obj,...)
    if ok then return val end
end
local function setupPose(p,role,phase,progress)
    p:setVariable("SilesCarryRole",role)
    p:setVariable("SilesCarryStyle","handhold")
    p:setVariable("SilesCarryPhase",phase)
    p:setVariable("SilesCarryMoving",false)
    p:setVariable("SilesCarryRunning",false)
    p:setVariable("SilesCarryProgress",progress or 0)
    p:setVariable("SilesCarryRescue",false)
end
local function clearPose(p)
    if not p then return end
    -- Never clear animation variables we no longer own.
    if safeCall(p,"getVariableString","SilesCarryStyle") ~= "handhold" then return end
    for _,key in ipairs(VARS) do pcall(function() p:clearVariable(key) end) end
end
local function squareOK(x,y,z)
    local cell=getCell and getCell() or nil
    local sq=cell and cell.getGridSquare and cell:getGridSquare(math.floor(x),math.floor(y),math.floor(z))
    if not sq then return false end
    local floor=safeCall(sq,"TreatAsSolidFloor")
    local stairs=safeCall(sq,"HasStairs")
    return floor==true and stairs~=true
end
local function tracks(p,token)
    if not p or type(p.dbgGetAnimTrackName)~="function" then return nil end
    local count=0
    for i=0,15 do
        local ok,name=pcall(p.dbgGetAnimTrackName,p,0,i)
        if not ok then return nil end
        name=tostring(name or "")
        if name:find(token,1,true) then return true end
        if name=="" and i>0 then break end
        count=count+1
    end
    return false
end
local function setPhase(a,phase,now)
    a.phase=phase
    a.phaseAt=now
    setupPose(a.a,"Carrier",phase,0)
    setupPose(a.b,"Passenger",phase,0)
    C.trace("HANDS PHASE: "..phase)
end
local function clean(a)
    if not a or a.cleaned then return end
    a.cleaned=true
    clearPose(a.a)
    clearPose(a.b)
    if a.a and a.oldPlayerBlock~=nil then pcall(function() a.a:setBlockMovement(a.oldPlayerBlock) end) end
    if a.b and a.oldSpouseBlock~=nil then pcall(function() a.b:setBlockMovement(a.oldSpouseBlock) end) end
    if a.b and a.original and a.original.wasStay~=true and a.original.wasGuard~=true then
        -- The original C.stop will restore Follow if it was active before holding hands.
    end
end
local oldStop=C.stop
C.stop=function(reason,cancel)
    local a=C.active
    if a and a.kind=="siles_hands" then
        clean(a)
        C.trace("HANDS END: "..tostring(reason).." verified="..tostring(a.pairVerified))
    end
    return oldStop(reason,cancel)
end
local oldUpdatePG=C.updatePG
C.updatePG=function(a,now)
    if not a or a.kind~="siles_hands" then
        if oldUpdatePG then return oldUpdatePG(a,now) end
        return
    end
    if not C.isLiveSpouse(a.b) then C.stop("Snapshot/offscreen interruption");return end
    if safeCall(a.a,"isAsleep") or safeCall(a.b,"isAsleep") then C.stop("Sleep interrupted holding hands");return end
    if safeCall(a.a,"isAiming") or safeCall(a.b,"isAiming") then C.stop("Aiming interrupted holding hands");return end
    local dx=a.a:getX()-a.b:getX()
    local dy=a.a:getY()-a.b:getY()
    if dx*dx+dy*dy>1.2*1.2
        or math.abs(a.a:getX()-a.xa)>.35 or math.abs(a.a:getY()-a.ya)>.35
        or math.abs(a.b:getX()-a.xb)>.35 or math.abs(a.b:getY()-a.yb)>.35 then
        C.stop("Movement interrupted holding hands")
        return
    end
    if safeCall(a.a,"getVariableString","SilesCarryStyle")~="handhold"
        or safeCall(a.b,"getVariableString","SilesCarryStyle")~="handhold" then
        C.stop("Animation variables were taken by another action")
        return
    end
    local elapsed=now-a.phaseAt
    if a.phase=="lift" and elapsed>=1800 then
        setPhase(a,"carry",now)
        return
    elseif a.phase=="carry" then
        if not a.lastCheck or now-a.lastCheck>=650 then
            a.lastCheck=now
            local ta=tracks(a.a,"SilesCarryHandhold")
            local tb=tracks(a.b,"SilesCarriedHandhold")
            if ta==true and tb==true then a.pairVerified=true end
            if not a.reportedTracks then
                a.reportedTracks=true
                C.trace("HANDS TRACKS: carrier="..tostring(ta).." passenger="..tostring(tb))
            end
        end
        if elapsed>=math.max(2000,tonumber(C.Config.StationaryHandsHoldMs) or 5600) then
            setPhase(a,"lower",now)
            return
        end
        setupPose(a.a,"Carrier","carry",(elapsed/2800)%1)
        setupPose(a.b,"Passenger","carry",(elapsed/2800)%1)
    elseif a.phase=="lower" and elapsed>=1600 then
        -- Siles AnimSets were actually seen on BOTH bodies, or the track
        -- introspection API was unavailable (then the test is marked unverified).
        local hasTools=type(a.a.dbgGetAnimTrackName)=="function" and type(a.b.dbgGetAnimTrackName)=="function"
        local success=a.pairVerified or not hasTools
        if success and not a.effectApplied and type(a.onSuccess)=="function" then
            a.effectApplied=true
            local ok,err=pcall(a.onSuccess,a)
            if not ok then C.warn("HANDS affection callback failed: "..tostring(err)) end
        end
        if not success then C.warn("HANDS visual tracks not verified on both bodies; no bond effects") end
        C.stop(success and "Handholding completed" or "Handholding animation unverified")
        return
    end
end
function H.start(p,b)
    if not C.Config.EnableSilesStationaryHands then return false,"Stationary handholding disabled" end
    if not C.hasMod("SilesCarryB42") then return false,"Enable original SilesCarryB42 v0.5.11 for handholding assets" end
    if not C.isLiveSpouse(b) then return false,"Spouse is in snapshot/offscreen state" end
    if C.Bedtime and C.Bedtime.active and C.Bedtime.active.spouse==b then return false,"Bedtime has priority" end
    if C.CareCycle and C.CareCycle.active then return false,"Self-care has priority" end
    if C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==b then
        C.AmbientRest.stop("stationary handholding takes priority")
    end
    local ok,reason=C.ready(p,b,1.03)
    if not ok then return false,reason end
    if safeCall(p,"isSittingOnFurniture") or safeCall(b,"isSittingOnFurniture")
        or safeCall(p,"isSitOnGround") or safeCall(b,"isSitOnGround") then
        return false,"Stand up before holding hands"
    end
    local origSiles=SilesCarry and SilesCarry.Client
    if origSiles and type(origSiles.find)=="function" and type(SilesCarry.id)=="function" then
        local oka,pairA=pcall(origSiles.find,SilesCarry.id(p))
        local okb,pairB=pcall(origSiles.find,SilesCarry.id(b))
        if (oka and pairA) or (okb and pairB) then return false,"A SilesCarry pair already owns a character" end
    end
    local dx,dy=b:getX()-p:getX(),b:getY()-p:getY()
    local dist=math.sqrt(dx*dx+dy*dy)
    if dist<.1 then return false,"Stand slightly apart" end
    local ux,uy=dx/dist,dy/dist
    local gap=tonumber(C.Config.StationaryHandsGap) or .63
    local x,y=p:getX()+ux*gap,p:getY()+uy*gap
    local delta=math.abs(dist-gap)
    if delta>(tonumber(C.Config.StationaryHandsMaxAlign) or .32) then
        return false,"Move beside your spouse (about 0.6 tiles apart)"
    end
    if not squareOK(p:getX(),p:getY(),p:getZ()) or not squareOK(x,y,b:getZ()) then
        return false,"No safe level floor beside spouse"
    end
    local hold,why=C.hold(b)
    if not hold then return false,tostring(why) end
    local gear,gearErr=C.Gear.clearPair(p,b,"stationary Hold Hands")
    if not gear then C.release(b,hold);return false,tostring(gearErr) end
    local oldPlayerBlock=safeCall(p,"isBlockMovement")
    local oldSpouseBlock=safeCall(b,"isBlockMovement")
    local oldBx,oldBy=b:getX(),b:getY()
    local facingX,facingY=-uy,ux -- the pair stands shoulder to shoulder, same direction
    local started,err=pcall(function()
        -- One bounded adjustment to the passenger, not a movement controller.
        if delta>.055 then b:setX(x);b:setY(y) end
        if p.faceLocationF then p:faceLocationF(p:getX()+facingX,p:getY()+facingY) end
        if b.faceLocationF then b:faceLocationF(b:getX()+facingX,b:getY()+facingY) end
        p:setBlockMovement(true)
        b:setBlockMovement(true)
        setupPose(p,"Carrier","lift",0)
        setupPose(b,"Passenger","lift",0)
    end)
    if not started then
        clearPose(p);clearPose(b)
        pcall(function() b:setX(oldBx);b:setY(oldBy) end)
        if oldPlayerBlock~=nil then pcall(function() p:setBlockMovement(oldPlayerBlock) end) end
        if oldSpouseBlock~=nil then pcall(function() b:setBlockMovement(oldSpouseBlock) end) end
        C.Gear.restore(gear,"HANDS startup failed")
        C.release(b,hold)
        return false,"SilesCarry pose failed: "..tostring(err)
    end
    local now=clock()
    C.active={kind="siles_hands",name="Stationary Hold Hands",a=p,b=b,original=hold,
        phase="lift",phaseAt=now,start=now,xa=p:getX(),ya=p:getY(),xb=b:getX(),yb=b:getY(),
        oldPlayerBlock=oldPlayerBlock,oldSpouseBlock=oldSpouseBlock,pairVerified=false,gear=gear}
    C.trace("HANDS START: static right-side offset="..string.format("%.3f",gap)
       .." oneTimeAlign="..string.format("%.3f",delta)
       .." (NO walking/drag/carry controller)")
    return true
end
C.trace("HANDS ADAPTER READY: requires original SilesCarryB42; manually triggered only")
