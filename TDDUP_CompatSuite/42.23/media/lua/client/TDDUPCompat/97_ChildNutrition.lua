-- P16.21 R1: optional nearby inventory-funded child nutrition. No upstream code/assets.
require 'TDDUPCompat/92_TheodoreSupervision'
local C=TDDUPCompat
if C.ChildNutrition then return end
local A,T,S=C.TheodoreCareAdapter,C.ChildCareTargets,C.TheodoreSupervision
local N={nextPoll=0,nextAuto=0,locked=false,failed=false}
C.ChildNutrition=N
local function clock() return getTimestampMs() end
local function clamp(x) return math.max(0,math.min(100,x)) end
local function option(k) local s=SandboxVars and SandboxVars.TDDUPCompat;local v=s and s[k];return not (v==false or v==0 or v=='false' or v=='0') end
function N.enabled() return T.enabled() and option('ChildNutrition') and not N.failed end
local function invoke(o,k,...)
    if not o or not o[k] then return false end
    return pcall(o[k],o,...)
end
local function val(o,k,...) local ok,v=invoke(o,k,...);if ok then return v end end
local function number(o,k,...) return tonumber(val(o,k,...)) end
local function yes(o,k,...) return val(o,k,...)==true end
local function contains(inv,item)
    local items=val(inv,'getItems');local n=number(items,'size')
    if not n then return nil end
    for i=0,n-1 do if val(items,'get',i)==item then return true end end
    return false
end
local function free(actor)
    for _,m in ipairs({'isDead','isAsleep','isPlayerMoving','isMoving','isAiming','isPerformingAnAction','isSittingOnFurniture','isSitOnGround'}) do
        if yes(actor,m) then return false end
    end
    if val(actor,'getVehicle') then return false end
    if ISTimedActionQueue and ISTimedActionQueue.getTimedActionQueue then
        local q=ISTimedActionQueue.getTimedActionQueue(actor)
        if q and q.queue then
            if type(q.queue)=='table' and #q.queue>0 then return false end
            if (number(q.queue,'size') or 0)>0 then return false end
        end
    end
    return true
end
local function nearbyDanger(b,child)
    local list=getCell and val(getCell(),'getZombieList');local size=number(list,'size')
    if not size then return true end
    for i=0,size-1 do
        local z=val(list,'get',i)
        if z and z~=child and not yes(z,'isDead') then
            local zz=number(z,'getZ');local x,y=number(z,'getX'),number(z,'getY')
            if zz and x and y and math.abs(zz-b:getZ())<0.5 then
                local dx,dy=x-b:getX(),y-b:getY();local ex,ey=x-child:getX(),y-child:getY()
                if dx*dx+dy*dy<=64 or ex*ex+ey*ey<=64 then
                    if not (C.NPCProtection and C.NPCProtection.protected(z)) then return true end
                end
            end
        end
    end
    return false
end
local function preflight(p,b,selected,automatic)
    if not N.enabled() then return nil,N.failed and 'Nutrition paused until reload; see console' or 'Child nutrition disabled' end
    if not p or not b or p~=C.getControl() or C.getPartner(p)~=b or not C.isLiveSpouse(b) or A.directControl() then return nil,'Caregiver unavailable' end
    if C.active or (C.CareCycle and C.CareCycle.active) or (C.FamilyLeisure and C.FamilyLeisure.active) or T.dialogueBusy() then return nil,'Wait until current activity ends' end
    local core=TDDUPCompanionCore and TDDUPCompanionCore.state
    if core and ((core.householdTaskActive and core.householdTaskName~='compat-childcare') or core.partnerCareTaskActive or core.directControlActive or core.passiveOrderSuspended) then return nil,'Spouse is busy' end
    if not free(b) then return nil,'Spouse is busy or resting' end
    local m=val(b,'getModData');local cmd=m and m.wolfCompanionCommand
    if cmd and cmd~='' and cmd~='follow' and cmd~='stay' and cmd~='guardposition' then return nil,'Spouse is on another order' end
    if automatic and not C.stationaryMode(b) then return nil,'Spouse must be on Stay' end
    if not automatic and not (C.ChildCareTasks and C.ChildCareTasks.active) and not A.near(p,b,4) then return nil,'Move closer to spouse' end
    local s=selected and T.read(p,selected.kind) or T.choose(p,b)
    local range=automatic and 2.0 or 3.0
    if not s or (selected and s.body~=selected.body) or not A.near(b,s.body,range) then return nil,automatic and 'Child must be within two tiles in the same room' or 'Child must be within three tiles in the same room' end
    if s.danger~=false or s.busy or not free(s.body) then return nil,'Child is busy or unsafe' end
    if s.kind=='external' then
        local z,d=A.resolve(p)
        if z~=s.body or not d.chat or not d.chat.firstMeeting or d.chat.firstMeeting=='playing' then return nil,'Wait until Theodore finishes his introduction' end
        if s.busy~=false or not Theodore or type(Theodore.badMoment)~='function' then return nil,'Theodore is not ready' end
        local ok,bad=pcall(Theodore.badMoment);if not ok then return nil,'Theodore safety check unavailable' end
        if bad then return nil,'Theodore is occupied: '..tostring(bad) end
    else
        local child,r=T.native();local age=r and tonumber(r.ageYears or r.debugAgeYears)
        if child~=s.body or not age or age<3 then return nil,'Use native baby or toddler care for children under three' end
        local h=TDDUPChildHousehold
        if h and h.state and h.state.active then return nil,'Child is doing a household activity' end
    end
    if nearbyDanger(b,s.body) then return nil,'Threats are nearby' end
    return s
end
-- Restrict the first trial to ordinary, ready-to-eat Base foods. No containers,
-- raw animal products, modded food scripts, dangerous or ambiguous ingredients.
local allowed={Apple=true,Banana=true,Orange=true,Peach=true,Pear=true,Grapes=true,Strawberry=true,Blueberries=true,Bread=true,BreadSlices=true,Crackers=true,Chips=true,Chocolate=true,Cookies=true,Cereal=true,Carrot=true,Cheese=true,Sandwich=true,PeanutButterSandwich=true}
local function foodInfo(i)
    local ft=val(i,'getFullType');local short=type(ft)=='string' and ft:match('^Base%.([%w_]+)$')
    if not short or not allowed[short] or not instanceof or not instanceof(i,'Food') then return end
    for _,key in ipairs({'isRotten','isBurnt','isFrozen','isSpice','isPoison'}) do if val(i,key)~=false then return end end
    if val(i,'isTainted')==true then return end
    if number(i,'getPoisonPower')~=0 or val(i,'isbDangerousUncooked')~=false then return end
    local replacement=val(i,'getReplaceOnUse');if replacement and replacement~='' then return end
    local v=number(i,'getHungChange');if not v or v>=-0.02 then return end
    return -v
end
local function waterInfo(i)
    local fc=val(i,'getFluidContainer');if not fc or val(fc,'isFilledWithCleanWater')~=true or val(fc,'isMixture')~=false or val(val(fc,'getPrimaryFluid'),'isPoisonous')~=false then return end
    if val(i,'isTaintedWater')==true then return end
    local amt=number(fc,'getAmount');if not amt or amt<0.05 then return end
    return amt,fc
end
local function supply(b,kind)
    local only=N.testSupplies and N.testSupplies.b==b and N.testSupplies[kind]
    local inv=val(b,'getInventory');local items=val(inv,'getItems');local n=number(items,'size');if not n then return end
    local best
    for i=0,n-1 do
        local item=val(items,'get',i)
        if item and (not only or item==only) and val(item,'getContainer')==inv and item~=val(b,'getPrimaryHandItem') and item~=val(b,'getSecondaryHandItem') then
            local amount,fc
            if kind=='food' then amount=foodInfo(item) else amount,fc=waterInfo(item) end
            if amount and (not best or amount>best.amount) then best={item=item,inv=inv,amount=amount,fc=fc} end
        end
    end
    return best
end
local function target(p,s,kind)
    if s.kind=='external' then
        local z,d=A.resolve(p);local n=d and type(d)=='table' and d.needs
        local k=kind=='food' and 'food' or 'thirst'
        if z~=s.body or type(n)~='table' or type(n[k])~='number' then return end
        return 100-n[k],function(v) n[k]=100-clamp(v);return true end
    end
    local actor,r=T.native();local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    local key=kind=='food' and 'hunger' or 'thirst'
    if actor~=s.body or not r or not P or not P.readNativeSurvivalNeed01 or not P.writeNativeSurvivalNeedPercent then return end
    local before=P.readNativeSurvivalNeed01(actor,key)
    if type(before)~='number' then return end
    return before*100,function(v)
        if not P.writeNativeSurvivalNeedPercent(actor,key,clamp(v)) then return false end
        local check=P.readNativeSurvivalNeed01(actor,key)
        if type(check)~='number' or math.abs(check*100-clamp(v))>1 then return false end
        r.needs[key]=clamp(check*100);return true
    end
end
local function commit(p,b,s,kind)
    local need,write=target(p,s,kind)
    if not need then return false,'Child need data unavailable' end
    if need<20 then return false,'Child does not need that right now' end
    local item=supply(b,kind)
    if not item then return false,kind=='food' and 'No supported safe food in spouse inventory' or 'No clean water in spouse inventory' end
    if contains(item.inv,item.item)~=true then return false,'Supply changed' end
    local factor=s.kind=='external' and 150 or 100
    local portion,relief
    if kind=='food' then
        local full=item.amount*factor
        -- Whole small snack or a bounded partial serving; never empty a dish.
        portion=math.min(1,need/full,35/full)
        if portion>0.90 and full<=need+2 and full<=37 then portion=1 end
        relief=math.min(need,full*portion)
        if relief<2 then return false,'Food portion too small' end
    else portion=math.min(item.amount,0.25,need/100);relief=portion*100 end
    -- Synchronous transaction: credit verified first, then debit. Undo the credit on failed debit.
    -- No waits or event dispatch between the two steps.
    if not write(need-relief) then
        local restored=write(need);if not restored then N.failed=true;C.warn('P16.21 need write rollback failed; nutrition halted') end
        return false,'Child need write unavailable'
    end
    local ok,debited
    if kind=='food' then
        if portion==1 then
            ok=invoke(item.inv,'Remove',item.item);debited=ok and contains(item.inv,item.item)==false
        else
            ok=invoke(item.item,'multiplyFoodValues',1-portion)
            local after=number(item.item,'getHungChange')
            debited=ok and after and math.abs((-after)-item.amount*(1-portion))<0.003
        end
    else
        ok=invoke(item.fc,'removeFluid',portion,false)
        local after=number(item.fc,'getAmount')
        debited=ok and after and math.abs((item.amount-after)-portion)<0.005
    end
    if not debited then
        local restored=write(need);N.failed=true
        C.warn('P16.21 debit verification failed; nutrition halted; need rollback='..tostring(restored)..'; inspect supply before retry')
        return false,'Supply debit could not be verified; nutrition paused until reload'
    end
    if s.kind=='native' then
        if TDDUPChildHousehold and TDDUPChildHousehold.SyncNeeds then pcall(TDDUPChildHousehold.SyncNeeds,s.body,'compat_parent_nutrition') end
    end
    N.lastReceipt={body=s.body,caregiver=b,kind=kind,item=item.item,amountBefore=item.amount,amountAfter=kind=='food' and (portion==1 and 0 or -number(item.item,'getHungChange')) or number(item.fc,'getAmount'),needBefore=need,needAfter=need-relief,at=clock()}
    C.trace(string.format('P16.21 care committed: %s %s relief=%.1f portion=%.3f supply=%s needBefore=%.1f needAfter=%.1f',s.kind,kind,relief,portion,tostring(val(item.item,'getFullType')),need,need-relief))
    local addr=T.address(s)
    local phrase=kind=='food' and ('Here, '..addr..'. Have something to eat.') or ('Here, '..addr..'. Have some water.')
    local spoken,accepted=pcall(T.speak,b,s,'provided_'..kind,phrase)
    N.lastReceipt.spoken=spoken and accepted==true
    return true
end
function N.run(p,b,selected,kind,automatic)
    if N.locked then return false,'Care transaction busy' end
    if clock()<N.nextAuto then return false,'Wait a moment before offering more' end
    if kind~='food' and kind~='water' then return false,'Unknown care action' end
    N.locked=true
    local ok,v,why=pcall(function()
        local s,reason=preflight(p,b,selected,automatic);if not s then return false,reason end
        return commit(p,b,s,kind)
    end)
    N.locked=false
    if not ok then N.failed=true;C.warn('P16.21 nutrition halted: '..tostring(v));return false,'Nutrition paused; see console' end
    if v then N.nextAuto=clock()+30000 end
    return v,why
end
N.preflight=preflight;N.supply=supply;N.foodInfo=foodInfo;N.waterInfo=waterInfo;N.target=target;N.nearbyDanger=nearbyDanger;N.free=free;N.contains=contains
function N.update()
    if (C.ChildCareTasks and C.ChildCareTasks.active) or (C.ChildCareDiagnostics and C.ChildCareDiagnostics.active) or N.testSupplies then return end
    if not N.enabled() or not option('AutoChildNutrition') then return end
    local now=clock();if now<N.nextPoll or now<N.nextAuto then return end;N.nextPoll=now+10000
    local p=C.getControl();local b=p and C.getPartner(p)
    if not b or not C.stationaryMode(b) then return end
    local a=S.active;local selected=a and a.b==b and {kind=a.kind,body=a.body} or T.choose(p,b)
    if not selected then return end
    local s=T.read(p,selected.kind);if not s or s.body~=selected.body then return end
    local kind=s.water<65 and N.supply(b,'water') and 'water' or (s.food<65 and N.supply(b,'food') and 'food' or nil)
    if not kind then return end
    local runner=C.ChildCareTasks
    local ok,why
    if runner then ok,why=runner.request(p,b,selected,kind,true) else ok,why=N.run(p,b,selected,kind,true) end
    if not ok and (not N.lastRefusalAt or now>=N.lastRefusalAt+60000) then
        N.lastRefusalAt=now;C.trace('P16.21 automatic care deferred: '..tostring(why))
    end
    -- Missing water must not permanently block feeding.
    if not ok and kind=='water' and s.food<65 and not N.failed then if runner then runner.request(p,b,selected,'food',true) else N.run(p,b,selected,'food',true) end end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() N.nextPoll=0;N.nextAuto=0;N.lastRefusalAt=nil;N.failed=false;N.locked=false;if N.enabled() then C.trace('P16.21 nutrition ready; auto='..tostring(option('AutoChildNutrition'))) end end) end
if Events and Events.OnTick then Events.OnTick.Add(function() if not N.enabled() then return end;local ok,e=pcall(N.update);if not ok then N.failed=true;C.warn('P16.21 auto nutrition halted: '..tostring(e)) end end) end
