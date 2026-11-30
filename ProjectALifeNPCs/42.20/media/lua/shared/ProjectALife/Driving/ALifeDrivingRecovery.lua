local T=require "ProjectALife/Driving/ALifeDrivingTuning"
local Recovery={distance=5,speed=1.2,timeout=10000,delay=750,stallDelay=750,unknownDelay=10000,reverseStallDelay=3000}
ProjectALife.DrivingRecovery=Recovery

function Recovery.contact(n)
    local o=n.obstacle
    return o and not o.moving and (o.reason=="vehicle" or o.reason=="solid obstacle"
        or o.reason=="wall or fence" or o.reason=="roadside object")
        and (n.clearDistance or o.distance or math.huge)<=0.8 and (o.distance or math.huge)<=1
end

function Recovery.remember(s,n,heading,now)
    local memory=n.failedApproaches or {}
    local x,y=s.vehicle:getX(),s.vehicle:getY()
    for i=#memory,1,-1 do
        local p=memory[i]
        if now-p.at>60000 or (p.x-x)^2+(p.y-y)^2<2.25 then table.remove(memory,i) end
    end
    memory[#memory+1]={x=x,y=y,h=heading,at=now}
    while #memory>4 do table.remove(memory,1) end
    n.failedApproaches=memory
end

function Recovery.applyMemory(n,search,now)
    local memory={}
    for _,p in ipairs(n.failedApproaches or {}) do
        if now-p.at<=60000 and (p.x-search.start.x)^2+(p.y-search.start.y)^2<900 then memory[#memory+1]=p end
    end
    search.failedApproaches=memory
    if #memory>0 then
        if ProjectALife.Cars6 ~= nil and ProjectALife.Cars6.recoverSearch(search) then return end
        search.roadOnly=false search.offroadFallback=true
    end
end

function Recovery.driveStall(s,n,now)
    if s.braking or s.terrainWaiting or n.reverse or s.reversing and not s.plannedReverse or n.gearHold
            or n.obstacle and n.obstacle.reason=="unloaded road" then
        n.driveProgress,n.driveStallMs,n.recoveryStop,n.retryProgress=nil,0,nil,nil
        return false
    end
    local v,retry=s.vehicle,n.retryProgress
    if not retry or now<retry.at or (n.reverseFinishedAt or 0)>retry.at
            or (v:getX()-retry.x)^2+(v:getY()-retry.y)^2>=0.0625 then
        n.retryProgress={x=v:getX(),y=v:getY(),at=now}
    elseif now-retry.at>=(ProjectALife.Cars5 and ProjectALife.Cars5.stallRetryMs(Recovery.unknownDelay) or Recovery.unknownDelay) then
        n.driveProgress,n.driveStallMs=retry,now-retry.at
        return true
    end
    if n.recoveryStop then return true end
    local contact=Recovery.contact(n)
    if not contact and (not n.path or (n.remaining or 0)<1.6 or math.abs(s.targetSpeed or 0)<0.35) then
        n.driveProgress,n.driveStallMs=nil,now-n.retryProgress.at return false
    end
    local p=n.driveProgress
    if not p or now<p.at or (v:getX()-p.x)^2+(v:getY()-p.y)^2>=0.0625 then
        n.driveProgress,n.driveStallMs={x=v:getX(),y=v:getY(),at=now},0
        return false
    end
    n.driveStallMs=now-p.at
    return n.driveStallMs>=(contact and Recovery.stallDelay or Recovery.unknownDelay)
end

function Recovery.progress(s,n,now)
    local v,o=s.vehicle,n.obstacle
    if s.braking or s.terrainWaiting or not o or o.moving
            or o.reason~="vehicle" and o.reason~="solid obstacle" and o.reason~="wall or fence" and o.reason~="roadside object" then
        n.progressMark,n.recoveryStop=nil,nil
        return false
    end
    local p=n.progressMark
    if not p or now<p.at or (v:getX()-p.x)^2+(v:getY()-p.y)^2>=1 then
        n.progressMark={x=v:getX(),y=v:getY(),at=now}
        n.recoveryStop=nil
        return false
    end
    return now-p.at>=2000
end

function Recovery.update(s,n,heading,speed,now)
    local R,D,N=ProjectALife.DrivingRoute,ProjectALife.DrivingDemo,ProjectALife.DrivingNavigation
    local v=s.vehicle
    local reverse=n.reverse
    if s.ram then return end
    if not reverse then
        local motionStall=Recovery.driveStall(s,n,now)
        local creeping=Recovery.progress(s,n,now)
        if s.braking or s.terrainWaiting or n.obstacle and n.obstacle.reason=="unloaded road" then return end
        if not motionStall and (s.plannedReverse or n.hasManeuver and not n.obstacle and not n.offPath
                or n.search and n.search.maneuver) then return end
        local last=n.reverseEnd
        if last and speed>0.5 and (v:getX()-last.x)^2+(v:getY()-last.y)^2>=100 then
            n.reverseCount,n.lastReverseObstacle,n.reverseEnd,n.reverseFinishedAt=0,nil,nil,nil
            n.reverseRetryUntil=nil
        end
        local waiting=motionStall or not n.path or n.obstacle or n.offPath or not n.complete and (n.remaining or math.huge)<1.6
        if speed>0.15 and not creeping and not motionStall or not waiting then n.blockedSince=nil return end
        if not n.obstacle and not motionStall and not creeping then return end
        local front=n.obstacle or {x=v:getX(),y=v:getY(),distance=0,
            reason=motionStall and "unresolved physical resistance" or "blocked forward path"}
        n.blockedSince=n.blockedSince or (motionStall and n.driveProgress.at or creeping and n.progressMark.at or now)
        local stalled=n.path and n.obstacle and (n.clearDistance or math.huge)<=0.8 and (front.distance or 0)<=1
            and now-n.blockedSince>=Recovery.stallDelay
        stalled=stalled or motionStall or creeping and (front.distance or 0)<=2
        local exhausted=not n.complete and n.remaining~=nil and n.remaining<1.6
        if not n.failedAt and not stalled and not exhausted then return end
        if now-n.blockedSince<T.value(s,"reverseDelay",Recovery.delay) then return end
        if n.reverseFinishedAt and now-n.reverseFinishedAt<T.value(s,"reverseRetryMs") then return end
        if n.reverseRetryUntil and now<n.reverseRetryUntil then return end
        local blockade=ProjectALife.DrivingBlockade
        if blockade and blockade.enabled() and not blockade.skip(s) and (n.reverseCount or 0)>=blockade.settings.reverseLimit then
            blockade.dismount(s,"recovery_exhausted","blockade",now)
            N.report(s,"Repeated reverse recovery made no forward progress; stopping to continue on foot.")
            return heading,0,false,0
        end
        local reverseDistance=T.value(s,"reverseDistance",Recovery.distance)
        local rearScene=R.departure(R.scene(v,s.tuning,true),v,heading,-1)
        local rear=R.rear(v,heading,0,reverseDistance+0.7,rearScene)
        local distance=rear and math.min(reverseDistance,math.max(0,rear.distance-0.8)) or reverseDistance
        if distance<1 then
            N.report(s,"Obstacle blocks the turn; there is no clear space behind to reverse.")
            n.noReverseSpace=true
            return
        end
        if speed>=0.05 then
            n.recoveryStop=true
            s.driveMode,s.speedReason="Precision manoeuvre","stopping before reverse recovery"
            s.driveModeReason="reverse recovery"
            s.pathCurvature=0
            return heading,n.remaining or 0,false,0
        end
        reverse={x=v:getX(),y=v:getY(),h=heading,started=now,distance=distance,progress=0,progressAt=now}
        n.noReverseSpace=nil
        if Recovery.contact(n) and not s.plannedReverse then Recovery.remember(s,n,heading,now) end
        n.progressMark,n.recoveryStop,n.driveProgress,n.driveStallMs,n.retryProgress=nil,nil,nil,0,nil
        n.reverse,n.lastReverseObstacle=reverse,{x=front.x,y=front.y,reason=front.reason}
        n.reverseCount=(n.reverseCount or 0)+1
        n.reverseTotal=(n.reverseTotal or 0)+1
        n.path,n.search,n.markers,n.index=nil,nil,{},1
        n.deadEndPath=nil
        s.detourPoints,s.detourIndex=nil,nil
        N.report(s,string.format("Reverse attempt %d: up to %.1f tiles into checked clear space away from %s%s.",
            n.reverseCount,distance,front.reason,stalled and " after the planned path made no progress" or ""))
    end
    s.reversing=true
    s.driveMode="Precision manoeuvre"
    s.driveModeReason="reverse recovery"
    s.plannedReverse=nil
    local backed=(reverse.x-v:getX())*math.cos(reverse.h)+(reverse.y-v:getY())*math.sin(reverse.h)
    local remaining=math.max(0,reverse.distance-backed)
    if not reverse.progressAt or now<reverse.progressAt or backed-(reverse.progress or 0)>=0.25 then
        reverse.progress,reverse.progressAt=backed,now
    end
    local rearScene=R.departure(R.scene(v,s.tuning,true),v,heading,-1)
    local rear=R.rear(v,heading,speed,math.max(1.2,speed*0.35+speed*speed/5+0.6),rearScene)
    local cap=D.straightSpeed(remaining,math.min(T.value(s,"reverseKmh",Recovery.speed*3.6)/3.6,s.cruiseSpeed),s)
    if rear then
        local available=math.max(0,rear.distance-0.7-speed*0.2)
        cap=math.min(cap,math.sqrt(4*available))
        if cap<0.05 then reverse.stopping,reverse.stopReason=true,"rear obstacle" end
    end
    if remaining<0.12 then reverse.stopping,reverse.stopReason=true,"distance reached"
    elseif not reverse.stopping and math.abs(D.wrap(heading-reverse.h))>0.35 then reverse.stopping,reverse.stopReason=true,"heading changed"
    elseif not reverse.stopping and now-reverse.progressAt>=Recovery.reverseStallDelay then reverse.stopping,reverse.stopReason=true,"no progress"
    elseif not reverse.stopping and now-reverse.started>Recovery.timeout then reverse.stopping,reverse.stopReason=true,"time limit" end
    if reverse.stopping then
        cap=0
        if speed<0.05 then
            n.reverse,n.failedAt,n.blockedSince,s.reversing=nil,nil,nil,nil
            n.reverseFinishedAt,n.reverseEnd=now,{x=v:getX(),y=v:getY()}
            local failed=reverse.stopReason=="no progress" or reverse.stopReason=="time limit"
            n.reverseRetryUntil=failed and now+math.max(Recovery.unknownDelay,T.value(s,"reverseRetryMs")) or nil
            n.retryAt,n.scanAt=0,0
            N.report(s,reverse.stopReason=="no progress" and "Reverse made no useful progress; retrying the forward path before another recovery."
                or reverse.stopReason=="time limit" and "Reverse reached its time limit; retrying the forward path before another recovery."
                or "Reverse manoeuvre finished; finding a new forward path.")
            return
        end
    end
    n.remaining,s.speedReason=remaining,"reverse manoeuvre"
    n.obstacle,s.obstacle=rear,rear
    n.clearDistance=rear and rear.distance or math.huge
    return reverse.h,remaining,false,cap
end

return Recovery
