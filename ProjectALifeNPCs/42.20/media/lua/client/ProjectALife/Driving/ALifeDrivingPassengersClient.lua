require "ProjectALife/Driving/ALifeDrivingPassengers"
require "ProjectALife/Driving/ALifeDrivingCarMode"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingLifecycle"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local Q=ProjectALife.DrivingPassengers
local U=ProjectALife.DrivingCarMode
local C,D,E=ProjectALife.DrivingDemoClient,ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
local L,M=ProjectALife.DrivingLifecycle,ProjectALife.DrivingMultiplayer
Q.clients={}
Q.states={}
Q.seatCars={}

function Q.unindexSeats(id)
    for _,spec in ipairs(Q.states[id] and Q.states[id].crew or {}) do
        if Q.seatCars[spec.uid]==id then Q.seatCars[spec.uid]=nil end
    end
end

function Q.validState(state)
    if state.distributedCrew~=true then return state.distributedCrew==nil or state.distributedCrew==false end
    if type(state.crewOperation)~="string" or #state.crewOperation<1 or #state.crewOperation>160
            or type(state.vehicleIdentity)~="string" or state.carMode=="player" then return false end
    for _,spec in ipairs(state.crew or {}) do
        if spec.crewOperation~=state.crewOperation or spec.crewRevision~=state.revision
                or spec.crewVehicleIdentity~=state.vehicleIdentity then return false end
    end
    return true
end

function Q.accept(state)
    if not Q.validState(state) then return false end
    Q.unindexSeats(state.vehicleId)
    if state.distributedCrew==true then
        Q.states[state.vehicleId]=state
        for _,spec in ipairs(state.crew or {}) do
            if spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending" then Q.seatCars[spec.uid]=state.vehicleId Q.seatLatch=true end
        end
    elseif Q.states[state.vehicleId] then Q.states[state.vehicleId]=nil Q.clear(state.vehicleId) end
    return true
end

function Q.source(id)
    return Q.states[id] or C.bindings[id]
end

function Q.state(id)
    return Q.source(id)
end

function Q.currentState(id)
    local b=Q.source(id)
    local control,localBinding=C.sessions[id],C.bindings[id]
    if not b or not b.distributedCrew or not Q.validState(b) then return end
    if control and control.distributedCrew and control.token~=b.crewOperation then return end
    if localBinding and localBinding.distributedCrew and (localBinding.revision or 0)>(b.revision or 0) then return end
    return b
end

function Q.collisionSeat(npc)
    if not isClient() or not M.accepted or not npc or npc:isDead() then return end
    local data=npc:getModData()
    local uid,generation=data.ProjectALifeUID,data.ProjectALifeGeneration
    if data.ProjectALifeOwned~=true or not uid or generation==nil then return end
    local id=Q.seatCars[uid]
    local b=id and Q.currentState(id)
    local spec=Q.spec(b,uid,generation)
    local car=b and getVehicleById(id)
    if not spec or spec.deathGeneration~=nil or spec.passengerPhase~="seated" and spec.passengerPhase~="exit_pending"
            or not L.loaded(car) or not Q.validOperation(b,car,spec) or not car:isSeatInstalled(spec.seat) then return end
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    local actor=read and read(uid)
    if actor and (actor.generation~=generation or actor.lifecycle~="active") then return end
    local animation=ProjectALife.AnimationClient
    local announced=animation and animation.announcedOnline and animation.announcedOnline["uid:"..uid..":"..generation]
    if announced~=nil and npc:getOnlineID()~=announced then return end
    local native=npc:getVehicle()
    if native and native~=car then return end
    local seat=car:getSeat(npc)
    if seat>=0 and seat~=spec.seat then return end
    return spec,car
end

function Q.restoreSeat(m,spec,b,now)
    local npc,car,seat=m.npc,m.vehicle,m.seat or 0
    if Q.currentState(car:getId())~=b or not Q.validOperation(b,car,spec)
            or spec.seat~=seat or spec.uid~=m.uid or spec.generation~=m.generation
            or spec.passengerPhase~="seated" and spec.passengerPhase~="exit_pending"
            or spec.deathGeneration~=nil or not L.loaded(car) or not M.same(npc,spec)
            or D.findNpc(m.uid,m.generation)~=npc or not car:isSeatInstalled(seat) then return false end
    if Seats.vehicle(npc) and Seats.vehicle(npc)~=car or car:getCharacter(seat) and car:getCharacter(seat)~=npc then return false end
    local brakes=ProjectALife.DrivingBrakeRelease
    if brakes and brakes.holding(car,npc) then return true end
    local seated=Seats.vehicle(npc)==car and car:getCharacter(seat)==npc
    if not seated then
        local otherSeat=car:getSeat(npc)
        if otherSeat>=0 and otherSeat~=seat or not car:getCharacter(seat) and car:isSeatOccupied(seat) then return false end
        if not car:getCharacter(seat) then
            if not Seats.enter(car,seat,npc,car) then return false end
        else Seats.attach(car,npc,seat) end
        car:setCharacterPosition(npc,seat,"inside")
        E.seated(npc)
        m.seatRepairs=(m.seatRepairs or 0)+1
        if now>=(m.seatRepairNoticeAt or 0) then
            m.seatRepairNoticeAt=now+5000
            local owner=npc:getOwnerPlayer()
            ProjectALife.DrivingLog.add("Seat synchronized: car="..car:getId().." uid="..m.uid.." seat="..seat
                .." nativeOwner="..tostring(owner and owner:getOnlineID() or -1).." physics="..tostring(car:getNetPlayerId())
                .." operation="..b.crewOperation.." repairs="..m.seatRepairs)
        end
    end
    m.boarded,m.observer=true,false
    npc:setVariable("ALifeDrivingSeated",true)
    ProjectALife.DrivingProtection.sync(m)
    return true
end

function Q.keepsSeat(m)
    local car=m.vehicle
    local b=Q.source(car:getId())
    local spec=Q.spec(b,m.uid,m.generation)
    return spec and spec.seat==m.seat and (spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending")
        and (U.player(car:getId()) or Q.validOperation(b,car,spec)) and L.loaded(car)
        and getVehicleById(car:getId())==car and M.same(m.npc,spec) and D.findNpc(m.uid,m.generation)==m.npc
        and Seats.vehicle(m.npc)==car and car:getCharacter(m.seat)==m.npc
end

function Q.release(m,force)
    L.forget(m)
    if not L.identity(m.npc,m.uid,m.generation) then return end
    if m.walkAction and (not isClient() or ProjectALife.DrivingHandoff.owner(m.npc,getSpecificPlayer(0))) then D.stopActor(m) end
    local control=C.sessions[m.vehicle:getId()]
    if not force and control and control.distributedCrew and control.vehicle==m.vehicle
            and M.same(m.npc,m) and D.findNpc(m.uid,m.generation)==m.npc
            and Seats.vehicle(m.npc)==m.vehicle and m.vehicle:getCharacter(m.seat)==m.npc then
        local spec=Q.spec(Q.source(m.vehicle:getId()),m.uid,m.generation)
        local leaving=spec and spec.crewOperation==control.token and (spec.passengerPhase=="walkaway" or spec.passengerPhase=="outside")
        for _,member in ipairs(D.members(control)) do
            if not leaving and member.npc==m.npc and member.uid==m.uid and member.generation==m.generation
                    and (member.seat or 0)==m.seat then return end
        end
    end
    if not force and Q.keepsSeat(m) then return end
    local b=Q.currentState(m.vehicle:getId())
    local spec=Q.spec(b,m.uid,m.generation)
    if spec and Q.validOperation(b,m.vehicle,spec) and spec.seat==m.seat
            and (spec.passengerPhase=="walkaway" or spec.passengerPhase=="outside")
            and Seats.vehicle(m.npc)==m.vehicle and m.vehicle:getCharacter(m.seat)==m.npc then
        Seats.exit(m.vehicle,m.npc)
    end
    M.releaseMember(m,force)
end

function Q.reconcileSession(s,now)
    if not isClient() or not s.distributedCrew or not s.seated or s.exitAt or s.parkedAt then return true end
    local b=Q.currentState(s.vehicle:getId())
    for _,m in ipairs(D.members(s)) do
        local spec=Q.spec(b,m.uid,m.generation)
        if m.boarded and (Seats.vehicle(m.npc)~=s.vehicle or s.vehicle:getCharacter(m.seat or 0)~=m.npc)
                and M.same(m.npc,m) and D.findNpc(m.uid,m.generation)==m.npc
                and (not spec or spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending") then
            if not b or not spec or not Q.restoreSeat(m,spec,b,now) then
                L.suspend(C,s,true,"Reserved crew seat is synchronizing")
                return false
            end
        end
    end
    return true
end

function Q.clear(id,preserve)
    for _,m in pairs(Q.clients[id] or {}) do
        if preserve and M.same(m.npc,m) and Seats.vehicle(m.npc)==m.vehicle and m.vehicle:getCharacter(m.seat)==m.npc then
            L.forget(m)
        else Q.release(m,not preserve) end
    end
    Q.clients[id]=nil
end

function Q.remove(id,preserve)
    Q.unindexSeats(id)
    Q.states[id]=nil
    Q.clear(id,preserve)
end

function Q.send(m,spec,action,arrival)
    local args={vehicleId=m.vehicle:getId(),uid=m.uid,generation=m.generation,seat=m.seat,
        order=spec.passengerOrder,action=action,arrival=arrival,ticket=spec.exitTicket,
        position={x=m.npc:getX(),y=m.npc:getY(),z=m.npc:getZ()},epoch=M.serverEpoch,
        crewOperation=spec.crewOperation,revision=spec.crewRevision,vehicleIdentity=spec.crewVehicleIdentity}
    if isClient() then sendClientCommand(getSpecificPlayer(0),"ALifeDrivingMP","passenger",args)
    else Q.arrival(C,getSpecificPlayer(0),args) end
end

function Q.present(m,spec,now)
    local npc,car=m.npc,m.vehicle
    local seated=spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending"
    local owned=not isClient() or ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0))
    if seated then
        local b=Q.currentState(car:getId())
        if b and not Q.restoreSeat(m,spec,b,now) then return end
        if ProjectALife.DrivingBrakeRelease and ProjectALife.DrivingBrakeRelease.holding(car,npc) then
            ProjectALife.DrivingProtection.sync(m)
            return
        end
        local control=C.sessions[m.vehicle:getId()]
        if control and control.distributedCrew and control.token==spec.crewOperation then
            if m.held then L.forget(m) m.held=nil end
            m.phase,m.boarded,m.observer="controlled",true,false
            return
        end
        if m.phase~="seated" then
            D.stopActor(m)
            E.clear(npc,true)
            if m.phase=="approach" then C.doorSound(m,"Open",m.entrySeat) C.doorSound(m,"Close",m.entrySeat) end
        end
        if owned and (Seats.vehicle(npc)~=car or car:getCharacter(m.seat)~=npc) then
            local player=getSpecificPlayer(0)
            local physics=not isClient() or car:isLocalPhysicSim() and player and car:getNetPlayerId()==player:getOnlineID()
            if isClient() and not physics and not car:getCharacter(m.seat) then
                D.stopActor(m)
                if Seats.enter(car,m.seat,npc,car) then
                    car:setCharacterPosition(npc,m.seat,"inside")
                    E.seated(npc)
                    m.observer=false
                else m.observer=true end
                m.boarded=true
            else
                m.boarded=false
                ProjectALife.DrivingBoarding.seat(m)
            end
        end
        m.phase,m.boarded,m.observer="seated",true,not b and (m.observer==true or (isClient() and not owned))
        npc:setVariable("ALifeDrivingSeated",true)
        if not m.held then D.hold(m) m.held=true end
        ProjectALife.DrivingProtection.sync(m)
        return
    end
    if not owned then return end
    if spec.passengerPhase=="walkaway" then
        if not spec.exitPoint or not spec.away then return end
        if m.exitOrder~=spec.passengerOrder or m.exitTicket~=spec.exitTicket or m.exitOperation~=spec.crewOperation then
            if m.walkAction then D.stopActor(m) end
            m.walkAction,m.walkTarget,m.walkPhase,m.walkAwayProgress=nil,nil,nil,nil
            m.exitOrder,m.exitTicket,m.exitOperation=spec.passengerOrder,spec.exitTicket,spec.crewOperation
        end
        if m.phase~="walkaway" then
            Q.release(m)
            m.phase,m.boarded,m.observer="walkaway",false,false
            local p=spec.exitPoint
            npc:setX(p.x) npc:setY(p.y) npc:setZ(p.z)
            if type(npc.setNextX)=="function" then npc:setNextX(p.x) npc:setNextY(p.y) end
            if type(npc.setLastX)=="function" then npc:setLastX(p.x) npc:setLastY(p.y) end
            m.walkAction,m.walkTarget=nil,nil
            D.hold(m) m.held=true
            C.doorSound(m,"Open") C.doorSound(m,"Close")
        end
        if not m.walkAction then E.walk(m,spec.away) end
        local arrived,reason=E.walked(m)
        if reason then return reason end
        if arrived and now>=(m.sendAt or 0) then m.sendAt=now+750 Q.send(m,spec,"away") end
        return
    end
    if spec.passengerPhase~="approach" then return end
    if not m.held then m.phase="approach" D.stopActor(m) D.hold(m) m.held=true end
    if D.speed(car)>0.15 then
        if m.walkAction then D.stopActor(m) m.walkAction,m.walkTarget=nil,nil end
        m.boardPendingAt,m.boardArrival=nil,nil
        return
    end
    if m.carX and (car:getX()-m.carX)^2+(car:getY()-m.carY)^2>1 then
        D.stopActor(m) m.walkAction,m.walkTarget,m.boardPendingAt,m.boardArrival=nil,nil,nil,nil
    end
    m.carX,m.carY=car:getX(),car:getY()
    ProjectALife.DrivingBoarding.approach(m,now,function(arrival) Q.send(m,spec,"arrive",arrival) end)
end

function Q.refresh(id,now)
    local car,b=getVehicleById(id),Q.source(id)
    local control,localBinding=C.sessions[id],C.bindings[id]
    if control and control.distributedCrew and (not b or not b.distributedCrew or control.token~=b.crewOperation
            or localBinding and localBinding.distributedCrew and (localBinding.revision or 0)>(b.revision or 0)) then
        Q.clear(id,true)
        return
    end
    if not b or not U.player(id) and not b.distributedCrew or not L.loaded(car)
            or b.vehicleIdentity and b.vehicleIdentity~=ProjectALife.DrivingFleet.vehicleIdentity(car) then Q.clear(id) return end
    local members=Q.clients[id] or {}
    Q.clients[id]=members
    local keep={}
    for _,spec in ipairs(b.crew) do
        local phase=spec.passengerPhase
        local seated=phase=="seated" or phase=="exit_pending"
        local npc=D.findNpc(spec.uid,spec.generation)
        if (U.player(id) or Q.validOperation(b,car,spec)) and phase and phase~="outside" and M.same(npc,spec) and car:isSeatInstalled(spec.seat)
                and (not Seats.vehicle(npc) or Seats.vehicle(npc)==car)
                and (not car:getCharacter(spec.seat) or car:getCharacter(spec.seat)==npc)
                and (seated or not isClient() or ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0))) then
            keep[spec.uid]=true
            local m=members[spec.uid]
            if m and (m.npc~=npc or m.generation~=spec.generation or m.seat~=spec.seat or m.vehicle~=car
                    or m.order~=spec.passengerOrder and phase=="approach") then Q.release(m) m=nil end
            if not m then
                m={npc=npc,vehicle=car,uid=spec.uid,generation=spec.generation,seat=spec.seat,manual=true}
                members[spec.uid]=m
            end
            m.order=spec.passengerOrder
            if now>=(m.retryAt or 0) then
                local ok,err=pcall(Q.present,m,spec,now)
                if not ok or err then
                    m.retryAt=now+1500
                    D.stopActor(m) m.walkAction,m.walkTarget,m.boardPendingAt=nil,nil,nil
                    if now>=(m.noticeAt or 0) then
                        m.noticeAt=now+5000
                        ProjectALife.DrivingLog.add("Passenger "..spec.uid.." will retry: "..tostring(err))
                    end
                end
            end
        end
    end
    for uid,m in pairs(members) do if not keep[uid] then Q.release(m) members[uid]=nil end end
    local crowd={} for _,m in pairs(members) do crowd[#crowd+1]=m end
    E.crowd(crowd)
end

function C.setCarMode(id,mode)
    if not id or (C.pending[id] and mode~="cancel") or not getVehicleById(id) then return end
    if not D.enabled() or not D.sessionAllowed() then C.message("Enable the driving lab for this session first.",id) return end
    if isClient() then
        if not M.accepted then C.message("Waiting for a matching driving-lab connection to the host.",id) return end
        C.vehicleRequest(id,"carMode",{mode=mode,revision=C.bindings[id] and C.bindings[id].revision})
    else
        local err=U.request(C,getVehicleById(id),mode)
        if not err then
            C.bindings[id]=C.bindings[id] or {vehicleId=id,crew={},revision=1}
            ProjectALife.DrivingFleet.rememberVehicle(C.bindings[id],getVehicleById(id))
            U.advance(C,id,getVehicleById(id))
        end
        C.message(err or "Car mode updated; any pending transition is shown in the status box.",id)
    end
end

function C.passengerOrder(id,action,uid,generation)
    if not id or C.pending[id] or not getVehicleById(id) then return end
    if not D.enabled() or not D.sessionAllowed() then C.message("Enable the driving lab for this session first.",id) return end
    if isClient() then C.vehicleRequest(id,"passengerOrder",{action=action,uid=uid,generation=generation,revision=C.bindings[id] and C.bindings[id].revision})
    else C.message(Q.order(C,getVehicleById(id),action,uid,generation) or "Passenger order saved.",id) end
    return true
end

function Q.keepSeated()
    if not isClient() then return end
    local player=getSpecificPlayer(0)
    local H=ProjectALife.DrivingHandoff
    if not player or not H then return end
    local now=getTimestampMs()
    for id in pairs(Q.states) do
        local state=Q.currentState(id)
        if state then
            local car=getVehicleById(id)
            if L.loaded(car) then
                local members=Q.clients[id] or {}
                Q.clients[id]=members
                for _,spec in ipairs(state.crew or {}) do
                    local phase=spec.passengerPhase
                    local npc=D.findNpc(spec.uid,spec.generation)
                    if (phase=="seated" or phase=="exit_pending") and M.same(npc,spec)
                            and (not Seats.vehicle(npc) or Seats.vehicle(npc)==car)
                            and (H.inSeat(car,npc,spec.seat) or not car:getCharacter(spec.seat)) then
                        local m=members[spec.uid]
                        if not m or m.npc~=npc or m.generation~=spec.generation or m.seat~=spec.seat then
                            m={npc=npc,vehicle=car,uid=spec.uid,generation=spec.generation,seat=spec.seat,manual=true}
                            members[spec.uid]=m
                        end
                        if Q.restoreSeat(m,spec,state,now) then
                            m.phase="seated"
                            local control=C.sessions[id]
                            if not control and not m.held then D.stopActor(m) D.hold(m) m.held=true end
                        end
                    end
                end
            end
        end
    end
end

function Q.clientTick()
    local now=getTimestampMs()
    if not isClient() then Q.safeTick(C) end
    Q.keepSeated()
    for id in pairs(Q.clients) do local b=Q.source(id) if not b or not U.player(id) and not b.distributedCrew then Q.clear(id) end end
    for id,request in pairs(C.modeRequests or {}) do
        local s=C.sessions[id]
        if request.stage=="reboard" then
            local b=C.bindings[id]
            if b and not b.remote and not s and not C.sleeping[id] and not C.pending[id] and now>=(request.retryAt or 0) then
                request.retryAt=now+1500
                C.departures[id]=nil
                C.getIn(id,request.token)
            end
        elseif not U.player(id) and s and not s.exitRequested and not s.exitAt then C.departures[id]=nil C.getOut(id) end
    end
    for _,members in pairs(Q.clients) do for _,m in pairs(members) do if m.boarded then ProjectALife.DrivingProtection.sync(m) end end end
    if now<(Q.clientAt or 0) then return end
    Q.clientAt=now+100
    for id in pairs(C.bindings) do if U.player(id) then Q.refresh(id,now) end end
    for id in pairs(Q.states) do Q.refresh(id,now) end
    for id in pairs(Q.clients) do local b=Q.source(id) if not b or not U.player(id) and not b.distributedCrew then Q.clear(id) end end
end

function Q.reset()
    for id in pairs(Q.clients) do Q.clear(id) end
    C.carModes,C.modeRequests={},{}
    Q.states,Q.seatCars={},{}
    Q.seatLatch=false
end

function Q.clientSafeTick()
    local ok,err=pcall(Q.clientTick)
    if not ok and getTimestampMs()>=(Q.clientErrorAt or 0) then
        Q.clientErrorAt=getTimestampMs()+5000
        ProjectALife.DrivingLog.add("Passenger synchronization deferred: "..tostring(err))
    end
end

Events.OnDisconnect.Add(Q.reset)
