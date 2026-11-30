require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingRoute"
require "ProjectALife/Driving/ALifeDrivingDemoServer"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local T=require "ProjectALife/Driving/ALifeDrivingTerrainHandoff"
local H=ProjectALife.DrivingHandoff
local M=ProjectALife.DrivingMultiplayer
local D=ProjectALife.DrivingDemo
local S=ProjectALife.DrivingDemoServer

function H.health(player,args)
    local now=getTimestampMs()
    if not H.peer(player,now) or args.epoch~=M.epoch or not ProjectALife.DrivingRoute.finite(args.vehicleId) then return end
    local id=args.vehicleId
    local s=S.sessions[id]
    local binding=S.bindings[id]
    if not s or not s.manual or s.player~=player or not binding or binding.player~=player
            or args.token~=s.token or args.trip~=(s.trip or 0) or not H.validSerial(args.revision)
            or args.vehicleIdentity~=binding.vehicleIdentity or getVehicleById(id)~=s.vehicle
            or not H.validSerial(args.serial) or args.serial<=(s.controlSerial or -1)
            or type(args.ready)~="boolean" then return end
    if args.revision~=binding.revision then
        if now>=(s.revisionNoticeAt or 0) then
            s.revisionNoticeAt=now+5000
            H.event(id,"health rejected",player,"crew revision "..args.revision.." differs from host "..binding.revision,s)
            M.broadcastAt=0
        end
        return
    end
    s.controlSerial,s.controlReportAt,s.heartbeat=args.serial,now,now
    if args.ready then
        s.controlFaultAt=nil
        s.controlReason="ready"
    else
        local reason=type(args.reason)=="string" and args.reason:sub(1,120) or "controller not capable"
        if not s.controlFaultAt or s.controlReason~=reason then H.event(id,"unready",player,reason,s) end
        s.controlFaultAt=s.controlFaultAt or now
        s.controlReason=reason
    end
    if type(args.resumeIntent)=="boolean" then
        s.resumeIntent=args.resumeIntent and not (s.stopRequested or s.exitRequested or s.exitAt or s.detaching
            or s.parkPending or S.modeRequests and S.modeRequests[id]) or false
    end
    local point=T.challenge(s,binding,args.terrainProbe)
    if point and not s.terrainProbe then H.event(id,"road coverage",player,"controller is missing the next road section",s) end
    if not point and s.terrainProbe then H.event(id,"road coverage",player,"controller cleared the terrain wait",s) end
    s.terrainProbe=point
    D.waitClock(s,now,args.terrainWaiting==true and s.phase=="driving" and not s.exitAt)
    S.send(player,"alive",{vehicleId=id,token=s.token,trip=s.trip or 0})
end

function H.terrainReady(record,presence)
    return not record or not record.terrainHandoff or not record.resume
        or T.matches(presence,T.pending(record,S.bindings[record.session.vehicle:getId()]))
end

function H.terrainTick(id,s,binding,now,connected)
    if not T.current(s,binding) or now-(s.controlReportAt or 0)>H.leaseMs then
        s.terrainCandidate,s.terrainCandidateAt=nil,nil
        return false
    end
    local own=H.presence(s.player,id,now)
    if T.matches(own,s.terrainProbe) then s.terrainCandidate,s.terrainCandidateAt=nil,nil return false end
    local candidate
    local record={terrainHandoff=true,resume=true,session=s}
    for _,player in ipairs(H.candidates(id,s.vehicle,s.player,record,now,connected)) do
        local presence=H.presence(player,id,now)
        if player~=s.player and presence.ready and H.sameCrew(presence.crew,binding.crew) and H.owns(player,binding.crew,s) then
            candidate=player break
        end
    end
    if not candidate then s.terrainCandidate,s.terrainCandidateAt=nil,nil return false end
    if s.terrainCandidate~=candidate then s.terrainCandidate,s.terrainCandidateAt=candidate,now end
    if now-s.terrainCandidateAt<H.settleMs then return false end
    local suspended=ProjectALife.DrivingLifecycle.suspend(S,s,true,"another player has the next road section loaded")
    if not suspended then return false end
    H.event(id,"road handoff",candidate,"next road section loaded; crew and route retained",s)
    return true
end

function H.candidates(id,car,incumbent,record,now,connected)
    local players=getOnlinePlayers()
    local candidates={}
    if record and record.failures then
        for key,failure in pairs(record.failures) do
            if now-failure.untilAt>60000 then record.failures[key]=nil end
        end
    end
    for i=0,players:size()-1 do
        local player=players:get(i)
        local key=player:getOnlineID()
        local failure=record and record.failures and record.failures[key]
        if (not connected or connected[key]) and (not failure or now>=failure.untilAt) and H.presence(player,id,now)
                and H.terrainReady(record,H.presence(player,id,now)) then
            candidates[#candidates+1]=player
        end
    end
    table.sort(candidates,function(a,b)
        if a==incumbent then return b~=incumbent end
        if b==incumbent then return false end
        local ad,bd=D.distance(a,car),D.distance(b,car)
        if ad~=bd then return ad<bd end
        return a:getOnlineID()<b:getOnlineID()
    end)
    return candidates
end

function H.failed(id,record,player,reason,now)
    if not player then return end
    record.failures=record.failures or {}
    local key=player:getOnlineID()
    local previous=record.failures[key]
    if not previous then
        local count,oldest,oldestAt=0,nil,math.huge
        for candidate,failure in pairs(record.failures) do
            count=count+1
            if failure.untilAt<oldestAt then oldest,oldestAt=candidate,failure.untilAt end
        end
        if count>=32 then record.failures[oldest]=nil end
    end
    local count=math.min((previous and previous.count or 0)+1,3)
    local text=tostring(reason or "offer failed"):sub(1,160)
    local physics=text:find("physics",1,true)~=nil
    record.failures[key]={count=physics and 1 or count,untilAt=now+(physics and 500 or math.min(H.maxRetryMs,H.retryMs*2^(count-1))),reason=text}
    H.event(id,"offer failed",player,text,record.restored)
end

function H.crewOperation(car,session,crew)
    local Q=ProjectALife.DrivingPassengers
    if not Q or not Q.rebind or not Q.rebind(S,car,session) then return false end
    local binding=S.bindings[car:getId()]
    for _,fresh in ipairs(crew or {}) do
        for _,spec in ipairs(binding.crew) do
            if fresh.uid==spec.uid and fresh.seat==spec.seat then
                fresh.passengerPhase,fresh.passengerOrder=spec.passengerPhase,spec.passengerOrder
                fresh.crewOperation,fresh.crewRevision,fresh.crewVehicleIdentity=spec.crewOperation,spec.crewRevision,spec.crewVehicleIdentity
                break
            end
        end
    end
    return true
end

function H.migrateCrew(id,binding,now)
    local Q,L,F=ProjectALife.DrivingPassengers,ProjectALife.DrivingLifecycle,ProjectALife.DrivingFleet
    if not isServer() or binding.distributedCrew==true or not Q or not Q.rebind or not Q.change
            or binding.arrivalPreparing or ProjectALife.DrivingCarMode.player(id) then return false end
    local car=getVehicleById(id)
    if not L.loaded(car) or type(binding.vehicleIdentity)~="string" or binding.vehicleIdentity~=F.vehicleIdentity(car)
            or not H.validSerial(binding.revision) or type(binding.crew)~="table" or #binding.crew<1 or #binding.crew>16 then return false end
    local record=S.sleeping[id]
    if record and (record.failed or record.cleanupPending or record.revision~=binding.revision or not record.session) then return false end
    local active=S.sessions[id]
    local session=record and (record.restored or record.session) or active
    if session and (session.vehicle~=car or type(session.token)~="string" or #session.token<1 or #session.token>160) then return false end
    local seen,seats,phases={},{},{}
    for i,spec in ipairs(binding.crew) do
        if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid<1 or #spec.uid>160
                or not H.validSerial(spec.generation) or not H.validSerial(spec.seat) or spec.seat>15
                or seen[spec.uid] or seats[spec.seat] or i==1 and spec.seat~=0
                or not car:isSeatInstalled(spec.seat) or spec.deathGeneration then return false end
        seen[spec.uid],seats[spec.seat]=true,true
        local npc=D.findNpc(spec.uid,spec.generation)
        if F.dead(spec,npc) then return false end
        local seated=L.matches(npc,spec.uid,spec.generation) and Seats.vehicle(npc)==car and car:getCharacter(spec.seat)==npc
        if record then
            local reserved=record.seats and record.seats[spec.uid]
            if reserved~=nil and reserved~=spec.seat then return false end
            seated=seated or reserved==spec.seat
        elseif active then
            for _,member in ipairs(D.members(active)) do
                if member.uid==spec.uid and member.generation==spec.generation and (member.seat or 0)==spec.seat and member.boarded then seated=true end
            end
        end
        local boarding=record and record.boarding or active and H.boarding(active)
        phases[i]=seated and "seated" or boarding and "approach" or "outside"
    end
    session=session or {token=L.operation("driving-crew",id,now)}
    if not Q.rebind(S,car,session) then return false end
    for i,spec in ipairs(binding.crew) do Q.change(spec,phases[i]) end
    if record then
        record.seats=record.seats or {}
        for i,spec in ipairs(binding.crew) do if phases[i]=="seated" then record.seats[spec.uid]=spec.seat end end
        record.distributedCrew,record.session.distributedCrew=true,true
        if record.restored then H.crewOperation(car,record.restored,record.crew) end
    end
    Q.hold(S,car,binding)
    H.event(id,"crew migration",binding.player,"existing attachments use each NPC's current simulator",active or record and record.restored)
    return true
end

return H
