ProjectALife = ProjectALife or {}
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"

ProjectALife.installDrivingHandoffHealth = function()
local H=ProjectALife.DrivingHandoff
if H==nil or H.healthInstalled then return H end
H.healthInstalled=true

function H.validSerial(value)
    return type(value)=="number" and value>=0 and value<=2147483647 and value==math.floor(value)
end

function H.candidateCrew(crew)
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    local result={}
    for _,spec in ipairs(crew or {}) do
        local actor=read and read(spec.uid)
        local generation=spec.generation
        if actor and actor.lifecycle=="active" and actor.generation>generation then generation=actor.generation end
        result[#result+1]={uid=spec.uid,generation=generation,seat=spec.seat}
    end
    return result
end

function H.sameCrew(a,b)
    if type(a)~="table" or type(b)~="table" or #a~=#b then return false end
    for i,spec in ipairs(a) do
        local other=b[i]
        if type(spec)~="table" or type(other)~="table" or spec.uid~=other.uid
                or spec.generation~=other.generation or spec.seat~=other.seat then return false end
    end
    return true
end

function H.departing(session)
    local job=session and session.detaching
    local Q=ProjectALife.DrivingPassengers
    if not session or not session.distributedCrew or not job or job.stage~="distributed" or not job.member
            or not Q or ProjectALife.DrivingDemo.speed(session.vehicle)>0.15 then return end
    local id=session.vehicle:getId()
    local binding=isServer() and ProjectALife.DrivingDemoServer.bindings[id] or Q.state and Q.state(id)
    local member=job.member
    local spec=Q.spec(binding,member.uid,member.generation)
    if spec and spec.seat==(member.seat or 0) and binding.crewOperation==session.token and Q.validOperation(binding,session.vehicle,spec)
            and (spec.passengerPhase=="exit_pending" or spec.passengerPhase=="walkaway" or spec.passengerPhase=="outside") then return spec end
end

function H.detachState(session)
    local job=session and session.detaching
    if session and session.distributedCrew and job and job.stage=="distributed" then
        local m=job.member
        return {uid=m.uid,generation=m.generation,seat=m.seat or 0,serial=job.serial}
    end
end

function H.validDetach(value,crew,bindingCrew)
    if value==nil then return true end
    if type(value)~="table" or type(value.uid)~="string" or not H.validSerial(value.generation)
            or not H.validSerial(value.seat) or not H.validSerial(value.serial) then return false end
    local found,bound=false,false
    for _,spec in ipairs(crew or {}) do
        if spec.uid==value.uid and spec.generation==value.generation and spec.seat==value.seat then found=true end
    end
    for _,spec in ipairs(bindingCrew or {}) do
        if spec.uid==value.uid and spec.seat==value.seat and spec.detaching==true
                and (spec.passengerPhase=="exit_pending" or spec.passengerPhase=="walkaway" or spec.passengerPhase=="outside") then bound=true end
    end
    return found and bound
end

function H.capability(player,car,crew,session,distributedCrew)
    local D,L=ProjectALife.DrivingDemo,ProjectALife.DrivingLifecycle
    local distributed=session and session.distributedCrew==true or distributedCrew==true
    if not player or not L.loaded(car) or D.distance(player,car)>100 then return false,"car not loaded nearby" end
    if not crew or #crew==0 then return false,"crew missing" end
    local departing=H.departing(session)
    for _,spec in ipairs(crew) do
        local leaving=departing and departing.uid==spec.uid and departing.generation==spec.generation and departing.seat==spec.seat
        local npc=D.findNpc(spec.uid,spec.generation)
        if not L.matches(npc,spec.uid,spec.generation) then return false,"crew body not loaded" end
        if npc:isDead() then return false,"crew dead" end
        if not npc:getCurrentSquare() then return false,"crew square not loaded" end
        if not distributed and not H.owner(npc,player) and not (session and H.inSeat(car,npc,spec.seat)) then return false,"native NPC owner differs" end
        if not car:isSeatInstalled(spec.seat) then return false,"reserved seat missing" end
        if Seats.vehicle(npc) and Seats.vehicle(npc)~=car then return false,"crew in another car" end
        local occupant=car:getCharacter(spec.seat)
        if not leaving and occupant and occupant~=npc then return false,"reserved seat occupied" end
        if session then
            local brakes=ProjectALife.DrivingBrakeRelease
            local preparing=brakes and brakes.holding(car,npc)
            for _,member in ipairs(D.members(session)) do
                local carried=H.carried(session,member)
                if member.uid==spec.uid and (member.npc~=npc or member.generation~=spec.generation
                        or not leaving and not preparing and member.boarded and not carried and (occupant~=npc or Seats.vehicle(npc)~=car)) then
                    return false,"crew seat not synchronized"
                end
            end
        end
    end
    if session and not departing and not H.boarding(session) and isClient()
            and (not car:isLocalPhysicSim() or car:getNetPlayerId()~=player:getOnlineID()) then
        return false,"vehicle authority differs"
    end
    return true,"ready"
end

function H.probe(player,car,crew,session,distributedCrew)
    local ok,ready,reason=pcall(H.capability,player,car,crew,session,distributedCrew)
    if not ok then return false,"capability check failed" end
    return ready,reason
end

function H.event(id,kind,player,reason,session)
    H.events=H.events or {}
    local now=getTimestampMs()
    local detail="car="..tostring(id).." event="..kind.." controller="..tostring(player and player:getOnlineID() or -1)
        .." reason="..tostring(reason or "none"):sub(1,160)
    if session then
        local npc=session.npc
        local native=npc and npc:getOwnerPlayer()
        detail=detail.." native="..tostring(native and native:getOnlineID() or -1)
            .." physics="..tostring(session.vehicle:getNetPlayerId()).." phase="..tostring(session.phase)
            .." trip="..tostring(session.trip or 0).." token="..tostring(session.token)
            .." route="..tostring(session.route and #session.route or 0)
    end
    H.events[#H.events+1]={at=now,detail=detail}
    if #H.events>64 then table.remove(H.events,1) end
    ProjectALife.DrivingLog.add("Control "..detail)
end

function H.auditLines(lines)
    return require("ProjectALife/Driving/ALifeDrivingDiagnostics").audit(lines)
end

function H.diagnosticState(binding,session,record,now)
    return require("ProjectALife/Driving/ALifeDrivingDiagnostics").state(binding,session,record,now)
end

function H.validDiagnostic(value)
    return require("ProjectALife/Driving/ALifeDrivingDiagnostics").valid(value)
end

return H
end

return ProjectALife.installDrivingHandoffHealth()
