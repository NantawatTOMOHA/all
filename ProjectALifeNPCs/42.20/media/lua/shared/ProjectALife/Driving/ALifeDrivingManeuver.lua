local T=require "ProjectALife/Driving/ALifeDrivingTuning"
local Modes=require "ProjectALife/Driving/ALifeDrivingModes"
require "ProjectALife/Driving/ALifeDrivingSteer"
local M={personTiles=8,persons={["A-Life NPC"]=true,player=true,zombie=true}}
ProjectALife.DrivingManeuver=M
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function direction(p) return p and p.dir or 1 end

function M.prepare(s,n,pos,speed)
    local path=n.path
    if not path then return end
    if n.gearPath~=path then
        n.gearPath,n.gearEnd=path,n.index
        n.pathDirection=direction(path[math.min(#path,n.index+1)])
    end
    while n.gearEnd<#path and direction(path[n.gearEnd+1])==n.pathDirection do n.gearEnd=n.gearEnd+1 end
    if n.gearEnd<#path and distance(pos,path[n.gearEnd])<0.22 and speed<0.05 then
        n.index=n.gearEnd
        n.pathDirection=direction(path[n.gearEnd+1])
        while n.gearEnd<#path and direction(path[n.gearEnd+1])==n.pathDirection do n.gearEnd=n.gearEnd+1 end
        s.turnIntegral=0
        ProjectALife.DrivingNavigation.report(s,n.pathDirection==-1 and "Backing along the checked turning path."
            or "Reverse turn complete; driving forward along the checked path.")
    end
    n.gearHold=(s.reversing and -1 or 1)~=n.pathDirection and speed>=0.05
    if not n.gearHold then
        if n.pathDirection==-1 and not s.reversing then n.plannedReverses=(n.plannedReverses or 0)+1 end
        s.reversing=n.pathDirection==-1 or nil
        s.plannedReverse=s.reversing
    end
    local best,bestDist,along,projection=n.index,math.huge,0,path[n.index]
    local nav=ProjectALife.DrivingNavigation
    if nav~=nil and nav.readsOn~=nil and nav.readsOn() then
        -- the same closest-segment search without a point table per segment: only the winner becomes a table
        local px,py,last=pos.x,pos.y,n.gearEnd
        local bx,by
        for i=n.index,math.min(last,n.index+24) do
            local p,q=path[i],path[math.min(last,i+1)]
            local dx,dy=q.x-p.x,q.y-p.y
            local length=math.sqrt(dx*dx+dy*dy)
            local t=length>0.001 and math.max(0,math.min(1,((px-p.x)*dx+(py-p.y)*dy)/(length*length))) or 0
            local x,y=p.x+dx*t,p.y+dy*t
            local d=math.sqrt((px-x)^2+(py-y)^2)
            if d<bestDist then best,bestDist,along,bx,by=i,d,length*t,x,y end
        end
        if bx~=nil then projection={x=bx,y=by} end
        n.index,n.trackAlong,n.projection,n.crossTrack=best,along,projection,bestDist
        n.offPath=ProjectALife.DrivingSteer.deviation(s,n,bestDist,getTimestampMs())
        return
    end
    for i=n.index,math.min(n.gearEnd,n.index+24) do
        local p,q=path[i],path[math.min(n.gearEnd,i+1)]
        local dx,dy=q.x-p.x,q.y-p.y
        local length=math.sqrt(dx*dx+dy*dy)
        local t=length>0.001 and math.max(0,math.min(1,((pos.x-p.x)*dx+(pos.y-p.y)*dy)/(length*length))) or 0
        local point={x=p.x+dx*t,y=p.y+dy*t}
        local d=distance(pos,point)
        if d<bestDist then best,bestDist,along,projection=i,d,length*t,point end
    end
    n.index,n.trackAlong,n.projection,n.crossTrack=best,along,projection,bestDist
    n.offPath=ProjectALife.DrivingSteer.deviation(s,n,bestDist,getTimestampMs())
end

-- Running totals of the path's segment lengths, kept with the navigation state: rebuilt when the path is replaced or
-- trimmed from the front (its first point changes), extended when points are appended.
function M.pathSums(n,path)
    local sums=n.lengthSums
    if sums==nil or n.lengthOf~=path or n.lengthFirst~=path[1] or (n.lengthCount or 0)>#path then
        sums={0}
        n.lengthSums,n.lengthOf,n.lengthFirst,n.lengthCount=sums,path,path[1],1
    end
    local count=n.lengthCount
    for i=count+1,#path do sums[i]=sums[i-1]+distance(path[i-1],path[i]) end
    n.lengthCount=#path
    return sums
end

function M.length(n,pos,ending)
    if not n.path then return 0 end
    local length=distance(pos,n.projection or n.path[n.index])-(n.trackAlong or 0)
    local nav=ProjectALife.DrivingNavigation
    if nav~=nil and nav.readsOn~=nil and nav.readsOn() then
        local last=ending or #n.path
        if last>n.index then
            local sums=M.pathSums(n,n.path)
            length=length+(sums[last]-sums[n.index])
        end
        return length
    end
    for i=n.index+1,ending or #n.path do length=length+distance(n.path[i-1],n.path[i]) end
    return length
end

function M.target(s,n,pos,heading,speed)
    local look=T.value(s,"lookMin")
    local lookahead=math.min(T.value(s,"lookMax"),look+speed*0.8)
    local preview=math.max(lookahead,math.min(T.value(s,"roadLookMax"),look+speed*T.value(s,"roadLookTime")))
    local curve=Modes.choose(s,n,heading,preview,getTimestampMs())
    if n.driveMode=="road" then
        lookahead=lookahead+(preview-lookahead)*math.max(0,1-curve/0.08)
    end
    if n.tight and not n.clearanceAligned then lookahead=math.min(lookahead,math.max(0.8,T.value(s,"plannerPadding")*5))
    elseif n.pathDirection==-1 then lookahead=math.min(lookahead,look)
    else lookahead=ProjectALife.DrivingSteer.lookahead(n,speed) end
    local target=n.path[n.gearEnd]
    local accumulated=-(n.trackAlong or 0)
    for i=n.index+1,n.gearEnd do
        local before,p=n.path[i-1],n.path[i]
        local len=distance(before,p)
        if accumulated+len>=lookahead then
            local t=math.max(0,math.min(1,(lookahead-accumulated)/math.max(0.001,len)))
            target={x=before.x+(p.x-before.x)*t,y=before.y+(p.y-before.y)*t}
            break
        end
        accumulated=accumulated+len
    end
    local bearing=math.atan2(target.y-pos.y,target.x-pos.x)
    local h=bearing+(n.pathDirection==-1 and math.pi or 0)
    s.pathCurvature=2*math.sin(ProjectALife.DrivingRoute.wrap(bearing-heading))/math.max(1,distance(pos,target))
    s.pathCurvature=math.max(-2/T.value(s,"turnRadius"),math.min(2/T.value(s,"turnRadius"),s.pathCurvature))
    n.lookahead,n.targetPoint=lookahead,target
    return h
end

function M.scan(s,n,pos,heading,speed,now)
    if now<(n.scanAt or 0) then return end
    n.scanAt=now+T.value(s,"scanMs")
    local R,N=ProjectALife.DrivingRoute,ProjectALife.DrivingNavigation
    local scene=R.scene(s.vehicle,s.tuning,true)
    R.departure(scene,s.vehicle,heading,n.pathDirection or (s.reversing and -1 or 1))
    n.clearDistance,n.obstacle,n.curveSpeed,n.tight=math.huge,nil,s.cruiseSpeed,false
    n.tightObstacle,n.tightDistance,n.clearanceAligned=nil,nil,false
    if n.path then
        local bend,pathHeading=Modes.preview(n,8)
        local aligning=pathHeading and math.abs(R.wrap(pathHeading-heading))>0.2
        n.clearanceAligned=n.pathDirection==1 and not n.offPath and not n.gearHold and bend<0.025
            and pathHeading~=nil and math.abs(R.wrap(pathHeading-heading))<0.12 and (n.crossTrack or 0)<=0.35
            and math.abs(n.observedYaw or 0)<0.15
        local clearancePadding=(bend>=0.06 or aligning or n.pathDirection==-1) and 0.65
            or math.min(0.3,math.max(0.15,T.value(s,"plannerPadding")+0.1))
        local travelled,previous=0,pos
        for i=n.index,n.gearEnd do
            local p=n.path[i]
            if i==n.index and n.projection then p={x=n.projection.x,y=n.projection.y,h=p.h} end
            travelled=travelled+distance(previous,p)
            if travelled>math.max(16,speed*4+speed*speed/4+6) then break end
            local hit=R.scan(s.vehicle,p.h,0,p,0,scene)
            if hit then n.clearDistance,n.obstacle=math.max(0,travelled-0.6),hit break end
            if travelled<8 and not n.tight then
                scene.padding=clearancePadding
                scene.clearanceForward=n.clearanceAligned and {x=pos.x,y=pos.y,fx=math.cos(heading),fy=math.sin(heading)} or nil
                local near=R.scan(s.vehicle,p.h,0,p,0,scene)
                if Modes.physical(near) then n.tight,n.tightObstacle,n.tightDistance=true,near,travelled end
                scene.padding,scene.clearanceForward=0,nil
            end
            previous=p
        end
        n.curveSpeed=math.min(n.curveSpeed,ProjectALife.DrivingSteer.cornerSpeed(s,n,speed))
    end
    if n.path and not n.offPath and not n.gearHold then
        M.target(s,n,pos,heading,speed)
        local reach=math.max(1.2,speed*0.35+speed*speed/5+0.6)
        reach=math.min(reach,M.length(n,pos,n.gearEnd))
        local steps=math.max(1,math.ceil(reach/0.25))
        local pose={x=pos.x,y=pos.y,h=heading}
        for i=0,steps do
            local along=reach*i/steps
            if i>0 then
                local response=math.min(1,along/math.max(0.5,speed*0.7))
                local observed=speed>0.15 and (n.observedYaw or 0)/(speed*n.pathDirection) or s.pathCurvature
                local curvature=observed+(s.pathCurvature-observed)*response
                pose=N.arc(pose,curvature,reach/steps*n.pathDirection)
            end
            local hit=R.scan(s.vehicle,pose.h,0,pose,0,scene)
            if hit then
                local clearance=math.max(0,along-0.25)
                if clearance<n.clearDistance then n.clearDistance,n.obstacle=clearance,hit end
                break
            end
        end
        local frontier=R.scan(s.vehicle,heading+(n.pathDirection==-1 and math.pi or 0),speed,nil,
            math.max(1.2,speed*0.35+speed*speed/5+0.6),scene)
        if frontier and frontier.reason=="unloaded road" and frontier.distance<n.clearDistance then
            n.clearDistance,n.obstacle=frontier.distance,frontier
        end
    else
        local hit=R.scan(s.vehicle,heading+(s.reversing and math.pi or 0),speed,nil,
            math.max(1.2,speed*0.35+speed*speed/5+0.6),scene)
        if hit and hit.distance<n.clearDistance then n.clearDistance,n.obstacle=hit.distance,hit end
    end
    if s.ram then n.obstacle,n.clearDistance,n.tight=nil,math.huge,false end
    s.obstacle=n.obstacle
end

function M.personLimit(obstacle)
    if obstacle and obstacle.distance<M.personTiles and M.persons[obstacle.reason] then
        return math.max(0,obstacle.distance-1.5)*0.6
    end
    return nil
end

function M.follow(s,n,heading,speed,now)
    local N=ProjectALife.DrivingNavigation
    local pos={x=s.vehicle:getX(),y=s.vehicle:getY()}
    if n.motionAt and now>n.motionAt then
        n.observedYaw=ProjectALife.DrivingRoute.wrap(heading-n.motionHeading)/math.max(0.01,(now-n.motionAt)/1000)
    end
    n.motionAt,n.motionHeading=now,heading
    M.prepare(s,n,pos,speed)
    M.scan(s,n,pos,heading,speed,now)
    local path=n.path
    N.search(s,n,heading,M.length(n,pos),now)
    if not n.path then
        s.detourPoints,s.detourIndex,s.speedReason=nil,nil,"waiting for path"
        s.driveMode,s.driveModeReason=nil,nil
        if speed<0.05 then s.reversing,s.plannedReverse=nil,nil end
        return heading,distance(pos,N.goal(s)),false,0
    end
    if path~=n.path then
        M.prepare(s,n,pos,speed)
        n.scanAt=0
        M.scan(s,n,pos,heading,speed,now)
    end
    local target=M.target(s,n,pos,heading,speed)
    local remaining=M.length(n,pos,n.gearEnd)
    local cusp=n.gearEnd<#n.path
    local stopPoint=s.route and s.route[n.goalIndex]
    local final=not cusp and n.complete and (not s.route or n.goalIndex==#s.route or stopPoint and stopPoint.kind=="dismount")
    local cap=math.min(s.cruiseSpeed,n.curveSpeed or s.cruiseSpeed)
    s.straightRun=n.pathDirection==1 and not n.offPath and not n.tight and not n.gearHold
        and (n.previewCurve or 0)<ProjectALife.DrivingSteer.straightCurve
    s.speedReason=cap<s.cruiseSpeed and "planned bend" or "selected speed"
    local narrowSpeed=math.min(1.2,0.85+math.max(0,T.value(s,"plannerPadding")-0.1)*3.5)
    if n.tight then
        local aligned=n.clearanceAligned and n.tightObstacle and not n.tightObstacle.moving and (n.clearDistance or math.huge)>8
        local gentle=n.pathDirection==1 and not n.gearHold and not n.offPath and (n.previewCurve or 0)<0.04
            and (n.modeAlignment or 0)<0.35 and (n.clearDistance or math.huge)>2
        if n.tightObstacle and not n.tightObstacle.moving and (aligned or gentle) then
            narrowSpeed=T.value(s,"precisionKmh")/3.6*(aligned and 1 or 0.6)
        elseif n.tightObstacle and not n.tightObstacle.moving and n.pathDirection==1
                and not n.offPath and (n.previewCurve or 0)<0.08 and (n.modeAlignment or 0)<0.5
                and (n.clearDistance or math.huge)>2 then
            narrowSpeed=math.min(1.5,T.value(s,"precisionKmh")/3.6*0.45)
        end
        local limit=math.sqrt(narrowSpeed*narrowSpeed+4*math.max(0,(n.tightDistance or 0)-1-speed*0.2))
        if limit<cap then cap,s.speedReason=limit,aligned and "passing nearby obstacle" or "lining up for narrow clearance" end
    end
    if n.pathDirection==-1 then cap=math.min(cap,T.value(s,"reverseKmh")/3.6) end
    local zombieHold=ProjectALife.Cars6~=nil and ProjectALife.Cars6.zombieHold(s,n.obstacle)==true
    if n.clearDistance<math.huge and not zombieHold then
        local style=ProjectALife.DrivingStyle
        local limit=style and style.brakeLimit(s,n.clearDistance,speed) or math.sqrt(4*math.max(0,n.clearDistance-0.7-speed*0.2))
        if limit<cap then cap,s.speedReason=limit,"obstacle clearance" end
    end
    local personLimit=nil
    if not zombieHold then personLimit=M.personLimit(n.obstacle) end
    if personLimit and personLimit<cap then cap,s.speedReason=personLimit,"person ahead" end
    if n.offPath and cap>T.value(s,"returnKmh")/3.6 then cap,s.speedReason=T.value(s,"returnKmh")/3.6,"returning to path" end
    if cusp then
        cap=math.min(cap,ProjectALife.DrivingDemo.straightSpeed(remaining,cap,s))
        if remaining<0.2 then cap=0 end
        s.speedReason="stopping before direction change"
    elseif not final then
        local limit=ProjectALife.DrivingDemo.straightSpeed(math.max(0,remaining-1),cap,s)
        if limit<cap then cap,s.speedReason=limit,"end of loaded path" end
    end
    if n.gearHold then cap,s.speedReason=0,"stopping before direction change" end
    n.remaining,s.detourIndex=remaining,n.index
    return target,remaining,final,cap
end

return M
