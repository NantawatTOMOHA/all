ProjectALife = ProjectALife or {}
local W={}
ProjectALife.DrivingDistributed=W

function W.boardTick(s,now,localPhysics)
    local Q,B,D=ProjectALife.DrivingPassengers,ProjectALife.DrivingBoarding,ProjectALife.DrivingDemo
    local binding=Q.state(s.vehicle:getId())
    if not binding or binding.crewOperation~=s.token then return end
    Q.syncSession(s,binding)
    local count=0
    for _,member in ipairs(D.members(s)) do
        if member.boardApproved and localPhysics and (member~=s or B.prepare(s,now)) then B.seat(member) end
        if member.boarded then count=count+1 end
    end
    local C=ProjectALife.DrivingDemoClient
    if s.boardPrepared and localPhysics then s.last=s.last or now C.idle(s,now) end
    if localPhysics and B.complete(D.members(s)) and Q.complete(binding,"seated") and B.prepare(s,now) then
        s.phase,s.entryComplete,s.seated="seated",true,true
        ProjectALife.DrivingCrew.phase(s,"seated")
        if isClient() then C.send("seated",{token=s.token}) end
        C.message("All crew seated. Ready to drive.",s.vehicle:getId())
    elseif s.boardCount~=count then
        s.boardCount=count
        C.message(string.format("Boarding: %d/%d inside. Each NPC boards through its current simulator.",count,#D.members(s)),s.vehicle:getId())
    end
end

function W.exitTick(s,now)
    local C,Q,L=ProjectALife.DrivingDemoClient,ProjectALife.DrivingPassengers,ProjectALife.DrivingLifecycle
    if s.phase=="exitwait" and s.ack=="exited" then
        s.phase,s.seated,s.parkedAt="crewexit",false,now
        L.forget(s)
    end
    if s.phase~="crewexit" then return false end
    local b=Q.state(s.vehicle:getId())
    if b and b.crewOperation==s.token and Q.complete(b,"outside") then
        C.finish((s.finishReason or "Crew left the car; attachments kept.").." Crew walked clear of the car.",false)
    end
    return true
end

function W.serverExit(s,args)
    local D,E,Q,S=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry,ProjectALife.DrivingPassengers,ProjectALife.DrivingDemoServer
    local position=args and args.vehiclePosition
    if position and not E.vehicleMatches(s.vehicle,position) or D.speed(s.vehicle)>0.15 then
        s.exitPendingAt=s.exitPendingAt or getTimestampMs()
        s.exitPendingArgs=args
        return
    end
    s.exitPendingAt,s.exitPendingArgs=nil,nil
    if s.phase~="driving" then ProjectALife.DrivingEngine.cancel(s) end
    s.entryComplete,s.phase,s.exitAt=true,"crewexit",getTimestampMs()
    Q.begin(S,s.vehicle,s,"exit")
    ProjectALife.DrivingLifecycle.forget(s)
    S.send(s.player,"exited",{token=s.token})
end

return W
