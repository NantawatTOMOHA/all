-- P16: singleplayer, bounded, same-building real supply fetch/return.
-- Only physically transfers an item after the spouse has walked to a reachable
-- adjacent tile and remained stationary; never pulls items through walls.
require "TDDUPCompat/40_PersonalCare"
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules['42_CareSupplies'] then return end
C.__P7LoadedModules['42_CareSupplies']=true
C.CareSupplies=C.CareSupplies or {}
local R=C.CareSupplies
R.active=nil
R.borrowed=setmetatable({}, {__mode='k'})
local OWNER='compat-care-supplies'
local function now() return getTimestampMs and getTimestampMs() or 0 end
local function sameBuilding(origin,sq)
    if not origin or not sq or origin:getZ()~=sq:getZ() then return false end
    local a=origin:getBuilding()
    return a~=nil and sq:getBuilding()==a
end
local function nearby(b,sq,dist)
    local dx=b:getX()-(sq:getX()+0.5)
    local dy=b:getY()-(sq:getY()+0.5)
    return dx*dx+dy*dy <= (dist or 1.7)^2
end
local function itemIn(container, item)
    if not container or not item then return false end
    local ok,present=pcall(function() return container:containsID(item:getID()) end)
    return ok and present==true
end
local function wipingItem(item,b)
    local nc=NaturesCall
    if not nc or not nc.Wiping or not nc.Wiping.listWipeItems then return false end
    -- Filter through Nature's Call itself; no guessed item type identifiers.
    local inv=b:getInventory()
    return itemIn(inv,item) and nc.Wiping.findFirstWipeItem(b)~=nil
end
local function eligible(item,kind,b)
    if not item then return false end
    if kind=='wipe' then
        local nc=NaturesCall
        if not nc or not nc.Wiping or not nc.Wiping.listWipeItems then return false end
        local source=item:getContainer()
        if not source then return false end
        local ok,list=pcall(nc.Wiping.listWipeItems,b,source)
        if not ok or type(list)~='table' then return false end
        for _,e in ipairs(list) do
            if e.item==item and e.container==source then return true end
        end
        return false
    elseif kind=='soap' then
        local loaded,tabas=pcall(require,'TABAS_Utils')
        local soaps=loaded and tabas and tabas.SoapTypes
        local typ=item.getType and item:getType() or ''
        return soaps and soaps[typ]==true or (soaps and soaps[typ]~=nil)
    elseif kind=='towel' then
        local id=string.lower(tostring(item.getFullType and item:getFullType() or ''))
        return id:find('bathtowel',1,true)~=nil or id:find('dishcloth',1,true)~=nil
               or id:find('towel',1,true)~=nil
    end
    return false
end
function R.carried(b,kind)
    if not b or not b.getInventory then return nil end
    if kind=='wipe' and NaturesCall and NaturesCall.Wiping then
        return NaturesCall.Wiping.findFirstWipeItem(b)
    end
    local inv=b:getInventory()
    local items=inv and inv:getItems()
    if items then
        for i=0,items:size()-1 do
            local obj=items:get(i)
            if eligible(obj,kind,b) then return obj end
        end
    end
    return nil
end
local function bestStand(cell,objSq,b)
    local x,y,z=objSq:getX(),objSq:getY(),objSq:getZ()
    local src=b:getCurrentSquare()
    local best,bestD
    local positions={{1,0},{-1,0},{0,1},{0,-1},{0,0}}
    for _,pos in ipairs(positions) do
        local sq=cell:getGridSquare(x+pos[1],y+pos[2],z)
        if sq and sq:canStand() and sameBuilding(src,sq) then
            -- Character must be able to reach the adjacent stand tile; the
            -- companion's normal tryPathToLocation remains the authority.
            local dx=b:getX()-(sq:getX()+0.5)
            local dy=b:getY()-(sq:getY()+0.5)
            local d=dx*dx+dy*dy
            if not bestD or d<bestD then best,bestD=sq,d end
        end
    end
    return best
end
function R.scan(b,fixtureSq,kind)
    local cell=getCell and getCell() or nil
    local origin=b and b:getCurrentSquare()
    if not cell or not origin or not origin:getBuilding() then return nil end
    local radius=tonumber(C.Config.CareSupplyRadius) or 7
    radius=math.max(1,math.min(radius,9))
    local bx,by,bz=math.floor(b:getX()),math.floor(b:getY()),math.floor(b:getZ())
    local best,score
    for dx=-radius,radius do
        for dy=-radius,radius do
            local sq=cell:getGridSquare(bx+dx,by+dy,bz)
            if sq and sameBuilding(origin,sq) and sq.getObjects then
                local objs=sq:getObjects()
                if objs then for i=0,objs:size()-1 do
                    local obj=objs:get(i)
                    local inv=obj and obj.getContainer and obj:getContainer() or nil
                    local items=inv and inv.getItems and inv:getItems() or nil
                    if items then for j=0,items:size()-1 do
                        local item=items:get(j)
                        if eligible(item,kind,b) then
                            local stand=bestStand(cell,sq,b)
                            if stand then
                                local fx=fixtureSq and fixtureSq:getX() or bx
                                local fy=fixtureSq and fixtureSq:getY() or by
                                local d=(sq:getX()-fx)^2+(sq:getY()-fy)^2
                                if not score or d<score then
                                    best={item=item,source=inv,square=sq,stand=stand,fixture=fixtureSq,kind=kind}
                                    score=d
                                end
                            end
                        end
                    end end end
                end end
            end
        end
    return best
end
local function claim(b)
    local S=TDDUPCompanionCore and TDDUPCompanionCore.state
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if not S or not P or type(P.tryPathToLocation)~='function' then return false end
    if S.householdTaskActive or C.active or (C.CareNavigation and C.CareNavigation.active) then return false end
    S.householdTaskActive=true;S.householdTaskNpc=b;S.householdTaskName=OWNER
    return true
end
local function release(a)
    local b=a and a.b
    local S=TDDUPCompanionCore and TDDUPCompanionCore.state
    if S and S.householdTaskName==OWNER and S.householdTaskNpc==b then
        S.householdTaskActive=false;S.householdTaskNpc=nil;S.householdTaskName=nil
        local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
        if P and P.clearAIControls then pcall(P.clearAIControls,b) end
        if b and b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
    end
end
function R.abort(reason)
    local a=R.active
    if not a then return end
    R.active=nil
    release(a)
    if a.b and a.b.setBlockMovement and C.stationaryMode(a.b) then
        pcall(function() a.b:setBlockMovement(true) end)
    end
    C.trace('SUPPLY ABORT: '..tostring(reason))
    if C.CareCycle then C.CareCycle.abort('supply: '..tostring(reason)) end
end
local function moveTo(a)
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if not P or not P.tryPathToLocation then return false end
    local sq=a.target.stand
    pcall(function() a.b:setBlockMovement(false) end)
    if nearby(a.b,sq,0.75) then
        a.stage='settling';a.stillSince=0;a.prevX=a.b:getX();a.prevY=a.b:getY()
        if P.clearAIControls then pcall(P.clearAIControls,a.b) end
        return true
    end
    local ok,res=pcall(P.tryPathToLocation,a.b,sq:getX()+0.5,sq:getY()+0.5,sq:getZ(),false,false)
    if not ok or res~=true then return false end
    a.stage='walking';return true
end
local function transfer(item,src,dst)
    if not item or not src or not dst or src==dst or not itemIn(src,item) then return false end
    local removed=pcall(function() src:Remove(item) end)
    if not removed or itemIn(src,item) then return false end
    local added=pcall(function() dst:AddItem(item) end)
    if added and itemIn(dst,item) then return true end
    -- Failed transfer: put the ORIGINAL item back in its source, never clone it.
    if not itemIn(src,item) and not itemIn(dst,item) then
        pcall(function() src:AddItem(item) end)
    end
    return false
end
function R.fetch(p,b,fixture,kind,resume)
    if R.active then return false,'Supply run already active' end
    if not C.isLiveSpouse(b) or not C.stationaryMode(b) then return false,'Stay and loaded spouse required' end
    if R.carried(b,kind) then return false,'Already in inventory' end
    local target=R.scan(b,fixture,kind)
    if not target then return false,'No reachable '..kind..' in loaded building' end
    if C.CareCycle then C.CareCycle.begin(b,'fetch '..kind) end
    if C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.stage=='pose' then
        C.AmbientRest.pauseForCare('fetch '..kind,b)
    end
    if not claim(b) then
        if C.CareCycle then C.CareCycle.abort('companion movement lane busy during supply fetch') end
        return false,'Companion movement lane busy'
    end
    local a={p=p,b=b,target=target,resume=resume,started=now(),prevX=b:getX(),prevY=b:getY()}
    R.active=a
    if not moveTo(a) then R.abort('no route to '..kind);return false,'Cannot path to supplies' end
    C.trace('SUPPLY FETCH START: '..kind..' (quiet same-building scan)')
    return true,'Fetching '..kind
end
function R.afterNativeStop(a,reason,cancel)
    if not a or not a.b or cancel or R.active then return end
    local pending=R.borrowed[a.b]
    if not pending or #pending==0 then return end
    local label=tostring(a.name or '')
    if not (label:find('Nature.s Call') or label:find('simulated')) then return end
    local entry=table.remove(pending,1)
    while entry and (not entry.item or not itemIn(a.b:getInventory(),entry.item)) do
        entry=table.remove(pending,1)
    end
    if not entry then return end
    -- Prefer the original supply cabinet; only return to a reachable container.
    if not entry.square or not sameBuilding(a.b:getCurrentSquare(),entry.square) then return end
    if not claim(a.b) then return end
    local target={item=entry.item,source=entry.source,square=entry.square,
                  stand=bestStand(getCell(),entry.square,a.b),kind='return'}
    if not target.stand then
        local S=TDDUPCompanionCore and TDDUPCompanionCore.state
        if S and S.householdTaskName==OWNER then
            S.householdTaskActive=false;S.householdTaskName=nil;S.householdTaskNpc=nil
        end
        return
    end
    local r={p=a.a,b=a.b,target=target,started=now(),prevX=a.b:getX(),prevY=a.b:getY(),returning=true}
    R.active=r
    if not moveTo(r) then R.abort('cannot return item');return end
    C.trace('SUPPLY RETURN START: unused item to original cabinet')
end
if Events and Events.OnTick then Events.OnTick.Add(function()
    R.tick=(R.tick or 0)+1
    if R.tick%10~=0 then return end
    local a=R.active
    if not a then return end
    local ok,err=pcall(function()
        if not a.b or a.b:isDead() or not C.isLiveSpouse(a.b) or not C.stationaryMode(a.b) then
            R.abort('spouse unavailable/order changed');return
        end
        local S=TDDUPCompanionCore and TDDUPCompanionCore.state
        if not S or S.householdTaskNpc~=a.b or S.householdTaskName~=OWNER then R.abort('lost task ownership');return end
        if now()-a.started>(tonumber(C.Config.CareSupplyMaxPathMs) or 18000) then R.abort('supply route timed out');return end
        local b=a.b
        if a.stage=='walking' then
            if nearby(b,a.target.stand,0.65) then
                a.stage='settling';a.stillSince=0;a.prevX=b:getX();a.prevY=b:getY()
                local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
                if P and P.clearAIControls then pcall(P.clearAIControls,b) end
                if b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
            end
            return
        end
        if a.stage~='settling' then return end
        if not nearby(b,a.target.stand,0.85) then R.abort('supply approach drift');return end
        local movement=(b:getX()-a.prevX)^2+(b:getY()-a.prevY)^2
        if C.call(b,'isPlayerMoving')==true or movement>0.025*0.025 then
            a.stillSince=0;a.prevX=b:getX();a.prevY=b:getY();return
        end
        if a.stillSince==0 then a.stillSince=now();return end
        if now()-a.stillSince<(tonumber(C.Config.CareSupplySettleMs) or 850) then return end
        if not nearby(b,a.target.square,1.75) then R.abort('cabinet out of reach');return end
        local source,dest=a.returning and b:getInventory() or a.target.source,
            a.returning and a.target.source or b:getInventory()
        local result=transfer(a.target.item,source,dest)
        R.active=nil;release(a)
        pcall(function() b:setBlockMovement(false) end)
        if not result then
            if C.CareCycle then C.CareCycle.abort('container transfer rejected') end
            C.warn('SUPPLY TRANSFER REJECTED')
            return
        end
        if a.returning then
            C.trace('SUPPLY RETURN COMPLETE')
            if C.stationaryMode(b) then pcall(function() b:setBlockMovement(true) end) end
            if R.borrowed[b] and #R.borrowed[b]>0 then
                R.afterNativeStop({a=a.p,b=b,name='TABAS: simulated return'},'returned',false)
            elseif C.CareCycle then C.CareCycle.finish('supplies returned') end
        else
            R.borrowed[b]=R.borrowed[b] or {}
            table.insert(R.borrowed[b],{item=a.target.item,source=a.target.source,square=a.target.square})
            C.trace('SUPPLY FETCH COMPLETE: '..tostring(a.target.kind))
            if type(a.resume)=='function' then
                local good,started,why=pcall(a.resume)
                if not good or started~=true then
                    if C.CareCycle then C.CareCycle.abort('post-fetch action rejected: '..tostring(why or started)) end
                    C.warn('POST-FETCH ACTION REJECTED: '..tostring(why or started))
                end
            end
        end
    end)
    if not ok then R.abort('exception: '..tostring(err)) end
end) end
