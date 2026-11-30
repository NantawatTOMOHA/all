require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingLifecycle"
require "ProjectALife/Driving/ALifeDrivingDemoServer"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local H=ProjectALife.DrivingHandoff
local M=ProjectALife.DrivingMultiplayer
local D=ProjectALife.DrivingDemo
local L=ProjectALife.DrivingLifecycle
local S=ProjectALife.DrivingDemoServer
require "ProjectALife/Driving/ALifeDrivingHandoffPolicy"

function H.peer(player,now)
    local peer=player and M.peers[player]
    return peer and peer.accepted and now-peer.at<15000 and peer
end

function H.presence(player,id,now)
    local peer=H.peer(player,now)
    local presence=peer and peer.cars and peer.cars[id]
    return presence and now-presence.at<H.presenceMs and presence.loaded and presence
end

function H.report(player,args)
    local now=getTimestampMs()
    local peer=H.peer(player,now)
    if not peer or args.epoch~=M.epoch or type(args.cars)~="table" or #args.cars>32
            or not H.validSerial(args.serial) or args.serial<=(peer.reportSerial or -1)
            or now-(peer.reportAt or 0)<250 then return end
    local cars={}
    for _,entry in ipairs(args.cars) do
        if type(entry)~="table" or not ProjectALife.DrivingRoute.finite(entry.vehicleId) then return end
        local id=entry.vehicleId
        local binding=S.bindings[id]
        local car=binding and getVehicleById(id)
        local record=S.sleeping[id]
        local validCrew=type(entry.crew)=="table" and #entry.crew<=16
        if validCrew then
            for _,spec in ipairs(entry.crew) do
                if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid>160
                        or not ProjectALife.DrivingRoute.finite(spec.generation)
                        or not ProjectALife.DrivingRoute.finite(spec.seat) then validCrew=false break end
            end
        end
        local confirming=binding and record and record.restored and record.restored.player==player and entry.revision==binding.revision+1
        if binding and entry.vehicleIdentity==binding.vehicleIdentity and (entry.revision==binding.revision or confirming)
                and car and D.distance(player,car)<=100 then
            local job=S.sessions[id] or record and record.session
            local terrain=ProjectALife.DrivingTerrainHandoff
            local point
            if record then point=terrain.pending(record,binding) else point=terrain.current(job,binding) end
            local terrainKey=point and entry.terrainKey==point.key and point.key or nil
            cars[id]={terrainKey=terrainKey,terrainLoaded=terrainKey~=nil and entry.terrainLoaded==true,at=now,loaded=entry.loaded==true,ready=entry.ready==true and validCrew,revision=entry.revision,
                crew=validCrew and entry.crew or nil,
                restoreReason=type(entry.restoreReason)=="string" and entry.restoreReason:sub(1,120) or nil,
                reason=type(entry.reason)=="string" and entry.reason:sub(1,120) or "capability not reported"}
        end
    end
    peer.cars,peer.reportAt,peer.reportSerial=cars,now,args.serial
end

function H.offerRejected(player,args)
    local now=getTimestampMs()
    if not H.peer(player,now) or args.epoch~=M.epoch or not H.validSerial(args.vehicleId) then return end
    local record,binding=S.sleeping[args.vehicleId],S.bindings[args.vehicleId]
    local ready=record and record.restored
    if not ready or not binding or ready.player~=player or args.token~=ready.token
            or args.serial~=record.offerSerial or args.revision~=binding.revision
            or args.vehicleIdentity~=binding.vehicleIdentity or type(args.reason)~="string"
            or #args.reason<1 or #args.reason>160 or record.offerRejected then return end
    record.offerRejected="Client rejected controller offer: "..args.reason
end

function H.owns(player,crew,context)
    for _,spec in ipairs(crew) do
        local npc=D.findNpc(spec.uid,spec.generation)
        if not M.same(npc,spec) or not (context and context.distributedCrew==true) and not H.owner(npc,player) then return false end
    end
    return true
end

function H.abandon(record)
    local s=record.restored
    if not s then return true end
    if not L.clearSessionSeats(s,S.bindings[s.vehicle:getId()]) then
        record.cleanupPending=true
        return false
    end
    if S.releaseAuthority then pcall(S.releaseAuthority,s) end
    L.retainSession(record,s)
    record.restored,record.crew,record.offerAt,record.ownerMismatchAt=nil,nil,nil,nil
    record.cleanupPending,record.restoreReason,record.offerRejected=nil,nil,nil
    return true
end

function H.grant(car,player)
    if not car or not player then return false end
    if type(car.setPhysicsActive)=="function" then pcall(car.setPhysicsActive,car,true) end
    local ok,err=pcall(function()
        car:authorizationServerOnSeat(player,false)
        car:authorizationServerOnSeat(player,true)
    end)
    if not ok then return false,err end
    return car:getNetPlayerId()==player:getOnlineID()
end

function H.restore(id,record,binding,now)
    if H.deadCrew(binding) then
        H.abandon(record)
        record.failed=true
        record.resume=false
        binding.status="A crew member died. Remove dead crew to release its attachment and keep the route."
        return
    end
    local car=getVehicleById(id)
    if not L.loaded(car) then
        H.abandon(record)
        binding.status="Waiting for the car's squares to load. Route kept."
        return
    end
    if not ProjectALife.DrivingFleet.checkVehicle(S,id,car) then return end
    if record.restored then
        local ready=record.restored
        local terrainPoint=ProjectALife.DrivingTerrainHandoff.pending(record,binding)
        if car:getNetPlayerId()~=ready.player:getOnlineID() then H.grant(car,ready.player) end
        local presence=H.presence(ready.player,id,now)
        if presence and presence.restoreReason and presence.restoreReason~=record.restoreReason then
            record.restoreReason=presence.restoreReason
            H.event(id,"client preparing",ready.player,presence.restoreReason,ready)
        end
        if record.restoreReason then binding.status=record.restoreReason.." Route kept." end
        if H.owns(ready.player,record.crew,ready) then record.ownerMismatchAt=nil
        else record.ownerMismatchAt=record.ownerMismatchAt or now end
        local failure=record.cleanupPending and "seat cleanup pending" or record.offerRejected
            or not L.currentCrew(ready) and "crew body changed" or ready.vehicle~=car and "car changed"
            or now-record.offerAt>H.offerMs and ("client confirmation timed out: "..(record.restoreReason
                or (car:getNetPlayerId()~=ready.player:getOnlineID() and "vehicle physics stayed asleep" or "no preparation report")))
            or not presence and "client no longer loading car"
            or record.terrainHandoff and record.resume and presence and terrainPoint
                and presence.terrainKey==terrainPoint.key and not presence.terrainLoaded and "next road section unloaded again"
            or record.ownerMismatchAt and now-record.ownerMismatchAt>=H.settleMs and "native NPC owner differs"
        if failure then
            if not record.cleanupPending then H.failed(id,record,ready.player,failure,now) end
            if not H.abandon(record) then
                binding.status="Clearing the previous crew seat references before retrying. Route kept."
                return
            end
        end
    end
    if not record.restored then
        local candidates=H.candidates(id,car,record.session.player,record,now)
        if #candidates==0 then
            binding.status=record.terrainHandoff and record.resume and "Waiting for a player with the next road section loaded. Crew and route kept."
                or "Waiting for a capable client; failed offers retry after a short backoff. Route kept."
            local players=getOnlinePlayers()
            for i=0,players:size()-1 do
                local player=players:get(i)
                local presence=H.presence(player,id,now)
                local failure=record.failures and record.failures[player:getOnlineID()]
                if presence and presence.ready and failure and now<failure.untilAt and failure.reason then
                    binding.status="Controller retry paused: "..failure.reason..". Route kept."
                    break
                end
            end
        end
        for _,player in ipairs(candidates) do
            local crew,reason=L.resolve(record,binding,car,player)
            binding.status=reason or binding.status
            local presence=H.presence(player,id,now)
            if not presence or not presence.ready then binding.status="Waiting for capable controller: "..(presence and presence.reason or "crew not ready")..". Route kept."
            elseif crew and not H.sameCrew(presence.crew,crew) then binding.status="This client's crew report does not match the car's seated crew. Route kept." end
            if crew and presence and presence.ready and H.sameCrew(presence.crew,crew) then
                local old=record.session
                local previousPlayer=old.player
                old.player=player
                local ok,restored,failure=pcall(L.create,S,old,car,crew,L.operation("driving-handoff",id,now),old.route,record.boarding)
                old.player=previousPlayer
                if not ok then failure,restored=tostring(restored),nil end
                if restored then
                    S.sessions[id]=nil
                    restored.handoffAssigned=true
                    restored.boardingDepart=record.resume==true and L.canResume(restored)
                    record.restored,record.crew,record.offerAt=restored,crew,now
                    if restored.distributedCrew then H.crewOperation(car,restored,crew) end
                    H.offerSerial=(H.offerSerial or 0)+1
                    record.offerSerial=H.offerSerial
                    binding.player=player
                    binding.status="Waiting for client crew confirmation and vehicle authority. Route kept."
                    restored.authorityGranted=true
                    H.grant(car,player)
                    H.event(id,"offer",player,"awaiting crew and physics confirmation; resume="..tostring(record.resume),restored)
                    break
                else
                    binding.status="Controller preparation failed; trying another eligible client."
                    H.failed(id,record,player,tostring(failure),now)
                end
            end
        end
    end
    if record.restored then
        sendServerCommand(record.restored.player,"ALifeDrivingMP","takeover",{
            epoch=M.epoch,serial=record.offerSerial,snapshotSerial=M.serial,vehicleId=id,revision=binding.revision,previousToken=record.token,token=record.restored.token,
            vehicleIdentity=binding.vehicleIdentity,crew=record.crew,bindingCrew=binding.crew,route=record.session.route or {},tuning=record.restored.tuning,
            attack=record.session.pursuit and record.session.pursuit.attack==true or record.session.attackDrive==true,
            stopRequested=record.session.stopRequested==true,
            retainCrew=record.session.retainCrew==true or binding.retainCrew==true,
            speedKmh=record.restored.speedKmh,resume=record.resume==true,boarding=record.boarding==true,allowRiders=S.allowRiders[id]==true,modeToken=record.session.modeToken,
            distributedCrew=record.restored.distributedCrew==true,crewOperation=binding.crewOperation,
            detaching=H.detachState(record.restored),
            systemArrival=record.session.systemArrival==true})
    end
end

function H.recover(player,args)
    local id=args.vehicleId
    local binding,record,car=S.bindings[id],S.sleeping[id],getVehicleById(id)
    if not ProjectALife.DrivingProbe.admin(player) then return "Admin access is required." end
    if args.epoch~=M.epoch or not binding or args.revision~=binding.revision then return "Crew changed; refresh and try again." end
    if S.sessions[id] or not record or not record.handoff or not H.deadCrew(binding) then return "This car does not have a failed crew reconnection." end
    if not L.loaded(car) or D.distance(player,car)>40 then return "Stand within 40 tiles of the loaded car." end
    if D.speed(car)>0.15 then return "Wait for the car to stop before removing dead crew." end
    local driver=car:getCharacter(0)
    if driver then
        local reserved=false
        for _,spec in ipairs(binding.crew) do
            if spec.seat==0 and L.identity(driver,spec.uid,spec.generation) then reserved=true break end
        end
        if not reserved then return "The driver seat is occupied by someone else. Clear it before recovering the crew." end
    end
    if not H.abandon(record) then return "Waiting for the previous crew seats to clear; retry shortly." end
    local crew={}
    for _,spec in ipairs(binding.crew) do
        if spec.deathGeneration==spec.generation then
            local npc=car:getCharacter(spec.seat)
            if L.identity(npc,spec.uid,spec.generation) and Seats.vehicle(npc)==car then Seats.exit(car,npc) end
            record.seats[spec.uid]=nil
        else crew[#crew+1]=spec end
    end
    if crew[1] and crew[1].seat~=0 then
        for i,spec in ipairs(crew) do
            if record.seats[spec.uid]~=nil then table.remove(crew,i) table.insert(crew,1,spec) break end
        end
        local spec=crew[1]
        local npc=car:getCharacter(spec.seat)
        if L.identity(npc,spec.uid,spec.generation) and Seats.vehicle(npc)==car then Seats.exit(car,npc) end
        if record.seats[spec.uid]~=nil then record.seats[spec.uid]=0 end
        spec.seat=0
    end
    binding.crew,binding.revision=crew,binding.revision+1
    record.revision,record.failed,record.resume=binding.revision,nil,false
    local old=record.session
    if old.npc and old.npc:isDead() then old.emptyCrew=true end
    for i=#(old.riders or {}),1,-1 do
        local member=old.riders[i]
        if member.npc:isDead() then table.remove(old.riders,i) end
    end
    local route=old.route or {}
    local seated=false
    for _ in pairs(record.seats) do seated=true break end
    if #crew==0 or not seated then
        L.clearPreparation(record) L.forget(old)
        S.sleeping[id]=nil
        if #crew==0 then S.bindings[id]=nil else binding.player=player end
    end
    M.serial=M.serial+1
    S.send(player,"crewRecovered",{vehicleId=id,request=args.request,epoch=M.epoch,serial=M.serial,route=route,
        remaining=#crew,revision=binding.revision})
    ProjectALife.DrivingLog.add("Car "..id..": dead crew attachments removed by "..tostring(player:getUsername()).."; route retained.")
end

function H.ready(record,player)
    local binding=record.restored and S.bindings[record.restored.vehicle:getId()]
    if record.restored and record.restored.distributedCrew and (not binding or not binding.distributedCrew
            or binding.crewOperation~=record.restored.token) then return false end
    local presence=record.restored and H.presence(player,record.restored.vehicle:getId(),getTimestampMs())
    return not record.cleanupPending and not record.offerRejected and record.restored and record.restored.player==player and presence and presence.ready and H.terrainReady(record,presence) and H.sameCrew(presence.crew,record.crew)
        and H.owns(player,record.crew,record.restored) and getTimestampMs()-record.offerAt<=H.offerMs
end

function H.sessionCommand(player,args,command)
    if not H.enabled() then return false end
    if command=="getIn" and args.modeToken then
        local request=S.modeRequests and S.modeRequests[args.vehicleId]
        local binding=S.bindings[args.vehicleId]
        return request and request.stage=="reboard" and request.token==args.modeToken
            and binding and binding.player==player and H.presence(player,args.vehicleId,getTimestampMs())
            and H.owns(player,binding.crew,binding) and true or false
    end
    if command=="start" or command=="spawnTest" or command=="attach" or command=="detach" or command=="detachOne" or command=="recoverCrew"
            or command=="getIn" or command=="tune" or command=="allowRiders" or command=="ride" then return false end
    for _,s in pairs(S.sessions) do
        if s.token==args.token and H.assigned(s,player) then return true end
    end
    local record=S.sleeping[args.vehicleId]
    local binding=S.bindings[args.vehicleId]
    if command=="stop" and record and binding and binding.player==player then
        local old=record.session
        if old.player==player and old.token==args.token and (old.trip or 0)==args.trip then return true end
    end
    return record and record.handoff and record.restored and record.restored.token==args.token and record.restored.player==player
end

function H.serverTick(now,connected)
    for id,binding in pairs(S.bindings) do
        H.migrateCrew(id,binding,now)
        local s=S.sessions[id]
        if s and H.terrainTick(id,s,binding,now,connected) then s=nil end
        if s and s.manual and (s.entryComplete or H.boarding(s)) and (not s.player or not connected[s.player:getOnlineID()] or now-(s.heartbeat or now)>H.leaseMs) then
            local reason=(not s.player or not connected[s.player:getOnlineID()]) and "controller disconnected" or "client heartbeat expired"
            H.event(id,"suspend",s.player,reason,s)
            L.suspend(S,s,true,reason)
        elseif not s and not S.sleeping[id] and not binding.arrivalPreparing and not (ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(id)) then
            local car=getVehicleById(id)
            if L.loaded(car) then
                local current=binding.player
                local presence=H.presence(current,id,now)
                local capable=current and connected[current:getOnlineID()] and presence and presence.ready
                    and H.sameCrew(presence.crew,binding.crew) and H.owns(current,binding.crew,binding)
                if capable then binding.controllerUnavailableAt=nil
                else binding.controllerUnavailableAt=binding.controllerUnavailableAt or now end
                if not capable and now-binding.controllerUnavailableAt>=H.settleMs then
                    for _,player in ipairs(H.candidates(id,car,current,nil,now,connected)) do
                        local candidate=H.presence(player,id,now)
                        if candidate.ready and H.sameCrew(candidate.crew,binding.crew) and H.owns(player,binding.crew,binding) then
                            binding.player=player
                            binding.revision=binding.revision+1
                            if binding.distributedCrew then H.crewOperation(car,{token=binding.crewOperation}) end
                            binding.controllerUnavailableAt=nil
                            binding.status="Crew control reconnected automatically."
                            H.event(id,"assigned",player,"previous controller unavailable")
                            break
                        end
                    end
                end
            end
        end
    end
end
