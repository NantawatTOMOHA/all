ProjectALife=ProjectALife or {}
local Hands=require "ProjectALife/Driving/ALifeDrivingHands"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local P={}
ProjectALife.DrivingProtection=P

function P.seated(member)
    local npc=member and member.npc
    local L=ProjectALife.DrivingLifecycle
    if not npc or npc:isDead() or not L or not L.identity(npc,member.uid,member.generation)
            or not L.loaded(member.vehicle) then return false end
    local car,seat=member.vehicle,member.seat or 0
    if ProjectALife.DrivingBrakeRelease and ProjectALife.DrivingBrakeRelease.holding(car,npc) then return true end
    if Seats.vehicle(npc)==car and car:getCharacter(seat)==npc then return true end
    return member.observer==true and member.boarded==true and not npc:getVehicle()
        and car:isSeatInstalled(seat) and not car:getCharacter(seat)
end

function P.sync(member)
    local health=ProjectALife.CarCombatHealth
    if health and health.settle then health.settle(member.npc) end
    if Seats.records[member.npc] and not Seats.record(member.npc) then return false end
    Seats.ensure(member)
    if not P.seated(member) then return false end
    local npc,car,seat=member.npc,member.vehicle,member.seat or 0
    Seats.retain(car,npc,seat)
    local record=Seats.record(npc)
    Hands.stow(npc)
    if type(npc.setVehicle4TestCollision)=="function" then npc:setVehicle4TestCollision(nil) end
    npc:setCollidable(false)
    if (record or member.observer) and not npc:getVehicle() then
        car:playPassengerAnim(seat,"idle",npc)
        car:setCharacterPosition(npc,seat,"inside")
        local pose=record or member
        P.positionObserver(pose)
        local x,y=npc:getX(),npc:getY()
        if type(npc.setNextX)=="function" then npc:setNextX(x) npc:setNextY(y) end
        if type(npc.setLastX)=="function" then npc:setLastX(x) npc:setLastY(y) end
        if type(npc.setCurrent)=="function" then
            local square=getCell():getGridSquare(math.floor(x),math.floor(y),pose.visualFloor or math.floor(npc:getZ()))
            if square then npc:setCurrent(square) end
        end
        npc:setVariable("ALifeDrivingSeated",true)
    end
    return true
end

P.seatLift=0.2

function P.seatHeight(member)
    local npc,car=member.npc,member.vehicle
    local ex=ProjectALife.Experiments
    if ex and type(ex.enabled)=="function" and not ex.enabled("npc_seat_pose_fix") then return end
    local floor=math.floor(car:getZ())
    member.visualFloor=member.visualFloor or floor
    local least=floor+P.seatLift
    if npc:getZ()<least then
        member.seatLifts=(member.seatLifts or 0)+1
        npc:setZ(least)
        if type(npc.setLastZ)=="function" then npc:setLastZ(least) end
    end
    if type(npc.setFallTime)=="function" then npc:setFallTime(0) end
end

function P.positionObserver(member)
    P.placeObserver(member)
    P.seatHeight(member)
end

function P.placeObserver(member)
    local npc,car=member.npc,member.vehicle
    if type(car.getPassengerPosition)~="function" or type(car.getScript)~="function" then return end
    local position=car:getPassengerPosition(member.seat or 0,"inside")
    local script=car:getScript()
    local model=script and script:getModel()
    if not position or not model then return end
    local offset,base=position:getOffset(),model:getOffset()
    local origin=member.visualOrigin or Vector3f.new()
    local point=member.visualPoint or Vector3f.new()
    member.visualOrigin,member.visualPoint=origin,point
    car:getWorldPos(0,0,0,origin)
    car:getWorldPos(base:x()+offset:x(),base:y()+offset:y(),base:z()+offset:z(),point)
    local z=car:getZ()+origin:z()+(point:z()-origin:z()+1.5*0.48-0.7)/2.44949
    member.visualFloor=math.floor(car:getZ())
    local x,y=car:getX()+point:x()-origin:x(),car:getY()+point:y()-origin:y()
    if (npc:getX()-x)^2+(npc:getY()-y)^2>9 then member.positionCorrections=(member.positionCorrections or 0)+1 end
    if ProjectALife.BlackBox and ProjectALife.BlackBox.noteWrite then
        pcall(ProjectALife.BlackBox.noteWrite,npc,"DrivingProtection.positionObserver",x,y,z)
    end
    npc:setX(x) npc:setY(y) npc:setZ(z)
    if type(npc.setLastZ)=="function" then npc:setLastZ(z) end
    if type(npc.setFallTime)=="function" then npc:setFallTime(0) end
    if type(npc.setLastFallSpeed)=="function" then npc:setLastFallSpeed(0) end
end

function P.clearObserver(member)
    if member.visualFloor==nil then return end
    local npc=member.npc
    if ProjectALife.DrivingLifecycle.identity(npc,member.uid,member.generation) and not npc:getVehicle() then
        if ProjectALife.BlackBox and ProjectALife.BlackBox.noteWrite then
            pcall(ProjectALife.BlackBox.noteWrite,npc,"DrivingProtection.clearObserver",npc:getX(),npc:getY(),member.visualFloor)
        end
        npc:setZ(member.visualFloor)
        if type(npc.setLastZ)=="function" then npc:setLastZ(member.visualFloor) end
    end
    member.visualFloor,member.visualOrigin,member.visualPoint=nil,nil,nil
end

function P.release(member)
    local npc,car=member and member.npc,member and member.vehicle
    local L=ProjectALife.DrivingLifecycle
    if not npc or not car or not L.identity(npc,member.uid,member.generation) then return false end
    if Seats.vehicle(npc) and Seats.vehicle(npc)~=car then return false end
    local health=ProjectALife.CarCombatHealth
    if health and health.cancel then health.cancel(npc) end
    local seat=member.seat or 0
    local attached=Seats.vehicle(npc)==car or car:getCharacter(seat)==npc
    if attached then
        Seats.exit(car,npc)
        if car:getCharacter(seat)==npc then car:clearPassenger(seat) end
        if npc:getVehicle()==car then
            npc:setVehicle(nil)
            pcall(car.setCharacterPosition,car,npc,seat,"outside")
        end
    end
    Seats.forget(npc,car)
    P.clearObserver(member)
    ProjectALife.DrivingEntry.clear(npc)
    npc:setCollidable(true)
    member.boarded,member.observer,member.held=false,false,nil
    return true
end

function P.cover(actor,zombie)
    local breach=ProjectALife.CarBreach
    if breach~=nil and breach.on() then return breach.cover(actor,zombie) end
    local D=ProjectALife.DrivingDemo
    local member=D and D.member(actor) or Seats.record(actor)
    if not member or member.npc~=actor then return end
    local data=actor:getModData()
    if data.ProjectALifeUID~=member.uid or data.ProjectALifeGeneration~=member.generation then return end
    local v,seat=member.vehicle,member.seat or 0
    local preparing=ProjectALife.DrivingBrakeRelease and ProjectALife.DrivingBrakeRelease.holding(v,actor)
    local carried=Seats.record(actor)
    if not preparing and not (carried and carried.vehicle==v) and not (member.observer and member.boarded)
            and (actor:getVehicle()~=v or v:getCharacter(seat)~=actor) then return end
    local ok,covered,reason=pcall(function()
        local area=v:getPassengerArea(seat)
        if not area or not zombie or not v:isInArea(area,zombie) then return true,"outside passenger opening" end
        local part=v:getPassengerDoor(seat)
        local door=part and part:getDoor()
        if not door then return true,"enclosed passenger seat" end
        if not part:getInventoryItem() or door:isOpen() then return false end
        local window=part:findWindow()
        if window then return window:isHittable(),"closed passenger window" end
        return true,"closed passenger door"
    end)
    if not ok then return true,"passenger protection could not be verified",member end
    return covered,reason,member
end

function P.install()
    local breach=ProjectALife.CarBreach
    if breach~=nil then breach.install() end
    local h=ProjectALife.HordeRelations
    if not h then return end
    if type(h.mouthOpen)=="function" and not P.originalMouth then
        P.originalMouth=h.mouthOpen
        h.mouthOpen=function(zombie,actor,...)
            local reaches=P.originalMouth(zombie,actor,...)
            if not reaches then return reaches end
            local covered,reason,member=P.cover(actor,zombie)
            if covered then
                if member and (reason=="closed passenger window" or reason=="closed passenger door") then
                    member.vehicleThreatAt,member.vehicleThreatZombie=getTimestampMs(),zombie
                end
                return false
            end
            return reaches
        end
    end
    if type(h.applyBiteDamage)=="function" and not P.originalBite then
        P.originalBite=h.applyBiteDamage
        h.applyBiteDamage=function(actor,zombie,...)
            local covered,reason,member=P.cover(actor,zombie)
            if covered then
                member.blockedBites=(member.blockedBites or 0)+1
                local now=getTimestampMs()
                if now>=(member.biteNoticeAt or 0) then
                    member.biteNoticeAt=now+5000
                    ProjectALife.DrivingLog.add("Car "..member.vehicle:getId().." protected seated NPC "..member.uid..": "..reason..".")
                end
                return false,"vehicle_passenger_protected"
            end
            return P.originalBite(actor,zombie,...)
        end
    end
end

function P.describe(s)
    local n=s.npc
    local data=n:getModData()
    local read=ProjectALife.DrivingProbe.read
    local native=read(n,"getOwnerPlayer")
    local simulation=ProjectALife.ShellSimulation
    local registry=ProjectALife.ActorRegistry
    local record=registry and registry.read and registry.read(s.uid)
    return string.format("Crew loss uid=%s generation=%s dead=%s vehicleMatch=%s seatMatch=%s health=%s trueHealth=%s infectionTurnAtHours=%s infectedBy=%s lastWound=%s lifecycle=%s blockedBites=%s observer=%s boarded=%s nativeOwner=%s controller=%s distributed=%s",
        tostring(s.uid),tostring(data.ProjectALifeGeneration),tostring(n:isDead()),tostring(n:getVehicle()==s.vehicle),
        tostring(s.vehicle:getCharacter(s.seat or 0)==n),tostring(n.getHealth and n:getHealth()),
        tostring(simulation and simulation.trueHealth and simulation.trueHealth(n)),tostring(data.ProjectALifeTurnAtHours),
        tostring(data.ProjectALifeInfectedBy),tostring(data.ProjectALifeLastWound),
        tostring(record and record.lifecycle),tostring(s.blockedBites or 0),tostring(s.observer==true),tostring(s.boarded==true),
        tostring(native and read(native,"getOnlineID") or -1),tostring(s.player and read(s.player,"getOnlineID") or -1),tostring(s.distributedCrew==true))
end

return P
