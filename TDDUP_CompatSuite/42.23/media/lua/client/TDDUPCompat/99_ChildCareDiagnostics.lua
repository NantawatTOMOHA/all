-- Opt-in, versioned in-game regression runner. Uses the real childcare request queue.
require 'TDDUPCompat/99_ChildCareTasks'
local C=TDDUPCompat
if C.ChildCareDiagnostics then return end
local A,T,N,Q=C.TheodoreCareAdapter,C.ChildCareTargets,C.ChildNutrition,C.ChildCareTasks
local D={cases={},version='P16.21 R5'};C.ChildCareDiagnostics=D
local function now() return getTimestampMs() end
local function log(s) C.trace('TEST BUILD '..D.version..' '..s) end
local function enabled()
    local v=SandboxVars and SandboxVars.TDDUPCompat and SandboxVars.TDDUPCompat.ChildCareDiagnostics
    return C.isSP() and (v==true or v==1 or v=='true' or v=='1')
end
function D.register(name,step) D.cases[#D.cases+1]={name=name,step=step} end
local function result(a,name,ok,detail)
    if ok then a.passed=a.passed+1 else a.failed=a.failed+1 end
    log((ok and 'PASS ' or 'FAIL ')..name..': '..tostring(detail))
end
local function finish(reason)
    local a=D.active;if not a then return end
    D.active=nil
    if Q.active and Q.active.id==a.request then Q.cancel('diagnostic finished') end
    N.testSupplies=nil
    -- Restore only the two deliberately modified fields on the original record.
    if a.changed and a.record and a.record.needs==a.needs then
        a.needs.food=a.oldFood;a.needs.thirst=a.oldWater
        log('CLEANUP original food/thirst restored')
    end
    for _,item in ipairs(a.items) do
        if N.contains(a.inv,item)==true then
            local ok=pcall(a.inv.Remove,a.inv,item)
            if not ok or N.contains(a.inv,item)~=false then result(a,'cleanup',false,'Could not remove diagnostic item') end
        elseif N.contains(a.inv,item)==nil then result(a,'cleanup',false,'Inventory could not be inspected') end
    end
    local status=a.failed==0 and a.index>#D.cases and 'PASS' or 'FAIL'
    D.last={status=status,passed=a.passed,failed=a.failed,reason=reason}
    log('SUMMARY '..status..' passed='..a.passed..' failed='..a.failed..' reason='..tostring(reason))
    C.msg(a.p,'Childcare test '..status..' ('..a.passed..' passed, '..a.failed..' failed); see console')
end
function D.cancel() if D.active then result(D.active,'cancelled',false,'User cancelled');finish('cancelled') end end
local function add(a,full)
    local ok,item=pcall(a.inv.AddItem,a.inv,full)
    if not ok or not item then return end
    a.items[#a.items+1]=item
    if N.contains(a.inv,item)~=true then return end
    return item
end
function D.start()
    if not enabled() or D.active or Q.active or not N.enabled() then return false,'Enable diagnostics and finish existing childcare first' end
    local p=C.getControl();local b=p and C.getPartner(p);local s=p and T.read(p,'external')
    if not b or not s or not A.near(p,b,4) or not A.near(b,s.body,8) or not C.isLiveSpouse(b) or s.danger~=false or N.nearbyDanger(b,s.body) then return false,'Bring both parents and Theodore together safely after his introduction' end
    local body,record=A.resolve(p);local needs=record and record.needs
    if body~=s.body or type(needs)~='table' or not record.chat or not record.chat.firstMeeting or record.chat.firstMeeting=='playing' then return false,'Finish Theodore introduction first' end
    local inv=C.call(b,'getInventory');if not inv then return false,'Spouse inventory unavailable' end
    D.active={p=p,b=b,body=body,record=record,needs=needs,inv=inv,items={},index=1,passed=0,failed=0,next=now()+2000,started=now()}
    log('BEGIN run on disposable save; caregiver inventory='..tostring(inv));C.msg(p,'Childcare diagnostic started; remain nearby')
    return true
end
D.register('seed needs and supplies',function(a)
    local food=add(a,'Base.Apple')
    if not food then return false,'Could not create Base.Apple in spouse inventory' end
    local water=add(a,'Base.WaterBottle')
    if not water then return false,'Could not create Base.WaterBottle in spouse inventory' end
    local fc=C.call(water,'getFluidContainer')
    if not fc then return false,'Base.WaterBottle has no fluid container' end
    local amount=tonumber(C.call(fc,'getAmount'))
    log('SUPPLY bottle='..tostring(C.call(water,'getFullType'))..' initialLitres='..tostring(amount)..' empty='..tostring(C.call(fc,'isEmpty')))
    -- Fill only the newly created test bottle, never an existing inventory item.
    if amount~=nil and amount<=0.001 and C.call(fc,'isEmpty')==true then
        local f=(Fluid and Fluid.Water) or (FluidType and FluidType.Water)
        if not f or not fc.addFluid then return false,'Clean water fluid or addFluid API unavailable' end
        local cap=tonumber(C.call(fc,'getCapacity'))
        local fill=math.min(0.5,cap or 0.5)
        if fill<0.25 then return false,'Diagnostic water container is too small' end
        local ok,err=pcall(function() fc:addFluid(f,fill) end)
        log('SUPPLY fill requested='..fill..' callOK='..tostring(ok)..' actualLitres='..tostring(C.call(fc,'getAmount')))
        if not ok then return false,'Water fill failed: '..tostring(err) end
    end
    local fa,wa=N.foodInfo(food),N.waterInfo(water)
    if not fa or not wa or wa<0.25 then
        for _,key in ipairs({'isRotten','isBurnt','isFrozen','isSpice','isPoison','isTainted','getPoisonPower','isbDangerousUncooked','getReplaceOnUse','getHungChange'}) do log('SUPPLY food '..key..'='..tostring(C.call(food,key))) end
        for _,key in ipairs({'getAmount','isFilledWithCleanWater','isMixture'}) do log('SUPPLY water '..key..'='..tostring(C.call(fc,key))) end
        log('SUPPLY primaryFluid poisonous='..tostring(C.call(C.call(fc,'getPrimaryFluid'),'isPoisonous')))
        return false,'Test supply failed production safety check: food='..tostring(fa)..' water='..tostring(wa)
    end
    N.testSupplies={b=a.b,food=food,water=water}
    a.oldFood=a.needs.food;a.oldWater=a.needs.thirst;a.changed=true
    a.needs.food=25;a.needs.thirst=25
    log('SEED food='..a.needs.food..' water='..a.needs.thirst..' apple='..fa..' waterLitres='..wa)
    return true,'Needs set to 25; verified test supplies in spouse inventory'
end)
local function careCase(kind)
    return function(a)
        local s=T.read(a.p,'external');if not s or s.body~=a.body then return false,'Theodore changed' end
        if not a.request then
            local item=N.testSupplies and N.testSupplies[kind]
            a.before=kind=='food' and N.foodInfo(item) or N.waterInfo(item)
            a.needBefore=kind=='food' and s.food or s.water
            if not a.before then return false,'Test supply missing' end
            local ok,id=Q.request(a.p,a.b,s,kind,false)
            if not ok then return false,id end
            a.request=id;log('DISPATCH '..kind..' id='..id);return nil
        end
        local r=Q.last
        if not r or r.id~=a.request then if not Q.active then return false,'Request vanished' end;return nil end
        a.request=nil
        if not r.ok then return false,r.reason end
        local receipt=r.receipt;local item=N.testSupplies[kind];local inInv=N.contains(a.inv,item)
        local after
        if kind=='food' and inInv==false then after=0 elseif inInv==true then after=kind=='food' and -(C.call(item,'getHungChange') or 0) or C.call(C.call(item,'getFluidContainer'),'getAmount') end
        local satisfied=kind=='food' and s.food or s.water
        local passed=receipt and receipt.item==item and receipt.caregiver==a.b and receipt.body==a.body and receipt.kind==kind and receipt.needBefore-receipt.needAfter>=2 and after and a.before-after>0.001 and satisfied-a.needBefore>=2
        return passed==true,string.format('need satisfaction %.2f -> %.2f; supply %.4f -> %s; receipt=%s',a.needBefore,satisfied,a.before,tostring(after),tostring(receipt~=nil))
    end
end
D.register('spouse feeds Theodore',careCase('food'))
D.register('spouse hydrates Theodore',careCase('water'))
function D.update()
    local a=D.active;if not a then return end
    local t=now();if t<a.next then return end;a.next=t+500
    if t-a.started>210000 then result(a,'timeout',false,'Suite time limit');finish('timeout');return end
    if not enabled() or C.getControl()~=a.p or C.getPartner(a.p)~=a.b or not C.isLiveSpouse(a.b) then result(a,'continuity',false,'Parent or test mode changed');finish('aborted');return end
    local body,record=A.resolve(a.p)
    if body~=a.body or record~=a.record or record.needs~=a.needs or N.nearbyDanger(a.b,a.body) then result(a,'safety',false,'Child changed or danger');finish('aborted');return end
    local case=D.cases[a.index];if not case then finish('all steps completed');return end
    local ok,passed,detail=pcall(case.step,a)
    if not ok then result(a,case.name,false,passed);finish('exception');return end
    if passed==nil then return end
    result(a,case.name,passed,detail)
    a.index=a.index+1;a.next=t+2000
    if not passed and a.index==2 then finish('setup failed') end
end
if Events and Events.OnTick then Events.OnTick.Add(function() if D.active then local ok,e=pcall(D.update);if not ok then result(D.active,'runner',false,e);finish('runner exception') end end end) end
if Events and Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(function(player,context,worldobjects,test)
    if test or not enabled() or not A.enabled() then return end
    if D.active then context:addOption('Cancel Test Build',nil,D.cancel)
    else context:addOption('Activate Test Build',nil,function() local ok,why=D.start();if not ok then C.msg(C.getControl(),why);log('REFUSED '..tostring(why)) end end) end
end) end
