local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
require "ProjectALife/Driving/ALifeDrivingProbe"
require "ProjectALife/Driving/ALifeDrivingLog"
require "ProjectALife/Driving/ALifeDrivingMotion"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingRoute"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingEngine"
require "ProjectALife/Driving/ALifeDrivingControl"
require "ProjectALife/Driving/ALifeDrivingNavigation"
require "ProjectALife/Driving/ALifeDrivingJoin"
require "ProjectALife/Driving/ALifeDrivingBoarding"
require "ProjectALife/Driving/ALifeDrivingDetach"
require "ProjectALife/Driving/ALifeDrivingCarMode"
require "ProjectALife/Driving/ALifeDrivingRiders"
require "ProjectALife/Driving/ALifeDrivingProtection"
require "ProjectALife/Driving/ALifeDrivingMultiplayer"
require "ProjectALife/Driving/ALifeDrivingHandoff"
require "ProjectALife/Driving/ALifeDrivingDistributed"

local Demo = { version = "0.10.39", duration = 9000, timeout = 18000, maxDistance = 100,
    defaultSpeedKmh = 60, maxSpeedKmh = 90 }
ProjectALife.DrivingDemo = Demo
local Probe = ProjectALife.DrivingProbe
local Entry = ProjectALife.DrivingEntry

function Demo.validDistance(value)
    return type(value) == "number" and value == value and value >= 1 and value <= Demo.maxDistance
end

function Demo.validSpeed(value)
    return type(value) == "number" and value == value and value >= 1 and value <= Demo.speedCeiling(Demo.maxSpeedKmh)
end

function Demo.speedCeiling(base)
    local fx = ProjectALife.CarsFx
    if fx ~= nil then return fx.ceiling(base) end
    return base
end

function Demo.options(args, generatedRoute)
    local kmh = args.speedKmh
    if kmh == nil then kmh = Demo.defaultSpeedKmh end
    if not Demo.validSpeed(kmh) then return nil, "Enter a speed from 1 to 90 km/h." end
    local speed = kmh / 3.6
    if args.manual==true and args.boardOnly==true then
        local route={}
        if args.boardingDepart==true then
            local reason
            route,reason=ProjectALife.DrivingRoute.copy(args.boardingRoute, generatedRoute)
            if not route then return nil,reason end
        end
        return {direction=2,route=route,speedKmh=kmh,cruiseSpeed=speed,timeout=Demo.timeout,includeTeam=false}
    end
    if args.direction == 2 then
        local route, err = ProjectALife.DrivingRoute.copy(args.route, generatedRoute)
        if not route then return nil, err end
        if kmh > Demo.speedCeiling(ProjectALife.DrivingRoute.maxSpeed) then return nil, "The maximum selectable driving speed is 90 km/h." end
        return {direction=2, route=route, speedKmh=kmh, cruiseSpeed=speed, includeTeam=args.includeTeam ~= false}
    end
    if args.direction == 0 then
        if not Demo.validDistance(args.distance) then return nil, "Enter a distance from 1 to 100 tiles." end
        return { direction = 0, distance = args.distance, speedKmh = kmh, cruiseSpeed = speed,
            timeout = 12000 + args.distance * math.max(2000, 2000 / speed), includeTeam=args.includeTeam ~= false }
    end
    if args.direction ~= -1 and args.direction ~= 1 then return nil, "Unknown driving mode." end
    return { direction = args.direction, timeout = Demo.timeout, speedKmh = kmh, cruiseSpeed = speed, includeTeam=args.includeTeam ~= false }
end

function Demo.straightSpeed(remaining, cruiseSpeed, session)
    return math.min(cruiseSpeed or Demo.defaultSpeedKmh / 3.6, math.max(0, remaining * 1.5),
        math.sqrt(math.max(0, 2 * ProjectALife.DrivingTuning.value(session,"arrivalDecel") * (remaining - 0.05))))
end

function Demo.travelLimit(session)
    local route = session.routeLength or session.distance or (session.cruiseSpeed or session.speedKmh / 3.6) * Demo.duration / 1000
    return route + math.max(30, (session.cruiseSpeed or session.speedKmh / 3.6) ^ 2 / 2 + 3)
end

function Demo.loadedAhead(vehicle, heading, speed)
    local cell = getCell()
    local reach = math.max(5, speed * speed / 2 + 5)
    for distance = 0, math.ceil(reach), 2 do
        local x = vehicle:getX() + math.cos(heading) * distance
        local y = vehicle:getY() + math.sin(heading) * distance
        if not cell:getGridSquare(math.floor(x), math.floor(y), math.floor(vehicle:getZ())) then return false end
    end
    return true
end

function Demo.enabled()
    local legacy=SandboxVars and not SandboxVars.ALifeDriving and SandboxVars.ALifeDrivingLab
    if legacy then return Probe.enabled() and legacy.EnableDemo==true end
    return Probe.enabled()
end

function Demo.distance(a, b)
    return math.sqrt((a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2)
end

function Demo.speed(vehicle)
    local speed=ProjectALife.DrivingMotion.sample(vehicle)
    return speed
end

function Demo.solo()
    return not (isClient() or isServer()) or getOnlinePlayers():size() == 1
end

function Demo.sessionAllowed()
    return Demo.solo() or ProjectALife.DrivingMultiplayer.enabled()
end

Demo.indexMs = 200

function Demo.indexOn()
    local now = getTimestampMs()
    if now >= (Demo.indexFlagAt or 0) then
        Demo.indexFlagAt = now + 3000
        local lab = ProjectALife.Experiments
        Demo.indexFlag = lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perflag_findnpc_index") == true
    end
    return Demo.indexFlag == true
end

function Demo.indexed(list, uid, generation, again)
    local now = getTimestampMs()
    local size = list:size()
    local idx = Demo.npcIndex
    if idx == nil or now < idx.at or now - idx.at >= Demo.indexMs or idx.size ~= size then
        local by = {}
        for i = 0, size - 1 do
            local npc = list:get(i)
            local data = npc:getModData()
            if data.ProjectALifeOwned == true then
                local u, g = data.ProjectALifeUID, data.ProjectALifeGeneration
                if u ~= nil then
                    if g == nil then g = false end
                    local row = by[u]
                    if row == nil then row = {} by[u] = row end
                    if row[g] == nil then row[g] = npc end
                end
            end
        end
        idx = { at = now, size = size, by = by }
        Demo.npcIndex = idx
        Demo.indexBuilds = (Demo.indexBuilds or 0) + 1
    end
    local row = idx.by[uid]
    local key = generation
    if key == nil then key = false end
    local npc = row ~= nil and row[key] or nil
    if npc ~= nil then
        local data = npc:getModData()
        if data.ProjectALifeOwned ~= true or data.ProjectALifeUID ~= uid or data.ProjectALifeGeneration ~= generation then
            Demo.npcIndex = nil
            if again ~= true then return Demo.indexed(list, uid, generation, true) end
            return nil
        end
    end
    return npc
end

function Demo.memoOn()
    local now = getTimestampMs()
    local at = Demo.memoFlagAt or 0
    if now >= at or now < at - 6000 then
        Demo.memoFlagAt = now + 3000
        local lab = ProjectALife.Experiments
        Demo.memoFlag = lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf3_fleet_findmemo") == true
    end
    return Demo.memoFlag == true
end

function Demo.memoOpen()
    if Demo.memoOn() then
        Demo.npcMemo = {}
        return true
    end
    Demo.npcMemo = nil
    return false
end

function Demo.memoClose()
    Demo.npcMemo = nil
end

function Demo.findNpc(uid, generation)
    local memo = Demo.npcMemo
    if memo == nil or uid == nil then return Demo.findNpcLive(uid, generation) end
    local key = generation
    if key == nil then key = false end
    local row = memo[uid]
    local npc = row ~= nil and row[key] or nil
    if npc ~= nil then
        local data = npc:getModData()
        if data.ProjectALifeOwned == true and data.ProjectALifeUID == uid and data.ProjectALifeGeneration == generation then
            Demo.memoHits = (Demo.memoHits or 0) + 1
            return npc
        end
        row[key] = nil
    end
    npc = Demo.findNpcLive(uid, generation)
    if npc ~= nil then
        if row == nil then
            row = {}
            memo[uid] = row
        end
        row[key] = npc
    end
    return npc
end

function Demo.findNpcLive(uid, generation)
    local lifecycle=ProjectALife.DrivingLifecycle
    local watchdog=ProjectALife.Watchdog
    local binding=watchdog and watchdog.bindings and watchdog.bindings[uid]
    if lifecycle and binding and binding.generation==generation and type(watchdog.matches)=="function" and watchdog.matches(binding)
            and lifecycle.matches(binding.shell,uid,generation)
            and not binding.shell:isDead() and binding.shell:getCurrentSquare() then return binding.shell end
    if lifecycle and Demo.heldSessions then
        for s in pairs(Demo.heldSessions) do
            if lifecycle.loaded(s.vehicle) then
                for _,member in ipairs(Demo.members(s)) do
                    if member.uid==uid and member.generation==generation and lifecycle.matches(member.npc,uid,generation)
                            and s.vehicle:getCharacter(member.seat or 0)==member.npc then return member.npc end
                end
            end
        end
    end
    local list = getCell():getZombieList()
    if uid ~= nil and Demo.indexOn() then return Demo.indexed(list, uid, generation) end
    for i = 0, list:size() - 1 do
        local npc = list:get(i)
        local data = npc:getModData()
        if data.ProjectALifeOwned == true and data.ProjectALifeUID == uid
                and data.ProjectALifeGeneration == generation then return npc end
    end
end

function Demo.driverIssue(player, npc, vehicle)
    if not npc then return "The selected NPC is no longer loaded." end
    if npc:isDead() or Seats.vehicle(npc) then return "The selected NPC must be alive and outside a vehicle." end
    local d=Demo.distance(npc,vehicle)
    if d>20 then return string.format("Selected NPC %s is %.1f tiles from this car (maximum 20).",npc:getModData().ProjectALifeUID,d) end
    if math.abs(npc:getZ()-vehicle:getZ())>0.1 then return "The selected NPC is on a different floor from the car." end
    if isClient() or isServer() then
        local owner=npc:getOwnerPlayer()
        if not owner or owner:getOnlineID()~=player:getOnlineID() then return "Wait for this client to own the nearby NPC." end
    end
end

function Demo.nearbyDriver(player,vehicle)
    if not vehicle then return end
    local list=getCell():getZombieList()
    local selected,best=nil,math.huge
    for i=0,list:size()-1 do
        local npc=list:get(i)
        local data=npc:getModData()
        if data.ProjectALifeOwned==true and type(data.ProjectALifeUID)=="string"
                and not Demo.driverIssue(player,npc,vehicle) then
            local d=Demo.distance(npc,vehicle)
            if d<best then selected,best=npc,d end
        end
    end
    return selected
end

function Demo.preflight(player, npc, vehicle, bound)
    if not Probe.admin(player) then return "Admin access is required." end
    if not Demo.enabled() then return "Enable the Lua driving demo in the lab sandbox settings." end
    if not Demo.sessionAllowed() then return "Enable multiplayer testing, or use a solo hosted session." end
    if not npc or not vehicle then return "Stand near one A-Life NPC and an empty car." end
    local riders=bound and ProjectALife.DrivingRiders.allowed(vehicle:getId())
    if Seats.vehicle(player)==vehicle and not riders then return "Enable Allow players to ride, or get out of the selected NPC car before boarding its crew." end
    if not bound and Demo.distance(player, vehicle) > 15 then
        return string.format("You are %.1f tiles from the selected car; stand within 15 tiles.",Demo.distance(player,vehicle))
    end
    local driverIssue
    if bound then driverIssue=ProjectALife.DrivingFleet.npcIssue(player,npc,vehicle,false)
    else driverIssue=Demo.driverIssue(player,npc,vehicle) end
    if driverIssue then return driverIssue end
    if vehicle:getZ() ~= 0 then return "Use a car on level ground." end
    for seat = 0, vehicle:getMaxPassengers() - 1 do
        local occupant=vehicle:getCharacter(seat)
        if occupant and not (riders and seat>0 and ProjectALife.DrivingRiders.player(occupant)) then return "Every NPC seat must be empty. Player passengers need Allow players to ride enabled." end
    end
    if not vehicle:isSeatInstalled(0) then return "The driver seat is missing." end
    if vehicle:getVehicleTowing() or vehicle:getVehicleTowedBy() then return "Disconnect trailers first." end
    local stopIssue=ProjectALife.DrivingMotion.stopIssue(vehicle)
    if stopIssue then return stopIssue end
    if vehicle:getUpVectorDot() < 0.95 then return "Use an upright car on level ground." end
    local engineError = not bound and ProjectALife.DrivingEngine.check(npc, vehicle)
    if engineError then return engineError end
    if isClient() or isServer() then
        local ownerId = vehicle:getNetPlayerId()
        if ownerId ~= -1 and ownerId ~= player:getOnlineID() then return "The car is owned by another simulator." end
    end
    for _, method in ipairs({ "enterRSync", "exitRSync", "applyImpulseGeneric", "getForwardVector" }) do
        if type(vehicle[method]) ~= "function" then return "Required Lua vehicle API unavailable: " .. method end
    end
    return Entry.check(npc, vehicle)
end

function Demo.members(session)
    local out = session.emptyCrew and {} or {session}
    for _, rider in ipairs(session.riders or {}) do out[#out+1] = rider end
    for _,rider in ipairs(session.joining and session.joining.members or {}) do out[#out+1]=rider end
    if session.detaching and session.detaching.stage=="walkaway" then out[#out+1]=session.detaching.member end
    return out
end

local function sessionMember(session,key)
    if not session.emptyCrew and (key==session.npc or key==session.uid) then return session end
    if session.riders then
        for _,member in ipairs(session.riders) do
            if key==member.npc or key==member.uid then return member end
        end
    end
    if session.joining and session.joining.members then
        for _,member in ipairs(session.joining.members) do
            if key==member.npc or key==member.uid then return member end
        end
    end
    if session.detaching and session.detaching.stage=="walkaway" then
        local member=session.detaching.member
        if member and (key==member.npc or key==member.uid) then return member end
    end
end

function Demo.validMember(key,member)
    return member and (key==member.uid or not ProjectALife.DrivingLifecycle
        or ProjectALife.DrivingLifecycle.identity(member.npc,member.uid,member.generation))
end

function Demo.member(key)
    local held=Demo.held
    if held then local member=sessionMember(held,key) if Demo.validMember(key,member) then return member end end
    local sessions=Demo.heldSessions
    if sessions then
        for session in pairs(sessions) do
            if session~=held then local member=sessionMember(session,key) if Demo.validMember(key,member) then return member end end
        end
    end
    return Seats.member(key)
end

function Demo.stopActor(session)
    if isClient() and not isServer() and not ProjectALife.DrivingHandoff.owner(session.npc,getSpecificPlayer(0)) then return end
    if ProjectALife.ActionLedger then ProjectALife.ActionLedger.cancelActor(session.uid, session.generation, "driving_demo") end
    if ProjectALife.Movement then ProjectALife.Movement.stop(session.npc) end
    session.npc:setTarget(nil)
    session.npc:setPath2(nil)
    session.npc:setMoving(false)
    session.npc:setVariable("bMoving", false)
end

function Demo.guardOnFoot(shell)
    local dump=ProjectALife.CarDump
    if dump==nil then return false end
    local reason=dump.zombieReason(shell)
    if reason==nil then return false end
    local fixed=dump.recoverNpc(shell,reason)
    local at=getTimestampMs()
    dump.anomaly("npc_zombie_state",{id="foot:"..dump.who(shell),x=shell:getX(),y=shell:getY(),kind="on_foot"},"npc="..dump.who(shell).." reason="..reason.." recovered="..dump.flag(fixed),at)
    return fixed
end

function Demo.observeHeld(member)
    if not isClient() or isServer() then return end
    if not member then return false end
    local npc,L=member.npc,ProjectALife.DrivingLifecycle
    local function currentBody()
        if not L or not L.matches(npc,member.uid,member.generation) or npc:isDead()
                or type(npc.getCurrentSquare)~="function" or not npc:getCurrentSquare() then return false end
        local simulation=ProjectALife.ShellSimulation
        if simulation and simulation.retireUntilMs~=nil and simulation.removeRetired(npc) then return false end
        if simulation and type(simulation.grappledCorpse)=="function" and simulation.grappledCorpse(npc) then return false end
        local executor,registry=ProjectALife.Executor,ProjectALife.ActorRegistry
        local read=registry and (registry.peek or registry.read)
        local actor=read and read(member.uid)
        if actor and (actor.lifecycle~="active" or actor.generation~=member.generation) then return false end
        local animation=ProjectALife.AnimationClient
        local onlineId=type(npc.getOnlineID)=="function" and npc:getOnlineID() or nil
        local announced=animation and animation.announcedOnline and animation.announcedOnline["uid:"..member.uid..":"..member.generation]
        if announced~=nil and onlineId~=announced then return false end
        local observed=onlineId and animation and animation.observed and animation.observed[onlineId]
        if observed and observed~=npc and L.matches(observed,member.uid,member.generation)
                and not observed:isDead() and observed:getCurrentSquare() then return false end
        local entry=executor and executor.executed and executor.executed[member.uid]
        local bound=executor and executor.byShell and executor.byShell[npc]
        local conflict=entry and entry.shell~=npc or bound and bound~=member.uid
        if conflict and (announced==nil or announced~=onlineId) then return false end
        return true,actor,executor,animation,conflict
    end
    local valid,actor,executor,animation,conflict=currentBody()
    if not valid then return false end
    local now=getTimestampMs()
    if now<(member.observeAt or 0) then return true end
    member.observeAt=now+500
    local function observe(callback)
        local ok,reason=pcall(callback,npc)
        if not ok and now>=(Demo.observeErrorAt or 0) then
            Demo.observeErrorAt=now+5000
            ProjectALife.DrivingLog.add("Crew observation deferred: "..tostring(reason))
        end
    end
    if animation and type(animation.observe)=="function" then observe(animation.observe) end
    valid,actor,executor,animation,conflict=currentBody()
    if not valid then return false end
    if not conflict and executor and executor.started and type(executor.observe)=="function" and actor
            and L.matches(npc,member.uid,member.generation) and not npc:isDead()
            and ProjectALife.DrivingHandoff.owner(npc,getSpecificPlayer(0)) then
        observe(executor.observe)
    end
    return (currentBody())
end

function Demo.observeCrew()
    if not isClient() or isServer() then return end
    local now=getTimestampMs()
    if now<(Demo.observeCrewAt or 0) then return end
    Demo.observeCrewAt=now+500
    local seen={}
    for session in pairs(Demo.heldSessions or {}) do
        for _,member in ipairs(Demo.members(session)) do
            if member.npc and not seen[member.npc] then
                seen[member.npc]=true
                if Demo.observeHeld(member)~=false then ProjectALife.DrivingProtection.sync(member) end
            end
        end
    end
end

function Demo.seatedHealth(member)
    local shell = member and member.npc
    local lifecycle, protection = ProjectALife.DrivingLifecycle, ProjectALife.DrivingProtection
    local fence = ProjectALife.AIFence
    if not shell or not lifecycle or not lifecycle.identity(shell, member.uid, member.generation)
            or not protection or not protection.seated(member) or not fence
            or not fence.authorityFor or not fence.authorityFor(shell) then return false end
    if fence.pendingHit and fence.pendingHit[shell] then fence.settlePlayerHit(shell) end
    local health = ProjectALife.Health
    if not shell:isDead() and health and health.tick then
        health.tick(shell, shell:getModData(), getTimestampMs())
    end
    if fence.enforceDeath then fence.enforceDeath(shell) end
    return true
end

function Demo.hold(session)
    Demo.held = session
    Demo.heldSessions=Demo.heldSessions or {}
    Demo.heldSessions[session]=true
    if not Demo.observationInstalled then
        Demo.observationInstalled=true
        Events.OnTick.Add(Demo.observeCrew)
    end
    Entry.installMovement()
    if ProjectALife.DrivingLifecycle then ProjectALife.DrivingLifecycle.install() end
    ProjectALife.DrivingProtection.install()
    ProjectALife.DrivingHands.install()
    local blackBox=ProjectALife.BlackBox
    if blackBox and blackBox.recoverPath and not Demo.originalRecoverPath then
        Demo.originalRecoverPath=blackBox.recoverPath
        blackBox.recoverPath=function(shell,...)
            local member=Demo.member(shell)
            if member and (member.phase=="approach" or member.phase=="walkaway") then
                if blackBox.pathWatch then blackBox.pathWatch[shell]=nil end
                return false
            end
            return Demo.originalRecoverPath(shell,...)
        end
    end
    local decisions = ProjectALife.DecisionLoop
    if decisions and not Demo.originalThink then
        Demo.originalThink = decisions.think
        decisions.think = function(uid, ...)
            if Demo.member(uid) then return end
            return Demo.originalThink(uid, ...)
        end
    end
    local movement=ProjectALife.Movement
    if movement and movement.adminDestination and not Demo.originalAdminDestination then
        Demo.originalAdminDestination=movement.adminDestination
        movement.adminDestination=function(actor,shell,target)
            local member=Demo.member(shell)
            if member and (member.phase=="approach" or member.phase=="walkaway") then
                return {x=target.x,y=target.y,z=target.z}
            end
            return Demo.originalAdminDestination(actor,shell,target)
        end
    end
    local fence = ProjectALife.AIFence
    if fence then
        Demo.arrivalGuards = Demo.arrivalGuards or {}
        for _, name in ipairs({ "crowdArrival", "playerArrival", "crowdArrived" }) do
            if type(fence[name]) == "function" and not Demo.arrivalGuards[name] then
                local original = fence[name]
                Demo.arrivalGuards[name] = original
                fence[name] = function(shell, ...)
                    local member = Demo.member(shell)
                    if member and (member.phase == "approach" or member.phase == "walkaway") then return false end
                    return original(shell, ...)
                end
            end
        end
    end
    if fence and not Demo.originalFence then
        Demo.fenceField = type(fence.zombieEntry) == "function" and "zombieEntry" or "onZombieUpdate"
        Demo.originalFence = fence[Demo.fenceField]
        fence[Demo.fenceField] = function(shell)
            local simulation=ProjectALife.ShellSimulation
            if simulation and simulation.retireUntilMs~=nil and simulation.removeRetired(shell) then return end
            local member = Demo.member(shell)
            if member and Demo.observeHeld(member)==false then return end
            if member then Demo.seatedHealth(member) end
            if member and ProjectALife.DrivingProtection.sync(member) then return end
            if member and (member.boarded and Seats.vehicle(shell)==member.vehicle or member.phase ~= "approach" and member.phase ~= "walkaway") then
                if Seats.vehicle(shell)==nil then Demo.guardOnFoot(shell) end
                return
            end
            return Demo.originalFence(shell)
        end
        local handlers = ProjectALife.Handlers
        if handlers == nil or not handlers.replace("OnZombieUpdate", Demo.originalFence, fence[Demo.fenceField]) then
            Events.OnZombieUpdate.Remove(Demo.originalFence)
            Events.OnZombieUpdate.Add(fence[Demo.fenceField])
        end
    end
    local rules = ProjectALife.VehicleRules
    if rules and not Demo.originalStrike then
        Demo.originalStrike = rules.strike
        rules.strike = function(shell, ...)
            if ProjectALife.DrivingProtection.seated(Demo.member(shell)) then return false end
            return Demo.originalStrike(shell, ...)
        end
    end
    for _, member in ipairs(Demo.members(session)) do
        if Demo.observeHeld(member)~=false then
            ProjectALife.DrivingProtection.sync(member)
            if not Entry.climbWaiting(member) then Demo.stopActor(member) end
        end
    end
end

function Demo.seat(session)
    Demo.hold(session)
    for _, member in ipairs(Demo.members(session)) do
        local seat = member.seat or 0
        if not session.vehicle:isSeatInstalled(seat) or session.vehicle:getCharacter(seat) or Seats.vehicle(member.npc) then
            error("Reserved seat is no longer available: " .. seat)
        end
    end
    for _, member in ipairs(Demo.members(session)) do
        local seat = member.seat or 0
        ProjectALife.CrashGuard.arm("demo")
        if not Seats.enter(session.vehicle,seat, member.npc, session.vehicle) then error("Seat attachment refused: " .. seat) end
        session.vehicle:setCharacterPosition(member.npc, seat, "inside")
        session.vehicle:playPassengerAnim(seat, "idle")
        Entry.seated(member.npc)
        member.phase = "boarding"
    end
end

Demo.wheelBrake = {}
Demo.wheelFreedAt = {}
Demo.pushPending = {}

function Demo.pushWheels(car)
    if car == nil or type(car.getDriver) ~= "function" or type(car.getBrakingForce) ~= "function" then return false end
    if car:getDriver() ~= nil then return false end
    return car:getBrakingForce() <= 0
end

function Demo.freeWheels(car, now)
    if car == nil or type(car.getBrakingForce) ~= "function" then return false end
    local id = car:getId()
    local force = car:getBrakingForce()
    if force ~= nil and force > 0 and Demo.wheelBrake[id] == nil then Demo.wheelBrake[id] = force end
    car:setBrakingForce(0)
    car:setBraking(false)
    if Demo.wheelFreedAt[id] == nil or force ~= nil and force > 0 then Demo.wheelFreedAt[id] = now or getTimestampMs() end
    return true
end

function Demo.wheelsHeld(car)
    if car == nil or type(car.getBrakingForce) ~= "function" then return false end
    local force = car:getBrakingForce()
    return force ~= nil and force > 0
end

function Demo.wheelsReady(car, now, settleMs)
    local at = car ~= nil and Demo.wheelFreedAt[car:getId()] or nil
    return at ~= nil and now - at >= (settleMs or 300)
end

function Demo.restoreWheels(car)
    if car == nil or type(car.setBrakingForce) ~= "function" then return false end
    local id = car:getId()
    local kept = Demo.wheelBrake[id]
    Demo.wheelBrake[id], Demo.wheelFreedAt[id], Demo.pushPending[id] = nil, nil, nil
    if kept == nil then return false end
    car:setBrakingForce(kept)
    return true
end

function Demo.restoreBrakes(session)
    if ProjectALife.DrivingBrakeRelease then
        ProjectALife.DrivingBrakeRelease.finish(session,"preparation cancelled")
        ProjectALife.DrivingBrakeRelease.restore(session)
        return
    end
    if session.originalBrakeForce ~= nil then
        session.vehicle:setBrakingForce(session.originalBrakeForce)
        session.originalBrakeForce = nil
    end
end

function Demo.release(session)
    local driver=session.vehicle:getDriver()
    local takeover=driver and driver~=session.npc
    if not session.entryComplete and not takeover then
        local stopped, err = pcall(ProjectALife.DrivingEngine.cancel,session)
        if not stopped then print("[ALifeDrivingDemo] engine cancellation: " .. tostring(err)) end
    end
    local brakesOk, brakesError = pcall(Demo.restoreBrakes, session)
    if not brakesOk then print("[ALifeDrivingDemo] brake restoration: " .. tostring(brakesError)) end
    pcall(Demo.restoreWheels, session.vehicle)
    if takeover then session.originalRpm=nil end
    if session.originalRpm ~= nil then
        local soundOk, soundError = pcall(function()
            session.vehicle:setEngineSpeed(session.vehicle:isEngineRunning() and session.originalRpm or 0)
        end)
        if soundOk then session.originalRpm = nil
        else print("[ALifeDrivingDemo] engine sound restoration: " .. tostring(soundError)) end
    end
    local ok = true
    for _, member in ipairs(Demo.members(session)) do
        local released, err = pcall(function()
            if ProjectALife.DrivingLifecycle and not ProjectALife.DrivingLifecycle.identity(member.npc,member.uid,member.generation) then return end
            Demo.stopActor(member)
            ProjectALife.DrivingProtection.release(member)
            member.npc:clearVariable("bEnteringVehicle")
            member.walkAction, member.walkDone, member.walkArrived, member.walkRetries = nil, nil, nil, nil
            member.walkSkipped=nil
            member.vehicleThreatAt,member.vehicleThreatZombie=nil,nil
            member.boarded,member.boardApproved,member.boardPendingAt=nil,nil,nil
        end)
        if not released then ok = false print("[ALifeDrivingDemo] cleanup: " .. tostring(err)) end
    end
    if Demo.held == session then Demo.held = nil end
    if Demo.heldSessions then Demo.heldSessions[session]=nil end
    return ok and brakesOk
end

function Demo.clamp(value, limit)
    return math.max(-limit, math.min(limit, value))
end

function Demo.angle(x, y)
    return math.atan2(y, x)
end

function Demo.wrap(angle)
    return ProjectALife.DrivingRoute.wrap(angle)
end

function Demo.control(elapsed, heading, startHeading, yawRate, vx, vy, direction, braking, speedLimit, cruiseSpeed)
    local turning = direction ~= 0 and elapsed >= 3000
    local target = startHeading + (turning and direction * math.pi / 6 or 0)
    local speed = braking and 0 or ((cruiseSpeed or Demo.defaultSpeedKmh / 3.6) * (turning and 0.75 or 1))
    if speedLimit then speed = math.min(speed, speedLimit) end
    local travelHeading = direction == 0 and startHeading or heading
    local ax = Demo.clamp((math.cos(travelHeading) * speed - vx) * 3, 3)
    local ay = Demo.clamp((math.sin(travelHeading) * speed - vy) * 3, 3)
    local yaw = Demo.clamp(Demo.wrap(target - heading) * 1.8 - yawRate * 1.4, 0.35)
    if braking then yaw = Demo.clamp(-yawRate * 2, 0.35) end
    return ax, ay, yaw
end

function Demo.waitClock(s,now,waiting)
    if s.waitClockAt and s.terrainWaiting then
        s.terrainWaitMs=(s.terrainWaitMs or 0)+math.max(0,now-s.waitClockAt)
    end
    s.waitClockAt=now
    s.terrainWaiting=waiting==true
    return s.terrainWaitMs or 0
end

return Demo
