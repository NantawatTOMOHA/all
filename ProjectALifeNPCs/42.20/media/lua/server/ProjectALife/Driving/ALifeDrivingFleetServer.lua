require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Driving/ALifeCarGuard"
require "ProjectALife/Driving/ALifeDrivingDemoServer"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingFleet"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingEngine"
require "ProjectALife/Driving/ALifeDrivingTuning"
require "ProjectALife/Driving/ALifeCarHealth"
local S=ProjectALife.DrivingDemoServer
local D=ProjectALife.DrivingDemo
local F=ProjectALife.DrivingFleet
local Crew=ProjectALife.DrivingCrew
local Engine=ProjectALife.DrivingEngine
local T=ProjectALife.DrivingTuning
S.tunings=S.tunings or {}
S.allowRiders=S.allowRiders or {}
require "ProjectALife/Driving/ALifeDrivingLifecycleServer"

function S.fleetCommand(command,player,args)
    local id=args.vehicleId
    if type(id)~="number" or id~=math.floor(id) then return "Select a loaded car first." end
    local car=getVehicleById(id)
    if not car then return "Selected car is not loaded. Move closer and retry." end
    if args.vehicleIdentity and args.vehicleIdentity~=F.vehicleIdentity(car) then return "That car was replaced. Select the current car again." end
    F.checkVehicle(S,id,car)
    if command=="repairCarHealth" then
        if not ProjectALife.DrivingProbe.admin(player) then return "Car HP repair requires admin access." end
        local issue=F.editRangeIssue(player,car,args)
        if issue then return issue end
        if D.speed(car)>0.15 then return "Stop the car before repairing its HP." end
        if not ProjectALife.CarHullHealth.repair(car) then return "This car has no shared HP to repair." end
        S.send(player,"carHealthRepaired",{vehicleId=id,request=args.request})
        return
    end
    local binding=S.bindings[id]
    if binding and binding.restoredCrew and not binding.player and command~="ride" and ProjectALife.DrivingProbe.admin(player) then
        local issue=F.editRangeIssue(player,car,args)
        if issue then return issue end
        binding.player=player
    end
    if command=="recoverCrew" then return ProjectALife.DrivingHandoff.recover(player,args) end
    if command=="attach" and not binding and ProjectALife.DrivingMultiplayer.enabled() then
        local count=0 for _ in pairs(S.bindings) do count=count+1 end
        if count>=32 then return "The multiplayer lab supports up to 32 attached cars; detach an unused car first." end
    end
    if command=="carOffline" then
        local CO=ProjectALife.CarOffline
        local reason=CO and CO.serverOrder(player,car,binding,args) or "Offline car trips are unavailable."
        S.send(player,"vehicleError",{vehicleId=id,request=args.request,reason=reason or CO.neutral})
        return
    end
    if command=="ride" then
        local R=ProjectALife.DrivingRiders
        local seat=args.seat
        if type(seat)~="number" or seat~=math.floor(seat) then return "Invalid passenger seat." end
        local reason=R.boardIssue(player,car,seat)
        if reason then return reason end
        R.unlock(car,seat)
        S.send(player,"rideReady",{vehicleId=id,request=args.request,seat=seat})
        return
    end
    local U,Q=ProjectALife.DrivingCarMode,ProjectALife.DrivingPassengers
    if U.player(id) or command=="carMode" then
        local issue=F.editRangeIssue(player,car,args)
        if issue then return issue end
    end
    if binding and binding.player~=player and not U.player(id) then return "This car is attached by another player." end
    if S.sessions[id] and S.sessions[id].player~=player then return "This car is controlled by another player." end
    if S.sleeping[id] and command=="getIn" then return "Waiting for A-Life to restore this car's crew automatically." end
    if command=="carMode" or command=="passengerOrder" then
        if binding and args.revision~=binding.revision then return "Crew changed. Wait for the updated status, then retry." end
        if command=="carMode" then
            if not binding then
                local count=0 for _ in pairs(S.bindings) do count=count+1 end
                if count>=32 then return "Detach an unused car first; the lab supports 32 cars." end
            end
            local reason=U.request(S,car,args.mode,player)
            if reason then return reason end
            S.bindings[id]=binding or {vehicleId=id,player=player,crew={},revision=1}
            binding=S.bindings[id] binding.player=player
            U.advance(S,id,car)
        else
            if args.action~="board" and args.action~="exit" and args.action~="detach" and args.action~="cancelBoard" then return "Invalid passenger order." end
            if args.uid~=nil and (type(args.uid)~="string" or not ProjectALife.DrivingRoute.finite(args.generation)) then return "Invalid passenger identity." end
            local reason=Q.order(S,car,args.action,args.uid,args.generation)
            if reason then return reason end
        end
        ProjectALife.DrivingMultiplayer.broadcastAt=0
        S.send(player,command=="carMode" and "modeSaved" or "passengerOrdered",{vehicleId=id,request=args.request,mode=U.get(id),
            pendingMode=S.modeRequests[id],crew=binding.crew,revision=binding.revision,status=binding.status})
        return
    end
    local transition=S.modeRequests and S.modeRequests[id]
    local reboard=command=="getIn" and transition and transition.stage=="reboard" and args.modeToken==transition.token
    if args.modeToken and not reboard then return "That automatic boarding order was cancelled or replaced." end
    if transition and (command=="attach" or command=="getIn") and not reboard then return "Finish or cancel the mode change first." end
    if command=="attach" and U.player(id) and binding and args.revision~=binding.revision then return "Crew changed; refresh the attachment editor." end
    if command=="allowRiders" then
        if type(args.enabled)~="boolean" then return "Invalid player riding setting." end
        local reason=U.request(S,car,args.enabled and "mixed" or "npc")
        if reason then return reason end
        S.allowRiders[id]=args.enabled
        ProjectALife.DrivingMultiplayer.broadcastAt=0
        S.send(player,"ridersAllowed",{vehicleId=id,request=args.request,enabled=args.enabled})
        return
    end
    if U.player(id) and (command=="getIn" or command=="detach" or command=="detachOne") then
        return "Use passenger commands in Player drives mode."
    end
    if command=="detachOne" then
        if not binding or args.revision~=binding.revision then return "Crew changed; refresh the attachment editor." end
        local previous=binding.revision
        local reason,queued
        if args.cancel==true then reason=ProjectALife.DrivingDetach.cancel(S.sessions[id],binding,args.uid,args.generation)
        else reason,queued=ProjectALife.DrivingDetach.begin(S.sessions[id],binding,args.uid,args.generation,args.request) end
        if reason then return reason end
        if #binding.crew==0 then S.bindings[id]=nil end
        S.send(player,"detachQueued",{vehicleId=id,request=args.request,uid=args.uid,generation=args.generation,previousRevision=previous,queued=queued==true,cancel=args.cancel==true})
        return
    end
    if command=="tune" then
        local values,reason=T.validate(args.values)
        if not values then return reason end
        local s=S.sessions[id]
        if s and (s.player~=player or s.phase~="driving" and s.phase~="seated" or s.parkPending) then
            return "Apply tuning after boarding, starting or exiting has finished."
        end
        S.tunings[id]=T.copy(values)
        if s then T.apply(s,values) end
        S.send(player,"tuned",{vehicleId=id,request=args.request,values=values})
        return
    end
    if S.sessions[id] then
        if command~="attach" or args.adding~=true then return "This car is already boarding, occupied, or driving." end
        local crew,reason=F.addCrew(player,S.sessions[id],args.crew,S.bindings)
        if not crew then return reason end
        binding.crew,binding.revision=crew,binding.revision+1
        if S.sessions[id].distributedCrew then ProjectALife.DrivingPassengers.rebind(S,car,S.sessions[id]) end
        S.bindings[id]=binding
        S.send(player,"attached",{vehicleId=id,crew=crew,revision=binding.revision,request=args.request})
        return
    end
    if args.adding then return "The original crew session ended; select the crew again." end
    if command=="detach" then
        S.bindings[id]=nil S.send(player,"detached",{vehicleId=id,request=args.request}) return
    end
    local specs,reason=F.crew(player,car,command=="attach" and args.crew or binding and binding.crew,S.bindings,command=="attach")
    if not specs then return reason end
    if command=="attach" then
        binding={vehicleId=id,player=player,crew=specs,revision=(binding and binding.revision or 0)+1}
        S.bindings[id]=binding
        S.send(player,"attached",{vehicleId=id,crew=specs,revision=binding.revision,request=args.request})
    elseif command=="getIn" then
        if args.revision~=binding.revision then return "Crew selection changed; attach the crew again." end
        if reboard and args.departure~=nil then return "Mode changes board the crew without starting a route." end
        local departure
        if args.departure~=nil then
            if type(args.departure)~="table" then return "Invalid queued departure." end
            departure,reason=F.trip({vehicle=car},args.departure)
            if not departure then return reason end
        end
        local riders={} for i=2,#specs do riders[#riders+1]=specs[i] end
        return S.start(player,{manual=true,boardOnly=true,vehicleId=id,uid=specs[1].uid,generation=specs[1].generation,riders=riders,request=args.request,
            boardingDepart=departure~=nil,boardingRoute=departure and departure.route,speedKmh=departure and departure.speedKmh,modeToken=args.modeToken})
    end
end

function S.manualCommand(s,command,args)
    if command=="seated" and ProjectALife.DrivingHandoff.guard(S,s) then s.seatedPending=true return end
    if ProjectALife.DrivingBoarding.server(s,command,args) then return end
    if ProjectALife.DrivingDetach.server(s,command,args) then return end
    if ProjectALife.DrivingJoin.server(s,command,args) then return end
    if command=="seated" and (s.phase=="boarding" or s.distributedCrew and s.phase=="approach") then
        if s.distributedCrew and not ProjectALife.DrivingPassengers.complete(S.bindings[s.vehicle:getId()],"seated") then return end
        local reason=Crew.valid(s,s.player,true)
        if reason then S.finish("Vehicle command failed: "..tostring(reason),true) return end
        s.phase,s.entryComplete,s.seatedPending="seated",true,nil Crew.phase(s,"seated")
    elseif command=="drive" then
        if ProjectALife.DrivingCarMode.player(s.vehicle:getId()) or S.modeRequests and S.modeRequests[s.vehicle:getId()] then S.send(s.player,"driveRejected",{token=s.token,reason="Finish or cancel the car mode change first."}) return end
        local reason=F.ready(s,S.bindings[s.vehicle:getId()],s.player)
        local options
        if not reason then options,reason=F.trip(s,args) end
        if not reason then reason=Engine.check(s.npc,s.vehicle) end
        if reason then S.send(s.player,"driveRejected",{token=s.token,reason=reason}) return end
        F.resetTrip(s,options,getTimestampMs())
        S.tunings[s.vehicle:getId()]=T.copy(s.tuning)
        s.started=getTimestampMs() s.timeoutBrake=nil
        S.send(s.player,"trip",{token=s.token,route=s.route,speedKmh=s.speedKmh,attack=options.attack})
        s.phase="boarding"
        local refused=S.entry(s,"ready")
        if refused then S.finish("Vehicle command failed: "..tostring(refused),true) return end
    elseif command=="park" and s.phase=="driving" then
        if D.speed(s.vehicle)>0.3 then s.parkPending={at=getTimestampMs(),args=args} return end
        if s.route then ProjectALife.DrivingRoute.progress(s,args.completed) end
        s.phase,s.driveAt,s.terrainWaiting,s.parkPending="seated",nil,false,nil
        s.braking=nil
        Crew.phase(s,"seated")
        S.send(s.player,"parked",{token=s.token})
    else S.commandOne("ALifeDrivingDemo",command,s.player,args) end
end

function S.command(module,command,player,args)
    if module~="ALifeDrivingDemo" or not isServer() or type(args)~="table" then return end
    if not ProjectALife.DrivingProbe.admin(player) and not (command=="ride" and ProjectALife.DrivingMultiplayer.enabled())
            and not (ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.sessionCommand(player,args,command)) then return end
    if ProjectALife.DrivingLifecycle.serverMessage(command,player,args) then return end
    if command=="attach" or command=="detach" or command=="detachOne" or command=="getIn" or command=="tune" or command=="allowRiders" or command=="ride" or command=="recoverCrew" or command=="carMode" or command=="passengerOrder" or command=="carOffline" or command=="repairCarHealth" then
        if not ProjectALife.DrivingRoute.finite(args.vehicleId) or not ProjectALife.DrivingRoute.finite(args.request)
                or args.request<1 or args.request~=math.floor(args.request) then return end
        S.requests[player]=S.requests[player] or {}
        local previous=S.requests[player][args.vehicleId]
        if previous and args.request<=previous.id then
            if args.request==previous.id and previous.args then S.send(player,previous.command,previous.args) end
            return
        end
        S.requests[player][args.vehicleId]={id=args.request}
        if not D.enabled() or not D.sessionAllowed() then S.send(player,"vehicleError",{vehicleId=args.vehicleId,request=args.request,reason="Vehicle controls require an enabled driving lab session."}) return end
        local ok,reason=F.focus(S,nil,S.fleetCommand,command,player,args)
        if not ok then ProjectALife.DrivingLog.add("Vehicle command "..command.." failed: "..tostring(reason)) end
        if reason then S.send(player,"vehicleError",{vehicleId=args.vehicleId,request=args.request,reason=ok and reason or "Vehicle operation failed; see driving log."}) end
        return
    end
    for id,s in pairs(S.sessions) do
        if args.token==s.token then
            if s.player~=player or args.trip~=(s.trip or 0) then return end
            F.focus(S,s,S.manualCommand,s,command,args)
            return
        end
    end
    if command=="start" and args.manual then return end
    S.commandOne(module,command,player,args)
end

function S.tickSession(s)
    if s.detaching and s.detaching.stage=="distributed" then return end
    if not s.entryComplete then
        for _,member in ipairs(D.members(s)) do
            local reason=ProjectALife.DrivingBoarding.valid(member,s.player)
            if reason then S.finish("Vehicle command failed: "..tostring(reason),true) return end
        end
    end
    ProjectALife.DrivingJoin.serverTick(s)
    if s.seatedPending then S.manualCommand(s,"seated",{}) end
    if s.parkPending then
        local request=s.parkPending
        S.manualCommand(s,"park",request.args)
        if s.parkPending and getTimestampMs()-request.at>4000 then S.finish("Vehicle command failed: Parked car did not synchronize with the host.",true) return end
        if s.parkPending then s.parkPending.at=request.at end
    end
    S.tickOne()
end

function S.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = S.tickBody()
    if mark ~= nil then probe.tickSpan("drive", "fleet_server", mark) end
    return result
end

function S.tickBody()
    S.sweepPlayers()
    F.checkVehicles(S,not F.beatDue(S,"check"))
    if ProjectALife.DrivingPassengers then ProjectALife.DrivingPassengers.safeTick(S) end
    ProjectALife.DrivingLifecycle.serverTick()
    ProjectALife.CarHealth.tick(S)
    if F.beatDue(S,"motion") then ProjectALife.DrivingMotion.track(S.bindings) end
    local brain=ProjectALife.CarBrain
    if brain~=nil and brain.on() then pcall(brain.tickOwner,S,getTimestampMs()) end
    if not F.hasSessions(S.sessions) then S.tickOne() return end
    local guard=ProjectALife.CarGuard
    for id,s in pairs(S.sessions) do
        if guard~=nil and guard.watch(S,s,getTimestampMs()) then
        else
        if ProjectALife.DrivingDetach.serverTick then F.focus(S,s,ProjectALife.DrivingDetach.serverTick,s) end
        if S.sessions[id]==s and not ProjectALife.DrivingLifecycle.guard(S,s) then
            F.focus(S,s,S.tickSession,s)
        end
        end
    end
end

Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.command", S.command) or S.command)
S.safeTick=function()
    local safe=ProjectALife.SafeCall
    if safe~=nil and safe.on() then
        local ok,err=pcall(S.tick)
        if not ok then safe.report("fleet_server_tick",err) end
        return
    end
    S.tick()
end
if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDrivingFleetServer", S.safeTick) else Events.OnTick.Add(S.safeTick) end
