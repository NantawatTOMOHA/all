require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Driving/ALifeCarGuard"
require "ProjectALife/Driving/ALifeDrivingCarMode"
require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingFleet"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingEngine"
require "ProjectALife/Driving/ALifeDrivingTuning"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCarHealth"
local C=ProjectALife.DrivingDemoClient
local D=ProjectALife.DrivingDemo
local F=ProjectALife.DrivingFleet
local Crew=ProjectALife.DrivingCrew
local Engine=ProjectALife.DrivingEngine
local T=ProjectALife.DrivingTuning
C.tunings=C.tunings or {}
C.departures={}
require "ProjectALife/Driving/ALifeDrivingLifecycleClient"

function C.tuningValues(id)
    local s=C.sessions[id]
    return T.copy(s and s.tuning or C.tunings[id])
end

function C.acceptTuning(id,values)
    C.tunings[id]=T.copy(values)
    local s=C.sessions[id]
    if s then T.apply(s,values) end
    ProjectALife.DrivingLog.add("Tuning applied to car "..id..": "..T.describe(values))
    local panel=ProjectALife.DrivingPanel
    if panel and panel.tuningApplied then panel.tuningApplied(id,values) end
    C.message("Tuning applied to car "..id..". Motion updates live; changed planning settings rebuild the path.",id)
end

function C.applyTuning(id,values)
    local validated,reason=T.validate(values)
    if not validated then C.message(reason,id) return false end
    local s=C.sessions[id]
    if not id or not getVehicleById(id) or C.pending[id] then C.message("Select a loaded car and wait for its pending command.",id) return false end
    if s and (s.phase~="driving" and s.phase~="seated" or s.drivePending or s.parkPending or s.exitAt) then
        C.message("Apply tuning after boarding, starting or exiting has finished.",id) return false
    end
    if isClient() then C.vehicleRequest(id,"tune",{values=validated})
    else C.acceptTuning(id,validated) end
    return true
end

function C.vehicleSession(id) return C.sessions[id] end

function C.repairCarHealth(id)
    local car=id and getVehicleById(id)
    local health=car and ProjectALife.CarHullHealth.read(car)
    if not health or C.pending[id] then C.message("Select an NPC car with shared HP and wait for its current command.",id) return false end
    if D.speed(car)>0.15 then C.message("Stop the car before repairing its HP.",id) return false end
    if isClient() then C.vehicleRequest(id,"repairCarHealth",{}) return true end
    if not ProjectALife.DrivingProbe.admin(getSpecificPlayer(0)) then return false end
    local issue=F.editRangeIssue(getSpecificPlayer(0),car,{})
    if issue then C.message(issue,id) return false end
    local repaired=ProjectALife.CarHullHealth.repair(car)
    C.message(repaired and "Car HP and engine restored. Start driving or reboard the crew when ready." or "Car HP repair failed.",id)
    return repaired
end

function C.anchorCrew(id,crew)
    for _,spec in ipairs(crew) do
        local npc=D.findNpc(spec.uid,spec.generation)
        if npc and npc:getModData().ProjectALifeDrivingTest then
            C.cancelLeash()
            C.testAnchor={uid=spec.uid,generation=spec.generation,vehicleId=id,radius=10}
            return
        end
    end
end

function C.vehicleRequest(id,command,args)
    local mp=ProjectALife.DrivingMultiplayer
    if mp and mp.foreign(id) and command~="ride" and not (command=="recoverCrew" and mp.canRecover(id,getSpecificPlayer(0))) then C.message(mp.notice(id),id) return end
    C.requestSerial=(C.requestSerial or 0)+1
    args.vehicleId,args.request=id,C.requestSerial
    local car,player=getVehicleById(id),getSpecificPlayer(0)
    args.vehicleIdentity=F.vehicleIdentity(car)
    if car then args.clientCarPosition={x=car:getX(),y=car:getY(),z=car:getZ()} end
    if player then args.clientPlayerPosition={x=player:getX(),y=player:getY(),z=player:getZ()} end
    C.pending[id]={command=command,at=getTimestampMs(),request=args.request,
        stopSerial=C.sessions[id] and C.sessions[id].stopSerial or 0}
    C.send(command,args)
end

function C.attachCrew(id,specs)
    if C.pending[id] then C.message("Wait for this car's current operation to finish.") return end
    if C.modeRequests and C.modeRequests[id] then C.message("Finish or cancel the mode change before editing crew.",id) return end
    local s=C.sessions[id]
    local car=getVehicleById(id)
    local crew,reason
    if s then crew,reason=F.addCrew(getSpecificPlayer(0),s,specs,C.bindings)
    else crew,reason=F.crew(getSpecificPlayer(0),car,specs,C.bindings,true) end
    if not crew then C.message(reason) return end
    if isClient() then
        C.vehicleRequest(id,"attach",{crew=s and specs or crew,adding=s~=nil,revision=C.bindings[id] and C.bindings[id].revision})
    else
        C.bindings[id]={vehicleId=id,crew=crew,revision=(C.bindings[id] and C.bindings[id].revision or 0)+1}
        F.rememberVehicle(C.bindings[id],getVehicleById(id))
        C.anchorCrew(id,crew)
        C.message("Crew attached to car "..id..". Get in car is now available.")
    end
end

function C.detachCrew(id)
    if ProjectALife.DrivingCarMode.player(id) then return C.passengerOrder(id,"detach") end
    local mp=ProjectALife.DrivingMultiplayer
    if not C.pending[id] and mp and mp.canRecover(id,getSpecificPlayer(0)) then
        C.vehicleRequest(id,"recoverCrew",{epoch=mp.serverEpoch,revision=mp.remote[id].revision}) return
    end
    if C.sessions[id] or C.pending[id] then C.message("Let the crew get out before detaching.") return end
    if isClient() then C.vehicleRequest(id,"detach",{})
    else C.bindings[id]=nil C.message("Crew detached. The car's route is kept.") end
end

function C.detachNpc(id,uid,generation)
    if ProjectALife.DrivingCarMode.player(id) then return C.passengerOrder(id,"detach",uid,generation) end
    local s,binding=C.sessions[id],C.bindings[id]
    if C.pending[id] then return end
    local X=ProjectALife.DrivingDetach
    local cancel=s and s.detaching and s.detaching.stage=="stopping" and s.detaching.member.uid==uid
    local reason=X.issue(s)
    if reason and not cancel then C.message(reason,id) return end
    if not X.find(binding,uid,generation) then C.message("This NPC is no longer attached to this car.",id) return end
    if isClient() then C.vehicleRequest(id,"detachOne",{uid=uid,generation=generation,revision=binding.revision,cancel=cancel==true})
    else
        C.requestSerial=(C.requestSerial or 0)+1
        if cancel then
            local err=X.cancel(s,binding,uid,generation)
            C.message(err or "Detach cancelled. NPC stays attached.",id) return
        end
        local err,queued=X.begin(s,binding,uid,generation,C.requestSerial)
        if queued then ProjectALife.DrivingEscape.cancel(s) end
        if #binding.crew==0 then C.bindings[id]=nil end
        C.message(err or (queued and "Detach queued. Stopping the car before this NPC exits." or "NPC detached. Route retained."),id)
    end
end

function C.getIn(id,modeToken)
    local transition=C.modeRequests and C.modeRequests[id]
    if transition and not (transition.stage=="reboard" and transition.token==modeToken) then C.message("Finish or cancel the mode change first.",id) return end
    if modeToken and (not transition or transition.token~=modeToken or C.sessions[id]) then return end
    if ProjectALife.DrivingCarMode.player(id) then return C.passengerOrder(id,"board") end
    if C.sleeping[id] then C.message("Waiting for A-Life to reload this car's crew; it will reconnect automatically.",id) return end
    local binding=C.bindings[id]
    if not binding or C.pending[id] then return end
    local s=C.sessions[id]
    if s then
        local specs,reason=F.waitingCrew(s,binding,getSpecificPlayer(0))
        if not specs then C.message(reason) return end
        local serial=math.max(s.joinSerial or 0,s.joinRequestSerial or 0)+1
        s.joinRequestSerial=serial
        F.focus(C,s,function()
            if isClient() then
                s.joinPending={at=getTimestampMs(),serial=serial}
                C.send("joinBegin",{token=s.token,revision=binding.revision,serial=serial})
            else ProjectALife.DrivingJoin.begin(s,specs,serial) end
            C.message("New passengers approaching. Existing crew stays seated; route retained.")
        end)
        return s.joining~=nil or s.joinPending~=nil
    end
    local vehicle=getVehicleById(id)
    local crew,reason=F.crew(getSpecificPlayer(0),vehicle,binding.crew,C.bindings,false)
    if not crew then C.message(reason) return end
    local npc=D.findNpc(crew[1].uid,crew[1].generation)
    reason=D.preflight(getSpecificPlayer(0),npc,vehicle,true)
    if reason then C.message(reason) return end
    if isClient() then
        local departure
        if not modeToken and C.departures[id] then departure=C.departures[id].options end
        C.vehicleRequest(id,"getIn",{revision=binding.revision,modeToken=modeToken,departure=departure})
    else
        local riders={} for i=2,#crew do riders[#riders+1]=crew[i] end
        C.serial=(C.serial or 0)+1
        F.focus(C,nil,C.begin,{manual=true,boardOnly=true,vehicleId=id,uid=crew[1].uid,generation=crew[1].generation,
            riders=riders,token="local:"..id..":"..C.serial,modeToken=modeToken})
    end
    return C.pending[id]~=nil or C.sessions[id]~=nil
end

function C.startDrive(id,route,speed,attack)
    if ProjectALife.DrivingCarMode.player(id) or C.modeRequests and C.modeRequests[id] then C.message("NPC driving is unavailable in this mode or during a mode change.",id) return end
    local s=C.sessions[id]
    if C.departures[id] or C.pending[id] then C.message("Wait for this car's current operation or press STOP.",id) return end
    local car=getVehicleById(id)
    local reason,boarding=F.departure(s,C.bindings[id],car,getSpecificPlayer(0),C.bindings)
    if reason==F.unloadedReason and not s and ProjectALife.CarOffline and ProjectALife.CarOffline.divert(C,id,route,speed) then return end
    if reason then C.message(reason,id) return end
    local options,invalid=F.trip(s or {vehicle=car},{route=route,speedKmh=speed,attack=attack==true})
    if not options then C.message(invalid,id) return end
    if boarding then
        C.departures[id]={options=options,revision=C.bindings[id].revision}
        if not C.getIn(id) then C.departures[id]=nil return end
        C.message("Boarding, then driving the queued route. STOP cancels both steps.",id)
        return
    end
    local engineError=Engine.check(s.npc,s.vehicle)
    if engineError then C.message(engineError) return end
    F.focus(C,s,function()
        if isClient() then
            s.pendingAttackEnd=nil
            s.drivePending={at=getTimestampMs(),options=options,stopSerial=s.stopSerial or 0}
            C.send("drive",{token=s.token,route=options.route,speedKmh=options.speedKmh,attack=options.attack})
        else
            F.resetTrip(s,options,getTimestampMs())
            C.tunings[id]=T.copy(s.tuning)
            s.phase="readywait"
            C.entryRequest(s,"ready")
            local panel=ProjectALife.DrivingPanel
            if panel then panel.bind(s) end
        end
    end)
end

function C.departureTick(id)
    local order=C.departures[id]
    if not order then return end
    local binding,s=C.bindings[id],C.sessions[id]
    if not binding or binding.revision~=order.revision then
        C.departures[id]=nil C.message("Crew changed. Automatic departure cancelled; route retained.",id) return
    end
    if C.pending[id] then return end
    if s and (s.reloadWaiting or s.ownerMismatchAt) then return end
    if not s or s.braking or s.exitRequested or s.detaching or s.phase=="driving" or s.phase=="readywait" then C.departures[id]=nil return end
    if s.phase~="seated" or s.joining or s.joinPending or s.parkPending then return end
    local reason=F.ready(s,binding,getSpecificPlayer(0))
    C.departures[id]=nil
    if reason then C.message("Automatic departure cancelled: "..reason,id) return end
    C.startDrive(id,order.options.route,order.options.speedKmh,order.options.attack)
end

function C.park(s,now)
    if s.navigation then s.lastNavigation=ProjectALife.DrivingLog.navigation(s) end
    s.phase,s.braking,s.terrainWaiting="seated",nil,false
    s.started,s.waitClockAt,s.last=nil,now,now
    s.obstacleSince,s.detourPoints,s.navigation=nil,nil,nil
    Crew.phase(s,"seated")
    s.vehicle:setBraking(true)
    if isClient() then s.parkPending=now C.send("park",{token=s.token,completed=s.completed or 0}) end
    C.message(s.stopReason or "Car parked. Crew stays seated until you press Get out of car.")
    local panel=ProjectALife.DrivingPanel
    if panel then panel.sync(s) end
end

function C.idle(s,now)
    local v=s.vehicle
    if s.parkPending and now-s.parkPending>5000 or s.drivePending and now-s.drivePending.at>12000 then
        C.finish("Host did not acknowledge the vehicle command.",true) return
    end
    local dt=math.min(0.1,math.max(0,(now-s.last)/1000))
    s.last=now
    local f=v:getForwardVector(ProjectALife.DrivingMotion.scratch("idleForward"))
    local heading=D.angle(f:x(),f:z())
    local vel=v:getLinearVelocity(ProjectALife.DrivingMotion.scratch("idleVelocity"))
    local ax,ay,alpha=ProjectALife.DrivingControl.step(s,heading,heading,0,vel:x(),vel:z(),0,0,true,true,dt)
    ProjectALife.DrivingControl.apply(s,heading,ax,ay,alpha,C.impulse)
    v:setBraking(true)
    if v:isEngineRunning() then
        local target=s.idleRpm or ProjectALife.DrivingProbe.read(v:getScript(),"getEngineIdleSpeed") or 900
        if type(v.setEngineSpeed)=="function" then v:setEngineSpeed(target) end
    end
    if s.exitRequested and not s.drivePending and D.speed(v)<0.05 then
        s.finishReason="Crew left car "..v:getId().."; attachment kept."
        C.exitBegin(s,now)
    end
end

function C.getOut(id)
    if ProjectALife.DrivingCarMode.player(id) then return C.passengerOrder(id,"exit") end
    local s=C.sessions[id]
    if not s or s.detaching or s.exitAt or s.drivePending or s.joining or s.joinPending or s.phase=="readywait" then return end
    C.departures[id]=nil
    F.focus(C,s,function()
        ProjectALife.DrivingEscape.cancel(s)
        s.exitRequested=true
        if s.phase~="seated" then C.stop() end
        C.message("Get out requested. The car will stop before the crew exits.")
    end)
end

function C.arrivalWalk(s)
    if not s.systemArrival or s.exitAt or s.exitRequested then return end
    if s.phase~="driving" and s.phase~="seated" then return end
    C.getOut(s.vehicle:getId())
    if s.exitRequested then
        s.stopReason="Arrival took five minutes. Stopping to continue on foot; crew stays linked."
        C.message(s.stopReason,s.vehicle:getId())
    end
end

function C.stopVehicle(id)
    local sleeping=C.sleeping and C.sleeping[id]
    if sleeping then
        sleeping.resume=false
        F.focus(C,sleeping.session,C.stop)
    end
    if ProjectALife.DrivingCarMode.get(id)=="attack" then C.setCarMode(id,"npc") end
    if ProjectALife.DrivingCarMode.player(id) then return C.passengerOrder(id,"cancelBoard") end
    C.departures[id]=nil
    local pending=C.pending[id]
    if pending and pending.command=="getIn" then
        pending.cancelled=true
        C.message("Automatic departure cancelled. Waiting for the host to cancel boarding.",id)
    end
    local s=C.sessions[id]
    if s then
        s.boardingDepart=nil
        ProjectALife.DrivingEscape.cancel(s)
        F.focus(C,s,C.stop)
    end
    if s and (s.joining or s.joinPending) then
        F.focus(C,s,function()
            if isClient() then
                local join=s.joining or s.joinPending
                join.cancelling=true
                C.send("joinCancel",{token=s.token,serial=join.serial})
            else ProjectALife.DrivingJoin.cancel(s) C.message("Passenger boarding cancelled; existing crew stays inside.") end
        end)
        return
    end
end

function C.receive(module,command,args)
    if module~="ALifeDrivingDemo" or type(args)~="table" then return end
    C.quietWake=true
    local car=args.vehicleId and getVehicleById(args.vehicleId)
    if car and args.vehicleIdentity and args.vehicleIdentity~=F.vehicleIdentity(car) then
        local pending=C.pending[args.vehicleId]
        if command=="vehicleError" and pending and pending.request==args.request then
            C.pending[args.vehicleId]=nil
            C.message("Selected car differs from the host's car record. Refresh the selection; no command was applied.",args.vehicleId)
            ProjectALife.DrivingLog.add("Car identity mismatch: id="..args.vehicleId.." local="..tostring(F.vehicleIdentity(car)).." host="..args.vehicleIdentity)
        end
        return
    end
    if ProjectALife.DrivingLifecycle.clientMessage(command,args) then return end
    if command=="attached" or command=="detached" or command=="detachQueued" or command=="vehicleError" or command=="tuned" or command=="ridersAllowed" or command=="rideReady" or command=="crewRecovered" or command=="modeSaved" or command=="passengerOrdered" or command=="carHealthRepaired" then
        local id=args.vehicleId
        if not id or not C.pending[id] or C.pending[id].request~=args.request then return end
        local pending=C.pending[id]
        C.pending[id]=nil
        if command=="carHealthRepaired" then
            C.message("Car HP and engine restored. Start driving or reboard the crew when ready.",id)
            return
        end
        if command=="modeSaved" or command=="passengerOrdered" then
            if command=="modeSaved" and args.mode=="attack" then
                local s=C.sessions[id]
                if s and (s.stopSerial or 0)~=(pending.stopSerial or 0) then
                    C.message("STOP superseded the mode change; car remains parked.",id)
                    return
                end
                C.carModes[id]="attack"
                if s and s.phase=="seated" then s.stopRequested,s.braking,s.resumeIntent=nil,nil,true end
            end
            C.message(args.status or "Car settings saved.",id)
            return
        end
        if command=="crewRecovered" then
            local mp=ProjectALife.DrivingMultiplayer
            if args.epoch~=mp.serverEpoch then return end
            mp.lastSerial=math.max(mp.lastSerial or -1,args.serial or -1)
            ProjectALife.DrivingHandoff.drop(id) mp.remove(id)
            local panel=ProjectALife.DrivingPanel
            local route=ProjectALife.DrivingRoute.transfer(args.route)
            if panel and route then
                panel.vehicles[id]=panel.vehicles[id] or {}
                panel.vehicles[id].route,panel.vehicles[id].selected=route,#route>0 and 1 or 0
                if panel.vehicleId==id then panel.route,panel.selected=route,#route>0 and 1 or 0 panel.refreshList() end
            end
            C.message(args.remaining==0 and "Dead crew removed. Route kept; edit NPC attachments to choose a new driver."
                or "Dead crew removed. Remaining crew reconnects and stays parked; route kept.",id)
            return
        end
        if command=="vehicleError" then C.departures[id]=nil end
        if command=="ridersAllowed" then
            C.allowRiders[id]=args.enabled==true
            C.message(args.enabled and "Players may use unreserved passenger seats." or "New player boarding disabled. Seated players can still leave.",id)
            return
        elseif command=="rideReady" then
            local car=getVehicleById(id)
            if car then ProjectALife.DrivingRiders.enter(getSpecificPlayer(0),car,args.seat) end
            return
        elseif command=="tuned" then
            local values,reason=T.validate(args.values)
            if values then C.acceptTuning(id,values) else C.message(reason,id) end
            return
        elseif command=="detachQueued" then
            local s=C.sessions[id]
            local binding=C.bindings[id]
            if binding and binding.revision==args.previousRevision then
                if args.cancel then
                    local reason=ProjectALife.DrivingDetach.cancel(s,binding,args.uid,args.generation)
                    C.message(reason or "Detach cancelled. NPC stays attached.",id)
                    local P=ProjectALife.DrivingPanel if P and P.modal then P.pickerRefresh() end
                    return
                end
                local reason,queued=ProjectALife.DrivingDetach.begin(s,binding,args.uid,args.generation,args.request)
                if reason then C.message(reason,id) return end
                if queued then ProjectALife.DrivingEscape.cancel(s) end
                if #binding.crew==0 then C.bindings[id]=nil end
            end
            C.message(args.queued and "Detach queued. Stopping the car before this NPC exits." or "NPC detached. Route retained.",id)
            local P=ProjectALife.DrivingPanel if P and P.modal then P.pickerRefresh() end
            return
        elseif command=="attached" then
            if not ProjectALife.DrivingCarMode.player(id) then
                C.bindings[id]={vehicleId=id,crew=args.crew,revision=args.revision}
                F.rememberVehicle(C.bindings[id],getVehicleById(id),args.vehicleIdentity)
                C.anchorCrew(id,args.crew)
            end
        elseif command=="detached" then C.bindings[id]=nil end
        C.message(args.reason or (command=="attached" and "Crew attached. Press Get in car." or "Crew detached."),id)
        return
    end
    if command=="begin" and args.manual then
        if not C.pending[args.vehicleId] or C.pending[args.vehicleId].request~=args.request then return end
        local cancelled=C.pending[args.vehicleId].cancelled
        C.pending[args.vehicleId]=nil
        if not C.sessions[args.vehicleId] then F.focus(C,nil,C.begin,args) end
        if cancelled then C.stopVehicle(args.vehicleId) end
        if not C.sessions[args.vehicleId] then C.departures[args.vehicleId]=nil end
        return
    end
    local session
    for _,s in pairs(C.sessions) do if s.token==args.token then session=s break end end
    if session then
        if command=="ready" and session.drivePending and args.trip==(session.trip or 0)+1 then session.pendingReady=args.trip return end
        if (command=="attackEnded" or command=="attackDismount") and session.drivePending
                and args.trip==(session.trip or 0)+1 then
            local pending=session.pendingAttackEnd
            if ProjectALife.DrivingRoute.finite(args.serial) and args.serial>(pending and pending.args.serial or 0) then
                session.pendingAttackEnd={command=command,args=args}
            end
            return
        end
        if command=="trip" then
            if not session.drivePending or args.trip~=(session.trip or 0)+1 then return end
        elseif args.trip~=(session.trip or 0) then return end
        F.focus(C,session,function()
            if ProjectALife.DrivingBoarding.client(session,command,args) then return end
            if ProjectALife.DrivingDetach.client(session,command,args) then return end
            if ProjectALife.DrivingJoin.client(session,command,args) then return end
            if command=="trip" then
                local pending=session.drivePending
                local hull=ProjectALife.CarHullHealth
                local disabled=hull and hull.disabled(session.vehicle)
                local stopped=(session.stopSerial or 0)~=(pending.stopSerial or 0) or disabled
                local options,reason=F.trip(session,args,pending.options.attack==true,true)
                if not options then error(reason) end
                F.resetTrip(session,options,getTimestampMs())
                C.tunings[session.vehicle:getId()]=T.copy(session.tuning)
                session.drivePending=nil session.phase="readywait" session.waitAt=getTimestampMs()
                session.ack=session.pendingReady==session.trip and "ready" or nil session.pendingReady=nil
                if stopped then C.stop() end
                if disabled and ProjectALife.CarHealth then ProjectALife.CarHealth.observe(C,session,getTimestampMs()) end
                local terminal=session.pendingAttackEnd session.pendingAttackEnd=nil
                if terminal then C.receiveOne(module,terminal.command,terminal.args) end
                local panel=ProjectALife.DrivingPanel if panel then panel.bind(session) end
            elseif command=="driveRejected" then session.drivePending=nil C.message(args.reason)
            elseif command=="engineParked" and session.systemArrival and session.phase=="readywait" then
                Engine.park(session,args.reason)
                C.message(session.stopReason)
            elseif command=="arrivalWalk" then C.arrivalWalk(session)
            elseif command=="parked" then session.parkPending=nil
            else C.receiveOne(module,command,args) end
        end)
    else C.receiveOne(module,command,args) end
end

C.quiet={ms=500,viewTiles=40,tier=4}
C.quietHeld=0

function C.quietOn()
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("perf22_fleet_quiet")~=true then return false end
    local perf=ProjectALife.Perf
    return perf~=nil and (tonumber(perf.index) or 1)>=C.quiet.tier
end

function C.quietSession(s)
    if s.reloadWaiting then return true end
    if s.phase~="seated" then return false end
    if s.braking or s.exitRequested or s.exitAt or s.drivePending or s.parkPending or s.joining or s.joinPending
            or s.detaching or s.boardingDepart or s.ownerMismatchAt or s.appendPending or s.brakeRecovery then return false end
    return true
end

function C.carInView(s)
    local v=s.vehicle
    if v==nil or type(v.getX)~="function" or type(v.getY)~="function" then return false end
    local L=ProjectALife.DrivingLifecycle
    if L~=nil and type(L.loaded)=="function" and not L.loaded(v) then return false end
    local x,y=v:getX(),v:getY()
    local reach=C.quiet.viewTiles*C.quiet.viewTiles
    for index=0,3 do
        local p=getSpecificPlayer(index)
        if p~=nil then
            local dx,dy=p:getX()-x,p:getY()-y
            if dx*dx+dy*dy<=reach then return true end
        end
    end
    return false
end

function C.quietHold(s)
    local now=getTimestampMs()
    if C.quietWake or not C.quietSession(s) or C.carInView(s) then s.quietDueMs=nil return false end
    local due=s.quietDueMs
    if due~=nil and now<due and now>=due-C.quiet.ms then
        C.quietHeld=C.quietHeld+1
        return true
    end
    s.quietDueMs=now+C.quiet.ms
    return false
end

function C.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result
    if type(D.memoOpen) == "function" and D.memoOpen() then
        local ok, value = pcall(C.tickBody)
        D.memoClose()
        if not ok then error(value) end
        result = value
    else
        result = C.tickBody()
    end
    if mark ~= nil then probe.tickSpan("drive", "fleet_client", mark) end
    return result
end

function C.tickBody()
    local probe = ProjectALife.Profiler
    local began = probe ~= nil and probe.on and probe.nowMs() or nil
    local drive=ProjectALife.DriveHereClient
    if drive then drive.tick() end
    F.checkVehicles(C,not F.beatDue(C,"check"))
    if began ~= nil then probe.tickSpan("drive", "vehicles", began) began = probe.nowMs() end
    if ProjectALife.DrivingPassengers and ProjectALife.DrivingPassengers.clientSafeTick then ProjectALife.DrivingPassengers.clientSafeTick() end
    ProjectALife.DrivingLifecycle.clientTick()
    ProjectALife.CarHealth.tick(C)
    if began ~= nil then probe.tickSpan("drive", "lifecycle", began) began = probe.nowMs() end
    if F.beatDue(C,"motion") then ProjectALife.DrivingMotion.track(C.bindings) end
    if began ~= nil then probe.tickSpan("drive", "motion", began) began = probe.nowMs() end
    for id,pending in pairs(C.pending) do
        if getTimestampMs()-pending.at>10000 then
            C.pending[id]=nil
            C.departures[id]=nil
            C.message("Car "..id..": no host reply. Retry the command when the connection is ready.",id)
        end
    end
    local brain=ProjectALife.CarBrain
    if brain~=nil and brain.on() then pcall(brain.tickOwner,C,getTimestampMs()) end
    if not F.hasSessions(C.sessions) then C.tickOne() return end
    C.testTick()
    local ok,err=pcall(C.leashTick)
    if not ok then C.cancelLeash() C.message("Trooper return failed: "..tostring(err)) end
    local guard=ProjectALife.CarGuard
    local quiet=C.quietOn()
    for _,s in pairs(C.sessions) do
        if quiet and C.quietHold(s) then
        elseif guard~=nil and guard.watch(C,s,getTimestampMs()) then
        elseif not ProjectALife.DrivingLifecycle.guard(C,s) and not s.reloadWaiting then F.focus(C,s,C.drive,s) end
    end
    C.quietWake=nil
    if began ~= nil then probe.tickSpan("drive", "sessions", began) end
    for id in pairs(C.departures) do C.departureTick(id) end
end

function C.disconnect()
    for id in pairs(C.sleeping) do ProjectALife.DrivingLifecycle.cancel(C,id) end
    local sessions={} for _,s in pairs(C.sessions) do sessions[#sessions+1]=s end
    for _,s in ipairs(sessions) do F.focus(C,s,C.finish,"Disconnected; vehicle control released.",true,true) end
    if C.active then C.finish("Disconnected; demo released.",true,true) end
    C.pending={}
    C.departures={}
end

Events.OnServerCommand.Add(C.receive)
local Performance=require "ProjectALife/Driving/ALifeDrivingPerformance"
C.safeTick=function()
    local safe=ProjectALife.SafeCall
    if safe~=nil and safe.on() then
        local ok,err=pcall(Performance.tick,C.tick)
        if not ok then safe.report("fleet_client_tick",err) end
        return
    end
    Performance.tick(C.tick)
end
if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDrivingFleetClient", C.safeTick) else Events.OnTick.Add(C.safeTick) end
Events.OnDisconnect.Add(function() Performance.stop("Disconnected; recording stopped.") C.disconnect() end)
