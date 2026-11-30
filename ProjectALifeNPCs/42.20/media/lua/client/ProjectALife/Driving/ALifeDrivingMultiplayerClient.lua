require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingLifecycle"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local M=ProjectALife.DrivingMultiplayer
local D=ProjectALife.DrivingDemo
local C=ProjectALife.DrivingDemoClient
local E=ProjectALife.DrivingEntry
local L=ProjectALife.DrivingLifecycle
require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingHandoffClient"

function M.releaseMember(member,force)
    if not member or not L.identity(member.npc,member.uid,member.generation) then return end
    local owned=isClient() and ProjectALife.DrivingHandoff.owner(member.npc,getSpecificPlayer(0))
    if force or not owned then
        ProjectALife.DrivingProtection.release(member)
        return
    end
    if not Seats.vehicle(member.npc) then
        ProjectALife.DrivingProtection.clearObserver(member)
        E.clear(member.npc)
        member.npc:setCollidable(true)
    end
end

function M.remove(id,preserveSeats)
    local state=M.remote[id]
    if not state then return end
    if ProjectALife.DrivingPassengers and ProjectALife.DrivingPassengers.clear and not C.sessions[id] and not C.sleeping[id] then ProjectALife.DrivingPassengers.clear(id,preserveSeats) end
    if not C.sessions[id] and not C.sleeping[id] then
        for _,member in pairs(state.members or {}) do pcall(M.releaseMember,member,not preserveSeats) end
    end
    if state.hold then L.forget(state.hold) end
    if C.bindings[id] and C.bindings[id].remote then C.bindings[id]=nil C.allowRiders[id]=nil end
    M.remote[id]=nil
end

function M.reset()
    local ids={} for id in pairs(M.remote) do ids[#ids+1]=id end
    for _,id in ipairs(ids) do M.remove(id) end
    M.accepted,M.serverEpoch,M.receivedAt,M.lastSerial,M.helloAt=nil,nil,nil,nil,nil
    if ProjectALife.DrivingPassengers and ProjectALife.DrivingPassengers.reset then ProjectALife.DrivingPassengers.reset() end
    M.cleanupSeen={}
    M.diagnosticCache={}
    ProjectALife.DrivingHandoff.offers={}
    ProjectALife.DrivingHandoff.reportAt=nil
end

function M.cleanupSeats(id,state,binding)
    local car=getVehicleById(id)
    if not car or state.vehicleIdentity~=ProjectALife.DrivingFleet.vehicleIdentity(car) then return end
    local released=0
    for _,crew in ipairs({binding and binding.crew or {},state.crew or {}}) do
        for _,spec in ipairs(crew) do
            local npc=D.findNpc(spec.uid,spec.generation)
            if L.identity(npc,spec.uid,spec.generation) and (Seats.vehicle(npc)==car or car:getCharacter(spec.seat)==npc) then
                if ProjectALife.DrivingProtection.release({npc=npc,vehicle=car,uid=spec.uid,generation=spec.generation,seat=spec.seat}) then
                    released=released+1
                end
            end
        end
    end
    ProjectALife.DrivingLog.add("Crew cleanup synchronized: car="..id.." revision="..state.cleanupRevision.." released="..released)
end

function M.refresh(state)
    local car=getVehicleById(state.vehicleId)
    if not car or not L.loaded(car) or state.vehicleIdentity and state.vehicleIdentity~=ProjectALife.DrivingFleet.vehicleIdentity(car) then
        for _,member in pairs(state.members or {}) do M.releaseMember(member,true) end
        if state.hold then L.forget(state.hold) end
        state.members,state.hold={},nil
        return
    end
    if state.distributedCrew then
        for _,member in pairs(state.members or {}) do M.releaseMember(member) end
        if state.hold then L.forget(state.hold) end
        state.members,state.hold={},nil
        return
    end
    local keep={}
    for _,spec in ipairs(state.crew) do
        if (spec.seated or state.boarding) and not spec.deathGeneration then keep[spec.uid]=spec end
    end
    state.members=state.members or {}
    for uid,member in pairs(state.members) do
        local spec=keep[uid]
        if not spec or spec.generation~=member.generation or spec.seat~=member.seat or member.vehicle~=car or not M.same(member.npc,spec)
                or member.boarded~=(spec.seated==true)
                or car:getCharacter(member.seat) and car:getCharacter(member.seat)~=member.npc then
            M.releaseMember(member) state.members[uid]=nil
        end
    end
    for uid,spec in pairs(keep) do
        local npc=D.findNpc(uid,spec.generation)
        if M.same(npc,spec) and car:isSeatInstalled(spec.seat)
                and (not Seats.vehicle(npc) or Seats.vehicle(npc)==car)
                and (not car:getCharacter(spec.seat) or car:getCharacter(spec.seat)==npc) then
            local member=state.members[uid]
            if not member or member.npc~=npc then
                if member then M.releaseMember(member) end
                member={npc=npc,vehicle=car,uid=uid,generation=spec.generation,seat=spec.seat,
                    phase=spec.seated and "seated" or "approach",boarded=spec.seated==true,observer=true}
                state.members[uid]=member
            end
            if member.boarded then
                local owned=ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0))
                if Seats.vehicle(npc)==car and not owned then Seats.exit(car,npc) end
                if owned and Seats.vehicle(npc)==car then
                    npc:setVariable("ALifeDrivingSeated",true)
                    npc:setCollidable(false)
                else
                    if not member.presented then
                        E.clear(npc,true)
                        member.presented=true
                    end
                    npc:setVariable("ALifeDrivingSeated",true)
                    npc:setCollidable(false)
                    ProjectALife.DrivingProtection.sync(member)
                end
            elseif ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0)) and not member.approachHeld then
                D.stopActor(member)
                member.approachHeld=true
            end
        end
    end
    local hold=state.hold
    if not hold then hold={vehicle=car,emptyCrew=true,riders={},observer=true} state.hold=hold end
    hold.vehicle=car
    local members={}
    local changed=false
    for _,member in pairs(state.members) do
        members[#members+1]=member
        if not member.held then changed=true member.held=true end
    end
    hold.riders=members
    if #members==0 then L.forget(hold) elseif changed then D.hold(hold) end
end

function M.reject(kind,id,reason,serial)
    local now=getTimestampMs()
    local function field(value,limit) return tostring(value or "unknown"):gsub("[%c]"," "):sub(1,limit) end
    local detail=field(kind,24).." car="..field(id,32).." serial="..field(serial,32).." reason="..field(reason,240)
    M.rejections=(M.rejections or 0)+1
    M.lastRejection,M.lastRejectionAt=detail,now
    if now>=(M.rejectionLogAt or 0) then
        M.rejectionLogAt=now+5000
        ProjectALife.DrivingLog.add("MP update rejected: "..detail)
    end
end

function M.validState(state)
    local finite=ProjectALife.DrivingRoute.finite
    if type(state)~="table" or not finite(state.vehicleId) or state.vehicleId~=math.floor(state.vehicleId)
            or not finite(state.controller) or type(state.controllerName)~="string" or #state.controllerName>160
            or type(state.phase)~="string" or #state.phase>32 or not finite(state.revision)
            or type(state.crew)~="table" or #state.crew>16 then return false,"car header or crew list" end
    if state.controlToken~=nil and (type(state.controlToken)~="string" or #state.controlToken>160
            or not ProjectALife.DrivingHandoff.validSerial(state.controlTrip)) then return false,"controller session" end
    if state.terrainProbe~=nil and not ProjectALife.DrivingTerrainHandoff.valid(state.terrainProbe,true) then return false,"road coverage probe" end
    if state.retainCrew~=nil and type(state.retainCrew)~="boolean" then return false,"crew arrival intent" end
    local passengers=ProjectALife.DrivingPassengers
    if state.distributedCrew==true and (not passengers or not passengers.validState) then return false,"crew protocol unavailable" end
    if passengers and passengers.validState and not passengers.validState(state) then return false,"crew operation, revision or car identity" end
    local seats,uids={},{}
    if state.vehicleIdentity~=nil and (type(state.vehicleIdentity)~="string" or #state.vehicleIdentity>256) then return false,"car identity" end
    if state.offerToken~=nil or state.offerSerial~=nil then
        if type(state.offerToken)~="string" or #state.offerToken<1 or #state.offerToken>160
                or not ProjectALife.DrivingHandoff.validSerial(state.offerSerial) then return false,"controller offer" end
    end
    local U=ProjectALife.DrivingCarMode
    if state.cleanupRevision~=nil and (not finite(state.cleanupRevision) or state.cleanupRevision>state.revision) then return false,"cleanup revision" end
    if state.carMode~=nil and not U.labels[state.carMode] then return false,"car mode" end
    local pending=state.pendingMode
    if pending~=nil and (type(pending)~="table" or not U.labels[pending.mode]
            or type(pending.status)~="string" or #pending.status>512
            or pending.stage~=nil and pending.stage~="exit" and pending.stage~="reboard"
            or pending.stage=="reboard" and not finite(pending.token)) then return false,"pending car mode" end
    for _,spec in ipairs(state.crew) do
        if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid>160 or uids[spec.uid]
                or not finite(spec.generation) or not finite(spec.seat) or spec.seat~=math.floor(spec.seat)
                or spec.seat<0 or spec.seat>15 or seats[spec.seat] then return false,"crew identity or seat" end
        seats[spec.seat],uids[spec.uid]=true,true
        if spec.passengerStatus~=nil and (type(spec.passengerStatus)~="string" or #spec.passengerStatus>512) then
            return false,"passenger status: seat "..spec.seat..", type "..type(spec.passengerStatus)
        end
        if spec.passengerPhase~=nil then
            local phases={outside=true,approach=true,seated=true,exit_pending=true,walkaway=true}
            if (state.carMode~="player" and not state.distributedCrew) or spec.seat==0 and not state.distributedCrew or not phases[spec.passengerPhase]
                    or not finite(spec.passengerOrder) then return false,"passenger phase or order: "..tostring(spec.seat) end
            if spec.passengerPhase=="walkaway" then
                if not finite(spec.exitTicket) or type(spec.exitPoint)~="table" or type(spec.away)~="table" then return false,"passenger exit order" end
                for _,point in ipairs({spec.exitPoint,spec.away}) do
                    if not finite(point.x) or not finite(point.y) or not finite(point.z) then return false,"passenger exit coordinates" end
                end
            end
        end
    end
    if state.route~=nil then
        local route,reason=ProjectALife.DrivingRoute.transfer(state.route)
        if not route then return false,reason end
    end
    return true
end

function M.requestDiagnostics(callback)
    if not M.accepted or not getSpecificPlayer(0) then return false end
    if M.diagnosticRequest then return true end
    local ids,seen={},{}
    for id in pairs(C.bindings) do ids[#ids+1]=id seen[id]=true end
    for id in pairs(M.remote) do if not seen[id] then ids[#ids+1]=id end end
    local panel=ProjectALife.DrivingPanel
    local selected=panel and panel.vehicleId
    table.sort(ids,function(a,b) if a==selected then return b~=selected elseif b==selected then return false end return a<b end)
    local cars={}
    for i=1,math.min(#ids,32) do
        local id=ids[i]
        local b=ProjectALife.DrivingPassengers.source(id) or M.remote[id]
        if b then cars[#cars+1]={vehicleId=id,vehicleIdentity=b.vehicleIdentity,revision=b.revision} end
    end
    if #cars==0 then return false end
    M.diagnosticSerial=(M.diagnosticSerial or 0)+1
    M.diagnosticRequest={serial=M.diagnosticSerial,epoch=M.serverEpoch,at=getTimestampMs(),cars=cars,callback=callback}
    sendClientCommand(getSpecificPlayer(0),"ALifeDrivingMP","diagnostics",{epoch=M.serverEpoch,serial=M.diagnosticSerial,cars=cars})
    return true
end

function M.finishDiagnostics()
    local request=M.diagnosticRequest
    M.diagnosticRequest=nil
    if request and request.callback then request.callback() end
end

function M.receiveDiagnostics(args)
    local request=M.diagnosticRequest
    if not request or not M.accepted or args.epoch~=M.serverEpoch or args.epoch~=request.epoch
            or args.serial~=request.serial or type(args.cars)~="table" or #args.cars>32 then return end
    M.diagnosticCache=M.diagnosticCache or {}
    local requested={}
    for _,entry in ipairs(request.cars) do requested[entry.vehicleId]=entry M.diagnosticCache[entry.vehicleId]=nil end
    for _,entry in ipairs(args.cars) do
        local expected=type(entry)=="table" and requested[entry.vehicleId]
        if expected and expected.vehicleIdentity==entry.vehicleIdentity and expected.revision==entry.revision
                and ProjectALife.DrivingHandoff.validDiagnostic(entry.value) then
            entry.at=getTimestampMs()
            M.diagnosticCache[entry.vehicleId]=entry
        end
    end
    M.finishDiagnostics()
end

function M.clientMessage(module,command,args)
    if module~="ALifeDrivingMP" or not isClient() or not M.transportEnabled() or type(args)~="table" then return end
    if command=="hello" then
        local accepted=args.accepted==true and args.version==D.version and args.protocol==M.protocol and type(args.epoch)=="string"
        if M.serverEpoch and M.serverEpoch~=args.epoch then M.reset() end
        M.accepted,M.serverEpoch=accepted,args.epoch
        local status=accepted and ("MP lab connected: "..D.version) or ("MP lab version mismatch: local "..D.version..", server "..tostring(args.version))
        if M.status~=status then M.status=status C.message(status) end
        return
    end
    if command=="takeover" then ProjectALife.DrivingHandoff.takeover(args) return end
    if command=="diagnostics" then M.receiveDiagnostics(args) return end
    if command~="snapshot" or not M.accepted or args.epoch~=M.serverEpoch or not ProjectALife.DrivingRoute.finite(args.serial)
            or args.serial<=(M.lastSerial or -1) or type(args.cars)~="table" or #args.cars>32 then return end
    local seen,states={},{}
    for _,state in ipairs(args.cars) do
        local valid,reason=M.validState(state)
        if not valid or seen[state.vehicleId] then
            M.reject("snapshot",type(state)=="table" and state.vehicleId,reason or "duplicate car",args.serial)
            return
        end
        seen[state.vehicleId]=true
        state.diagnostics=nil
        local car=getVehicleById(state.vehicleId)
        if not car or not state.vehicleIdentity or state.vehicleIdentity==ProjectALife.DrivingFleet.vehicleIdentity(car) then states[#states+1]=state end
    end
    seen={} for _,state in ipairs(states) do seen[state.vehicleId]=true end
    M.lastSerial,M.receivedAt=args.serial,getTimestampMs()
    local remove={}
    for id in pairs(M.remote) do if not seen[id] then remove[id]=true end end
    local passengers=ProjectALife.DrivingPassengers
    for id in pairs(passengers and passengers.states or {}) do if not seen[id] then remove[id]=true end end
    for id in pairs(remove) do
        M.remove(id)
        if passengers and passengers.remove then passengers.remove(id,C.sessions[id]~=nil or C.sleeping[id]~=nil) end
        if not C.sessions[id] and not C.sleeping[id] then C.bindings[id]=nil C.allowRiders[id]=nil end
        if M.diagnosticCache then M.diagnosticCache[id]=nil end
    end
    local player=getSpecificPlayer(0)
    for _,state in ipairs(states) do
        local id=state.vehicleId
        state.snapshotSerial=args.serial
        M.cleanupSeen=M.cleanupSeen or {}
        if state.cleanupRevision==state.revision and state.cleanupRevision>(M.cleanupSeen[id] or -1) then
            M.cleanupSeen[id]=state.cleanupRevision
            local binding=C.bindings[id]
            if not binding or binding.revision<=state.cleanupRevision then
                ProjectALife.DrivingHandoff.drop(id)
                M.remove(id)
                if state.distributedCrew~=true and state.phase=="attached" then M.cleanupSeats(id,state,binding) end
                local panel=ProjectALife.DrivingPanel
                if panel and panel.observeRoute and state.route and #state.route>0 then panel.observeRoute(state) end
            end
        end
        C.carModes=C.carModes or {} C.modeRequests=C.modeRequests or {}
        local oldRequest=C.modeRequests[id]
        if oldRequest and state.pendingMode and oldRequest.token==state.pendingMode.token then state.pendingMode.retryAt=oldRequest.retryAt end
        C.carModes[id]=state.carMode C.modeRequests[id]=state.pendingMode
        local preparing=C.sleeping[id] and C.sleeping[id].offerToken~=nil
        local localControl=player and (state.controller==player:getOnlineID() or state.claimable==true)
            and (C.sessions[id]~=nil or preparing or state.phase=="attached"
                or C.pending[id] and C.pending[id].command=="getIn")
        if player and state.carMode=="player" then
            if C.sessions[id] or C.sleeping[id] then ProjectALife.DrivingHandoff.drop(id) end
            local old=M.remote[id]
            if old and old.carMode~="player" then M.remove(id) end
            M.remote[id]=state
            C.bindings[id]={vehicleId=id,crew=state.crew,revision=state.revision,status=state.status,remote=true}
        elseif player and not localControl then
            if C.sessions[id] or C.sleeping[id] or C.bindings[id] and not C.bindings[id].remote then ProjectALife.DrivingHandoff.drop(id,state.distributedCrew==true) end
            local old=M.remote[id]
            state.members,state.hold=old and old.members or {},old and old.hold
            M.remote[id]=state
            C.bindings[id]={vehicleId=id,crew=state.crew,revision=state.revision,remote=true}
            C.allowRiders[id]=state.allowRiders==true
            local panel=ProjectALife.DrivingPanel
            if panel and panel.observeRoute then panel.observeRoute(state) end
            local ok,reason=pcall(M.refresh,state)
            if not ok then ProjectALife.DrivingLog.add("MP observer transition: "..tostring(reason)) end
        elseif player then
            M.remove(id,state.distributedCrew==true)
            local binding,session=C.bindings[id],C.sessions[id]
            if binding and session and not session.reloadWaiting and state.controlToken==session.token
                    and state.controlTrip==(session.trip or 0) and state.vehicleIdentity==binding.vehicleIdentity
                    and state.revision>binding.revision then
                binding.crew,binding.revision=state.crew,state.revision
                binding.status=state.status
            end
            if state.phase=="attached" and not C.sessions[id] and not C.sleeping[id] then
                C.bindings[id]={vehicleId=id,crew=state.crew,revision=state.revision,status=state.status}
            end
        end
        if ProjectALife.DrivingPassengers and ProjectALife.DrivingPassengers.accept then ProjectALife.DrivingPassengers.accept(state) end
        C.allowRiders[id]=state.allowRiders==true
        if C.bindings[id] then
            C.bindings[id].attackEligible=state.attackEligible==true
            C.bindings[id].retainCrew=state.retainCrew==true
            if C.sessions[id] then C.sessions[id].retainCrew=state.retainCrew==true end
            C.bindings[id].terrainProbe=state.terrainProbe
            C.bindings[id].distributedCrew=state.distributedCrew==true
            C.bindings[id].crewOperation=state.crewOperation
            C.bindings[id].vehicleIdentity=state.vehicleIdentity or C.bindings[id].vehicleIdentity
            ProjectALife.DrivingFleet.rememberVehicle(C.bindings[id],getVehicleById(id))
        end
    end
end

function M.syncObservers()
    for _,state in pairs(M.remote) do
        for _,member in pairs(state.members or {}) do
            ProjectALife.DrivingProtection.sync(member)
        end
    end
end

function M.clientTick()
    if not isClient() or not M.transportEnabled() then return end
    local now=getTimestampMs()
    if M.diagnosticRequest and (now-M.diagnosticRequest.at>=2000 or M.diagnosticRequest.epoch~=M.serverEpoch) then M.finishDiagnostics() end
    if M.enabled() then ProjectALife.DrivingHandoff.clientTick(now) end
    if now>=(M.helloAt or 0) and getSpecificPlayer(0) then
        M.helloAt=now+(M.accepted and 5000 or 2000)
        sendClientCommand(getSpecificPlayer(0),"ALifeDrivingMP","hello",{protocol=M.protocol,version=D.version})
    end
    if M.receivedAt and now-M.receivedAt>6000 then M.reset() return end
    local ok,err=pcall(M.syncObservers)
    if not ok and now>=(M.errorAt or 0) then
        M.errorAt=now+5000
        ProjectALife.DrivingLog.add("MP observer positioning: "..tostring(err))
    end
    if now<(M.refreshAt or 0) then return end
    M.refreshAt=now+100
    for _,state in pairs(M.remote) do
        local ok,err=true,nil
        if state.carMode~="player" then ok,err=pcall(M.refresh,state) end
        if not ok and now>=(M.errorAt or 0) then
            M.errorAt=now+5000
            ProjectALife.DrivingLog.add("MP observer refresh: "..tostring(err))
        end
    end
end

Events.OnServerCommand.Add(M.clientMessage)
if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDrivingMultiplayerClient", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeDrivingMultiplayerClient", M.clientTick) or M.clientTick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:M.clientTick", M.clientTick) or M.clientTick) end
Events.OnDisconnect.Add(M.reset)
