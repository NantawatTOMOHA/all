local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local Q={jobs={}}
ProjectALife.DrivingPassengers=Q
require "ProjectALife/Driving/ALifeDrivingCarMode"
local U=ProjectALife.DrivingCarMode

function Q.change(spec,phase)
    if spec.passengerPhase==phase then return end
    Q.serial=(Q.serial or 0)+1
    spec.passengerPhase,spec.passengerOrder=phase,Q.serial
    spec.passengerStatus=nil
    ProjectALife.DrivingMultiplayer.broadcastAt=0
end

function Q.spec(binding,uid,generation)
    for _,s in ipairs(binding and binding.crew or {}) do if s.uid==uid and s.generation==generation then return s end end
end

function Q.validOperation(binding,car,spec)
    return binding and binding.distributedCrew==true and not U.player(car:getId())
        and type(binding.crewOperation)=="string" and binding.crewOperation~=""
        and binding.vehicleIdentity==ProjectALife.DrivingFleet.vehicleIdentity(car)
        and spec and spec.crewOperation==binding.crewOperation and spec.crewRevision==binding.revision
        and spec.crewVehicleIdentity==binding.vehicleIdentity
end

function Q.rebind(o,car,session)
    local b=o.bindings[car:getId()]
    if not b or not session or type(session.token)~="string" or U.player(car:getId()) then return false end
    local identity=ProjectALife.DrivingFleet.vehicleIdentity(car)
    if type(identity)~="string" or b.vehicleIdentity and b.vehicleIdentity~=identity then return false end
    b.vehicleIdentity=identity
    local changed=b.distributedCrew~=true or b.crewOperation~=session.token
    b.distributedCrew,session.distributedCrew=true,true
    b.crewOperation=session.token
    for _,spec in ipairs(b.crew) do
        if spec.crewOperation~=session.token or spec.crewRevision~=b.revision or spec.crewVehicleIdentity~=b.vehicleIdentity then
            changed=true
            Q.serial=(Q.serial or 0)+1
            spec.passengerOrder=Q.serial
            spec.crewOperation,spec.crewRevision,spec.crewVehicleIdentity=session.token,b.revision,b.vehicleIdentity
        end
    end
    if changed then ProjectALife.DrivingMultiplayer.broadcastAt=0 end
    return true
end

function Q.begin(o,car,session,command,members)
    if command~="board" and command~="exit" then return false end
    if not Q.rebind(o,car,session) then return false end
    local b=o.bindings[car:getId()]
    for _,spec in ipairs(b.crew) do
        local selected=not members
        for _,m in ipairs(members or {}) do if m.uid==spec.uid and m.generation==spec.generation then selected=true break end end
        if selected then
        local npc=ProjectALife.DrivingDemo.findNpc(spec.uid,spec.generation)
        local seated=npc and Seats.vehicle(npc)==car and car:getCharacter(spec.seat)==npc
        if command=="board" then
            if not ProjectALife.DrivingFleet.dead(spec,npc) then
                Q.change(spec,seated and "seated" or "approach")
            end
        elseif spec.passengerPhase~="walkaway" and spec.passengerPhase~="outside" then
            Q.change(spec,(seated or spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending") and "exit_pending" or "outside")
        end
        end
    end
    Q.hold(o,car,b)
    return true
end

function Q.complete(binding,phase)
    if not binding or not binding.crew or #binding.crew==0 then return false end
    for _,spec in ipairs(binding.crew) do
        if spec.passengerPhase~=phase then return false end
    end
    return true
end

function Q.cancelSession(o,session)
    if not session or not session.distributedCrew then return end
    local car=session.vehicle
    local id=car and car:getId() or session.vehicleId
    if not id then return end
    local b=o.bindings[id]
    if b and b.crewOperation==session.token then
        b.distributedCrew,b.crewOperation=nil,nil
        for _,spec in ipairs(b.crew) do
            spec.crewOperation,spec.crewRevision,spec.crewVehicleIdentity=nil,nil,nil
            spec.exitPoint,spec.away=nil,nil
            spec.passengerPhase,spec.passengerOrder,spec.passengerStatus=nil,nil,nil
        end
        ProjectALife.DrivingMultiplayer.broadcastAt=0
        if isServer() then
            car=car or getVehicleById(id) or Q.jobs[id] and Q.jobs[id].vehicle
            if car then Q.hold(o,car,b) end
        end
    end
    if isClient() and Q.states and Q.states[id] and Q.states[id].crewOperation==session.token then
        Q.remove(id)
    end
end

function Q.syncSession(session,binding)
    if not session or not binding or not session.distributedCrew or binding.crewOperation~=session.token then return 0,false end
    local count=0
    for _,m in ipairs(ProjectALife.DrivingDemo.members(session)) do
        local spec=Q.spec(binding,m.uid,m.generation)
        if spec and spec.seat==(m.seat or 0) and Q.validOperation(binding,session.vehicle,spec) then
            m.distributedPhase,m.distributedOrder=spec.passengerPhase,spec.passengerOrder
            if m~=session and (spec.passengerPhase=="approach" or spec.passengerPhase=="walkaway") then m.phase=spec.passengerPhase end
            if spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending" then
                count=count+1
                if Seats.vehicle(m.npc)==session.vehicle and session.vehicle:getCharacter(m.seat or 0)==m.npc then
                    m.boarded,m.boardApproved,m.boardPendingAt=true,nil,nil
                    if m~=session then m.phase="seated" end
                elseif not isServer() then m.boardApproved=true end
            elseif spec.passengerPhase=="walkaway" or spec.passengerPhase=="outside" then
                m.boarded,m.boardApproved=false,nil
            end
        end
    end
    return count,Q.complete(binding,"outside")
end

function Q.authority(o,car,binding,driverBoarded)
    local s=o.sessions and o.sessions[car:getId()]
    if not isServer() or not s or not s.distributedCrew or s.token~=binding.crewOperation or not s.player then return end
    if s.exitAt or s.parkedAt or s.phase=="crewexit" or s.phase=="walkaway" then return end
    local count=Q.syncSession(s,binding)
    if count>0 and (not s.authorityGranted or driverBoarded) then
        car:authorizationServerOnSeat(s.player,false)
        car:authorizationServerOnSeat(s.player,true)
        s.authorityGranted=true
    end
    if not s.entryComplete and Q.complete(binding,"seated") then s.phase="boarding" end
end

function Q.member(car,spec)
    local npc=ProjectALife.DrivingDemo.findNpc(spec.uid,spec.generation)
    if not npc or ProjectALife.DrivingFleet.dead(spec,npc) then return end
    return {npc=npc,vehicle=car,uid=spec.uid,generation=spec.generation,seat=spec.seat,manual=true}
end

function Q.status(car,spec,reason)
    if type(reason)~="string" or reason=="" then reason=nil end
    if spec.passengerStatus==reason then return end
    spec.passengerStatus=reason
    ProjectALife.DrivingMultiplayer.broadcastAt=0
    if reason and getTimestampMs()>=(spec.passengerNoticeAt or 0) then
        spec.passengerNoticeAt=getTimestampMs()+5000
        ProjectALife.DrivingLog.add("Car "..car:getId().." passenger "..spec.uid..": "..reason)
    end
end

function Q.recover(car,spec,actor)
    if isClient() or spec.passengerPhase~="seated" and spec.passengerPhase~="exit_pending" then return end
    if not actor then return "Waiting for the passenger's A-Life record." end
    if actor.lifecycle=="dead" or spec.deathGeneration then return "Passenger died; releasing the attachment." end
    if actor.generation<spec.generation then return "Waiting for the current passenger identity." end
    if actor.lifecycle=="dormant" then
        local now=getTimestampMs()
        local registry,spawn=ProjectALife.ActorRegistry,ProjectALife.SpawnService
        if spawn and registry.update and now>=(spec.passengerRestoreAt or 0) then
            spec.passengerRestoreAt=now+2000
            local restored=registry.update(spec.uid,actor.revision,function(record)
                record.worldPosition={x=car:getX(),y=car:getY(),z=car:getZ()}
            end)
            if restored then
                local request,reason=spawn.request(spec.uid,ProjectALife.DrivingLifecycle.operation("passenger-reload",car:getId(),now),
                    "passenger-reload:"..car:getId()..":"..actor.generation,5000)
                if not request then return "A-Life passenger recovery will retry: "..tostring(reason) end
            end
        end
        return "Restoring passenger through A-Life; the exit order is kept."
    end
    if actor.lifecycle~="active" then return "Waiting for A-Life to finish restoring the passenger." end
end

function Q.occupied(binding)
    for _,s in ipairs(binding and binding.crew or {}) do
        if s.passengerPhase and s.passengerPhase~="outside" then return true end
    end
    return false
end

function Q.order(o,car,command,uid,generation)
    local id=car:getId()
    if not U.player(id) then return "This car is not in Player drives mode." end
    local b=o.bindings[id]
    if not b then return "Attach NPC passengers first." end
    if command=="board" then
        if o.modeRequests and o.modeRequests[id] then return "Finish or cancel the pending mode change first." end
        if ProjectALife.DrivingDemo.speed(car)>0.15 then return "Stop the car before boarding passengers." end
    end
    local found=false
    for _,spec in ipairs(b.crew) do
        if not uid or spec.uid==uid and spec.generation==generation then
            found=true
            local phase=spec.passengerPhase
            if command=="board" and not ProjectALife.DrivingFleet.dead(spec) then
                if not phase or phase=="outside" then Q.change(spec,"approach") end
            elseif command=="exit" or command=="detach" then
                if phase=="seated" or phase=="exit_pending" then Q.change(spec,"exit_pending")
                elseif phase~="walkaway" then Q.change(spec,"outside") end
                if command=="detach" then spec.detaching=true end
            elseif command=="cancelBoard" and phase=="approach" then Q.change(spec,"outside") end
        end
    end
    if not found then return "That NPC attachment changed. Refresh the crew list." end
    b.status=command=="board" and "Passengers approach and board individually. The driver's seat stays free."
        or "Passenger exits wait for the car to stop and the door to be clear."
    Q.hold(o,car,b)
end

function Q.arrival(o,player,args)
    local car=getVehicleById(args.vehicleId)
    local b=o.bindings[args.vehicleId]
    local spec=Q.spec(b,args.uid,args.generation)
    if not car or not spec or spec.seat~=args.seat or spec.passengerOrder~=args.order then return end
    local distributed=Q.validOperation(b,car,spec)
    if distributed then
        if args.crewOperation~=spec.crewOperation or args.revision~=b.revision or args.vehicleIdentity~=b.vehicleIdentity then return end
    elseif not U.player(args.vehicleId) or spec.seat==0 then return end
    local m=Q.member(car,spec)
    if not m then return end
    local D,E=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
    if isServer() and not ProjectALife.DrivingHandoff.owner(m.npc,player) then return end
    if args.action=="arrive" and spec.passengerPhase=="approach" then
        if D.speed(car)>0.15 or not car:isSeatInstalled(spec.seat) or car:isSeatOccupied(spec.seat) or Seats.vehicle(m.npc) then return end
        if isServer() and not E.confirm(m,{args.arrival},player) then return end
        if not isServer() then
            local point=E.point(car,type(args.arrival)=="table" and args.arrival.entrySeat or spec.seat)
            if not point or not E.near(m,point,E.serverBoardReach) then return end
        end
        ProjectALife.DrivingBoarding.seat(m)
        Q.change(spec,"seated")
        local session=o.sessions and o.sessions[args.vehicleId]
        if distributed and session and session.token==b.crewOperation then Q.authority(o,car,b,spec.seat==0) end
        Q.hold(o,car,b)
    elseif args.action=="away" and spec.passengerPhase=="walkaway" and args.ticket==spec.exitTicket then
        local p=args.position
        local goal=spec.away
        if not p or not goal then return end
        for _,key in ipairs({"x","y","z"}) do if not ProjectALife.DrivingRoute.finite(p[key]) then return end end
        if (p.x-goal.x)^2+(p.y-goal.y)^2>4 or math.abs(p.z-goal.z)>0.2 or not E.near(m,goal,24) then return end
        Q.change(spec,"outside") spec.exitPoint=nil spec.away=nil
    end
    ProjectALife.DrivingMultiplayer.broadcastAt=0
end

function Q.hold(o,car,b)
    if not isServer() then return end
    local id=car:getId()
    local hold=Q.jobs[id] or {emptyCrew=true,vehicle=car,riders={},members={}}
    Q.jobs[id]=hold hold.vehicle=car
    local members,riders={},{}
    for _,spec in ipairs(b.crew) do
        if spec.passengerPhase and spec.passengerPhase~="outside" and (U.player(id) or Q.validOperation(b,car,spec)) then
            local fresh=Q.member(car,spec)
            local m=hold.members[spec.uid]
            if not fresh or not m or m.npc~=fresh.npc or m.generation~=spec.generation or m.seat~=spec.seat then m=fresh end
            if m then
                local seated=spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending"
                m.phase,m.boarded=seated and "seated" or spec.passengerPhase,seated
                members[spec.uid]=m riders[#riders+1]=m
                if not m.held then
                    m.held=true
                    ProjectALife.DrivingDemo.stopActor(m)
                    ProjectALife.DrivingDemo.hold(m)
                end
            end
        end
    end
    for uid,m in pairs(hold.members) do
        if members[uid]~=m then
            ProjectALife.DrivingLifecycle.clearRetiredSeat(m)
            if ProjectALife.DrivingLifecycle.identity(m.npc,m.uid,m.generation) then ProjectALife.DrivingDemo.stopActor(m) end
            ProjectALife.DrivingLifecycle.forget(m)
        end
    end
    hold.members,hold.riders=members,riders
    if #riders==0 then Q.jobs[id]=nil end
end

function Q.exit(car,spec,m)
    local D,E=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
    if D.speed(car)>0.15 then return "Exit queued: waiting for the car to stop." end
    if car:isExitBlocked(m.npc,spec.seat) then return "Exit queued: the passenger door is blocked." end
    local point=E.point(car,spec.seat)
    if not point or not getCell():getGridSquare(math.floor(point.x),math.floor(point.y),math.floor(point.z)) then return "Exit queued: waiting for terrain beside the door." end
    local away=E.awayPoint(m)
    if away==nil then return "Exit queued: no clear place to walk away beside the door." end
    D.stopActor(m)
    if Seats.vehicle(m.npc)==car then Seats.exit(car,m.npc) end
    E.clear(m.npc) m.npc:setCollidable(true)
    Q.change(spec,"walkaway") spec.exitPoint,spec.away=point,away
    spec.exitTicket=(spec.exitTicket or 0)+1
end

function Q.tick(o)
    local U=ProjectALife.DrivingCarMode
    ProjectALife.DrivingFleet.pruneDead(o)
    for id,b in pairs(o.bindings) do
        local car=getVehicleById(id)
        if (U.player(id) or b.distributedCrew==true) and ProjectALife.DrivingLifecycle.loaded(car) then
            local active=o.sessions and o.sessions[id]
            local sleeping=o.sleeping and o.sleeping[id]
            local operation=active and active.distributedCrew and active or not sleeping and b.distributedCrew and {token=b.crewOperation}
            if operation then Q.rebind(o,car,operation) end
            if U.player(id) and o.modeRequests and o.modeRequests[id] then Q.order(o,car,"exit") end
            for i=#b.crew,1,-1 do
                local spec=b.crew[i]
                local registry=ProjectALife.ActorRegistry
                local read=registry and (registry.peek or registry.read)
                local actor=read and read(spec.uid)
                local valid=U.player(id) or Q.validOperation(b,car,spec)
                local recovery
                if not sleeping and valid and read then recovery=Q.recover(car,spec,actor) end
                if not sleeping and not ProjectALife.DrivingFleet.dead(spec) and actor and actor.lifecycle~="dead"
                        and ProjectALife.DrivingRoute.finite(actor.generation) and actor.generation>spec.generation then
                    local old=Q.jobs[id] and Q.jobs[id].members[spec.uid]
                    if old then ProjectALife.DrivingLifecycle.clearRetiredSeat(old) end
                    spec.generation=actor.generation b.revision=b.revision+1
                    Q.serial=(Q.serial or 0)+1 spec.passengerOrder=Q.serial
                end
                local m=Q.member(car,spec)
                if valid and (spec.passengerPhase=="seated" or spec.passengerPhase=="exit_pending") then
                    local reason=recovery
                    if not reason and not m then reason="Waiting for A-Life to restore the passenger body; order kept." end
                    if not reason and m then
                        if Seats.vehicle(m.npc) and Seats.vehicle(m.npc)~=car or car:getCharacter(spec.seat) and car:getCharacter(spec.seat)~=m.npc then
                            reason="Passenger's assigned seat is occupied; waiting for it to become free."
                        elseif not Seats.vehicle(m.npc) then
                            if car:isSeatOccupied(spec.seat) then reason="Passenger's assigned seat is blocked by items."
                            else ProjectALife.DrivingBoarding.seat(m) end
                        end
                        if not reason and spec.passengerPhase=="exit_pending" then reason=Q.exit(car,spec,m) end
                    end
                    Q.status(car,spec,reason)
                end
                if spec.detaching and not (active and active.distributedCrew and active.detaching
                        and active.detaching.member.uid==spec.uid and active.detaching.member.generation==spec.generation)
                        and (not spec.passengerPhase or spec.passengerPhase=="outside" or ProjectALife.DrivingFleet.dead(spec,m and m.npc)) then
                    local body=ProjectALife.DrivingDemo.findNpc(spec.uid,spec.generation)
                    if not body or Seats.vehicle(body)~=car or ProjectALife.DrivingDemo.speed(car)<=0.15 then
                        if body and Seats.vehicle(body)==car then Seats.exit(car,body) ProjectALife.DrivingEntry.clear(body) body:setCollidable(true) end
                        table.remove(b.crew,i) b.revision=b.revision+1
                    end
                end
            end
            if operation then Q.rebind(o,car,operation) end
            if active and active.distributedCrew then Q.authority(o,car,b,false) Q.syncSession(active,b) end
            Q.hold(o,car,b)
        end
    end
    for id,hold in pairs(Q.jobs) do
        if not o.bindings[id] or not U.player(id) and not o.bindings[id].distributedCrew or not ProjectALife.DrivingLifecycle.loaded(getVehicleById(id)) then
            for _,m in pairs(hold.members) do
                ProjectALife.DrivingLifecycle.retiring(m.npc)
                ProjectALife.DrivingLifecycle.forget(m)
            end
            Q.jobs[id]=nil
        end
    end
    U.tick(o)
end

function Q.crew(player,car,requested,bindings)
    local D,F=ProjectALife.DrivingDemo,ProjectALife.DrivingFleet
    local old=bindings[car:getId()]
    if type(requested)~="table" or #requested<1 or #requested>15 then return nil,"Select NPC passengers. The driver's seat is reserved for a player." end
    local crew,seen,reserved,wanted={},{},{},{}
    for _,s in ipairs(requested) do if type(s)=="table" and type(s.uid)=="string" then wanted[s.uid]=true end end
    for _,s in ipairs(old and old.crew or {}) do if wanted[s.uid] then reserved[s.seat]=true end end
    for _,spec in ipairs(requested) do
        if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid>160 or not ProjectALife.DrivingRoute.finite(spec.generation)
                or seen[spec.uid] then return nil,"Invalid or duplicate NPC selection." end
        seen[spec.uid]=true
        local current=Q.spec(old,spec.uid,spec.generation)
        local npc=D.findNpc(spec.uid,spec.generation)
        if F.dead(current or spec,npc) then return nil,"Remove the dead NPC from the selection." end
        if not current then
            if F.assigned(bindings,spec.uid,car:getId()) then return nil,"NPC is attached to another car." end
            if not npc or not npc:getModData().ProjectALifeOwned or Seats.vehicle(npc) or D.member(npc) then return nil,"Select a loaded NPC who is outside and not busy with another car." end
            if D.distance(npc,car)>F.attachRadius then return nil,"New attachments must be within 40 tiles." end
            local seat
            for n=1,math.min(15,car:getMaxPassengers()-1) do
                if not reserved[n] and car:isSeatInstalled(n) and not car:isSeatOccupied(n) and ProjectALife.DrivingEntry.point(car,n) then seat=n break end
            end
            if not seat then return nil,"No free passenger seat. The driver's seat stays reserved for a player." end
            current={uid=spec.uid,generation=spec.generation,seat=seat,name=F.name(spec,npc)}
            reserved[seat]=true
        end
        crew[#crew+1]=current
    end
    for _,s in ipairs(old and old.crew or {}) do
        if not seen[s.uid] and s.passengerPhase and s.passengerPhase~="outside" then return nil,"Use Detach selected to remove an NPC who is boarding or inside. They will exit at a safe stop." end
    end
    return crew
end

function Q.safeTick(o)
    local now=getTimestampMs()
    if now<(Q.tickAt or 0) then return end
    Q.tickAt=now+100
    local ok,err=pcall(Q.tick,o)
    if not ok and now>=(Q.errorAt or 0) then Q.errorAt=now+5000 ProjectALife.DrivingLog.add("Passenger operation deferred: "..tostring(err)) end
end

return Q
