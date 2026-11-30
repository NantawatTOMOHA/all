require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingDemoServer"
require "ProjectALife/Driving/ALifeDrivingFleet"
local M=ProjectALife.DrivingMultiplayer
local D=ProjectALife.DrivingDemo
local S=ProjectALife.DrivingDemoServer
local F=ProjectALife.DrivingFleet
require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingHandoffServer"
M.epoch=tostring(getTimestampMs())
M.serial=0

function M.sendDiagnostics(player,args)
    local now=getTimestampMs()
    local peer=M.peers[player]
    if not peer or not peer.accepted or now-peer.at>=15000 or args.epoch~=M.epoch
            or not ProjectALife.DrivingHandoff.validSerial(args.serial) or type(args.cars)~="table" or #args.cars>32 then return end
    local cars={}
    if now>=(peer.diagnosticsAt or 0) then
        peer.diagnosticsAt=now+2000
        local seen={}
        for _,entry in ipairs(args.cars) do
            local id=type(entry)=="table" and entry.vehicleId
            local b=id and S.bindings[id]
            local car=b and getVehicleById(id)
            if b and not seen[id] and car and D.distance(player,car)<=160
                    and entry.revision==b.revision and entry.vehicleIdentity==b.vehicleIdentity
                    and b.vehicleIdentity==F.vehicleIdentity(car) then
                seen[id]=true
                local ok,value=pcall(ProjectALife.DrivingHandoff.diagnosticState,b,S.sessions[id],S.sleeping[id],now)
                if ok and ProjectALife.DrivingHandoff.validDiagnostic(value) then
                    cars[#cars+1]={vehicleId=id,vehicleIdentity=b.vehicleIdentity,revision=b.revision,value=value}
                end
            end
        end
    end
    sendServerCommand(player,"ALifeDrivingMP","diagnostics",{epoch=M.epoch,serial=args.serial,cars=cars})
end

function M.serverMessage(module,command,player,args)
    if module~="ALifeDrivingMP" or type(args)~="table" or not isServer() or not M.transportEnabled() then return end
    if command=="diagnostics" then M.sendDiagnostics(player,args) return end
    if command=="passenger" then
        local peer=M.peers[player]
        if not peer or not peer.accepted or args.epoch~=M.epoch or not D.enabled() or not D.sessionAllowed()
                or not ProjectALife.DrivingRoute.finite(args.vehicleId) or type(args.uid)~="string"
                or not ProjectALife.DrivingRoute.finite(args.generation) then return end
        local ok,err=pcall(ProjectALife.DrivingPassengers.arrival,S,player,args)
        if not ok and getTimestampMs()>=(M.passengerErrorAt or 0) then
            M.passengerErrorAt=getTimestampMs()+5000 ProjectALife.DrivingLog.add("Passenger arrival deferred: "..tostring(err))
        end
        return
    end
    if command=="health" then
        if M.enabled() then ProjectALife.DrivingHandoff.health(player,args) end
        return
    end
    if command=="presence" then
        if M.enabled() then ProjectALife.DrivingHandoff.report(player,args) end
        return
    end
    if command=="offerRejected" then
        if M.enabled() then ProjectALife.DrivingHandoff.offerRejected(player,args) end
        return
    end
    if command~="hello" then return end
    local now=getTimestampMs()
    local previous=M.peers[player]
    if previous and now-previous.at<1000 then return end
    local accepted=args.version==D.version and args.protocol==M.protocol
    M.peers[player]={at=now,accepted=accepted,cars=accepted and previous and previous.cars or nil,
        reportAt=previous and previous.reportAt,reportSerial=previous and previous.reportSerial,diagnosticsAt=previous and previous.diagnosticsAt}
    sendServerCommand(player,"ALifeDrivingMP","hello",{version=D.version,protocol=M.protocol,accepted=accepted,epoch=M.epoch})
end

function M.snapshot(player)
    ProjectALife.DrivingFleet.checkVehicles(S)
    local cars={}
    for id,binding in pairs(S.bindings) do
        local car=getVehicleById(id)
        if car and D.distance(player,car)<=160 and #cars<32 then
            local s=S.sessions[id]
            local sleeping=S.sleeping[id]
            local failed=sleeping and ProjectALife.DrivingHandoff.deadCrew(binding)
            local controller=s and s.player or sleeping and sleeping.restored and sleeping.restored.player or not sleeping and binding.player
            local state={vehicleId=id,vehicleIdentity=binding.vehicleIdentity,controller=controller and controller:getOnlineID() or -1,
                controllerName=controller and tostring(ProjectALife.DrivingProbe.read(controller,"getUsername") or "player "..controller:getOnlineID()):sub(1,160) or "Waiting for nearby player",
                revision=binding.revision,phase=binding.arrivalPreparing and "preparing" or failed and "crew attention" or s and s.phase or sleeping and "unloaded" or "attached",
                allowRiders=S.allowRiders[id]==true,crew={},status=binding.status}
            state.distributedCrew=binding.distributedCrew==true
            state.crewOperation=binding.crewOperation
            state.controlToken=s and s.token
            state.controlTrip=s and (s.trip or 0)
            state.carMode=ProjectALife.DrivingCarMode.get(id)
            state.attackEligible=ProjectALife.CarAttack and ProjectALife.CarAttack.eligible(S,car,player) or false
            state.claimable=binding.restoredCrew==true and not controller
            state.pendingMode=S.modeRequests and S.modeRequests[id]
            if binding.cleanupRevision==binding.revision then state.cleanupRevision=binding.cleanupRevision end
            state.recoverable=failed==true
            if sleeping and sleeping.handoff and sleeping.restored and not sleeping.cleanupPending and not failed then
                state.offerToken=sleeping.restored.token
                state.offerSerial=sleeping.offerSerial
            end
            local job=s or sleeping and sleeping.session
            state.retainCrew=binding.retainCrew==true or job and job.retainCrew==true or false
            if job and (s or sleeping and sleeping.terrainHandoff and sleeping.resume) then
                local terrain=ProjectALife.DrivingTerrainHandoff
                if sleeping then state.terrainProbe=terrain.pending(sleeping,binding)
                else state.terrainProbe=terrain.current(job,binding) end
            end
            state.boarding=ProjectALife.DrivingHandoff.boarding(s)==true or sleeping and sleeping.boarding==true or false
            state.remaining=job and job.route and #job.route or 0
            state.route={}
            for _,point in ipairs(job and job.route or binding.route or {}) do
                if #state.route>=ProjectALife.DrivingRoute.maxGeneratedPoints then break end
                state.route[#state.route+1]=ProjectALife.DrivingRoute.point(point)
            end
            state.speedKmh=job and job.speedKmh
            state.busy=binding.arrivalPreparing==true or s~=nil and (s.phase~="seated" or s.detaching~=nil or s.joining~=nil or s.parkPending~=nil or s.exitAt~=nil)
            for _,spec in ipairs(binding.crew) do
                if #state.crew>=16 then break end
                local npc=car:getCharacter(spec.seat)
                state.crew[#state.crew+1]={uid=spec.uid,generation=spec.generation,seat=spec.seat,name=spec.name,
                    deathGeneration=spec.deathGeneration,passengerPhase=spec.passengerPhase,passengerOrder=spec.passengerOrder,
                    passengerStatus=spec.passengerStatus,crewOperation=spec.crewOperation,
                    crewRevision=spec.crewRevision,crewVehicleIdentity=spec.crewVehicleIdentity,
                    exitPoint=spec.exitPoint,away=spec.away,exitTicket=spec.exitTicket,
                    seated=not (binding.cleanupRevision==binding.revision and not job) and not spec.deathGeneration
                        and (M.same(npc,spec) or sleeping and sleeping.seats[spec.uid]~=nil) or false,detaching=spec.detaching==true}
            end
            cars[#cars+1]=state
        end
    end
    return {epoch=M.epoch,serial=M.serial,cars=cars}
end

function M.serverTick()
    if not isServer() or not M.transportEnabled() or not D.enabled() then return end
    local now=getTimestampMs()
    if now<(M.broadcastAt or 0) then return end
    M.broadcastAt=now+500
    M.serial=M.serial+1
    local players=getOnlinePlayers()
    local connected={}
    for i=0,players:size()-1 do connected[players:get(i):getOnlineID()]=true end
    if M.enabled() then ProjectALife.DrivingHandoff.serverTick(now,connected) end
    for player in pairs(M.peers) do if not connected[player:getOnlineID()] then M.peers[player]=nil end end
    for i=0,players:size()-1 do
        local player=players:get(i)
        local peer=M.peers[player]
        if peer and peer.accepted and now-peer.at<15000 then
            sendServerCommand(player,"ALifeDrivingMP","snapshot",M.snapshot(player))
        end
    end
end

Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:M.serverMessage", M.serverMessage) or M.serverMessage)
if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDrivingMultiplayerServer", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeDrivingMultiplayerServer", M.serverTick) or M.serverTick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:M.serverTick", M.serverTick) or M.serverTick) end
