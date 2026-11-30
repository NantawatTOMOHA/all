ProjectALife = ProjectALife or {}
local A={}
ProjectALife.DrivingAccess=A

function A.clear(position,point)
    local steps=math.max(1,math.ceil(math.sqrt((position.x-point.x)^2+(position.y-point.y)^2)/0.25))
    if steps>12 then return false end
    local previous
    for i=0,steps do
        local x,y=position.x+(point.x-position.x)*i/steps,position.y+(point.y-position.y)*i/steps
        local square=getCell():getGridSquare(math.floor(x),math.floor(y),math.floor(point.z))
        if not square or square:isSolid() or square:isSolidTrans() or square:HasTree()
                or previous and previous~=square and (previous:isBlockedTo(square) or square:isBlockedTo(previous)) then return false end
        previous=square
    end
    return true
end

function A.near(s,point,distance)
    return ProjectALife.DrivingEntry.near(s,point,distance)
        and A.clear({x=s.npc:getX(),y=s.npc:getY()},point)
end

function A.point(vehicle,seat)
    if type(seat)~="number" or seat~=math.floor(seat) or seat<0 or seat>=vehicle:getMaxPassengers()
            or not vehicle:isSeatInstalled(seat) then return end
    local p=ProjectALife.DrivingEntry.entrance(vehicle,seat)
    if not p then return end
    local square=getCell():getGridSquare(math.floor(p.x),math.floor(p.y),math.floor(p.z))
    if not square or square:isSolid() or square:isSolidTrans() or square:HasTree() then return end
    return p
end

function A.choose(s,now,nearOnly)
    local best,point,score=nil,nil,math.huge
    for seat=0,s.vehicle:getMaxPassengers()-1 do
        local p=A.point(s.vehicle,seat)
        if p then
            local distance=(s.npc:getX()-p.x)^2+(s.npc:getY()-p.y)^2
            local key=string.format("%.1f:%.1f",p.x,p.y)
            local penalty=not nearOnly and s.entryFailures and (s.entryFailures[key] or 0)>now and 10000 or 0
            if (not nearOnly or A.near(s,p,ProjectALife.DrivingEntry.boardReach))
                    and distance+penalty<score then
                best,point,score=seat,p,distance+penalty
            end
        end
    end
    return point,best
end

function A.start(s,now,retry)
    if ProjectALife.DrivingEntry.climbWaiting(s) then return false end
    if retry and s.walkTarget then
        s.entryFailures=s.entryFailures or {}
        s.entryFailures[string.format("%.1f:%.1f",s.walkTarget.x,s.walkTarget.y)]=now+6000
    end
    local p,seat=A.choose(s,now)
    if not p then
        s.entryCheckAt=now+1000
        if not s.entryWaiting then
            ProjectALife.DrivingLog.add("Waiting for a loaded, clear car entrance: "..s.uid)
            s.entryWaiting=true
        end
        return false
    end
    local previous=s.entrySeat
    if s.walkAction then ProjectALife.DrivingDemo.stopActor(s) end
    s.entrySeat,s.entryWaiting,s.retryApproach=seat,nil,retry or nil
    ProjectALife.DrivingEntry.walk(s,p)
    s.entryProgressAt,s.entryDistance=now,math.sqrt((s.npc:getX()-p.x)^2+(s.npc:getY()-p.y)^2)
    if previous~=seat then
        ProjectALife.DrivingLog.add("NPC "..s.uid.." approaching entrance "..(seat+1).." for assigned seat "..((s.seat or 0)+1)..".")
    end
    return true
end

function A.prepare(s,now)
    local E=ProjectALife.DrivingEntry
    if E.climbWaiting(s) then s.entryProgressAt=now return false end
    if now<(s.entryCheckAt or 0) then return s.walkAction~=nil end
    s.entryCheckAt=now+250
    local p,seat=A.choose(s,now,true)
    if p then
        if not s.walkAction or s.entrySeat~=seat then
            if s.walkAction then ProjectALife.DrivingDemo.stopActor(s) end
            s.entrySeat=seat
            E.walk(s,p)
        end
        return true
    end
    if not s.walkAction then return A.start(s,now,false) end
    if not A.point(s.vehicle,s.entrySeat) then return A.start(s,now,true) end
    local d=math.sqrt((s.npc:getX()-s.walkTarget.x)^2+(s.npc:getY()-s.walkTarget.y)^2)
    if not s.entryDistance or d<s.entryDistance-0.25 then s.entryDistance,s.entryProgressAt=d,now end
    if s.walkAction.status=="running" and now-(s.entryProgressAt or now)>=4000 then return A.start(s,now,true) end
    return true
end

return A
