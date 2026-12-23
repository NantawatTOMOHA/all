-- P16.21 R5: bounded, cancellable spouse task queue. No child movement override.
require 'TDDUPCompat/97_ChildNutrition'
local C=TDDUPCompat
if C.ChildCareTasks then return end
local A,T,N,S=C.TheodoreCareAdapter,C.ChildCareTargets,C.ChildNutrition,C.TheodoreSupervision
local Q={serial=0,nextPoll=0};C.ChildCareTasks=Q
local OWNER='compat-childcare'
local function now() return getTimestampMs() end
local function state() return TDDUPCompanionCore and TDDUPCompanionCore.state end
local function private() return TDDUPCompanionCore and TDDUPCompanionCore.Private end
local function order(b) local m=C.call(b,'getModData');return m and tostring(m.wolfCompanionCommand or '') end
local function allowed(b) local o=order(b);return o=='' or o=='follow' or o=='stay' or o=='guardposition' end
local function owns(a) local s=state();return s and s.householdTaskName==OWNER and s.householdTaskNpc==a.b end
local function release(a)
    if not owns(a) then return end
    local s=state();local p=private()
    if a.pathing then
        if ISTimedActionQueue and ISTimedActionQueue.clear then pcall(ISTimedActionQueue.clear,a.b) end
        if p and p.clearAIControls then pcall(p.clearAIControls,a.b) end
        C.call(a.b,'setAutoWalk',false)
    end
    s.householdTaskActive=false;s.householdTaskName=nil;s.householdTaskNpc=nil
    C.call(a.b,'setBlockMovement',C.stationaryMode(a.b)~=nil)
    a.pathing=false
end
local function finish(ok,why)
    local a=Q.active;if not a then return end
    release(a);Q.active=nil
    Q.last={id=a.id,ok=ok,reason=why,kind=a.kind,at=now(),receipt=ok and N.lastReceipt or nil}
    C.trace('P16.21 R5 CARE '..(ok and 'PASS' or 'FAIL')..' id='..a.id..' kind='..a.kind..' reason='..tostring(why))
    if not a.auto then C.msg(a.p,ok and (a.kind=='food' and 'Child fed' or a.kind=='water' and 'Child given water' or 'Child watch started') or tostring(why)) end
end
function Q.cancel(why) finish(false,why or 'Cancelled') end
function Q.choose(p,b)
    local best,d2
    for _,kind in ipairs({'native','external'}) do
        local s=T.read(p,kind)
        if s and A.near(b,s.body,8) then
            local dx,dy=b:getX()-s.body:getX(),b:getY()-s.body:getY();local v=dx*dx+dy*dy
            if not d2 or v<d2 then best,d2=s,v end
        end
    end
    return best
end
function Q.request(p,b,s,kind,auto)
    if Q.active then return false,'A childcare request is already queued' end
    if not T.enabled() or not p or not b or not s or p~=C.getControl() or C.getPartner(p)~=b or not C.isLiveSpouse(b) or not allowed(b) then return false,'Caregiver unavailable or on another order' end
    if kind~='watch' and not N.enabled() then return false,'Nutrition disabled' end
    if not A.near(b,s.body,8) then return false,'Child must be within eight tiles in the same room' end
    Q.serial=Q.serial+1;Q.active={id=Q.serial,p=p,b=b,body=s.body,target=s.kind,kind=kind,auto=auto==true,order=order(b),started=now(),stage='waiting',next=0}
    C.trace('P16.21 R5 CARE QUEUED id='..Q.serial..' kind='..kind..' target='..s.kind)
    return true,Q.serial
end
local function squareNear(b,child)
    local sq=C.call(child,'getCurrentSquare');local cell=getCell and getCell();if not sq or not cell then return end
    local best,dist
    for dx=-1,1 do for dy=-1,1 do
        if dx~=0 or dy~=0 then
            local a=C.call(cell,'getGridSquare',sq:getX()+dx,sq:getY()+dy,sq:getZ())
            if a and C.call(a,'canStand')==true and C.call(a,'getRoom')==C.call(sq,'getRoom') and C.call(a,'getBuilding')==C.call(sq,'getBuilding') and C.call(a,'isFree',false)~=false then
                local v=(b:getX()-a:getX()-.5)^2+(b:getY()-a:getY()-.5)^2
                if not dist or v<dist then best,dist=a,v end
            end
        end
    end end
    return best
end
local function otherBusy(a,s)
    local st=state()
    return C.active or (C.CareCycle and C.CareCycle.active) or (C.FamilyLeisure and C.FamilyLeisure.active) or T.dialogueBusy() or s.busy==true or (st and (st.partnerCareTaskActive or st.survivalSelfCareActive or (st.householdTaskActive and not owns(a))))
end
function Q.update()
    local a=Q.active;if not a then return end
    local t=now();if t<a.next then return end;a.next=t+500
    if a.reason and (a.lastReported~=a.reason or t>=(a.reportAt or 0)) then
        a.lastReported=a.reason;a.reportAt=t+15000;C.trace('P16.21 R5 CARE WAIT id='..a.id..' reason='..a.reason)
    end
    if t-a.started>75000 then finish(false,'Timed out: '..tostring(a.reason or a.stage));return end
    if not T.enabled() or a.p~=C.getControl() or C.getPartner(a.p)~=a.b or not C.isLiveSpouse(a.b) or order(a.b)~=a.order then finish(false,'Caregiver or order changed');return end
    local s=T.read(a.p,a.target)
    if not s or s.body~=a.body or not A.near(a.b,a.body,8) then finish(false,'Child unavailable or left care area');return end
    if s.danger~=false or N.nearbyDanger(a.b,a.body) then finish(false,'Danger interrupted care');return end
    if a.pathing and not owns(a) then finish(false,'Movement ownership lost');return end
    if otherBusy(a,s) then if a.pathing then release(a);a.stage='waiting' end;a.reason='current activity';return end
    if a.kind~='watch' then
        local need=N.target(a.p,s,a.kind)
        if not need or need<20 then finish(false,'Child does not need that right now');return end
        if not N.supply(a.b,a.kind) then finish(false,'No suitable '..a.kind..' in spouse inventory');return end
    end
    if not A.near(a.b,a.body,2) then
        if a.pathing then a.reason='approaching child';if t-a.pathAt>22000 then finish(false,'Approach timed out') end;return end
        if not N.free(a.b) then a.reason='spouse still moving or busy';return end
        local st,P=state(),private();local sq=squareNear(a.b,a.body)
        if not st or not P or not P.tryPathToLocation or not sq then finish(false,'No safe approach square or path API');return end
        st.householdTaskActive=true;st.householdTaskName=OWNER;st.householdTaskNpc=a.b;a.pathing=true;a.pathAt=t
        C.call(a.b,'setBlockMovement',false)
        local ok,r=pcall(P.tryPathToLocation,a.b,sq:getX()+.5,sq:getY()+.5,sq:getZ(),false,false)
        if not ok or r~=true then finish(false,'Path request rejected');return end
        C.trace('P16.21 R5 CARE APPROACH id='..a.id);return
    end
    if a.pathing then release(a);a.settle=t+1000;return end
    if a.settle and t<a.settle then return end
    if not N.free(a.b) or not N.free(a.body) then a.reason='waiting for characters to settle';return end
    if a.kind=='watch' then
        if not C.stationaryMode(a.b) then
            local h,why=C.hold(a.b);if not h then finish(false,why);return end
            a.order=order(a.b)
        end
        local ok,why=S.start(a.p,a.b,s);finish(ok,why or 'supervision active');return
    end
    if t<N.nextAuto then a.reason='nutrition cooldown';return end
    local ready,why=N.preflight(a.p,a.b,s,a.auto)
    if not ready then a.reason=why;return end
    if a.stage~='handover' then
        a.stage='handover';a.handoverAt=t+1800
        C.call(a.b,'faceThisObject',a.body);C.call(a.body,'faceThisObject',a.b)
        C.trace('P16.21 R5 CARE HANDOVER id='..a.id)
        if not a.auto then C.msg(a.p,a.kind=='food' and 'Spouse offering food...' or 'Spouse offering water...') end
        return
    end
    if t<a.handoverAt then return end
    local ok,reason=N.run(a.p,a.b,s,a.kind,a.auto)
    if ok then
        if s.kind=='external' and Theodore and Theodore.say then pcall(Theodore.say,'Thanks!',false) end
        finish(true,'inventory debit and need update verified')
    else finish(false,reason) end
end
if Events and Events.OnTick then Events.OnTick.Add(function() if Q.active then local ok,e=pcall(Q.update);if not ok then Q.cancel('exception: '..tostring(e)) end end end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() Q.active=nil;Q.last=nil end) end
