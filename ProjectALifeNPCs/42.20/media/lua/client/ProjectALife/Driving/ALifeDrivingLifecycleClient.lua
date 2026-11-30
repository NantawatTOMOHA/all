require "ProjectALife/Driving/ALifeDrivingLifecycle"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingFleet"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local L=ProjectALife.DrivingLifecycle
local C=ProjectALife.DrivingDemoClient
local D=ProjectALife.DrivingDemo
local F=ProjectALife.DrivingFleet
C.sleeping={}

function L.clientRestore(id,record,args)
    local binding=C.bindings[id]
    local car=getVehicleById(id)
    if not binding or binding.revision~=record.revision or not L.loaded(car) then return L.clearPreparation(record) end
    local function waiting(reason)
        binding.status=reason
        record.restoreReason=reason
        return L.clearPreparation(record)
    end
    if args.previousRevision~=binding.revision or args.previousToken~=record.token then return L.clearPreparation(record) end
    L.applyIntent(record.session,args)
    if args.resume~=nil then record.resume=args.resume==true and not record.session.stopRequested end
    local route,routeReason=ProjectALife.DrivingRoute.transfer(args.route)
    if not route then return waiting("Cannot restore "..routeReason) end
    local distributed=record.distributedCrew==true and binding.distributedCrew==true
    if distributed and (binding.crewOperation~=args.token or record.offerToken~=args.token) then return L.clearPreparation(record) end
    if type(args.crew)~="table" or #args.crew<1 or #args.crew>16 then return L.clearPreparation(record) end
    L.cleanOldSeats(record,args.crew)
    local seen={}
    for _,spec in ipairs(args.crew) do
        if seen[spec.uid] or (not record.boarding or spec.boarded==true) and record.seats[spec.uid]~=spec.seat
                or record.boarding and spec.boarded~=true and record.seats[spec.uid]~=nil then return L.clearPreparation(record) end
        seen[spec.uid]=true
        local npc=D.findNpc(spec.uid,spec.generation)
        if not L.matches(npc,spec.uid,spec.generation) or npc:isDead() then return waiting("Waiting for the restored crew bodies to synchronize.") end
        if isClient() and not distributed and not ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0)) then return waiting("Waiting for NPC ownership to transfer to this client.") end
        if Seats.vehicle(npc) and Seats.vehicle(npc)~=car or car:getCharacter(spec.seat) and car:getCharacter(spec.seat)~=npc then
            return waiting("Waiting for the reserved crew seats to synchronize.")
        end
    end
    for uid in pairs(record.seats) do if not seen[uid] then return L.clearPreparation(record) end end
    if not car:isLocalPhysicSim() or isClient() and car:getNetPlayerId()~=getSpecificPlayer(0):getOnlineID() then
        if type(car.setPhysicsActive)=="function" then pcall(car.setPhysicsActive,car,true) end
        return waiting("Waiting for vehicle physics authority to transfer to this client.")
    end
    if record.preparing and record.preparing.vehicle~=car then L.clearPreparation(record) end
    local driver=args.crew[1]
    record.preparing=record.preparing or {vehicle=car,npc=D.findNpc(driver.uid,driver.generation),
        uid=driver.uid,generation=driver.generation,token=args.token,distributedCrew=distributed}
    if not ProjectALife.DrivingBoarding.prepare(record.preparing,getTimestampMs()) then
        local detail=record.preparing.brakeReleaseState
        record.restoreReason=type(detail)=="string" and detail~="" and ("Preparing the car: "..detail)
            or "Preparing the car for crew reconnection."
        record.pollAt=getTimestampMs()+50
        return false
    end
    local brakeReleaseState=record.preparing.brakeReleaseState
    local savedBrake=record.preparing.originalBrakeForce
    local brakeGuardIdentity=record.preparing.brakeGuardIdentity
    local s,reason=L.create(C,record.session,car,args.crew,args.token,route,record.boarding)
    if not s then return waiting(reason or "Waiting for crew seat restoration.") end
    record.preparing=nil
    s.boardPrepared=true
    s.brakeReleaseState=brakeReleaseState
    s.brakeGuardIdentity=brakeGuardIdentity
    if savedBrake~=nil then s.originalBrakeForce=savedBrake end
    s.handoffAssigned=record.handoff==true
    s.handoffOfferAt=record.offerAt
    L.forget(record.session)
    s.reloadCrew=args.crew
    C.sleeping[id]=nil
    if isClient() then C.send("crewRestored",{vehicleId=id,token=s.token,trip=0}) end
    if ProjectALife.DrivingPanel then ProjectALife.DrivingPanel.bind(s) end
    C.message("Crew bodies ready; waiting for server confirmation before resuming.",id)
    s.reloadResume=record.resume
    if isClient() then s.reloadWaiting=true else L.connected(s,binding) end
    return true
end

function L.clientMessage(command,args)
    if command~="sleepCrew" and command~="restoreCrew" and command~="crewGeneration" and command~="crewConnected" then return false end
    local id=args.vehicleId
    local s=C.sessions[id]
    if command=="crewConnected" then
        local binding=C.bindings[id]
        local revision=binding and binding.revision+(s and s.reloadCrew and 1 or 0)
        if s and s.token==args.token and revision==args.revision and L.currentCrew(s) then
            if s.reloadWaiting then L.applyIntent(s,args) end
            L.connected(s,binding)
        end
    elseif command=="sleepCrew" then
        if s and s.token==args.token and (s.trip or 0)==args.trip then L.suspend(C,s,false) end
    elseif command=="crewGeneration" then
        local binding=C.bindings[id]
        if binding and not s and not C.sleeping[id] and binding.revision==args.previousRevision then L.revise(binding,args.crew) end
    elseif s and s.token==args.token then
        if s.reloadWaiting then L.applyIntent(s,args) end
        C.send("crewRestored",{vehicleId=id,token=s.token,trip=0})
    else
        local record=C.sleeping[id]
        if record and record.token==args.previousToken then record.offer=args end
    end
    return true
end

function L.connected(s,binding)
    if s.reloadCrew then L.revise(binding,s.reloadCrew) s.reloadCrew=nil end
    binding.retainCrew=s.retainCrew==true
    s.reloadWaiting=nil
    s.alive,s.heartbeat=getTimestampMs(),getTimestampMs()
    if s.reloadResume and L.canResume(s) and (#s.route>0 or s.attackDrive) then
        s.resumeAfterHandoff=true
        C.departures[s.vehicle:getId()]={revision=binding.revision,options={route=s.route,speedKmh=s.speedKmh,attack=s.attackDrive}}
    end
    s.reloadResume=nil
    C.message("Crew confirmed; driving control reconnected.",s.vehicle:getId())
end

function L.clientTick()
    local now=getTimestampMs()
    for id,s in pairs(C.sessions) do
        if s.reloadWaiting and now>=(s.reloadAckAt or 0) then
            s.reloadAckAt=now+500
            C.send("crewRestored",{vehicleId=id,token=s.token,trip=0})
        end
    end
    for id,record in pairs(C.sleeping) do
        local binding=C.bindings[id]
        if not binding or binding.revision~=record.revision then L.cancel(C,id)
        elseif now>=(record.pollAt or 0) then
            record.pollAt=now+500
            local car=getVehicleById(id)
            local player=getSpecificPlayer(0)
            if L.loaded(car) and player and D.distance(player,car)<=100 then
                if isClient() then
                    if not record.handoff then C.send("crewWake",{vehicleId=id,token=record.token,trip=record.session.trip or 0}) end
                    if record.offer and (not record.handoff or now-(record.offerAt or 0)<=6000) then L.clientRestore(id,record,record.offer) end
                else
                    local crew,reason=L.resolve(record,binding,car,player)
                    binding.status=reason or binding.status
                    if crew then
                        local args={previousToken=record.token,previousRevision=record.revision,crew=crew,
                            token=L.operation("driving-crew",id,now),route=record.session.route}
                        L.clientRestore(id,record,args)
                    else L.clearPreparation(record) end
                end
            else L.clearPreparation(record) end
        end
    end
end
