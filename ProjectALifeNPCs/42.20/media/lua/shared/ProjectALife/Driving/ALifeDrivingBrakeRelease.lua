require "ProjectALife/Core/ALifeSafeCall"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local R={active={}}
ProjectALife.DrivingBrakeRelease=R

function R.identity(r)
    local car=r.car
    return getVehicleById(car:getId())==car and ProjectALife.DrivingFleet.vehicleIdentity(car)==r.identity
end

function R.holding(car,npc)
    local r=R.active[car]
    return r and r.npc==npc and R.identity(r) and ProjectALife.DrivingLifecycle.identity(npc,r.uid,r.generation)
        and not npc:isDead() and ProjectALife.DrivingDemo.findNpc(r.uid,r.generation)==npc
        and Seats.vehicle(npc)==car and not car:getCharacter(0)
end

function R.authority(car)
    local player=getSpecificPlayer(0)
    return not isServer() and car:isLocalPhysicSim() and (not isClient() or player and car:getNetPlayerId()==player:getOnlineID())
end

function R.binding(car)
    local passengers=ProjectALife.DrivingPassengers
    local current=passengers and passengers.currentState and passengers.currentState(car:getId())
    local binding=ProjectALife.DrivingDemoClient.bindings[car:getId()]
    if current and (not binding or not binding.distributedCrew or binding.crewOperation==current.crewOperation) then return current end
    return binding
end

function R.current(r)
    if not R.identity(r) or not R.authority(r.car) then return false end
    if r.car:getCharacter(0) or r.session.token~=r.token then return false end
    if r.npc and not R.holding(r.car,r.npc) then return false end
    local b=R.binding(r.car)
    return not r.revision or b and b.revision==r.revision and b.crewOperation==r.operation
end

function R.finish(s,reason)
    local r=s.brakeRelease
    if not r then return false end
    local restored=false
    R.active[r.car],s.brakeRelease=nil,nil
    if R.identity(r) then
        local npc,b=r.npc,R.binding(r.car)
        local assigned=not r.revision
        for _,spec in ipairs(b and b.crew or {}) do
            if spec.uid==r.uid and spec.generation==r.generation and spec.seat==0
                    and spec.passengerPhase~="outside" and spec.passengerPhase~="walkaway" then assigned=true end
        end
        if npc and ProjectALife.DrivingLifecycle.identity(npc,r.uid,r.generation)
                and Seats.vehicle(npc)==r.car and r.car:getSeat(npc)<0 then
            if assigned and not npc:isDead() and ProjectALife.DrivingDemo.findNpc(r.uid,r.generation)==npc and not r.car:getCharacter(0) then
                if Seats.enter(r.car,0,npc,r.car) then r.car:setCharacterPosition(npc,0,"inside") end
            elseif not assigned or npc:isDead() then Seats.forget(npc,r.car) npc:setVehicle(nil) end
        end
        restored=not npc and not r.car:getCharacter(0) or npc and r.car:getCharacter(0)==npc and Seats.vehicle(npc)==r.car
    end
    if reason=="released" and restored and s.distributedCrew then
        s.brakeGuardIdentity=r.identity
        r.car:setBrakingForce(0)
    else
        if R.identity(r) and s.originalBrakeForce~=nil then r.car:setBrakingForce(s.originalBrakeForce) end
        s.originalBrakeForce,s.brakeGuardIdentity=nil,nil
    end
    s.brakeReleaseState=reason=="released" and not restored and "seat restoration refused" or reason
    return restored==true
end

function R.restore(s)
    local car=s.vehicle
    if s.originalBrakeForce~=nil and (not s.brakeGuardIdentity or getVehicleById(car:getId())==car
            and ProjectALife.DrivingFleet.vehicleIdentity(car)==s.brakeGuardIdentity) then
        car:setBrakingForce(s.originalBrakeForce)
    end
    s.originalBrakeForce,s.brakeGuardIdentity=nil,nil
end

function R.guard(s)
    if not s.brakeGuardIdentity then return end
    local car,npc=s.vehicle,s.npc
    local driver=car:getDriver()
    if getVehicleById(car:getId())~=car or ProjectALife.DrivingFleet.vehicleIdentity(car)~=s.brakeGuardIdentity
            or not R.authority(car) or s.sleeping or s.exitAt or s.parkedAt
            or driver and driver~=npc or not npc or npc:isDead()
            or not ProjectALife.DrivingLifecycle.identity(npc,s.uid,s.generation)
            or ProjectALife.DrivingDemo.findNpc(s.uid,s.generation)~=npc then
        R.restore(s)
        return
    end
    car:setBrakingForce(0)
end

function R.holdPosition(r)
    if not r.npc then return end
    r.npc:setZ(r.z)
    r.npc:setFallTime(0)
    r.npc:setLastFallSpeed(0)
end

function R.seatedDriver(car,s)
    local npc=s and s.npc
    return npc and not npc:isDead() and car:getCharacter(0)==npc and Seats.vehicle(npc)==car
        and ProjectALife.DrivingLifecycle.identity(npc,s.uid,s.generation)
end

function R.prepare(s,now)
    if s.boardPrepared then return true end
    local car=s.vehicle
    if getVehicleById(car:getId())~=car then R.finish(s,"car changed") return false end
    if not R.authority(car) then R.finish(s,"authority changed") return false end
    local r=s.brakeRelease
    if r and not R.current(r) then R.finish(s,"preparation changed") return false end
    if not r then
        if R.active[car] then return false end
        if ProjectALife.DrivingDemo.speed(car)>0.15 then s.brakeReleaseState="waiting for stop" return false end
        local npc=car:getDriver()
        if npc and (npc~=s.npc or not ProjectALife.DrivingLifecycle.identity(npc,s.uid,s.generation)
                or not instanceof(npc,"IsoZombie") or npc:isDead() or Seats.vehicle(npc)~=car
                or ProjectALife.DrivingDemo.findNpc(s.uid,s.generation)~=npc or not car:isSeatInstalled(0)) then
            s.brakeReleaseState="driver changed" return false
        end
        local b=R.binding(car)
        r={session=s,car=car,npc=npc,z=npc and npc:getZ(),uid=s.uid,generation=s.generation,token=s.token,at=now,ticks=0,
            identity=ProjectALife.DrivingFleet.vehicleIdentity(car),revision=b and b.revision,operation=b and b.crewOperation}
        s.originalBrakeForce=s.originalBrakeForce or car:getBrakingForce()
        R.active[car],s.brakeRelease=r,r
        car:setBrakingForce(0)
        car:setBraking(false)
        car:setPhysicsActive(true)
        R.holdPosition(r)
        if npc and not car:clearPassenger(0) then R.finish(s,"seat preparation refused") return false end
        s.releaseAt,s.brakeReleaseState=now,"draining native parking brake"
        return false
    end
    car:setBrakingForce(0)
    if now-r.at<150 or r.ticks<2 then return false end
    if not R.finish(s,"released") then return false end
    s.boardPrepared=true
    return true
end

function R.tick()
    local now=getTimestampMs()
    for _,r in pairs(R.active) do
        r.ticks=r.ticks+1
        if not R.current(r) or now-r.at>1500 then R.finish(r.session,"preparation cancelled")
        else R.holdPosition(r) end
    end
end

Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:R.tick", R.tick) or R.tick)
return R
