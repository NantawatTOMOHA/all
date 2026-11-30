local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife=ProjectALife or {}
local X={}
ProjectALife.DrivingDetach=X

function X.issue(s)
    if not s then return end
    if s.detaching then return "An NPC is already leaving this car. Wait until they are clear." end
    if not s.manual or (s.phase~="seated" and s.phase~="driving") or s.joining or s.joinPending
            or s.drivePending or s.parkPending or s.exitAt or s.exitRequested then
        return "Wait for boarding or the current vehicle command to finish."
    end
end

function X.find(binding,uid,generation)
    for _,spec in ipairs(binding and binding.crew or {}) do
        if spec.uid==uid and spec.generation==generation then return spec end
    end
end

function X.remove(binding,uid,generation,promoted)
    for i=#binding.crew,1,-1 do
        local spec=binding.crew[i]
        if spec.uid==uid and spec.generation==generation then table.remove(binding.crew,i)
        elseif promoted and spec.uid==promoted then spec.seat=0 end
    end
    table.sort(binding.crew,function(a,b) return a.seat<b.seat end)
    if binding.crew[1] and binding.crew[1].seat~=0 then binding.crew[1].seat=0 end
    binding.revision=binding.revision+1
end

function X.begin(s,binding,uid,generation,serial)
    local D=ProjectALife.DrivingDemo
    local spec=X.find(binding,uid,generation)
    if not spec then return "This NPC is no longer attached to this car." end
    local reason=X.issue(s)
    if reason then return reason end
    local member
    if s then
        for _,m in ipairs(D.members(s)) do
            if m.uid==uid and m.generation==generation then member=m break end
        end
    end
    if not member then X.remove(binding,uid,generation) return end
    if Seats.vehicle(member.npc)~=s.vehicle then return "Wait for this NPC to finish boarding or exiting." end
    local copy={npc=member.npc,vehicle=s.vehicle,uid=uid,generation=generation,seat=member.seat or 0,manual=true,phase="seated"}
    s.detaching={member=copy,serial=serial,stage="stopping"}
    s.lastJoin=nil
    spec.detaching=true
    s.braking=s.phase=="driving" or nil
    s.stopReason="Stopping to let the detached NPC out. Route retained."
    return nil,true
end

function X.cancel(s,binding,uid,generation)
    local job=s and s.detaching
    if not job or job.stage~="stopping" or job.member.uid~=uid or job.member.generation~=generation then
        return "This NPC has already begun exiting; wait until they are clear."
    end
    local spec=X.find(binding,uid,generation)
    if spec then spec.detaching=nil end
    s.detaching=nil
    s.stopReason="NPC detach cancelled. Attachment and route kept."
end

function X.cleanup(s,owner)
    local binding=owner.bindings[s.vehicle:getId()]
    for _,spec in ipairs(binding and binding.crew or {}) do spec.detaching=nil end
    s.detaching=nil
end

function X.exitReady(s)
    local D,E=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
    local job=s.detaching
    if not job or job.stage~="stopping" or s.phase~="seated" or D.speed(s.vehicle)>0.05 then return false,"Waiting for the car to stop." end
    local m=job.member
    if getVehicleById(s.vehicle:getId())~=s.vehicle then return false,"Waiting for the car and terrain to load." end
    local point=E.point(s.vehicle,m.seat)
    if not point or not getCell():getGridSquare(math.floor(point.x),math.floor(point.y),math.floor(point.z)) then
        return false,"Waiting for the exit terrain to load."
    end
    if s.vehicle:isExitBlocked(m.npc,m.seat) then return false,"Exit blocked. Waiting for space beside the door." end
    local target=E.awayPoint(m)
    if target==nil then return false,"Waiting for clear space to walk away." end
    job.away=target
    return true
end

function X.exit(s,binding,promoted)
    local job=s.detaching
    if not job or job.stage~="stopping" then return end
    local D,E=ProjectALife.DrivingDemo,ProjectALife.DrivingEntry
    local m,v=job.member,s.vehicle
    if m.seat==0 then
        local replacement
        for i,r in ipairs(s.riders or {}) do
            if promoted~=false and (not promoted or r.uid==promoted) and not r.npc:isDead()
                    and (v:getCharacter(r.seat)==r.npc or promoted and v:getDriver()==r.npc) then
                replacement={member=r,index=i} break
            end
        end
        job.replacement=replacement
    end
    D.stopActor(m) E.clear(m.npc)
    if Seats.vehicle(m.npc)==v and not Seats.exit(v,m.npc) then error("NPC exit was refused.") end
    m.npc:setCollidable(true)
    m.npc:clearVariable("bEnteringVehicle")
    if m.seat==0 then
        local replacement=job.replacement
        if replacement then
            local r=replacement.member
            if v:getDriver()~=r.npc then v:switchSeat(r.npc,0) end
            if v:getDriver()~=r.npc then error("Remaining passenger could not take the driver seat.") end
            v:setCharacterPosition(r.npc,0,"inside") v:playPassengerAnim(0,"idle") E.seated(r.npc)
            s.npc,s.uid,s.generation=r.npc,r.uid,r.generation
            s.seat=0
            table.remove(s.riders,replacement.index)
            promoted=r.uid
        else s.emptyCrew=true end
    else
        for i=#s.riders,1,-1 do if s.riders[i].uid==m.uid then table.remove(s.riders,i) end end
    end
    X.remove(binding,m.uid,m.generation,promoted)
    job.stage,job.member.phase,job.exitedAt="walkaway","walkaway",getTimestampMs()
    job.promoted=promoted
end

function X.done(s)
    local m=s.detaching and s.detaching.member
    if m then ProjectALife.DrivingDemo.stopActor(m) ProjectALife.DrivingEntry.clear(m.npc) end
    s.lastDetach=s.detaching and s.detaching.serial or s.lastDetach
    s.detaching=nil
    s.stopReason="NPC detached. Route retained; press Start drive to continue."
end

function X.serverTick(s)
    local job=s.detaching
    if not s.distributedCrew or not job or job.stage~="distributed" then return end
    local S,Q=ProjectALife.DrivingDemoServer,ProjectALife.DrivingPassengers
    local binding=S.bindings[s.vehicle:getId()]
    local m=job.member
    local spec=Q.spec(binding,m.uid,m.generation)
    if not spec or not Q.validOperation(binding,s.vehicle,spec) then
        job.reason="Waiting for the current NPC exit operation to reconnect."
        return
    end
    Q.syncSession(s,binding)
    local now=getTimestampMs()
    if spec.passengerPhase=="walkaway" then
        job.walkAt=job.walkAt or now
        if now-job.walkAt>=20000 and ProjectALife.DrivingLifecycle.matches(m.npc,m.uid,m.generation)
                and not Seats.vehicle(m.npc) and ProjectALife.DrivingDemo.distance(m.npc,s.vehicle)>4
                and ProjectALife.DrivingEntry.near(m,spec.away,2) then Q.change(spec,"outside") end
    end
    if spec.passengerPhase~="outside" then
        job.reason=spec.passengerStatus or (spec.passengerPhase=="walkaway" and "NPC is walking clear; its simulation owner completes the exit."
            or "Waiting for a safe exit beside the stopped car.")
        s.stopReason=job.reason
        return
    end
    local serial=job.serial
    job.stage="stopping"
    X.exit(s,binding)
    Q.rebind(S,s.vehicle,s)
    S.send(s.player,"npcExited",{token=s.token,serial=serial,promoted=job.promoted or false})
    X.done(s)
    if #binding.crew==0 then S.bindings[s.vehicle:getId()]=nil end
    S.send(s.player,"npcDetachedDone",{token=s.token,serial=serial})
    if s.emptyCrew then S.finish("Last NPC detached; car released.")
    else ProjectALife.DrivingDemo.hold(s) end
end

function X.server(s,command,args)
    if command~="detachExit" and command~="detachDone" then return false end
    local S=ProjectALife.DrivingDemoServer
    local job=s.detaching
    if not job or args.serial~=job.serial then
        if command=="detachDone" and args.serial==s.lastDetach then S.send(s.player,"npcDetachedDone",{token=s.token,serial=args.serial}) end
        return true
    end
    if command=="detachExit" then
        if job.stage=="stopping" then
            if not ProjectALife.DrivingEntry.vehicleMatches(s.vehicle,args.vehiclePosition) or not X.exitReady(s) then return true end
            if s.distributedCrew then
                if not ProjectALife.DrivingPassengers.begin(S,s.vehicle,s,"exit",{job.member}) then return true end
                job.stage,job.started="distributed",getTimestampMs()
                ProjectALife.DrivingLifecycle.forget(s)
                S.send(s.player,"npcExitStarted",{token=s.token,serial=job.serial})
                return true
            end
            X.exit(s,S.bindings[s.vehicle:getId()])
        end
        if job.stage=="distributed" then
            S.send(s.player,"npcExitStarted",{token=s.token,serial=job.serial})
            X.serverTick(s)
            return true
        end
        S.send(s.player,"npcExited",{token=s.token,serial=job.serial,promoted=job.promoted or false})
    elseif job.stage=="walkaway" then
        local serial=job.serial
        X.done(s)
        local binding=S.bindings[s.vehicle:getId()]
        if binding and #binding.crew==0 then S.bindings[s.vehicle:getId()]=nil end
        S.send(s.player,"npcDetachedDone",{token=s.token,serial=serial})
        if s.emptyCrew then S.finish("Last NPC detached; car released.") end
    end
    return true
end

function X.client(s,command,args)
    if command~="npcExited" and command~="npcDetachedDone" and command~="npcExitStarted" then return false end
    local C=ProjectALife.DrivingDemoClient
    local job=s.detaching
    if not job or job.serial~=args.serial then return true end
    if command=="npcExitStarted" and s.distributedCrew then
        job.stage="distributed"
        ProjectALife.DrivingLifecycle.forget(s)
        C.message("NPC exit queued with its simulation owner. Other crew stays in the car.")
    elseif command=="npcExited" and (job.stage=="stopping" or job.stage=="distributed") then
        job.stage="stopping"
        C.doorSound(job.member,"Open")
        X.exit(s,C.bindings[s.vehicle:getId()],args.promoted)
        C.doorSound(job.member,"Close")
        C.message("NPC exited. Finishing detach; other crew stays in the car.")
    elseif command=="npcDetachedDone" then
        X.done(s)
        local binding=C.bindings[s.vehicle:getId()]
        if binding and #binding.crew==0 then C.bindings[s.vehicle:getId()]=nil end
        if s.emptyCrew then C.finish("Last NPC detached; car released.",false,true)
        else
            if s.distributedCrew then ProjectALife.DrivingDemo.hold(s) end
            C.message(s.stopReason)
        end
    end
    local P=ProjectALife.DrivingPanel
    if P and P.modal then P.pickerRefresh() end
    return true
end

function X.clientTick(s,now)
    local C,E=ProjectALife.DrivingDemoClient,ProjectALife.DrivingEntry
    local job=s.detaching
    if not job or s.phase~="seated" or s.parkPending then return end
    if s.distributedCrew and job.stage~="stopping" then
        local Q=ProjectALife.DrivingPassengers
        Q.syncSession(s,Q.state(s.vehicle:getId()))
        if now>=(job.sendAt or 0) then
            job.sendAt=now+1000
            if job.stage=="walkaway" then C.send("detachDone",{token=s.token,serial=job.serial}) end
        end
        return
    end
    if job.stage=="stopping" then
        local ready,reason=X.exitReady(s)
        job.reason=reason
        if not ready or now<(job.sendAt or 0) then return end
        job.sendAt=now+750
        if isClient() then
            local v=s.vehicle local f=v:getForwardVector(Vector3f.new())
            if type(v.updatePhysicsNetwork)=="function" then v:updatePhysicsNetwork() end
            C.send("detachExit",{token=s.token,serial=job.serial,vehiclePosition={x=v:getX(),y=v:getY(),z=v:getZ(),heading=math.atan2(f:z(),f:x())}})
        else X.client(s,"npcExited",{serial=job.serial}) end
        return
    end
    local m=job.member
    local arrived=false
    if not job.walkFinished then
        local reason=E.walkIssue(m)
        local ok=true
        if not reason then
            local callOk,walkReason=pcall(function()
                if not m.walkAction then E.walk(m,job.away or E.away(m)) end
                local err
                arrived,err=E.walked(m)
                return err
            end)
            ok,reason=callOk,walkReason
        end
        if not ok or reason or now-job.exitedAt>20000 then
            ProjectALife.DrivingLog.add("Detached NPC walk-away ended: "..tostring(reason or "timeout"))
            arrived=true
        end
        job.walkFinished=arrived
    end
    if job.walkFinished and now>=(job.sendAt or 0) then
        job.sendAt=now+750
        if isClient() then C.send("detachDone",{token=s.token,serial=job.serial})
        else
            X.done(s)
            local binding=C.bindings[s.vehicle:getId()]
            if binding and #binding.crew==0 then C.bindings[s.vehicle:getId()]=nil end
            if s.emptyCrew then C.finish("Last NPC detached; car released.",false) else C.message(s.stopReason) end
        end
    end
end

return X
