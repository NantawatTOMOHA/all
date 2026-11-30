local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife=ProjectALife or {}
local E={progressMs=10000,maxReplans=2}
ProjectALife.DrivingEscape=E

function E.damage(s)
    local snapshot={}
    local damaged=false
    local speed=ProjectALife.DrivingDemo.speed(s.vehicle)
    local function sample(key,value,eligible)
        if type(value)~="number" then return end
        snapshot[key]=value
        if eligible and s.escapeHealth and s.escapeHealth[key] and value<s.escapeHealth[key] then damaged=true end
    end
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        if type(member.npc.getHealth)=="function" then sample("crew:"..member.uid,member.npc:getHealth(),true) end
    end
    local v=s.vehicle
    if type(v.getPartCount)=="function" then
        for i=0,v:getPartCount()-1 do
            local part=v:getPartByIndex(i)
            local id=part:getId()
            local body=id:find("Window") or id:find("Windshield") or id:find("Door") or id=="TruckBed"
            if body then
                local parked=speed<0.3 and (s.escapeLastSpeed or 0)<0.3
                sample(id,part:getCondition(),parked)
            end
        end
    end
    s.escapeHealth,s.escapeLastSpeed=snapshot,speed
    return damaged
end

function E.attacker(s)
    local D=ProjectALife.DrivingDemo
    local now=getTimestampMs()
    for _,member in ipairs(D.members(s)) do
        local zombie=member.vehicleThreatZombie
        if zombie and member.vehicleThreatAt and now-member.vehicleThreatAt<=750 and Seats.vehicle(member.npc)==s.vehicle
                and not zombie:isDead() and not Seats.vehicle(zombie) and D.distance(zombie,s.vehicle)<3 then return zombie end
    end
    local zombies=getCell():getZombieList()
    for i=0,zombies:size()-1 do
        local npc=zombies:get(i)
        if not npc:isDead() and not Seats.vehicle(npc) and type(npc.isAttacking)=="function" and npc:isAttacking()
                and type(npc.getTarget)=="function" then
            local target=npc:getTarget()
            if target and type(target.getVehicle)=="function" and Seats.vehicle(target)==s.vehicle
                    and ProjectALife.DrivingDemo.distance(npc,s.vehicle)<8 then return npc end
        end
    end
end

function E.route(s,attacker,replan)
    local panel=ProjectALife.DrivingPanel
    local state=panel and panel.vehicles and panel.vehicles[s.vehicle:getId()]
    local route=state and state.route or s.route
    if not replan and route and #route>0 then return ProjectALife.DrivingRoute.transfer(route) end
    local R=ProjectALife.DrivingRoute
    local v=s.vehicle
    local f=v:getForwardVector(Vector3f.new())
    local heading=math.atan2(f:z(),f:x())
    local scene=R.scene(v,s.tuning)
    local best,bestScore
    for _,turn in ipairs({0,-0.45,0.45,-0.9,0.9,-1.35,1.35}) do
        local h=heading+turn
        for _,distance in ipairs({36,24,12}) do
            local point={x=v:getX()+math.cos(h)*distance,y=v:getY()+math.sin(h)*distance}
            if not R.scan(v,h,0,nil,distance,scene) then
                local score=distance-math.abs(turn)*8
                if attacker then
                    local away=math.sqrt((point.x-attacker:getX())^2+(point.y-attacker:getY())^2)
                    score=score+away*0.2
                end
                for _,failed in ipairs(s.escapeFailed or {}) do
                    if math.abs(R.wrap and R.wrap(h-failed) or h-failed)<0.4 then score=score-100 end
                end
                if not bestScore or score>bestScore then best,bestScore=point,score end
                break
            end
        end
    end
    return best and {best} or nil
end

function E.cancel(s)
    s.escapeUntil,s.escapeActive=nil,nil
    s.escapeProgress,s.escapeReplan,s.escapeReplans,s.escapeFailed=nil,nil,nil,nil
    s.escapeBlocked,s.escapeBlockedAt=nil,nil
    s.escapeSuppressedUntil=getTimestampMs()+10000
    s.speedGuard=math.max(s.speedGuard or 0,s.cruiseSpeed or 0)
    s.cruiseSpeed=(s.speedKmh or ProjectALife.DrivingDemo.defaultSpeedKmh)/3.6
end

function E.blocked(s,now)
    E.cancel(s)
    if ProjectALife.Cars6 ~= nil and ProjectALife.Cars6.escapeBlocked(s,now) then
        s.resumeIntent=false
        ProjectALife.DrivingDemoClient.message("Escape blocked, crew gets out",s.vehicle:getId())
        return
    end
    s.braking=s.phase~="seated" or nil
    s.resumeIntent=false
    s.stopReason="Escape blocked after repeated attempts; crew stays inside. Choose a new route or Get out."
    ProjectALife.DrivingDemoClient.message(s.stopReason,s.vehicle:getId())
end

function E.progress(s,now)
    if s.terrainWaiting or s.drivePending or s.parkPending or s.phase~="driving" then
        s.escapeProgress=nil
        return
    end
    local v,n=s.vehicle,s.navigation or {}
    local p=s.escapeProgress
    if not p then
        s.escapeProgress={x=v:getX(),y=v:getY(),at=now,reverses=n.reverseTotal or 0}
        return
    end
    local moved=(v:getX()-p.x)^2+(v:getY()-p.y)^2
    if moved>=64 and not s.reversing then
        s.escapeProgress={x=v:getX(),y=v:getY(),at=now,reverses=n.reverseTotal or 0}
        s.escapeReplans,s.escapeFailed=0,{}
        return
    end
    if now-p.at<E.progressMs and (n.reverseTotal or 0)-p.reverses<2 then return end
    if (s.escapeReplans or 0)>=E.maxReplans then E.blocked(s,now) return end
    local f=v:getForwardVector(Vector3f.new())
    s.escapeFailed=s.escapeFailed or {}
    s.escapeFailed[#s.escapeFailed+1]=math.atan2(f:z(),f:x())
    s.escapeReplan=true
    s.braking=true
    s.stopReason="Escape made no progress; stopping before choosing another clear route."
    ProjectALife.DrivingDemoClient.message(s.stopReason,v:getId())
end

function E.tick(s,now)
    local mode=ProjectALife.DrivingCarMode
    if mode and mode.get(s.vehicle:getId())=="attack" then return end
    if not s.manual or not s.entryComplete or s.exitAt or s.exitRequested or s.detaching then return end
    if now>=(s.escapeScanAt or 0) then
        s.escapeScanAt=now+250
        local damaged=E.damage(s)
        local attacker=E.attacker(s)
        local threat=damaged or attacker~=nil
        if s.escapeSuppressedUntil and now>=s.escapeSuppressedUntil then s.escapeSuppressedUntil=nil end
        if threat and s.escapeSuppressedUntil then s.escapeSuppressedUntil=now+10000
        elseif threat then
            if not s.escapeUntil then
                s.escapeProgress,s.escapeReplans,s.escapeFailed=nil,0,{}
                ProjectALife.DrivingDemoClient.message("Car under attack: crew escaping inside the car, accelerating toward its selected top speed where clear.")
            end
            s.escapeUntil=now+10000
            s.escapeAttacker=attacker
        end
    end
    if s.escapeUntil and now>=s.escapeUntil then
        s.escapeUntil,s.escapeAttacker=nil,nil
        s.escapeProgress,s.escapeReplans,s.escapeFailed=nil,nil,nil
        s.escapeReplan,s.escapeBlocked,s.escapeBlockedAt=nil,nil,nil
        s.speedGuard=math.max(s.speedGuard or 0,s.cruiseSpeed or 0)
        ProjectALife.DrivingDemoClient.message("Attack cleared; returning to normal driving acceleration.")
    end
    s.escapeActive=s.escapeUntil~=nil and not s.braking and not s.escapeSuppressedUntil
    s.cruiseSpeed=(s.speedKmh or ProjectALife.DrivingDemo.defaultSpeedKmh)/3.6
    if s.escapeActive then E.progress(s,now) end
    if s.braking or s.escapeSuppressedUntil then return end
    if not s.escapeActive or s.phase~="seated" or s.drivePending or s.parkPending
            or now<(s.escapeRetryAt or 0) then return end
    s.escapeRetryAt=now+2000
    local route=E.route(s,s.escapeAttacker,s.escapeReplan)
    if not route then
        s.escapeBlockedAt=s.escapeBlockedAt or now
        if now-s.escapeBlockedAt>=E.progressMs then E.blocked(s,now) return end
        if not s.escapeBlocked then ProjectALife.DrivingDemoClient.message("Under attack; no clear loaded escape path yet. Crew stays inside and retries.") end
        s.escapeBlocked=true return
    end
    s.escapeBlocked,s.escapeBlockedAt=nil,nil
    if s.escapeReplan then s.escapeReplans=(s.escapeReplans or 0)+1 end
    s.escapeReplan,s.escapeProgress=nil,nil
    ProjectALife.DrivingDemoClient.startDrive(s.vehicle:getId(),route,s.speedKmh)
end

return E
