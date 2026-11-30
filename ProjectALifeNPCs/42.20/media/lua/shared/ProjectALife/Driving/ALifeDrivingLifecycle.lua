local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
local L={}
ProjectALife.DrivingLifecycle=L

function L.operation(kind,id,now)
    L.serial=(L.serial or 0)+1
    return kind..":"..id..":"..now..":"..L.serial
end

function L.offerChanged(record)
    local H=ProjectALife.DrivingHandoff
    if record.handoff and record.restored and H then
        H.offerSerial=(H.offerSerial or 0)+1
        record.offerSerial=H.offerSerial
    end
    ProjectALife.DrivingMultiplayer.broadcastAt=0
end

function L.canResume(s)
    local hull=ProjectALife.CarHullHealth
    return not s.stopRequested and not (hull and hull.disabled(s.vehicle))
end

function L.applyIntent(s,args)
    if args.stopRequested==true then s.stopRequested=true end
    if type(args.retainCrew)=="boolean" then s.retainCrew=args.retainCrew end
    if args.attack~=nil then
        if args.attack==true and L.canResume(s) then
            s.attackDrive=true
            ProjectALife.CarAttack.begin(s,getTimestampMs())
        else
            if s.pursuit and s.pursuit.attack then ProjectALife.CarAttack.finish(s,args.resume==true and L.canResume(s),getTimestampMs()) end
            s.attackDrive=nil
        end
    end
    if args.resume~=nil then s.reloadResume=args.resume==true and L.canResume(s) end
    if s.stopRequested then s.braking,s.resumeIntent,s.boardingDepart=true,false,nil end
end

function L.identity(npc,uid,generation)
    if not npc or type(npc.getModData)~="function" then return false end
    local data=npc:getModData()
    if data.ProjectALifeUID~=nil then return data.ProjectALifeUID==uid and data.ProjectALifeGeneration==generation end
    return type(npc.GetVariable)=="function" and npc:GetVariable("ALifeUID")==uid
        and tonumber(npc:GetVariable("ALifeGeneration"))==generation
end

function L.matches(npc,uid,generation)
    if not npc or type(npc.getModData)~="function" then return false end
    local data=npc:getModData()
    return data.ProjectALifeOwned==true and data.ProjectALifeUID==uid and data.ProjectALifeGeneration==generation
end

function L.loaded(car)
    if not car or getVehicleById(car:getId())~=car then return false end
    local floor=math.floor(car:getZ())
    local data=type(car.getModData)=="function" and car:getModData() or nil
    if type(data)=="table" and data.ProjectALifeAircraft~=nil then floor=0 end
    return getCell():getGridSquare(math.floor(car:getX()),math.floor(car:getY()),floor)~=nil
end

function L.forget(s)
    local D=ProjectALife.DrivingDemo
    if D.held==s then D.held=nil end
    if D.heldSessions then D.heldSessions[s]=nil end
end

function L.suspend(owner,s,notify,reason)
    local boarding=ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.enabled() and ProjectALife.DrivingHandoff.boarding(s)
    local departing=ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.departing(s)
    if not s.manual or s.sleeping or not s.entryComplete and not boarding or s.joining or s.joinPending or s.detaching and not departing then return end
    local id=s.vehicle:getId()
    local binding=owner.bindings[id]
    if not binding then return end
    owner.sleeping=owner.sleeping or {}
    local record={session=s,revision=binding.revision,token=s.token,boarding=boarding==true,distributedCrew=s.distributedCrew==true,
        resume=(s.reloadResume==true or (boarding or s.phase=="seated" and s.resumeIntent~=false) and s.boardingDepart==true or not boarding and
            (s.phase=="driving" or s.phase=="readywait" or s.phase=="starting" or s.drivePending~=nil) and s.resumeIntent~=false)
            and not s.braking and not s.exitRequested and L.canResume(s),at=getTimestampMs(),seats={}}
    record.handoff=ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.enabled() or false
    if departing then record.boarding,record.resume=true,false end
    record.terrainHandoff=record.resume and ProjectALife.DrivingTerrainHandoff
        and ProjectALife.DrivingTerrainHandoff.current(s,binding)~=nil or false
    if record.terrainHandoff then
        local point=s.terrainProbe
        record.terrainProbe={x=point.x,y=point.y,z=point.z,key=point.key}
    end
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        local walking=departing and member.uid==departing.uid and departing.passengerPhase~="exit_pending"
        if member.boarded and not walking then record.seats[member.uid]=member.seat or 0 end
        if walking then member.boarded,member.observer=false,nil end
        if boarding and not member.boarded then
            ProjectALife.DrivingDemo.stopActor(member)
            member.walkAction,member.walkTarget,member.boardPendingAt,member.boardApproved=nil,nil,nil,nil
        end
    end
    owner.sleeping[id]=record
    L.lockUnloaded(id)
    s.sleeping=true
    owner.sessions[id]=nil
    if owner.active==s then owner.active=nil end
    if owner.departures then owner.departures[id]=nil end
    pcall(ProjectALife.DrivingDemo.restoreBrakes,s)
    if L.loaded(s.vehicle) and (not isClient() or s.player and s.vehicle:isLocalPhysicSim() and s.vehicle:getNetPlayerId()==s.player:getOnlineID()) then
        s.vehicle:setBraking(true)
        if isServer() and owner.releaseAuthority then pcall(owner.releaseAuthority,s) end
    end
    local panel=ProjectALife.DrivingPanel
    if owner==ProjectALife.DrivingDemoClient and panel then
        panel.sync(s)
        if panel.session==s then panel.session=nil end
    end
    binding.status="Crew and route kept. "..(reason and ("Reconnecting: "..reason..".")
        or (L.loaded(s.vehicle) and "Waiting for crew synchronization and driving authority."
            or "Waiting for the car's squares to load."))
    ProjectALife.DrivingLog.add("Car "..id..": "..binding.status)
    if notify and isServer() then
        pcall(owner.send,s.player,"sleepCrew",{token=s.token,trip=s.trip or 0,vehicleId=id})
    elseif notify and isClient() then
        owner.send("crewSleep",{token=s.token,trip=s.trip or 0,vehicleId=id})
    end
    if record.handoff and isClient() then ProjectALife.DrivingHandoff.clearSeats(s,true) end
    return record
end

function L.retiring(npc)
    L.carseatRetire(npc)
    local D=ProjectALife.DrivingDemo
    local member=D.member(npc)
    if not member or not member.boarded or not L.identity(npc,member.uid,member.generation) then return end
    local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    local s=owner and owner.sessions[member.vehicle:getId()]
    if s then L.suspend(owner,s,true) end
    local car=member.vehicle
    if car:getCharacter(member.seat or 0)==npc and Seats.vehicle(npc)==car then Seats.exit(car,npc) end
    local protection=ProjectALife.DrivingProtection
    if protection then protection.clearObserver(member) end
    ProjectALife.DrivingEntry.clear(npc)
    npc:setCollidable(true)
end

function L.clearRetiredSeat(member)
    local npc,car=member.npc,member.vehicle
    if not npc or car:getCharacter(member.seat or 0)~=npc or Seats.vehicle(npc)~=car then return end
    local data=npc:getModData()
    local variable=type(npc.GetVariable)=="function" and npc:GetVariable("ALifeUID") or nil
    if data.ProjectALifeUID~=nil or variable and variable~="" then return end
    if type(instanceof)~="function" or not instanceof(npc,"IsoZombie") then return end
    Seats.exit(car,npc)
    ProjectALife.DrivingEntry.clear(npc)
    npc:setCollidable(true)
end

function L.clearBoundSeat(car,spec,knownNpc)
    if not spec or type(spec.uid)~="string" or spec.generation==nil then return true end
    local npc=car:getCharacter(spec.seat or 0)
    if not npc or type(npc.getModData)~="function" then return true end
    if type(instanceof)=="function" and not instanceof(npc,"IsoZombie") then return true end
    local data=npc:getModData()
    local variable=type(npc.GetVariable)=="function" and npc:GetVariable("ALifeUID") or nil
    local retired=npc==knownNpc and data.ProjectALifeUID==nil and (not variable or variable=="")
    if not L.identity(npc,spec.uid,spec.generation) and not retired then return true end
    if Seats.vehicle(npc) and Seats.vehicle(npc)~=car then return false end
    Seats.exit(car,npc)
    if car:getCharacter(spec.seat or 0)==npc then return false end
    if not Seats.vehicle(npc) then
        ProjectALife.DrivingEntry.clear(npc)
        npc:setCollidable(true)
    end
    return true
end

function L.clearSessionSeats(s,binding)
    local car=s and s.vehicle
    if not car or type(getVehicleById)=="function" and getVehicleById(car:getId())~=car then return true end
    local fleet=ProjectALife.DrivingFleet
    if binding and binding.vehicleIdentity and fleet.vehicleIdentity(car)~=binding.vehicleIdentity then return true end
    local complete=true
    local members=ProjectALife.DrivingDemo.members(s)
    for _,member in ipairs(members) do
        if not L.clearBoundSeat(car,member,member.npc) then complete=false end
    end
    for _,spec in ipairs(binding and binding.crew or {}) do
        if not L.clearBoundSeat(car,spec) then complete=false end
    end
    return complete
end

function L.retainSession(record,s)
    local D=ProjectALife.DrivingDemo
    local previous=record.session
    s.route=previous and previous.route or s.route
    s.crewPosition=previous and previous.crewPosition or s.crewPosition
    s.sleeping=true
    for _,member in ipairs(D.members(s)) do
        local npc=member.npc
        if L.identity(npc,member.uid,member.generation) and not npc:isDead() then
            local boarded=record.seats and record.seats[member.uid]==(member.seat or 0) or false
            member.boarded,member.observer=boarded,boarded
            if boarded then
                ProjectALife.DrivingProtection.sync(member)
            else
                member.phase="approach"
            end
        end
    end
    record.session=s
    D.heldSessions=D.heldSessions or {}
    D.heldSessions[s]=true
    if D.held==previous then D.held=s end
    if previous and previous~=s then L.forget(previous) end
end

function L.guard(owner,s)
    if ProjectALife.DrivingCrew and ProjectALife.DrivingCrew.dropDead then ProjectALife.DrivingCrew.dropDead(s) end
    local boarding=ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.enabled() and ProjectALife.DrivingHandoff.boarding(s)
    if not s.manual or not s.entryComplete and not boarding or s.exitAt or s.parkedAt or s.emptyCrew then return false end
    if ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.guard(owner,s) then return true end
    local lost=not L.loaded(s.vehicle)
    if not lost then s.crewPosition={x=s.vehicle:getX(),y=s.vehicle:getY(),z=s.vehicle:getZ()} end
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        if not L.matches(member.npc,member.uid,member.generation)
                or ProjectALife.DrivingDemo.findNpc(member.uid,member.generation)~=member.npc then lost=true
        elseif member.npc:isDead() then return false
        elseif type(member.npc.getCurrentSquare)=="function" and not member.npc:getCurrentSquare() then lost=true end
        if s.distributedCrew~=true and (isClient() or isServer()) and L.matches(member.npc,member.uid,member.generation)
                and not member.npc:getOwnerPlayer()
                and not (ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.inSeat(s.vehicle,member.npc,member.seat or 0)) then lost=true end
    end
    if lost then
        local record=L.suspend(owner,s,true)
        for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do L.clearRetiredSeat(member) end
        return record~=nil
    end
    return false
end

function L.beforeRetire(shell)
    local ok,reason=pcall(L.retiring,shell)
    if not ok and getTimestampMs()>=(L.errorAt or 0) then
        L.errorAt=getTimestampMs()+2000
        ProjectALife.DrivingLog.add("Crew seat cleanup deferred: "..tostring(reason))
    end
end

function L.cleanOldSeats(record,crew)
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    for _,member in ipairs(ProjectALife.DrivingDemo.members(record.session)) do
        local generation
        if crew then
            for _,fresh in ipairs(crew) do if fresh.uid==member.uid then generation=fresh.generation end end
        elseif not isClient() and read then
            local actor=read(member.uid)
            generation=actor and actor.generation
        end
        if not L.matches(member.npc,member.uid,member.generation) or generation and generation>member.generation
                or ProjectALife.DrivingDemo.findNpc(member.uid,member.generation)~=member.npc then
            L.beforeRetire(member.npc)
            pcall(L.clearRetiredSeat,member)
        end
    end
end

function L.currentCrew(s)
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do
        if not L.matches(member.npc,member.uid,member.generation) or member.npc:isDead()
                or ProjectALife.DrivingDemo.findNpc(member.uid,member.generation)~=member.npc then return false end
    end
    return true
end

function L.transportPosition(watchdog,shell,position)
    local member=ProjectALife.DrivingDemo.member(shell)
    local binding=member and watchdog.bindings[member.uid]
    if not binding or binding.shell~=shell or binding.generation~=member.generation then return end
    local car=member.vehicle
    if not member.boarded or not L.matches(shell,member.uid,member.generation) or shell:isDead()
            or not L.loaded(car) or Seats.vehicle(shell)~=car or car:getCharacter(member.seat or 0)~=shell
            or not position or (position.x-car:getX())^2+(position.y-car:getY())^2>64 then
        binding.drivingTransport=nil
        return
    end
    local previous,transport=binding.lastPosition,binding.drivingTransport
    if transport and transport.car==car and previous==transport.position then
        binding.lastPosition={x=previous.x+car:getX()-transport.x,y=previous.y+car:getY()-transport.y,z=previous.z}
    elseif not transport then
        binding.lastPosition=position
    end
    binding.drivingTransport={car=car,x=car:getX(),y=car:getY(),position=position}
end

function L.install()
    local watchdog=ProjectALife.Watchdog
    if watchdog and watchdog.adapters and watchdog.adapters.shellPosition and not L.originalWatchPosition then
        L.originalWatchPosition=watchdog.adapters.shellPosition
        watchdog.adapters.shellPosition=function(shell)
            local position=L.originalWatchPosition(shell)
            if not isClient() then L.transportPosition(watchdog,shell,position) end
            return position
        end
    end
    local registry=ProjectALife.ActorRegistry
    if registry and registry.makeDormant and not L.originalDormant then
        L.originalDormant=registry.makeDormant
        registry.makeDormant=function(uid,revision,generation,position,state,save)
            local member=ProjectALife.DrivingDemo.member(uid)
            local seated=member and member.boarded and member.generation==generation
            if seated then
                local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
                local s=owner and (owner.sessions[member.vehicle:getId()] or
                    owner.sleeping and owner.sleeping[member.vehicle:getId()] and owner.sleeping[member.vehicle:getId()].session)
                position=s and s.crewPosition or position
                if s and isServer() and L.carseatOn() then position=L.carseatDoor(member,position) end
                if ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(member.vehicle:getId()) then
                    position={x=member.vehicle:getX(),y=member.vehicle:getY(),z=member.vehicle:getZ()}
                end
            end
            local actor,reason=L.originalDormant(uid,revision,generation,position,state,save)
            if actor and seated then L.beforeRetire(member.npc) end
            if actor and not seated then L.carseatRetire(uid) end
            if actor then L.lockParked(uid) end
            return actor,reason
        end
    end
    local adapter=ProjectALife.ShellAdapter
    if adapter and adapter.scrubShell and not L.originalScrub then
        L.originalScrub=adapter.scrubShell
        adapter.scrubShell=function(shell,...)
            L.beforeRetire(shell)
            return L.originalScrub(shell,...)
        end
    end
    local executor=ProjectALife.Executor
    if executor and executor.release and not L.originalRelease then
        L.originalRelease=executor.release
        executor.release=function(uid,reason,...)
            local entry=executor.executed and executor.executed[uid]
            if entry and (reason=="retired" or reason=="shell_gone") then L.beforeRetire(entry.shell) end
            return L.originalRelease(uid,reason,...)
        end
    end
    local sim=ProjectALife.ShellSimulation
    if sim and sim.removeRetired and not L.originalRemoveRetired then
        L.originalRemoveRetired=sim.removeRetired
        sim.removeRetired=function(shell)
            local message=sim.retirements and sim.retirements[shell:getOnlineID()]
            if isClient() and message and getTimestampMs()<message.expiresAtMs
                    and L.identity(shell,message.uid,message.generation) and not sim.grappledCorpse(shell) then L.beforeRetire(shell) end
            return L.originalRemoveRetired(shell)
        end
    end
end

function L.clearPreparation(record)
    if record.preparing then
        ProjectALife.DrivingDemo.restoreBrakes(record.preparing)
        record.preparing=nil
    end
    return false
end

function L.cancel(owner,id)
    local record=owner.sleeping and owner.sleeping[id]
    if not record then return end
    L.clearPreparation(record)
    for _,member in ipairs(ProjectALife.DrivingDemo.members(record.session)) do
        if L.matches(member.npc,member.uid,member.generation) then L.retiring(member.npc) end
    end
    L.carseatRelease(record)
    L.forget(record.session)
    owner.sleeping[id]=nil
end

function L.create(owner,old,car,crew,token,route,boarding)
    local D=ProjectALife.DrivingDemo
    local now=getTimestampMs()
    local s={manual=true,vehicle=car,uid=crew[1].uid,generation=crew[1].generation,
        npc=D.findNpc(crew[1].uid,crew[1].generation),player=old.player,token=token,trip=0,
        phase=boarding and "approach" or "seated",entryComplete=not boarding,seated=not boarding,direction=2,route=route or old.route or {},
        boardingDepart=old.boardingDepart==true,modeToken=old.modeToken,systemArrival=old.systemArrival==true,distributedCrew=old.distributedCrew==true,
        retainCrew=old.retainCrew==true or owner.bindings and owner.bindings[car:getId()] and owner.bindings[car:getId()].retainCrew==true or false,
        tuning=ProjectALife.DrivingTuning.copy(old.tuning),speedKmh=old.speedKmh,cruiseSpeed=old.cruiseSpeed,
        timeout=D.timeout,created=now,started=boarding and now or nil,last=now,alive=now,heartbeat=now,x=car:getX(),y=car:getY(),
        onWaypointReached=old.onWaypointReached,leftBehind=old.leftBehind or 0,
        stopRequested=old.stopRequested==true or nil,resumeIntent=old.resumeIntent}
    if s.stopRequested then s.braking,s.resumeIntent,s.boardingDepart=true,false,nil end
    if L.canResume(s) and (old.attackDrive or old.pursuit and old.pursuit.attack) then
        s.attackDrive=true
        ProjectALife.CarAttack.begin(s,now)
    end
    local riders={} for i=2,#crew do riders[#riders+1]=crew[i] end
    ProjectALife.DrivingCrew.attach(s,riders)
    local detach=old.distributedCrew and old.detaching
    if detach and detach.stage=="distributed" then
        for _,member in ipairs(D.members(s)) do
            if member.uid==detach.member.uid and (member.seat or 0)==(detach.member.seat or 0) then
                s.detaching={stage="distributed",serial=detach.serial,started=now,member={npc=member.npc,vehicle=car,
                    uid=member.uid,generation=member.generation,seat=member.seat or 0,manual=true,phase="walkaway"}}
                break
            end
        end
        if not s.detaching then return nil,"The departing crew attachment changed." end
    end
    local entered={}
    local quiet=ProjectALife.Cars9 and ProjectALife.Cars9.on("seat_quiet")
    local ok,reason,detail=pcall(function()
        D.hold(s)
        for i,member in ipairs(D.members(s)) do
            if not boarding or crew[i].boarded then
                if not Seats.vehicle(member.npc) then entered[#entered+1]=member end
                if quiet then
                    local seated,why=ProjectALife.DrivingBoarding.seatResult(member)
                    if seated==false then return "seat_refused",why end
                else
                    ProjectALife.DrivingBoarding.seat(member)
                end
                member.phase="seated"
            end
        end
        if boarding then
            s.seated=s.boarded==true
            s.phase=isServer() and ProjectALife.DrivingBoarding.complete(D.members(s)) and "boarding" or "approach"
        end
        if s.detaching then s.phase,s.entryComplete="seated",true L.forget(s) end
    end)
    if ok and reason=="seat_refused" then
        ok,reason=false,detail
        ProjectALife.Cars9.count("seatQuiet")
    end
    if not ok then
        for _,member in ipairs(entered) do pcall(function()
            if Seats.vehicle(member.npc)==car then Seats.exit(car,member.npc) end
            ProjectALife.DrivingEntry.clear(member.npc)
            member.npc:setCollidable(true)
        end) end
        L.forget(s)
        return nil,"Seat reconnection deferred: "..tostring(reason)
    end
    owner.sessions[car:getId()]=s
    L.lockLoaded(car:getId(),s)
    return s
end

function L.resolve(record,binding,car,player)
    local D=ProjectALife.DrivingDemo
    if D.enabled and (not D.enabled() or not D.sessionAllowed()) then return nil,"Crew recovery requires an enabled driving lab session." end
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    if not read then return nil,"Waiting for A-Life actor records." end
    L.cleanOldSeats(record)
    if L.carseatOn() then L.carseatPark(record,binding,car) end
    local crew={}
    for _,spec in ipairs(binding.crew) do
        if record.boarding or record.seats[spec.uid]~=nil then
            if record.seats[spec.uid]~=nil and record.seats[spec.uid]~=spec.seat then return nil,"Crew seats changed; reattach the crew." end
            local actor=read(spec.uid)
            if not actor then return nil,"A-Life no longer has this NPC record. Replace it in Edit NPC attachments." end
            if actor.lifecycle=="dead" or spec.deathGeneration then return nil,"An attached NPC died. Replace it in Edit NPC attachments." end
            if actor.generation<spec.generation then return nil,"Waiting for the current A-Life generation." end
            if actor.lifecycle=="dormant" then
                local spawn=ProjectALife.SpawnService
                record.spawnAt=record.spawnAt or {}
                local now=getTimestampMs()
                if spawn and now>=(record.spawnAt[spec.uid] or 0) then
                    local held=L.lockReload(car,player,now,spec.uid)
                    if held then return nil,held end
                    record.spawnAt[spec.uid]=now+2000
                    if ProjectALife.CarOffline then pcall(ProjectALife.CarOffline.sweepStray,spec.uid) end
                    local guard=ProjectALife.OrphanGuard
                    if not (guard and type(guard.readoptLost)=="function" and guard.readoptLost(spec.uid,now)) then
                        spawn.request(spec.uid,L.operation("driving-reload",car:getId(),now),
                            "driving-reload:"..car:getId()..":"..actor.generation,5000)
                    end
                end
                return nil,"Waiting for A-Life to restore the crew."
            end
            if actor.lifecycle~="active" then return nil,"A-Life is restoring an NPC." end
            local npc=ProjectALife.DrivingDemo.findNpc(spec.uid,actor.generation)
            if not L.matches(npc,spec.uid,actor.generation) or npc:isDead() then return nil,"Waiting for the restored NPC body." end
            if not record.boarding and ProjectALife.DrivingDemo.distance(npc,car)>40 then return nil,"Restored NPC is too far from the car. Edit NPC attachments to release it." end
            if (isClient() or isServer()) and not (record.distributedCrew==true and binding.distributedCrew==true)
                    and not ProjectALife.DrivingHandoff.owner(npc,player) then return nil,"Waiting for this host to own the restored crew." end
            if Seats.vehicle(npc) and Seats.vehicle(npc)~=car then return nil,"Restored NPC is in another car." end
            if not car:isSeatInstalled(spec.seat) or car:getCharacter(spec.seat) and car:getCharacter(spec.seat)~=npc then
                return nil,"A reserved crew seat is occupied. Waiting for it to become free."
            end
            crew[#crew+1]={uid=spec.uid,generation=actor.generation,seat=spec.seat,name=spec.name,boarded=record.seats[spec.uid]~=nil}
        end
    end
    if not crew[1] or crew[1].seat~=0 then return nil,"The previous driver was detached. Save a new driver to continue." end
    return crew
end

L.carseatReach=3
L.carseatLogMs=10000
L.carseatStats={seated=0,reasserted=0,poseReset=0,aside=0,staleCleared=0,released=0,retired=0,door=0}
L.carseatPoseStates={idle=true,pathfind=true,walktoward=true,["walktoward-network"]=true}
L.carseatGiveupMs=90000
L.carseatGapMs=2000
L.carseatStillKmh=1
L.carseatGiveupStats={giveups=0,out=0,heldMoving=0,heldPlayer=0}

function L.carseatOn()
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled("carseat_park_restored")==true
end

function L.carseatPark(record,binding,car)
    if isClient() or isServer() or record.boarding or type(record.seats)~="table" or not L.loaded(car) then return 0 end
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    if not read then return 0 end
    if L.carseatGiveupOn() and record.carseatGaveUp then return 0 end
    local D=ProjectALife.DrivingDemo
    local parked=0
    for _,spec in ipairs(binding.crew or {}) do
        local seat=record.seats[spec.uid]
        local actor=seat~=nil and seat==spec.seat and read(spec.uid) or nil
        if actor and actor.lifecycle=="active" then
            local npc=D.findNpc(spec.uid,actor.generation)
            if L.matches(npc,spec.uid,actor.generation) and not npc:isDead()
                    and math.abs(npc:getZ()-car:getZ())<1 and D.distance(npc,car)<=L.carseatReach then
                if L.carseatSit(car,npc,seat,spec.uid,actor.generation) then
                    record.carseat=record.carseat or {}
                    record.carseat[spec.uid]=npc
                    parked=parked+1
                end
            end
        end
    end
    local now=getTimestampMs()
    if parked>0 and L.carseatGiveupOn() and L.carseatWaited(record,now)>=L.carseatGiveupMs
            and L.carseatGiveup(record,binding,car,now) then return 0 end
    if parked>0 and now>=(record.carseatLogAt or 0) then
        record.carseatLogAt=now+L.carseatLogMs
        ProjectALife.DrivingLog.add("Car "..tostring(car:getId())..": "..parked.." restored crew kept in their seats while the crew reconnects; last wait: "
            ..tostring(record.restoreReason or binding.status))
    end
    return parked
end

function L.carseatGiveupOn()
    return L.carseatOn() and ProjectALife.Experiments.enabled("carseat_giveup")==true
end

function L.carseatWaited(record,now)
    local last=record.carseatLast
    if record.carseatSince==nil then record.carseatSince=now
    elseif last~=nil and now-last>L.carseatGapMs then record.carseatSince=record.carseatSince+now-last end
    record.carseatLast=now
    return now-record.carseatSince
end

function L.carseatBlocked(car)
    if type(car.getCurrentSpeedKmHour)=="function" and math.abs(car:getCurrentSpeedKmHour())>L.carseatStillKmh then return "moving" end
    if type(car.getMaxPassengers)~="function" or type(instanceof)~="function" then return "player" end
    for seat=0,car:getMaxPassengers()-1 do
        local occupant=car:getCharacter(seat)
        if occupant and instanceof(occupant,"IsoPlayer") then return "player" end
    end
    return nil
end

function L.carseatGiveup(record,binding,car,now)
    local stats=L.carseatGiveupStats
    local blocked=L.carseatBlocked(car)
    if blocked=="moving" then stats.heldMoving=stats.heldMoving+1 return false end
    if blocked then stats.heldPlayer=stats.heldPlayer+1 return false end
    local kept={}
    for uid,npc in pairs(record.carseat or {}) do kept[#kept+1]={npc=npc,seat=record.seats[uid]} end
    L.carseatRelease(record,car)
    local out=0
    for _,entry in ipairs(kept) do
        if entry.seat~=nil and not entry.npc:isDead() and Seats.vehicle(entry.npc)==nil then
            L.carseatAside(car,entry.npc,entry.seat)
            out=out+1
        end
    end
    record.carseatGaveUp=true
    L.forget(record.session)
    stats.giveups=stats.giveups+1
    stats.out=stats.out+out
    ProjectALife.DrivingLog.add("Car "..tostring(car:getId())..": "..out.." kept crew put out at the doors after "
        ..math.floor(L.carseatGiveupMs/1000).." s of waiting and handed back to its own AI; no re-park until the crew reconnects"
        .." (last wait: "..tostring(record.restoreReason or binding.status)..")")
    return true
end

function L.carseatStale(occupant,npc)
    if type(occupant.getModData)~="function" or type(instanceof)~="function" or not instanceof(occupant,"IsoZombie") then return false end
    local old,data=occupant:getModData(),npc:getModData()
    return old.ProjectALifeUID~=nil and old.ProjectALifeUID==data.ProjectALifeUID
        and old.ProjectALifeGeneration~=data.ProjectALifeGeneration
end

function L.carseatSit(car,npc,seat,uid,generation)
    local current=Seats.vehicle(npc)
    if current and current~=car then return false end
    if not car:isSeatInstalled(seat) then return L.carseatAside(car,npc,seat) end
    local occupant=car:getCharacter(seat)
    if occupant and occupant~=npc and L.carseatStale(occupant,npc) then
        car:clearPassenger(seat)
        if occupant:getVehicle()==car then occupant:setVehicle(nil) end
        L.carseatStats.staleCleared=L.carseatStats.staleCleared+1
        occupant=car:getCharacter(seat)
    end
    if occupant and occupant~=npc then return L.carseatAside(car,npc,seat) end
    if occupant~=npc or current~=car then
        ProjectALife.DrivingDemo.stopActor({npc=npc,uid=uid,generation=generation})
        if not Seats.enter(car,seat,npc) then return L.carseatAside(car,npc,seat) end
        car:setCharacterPosition(npc,seat,"inside")
        car:playPassengerAnim(seat,"idle")
        L.carseatStats.seated=L.carseatStats.seated+1
    else
        L.carseatStats.reasserted=L.carseatStats.reasserted+1
    end
    L.carseatPose(npc)
    ProjectALife.DrivingEntry.seated(npc)
    npc:setCollidable(false)
    return true
end

function L.carseatPose(npc)
    if type(npc.getActionStateName)~="function" then return end
    if L.carseatPoseStates[tostring(npc:getActionStateName())] then return end
    if ZombieIdleState~=nil and type(ZombieIdleState.instance)=="function" and type(npc.changeState)=="function" then
        npc:changeState(ZombieIdleState.instance())
        L.carseatStats.poseReset=L.carseatStats.poseReset+1
    end
end

function L.carseatAside(car,npc,seat)
    local door=ProjectALife.DrivingEntry.point(car,seat)
    if door then
        npc:setX(door.x) npc:setY(door.y)
        if type(npc.setLastX)=="function" then npc:setLastX(door.x) npc:setLastY(door.y) end
        L.carseatStats.aside=L.carseatStats.aside+1
    end
    return false
end

function L.carseatRelease(record,live)
    local car=record.session and record.session.vehicle
    for uid,npc in pairs(record.carseat or {}) do
        local current=Seats.vehicle(npc)
        if current and (current==car or current==live) then
            Seats.exit(current,npc)
            ProjectALife.DrivingEntry.clear(npc)
            npc:setCollidable(true)
            L.carseatStats.released=L.carseatStats.released+1
        end
        record.carseat[uid]=nil
    end
    record.carseatSince,record.carseatLast=nil,nil
end

function L.carseatRetire(key)
    local owner=isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    if key==nil or not owner or type(owner.sleeping)~="table" then return false end
    for _,record in pairs(owner.sleeping) do
        for uid,npc in pairs(record.carseat or {}) do
            if npc==key or uid==key then
                local car=record.session and record.session.vehicle
                local seat=type(record.seats)=="table" and record.seats[uid] or nil
                if car and seat~=nil and car:getCharacter(seat)==npc then car:clearPassenger(seat) end
                if car and type(npc.getVehicle)=="function" and npc:getVehicle()==car then npc:setVehicle(nil) end
                ProjectALife.DrivingEntry.clear(npc)
                npc:setCollidable(true)
                record.carseat[uid]=nil
                L.carseatStats.retired=L.carseatStats.retired+1
                return true
            end
        end
    end
    return false
end

function L.carseatDoor(member,position)
    local car,Entry=member.vehicle,ProjectALife.DrivingEntry
    if type(position)~="table" or not car or not Entry or type(Entry.point)~="function"
            or type(car.getPassengerDoor)~="function" then return position end
    local ok,door=pcall(Entry.point,car,member.seat or 0)
    if not ok or type(door)~="table" or type(door.x)~="number" or type(door.y)~="number" then return position end
    local dx,dy=door.x-car:getX(),door.y-car:getY()
    if dx*dx+dy*dy>36 then return position end
    L.carseatStats.door=L.carseatStats.door+1
    return {x=position.x+dx,y=position.y+dy,z=position.z}
end

L.lockHoldMs=5000
L.lockMarginTiles=8
L.lockCap=64
L.lockUidCap=512
L.lockCountMs=2000
L.lockLogMs=30000
L.lockRows={}
L.lockUids={}
L.lockCount=0
L.lockUidCount=0
L.lockStats={loads=0,reloads=0,unloads=0,cycles=0,heldHold=0,heldEdge=0,heldRadius=0,keptHold=0,keptEdge=0,keptFar=0,resets=0}

function L.lockOn(name)
    local lab=ProjectALife.Experiments
    return lab~=nil and type(lab.enabled)=="function" and lab.enabled(name)==true
end

function L.lockReset()
    L.lockRows,L.lockUids,L.lockCount,L.lockUidCount={},{},0,0
    L.lockStats.resets=L.lockStats.resets+1
end

function L.lockRow(id)
    if id==nil then return nil end
    local row=L.lockRows[id]
    if row then return row end
    if L.lockCount>=L.lockCap then L.lockReset() end
    row={id=id,loads=0,reloads=0,unloads=0,cycles=0,held=0,kept=0}
    L.lockRows[id]=row
    L.lockCount=L.lockCount+1
    return row
end

function L.lockBind(id,uid)
    if type(uid)~="string" or L.lockUids[uid]==id then return end
    if L.lockUids[uid]==nil then
        if L.lockUidCount>=L.lockUidCap then
            local row=L.lockRows[id]
            L.lockReset()
            if row then L.lockRows[id],L.lockCount=row,1 end
        end
        L.lockUidCount=L.lockUidCount+1
    end
    L.lockUids[uid]=id
end

function L.lockMark(row,state,now)
    if state~="unloaded" and row.state~="loaded" and row.state~="loading" then
        if row.loadAt~=nil and now>=row.loadAt and (row.minGap==nil or now-row.loadAt<row.minGap) then row.minGap=now-row.loadAt end
        row.loads=row.loads+1
        L.lockStats.loads=L.lockStats.loads+1
        row.loadAt=now
    end
    row.state,row.at=state,now
end

function L.lockLoaded(id,s)
    local row=L.lockRow(id)
    if not row then return end
    L.lockMark(row,"loaded",getTimestampMs())
    for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do L.lockBind(id,member.uid) end
end

function L.lockUnloaded(id)
    local row=L.lockRow(id)
    if not row or row.state=="unloaded" then return end
    if row.state=="loaded" or row.state=="loading" then
        row.cycles=row.cycles+1
        L.lockStats.cycles=L.lockStats.cycles+1
    end
    row.unloads=row.unloads+1
    L.lockStats.unloads=L.lockStats.unloads+1
    L.lockMark(row,"unloaded",getTimestampMs())
end

function L.lockParked(uid)
    local id=type(uid)=="string" and L.lockUids[uid] or nil
    if id~=nil then L.lockUnloaded(id) end
end

function L.lockFresh(row,now)
    return row.at~=nil and now>=row.at and now-row.at<L.lockHoldMs
end

function L.lockOutside(car,player,now)
    local P=ProjectALife.Population
    if type(P)~="table" then return nil end
    local at={x=car:getX(),y=car:getY(),z=car:getZ()}
    if type(P.leadEdge)=="function" and type(P.edgeBands)=="function" then
        local edge=P.leadEdge(at,now)
        local band=tonumber((P.edgeBands(now))) or 0
        if edge~=nil and (edge<(tonumber(P.edgeFloor) or 8) or edge<band) then return "edge" end
    end
    local far=tonumber(P.dehydrateDistance)
    if far~=nil and player~=nil and type(player.getX)=="function" and type(player.getY)=="function" then
        local dx,dy=player:getX()-at.x,player:getY()-at.y
        if dx*dx+dy*dy>=far*far then return "radius" end
    end
    return nil
end

function L.lockReload(car,player,now,uid)
    local id=car:getId()
    local row=L.lockRow(id)
    local why
    if L.lockOn("drivelock_hold") and row.state=="unloaded" and L.lockFresh(row,now) then why="hold"
    elseif L.lockOn("drivelock_edge_rule") then why=L.lockOutside(car,player,now) end
    if why==nil then
        row.reloads=row.reloads+1
        L.lockStats.reloads=L.lockStats.reloads+1
        L.lockBind(id,uid)
        L.lockMark(row,"loading",now)
        return nil
    end
    if now>=(row.countAt or 0) then
        row.countAt=now+L.lockCountMs
        row.held=row.held+1
        local key="heldRadius"
        if why=="hold" then key="heldHold" elseif why=="edge" then key="heldEdge" end
        L.lockStats[key]=L.lockStats[key]+1
        L.lockLog(row,why,now)
    end
    if why=="hold" then return "Crew reload waits a few seconds after the last unload" end
    if why=="edge" then return "Waiting for the car to come inside the loaded area" end
    return "Waiting for the player to come closer to the car"
end

function L.lockLog(row,why,now)
    if now<(L.lockLogAt or 0) or not ProjectALife.DrivingLog then return end
    L.lockLogAt=now+L.lockLogMs
    ProjectALife.DrivingLog.add("Car "..tostring(row.id)..": crew reload held ("..why.."), cycles="..row.cycles.." held="..row.held)
end

function L.lockMember(uid)
    if uid==nil then return nil end
    local id=L.lockUids[uid]
    local row=id~=nil and L.lockRows[id] or nil
    if row==nil or row.state~="loaded" and row.state~="loading" then return nil end
    return row
end

function L.lockKept(row,key,now)
    if now>=(row.keepAt or 0) then
        row.keepAt=now+L.lockCountMs
        row.kept=row.kept+1
        L.lockStats[key]=L.lockStats[key]+1
    end
    return true
end

function L.lockKeep(uid,now,edge,band)
    local row=L.lockMember(uid)
    if row==nil then return false end
    if L.lockOn("drivelock_hold") and L.lockFresh(row,now) then return L.lockKept(row,"keptHold",now) end
    if L.lockOn("drivelock_margin") and type(edge)=="number" and type(band)=="number"
            and edge>=band-L.lockMarginTiles then return L.lockKept(row,"keptEdge",now) end
    return false
end

function L.lockKeepFar(uid,now,distanceSq,far)
    local row=L.lockMember(uid)
    if row==nil then return false end
    if L.lockOn("drivelock_hold") and L.lockFresh(row,now) then return L.lockKept(row,"keptHold",now) end
    if L.lockOn("drivelock_margin") and type(distanceSq)=="number" and type(far)=="number" then
        local out=far+L.lockMarginTiles
        if distanceSq<out*out then return L.lockKept(row,"keptFar",now) end
    end
    return false
end

function L.lockText()
    local s=L.lockStats
    local list={}
    for _,row in pairs(L.lockRows) do
        if row.cycles>0 or row.held>0 or row.kept>0 then list[#list+1]=row end
    end
    table.sort(list,function(a,b)
        if a.cycles~=b.cycles then return a.cycles>b.cycles end
        if a.held~=b.held then return a.held>b.held end
        return tostring(a.id)<tostring(b.id)
    end)
    local top={}
    for i=1,math.min(4,#list) do
        local r=list[i]
        top[#top+1]=tostring(r.id)..":cycles="..r.cycles.."/loads="..r.loads.."/reloads="..r.reloads.."/held="..r.held
            .."/kept="..r.kept.."/minGapMs="..tostring(r.minGap or "none")
    end
    local function on(name) if L.lockOn(name) then return "on" end return "off" end
    return "rows="..on("drivelock_hold").."/"..on("drivelock_margin").."/"..on("drivelock_edge_rule")
        .." loads="..s.loads.." reloads="..s.reloads.." unloads="..s.unloads.." cycles="..s.cycles
        .." suppressed="..(s.heldHold+s.heldEdge+s.heldRadius).." (hold="..s.heldHold.." edge="..s.heldEdge.." radius="..s.heldRadius..")"
        .." kept="..(s.keptHold+s.keptEdge+s.keptFar).." (hold="..s.keptHold.." edge="..s.keptEdge.." far="..s.keptFar..")"
        .." cars="..L.lockCount.." resets="..s.resets.." top="..(#top>0 and table.concat(top,",") or "none")
end

function L.revise(binding,crew)
    for _,spec in ipairs(binding.crew) do
        for _,fresh in ipairs(crew) do
            if spec.uid==fresh.uid then spec.generation=fresh.generation end
        end
    end
    binding.revision=binding.revision+1
    binding.status="Crew reconnected to its car."
end

function L.dropMirror(owner,id)
    local s=owner.sessions[id]
    local record=type(owner.sleeping)=="table" and owner.sleeping[id] or nil
    local handoff,multi,passengers=ProjectALife.DrivingHandoff,ProjectALife.DrivingMultiplayer,ProjectALife.DrivingPassengers
    if handoff~=nil and type(handoff.drop)=="function" then pcall(handoff.drop,id) end
    if s~=nil then L.forget(s) end
    if record~=nil and record.session~=nil then L.forget(record.session) end
    for _,key in ipairs({"sessions","sleeping","departures","pending","bindings","allowRiders"}) do
        if type(owner[key])=="table" then owner[key][id]=nil end
    end
    if s~=nil and owner.active==s then owner.active=nil end
    if multi~=nil and type(multi.remove)=="function" then pcall(multi.remove,id) end
    if passengers~=nil and type(passengers.remove)=="function" then pcall(passengers.remove,id,false) end
end

function L.crewDropped(module,command,args)
    if module~="ALifeDrivingDemo" or command~="crewDropped" or type(args)~="table" or args.vehicleId==nil then return end
    if type(isClient)~="function" or not isClient() then return end
    local owner=ProjectALife.DrivingDemoClient
    if type(owner)~="table" or type(owner.sessions)~="table" then return end
    local id=args.vehicleId
    local fleet=ProjectALife.DrivingFleet
    local car=type(getVehicleById)=="function" and getVehicleById(id) or nil
    if car~=nil and args.vehicleIdentity~=nil and fleet~=nil and type(fleet.vehicleIdentity)=="function"
            and args.vehicleIdentity~=fleet.vehicleIdentity(car) then return end
    L.dropMirror(owner,id)
end

if Events~=nil and Events.OnServerCommand~=nil then Events.OnServerCommand.Add(L.crewDropped) end

return L
