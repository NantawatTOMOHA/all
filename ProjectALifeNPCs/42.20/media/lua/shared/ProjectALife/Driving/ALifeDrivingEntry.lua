local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local Entry = { timeout = 60000, exitTimeout = 30000, walkAwayStallMs = 10000, boardReach = 1.4, holdReach = 1.6, serverBoardReach = 1.65,
    crowdSolidity = setmetatable({}, { __mode = "k" }) }
ProjectALife.DrivingEntry = Entry
local Access=require "ProjectALife/Driving/ALifeDrivingAccess"
local Hands=require "ProjectALife/Driving/ALifeDrivingHands"

function Entry.entrance(vehicle, seat)
    seat = seat or 0
    local part = vehicle:getPassengerDoor(seat)
    local areaId = part and part:getArea()
    local area = areaId and vehicle:getScript():getAreaById(areaId)
    if area then
        local p = vehicle:areaPositionWorld4PlayerInteract(area)
        return { x = p:getX(), y = p:getY(), z = vehicle:getZ() }
    end
    local position = vehicle:getPassengerPosition(seat, "outside")
    if not position then return end
    local offset=position:getOffset()
    if math.abs(offset:x())+math.abs(offset:z())<0.01 then return end
    local p = vehicle:getPassengerPositionWorldPos(position, Vector3f.new())
    return { x = p:x(), y = p:y(), z = vehicle:getZ() }
end

function Entry.point(vehicle,seat)
    seat=seat or 0
    local direct=Entry.entrance(vehicle,seat)
    if direct then return direct,seat end
    local inside=vehicle:getPassengerPosition(seat,"inside")
    if not inside then return end
    local origin=vehicle:getPassengerPositionWorldPos(inside,Vector3f.new())
    local nearest,entrance,distance=nil,nil,math.huge
    for other=0,vehicle:getMaxPassengers()-1 do
        local p=Entry.entrance(vehicle,other)
        if p then
            local d=(p.x-origin:x())^2+(p.y-origin:y())^2
            if d<distance then nearest,entrance,distance=p,other,d end
        end
    end
    return nearest,entrance
end

function Entry.check(npc, vehicle)
    if not Entry.point(vehicle) then return "The car has no driver entry position." end
end

function Entry.init(s)
    s.phase = "approach"
end

function Entry.near(s, point, distance)
    return (s.npc:getX() - point.x) ^ 2 + (s.npc:getY() - point.y) ^ 2 <= distance ^ 2
        and math.abs(s.npc:getZ() - point.z) < 0.2
end

function Entry.report(s)
    local reports={}
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        reports[#reports+1]={uid=member.uid,generation=member.generation,seat=member.seat or 0,entrySeat=member.entrySeat,
            x=member.npc:getX(),y=member.npc:getY(),z=member.npc:getZ()}
    end
    return reports
end

function Entry.vehicleMatches(vehicle,p)
    if type(p)~="table" then return false end
    for _,name in ipairs({"x","y","z","heading"}) do if not ProjectALife.DrivingRoute.finite(p[name]) then return false end end
    local forward=vehicle:getForwardVector(Vector3f.new())
    local heading=math.atan2(forward:z(),forward:x())
    return (vehicle:getX()-p.x)^2+(vehicle:getY()-p.y)^2<0.75^2 and math.abs(vehicle:getZ()-p.z)<0.2
        and math.abs(ProjectALife.DrivingDemo.wrap(heading-p.heading))<0.2
end

function Entry.confirm(s,reports,player)
    local members=ProjectALife.DrivingDemo.members(s)
    if type(reports)~="table" or #reports~=#members then return false end
    for i,member in ipairs(members) do
        local r=reports[i]
        local p=type(r)=="table" and (r.entrySeat~=nil and Access.point(s.vehicle,r.entrySeat) or
            r.entrySeat==nil and Entry.point(s.vehicle,member.seat))
        local owner=member.npc:getOwnerPlayer()
        if type(r)~="table" or not p or r.uid~=member.uid or r.generation~=member.generation
                or r.seat~=(member.seat or 0) or not owner or owner:getOnlineID()~=player:getOnlineID() then return false end
        for _,k in ipairs({"x","y","z"}) do if not ProjectALife.DrivingRoute.finite(r[k]) then return false end end
        if (r.x-p.x)^2+(r.y-p.y)^2>Entry.serverBoardReach^2 or math.abs(r.z-p.z)>0.2
                or not Entry.near(member,p,24) then return false end
        if r.entrySeat~=nil and not Access.clear(r,p) then return false end
    end
    return true
end

function Entry.restoreCrowd(npc)
    local solid=Entry.crowdSolidity[npc]
    if solid~=nil then
        npc:setSolid(solid)
        Entry.crowdSolidity[npc]=nil
    end
end

function Entry.crowd(members)
    for _,member in ipairs(members) do
        local npc=member.npc
        local crowded=false
        if member.phase=="approach" and not Seats.vehicle(npc) and type(npc.setSolid)=="function" and type(npc.isSolid)=="function"
                and (npc:getX()-member.vehicle:getX())^2+(npc:getY()-member.vehicle:getY())^2<=36 then
            for _,other in ipairs(members) do
                local mate=other.npc
                if mate~=npc and other.phase=="approach" and not Seats.vehicle(mate)
                        and math.abs(npc:getZ()-mate:getZ())<0.2
                        and (npc:getX()-mate:getX())^2+(npc:getY()-mate:getY())^2<1.2^2 then
                    crowded=true break
                end
            end
        end
        if crowded then
            if Entry.crowdSolidity[npc]==nil then Entry.crowdSolidity[npc]=npc:isSolid() end
            npc:setSolid(false)
        else Entry.restoreCrowd(npc) end
    end
end

function Entry.clear(npc,keepHands)
    if not keepHands then
        Hands.restore(npc)
        npc:clearVariable("ALifeDrivingAim")
        npc:clearVariable("ALifeDrivingShot")
    end
    Entry.restoreCrowd(npc)
    npc:clearVariable("ALifeDrivingSeated")
    npc:clearVariable("ALifeDrivingAnimDone")
    npc:setBumpDone(true)
    npc:setVariable("BumpDone", true)
    npc:setVariable("BumpAnimFinished", true)
    npc:setBumpType("")
end

function Entry.seated(npc)
    Entry.clear(npc,true)
    if Seats.vehicle(npc) then
        Hands.stow(npc)
        npc:setVariable("ALifeDrivingSeated", true)
    end
end

function Entry.climbWaiting(s)
    local traversal=ProjectALife.ObstacleTraversal
    return traversal and type(traversal.isBusy)=="function" and traversal.isBusy(s.npc)==true
end

function Entry.installMovement()
    local movement=ProjectALife.Movement
    local demo=ProjectALife.DrivingDemo
    if not movement or not demo.member then return end
    if movement.noClimb and not Entry.originalNoClimb then
        Entry.originalNoClimb=movement.noClimb
        movement.noClimb=function(actor)
            local member=actor and demo.member(actor.uid)
            if member and (member.phase=="approach" or member.phase=="walkaway") then return false end
            return Entry.originalNoClimb(actor)
        end
    end
    if type(movement.begin)=="function" and not Entry.originalBegin then
        Entry.originalBegin=movement.begin
        movement.begin=function(actor,shell,target,options)
            if demo.member(shell) and not (options and options.drivingEntry) then return nil,"driving_command_priority" end
            return Entry.originalBegin(actor,shell,target,options)
        end
    end
end

function Entry.walkIssue(s)
    local movement, registry = ProjectALife.Movement, ProjectALife.ActorRegistry
    local actor = registry and type(registry.read)=="function" and registry.read(s.uid)
    if not actor or actor.generation~=s.generation then return "NPC actor record is no longer loaded." end
    if actor.lifecycle=="dead" or s.npc and type(s.npc.isDead)=="function" and s.npc:isDead() then
        return "NPC is dead."
    end
    if not s.npc or not movement or type(movement.begin)~="function" then return "NPC walking controller is unavailable." end
    return nil,actor
end

function Entry.walk(s, target)
    local issue,actor=Entry.walkIssue(s)
    if issue then
        if s.phase~="walkaway" then error(issue) end
        s.walkAction,s.walkTarget={status="complete",result="unavailable_walkaway"},target
        Entry.skipWalkAway(s,issue)
        return
    end
    s.walkSkipped=nil
    if s.phase=="walkaway" then
        local goal=s.walkAwayTarget
        if s.walkPhase~="walkaway" or not goal or goal.x~=target.x or goal.y~=target.y or goal.z~=target.z then
            s.walkAwayTarget={x=target.x,y=target.y,z=target.z}
            s.walkAwayProgress={x=s.npc:getX(),y=s.npc:getY(),at=getTimestampMs()}
        end
    end
    local movement=ProjectALife.Movement
    if Entry.climbWaiting(s) then
        s.walkAction,s.walkTarget={status="failed",result="movement_climb_settle"},target
        return
    end
    local freshApproach = s.phase == "approach" and (s.walkPhase ~= s.phase or s.retryApproach)
    s.retryApproach,s.walkRetryAt=nil,nil
    if s.walkPhase~=s.phase then s.walkRetries=0 end
    s.walkPhase,s.walkArrived=s.phase,nil
    Entry.clear(s.npc)
    if ProjectALife.Animations then ProjectALife.Animations.clear(s.npc) end
    if s.phase == "approach" and (s.entrySeat~=nil and Access.near(s,target,Entry.boardReach)
            or s.entrySeat==nil and Entry.near(s,target,Entry.boardReach)) then
        s.walkAction, s.walkTarget = { status = "complete", result = "already_at_door" }, target
        return
    end
    if freshApproach and type(movement.goalRefused) == "function" and movement.refusedGoals
            and movement.goalRefused(s.uid, target, getTimestampMs()) then
        local refused = movement.refusedGoals[s.uid]
        if type(movement.clearRefusal) == "function" then refused = movement.clearRefusal(s.uid, target, getTimestampMs()) or refused end
        ProjectALife.DrivingLog.add(string.format("Fresh door approach for %s seat=%s: retrying previous walking goal (%.1fs cooldown remaining).",
            tostring(s.uid), tostring(s.seat or 0), math.max(0, refused.untilMs - getTimestampMs()) / 1000))
        if type(movement.clearRefusal) ~= "function" then movement.refusedGoals[s.uid] = nil end
    end
    local walkTimeout=15000
    if s.manual then walkTimeout=math.max(walkTimeout,(math.sqrt((s.npc:getX()-target.x)^2+(s.npc:getY()-target.y)^2)/0.8+15)*1000) end
    local action, reason = movement.begin(actor, s.npc, target,
        { pace = "walk", tolerance = 0.35, timeoutMs = walkTimeout, entranceClaim = false, doorsOnly = false, drivingEntry = true })
    s.walkAction = action or { status = "failed", result = reason or "movement_path_unavailable" }
    s.walkTarget = target
end

function Entry.skipWalkAway(s,reason)
    if not s.walkSkipped then
        s.walkSkipped=reason
        ProjectALife.DrivingLog.add("NPC "..tostring(s.uid).." exited; walk-away omitted: "..reason)
    end
    return true
end

function Entry.safeOutside(s)
    local npc,car,target=s.npc,s.vehicle,s.walkTarget
    if not npc or not car or not target or type(npc.getVehicle)~="function" or Seats.vehicle(npc)
            or not Entry.near(s,target,2) or math.abs(npc:getZ()-car:getZ())>=0.2
            or ProjectALife.DrivingDemo.speed(car)>0.15 then return false end
    if isClient() and not ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0)) then return false end
    for seat=0,car:getMaxPassengers()-1 do if car:getCharacter(seat)==npc then return false end end
    local p={x=npc:getX(),y=npc:getY(),z=npc:getZ()}
    if not Access.clear(p,p) then return false end
    local extents=car:getScript():getExtents()
    local forward=car:getForwardVector(Vector3f.new())
    local dx,dy=p.x-car:getX(),p.y-car:getY()
    local along=dx*forward:x()+dy*forward:z()
    local across=-dx*forward:z()+dy*forward:x()
    return math.abs(along)>math.max(1,extents:z()/2)+0.1
        or math.abs(across)>math.max(0.6,extents:x()/2)+0.1
end

function Entry.walked(s)
    if s.phase=="walkaway" then
        if s.walkSkipped then return true end
        local issue=Entry.walkIssue(s)
        if issue then return Entry.skipWalkAway(s,issue) end
    end
    local reach = s.phase == "approach" and Entry.boardReach or 0.6
    if s.walkArrived and s.phase=="approach" then reach=Entry.holdReach end
    local climbWaiting=Entry.climbWaiting(s)
    if climbWaiting then return false end
    if s.phase=="walkaway" and s.walkAwayProgress then
        local p,now=s.walkAwayProgress,getTimestampMs()
        if now<p.at or (s.npc:getX()-p.x)^2+(s.npc:getY()-p.y)^2>=0.25^2 then
            s.walkAwayProgress={x=s.npc:getX(),y=s.npc:getY(),at=now}
        elseif now-p.at>=Entry.walkAwayStallMs and Entry.safeOutside(s) then
            ProjectALife.DrivingDemo.stopActor(s)
            s.walkArrived=true
            return Entry.skipWalkAway(s,"walk-away target unreachable; NPC is already safely outside the car")
        end
    end
    local reached=s.phase=="approach" and s.entrySeat~=nil and Access.near(s,s.walkTarget,reach)
        or (s.phase~="approach" or s.entrySeat==nil) and Entry.near(s,s.walkTarget,reach)
    if not climbWaiting and reached then
        if not s.walkArrived then ProjectALife.DrivingDemo.stopActor(s) s.walkArrived=true end
        return true
    end
    if s.walkAction.status ~= "running" then
        local distance = math.sqrt((s.npc:getX() - s.walkTarget.x) ^ 2 + (s.npc:getY() - s.walkTarget.y) ^ 2)
        local result=tostring(s.walkAction.result)
        local recoverable=s.walkAction.status=="complete" or result=="movement_opening_impassable"
            or result=="movement_goal_refused" or result=="movement_path_rejected" or result=="movement_timeout"
            or result=="movement_climb_refused" or result=="movement_climb_settle"
            or result=="movement_ground_recovery" or result=="movement_frozen"
            or result=="driving_demo" or result=="combat_freeze:path_no_progress" or result=="actor_action_conflict"
        local safeWalkaway=s.phase=="walkaway" and recoverable and Entry.safeOutside(s)
        if (s.manual and (s.phase=="approach" or s.phase=="walkaway" and result=="actor_action_conflict") or safeWalkaway) and recoverable then
            local now=getTimestampMs()
            if not s.walkRetryAt then
                s.walkRetryAt=now+1500
                local nextStep=(result=="movement_climb_refused" or result=="movement_climb_settle")
                    and "Retrying with A-Life obstacle traversal enabled." or "Retrying automatically."
                ProjectALife.DrivingLog.add(string.format("Crew %s waiting: %s seat=%s, %.1f tiles to %s; %s. %s",
                    s.phase,tostring(s.uid),tostring(s.seat or 0),distance,s.phase=="walkaway" and "exit point" or "door",result,nextStep))
            elseif now>=s.walkRetryAt and not climbWaiting then
                s.walkRetries=(s.walkRetries or 0)+1
                ProjectALife.DrivingDemo.stopActor(s)
                s.retryApproach=true
                if s.phase=="approach" and s.entrySeat~=nil then
                    if not Access.start(s,now,true) then s.walkRetryAt=now+1000 end
                else Entry.walk(s,s.walkTarget) end
            end
            return false
        end
        local retryable=s.walkAction.status=="complete" or (s.walkAction.status=="cancelled"
            and (s.walkAction.result=="driving_demo" or s.walkAction.result=="combat_freeze:path_no_progress"))
        if retryable and (s.walkRetries or 0)<3 then
            s.walkRetries=(s.walkRetries or 0)+1
            ProjectALife.DrivingLog.add(string.format("Repath %s seat=%s: walk ended %.2f tiles before assigned door/exit point (attempt %d).",
                tostring(s.uid),tostring(s.seat or 0),distance,s.walkRetries))
            ProjectALife.DrivingDemo.stopActor(s)
            Entry.walk(s,s.walkTarget)
            return false
        end
        return false, string.format("NPC %s path stopped: %s/%s, %.2f tiles from target (height difference %.2f).",
            s.phase, tostring(s.walkAction.status), tostring(s.walkAction.result), distance,
            math.abs(s.npc:getZ() - s.walkTarget.z))
    end
    return false
end

function Entry.awayPoint(s)
    local p = Entry.point(s.vehicle, s.seat)
    if p == nil then return nil, "No entrance for this seat." end
    local dx, dy = p.x - s.vehicle:getX(), p.y - s.vehicle:getY()
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.1 then return nil, "Cannot find a direction away from the driver door." end
    dx, dy = dx / length, dy / length
    for _, side in ipairs({ 0, 1, -1 }) do
        local target = { x = p.x + dx * 2 - dy * side, y = p.y + dy * 2 + dx * side, z = p.z }
        local square = getCell():getGridSquare(math.floor(target.x), math.floor(target.y), math.floor(target.z))
        if square and square:isFree(false) then return target end
    end
    return nil, "No clear space beside the car for the NPC to walk away."
end

function Entry.away(s)
    local target, reason = Entry.awayPoint(s)
    if target == nil then error(reason) end
    return target
end

return Entry
