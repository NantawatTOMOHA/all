-- P4: Stay-only temporary path ownership for Nature's Call toilet use square.
-- Never moves offscreen actors, teleports, controls other modes, or overrides other household jobs.
require "TDDUPCompat/40_PersonalCare"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["45_CareNavigation"] then return end
C.__P7LoadedModules["45_CareNavigation"] = true
C.CareNavigation=C.CareNavigation or {}
local N=C.CareNavigation
N.active=nil
N._lastReason="not_started"
local OWNER="compat-naturescall-toilet"
local function now() return getTimestampMs and getTimestampMs() or 0 end
local function stop(reason,clearOwnQueue,leaveUnlocked)
    local a=N.active
    if not a then return end
    N.active=nil
    N._lastReason=tostring(reason or "stopped")
    local b=a.b
    local S=TDDUPCompanionCore and TDDUPCompanionCore.state
    local owns=S and S.householdTaskName==OWNER and S.householdTaskNpc==b
    if owns then
        S.householdTaskActive=false;S.householdTaskName=nil;S.householdTaskNpc=nil
        if clearOwnQueue and ISTimedActionQueue and ISTimedActionQueue.clear then
            pcall(function() ISTimedActionQueue.clear(b) end)
        end
        local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
        if P and P.clearAIControls then pcall(function() P.clearAIControls(b) end) end
        if b and b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
        if b and b.setBlockMovement then
            local md=b:getModData()
            pcall(function() b:setBlockMovement((not leaveUnlocked) and C.stationaryMode(b)~=nil) end)
        end
    end
    C.warn("toilet approach "..N._lastReason)
end
N.stop=stop
function N.requestToilet(kind,p,b,useSquare,auto,onArrive)
    if N.active then return false,"Care approach already in progress" end
    -- Care session pauses CoolSit before eligibility checks; a seated spouse
    -- would otherwise be incorrectly reported as busy.
    if C.CareCycle and C.stationaryMode(b) then C.CareCycle.begin(b,"toilet")
    elseif C.AmbientRest and C.AmbientRest.active then C.AmbientRest.stop("toilet care takes priority") end
    local ok,why=C.readyCare(p,b,auto==true,true)
    if not ok then
        if C.CareCycle then C.CareCycle.abort("toilet refused: "..tostring(why)) end
        return false,why
    end
    if not useSquare or not useSquare.getX or not useSquare.getZ then
        if C.CareCycle then C.CareCycle.abort("no toilet use square") end
        return false,"No legal toilet approach square"
    end
    if math.floor(b:getZ())~=useSquare:getZ() then return false,"Toilet is on another floor" end
    if not useSquare:canStand() then return false,"Toilet approach square is blocked" end
    local md=b:getModData()
    if not C.stationaryMode(b) then
        if C.CareCycle then C.CareCycle.abort("toilet requires stationary order") end
        return false,"For assisted toilet movement, order spouse Stay Here first"
    end
    local S=TDDUPCompanionCore and TDDUPCompanionCore.state
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if not S or not P or type(P.tryPathToLocation)~="function" then
        return false,"TDDUP spouse pathfinding is unavailable"
    end
    if S.householdTaskActive or (C.active~=nil) then return false,"Another spouse action owns movement" end
    S.householdTaskActive=true;S.householdTaskNpc=b;S.householdTaskName=OWNER
    local a={p=p,b=b,kind=kind,square=useSquare,auto=auto,onArrive=onArrive,
             started=now(),lastX=b:getX(),lastY=b:getY(),lastMove=now(),stage="approach"}
    N.active=a
    local tx,ty,tz=useSquare:getX()+0.5,useSquare:getY()+0.5,useSquare:getZ()
    pcall(function() b:setBlockMovement(false) end)
    local d2=(b:getX()-tx)^2+(b:getY()-ty)^2
    if d2<=0.48*0.48 then
        a.stage="settling"
        a.settleX=b:getX();a.settleY=b:getY();a.stillSince=0
        if P.clearAIControls then pcall(function() P.clearAIControls(b) end) end
        if b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
        C.trace("TOILET ARRIVAL: already near fixture; waiting for stillness")
        return true
    end
    local fired,r=pcall(P.tryPathToLocation,b,tx,ty,tz,false,false)
    if not fired or r~=true then
        stop("path request refused: "..tostring(r),true)
        if C.CareCycle then C.CareCycle.abort("path refused") end
        return false,"TDDUP could not path to the toilet"
    end
    C.warn("toilet approach queued, target="..tx..","..ty..","..tz)
    return true
end
if Events.OnTick then Events.OnTick.Add(function()
    N._tick=(N._tick or 0)+1
    if N._tick%10~=0 then return end
    local a=N.active
    if not a then return end
    local ok,err=pcall(function()
        local b=a.b
        if not b or b:isDead() or b:getVehicle() then stop("spouse unavailable",true);return end
        if C.getPartner(C.getControl())~=b then stop("bond changed",true);return end
        local md=b:getModData()
        if not md or not C.stationaryMode(b) then stop("Stay/Guard interrupted",true);return end
        if not C.isLiveSpouse(b) then stop("snapshot/offscreen; no live pathing",true);return end
        local S=TDDUPCompanionCore and TDDUPCompanionCore.state
        if not S or S.householdTaskName~=OWNER or S.householdTaskNpc~=b then
            stop("ownership lost",false);return
        end
        local t=now()
        if t-a.started>(tonumber(C.Config.CareMaxPathMs) or 22000) then stop("path timeout",true);return end
        local x,y=a.square:getX()+0.5,a.square:getY()+0.5
        local dx,dy=b:getX()-x,b:getY()-y
        local d2=dx*dx+dy*dy
        if a.stage~="settling" and d2<=0.48*0.48 then
            a.stage="settling"
            a.settleX=b:getX();a.settleY=b:getY();a.stillSince=0
            -- Cancel only the route we own, not source-mod timed actions.
            local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
            if P and P.clearAIControls then pcall(function() P.clearAIControls(b) end) end
            if b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
            C.trace("TOILET ARRIVAL: reached use square; settling before relief")
            return
        end
        if a.stage=="settling" then
            if d2>0.85*0.85 then stop("drifted away from toilet",true); if C.CareCycle then C.CareCycle.abort("toilet arrival drift") end;return end
            local delta=(b:getX()-(a.settleX or b:getX()))^2+(b:getY()-(a.settleY or b:getY()))^2
            local tol=tonumber(C.Config.CareArrivalStillDelta) or 0.025
            local moving=C.call(b,"isPlayerMoving")==true or C.call(b,"isPerformingAnAction")==true
            if moving or delta>tol*tol then
                a.stillSince=0;a.settleX=b:getX();a.settleY=b:getY()
                return
            end
            if a.stillSince==0 then a.stillSince=t; return end
            if t-a.stillSince<(tonumber(C.Config.CareArrivalSettleMs) or 850) then return end
            -- Important: the old code called stop(), which locked Stay movement
            -- BEFORE trying the native NC action. Keep the body unlocked here.
            stop("arrived and stationary",true,true)
            local success,why
            if type(a.onArrive)=="function" then
                local called,started,reason=pcall(a.onArrive)
                success=called and started==true
                why=called and reason or tostring(started)
            else
                success,why=C.nativeToilet(a.kind,a.p,b,a.auto)
            end
            if not success then
                if C.stationaryMode(b) and b.setBlockMovement then pcall(function() b:setBlockMovement(true) end) end
                if C.CareCycle then C.CareCycle.abort("toilet action rejected: "..tostring(why)) end
                C.warn("TOILET ACTION REJECTED AFTER SETTLE: "..tostring(why))
                C.msg(a.p,why or "Toilet action did not start")
            else
                C.trace("CARE ACTION HANDOFF: stationary spouse -> "..tostring(a.kind))
            end
            return
        end
        local progress=(b:getX()-a.lastX)^2+(b:getY()-a.lastY)^2
        if progress>0.09 then a.lastX=b:getX();a.lastY=b:getY();a.lastMove=t end
        if t-a.lastMove>9000 then stop("path stalled",true); if C.CareCycle then C.CareCycle.abort("path stalled") end end
    end)
    if not ok then C.warn("toilet navigation exception: "..tostring(err));stop("exception",true) end
end) end

-- TABAS-safe visual hygiene uses the same proven P15 stop-and-settle gate.
function N.requestHygiene(kind,p,b,square,auto,continuation)
    return N.requestToilet("hygiene_"..tostring(kind),p,b,square,auto,continuation)
end
