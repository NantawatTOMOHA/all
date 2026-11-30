local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife=ProjectALife or {}
require "ProjectALife/Driving/ALifeCrashGuard"
local B={}
ProjectALife.DrivingBoarding=B
local Brakes=require "ProjectALife/Driving/ALifeDrivingBrakeRelease"

function B.view(member)
    return {npc=member.npc,vehicle=member.vehicle,uid=member.uid,generation=member.generation,seat=member.seat or 0,entrySeat=member.entrySeat}
end

function B.find(members,args)
    for _,member in ipairs(members) do
        if member.uid==args.uid and member.generation==args.generation and (member.seat or 0)==args.seat then return member end
    end
end

function B.complete(members)
    for _,member in ipairs(members) do if not member.boarded then return false end end
    return true
end

function B.valid(member,player)
    local npc,v,seat=member.npc,member.vehicle,member.seat or 0
    local reason=ProjectALife.DrivingFleet.npcIssue(player,npc,v,true)
    if reason then return reason end
    local data=npc:getModData()
    if data.ProjectALifeUID~=member.uid or data.ProjectALifeGeneration~=member.generation then return "Boarding NPC identity changed." end
    if not v:isSeatInstalled(seat) or v:getCharacter(seat) and v:getCharacter(seat)~=npc then return "Reserved NPC seat changed." end
    if not Brakes.holding(v,npc) then
        if Seats.vehicle(npc)==v and v:getCharacter(seat)~=npc then return "NPC entered a different seat." end
        if member.boarded and (Seats.vehicle(npc)~=v or v:getCharacter(seat)~=npc) then return "Boarded NPC left its assigned seat." end
    end
end

function B.seatResult(member)
    if Brakes.holding(member.vehicle,member.npc) then return true end
    if member.boarded then return true end
    local D,E=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
    local npc,v,seat=member.npc,member.vehicle,member.seat or 0
    local lane=ProjectALife.Cars9
    if lane and Seats.vehicle(npc)==nil and (not v:isSeatInstalled(seat) or v:getCharacter(seat) and v:getCharacter(seat)~=npc) then
        local moved=lane.seatMove(v,member,{})
        if moved~=nil then
            member.seat,seat=moved,moved
            lane.count("seatMoved")
        end
    end
    if not v:isSeatInstalled(seat) or v:getCharacter(seat) and v:getCharacter(seat)~=npc
            or Seats.vehicle(npc) and (Seats.vehicle(npc)~=v or v:getCharacter(seat)~=npc) then return false,"Reserved NPC seat changed." end
    if v:getCharacter(seat)==npc and Seats.vehicle(npc)==v then
        E.seated(npc)
        npc:setCollidable(false)
        member.boarded=true
        member.boardPendingAt,member.boardApproved=nil,nil
        if member.seat and member.seat>0 then member.phase="seated" end
        return true
    end
    D.stopActor(member)
    ProjectALife.CrashGuard.arm("seat")
    if v:getCharacter(seat)~=npc and not Seats.enter(v,seat,npc,v) then return false,"NPC seat attachment refused." end
    v:setCharacterPosition(npc,seat,"inside")
    v:playPassengerAnim(seat,"idle")
    E.seated(npc)
    npc:setCollidable(false)
    member.boarded=true
    member.boardPendingAt,member.boardApproved=nil,nil
    if member.seat and member.seat>0 then member.phase="seated" end
    return true
end

function B.seat(member)
    local ok,reason=B.seatResult(member)
    if ok==false then error(reason) end
end

B.reach=8
B.wheelSettleMs=300

function B.wheelsFree(vehicle,opts)
    local D=ProjectALife.DrivingDemo
    if D==nil or type(D.freeWheels)~="function" or type(D.wheelsReady)~="function" then return true end
    local now=getTimestampMs()
    if D.wheelsReady(vehicle,now,opts and opts.settleMs or B.wheelSettleMs) and not D.wheelsHeld(vehicle) then return true end
    D.freeWheels(vehicle,now)
    print("[ALIFE] seatNpc: car="..tostring(vehicle:getId()).." driver waits for the wheel brake to free, retry in "..tostring(B.wheelSettleMs).." ms")
    return false
end

function B.freeSeat(vehicle,opts)
    if vehicle==nil or type(vehicle.getMaxPassengers)~="function" then return nil end
    opts=opts or {}
    local taken=opts.taken or {}
    local first=opts.driver and 0 or 1
    if opts.seat~=nil then
        local seat=opts.seat
        if seat<first or taken[seat] or not vehicle:isSeatInstalled(seat) or vehicle:getCharacter(seat) then return nil end
        return seat
    end
    for seat=first,vehicle:getMaxPassengers()-1 do
        if not taken[seat] and vehicle:isSeatInstalled(seat) and not vehicle:getCharacter(seat) then return seat end
    end
end

function B.seatNpc(npc,vehicle,opts)
    opts=opts or {}
    if vehicle==nil then return nil,"no_vehicle" end
    if npc==nil or npc:isDead() then return nil,"npc_dead" end
    local D=ProjectALife.DrivingDemo
    if D==nil or type(D.hold)~="function" then return nil,"driving_unavailable" end
    local data=npc:getModData()
    if data==nil or data.ProjectALifeUID==nil then return nil,"npc_unregistered" end
    if Seats.vehicle(npc)~=nil then return nil,"npc_in_vehicle" end
    local reach=opts.reach or B.reach
    if math.abs(npc:getZ()-vehicle:getZ())>1 or (npc:getX()-vehicle:getX())^2+(npc:getY()-vehicle:getY())^2>reach*reach then
        return nil,"npc_too_far"
    end
    local seat=B.freeSeat(vehicle,opts)
    if seat==nil then return nil,"no_free_seat" end
    if seat==0 and not B.wheelsFree(vehicle,opts) then return nil,"wheels_settling" end
    local member={npc=npc,uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,vehicle=vehicle,seat=seat,phase="seated",riders={}}
    local ok,reason=pcall(function() D.hold(member) B.seat(member) end)
    if not ok then
        B.unseat(member)
        return nil,tostring(reason)
    end
    return member,seat
end

function B.unseat(member)
    local D,L=ProjectALife.DrivingDemo,ProjectALife.DrivingLifecycle
    if D~=nil and type(D.release)=="function" then pcall(D.release,member) end
    if L~=nil and type(L.forget)=="function" then pcall(L.forget,member) end
end

function B.approachResult(member,now,request)
    if member.boarded or member.boardApproved then return true end
    local E=ProjectALife.DrivingEntry
    if member.boardPendingAt then
        if now-member.boardPendingAt>5000 then return false,"Timed out confirming NPC entry for seat "..((member.seat or 0)+1).."." end
        if now>=(member.boardSendAt or 0) then member.boardSendAt=now+750 request(member.boardArrival) end
        return true
    end
    if not ProjectALife.DrivingAccess.prepare(member,now) then return true end
    local arrived,reason=E.walked(member)
    if reason then return false,reason end
    if arrived then
        member.boardArrival=E.report(B.view(member))[1]
        member.boardPendingAt,member.boardSendAt=now,now+750
        request(member.boardArrival)
    end
    return true
end

function B.approach(member,now,request)
    local ok,reason=B.approachResult(member,now,request)
    if ok==false then error(reason) end
end

function B.server(s,command,args)
    if command~="boardMember" then return false end
    if not s.manual or s.entryComplete or s.phase~="approach" and s.phase~="boarding" then return true end
    local D,E,S=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry,ProjectALife.DrivingDemoServer
    if ProjectALife.DrivingHandoff.guard(S,s) then return true end
    local members=D.members(s)
    local member=B.find(members,args)
    if not member then return true end
    if not D.enabled() or not D.sessionAllowed() then error("NPC boarding is unavailable.") end
    if D.speed(s.vehicle)>0.15 then error("Car moved during NPC entry.") end
    for _,other in ipairs(members) do local reason=B.valid(other,s.player) if reason then error(reason) end end
    if not member.boarded then
        if not E.confirm(B.view(member),{args.arrival},s.player) then return true end
        B.seat(member)
        if not s.authorityGranted or member==s then
            s.authorityGranted=true
            s.vehicle:authorizationServerOnSeat(s.player,false)
            s.vehicle:authorizationServerOnSeat(s.player,true)
            if s.vehicle:getNetPlayerId()~=s.player:getOnlineID() then error("Vehicle physics ownership could not be granted to this host.") end
        end
    end
    if B.complete(members) then s.phase="boarding" end
    S.send(s.player,"memberBoarded",{token=s.token,uid=member.uid,generation=member.generation,seat=member.seat or 0})
    return true
end

function B.client(s,command,args)
    if command~="memberBoarded" then return false end
    if s.entryComplete or s.phase~="approach" then return true end
    local member=B.find(ProjectALife.DrivingDemo.members(s),args)
    if member and member.boardPendingAt and not member.boarded then member.boardApproved=true end
    return true
end

function B.prepare(s,now)
    return Brakes.prepare(s,now)
end

B.wakeMs=3000
B.wakeRetryMs=500
B.failLogMs=10000

function B.wake(s,now)
    if isClient() then return false end
    if s.boardWakeAt~=nil and now-s.boardWakeAt<B.wakeRetryMs then return false end
    local v=s.vehicle
    if type(v.setPhysicsActive)~="function" then return false end
    s.boardWakeAt=now
    v:setPhysicsActive(true)
    return true
end

function B.fail(now,reason)
    if now-(B.failLoggedAt or -B.failLogMs)>=B.failLogMs then
        B.failLoggedAt=now
        local log=ProjectALife.DrivingLog
        if log~=nil and type(log.add)=="function" then log.add("Boarding failed: "..tostring(reason)) end
    end
    return false,reason
end

function B.timeoutReason()
    if isClient() then return "Vehicle authority did not confirm NPC boarding." end
    return "The car did not get local physics for boarding."
end

function B.tick(s,now,localPhysics)
    if s.distributedCrew then return ProjectALife.DrivingDistributed.boardTick(s,now,localPhysics) end
    local D,E,C=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry,ProjectALife.DrivingDemoClient
    if s.releaseAt and not localPhysics then return B.fail(now,"Vehicle physics authority was lost during boarding.") end
    if localPhysics then s.boardWaitAt=nil else B.wake(s,now) end
    local members=D.members(s)
    E.crowd(members)
    local count=0
    for _,member in ipairs(members) do
        local reason=B.valid(member,getSpecificPlayer(0))
        if reason then return B.fail(now,reason) end
        local approached,approachReason=B.approachResult(member,now,function(arrival)
            if isClient() then C.send("boardMember",{token=s.token,uid=member.uid,generation=member.generation,seat=member.seat or 0,arrival=arrival})
            else member.boardApproved=true end
        end)
        if approached==false then return B.fail(now,approachReason) end
        if member.boardApproved and not member.boarded and not localPhysics then
            s.boardWaitAt=s.boardWaitAt or now
            if now-s.boardWaitAt>B.wakeMs then return B.fail(now,B.timeoutReason()) end
        elseif member.boardApproved and localPhysics and (member~=s or B.prepare(s,now)) then
            C.doorSound(member,"Open",member.entrySeat)
            local seated,seatReason=B.seatResult(member)
            C.doorSound(member,"Close",member.entrySeat)
            if seated==false then return B.fail(now,seatReason) end
            ProjectALife.DrivingLog.add("NPC seated on arrival: "..member.uid.." | seat "..((member.seat or 0)+1).." | waiting inside for crew.")
        end
        if member.boardPendingAt and now-member.boardPendingAt>5000 then return B.fail(now,B.timeoutReason()) end
        if member.boarded then count=count+1 end
    end
    if s.boardPrepared and localPhysics then s.last=s.last or now C.idle(s,now) end
    if count==#members then
        s.phase,s.entryComplete,s.seated="seated",true,true
        ProjectALife.DrivingCrew.phase(s,"seated")
        if isClient() then C.send("seated",{token=s.token}) end
        C.message(C.departures and C.departures[s.vehicle:getId()] and "All crew seated. Starting the queued route." or "All crew seated. Add a route and press Start drive when ready.")
    elseif s.boardCount~=count then
        s.boardCount=count
        C.message(string.format("Boarding: %d/%d inside. Each NPC gets in on arrival and waits in the car.",count,#members))
    end
end

return B
