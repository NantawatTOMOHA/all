require "ProjectALife/Core/ALifeSafeCall"
local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
require "ProjectALife/Driving/ALifeCarGuard"
local F={attachRadius=40}
ProjectALife.DrivingFleet=F
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingEntry"
local D=ProjectALife.DrivingDemo
local E=ProjectALife.DrivingEntry
require "ProjectALife/Driving/ALifeDrivingRoute"
local R=ProjectALife.DrivingRoute
require "ProjectALife/Driving/ALifeDrivingCrewHome"

F.identityMemo=setmetatable({},{__mode="k"})
F.perf={identity=true}

function F.refreshSwitches()
    local lab=ProjectALife.Experiments
    F.perf.identity=lab==nil or type(lab.enabled)~="function" or lab.enabled("perf_drive_slice")
    F.perf.p14=lab~=nil and type(lab.enabled)=="function" and lab.enabled("perf14_fleet_idle")==true
end

F.beats={}
F.idleBeatMs=250

function F.beatDue(owner,key)
    if F.perf.p14~=true then return true end
    if F.hasSessions(owner.sessions) then return true end
    if owner.pending~=nil and F.hasSessions(owner.pending) then return true end
    if owner.departures~=nil and F.hasSessions(owner.departures) then return true end
    local now=getTimestampMs()
    local row=F.beats[owner]
    if row==nil then row={} F.beats[owner]=row end
    local at=row[key]
    if at~=nil and now<at and now>=at-F.idleBeatMs then return false end
    row[key]=now+F.idleBeatMs
    return true
end

function F.vehicleIdentity(car)
    if not car or type(car.getKeyId)~="function" or type(car.getScriptName)~="function" then return end
    if F.perf.identity~=true then return tostring(car:getKeyId())..":"..tostring(car:getScriptName()) end
    local key,name=car:getKeyId(),car:getScriptName()
    local known=F.identityMemo[car]
    if known and known.key==key and known.name==name then return known.text end
    local text=tostring(key)..":"..tostring(name)
    if known then known.key,known.name,known.text=key,name,text else F.identityMemo[car]={key=key,name=name,text=text} end
    return text
end

function F.rememberVehicle(binding,car,identity)
    if not binding or not car then return end
    binding.vehicleIdentity=binding.vehicleIdentity or identity or F.vehicleIdentity(car)
    binding.boundVehicle=car
    if not binding.vehicleSqlId and not isClient() and type(car.getSqlId)=="function" and car:getSqlId()>=0 then binding.vehicleSqlId=car:getSqlId() end
end

function F.forgetVehicle(owner,id)
    local L,H,Q=ProjectALife.DrivingLifecycle,ProjectALife.DrivingHandoff,ProjectALife.DrivingPassengers
    local s,record=owner.sessions[id],owner.sleeping and owner.sleeping[id]
    if s then H.clearSeats(s) end
    if record then
        if L.clearPreparation then L.clearPreparation(record) end
        H.clearSeats(record.session)
        if record.restored then H.clearSeats(record.restored) end
    end
    if Q and Q.jobs[id] then
        for _,member in pairs(Q.jobs[id].members) do H.clearSeats(member) L.clearRetiredSeat(member) end
        Q.jobs[id]=nil
    end
    local arrivals=ProjectALife.VehicleArrivals
    if arrivals then arrivals.active[id],arrivals.journeys[id]=nil,nil end
    if not isServer() then
        if Q and Q.clear then Q.clear(id) end
        local M=ProjectALife.DrivingMultiplayer
        if M and M.remove then M.remove(id) end
        if M and M.cleanupSeen then M.cleanupSeen[id]=nil end
        local panel=ProjectALife.DrivingPanel
        if panel then
            if panel.vehicleId==id then panel.selectVehicle(nil) end
            panel.vehicles[id]=nil
        end
    end
    if owner.active==s then owner.active=nil end
    for _,key in ipairs({"bindings","sessions","sleeping","pending","departures","carModes","modeRequests","allowRiders","tunings"}) do
        if owner[key] then owner[key][id]=nil end
    end
    ProjectALife.DrivingMultiplayer.broadcastAt=0
    ProjectALife.DrivingLog.add("Vehicle ID "..id.." now belongs to a different car; cleared the old crew and route.")
end

function F.checkVehicle(owner,id,car)
    local binding=owner.bindings[id]
    if not binding or not car then return true end
    local identity=F.vehicleIdentity(car)
    local changed=binding.vehicleIdentity and identity and binding.vehicleIdentity~=identity
    if not isClient() and binding.vehicleSqlId and type(car.getSqlId)=="function" and car:getSqlId()>=0
            and binding.vehicleSqlId~=car:getSqlId() then changed=true end
    if not identity and binding.boundVehicle and binding.boundVehicle~=car then changed=true end
    if changed then F.forgetVehicle(owner,id) return false end
    F.rememberVehicle(binding,car)
    return true
end

function F.checkVehicles(owner,skipScan)
    local now=type(getTimestampMs)=="function" and getTimestampMs() or 0
    if now>=(F.perfAt or 0) then F.perfAt=now+3000 F.refreshSwitches() end
    if skipScan~=true then
        for id in pairs(owner.bindings) do F.checkVehicle(owner,id,getVehicleById(id)) end
    end
    ProjectALife.DrivingCrewHome.tick(owner)
end

function F.editRangeIssue(player,car,args)
    local distance=D.distance(player,car)
    if distance<=40 then return end
    local cp,pp=args.clientCarPosition,args.clientPlayerPosition
    local function point(p) return type(p)=="table" and R.finite(p.x) and R.finite(p.y) end
    if point(cp) and point(pp) then
        local localDistance=math.sqrt((cp.x-pp.x)^2+(cp.y-pp.y)^2)
        local difference=math.sqrt((cp.x-car:getX())^2+(cp.y-car:getY())^2)
        ProjectALife.DrivingLog.add(string.format("Car %d edit distance: client=%.1f host=%.1f carDelta=%.1f clientCar=%.1f,%.1f hostCar=%.1f,%.1f clientPlayer=%.1f,%.1f hostPlayer=%.1f,%.1f",
            car:getId(),localDistance,distance,difference,cp.x,cp.y,car:getX(),car:getY(),pp.x,pp.y,player:getX(),player:getY()))
        if localDistance<=40 then return "Your position or this car is out of sync with the host. Command not applied; positions recorded in the driving log." end
    end
    return string.format("Selected car %d is %.0f tiles away according to the host. Select the nearby car, or move within 40 tiles of this one.",car:getId(),distance)
end

function F.occupant(car,spec,npc)
    if not car or not npc or npc:isDead() or not ProjectALife.DrivingLifecycle.matches(npc,spec.uid,spec.generation)
            or not npc:getCurrentSquare() or D.distance(npc,car)>8 then return false end
    if Seats.vehicle(npc)==car and car:getCharacter(spec.seat)==npc then return true end
    local member=D.member(npc)
    return member and member.npc==npc and member.vehicle==car and member.seat==spec.seat
        and member.generation==spec.generation and member.observer==true and member.boarded==true
        and not Seats.vehicle(npc) and not car:getCharacter(spec.seat) or false
end

function F.seatBlocked(car,seat)
    return car:getCharacter(seat)~=nil or type(car.isSeatOccupied)=="function" and car:isSeatOccupied(seat)
end

function F.driverSeatIssue(car)
    local installed=car:isSeatInstalled(0)
    local npc=car:getCharacter(0)
    local occupied=type(car.isSeatOccupied)=="function" and car:isSeatOccupied(0) or false
    local entrance=E.point(car,0)~=nil
    local reason=not installed and "The driver seat is not installed."
        or npc and "The driver seat is occupied according to "..(isServer() and "the host" or "this client")..". Wait for its occupant to leave."
        or occupied and "Items are blocking the driver seat. Clear the seat before boarding."
        or "No usable entrance was found for the driver seat."
    local now=getTimestampMs()
    F.seatDiagnosticAt=F.seatDiagnosticAt or {}
    if now>=(F.seatDiagnosticAt[car:getId()] or 0) then
        F.seatDiagnosticAt[car:getId()]=now+5000
        local data=npc and type(npc.getModData)=="function" and npc:getModData() or {}
        local current=npc and Seats.vehicle(npc)
        ProjectALife.DrivingLog.add("Car "..car:getId().." boarding refused: driverSeat installed="..tostring(installed)
            .." occupied="..tostring(occupied).." entrance="..tostring(entrance).." character="..tostring(npc)
            .." uid="..tostring(data.ProjectALifeUID).." generation="..tostring(data.ProjectALifeGeneration)
            .." characterCar="..tostring(current and current:getId()).." side="..(isServer() and "server" or "client"))
    end
    return reason
end

function F.capacity(car,binding,playerMode,adding)
    local out={total=car and car:getMaxPassengers() or 0,available=0,linked=0,missing=0,blocked=0,noEntry=0,driver=playerMode and 1 or 0}
    local reserved={}
    if adding or playerMode then
        for _,spec in ipairs(binding and binding.crew or {}) do reserved[spec.seat]=true out.linked=out.linked+1 end
    end
    if car then
        for seat=playerMode and 1 or 0,math.min(15,car:getMaxPassengers()-1) do
            if reserved[seat] then
            elseif not car:isSeatInstalled(seat) then out.missing=out.missing+1
            elseif F.seatBlocked(car,seat) then out.blocked=out.blocked+1
            elseif not E.point(car,seat) then out.noEntry=out.noEntry+1
            else out.available=out.available+1 end
        end
    end
    out.limit=out.available+(playerMode and out.linked or 0)
    return out
end

function F.assigned(bindings,uid,except)
    for id,binding in pairs(bindings or {}) do
        if id~=except then
            for _,member in ipairs(binding.crew or {}) do if member.uid==uid then return id end end
        end
    end
end

function F.name(spec,npc)
    local name=npc and ProjectALife.DrivingProbe.read(npc,"getFullName")
    if type(name)=="string" and name~="" then spec.name=name:sub(1,160) end
    return type(spec.name)=="string" and spec.name or "NPC "..tostring(spec.uid):sub(-12)
end

function F.dead(spec,npc)
    if not spec then return npc and npc:isDead() or false end
    if spec.deathGeneration==spec.generation then return true end
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    local record=read and read(spec.uid)
    local executor=ProjectALife.Executor
    local fact=executor and executor.serverDied and executor.serverDied[spec.uid]
    if npc and npc:isDead() or record and record.generation==spec.generation and record.lifecycle=="dead"
            or fact and fact.generation==spec.generation then
        spec.deathGeneration=spec.generation
        F.name(spec,npc)
        return true
    end
    return false
end

function F.onDeath(npc)
    if not npc then return end
    local data=npc:getModData()
    for _,key in ipairs({"DrivingDemoClient","DrivingDemoServer"}) do
        local owner=ProjectALife[key]
        for _,binding in pairs(owner and owner.bindings or {}) do
            for _,spec in ipairs(binding.crew or {}) do
                if spec.uid==data.ProjectALifeUID and spec.generation==data.ProjectALifeGeneration then
                    if not spec.deathLogged and npc:isDead() then
                        spec.deathLogged=true
                        local member=D.member(npc)
                        local protection=ProjectALife.DrivingProtection
                        local ok,detail=pcall(function()
                            local read=ProjectALife.DrivingProbe.read
                            local attacker=read(npc,"getAttackedBy")
                            local nativeOwner=read(npc,"getOwnerPlayer")
                            local guard=Seats.collisionGuards and Seats.collisionGuards[npc]
                            if guard and (guard.uid~=spec.uid or guard.generation~=spec.generation) then guard=nil end
                            return (member and protection and protection.describe(member) or "uid="..spec.uid.." generation="..spec.generation)
                                .." side="..key.." owner="..tostring(nativeOwner and read(nativeOwner,"getUsername"))
                                .." vehicleCollision="..tostring(read(npc,"isVehicleCollision"))
                                .." seatGuard="..tostring(Seats.record(npc)~=nil).." collisionGuard="..tostring(guard and guard.source)
                                .." collisionGuardAgeMs="..tostring(guard and getTimestampMs()-guard.at or -1)
                                .." attacker="..tostring(attacker).." hitReaction="..tostring(read(npc,"getHitReaction"))
                        end)
                        ProjectALife.DrivingLog.add("Seated crew death: "..tostring(detail))
                    end
                    F.dead(spec,npc)
                end
            end
        end
    end
end

-- Passengers died but the driver is alive and the car is under NPC control: drop the dead from
-- the crew and keep the trip, its mode and its route. Returns false when the old full stop applies.
function F.keepDriving(owner,id,binding,dead,driverDied)
    local session=owner.sessions[id]
    local why=driverDied and "driver died" or not session and "no active session" or session.emptyCrew and "empty crew"
        or owner.sleeping and owner.sleeping[id] and "crew asleep" or ProjectALife.DrivingCarMode.player(id) and "player car"
        or (not session.npc or session.npc:isDead()) and "driver body dead" or nil
    if why then
        ProjectALife.DrivingLog.add("Car "..id..": crew death ends the trip ("..why..").")
        return false
    end
    local L=ProjectALife.DrivingLifecycle
    local crew=ProjectALife.DrivingCrew
    if crew and crew.dropDead then crew.dropDead(session,dead) end
    local car=getVehicleById(id)
    local names={}
    for i=#binding.crew,1,-1 do
        local spec=binding.crew[i]
        if dead[spec.uid]==spec.generation then
            local npc=car and car:getCharacter(spec.seat)
            if L.identity(npc,spec.uid,spec.generation) then Seats.exit(car,npc) E.clear(npc) npc:setCollidable(true) end
            names[#names+1]=F.name(spec)
            table.remove(binding.crew,i)
        end
    end
    binding.revision=binding.revision+1
    binding.status="Dead passenger detached. The driver and surviving crew carry on."
    ProjectALife.DrivingMultiplayer.broadcastAt=0
    ProjectALife.DrivingLog.add("Car "..id..": dead passenger detached ("..table.concat(names,", ").."); NPC driving continues.")
    return true
end

function F.pruneDead(owner)
    if isClient() then return end
    local L=ProjectALife.DrivingLifecycle
    for id,binding in pairs(owner.bindings) do
        local dead,found,driverDied={},false,false
        for _,spec in ipairs(binding.crew) do
            local npc=D.findNpc(spec.uid,spec.generation)
            if F.dead(spec,npc) then
                dead[spec.uid]=spec.generation found=true
                if spec.seat==0 then driverDied=true end
            end
        end
        if found and not F.keepDriving(owner,id,binding,dead,driverDied) then
            local session=owner.sessions[id]
            local record=owner.sleeping and owner.sleeping[id]
            local cleared=true
            local seatSession=session or record and (record.restored or record.session)
            if seatSession and not ProjectALife.DrivingCarMode.player(id) then
                cleared=L.clearSessionSeats(seatSession,binding)
                if record and record.session~=seatSession then cleared=L.clearSessionSeats(record.session,binding) and cleared end
                if record and record.restored and record.restored~=seatSession then cleared=L.clearSessionSeats(record.restored,binding) and cleared end
            end
            if not cleared then
                binding.status="A crew member died. Waiting for the host to release their crew seats; links and route kept."
            else
                if binding.distributedCrew then
                    ProjectALife.DrivingPassengers.cancelSession(owner,{vehicleId=id,vehicle=seatSession and seatSession.vehicle,
                        token=binding.crewOperation,distributedCrew=true})
                end
                if ProjectALife.CarOffline then ProjectALife.CarOffline.forgetNatural(id,"crew_loss") end
                local arrivals=ProjectALife.VehicleArrivals
                local journey=arrivals and arrivals.journeys[id]
                if journey then journey.pursuitEnded,journey.followPlayer,journey.deadline=true,false,0 end
                local reason=ProjectALife.DrivingCarMode.player(id)
                    and "Dead passenger detached automatically. Surviving passenger links kept."
                    or "Dead crew detached automatically. NPC driving ended; surviving crew links and route kept."
                if session then
                    binding.route=session.route
                    F.focus(owner,session,owner.finish,reason,false,true)
                end
                if record then
                    binding.route=record.session.route
                    L.clearPreparation(record)
                    if record.restored then
                        D.release(record.restored)
                        if owner.releaseAuthority then pcall(owner.releaseAuthority,record.restored) end
                    end
                    D.release(record.session)
                    if owner.releaseAuthority then pcall(owner.releaseAuthority,record.session) end
                    if L and L.carseatRelease then L.carseatRelease(record) end
                    owner.sleeping[id]=nil
                end
                local car=getVehicleById(id)
                for i=#binding.crew,1,-1 do
                    local spec=binding.crew[i]
                    if dead[spec.uid]==spec.generation then
                        local npc=car and car:getCharacter(spec.seat)
                        if L.identity(npc,spec.uid,spec.generation) then Seats.exit(car,npc) E.clear(npc) npc:setCollidable(true) end
                        table.remove(binding.crew,i)
                    end
                end
                if driverDied or #binding.crew==0 then
                    owner.carModes=owner.carModes or {}
                    owner.allowRiders=owner.allowRiders or {}
                    owner.carModes[id],owner.allowRiders[id]="player",true
                    for _,spec in ipairs(binding.crew) do
                        ProjectALife.DrivingPassengers.change(spec,ProjectALife.DrivingSeats.stillSeated(car,spec) and "exit_pending" or "outside")
                        spec.detaching=nil
                    end
                    reason=#binding.crew==0 and "Dead crew detached. Car released for player use; normal locks and keys still apply."
                        or "Dead driver detached. Driver seat released for a player; surviving passenger links and route kept."
                end
                binding.arrivalPreparing=nil
                binding.revision=binding.revision+1
                binding.cleanupRevision=binding.revision
                binding.status=reason
                if owner.modeRequests then owner.modeRequests[id]=nil end
                if owner.departures then owner.departures[id]=nil end
                ProjectALife.DrivingMultiplayer.broadcastAt=0
                ProjectALife.DrivingLog.add("Car "..id..": "..reason)
            end
        end
    end
end

F.unloadedReason="An attached NPC is not loaded. Its link is kept. Move closer, or replace it in Edit NPC attachments."

function F.find(spec)
    local npc=D.findNpc(spec.uid,spec.generation)
    if npc then return npc end
    local registry=ProjectALife.ActorRegistry
    local read=registry and (registry.peek or registry.read)
    local actor=read and read(spec.uid)
    if actor and actor.lifecycle=="active" and (tonumber(actor.generation) or 0)>(tonumber(spec.generation) or 0) and not spec.deathGeneration then
        npc=D.findNpc(spec.uid,actor.generation)
        if npc then spec.generation=actor.generation end
    end
    return npc
end

function F.npcIssue(player,npc,vehicle,seated,spec)
    if F.dead(spec,npc) then
        return "Attached "..(spec and spec.seat==0 and "driver" or "NPC").." is dead. Edit NPC attachments, select a living driver, then Save crew attachments."
    end
    if not npc then return F.unloadedReason end
    local data=npc:getModData()
    if data.ProjectALifeOwned~=true or npc:isDead() then return "An attached NPC is no longer alive or eligible." end
    local held=D.member(npc)
    if held and held.vehicle~=vehicle then return "That NPC is already operating another car." end
    local car=Seats.vehicle(npc)
    if car and (not seated or car~=vehicle) then return "An attached NPC is already in a vehicle." end
    if not car and math.floor(npc:getZ())~=math.floor(vehicle:getZ()) then return "An attached NPC is on another floor." end
    if (isClient() or isServer()) and not ProjectALife.DrivingMultiplayer.enabled() then
        local owner=npc:getOwnerPlayer()
        if not owner or owner:getOnlineID()~=player:getOnlineID() then return "Wait for this client to own the attached NPC." end
    end
end

function F.crew(player,vehicle,requested,bindings,nearby)
    if not vehicle then return nil,"Selected car is not loaded. Move closer to it." end
    if ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(vehicle:getId()) then
        return ProjectALife.DrivingPassengers.crew(player,vehicle,requested,bindings)
    end
    if type(requested)~="table" or #requested<1 or #requested>16 then return nil,"Choose a driver and up to 15 passengers." end
    local function held(seat)
        if nearby then return false end
        local occupant=vehicle:getCharacter(seat)
        if not occupant or Seats.vehicle(occupant)~=vehicle then return false end
        for _,spec in ipairs(requested) do
            if spec.seat==seat and D.findNpc(spec.uid,spec.generation)==occupant then return true end
        end
        return false
    end
    local seats={}
    for seat=0,math.min(15,vehicle:getMaxPassengers()-1) do
        if vehicle:isSeatInstalled(seat) and E.point(vehicle,seat) and (not F.seatBlocked(vehicle,seat) or held(seat)) then seats[#seats+1]=seat end
    end
    if seats[1]~=0 then return nil,F.driverSeatIssue(vehicle) end
    if #requested>#seats then return nil,string.format("Car full: %d NPCs selected, %d usable seats. Deselect an NPC or free a seat.",#requested,#seats) end
    local out,seen,usedSeats={},{},{}
    for i,spec in ipairs(requested) do
        if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid>160
                or not R.finite(spec.generation) or seen[spec.uid] then return nil,"Invalid or duplicate NPC selection." end
        local other=F.assigned(bindings,spec.uid,vehicle:getId())
        if other then return nil,"NPC is attached to car "..tostring(other)..". Detach it there first." end
        local npc=F.find(spec)
        local aboard=npc and not nearby and Seats.vehicle(npc)==vehicle and vehicle:getCharacter(spec.seat)==npc
        local reason=F.npcIssue(player,npc,vehicle,aboard==true,spec)
        if reason then return nil,reason end
        if nearby and D.distance(npc,vehicle)>F.attachRadius then return nil,"Choose NPCs within 40 tiles when first attaching them." end
        local seat=nearby and seats[i] or spec.seat
        local available=false
        for _,free in ipairs(seats) do if seat==free then available=true break end end
        if not available or usedSeats[seat] or (i==1)~=(seat==0) then return nil,"The assigned seats changed. Reattach the crew." end
        usedSeats[seat]=true
        seen[spec.uid]=true
        out[i]={uid=spec.uid,generation=spec.generation,seat=seat,name=F.name(spec,npc)}
    end
    return out
end

function F.seated(s,player)
    if s and s.detaching then return "An NPC is leaving. Wait for them to clear the car." end
    if not s or not s.manual or s.phase~="seated" then return "Get the attached crew into this car first." end
    if s.joining or s.joinPending then return "New passengers are boarding. Wait for them or press STOP to cancel boarding." end
    if s.drivePending or s.parkPending or s.exitAt or s.exitRequested then return "Wait for this car's current command to finish." end
    if s.vehicle:getDriver()~=s.npc then return "The attached driver is not in the driver seat." end
    for _,member in ipairs(D.members(s)) do
        local reason=F.npcIssue(player,member.npc,s.vehicle,true)
        if reason then return reason end
        if s.vehicle:getCharacter(member.seat or 0)~=member.npc then return "An attached NPC is not in its assigned seat." end
    end
    if D.speed(s.vehicle)>0.15 then return "Wait for the car to stop." end
end

function F.freeSeats(vehicle,binding)
    local reserved={}
    for _,spec in ipairs(binding and binding.crew or {}) do reserved[spec.seat]=true end
    local seats={}
    for seat=1,math.min(15,vehicle:getMaxPassengers()-1) do
        if not reserved[seat] and vehicle:isSeatInstalled(seat) and not F.seatBlocked(vehicle,seat) and E.point(vehicle,seat) then
            seats[#seats+1]=seat
        end
    end
    return seats
end

function F.ready(s,binding,player)
    local reason=F.seated(s,player)
    if reason then return reason end
    for _,spec in ipairs(binding and binding.crew or {}) do
        local npc=F.find(spec)
        if not npc or s.vehicle:getCharacter(spec.seat)~=npc then return "Attached passengers are still outside. Press Get in car first." end
    end
end

function F.addCrew(player,s,requested,bindings)
    if s and s.phase=="driving" then return nil,"Park the car before adding passengers. Detach selected is available for current crew." end
    local reason=F.seated(s,player)
    if reason then return nil,reason end
    local binding=bindings[s.vehicle:getId()]
    if not binding then return nil,"Existing crew binding is missing." end
    if type(requested)~="table" or #requested<1 then return nil,"Choose additional passengers." end
    local seats=F.freeSeats(s.vehicle,binding)
    if #requested>#seats then return nil,"Not enough unassigned passenger seats." end
    local crew,seen={},{}
    for _,spec in ipairs(binding.crew) do crew[#crew+1]=spec seen[spec.uid]=true end
    for i,spec in ipairs(requested) do
        if type(spec)~="table" or type(spec.uid)~="string" or #spec.uid>160 or not R.finite(spec.generation) or seen[spec.uid] then
            return nil,"Choose new passengers; existing crew remains attached."
        end
        if F.assigned(bindings,spec.uid,s.vehicle:getId()) then return nil,"NPC is attached to another car." end
        local npc=D.findNpc(spec.uid,spec.generation)
        reason=F.npcIssue(player,npc,s.vehicle,false)
        if reason then return nil,reason end
        if D.distance(npc,s.vehicle)>F.attachRadius then return nil,"New attachments must be within 40 tiles." end
        crew[#crew+1]={uid=spec.uid,generation=spec.generation,seat=seats[i]} seen[spec.uid]=true
    end
    return crew
end

function F.waitingCrew(s,binding,player)
    local reason=F.seated(s,player)
    if reason then return nil,reason end
    local existing={}
    for _,member in ipairs(D.members(s)) do existing[member.uid]=true end
    local waiting={}
    for _,spec in ipairs(binding and binding.crew or {}) do
        if not existing[spec.uid] then
            local npc=F.find(spec)
            reason=F.npcIssue(player,npc,s.vehicle,false,spec)
            if reason then return nil,reason end
            if not s.vehicle:isSeatInstalled(spec.seat) or s.vehicle:getCharacter(spec.seat) then return nil,"A reserved passenger seat is unavailable." end
            waiting[#waiting+1]=spec
        end
    end
    if #waiting==0 then return nil,"All attached NPCs are already inside." end
    return waiting
end

function F.departure(s,binding,vehicle,player,bindings)
    if not vehicle then return "Select a loaded car first." end
    if ProjectALife.DrivingCarMode and ProjectALife.DrivingCarMode.player(vehicle:getId()) then return "Player drives this car. NPCs use passenger seats; the route stays saved." end
    if not binding then return "Edit NPC attachments and save a driver and crew first." end
    if s and not F.ready(s,binding,player) then return nil,false end
    local crew,reason
    if s then crew,reason=F.waitingCrew(s,binding,player)
    else crew,reason=F.crew(player,vehicle,binding.crew,bindings,false) end
    if not crew then return reason end
    reason=ProjectALife.DrivingMotion.stopIssue(vehicle)
    if reason then return reason end
    return nil,true
end

function F.systemRoutesOn()
    local experiments=ProjectALife.Experiments
    return experiments==nil or type(experiments.enabled)~="function" or experiments.enabled("ghsync_arrival_routes")
end

function F.trip(s,args,acceptedAttack,acceptedTrip)
    local hull=ProjectALife.CarHullHealth
    if not acceptedTrip and hull and hull.disabled(s.vehicle) then return nil,"The car's shared HP is depleted." end
    if args.attack == true then
        if not acceptedAttack and ProjectALife.DrivingCarMode.get(s.vehicle:getId()) ~= "attack" then return nil,"Attack mode is not armed." end
        local kmh = tonumber(args.speedKmh) or 60
        if not D.validSpeed(kmh) then return nil,"Invalid attack speed." end
        return {route=s.route or {}, routeLength=s.routeLength or 0, timeout=180000,
            speedKmh=kmh, cruiseSpeed=kmh/3.6, attack=true}
    end
    local generated=type(s.route)=="table" and type(args.route)=="table" and #s.route==#args.route
    if generated then
        for i,point in ipairs(args.route) do
            local saved=s.route[i]
            if type(point)~="table" or type(saved)~="table" or point.x~=saved.x or point.y~=saved.y
                    or (point.kind or "drive")~=(saved.kind or "drive") then generated=false break end
        end
    end
    if not generated and s.systemArrival==true and F.systemRoutesOn() then generated=true end
    local options,reason=D.options({direction=2,route=args.route,speedKmh=args.speedKmh},generated)
    if not options then return nil,reason end
    options.routeLength,reason=R.length(options.route,s.vehicle:getX(),s.vehicle:getY())
    if not options.routeLength then return nil,reason end
    options.timeout=R.timeBudget(options.routeLength,options.speedKmh)
    return options
end

function F.resetTrip(s,options,now)
    local attack=ProjectALife.CarAttackServer
    if attack and options.attack~=true and not s.resumeAfterHandoff then attack.suppressed[s.vehicle:getId()]=nil end
    s.resumeAfterHandoff=nil
    s.boardingDepart=nil
    for _,key in ipairs({"navigation","navigationStatus","detourPoints","detourIndex","obstacle","obstacleSince",
        "nextTerrainCheck","lastProgressAt","progressX","progressY","yawSampleAt","yawSampleHeading","measuredYaw",
        "turnIntegral","turnTorque","targetSpeed","targetYawRate","pathCurvature","headingError","speedReason",
        "speedIntegral","integralTarget","driveAcceleration","lastNavigation","terrainProbe","terrainCandidate","terrainCandidateAt",
        "started","heading","startHeading","braking","stalled","stopReason","finishReason","exitRequested","resumeIntent","stopRequested",
        "parkPending","appendPending","lastAppend","waitClockAt","terrainWaitMs","terrainWaiting","reversing","plannedReverse",
        "pursuit","pursuitRoute","pursuitSerial","attackSerial"}) do s[key]=nil end
    s.attackDrive=options.attack==true
    if s.attackDrive then ProjectALife.CarAttack.begin(s,now) end
    s.lastJoin=nil
    s.route,s.routeLength,s.timeout=options.route,options.routeLength,options.timeout
    s.speedKmh,s.cruiseSpeed=options.speedKmh,options.cruiseSpeed
    if s.manual then
        s.tuning=ProjectALife.DrivingTuning.copy(s.tuning)
        s.tuning.speedKmh=s.speedKmh
    end
    s.speedGuard=nil
    s.created,s.last,s.x,s.y=now,now,s.vehicle:getX(),s.vehicle:getY()
    s.waypoint,s.completed,s.appendSerial=1,0,0
    s.trip=(s.trip or 0)+1
end

function F.hasSessions(sessions)
    for _ in pairs(sessions) do return true end
    return false
end

function F.focus(owner,session,fn,...)
    local previous=owner.active
    owner.active=session
    local ok,result=pcall(fn,...)
    local guard=ProjectALife.CarGuard
    if guard~=nil and guard.stuckOn() then
        if not ok and owner.active then
            local finished,finishError=pcall(owner.finish,"Vehicle command failed: "..tostring(result),true)
            if not finished then
                guard.say("finish","Session finish failed after "..tostring(result)..": "..tostring(finishError))
                guard.dropSession(owner,session)
            end
        end
        local kept=false
        if previous then
            local sound,answer=pcall(function() return not previous.manual or owner.sessions[previous.vehicle:getId()]==previous end)
            kept=sound and answer==true
        end
        owner.active=kept and previous or nil
        return ok,result
    end
    if not ok and owner.active then owner.finish("Vehicle command failed: "..tostring(result),true) end
    if previous and (not previous.manual or owner.sessions[previous.vehicle:getId()]==previous) then owner.active=previous
    else owner.active=nil end
    return ok,result
end

if Events and Events.OnZombieDead then Events.OnZombieDead.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnZombieDead:F.onDeath", F.onDeath) or F.onDeath) end

return F
