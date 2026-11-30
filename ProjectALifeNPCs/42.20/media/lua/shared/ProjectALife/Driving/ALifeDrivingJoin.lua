local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife=ProjectALife or {}
local J={}
ProjectALife.DrivingJoin=J

function J.begin(s,specs,serial)
    local D=ProjectALife.DrivingDemo
    local members,far={},0
    for _,spec in ipairs(specs) do
        local npc=D.findNpc(spec.uid,spec.generation)
        if not npc then return "A new passenger is no longer loaded." end
        members[#members+1]={npc=npc,vehicle=s.vehicle,uid=spec.uid,generation=spec.generation,seat=spec.seat,phase="approach",manual=true,distributedCrew=s.distributedCrew}
        far=math.max(far,D.distance(npc,s.vehicle))
    end
    s.joinSerial=serial
    s.lastJoin=nil
    s.joining={members=members,serial=serial,started=getTimestampMs(),timeout=math.max(60000,(far/0.8+30)*1000)}
    s.joinPending=nil
    if not s.distributedCrew then for _,member in ipairs(members) do D.stopActor(member) end end
end

function J.cancel(s,rollback,confirmed)
    local join=s.joining or rollback and s.lastJoin
    if not join then s.joinPending=nil return end
    local D=ProjectALife.DrivingDemo
    if s.distributedCrew then
        local Q=ProjectALife.DrivingPassengers
        local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
        local binding=isServer() and owner.bindings[s.vehicle:getId()] or Q.state(s.vehicle:getId())
        local kept={}
        for _,member in ipairs(join.members) do
            local spec=Q.spec(binding,member.uid,member.generation)
            local seated=spec and Q.validOperation(binding,s.vehicle,spec) and spec.passengerPhase=="seated"
            for _,approved in ipairs(confirmed or {}) do
                if approved.uid==member.uid and approved.generation==member.generation and approved.seat==member.seat then seated=true break end
            end
            if seated then
                ProjectALife.DrivingBoarding.seat(member)
                local found=false
                for _,r in ipairs(s.riders) do if r.uid==member.uid then found=true break end end
                if not found then s.riders[#s.riders+1]=member end
                kept[#kept+1]={uid=member.uid,generation=member.generation,seat=member.seat}
            elseif isServer() and spec and spec.passengerPhase=="approach" then Q.change(spec,"outside") end
        end
        s.joining,s.joinPending,s.lastJoin=nil,nil,nil
        return kept
    end
    for _,member in ipairs(join.members) do
        D.stopActor(member)
        if Seats.vehicle(member.npc)==s.vehicle then Seats.exit(s.vehicle,member.npc) end
        member.npc:setCollidable(true)
        ProjectALife.DrivingEntry.clear(member.npc)
        for i=#s.riders,1,-1 do if s.riders[i]==member then table.remove(s.riders,i) end end
    end
    s.joining,s.joinPending,s.lastJoin=nil,nil,nil
end

function J.seat(s)
    local join=s.joining
    local B=ProjectALife.DrivingBoarding
    for _,member in ipairs(join.members) do
        local occupant=s.vehicle:getCharacter(member.seat)
        if occupant and occupant~=member.npc or Seats.vehicle(member.npc) and Seats.vehicle(member.npc)~=s.vehicle then
            error("Reserved passenger seat changed.")
        end
    end
    for _,member in ipairs(join.members) do
        B.seat(member)
    end
    for _,member in ipairs(join.members) do s.riders[#s.riders+1]=member end
    s.lastJoin,s.joining,s.joinPending=join,nil,nil
end

function J.issue(s,player)
    local join=s.joining
    if not join then return end
    if getTimestampMs()-join.started>join.timeout then return "New passenger approach timed out; existing crew stays in the car." end
    if s.phase~="seated" or ProjectALife.DrivingDemo.speed(s.vehicle)>0.3 then return "Car moved while new passengers were boarding." end
    for _,member in ipairs(join.members) do
        local data=member.npc:getModData()
        if data.ProjectALifeUID~=member.uid or data.ProjectALifeGeneration~=member.generation then return "New passenger identity changed." end
        local reason=ProjectALife.DrivingBoarding.valid(member,player)
        if reason then return reason end
    end
end

function J.server(s,command,args)
    local S,F=ProjectALife.DrivingDemoServer,ProjectALife.DrivingFleet
    if command=="joinBegin" then
        if not ProjectALife.DrivingRoute.finite(args.serial) or args.serial~=math.floor(args.serial) or args.serial<=(s.joinSerial or 0) then return true end
        local binding=S.bindings[s.vehicle:getId()]
        local specs,reason=F.waitingCrew(s,binding,s.player)
        if binding and args.revision~=binding.revision then reason="Crew changed; retry Get in car." end
        if not reason then reason=J.begin(s,specs,args.serial) end
        if not reason and s.distributedCrew and not ProjectALife.DrivingPassengers.begin(S,s.vehicle,s,"board",specs) then
            reason="Passenger operation changed; retry Get in car."
            J.cancel(s)
        end
        S.send(s.player,reason and "joinFailed" or "joinStarted",{token=s.token,serial=args.serial,reason=reason,crew=specs})
        return true
    elseif command=="joinMember" or command=="joinCancel" or command=="joinAbort" then
        if args.serial~=s.joinSerial then
            if command=="joinCancel" and ProjectALife.DrivingRoute.finite(args.serial) and args.serial>(s.joinSerial or 0) and not s.joining then
                s.joinSerial=args.serial
                S.send(s.player,"joinFailed",{token=s.token,serial=args.serial,reason="Passenger request cancelled."})
            end
            return true
        end
        local join=s.joining
        if command=="joinCancel" or command=="joinAbort" then
            local kept
            if join or command=="joinAbort" then kept=J.cancel(s,command=="joinAbort") end
            S.send(s.player,s.lastJoin and "joinBoarded" or "joinFailed",{token=s.token,serial=args.serial,seatedCrew=kept,reason="New passenger boarding cancelled; seated crew retained."})
            return true
        end
        if not join then
            if s.lastJoin then S.send(s.player,"joinBoarded",{token=s.token,serial=args.serial}) end
            return true
        end
        if s.distributedCrew then J.serverTick(s) return true end
        local reason=J.issue(s,s.player)
        local E=ProjectALife.DrivingEntry
        local B=ProjectALife.DrivingBoarding
        if not reason then
            local member=B.find(join.members,args)
            if not member then return true end
            if not member.boarded and not E.confirm(B.view(member),{args.arrival},s.player) then return true end
            local ok,err=pcall(B.seat,member)
            if not ok then reason=tostring(err) end
            if not reason then
                S.send(s.player,"joinMemberBoarded",{token=s.token,serial=args.serial,uid=member.uid,generation=member.generation,seat=member.seat})
                if not B.complete(join.members) then return true end
                J.seat(s)
            end
        end
        if reason then J.cancel(s,true) end
        S.send(s.player,reason and "joinFailed" or "joinBoarded",{token=s.token,serial=args.serial,reason=reason})
        return true
    end
    return false
end

function J.serverTick(s)
    local reason=J.issue(s,s.player)
    if not reason and s.distributedCrew and s.joining then
        local Q=ProjectALife.DrivingPassengers
        local S=ProjectALife.DrivingDemoServer
        local binding=S.bindings[s.vehicle:getId()]
        Q.syncSession(s,binding)
        local complete=true
        for _,member in ipairs(s.joining.members) do
            local spec=Q.spec(binding,member.uid,member.generation)
            if not spec or not Q.validOperation(binding,s.vehicle,spec) or spec.passengerPhase~="seated" or not member.boarded then complete=false break end
        end
        if complete then
            J.seat(s)
            S.send(s.player,"joinBoarded",{token=s.token,serial=s.joinSerial})
        end
        return
    end
    if not reason then return end
    local kept=J.cancel(s)
    ProjectALife.DrivingDemoServer.send(s.player,"joinFailed",{token=s.token,serial=s.joinSerial,reason=reason,seatedCrew=kept})
end

function J.client(s,command,args)
    local C=ProjectALife.DrivingDemoClient
    local expected=s.joinPending and s.joinPending.serial or s.joinSerial
    if command~="joinStarted" and command~="joinBoarded" and command~="joinFailed" and command~="joinMemberBoarded" then return false end
    if args.serial~=expected then return true end
    if command=="joinStarted" then
        if s.joining then return true end
        local cancelling=s.joinPending and s.joinPending.cancelling
        local reason=J.begin(s,args.crew,args.serial)
        if s.joining then s.joining.cancelling=cancelling end
        if reason then C.send("joinAbort",{token=s.token,serial=args.serial}) C.message(reason) end
    elseif command=="joinFailed" then
        J.cancel(s,s.lastJoin and s.lastJoin.serial==args.serial,args.seatedCrew) C.message(args.reason or "New passenger boarding cancelled.")
    elseif command=="joinMemberBoarded" then
        if not s.joining or s.joining.cancelling then return true end
        local B=ProjectALife.DrivingBoarding
        local member=B.find(s.joining.members,args)
        if member and member.boardPendingAt and not member.boarded then
            C.doorSound(member,"Open",member.entrySeat)
            local ok,err=pcall(B.seat,member)
            if not ok then
                J.cancel(s,true) C.send("joinAbort",{token=s.token,serial=args.serial}) C.message(tostring(err)) return true
            end
            C.doorSound(member,"Close",member.entrySeat)
            C.message("Passenger seated on arrival; waiting inside for the remaining crew.")
        end
    elseif s.joining then
        local pending={}
        for _,member in ipairs(s.joining.members) do if not member.boarded then pending[#pending+1]=member C.doorSound(member,"Open",member.entrySeat) end end
        local ok,err=pcall(J.seat,s)
        if not ok then
            J.cancel(s,true) C.send("joinAbort",{token=s.token,serial=args.serial}) C.message(tostring(err)) return true
        end
        for _,member in ipairs(pending) do C.doorSound(member,"Close",member.entrySeat) end
        C.message("Additional passengers seated. Existing driver, crew and route retained.")
    end
    return true
end

function J.clientTick(s,now)
    local C=ProjectALife.DrivingDemoClient
    if s.joinPending and now-s.joinPending.at>10000 then
        C.send("joinCancel",{token=s.token,serial=s.joinPending.serial})
        s.joinPending.at=now C.message("Waiting for host to cancel the passenger request.")
    end
    if not s.joining then return end
    if s.joining.cancelling then
        if now>=(s.joining.sentAt or 0) then
            s.joining.sentAt=now+1000
            C.send("joinCancel",{token=s.token,serial=s.joinSerial})
        end
        return
    end
    local reason=J.issue(s,getSpecificPlayer(0))
    local E=ProjectALife.DrivingEntry
    local B=ProjectALife.DrivingBoarding
    if s.distributedCrew then
        if reason then C.send("joinAbort",{token=s.token,serial=s.joinSerial}) J.cancel(s) C.message(reason) return end
        ProjectALife.DrivingPassengers.syncSession(s,ProjectALife.DrivingPassengers.state(s.vehicle:getId()))
        for _,member in ipairs(s.joining.members) do if member.boardApproved then B.seat(member) end end
        return
    end
    if not reason then
        E.crowd(s.joining.members)
        local ok,err=pcall(function()
            for _,member in ipairs(s.joining.members) do
                B.approach(member,now,function(arrival)
                    if isClient() then
                        C.send("joinMember",{token=s.token,serial=s.joinSerial,uid=member.uid,generation=member.generation,seat=member.seat,arrival=arrival})
                    else
                        C.doorSound(member,"Open",member.entrySeat) B.seat(member) C.doorSound(member,"Close",member.entrySeat)
                    end
                end)
            end
        end)
        if not ok then reason="New passenger approach failed: "..tostring(err) end
    end
    if reason then
        if isClient() then C.send("joinAbort",{token=s.token,serial=s.joinSerial}) end
        J.cancel(s) C.message(reason) return
    end
    if B.complete(s.joining.members) then
        if not isClient() then J.client(s,"joinBoarded",{serial=s.joinSerial})
        elseif now>=(s.joining.sentAt or 0) then
            s.joining.sentAt=now+750
            local member=s.joining.members[1]
            C.send("joinMember",{token=s.token,serial=s.joinSerial,uid=member.uid,generation=member.generation,seat=member.seat})
        end
    end
end

return J
