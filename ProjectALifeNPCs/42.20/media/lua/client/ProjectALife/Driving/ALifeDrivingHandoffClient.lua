require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingLifecycle"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
local T=require "ProjectALife/Driving/ALifeDrivingTerrainHandoff"
local H=ProjectALife.DrivingHandoff
local M=ProjectALife.DrivingMultiplayer
local D=ProjectALife.DrivingDemo
local L=ProjectALife.DrivingLifecycle
local C=ProjectALife.DrivingDemoClient

function H.rejectOffer(args,reason)
    M.reject("takeover",args.vehicleId,reason,args.serial)
    sendClientCommand(getSpecificPlayer(0),"ALifeDrivingMP","offerRejected",{epoch=M.serverEpoch,
        vehicleId=args.vehicleId,vehicleIdentity=args.vehicleIdentity,revision=args.revision,
        token=args.token,serial=args.serial,reason=tostring(reason):sub(1,160)})
end

function H.drop(id,preserveSeats)
    local s=C.sessions[id]
    local record=C.sleeping[id]
    if s then D.restoreBrakes(s) H.clearSeats(s,preserveSeats) L.forget(s) end
    if record then
        L.clearPreparation(record) D.restoreBrakes(record.session)
        H.clearSeats(record.session,preserveSeats) L.forget(record.session)
    end
    C.sessions[id],C.sleeping[id],C.departures[id],C.pending[id]=nil,nil,nil,nil
    if C.active==s then C.active=nil end
    local panel=ProjectALife.DrivingPanel
    if panel and panel.session==s then panel.session=nil end
end

function H.takeover(args)
    if not M.accepted or args.epoch~=M.serverEpoch then return end
    local bindingState={vehicleId=args.vehicleId,controller=0,controllerName="",phase="seated",revision=args.revision,
        crew=args.bindingCrew,vehicleIdentity=args.vehicleIdentity,distributedCrew=args.distributedCrew,crewOperation=args.crewOperation}
    local crewState={vehicleId=args.vehicleId,controller=0,controllerName="",phase="seated",revision=args.revision,
        crew=args.crew,vehicleIdentity=args.vehicleIdentity,distributedCrew=args.distributedCrew,crewOperation=args.crewOperation}
    local crewValid,crewReason=M.validState(crewState)
    local bindingValid,bindingReason=M.validState(bindingState)
    if type(args.token)~="string" or #args.token>160
            or args.distributedCrew~=nil and type(args.distributedCrew)~="boolean"
            or args.attack~=nil and type(args.attack)~="boolean"
            or args.stopRequested~=nil and type(args.stopRequested)~="boolean"
            or args.retainCrew~=nil and type(args.retainCrew)~="boolean"
            or args.distributedCrew==true and args.crewOperation~=args.token
            or not H.validSerial(args.serial) or not H.validSerial(args.snapshotSerial)
            or type(args.previousToken)~="string" or type(args.crew)~="table" or #args.crew<1
            or not crewValid
            or not bindingValid or not H.validDetach(args.detaching,args.crew,args.bindingCrew)
            or args.detaching~=nil and (args.distributedCrew~=true or args.boarding~=true or args.resume==true) then
        M.reject("takeover",args.vehicleId,crewReason or bindingReason or "offer header or exit operation",args.serial)
        return
    end
    local id=args.vehicleId
    if args.snapshotSerial<(M.lastSerial or -1) then
        local state=M.remote[id]
        local player=getSpecificPlayer(0)
        if not state or not player or state.snapshotSerial~=M.lastSerial or state.phase~="unloaded"
                or type(args.vehicleIdentity)~="string" or state.vehicleIdentity~=args.vehicleIdentity
                or state.revision~=args.revision or state.controller~=player:getOnlineID()
                or (state.distributedCrew==true)~=(args.distributedCrew==true) or state.crewOperation~=args.crewOperation
                or state.offerToken~=args.token or state.offerSerial~=args.serial then return end
    end
    H.offers=H.offers or {}
    if args.serial<(H.offers[id] or -1) then return end
    H.offers[id]=args.serial
    local car=getVehicleById(id)
    if not L.loaded(car) then return end
    if args.vehicleIdentity and args.vehicleIdentity~=ProjectALife.DrivingFleet.vehicleIdentity(car) then return end
    local values,tuningReason=ProjectALife.DrivingTuning.validate(args.tuning)
    local route,routeReason=ProjectALife.DrivingRoute.transfer(args.route)
    if not values or not route then H.rejectOffer(args,routeReason or tuningReason) return end
    M.lastSerial=math.max(M.lastSerial or -1,args.snapshotSerial)
    M.receivedAt=getTimestampMs()
    local s=C.sessions[id]
    local binding=C.bindings[id]
    if binding and binding.revision>args.revision then return end
    if s and s.token==args.token then
        if s.reloadWaiting then
            if args.attack==true then C.carModes[id]="attack" end
            L.applyIntent(s,args)
        end
        s.handoffOfferAt=getTimestampMs()
        C.send("crewRestored",{vehicleId=id,token=s.token,trip=0})
        return
    end
    if args.attack==true then C.carModes[id]="attack" end
    local record=C.sleeping[id]
    if not record or record.offerToken~=args.token then
        H.drop(id,args.distributedCrew==true)
        M.remove(id,args.distributedCrew==true)
        C.bindings[id]={vehicleId=id,crew=args.bindingCrew,revision=args.revision,status="Reconnecting crew automatically...",
            distributedCrew=args.distributedCrew==true,crewOperation=args.crewOperation,retainCrew=args.retainCrew==true}
        if args.distributedCrew then ProjectALife.DrivingPassengers.accept(bindingState) end
        ProjectALife.DrivingFleet.rememberVehicle(C.bindings[id],car,args.vehicleIdentity)
        C.allowRiders[id]=args.allowRiders==true
        C.tunings[id]=values
        local old={vehicle=car,emptyCrew=true,riders={},player=getSpecificPlayer(0),token=args.previousToken,trip=0,
            route=route,tuning=values,speedKmh=values.speedKmh,cruiseSpeed=values.speedKmh/3.6,onWaypointReached=C.waypointReached,
            attackDrive=args.attack==true,boardingDepart=args.resume==true,modeToken=args.modeToken,systemArrival=args.systemArrival==true,distributedCrew=args.distributedCrew==true}
        old.stopRequested=args.stopRequested==true or nil
        old.retainCrew=args.retainCrew==true
        if args.detaching then old.detaching={stage="distributed",serial=args.detaching.serial,member=args.detaching} end
        record={session=old,seats={},revision=args.revision,token=args.previousToken,resume=args.resume==true,offerToken=args.token,
            handoff=true,boarding=args.boarding==true,distributedCrew=args.distributedCrew==true}
        for _,spec in ipairs(args.crew) do
            if not record.boarding or spec.boarded==true then record.seats[spec.uid]=spec.seat end
        end
        C.sleeping[id]=record
    end
    L.applyIntent(record.session,args)
    record.resume=args.resume==true and not record.session.stopRequested
    record.offerAt=getTimestampMs()
    record.offer={previousRevision=args.revision,previousToken=args.previousToken,crew=args.crew,token=args.token,route=route,
        attack=args.attack,resume=args.resume,stopRequested=args.stopRequested,retainCrew=args.retainCrew}
    if L.clientRestore(id,record,record.offer) then
        local restored=C.sessions[id]
        restored.handoffAssigned,restored.handoffOfferAt=true,getTimestampMs()
    end
end

function H.clientTick(now)
    if not M.accepted or not H.enabled() then return end
    if now<(H.reportAt or 0) then return end
    H.reportAt=now+500
    H.reportSerial=(H.reportSerial or 0)+1
    local entries={}
    local player=getSpecificPlayer(0)
    for id,binding in pairs(C.bindings) do
        if #entries>=32 then break end
        local car=getVehicleById(id)
        local loaded=player and L.loaded(car) and D.distance(player,car)<=100
        local crew=H.candidateCrew(binding.crew)
        local ready,reason=H.probe(player,car,crew,nil,binding.distributedCrew==true)
        local record=C.sleeping[id]
        local s=C.sessions[id]
        local point=binding.terrainProbe
        entries[#entries+1]={terrainKey=point and point.key,terrainLoaded=loaded==true and point~=nil and T.covered(car,point),vehicleId=id,revision=binding.revision,vehicleIdentity=binding.vehicleIdentity,
            loaded=loaded==true,ready=ready==true,reason=reason,crew=crew,
            restoreReason=record and record.handoff and record.restoreReason
                or s and s.reloadWaiting and "Crew seats ready; waiting for server confirmation." or nil}
    end
    sendClientCommand(player,"ALifeDrivingMP","presence",{epoch=M.serverEpoch,serial=H.reportSerial,cars=entries})
    for id,s in pairs(C.sessions) do
        local binding=C.bindings[id]
        if binding and s.manual and not s.reloadWaiting then
            local ready,reason=H.probe(player,s.vehicle,binding.crew,s)
            s.controlMonitorAt=s.controlMonitorAt or now
            if ready and now-(s.controlTickAt or s.controlMonitorAt)>H.leaseMs then
                ready,reason=false,"driving update stalled"
            end
            s.controlReason=reason
            s.controlReportAt=now
            sendClientCommand(player,"ALifeDrivingMP","health",{epoch=M.serverEpoch,serial=H.reportSerial,
                vehicleId=id,vehicleIdentity=binding.vehicleIdentity,revision=binding.revision,token=s.token,trip=s.trip or 0,
                ready=ready==true,reason=reason,terrainWaiting=s.terrainWaiting==true,terrainProbe=T.capture(s),
                resumeIntent=(s.phase=="driving" or s.phase=="starting" or s.phase=="readywait"
                    or s.drivePending~=nil or C.departures[id]~=nil or s.boardingDepart==true)
                    and not s.braking and not s.exitRequested})
        end
    end
end
