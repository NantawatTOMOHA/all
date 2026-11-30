require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeDrivingLifecycle"
require "ProjectALife/Driving/ALifeDrivingDemoServer"
require "ProjectALife/Driving/ALifeDrivingDemo"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local L=ProjectALife.DrivingLifecycle
local S=ProjectALife.DrivingDemoServer
local D=ProjectALife.DrivingDemo
S.sleeping={}

function L.serverMessage(command,player,args)
    if command=="stop" then
        local record=S.sleeping[args.vehicleId]
        if not record then return false end
        local binding=S.bindings[args.vehicleId]
        local addressed=record.session.token==args.token and record.session or record.restored
        if not binding or binding.player~=player or not addressed or addressed.player~=player
                or addressed.token~=args.token or (addressed.trip or 0)~=args.trip then return true end
        record.resume=false
        for _,s in ipairs({record.session,record.restored}) do
            s.stopRequested,s.resumeIntent,s.braking,s.boardingDepart=true,false,true,nil
            s.resumeAfterHandoff=nil
        end
        local attack=ProjectALife.CarAttackServer
        if attack and attack.records[args.vehicleId] then attack.cancel(S,args.vehicleId,"stopped")
        else L.offerChanged(record) end
        S.send(player,"brake",{vehicleId=args.vehicleId,token=addressed.token,trip=addressed.trip or 0})
        return true
    end
    if command~="crewSleep" and command~="crewWake" and command~="crewRestored" then return false end
    local id=args.vehicleId
    local binding=S.bindings[id]
    if not binding or binding.player~=player then return true end
    local s=S.sessions[id]
    local record=S.sleeping[id]
    if command=="crewSleep" and s and s.token==args.token and (s.trip or 0)==args.trip
            and (s.entryComplete or ProjectALife.DrivingHandoff.boarding(s)) then
        L.suspend(S,s,true)
    elseif command=="crewWake" and record and record.token==args.token and (record.session.trip or 0)==args.trip then
        record.wakeAt=getTimestampMs()
    elseif command=="crewRestored" and record and record.restored and record.restored.token==args.token and args.trip==0 then
        local ready=record.restored
        if not L.currentCrew(ready) then
            binding.status="A crew body was replaced; reconnecting the current crew."
            if record.handoff then ProjectALife.DrivingHandoff.abandon(record) end
            return true
        end
        if record.handoff and not ProjectALife.DrivingHandoff.ready(record,player) then return true end
        if binding.revision~=record.revision or not L.loaded(ready.vehicle) then return true end
        if ready.distributedCrew then ProjectALife.DrivingPassengers.syncSession(ready,binding) end
        for _,member in ipairs(D.members(ready)) do
            if not L.matches(member.npc,member.uid,member.generation) or member.npc:isDead()
                    or member.boarded and ready.vehicle:getCharacter(member.seat or 0)~=member.npc
                    or not member.boarded and Seats.vehicle(member.npc) then return true end
        end
        L.revise(binding,record.crew)
        if ready.distributedCrew then ProjectALife.DrivingPassengers.rebind(S,ready.vehicle,ready) end
        ready.heartbeat=getTimestampMs()
        ready.boardingDepart=record.resume==true and L.canResume(ready)
        ready.resumeAfterHandoff=ready.boardingDepart==true
        S.sessions[id]=ready
        S.sleeping[id]=nil
        L.forget(record.session)
        if record.handoff then ProjectALife.DrivingHandoff.event(id,"confirmed",player,"crew and physics acknowledged; resume="..tostring(record.resume),ready) end
        S.send(player,"crewConnected",{vehicleId=id,token=ready.token,revision=binding.revision,
            attack=ready.attackDrive==true,resume=ready.boardingDepart==true,stopRequested=ready.stopRequested==true,retainCrew=ready.retainCrew==true})
    elseif command=="crewRestored" and s and s.token==args.token and args.trip==0 and L.currentCrew(s) then
        s.heartbeat=getTimestampMs()
        S.send(player,"crewConnected",{vehicleId=id,token=s.token,revision=binding.revision,
            attack=s.attackDrive==true,resume=s.boardingDepart==true,stopRequested=s.stopRequested==true,retainCrew=s.retainCrew==true})
    end
    return true
end

function L.serverTick()
    local now=getTimestampMs()
    for id,record in pairs(S.sleeping) do
        local binding=S.bindings[id]
        if not binding or binding.revision~=record.revision then
            if record.restored then
                D.release(record.restored)
                if S.releaseAuthority then pcall(S.releaseAuthority,record.restored) end
            end
            L.cancel(S,id)
        elseif record.handoff and ProjectALife.DrivingHandoff.enabled() then
            if now>=(record.pollAt or 0) then
                record.pollAt=now+500
                local ok,reason=pcall(ProjectALife.DrivingHandoff.restore,id,record,binding,now)
                if not ok then
                    if record.restored then
                        ProjectALife.DrivingHandoff.failed(id,record,record.restored.player,"preparation error",now)
                    end
                    ProjectALife.DrivingHandoff.abandon(record)
                    binding.status="Crew reconnection will retry automatically."
                    if now>=(record.errorAt or 0) then
                        record.errorAt=now+5000
                        ProjectALife.DrivingLog.add("Car "..id.." handover deferred: "..tostring(reason))
                    end
                end
            end
        elseif now>=(record.pollAt or 0) then
            record.pollAt=now+500
            local car=getVehicleById(id)
            if record.restored then
                local valid=L.loaded(car) and car==record.restored.vehicle and L.currentCrew(record.restored)
                for _,member in ipairs(D.members(record.restored)) do
                    if not L.matches(member.npc,member.uid,member.generation) or member.npc:isDead()
                            or Seats.vehicle(member.npc)~=car then valid=false end
                end
                if not valid then
                    for _,member in ipairs(D.members(record.restored)) do L.retiring(member.npc) end
                    L.forget(record.restored)
                    record.restored,record.crew=nil,nil
                end
            end
            if L.loaded(car) and record.wakeAt and now-record.wakeAt<2000 and D.distance(binding.player,car)<=60 then
                if not record.restored then
                    local crew,reason=L.resolve(record,binding,car,binding.player)
                    binding.status=reason or binding.status
                    if crew then
                        local restored,failure=L.create(S,record.session,car,crew,L.operation("driving-crew",id,now),record.session.route)
                        if restored then
                        S.sessions[id]=nil
                        record.restored,record.crew=restored,crew
                        restored.authorityGranted=true
                        local grant=ProjectALife.DrivingHandoff.grant
                        if grant then grant(car,binding.player)
                        else
                            car:authorizationServerOnSeat(binding.player,false)
                            car:authorizationServerOnSeat(binding.player,true)
                        end
                        else binding.status=failure end
                    end
                end
                if record.restored then
                    S.send(binding.player,"restoreCrew",{vehicleId=id,previousToken=record.token,previousRevision=record.revision,
                        token=record.restored.token,crew=record.crew,route=record.session.route,
                        attack=record.session.attackDrive==true or record.session.pursuit and record.session.pursuit.attack==true or false,
                        resume=record.resume==true,stopRequested=record.session.stopRequested==true,retainCrew=record.session.retainCrew==true})
                end
            end
        end
    end
    if now<(L.refreshAt or 0) then return end
    L.refreshAt=now+1000
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    if not read then return end
    for id,binding in pairs(S.bindings) do
        if not S.sessions[id] and not S.sleeping[id] then
            local changed={}
            for _,spec in ipairs(binding.crew) do
                local actor=read(spec.uid)
                if not spec.deathGeneration and actor and actor.lifecycle=="active" and actor.generation>spec.generation
                        and D.findNpc(spec.uid,actor.generation) then
                    changed[#changed+1]={uid=spec.uid,generation=actor.generation,seat=spec.seat}
                end
            end
            if #changed>0 then
                local previous=binding.revision
                L.revise(binding,changed)
                S.send(binding.player,"crewGeneration",{vehicleId=id,previousRevision=previous,crew=changed})
            end
        end
    end
end

L.vehoff={everyMs=3000,nextMs=0,tiles=60,perTick=2,stillKmh=5,runs=0,cars=0,out=0,stuck=0,held={},last="none",
    keys={"bindings","sessions","sleeping","pending","departures","carModes","modeRequests","allowRiders","tunings"}}

function L.vehoffOn()
    local lab=ProjectALife.Experiments
    if lab==nil or type(lab.enabled)~="function" or lab.enabled("vehoff_unseat")~=true then return false end
    local options=ProjectALife.Options
    return options~=nil and type(options.carsEnabled)=="function" and options.carsEnabled()==false
end

function L.vehoffOwner()
    if isServer() then return S end
    return ProjectALife.DrivingDemoClient
end

function L.vehoffTagged(data)
    if type(data)~="table" then return false end
    local tag=data.ProjectALifeCarOffline
    if type(tag)=="table" and tag.squad~=nil then return true end
    return data.ProjectALifeVehicleArrival~=nil or data.ProjectALifeCars2Car~=nil or data.ProjectALifeCars4Ride~=nil
end

function L.vehoffSeated(car)
    local count=0
    for seat=0,car:getMaxPassengers()-1 do
        local who=car:getCharacter(seat)
        if who~=nil and not instanceof(who,"IsoPlayer") then count=count+1 end
    end
    return count
end

function L.vehoffBusy(owner,car,id)
    if owner.sessions[id]~=nil or type(owner.sleeping)=="table" and owner.sleeping[id]~=nil then return true end
    local arrivals=ProjectALife.VehicleArrivals
    if arrivals~=nil and type(arrivals.active)=="table" and arrivals.active[id]~=nil then return true end
    local leave=ProjectALife.CarLeaveServer
    if leave~=nil and type(leave.entries)=="table" and leave.entries[id]~=nil then return true end
    local action=ProjectALife.CarActionServer
    if action~=nil and type(action.records)=="table" and type(action.records[id])=="table" and action.records[id].phase~="done" then return true end
    return L.vehoffSeated(car)>0
end

function L.vehoffHeld(sweep,players,car,data,id)
    if data.ProjectALifeAircraft~=nil or data.ProjectALifeWreck==true then return "aircraft" end
    for seat=0,car:getMaxPassengers()-1 do
        local who=car:getCharacter(seat)
        if who~=nil and instanceof(who,"IsoPlayer") then return "player" end
    end
    local mode=ProjectALife.DrivingCarMode
    if mode~=nil and type(mode.player)=="function" and mode.player(id)==true then return "player" end
    local dist,seen=sweep.sight(players,car:getX(),car:getY())
    if dist<L.vehoff.tiles then return "near" end
    if seen then return "seen" end
    local keep=sweep.keepWhy(car,true)
    if keep==nil and type(sweep.touchedWhy)=="function" then keep=sweep.touchedWhy(car,data,id,nil) end
    if keep~=nil then return "keep" end
    if data.ProjectALifeOutpostVehicleSite~=nil or data.ProjectALifeSiteId~=nil then return "base" end
    if type(sweep.inBase)=="function" and sweep.inBase(car:getX(),car:getY(),sweep.use("bases") or {}) then return "base" end
    if type(car.getCurrentSpeedKmHour)=="function" and math.abs(car:getCurrentSpeedKmHour())>L.vehoff.stillKmh then return "moving" end
    return nil
end

function L.vehoffSeats(car)
    for seat=0,car:getMaxPassengers()-1 do
        local npc=car:getCharacter(seat)
        if npc~=nil and not instanceof(npc,"IsoPlayer") then
            L.carseatRetire(npc)
            if car:getCharacter(seat)==npc then Seats.exit(car,npc) end
            if car:getCharacter(seat)==npc then
                car:clearPassenger(seat)
                if npc:getVehicle()==car then npc:setVehicle(nil) end
                Seats.forget(npc,car)
                L.carseatAside(car,npc,seat)
            end
            local member=D.member(npc)
            local protection=ProjectALife.DrivingProtection
            if member~=nil and protection~=nil and type(protection.clearObserver)=="function" then pcall(protection.clearObserver,member) end
            local entry=ProjectALife.DrivingEntry
            if entry~=nil and type(entry.clear)=="function" then pcall(entry.clear,npc) end
            npc:setCollidable(true)
        end
    end
end

function L.vehoffTell(owner,id)
    if type(getOnlinePlayers)~="function" or type(owner.send)~="function" then return end
    local players=getOnlinePlayers()
    if players==nil then return end
    for i=0,players:size()-1 do pcall(owner.send,players:get(i),"crewDropped",{vehicleId=id}) end
end

function L.vehoffDrop(owner,id,s,record)
    local handoff,passengers,multi=ProjectALife.DrivingHandoff,ProjectALife.DrivingPassengers,ProjectALife.DrivingMultiplayer
    local clear=handoff~=nil and type(handoff.clearSeats)=="function"
    if clear and s~=nil then pcall(handoff.clearSeats,s) end
    if clear and record~=nil and record.session~=nil and record.session~=s then pcall(handoff.clearSeats,record.session) end
    if passengers~=nil and type(passengers.jobs)=="table" and passengers.jobs[id]~=nil then
        for _,member in pairs(passengers.jobs[id].members or {}) do
            if clear then pcall(handoff.clearSeats,member) end
            pcall(L.clearRetiredSeat,member)
        end
        passengers.jobs[id]=nil
    end
    local arrivals=ProjectALife.VehicleArrivals
    if arrivals~=nil and type(arrivals.active)=="table" then arrivals.active[id]=nil end
    if arrivals~=nil and type(arrivals.journeys)=="table" then arrivals.journeys[id]=nil end
    local leave=ProjectALife.CarLeaveServer
    if leave~=nil and type(leave.entries)=="table" and leave.entries[id]~=nil then
        if type(leave.release)=="function" then pcall(leave.release,leave.entries[id],"cars_off") end
        leave.entries[id]=nil
    end
    local action=ProjectALife.CarActionServer
    if action~=nil and type(action.records)=="table" and action.records[id]~=nil then
        if type(action.finish)=="function" then pcall(action.finish,action.records[id],"cars_off") end
        action.records[id]=nil
    end
    if s~=nil and owner.active==s then owner.active=nil end
    if isServer() then pcall(L.vehoffTell,owner,id) end
    for _,key in ipairs(L.vehoff.keys) do
        if type(owner[key])=="table" then owner[key][id]=nil end
    end
    if not isServer() and passengers~=nil and type(passengers.clear)=="function" then pcall(passengers.clear,id) end
    if not isServer() and multi~=nil and type(multi.remove)=="function" then pcall(multi.remove,id) end
    if multi~=nil then multi.broadcastAt=0 end
    local home=ProjectALife.DrivingCrewHome
    if home~=nil and type(home.tick)=="function" then pcall(home.tick,owner,true) end
end

function L.vehoffEnd(owner,car)
    local v=L.vehoff
    local id=car:getId()
    local before=L.vehoffSeated(car)
    local s=owner.sessions[id]
    if s~=nil then
        local ok,record=pcall(L.suspend,owner,s,true,"NPC cars are switched off")
        if not ok or record==nil then
            pcall(D.release,s)
            owner.sessions[id]=nil
            L.forget(s)
        end
    end
    local record=type(owner.sleeping)=="table" and owner.sleeping[id] or nil
    if record~=nil then pcall(L.cancel,owner,id) end
    L.vehoffSeats(car)
    L.vehoffDrop(owner,id,s,record)
    local left=L.vehoffSeated(car)
    v.cars=v.cars+1
    v.out=v.out+math.max(0,before-left)
    v.stuck=v.stuck+left
    v.last=tostring(id)..":"..tostring(before-left)
    ProjectALife.DrivingLog.add("Car "..tostring(id)..": NPC cars are off, "..tostring(before-left).." crew got out and walk on, drive ended"
        ..(left>0 and (", "..tostring(left).." still seated") or ""))
end

function L.vehoffTick()
    local v=L.vehoff
    local now=getTimestampMs()
    if now<v.nextMs then return end
    v.nextMs=now+v.everyMs
    if isClient() or not L.vehoffOn() or type(instanceof)~="function" then return end
    local sweep,owner=ProjectALife.CarSweep,L.vehoffOwner()
    if sweep==nil or owner==nil or type(owner.sessions)~="table" or type(sweep.use)~="function" or type(sweep.sight)~="function"
            or type(sweep.keepWhy)~="function" or type(sweep.dataOf)~="function" then return end
    local players=sweep.use("players")
    if type(players)~="table" or #players==0 then return end
    v.runs=v.runs+1
    local picked={}
    sweep.use("cars",function(car)
        if #picked>=v.perTick or car==nil or type(car.getId)~="function" or type(car.getMaxPassengers)~="function" then return end
        local data=sweep.dataOf(car)
        if not L.vehoffTagged(data) then return end
        local id=car:getId()
        if not L.vehoffBusy(owner,car,id) then return end
        local why=L.vehoffHeld(sweep,players,car,data,id)
        if why~=nil then
            v.held[why]=(v.held[why] or 0)+1
            return
        end
        picked[#picked+1]=car
    end)
    for _,car in ipairs(picked) do L.vehoffEnd(owner,car) end
end

if Events and Events.OnTick then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDrivingVehoffUnseat", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeDrivingVehoffUnseat", L.vehoffTick) or L.vehoffTick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:L.vehoffTick", L.vehoffTick) or L.vehoffTick) end end
