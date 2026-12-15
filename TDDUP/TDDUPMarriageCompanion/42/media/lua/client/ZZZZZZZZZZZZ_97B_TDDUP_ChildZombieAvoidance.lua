-- HF67G3L.1 Child Zombie Avoidance
-- Child never fights. Close zombies pre-empt M5.1/household actions.
-- Escape uses running ISPathFindAction to a safer same-floor square.
-- No teleport, coordinate writes, attack, shove or animation ownership.

pcall(require, "Vehicles/TimedActions/ISPathFindAction")

TDDUPChildSafety = TDDUPChildSafety or {}
local C = TDDUPChildSafety

C.VERSION = "0.2-hf67g3l7-ignore-corpse-grapple-proxy"
C.detectRadius = 8.0
C.replanThreatRadius = 5.0
C.destinationRadii = { 6,5,4,7 }
C.clearGraceTicks = 120
C.replanTicks = 30
C.scanStride = 6
C.tick = tonumber(C.tick) or 0
C.active = C.active == true
C.lastThreatTick = tonumber(C.lastThreatTick) or -99999
C.lastPlanTick = tonumber(C.lastPlanTick) or -99999
C.lastDestination = C.lastDestination or nil
C.lastReason = C.lastReason or "idle"
C.lastThreatDistance = C.lastThreatDistance or nil

local function safe(label,fn,fallback)
    local ok,a,b,c=pcall(fn)
    if ok then
        if a==nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUPChildSafety] "..tostring(label)
        .." failed: "..tostring(a))
    return fallback
end

local function num(value,fallback)
    if value==nil then return fallback end
    if type(value)=="number" then return value end
    local okText,text=pcall(tostring,value)
    if not okText or text==nil then return fallback end
    local okNum,n=pcall(tonumber,text)
    if okNum and n~=nil then return n end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe("getModData",function() return actor:getModData() end,nil)
end

local function resolveChild()
    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.ResolveChild)=="function" then
        local a=select(1,TDDUPChildLocomotion.ResolveChild())
        if a then return a end
    end
    if TDDUPMorph and type(TDDUPMorph.GetLastActor)=="function" then
        return safe("GetLastActor",function() return TDDUPMorph.GetLastActor() end,nil)
    end
    return nil
end

local function resolveSpouse()
    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.ResolveSpouse)=="function" then
        return select(1,TDDUPChildLocomotion.ResolveSpouse())
    end
    return nil
end

local function resolvePlayer()
    if getSpecificPlayer then
        return safe("player0",function() return getSpecificPlayer(0) end,nil)
    end
    return getPlayer and safe("getPlayer",getPlayer,nil) or nil
end

local function pos(actor)
    if not actor then return nil,nil,nil end
    local x=num(actor.getX and safe("getX",function() return actor:getX() end,nil) or nil,nil)
    local y=num(actor.getY and safe("getY",function() return actor:getY() end,nil) or nil,nil)
    local z=num(actor.getZ and safe("getZ",function() return actor:getZ() end,0) or 0,0)
    return x,y,z
end

local function distXY(ax,ay,bx,by)
    if not ax or not ay or not bx or not by then return 999999 end
    local dx,dy=ax-bx,ay-by
    return math.sqrt(dx*dx+dy*dy)
end

local function corePrivate()
    return TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
end

local function validZombie(z)
    if not z then return false end
    if z.isReanimatedForGrappleOnly
        and safe("isReanimatedForGrappleOnly", function()
            return z:isReanimatedForGrappleOnly()
        end, false) == true then
        return false
    end

    if z.isDead and safe("z.isDead",function() return z:isDead() end,false)==true then
        return false
    end
    if z.getHealth then
        local h=num(safe("z.getHealth",function() return z:getHealth() end,nil),nil)
        if h~=nil and h<=0 then return false end
    end

    local P=corePrivate()
    if P and type(P.zombieIsValid)=="function" then
        return P.zombieIsValid(z)==true
    end
    return true
end

local function zombieList()
    local P=corePrivate()
    if P and type(P.getZombieListSafe)=="function" then
        return P.getZombieListSafe()
    end
    local c=getCell and safe("getCell",getCell,nil) or nil
    return c and c.getZombieList
        and safe("getZombieList",function() return c:getZombieList() end,nil)
        or nil
end

local function listSize(list)
    local P=corePrivate()
    if P and type(P.listSizeSafe)=="function" then return P.listSizeSafe(list) end
    if not list then return 0 end
    return num(list.size and safe("list.size",function() return list:size() end,0) or 0,0)
end

local function listGet(list,i)
    local P=corePrivate()
    if P and type(P.listGetSafe)=="function" then return P.listGetSafe(list,i) end
    return list and list.get and safe("list.get",function() return list:get(i) end,nil) or nil
end

local function threatsAround(child,radius)
    local cx,cy,cz=pos(child)
    local out={}
    if not cx then return out end
    local perf = rawget(_G, "WolfBondPerf")
    local perfStarted = perf and perf.Begin and perf.Begin("scan.zombie.childSafety") or nil
    local list=zombieList()
    local size=math.min(listSize(list),160)
    if perf and perf.Units then perf.Units("scan.zombie.childSafety", size) end
    for i=0,size-1 do
        local z=listGet(list,i)
        if z and validZombie(z) then
            local zx,zy,zz=pos(z)
            if zx and math.abs(num(zz,999)-cz)<=0.1 then
                local d=distXY(cx,cy,zx,zy)
                if d<=radius then
                    out[#out+1]={actor=z,x=zx,y=zy,z=zz,d=d}
                end
            end
        end
    end
    table.sort(out,function(a,b) return a.d<b.d end)
    if perf and perf.Active then perf.Active("scan.zombie.childSafety.matches", #out) end
    if perf and perf.Finish then perf.Finish("scan.zombie.childSafety", perfStarted) end
    return out
end

local function cell()
    if getCell then
        local c=safe("getCell",getCell,nil)
        if c then return c end
    end
    return getWorld and getWorld() and getWorld():getCell() or nil
end

local function squareAt(x,y,z)
    local c=cell()
    if not c or not c.getGridSquare then return nil end
    return safe("getGridSquare",function()
        return c:getGridSquare(math.floor(x),math.floor(y),math.floor(z or 0))
    end,nil)
end

local function freeSquare(sq)
    if not sq then return false end
    if sq.isSolid and safe("isSolid",function() return sq:isSolid() end,false)==true then
        return false
    end
    if sq.isSolidTrans
        and safe("isSolidTrans",function() return sq:isSolidTrans() end,false)==true then
        return false
    end
    if sq.isFree then
        local free=safe("isFree",function() return sq:isFree(false) end,nil)
        if free~=nil then return free==true end
    end
    return true
end

local function squareBuilding(sq)
    if not sq or not sq.getBuilding then return nil end
    return safe("getBuilding",function() return sq:getBuilding() end,nil)
end

local function minThreatDistance(x,y,threats)
    local best=999999
    for _,t in ipairs(threats) do
        local d=distXY(x,y,t.x,t.y)
        if d<best then best=d end
    end
    return best
end

local function candidateScore(child,spouse,player,sq,threats)
    local x=num(sq:getX(),0)+0.5
    local y=num(sq:getY(),0)+0.5
    local threatDist=minThreatDistance(x,y,threats)
    local score=threatDist*20

    local sx,sy=pos(spouse)
    if sx then
        local ds=distXY(x,y,sx,sy)
        if ds>12 then score=score-(ds-12)*3.0 end
    end

    local px,py=pos(player)
    if px then
        local dp=distXY(x,y,px,py)
        if dp>14 then score=score-(dp-14)*1.5 end
    end

    local childSq=child.getSquare
        and safe("child.square",function() return child:getSquare() end,nil)
        or nil
    if childSq and squareBuilding(childSq)~=nil
        and squareBuilding(sq)==squareBuilding(childSq) then
        score=score+8
    end

    return score,threatDist
end

local ANGLES={
    {1,0},{0.9239,0.3827},{0.7071,0.7071},{0.3827,0.9239},
    {0,1},{-0.3827,0.9239},{-0.7071,0.7071},{-0.9239,0.3827},
    {-1,0},{-0.9239,-0.3827},{-0.7071,-0.7071},{-0.3827,-0.9239},
    {0,-1},{0.3827,-0.9239},{0.7071,-0.7071},{0.9239,-0.3827},
}

local function chooseDestination(child,spouse,player,threats)
    local cx,cy,cz=pos(child)
    if not cx then return nil,"child_position_missing" end
    if not threats[1] then return nil,"no_threat" end

    local currentThreat=minThreatDistance(cx,cy,threats)
    local best,bestScore,bestThreat=nil,-999999,currentThreat

    for _,radius in ipairs(C.destinationRadii) do
        for _,dir in ipairs(ANGLES) do
            local sq=squareAt(cx+dir[1]*radius,cy+dir[2]*radius,cz)
            if freeSquare(sq) then
                local score,threatDist=candidateScore(
                    child,spouse,player,sq,threats)
                local improvement=threatDist-currentThreat
                if (improvement>=1.25 or currentThreat<=3.0)
                    and threatDist>=3.5
                    and score>bestScore then
                    best=sq
                    bestScore=score
                    bestThreat=threatDist
                end
            end
        end
    end

    if not best then return nil,"no_safer_square" end
    return {
        square=best,
        x=num(best:getX(),cx)+0.5,
        y=num(best:getY(),cy)+0.5,
        z=num(best:getZ(),cz),
        threatDistance=bestThreat,
        score=bestScore,
    },"selected"
end

local function prepareChild(child)
    local block=rawget(_G,"TDDUPChildInputBlock")
    if type(block)=="function" then
        safe("inputBlock",function() return block(child,true) end,false)
    end
    if child.setNpc then safe("setNpc",function() child:setNpc(true) return true end,false) end
    if child.setBlockMovement then safe("blockMovement",function() child:setBlockMovement(false) return true end,false) end
    if child.setIgnoreMovement then safe("ignoreMovement",function() child:setIgnoreMovement(false) return true end,false) end
    if child.setNoClip then safe("noClip",function() child:setNoClip(false) return true end,false) end
    if child.setFollowingTarget then safe("followingTarget",function() child:setFollowingTarget(nil) return true end,false) end
    if child.setRunning then safe("running",function() child:setRunning(true) return true end,false) end
    if child.setSprinting then safe("sprinting",function() child:setSprinting(false) return true end,false) end
end

local function cancelHousehold()
    if TDDUPChildHousehold
        and TDDUPChildHousehold.state
        and TDDUPChildHousehold.state.active==true
        and type(TDDUPChildHousehold.CancelActivity)=="function" then
        safe("CancelActivity",function()
            return TDDUPChildHousehold.CancelActivity("zombie_evasion")
        end,false)
    end
end

local function takeOwnership(child,reason)
    cancelHousehold()

    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.SuspendForActivity)=="function" then
        safe("SuspendForActivity",function()
            return TDDUPChildLocomotion.SuspendForActivity("zombie_evasion")
        end,false)
    elseif ISTimedActionQueue and ISTimedActionQueue.clear then
        safe("queue.clear",function()
            ISTimedActionQueue.clear(child)
            return true
        end,false)
    end

    local data=md(child)
    if data then
        data.TDDUPChildActivityActive=true
        data.TDDUPChildActivityKind="zombie_avoidance"
        data.TDDUPChildSafetyEscapeActive=true
        data.TDDUPChildSafetyEscapeVersion=C.VERSION
        data.TDDUPChildSafetyEscapeReason=tostring(reason or "zombie")
    end
    prepareChild(child)
    C.active=true
end

local function queueEscape(child,dest,reason)
    if not child or not dest then return false,"missing_child_or_destination" end
    if not ISPathFindAction
        or type(ISPathFindAction.pathToLocationF)~="function"
        or not ISTimedActionQueue then
        return false,"ISPathFindAction_unavailable"
    end

    prepareChild(child)

    local ok,err=pcall(function()
        ISTimedActionQueue.clear(child)
        local action=ISPathFindAction:pathToLocationF(
            child,dest.x,dest.y,dest.z)
        if not action then error("pathToLocationF returned nil") end
        ISTimedActionQueue.add(action)
    end)
    if not ok then return false,tostring(err) end

    C.lastDestination=dest
    C.lastPlanTick=C.tick
    C.lastReason=tostring(reason or "escape_path")
    print("[TDDUPChildSafety] escape path queued"
        .." target="..tostring(math.floor(dest.x))..","
        ..tostring(math.floor(dest.y))..","..tostring(dest.z)
        .." projectedThreatDistance="
            ..tostring(math.floor(num(dest.threatDistance,0)*100)/100)
        .." teleport=false combat=false")
    return true,"queued"
end

local function release(child,reason)
    if ISTimedActionQueue and ISTimedActionQueue.clear then
        safe("release.queue.clear",function()
            ISTimedActionQueue.clear(child)
            return true
        end,false)
    end
    if child and child.setRunning then
        safe("release.running",function() child:setRunning(false) return true end,false)
    end

    local data=md(child)
    if data then
        data.TDDUPChildSafetyEscapeActive=nil
        data.TDDUPChildSafetyEscapeReason=nil
        if tostring(data.TDDUPChildActivityKind or "")=="zombie_avoidance" then
            data.TDDUPChildActivityActive=false
            data.TDDUPChildActivityKind=nil
        end
    end

    C.active=false
    C.lastDestination=nil
    C.lastReason=tostring(reason or "all_clear")

    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.ResumeAfterActivity)=="function" then
        safe("ResumeAfterActivity",function()
            return TDDUPChildLocomotion.ResumeAfterActivity(
                "zombie_evasion_all_clear")
        end,false)
    end

    print("[TDDUPChildSafety] all-clear; previous Follow/Stay command resumes"
        .." reason="..tostring(reason or "all_clear"))
end

local function childInVehicle(child)
    if not child then return false end
    if child.isInVehicle then
        local inVehicle=safe("child.isInVehicle",function()
            return child:isInVehicle()==true
        end,false)
        if inVehicle==true then return true end
    end
    local v=safe("child.getVehicle",function()
        if child.getVehicle then return child:getVehicle() end
        return nil
    end,nil)
    return v~=nil
end

local function clearSafetyForVehicle(child)
    if ISTimedActionQueue and ISTimedActionQueue.clear then
        safe("vehicle.queue.clear",function()
            ISTimedActionQueue.clear(child)
            return true
        end,false)
    end

    local data=md(child)
    if data then
        data.TDDUPChildSafetyEscapeActive=nil
        data.TDDUPChildSafetyEscapeReason=nil
        if tostring(data.TDDUPChildActivityKind or "")=="zombie_avoidance" then
            data.TDDUPChildActivityActive=false
            data.TDDUPChildActivityKind=nil
        end
    end

    C.active=false
    C.lastDestination=nil
    C.lastReason="vehicle_passenger"
end

local function pulse()
    local child=resolveChild()
    if not child then return false,"child_missing" end

    -- Vehicle occupancy owns the child completely.  Never queue a ground escape
    -- path while Noah is seated; M0.20 repeatedly did this every six ticks.
    if childInVehicle(child) then
        if C.active==true then clearSafetyForVehicle(child) end
        C.lastReason="vehicle_passenger"
        return true,"vehicle_passenger"
    end

    local threats=threatsAround(child,C.detectRadius)
    local nearest=threats[1]

    if nearest then
        C.lastThreatTick=C.tick
        C.lastThreatDistance=nearest.d

        if C.active~=true then takeOwnership(child,"nearby_zombie") end

        local mustReplan=
            C.lastDestination==nil
            or (C.tick-C.lastPlanTick)>=C.replanTicks
            or nearest.d<=C.replanThreatRadius

        if mustReplan then
            local dest,why=chooseDestination(
                child,resolveSpouse(),resolvePlayer(),threats)

            if dest then
                return queueEscape(child,dest,
                    "threat_distance="..tostring(nearest.d))
            end

            prepareChild(child)
            C.lastReason="hold_no_safe_destination:"..tostring(why)
            return true,C.lastReason
        end
        return true,"escape_active"
    end

    if C.active==true then
        local elapsed=C.tick-C.lastThreatTick
        if elapsed<C.clearGraceTicks then
            C.lastReason="all_clear_grace"
            return true,"all_clear_grace"
        end
        release(child,"all_clear")
        return false,"released"
    end

    return false,"safe"
end

function C.Status()
    local child=resolveChild()
    local threats=child and threatsAround(child,C.detectRadius) or {}
    local nearest=threats[1]
    local data=md(child)

    print("[TDDUPChildSafety] STATUS"
        .." version="..C.VERSION
        .." child="..tostring(child)
        .." active="..tostring(C.active)
        .." mdActive="..tostring(data and data.TDDUPChildSafetyEscapeActive==true)
        .." threats="..tostring(#threats)
        .." nearest="..tostring(nearest and nearest.d or "nil")
        .." destination="
            ..tostring(C.lastDestination and math.floor(C.lastDestination.x) or "nil")
            ..","
            ..tostring(C.lastDestination and math.floor(C.lastDestination.y) or "nil")
        .." reason="..tostring(C.lastReason)
        .." combat=false"
        .." teleport=false"
        .." pathOwner=ISPathFindAction")
    return child,threats
end

function TDDUP_ChildSafety_Status()
    return C.Status()
end

local function tick()
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("childSafety.OnTick.invoke", 1) end
    C.tick=C.tick+1
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end
    if C.tick%C.scanStride~=0 then return end
    if perf and perf.Active then perf.Active("childSafety.pulse", 1) end
    local perfStarted = perf and perf.Begin and perf.Begin("childSafety.pulseTime") or nil
    pulse()
    if perf and perf.Finish then perf.Finish("childSafety.pulseTime", perfStarted) end
end

if Events and Events.OnTick then Events.OnTick.Add(tick) end

print("[TDDUPChildSafety] loaded "..C.VERSION
    .." detectRadius="..tostring(C.detectRadius)
    .." childCombat=false"
    .." run=true"
    .." avoid=true"
    .." M5Arbitration=true"
    .." vehiclePassengerGuard=true"
    .." teleport=false"
    .." corpseGrappleProxyIgnored=true"
    .." animationOwnership=false")
