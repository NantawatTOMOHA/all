local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifePursuit"
require "ProjectALife/Driving/ALifeDrivingProbe"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingRoute"
require "ProjectALife/Driving/ALifeDrivingScripted"
require "ProjectALife/Driving/ALifeCarDump"
require "ProjectALife/Driving/ALifeCarHullGuard"

local Demo = ProjectALife.DrivingDemo
local Probe = ProjectALife.DrivingProbe
local Entry = ProjectALife.DrivingEntry
local Crew, Route = ProjectALife.DrivingCrew, ProjectALife.DrivingRoute
local Client = {sessions={},bindings={},pending={},overheadMessages=false}
ProjectALife.DrivingDemoClient = Client
Client.perf = {slice=true}
Client.perfAt = 0
Client.crewCheckMs = 100

function Client.refreshSwitches()
    local lab = ProjectALife.Experiments
    Client.perf.slice = lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf_drive_slice")
end

function Client.message(reason,vehicleId)
    Client.status = reason
    local panel=ProjectALife.DrivingPanel
    local id=vehicleId or Client.active and Client.active.vehicle:getId() or panel and panel.vehicleId
    local s=id and Client.sessions[id] or Client.active
    if s then s.status=reason end
    if id and Client.bindings[id] then Client.bindings[id].status=reason end
    ProjectALife.DrivingLog.add(reason)
    local player = getSpecificPlayer(0)
    if player and Probe.admin(player) and Client.overheadMessages~=false and not (s and s.systemArrival) then player:Say(reason) end
end

function Client.send(command, args)
    if Client.active and Client.active.manual and args.token==Client.active.token then args.trip=Client.active.trip or 0 end
    sendClientCommand(getSpecificPlayer(0), "ALifeDrivingDemo", command, args)
end

function Client.logStart(s,localPhysics)
    s.startLogged=true
    local read,text=pcall(string.format,"drive session start: car=%s uid=%s phase=%s route=%s cruise=%.0f km/h authority=%s arrival=%s",
        tostring(s.vehicle and s.vehicle:getId()),tostring(s.uid),tostring(s.phase),tostring(s.route and #s.route or 0),
        tonumber(s.speedKmh) or 0,tostring(localPhysics==true),tostring(s.systemArrival==true))
    ProjectALife.DrivingLog.add(read and text or "drive session start")
end

function Client.logStop(s,reason,failed)
    local read,text=pcall(string.format,"drive session stop: car=%s failed=%s started=%s reason=%s",
        tostring(s.vehicle and s.vehicle:getId()),tostring(failed==true),tostring(s.started~=nil),tostring(reason))
    ProjectALife.DrivingLog.add(read and text or "drive session stop")
end

function Client.carState(s)
    local v = s.vehicle
    local parts = {}
    local function read(name, method)
        local ok, value = pcall(function() return v[method](v) end)
        parts[#parts + 1] = name .. "=" .. (ok and tostring(value) or "?")
    end
    read("engine", "isEngineRunning")
    read("driver", "getDriver")
    read("braking", "isBraking")
    read("brakeForce", "getBrakingForce")
    read("physics", "isPhysicsActive")
    read("local", "isLocalPhysicSim")
    parts[#parts + 1] = "scripted=" .. tostring(s.scripted == true)
    read("kmh", "getCurrentSpeedKmHour")
    return table.concat(parts, " ")
end

function Client.logStall(s)
    local read, text = pcall(Client.carState, s)
    ProjectALife.DrivingLog.add("drive stalled: car=" .. tostring(s.vehicle:getId()) .. " " .. (read and text or "state unreadable")
        .. " wheelsFreed=" .. tostring(Demo.wheelFreedAt ~= nil and Demo.wheelFreedAt[s.vehicle:getId()] ~= nil))
    Client.healWheels(s)
end

function Client.healWheels(s)
    local v = s.vehicle
    if v:getDriver() ~= s.npc or not v:isLocalPhysicSim() or s.healedWheels == true then return false end
    s.healedWheels = true
    s.boardPrepared,s.releaseAt=nil,nil
    s.brakeRecovery=true
    ProjectALife.DrivingLog.add("Drive stalled: scheduling native parking-brake release for car="..tostring(v:getId()))
    return true
end

Client.stallFallbackMs = Client.stallFallbackMs or 8000

function Client.brakeRecoveryExpired(s, now)
    local experiments = ProjectALife.Experiments
    if experiments ~= nil and type(experiments.enabled) == "function" and not experiments.enabled("ghsync_stall_fallback") then
        return false
    end
    s.brakeRecoverySince = s.brakeRecoverySince or now
    if now - s.brakeRecoverySince < Client.stallFallbackMs then return false end
    local release = ProjectALife.DrivingBrakeRelease
    if s.brakeRelease ~= nil and release ~= nil and type(release.finish) == "function" then release.finish(s, "timed out") end
    ProjectALife.DrivingLog.add("Drive stalled: brake release did not finish in " .. Client.stallFallbackMs
        .. " ms; falling back to the blockade and stall recovery for car=" .. tostring(s.vehicle:getId()))
    s.last = now
    return true
end

function Client.finish(reason, failed, localOnly)
    local s = Client.active
    if not s then return end
    Client.logStop(s,reason,failed)
    if s.vehicle then ProjectALife.CarDump.forget(s.vehicle:getId()) end
    ProjectALife.DrivingLog.add("Finish: " .. ProjectALife.DrivingLog.safeSnapshot(s))
    local panel=ProjectALife.DrivingPanel
    if panel then
        panel.sync(s)
        if panel.session==s then panel.session=nil end
        local state=panel.vehicles and panel.vehicles[s.vehicle:getId()]
        if state then state.clearRequested=nil end
    end
    if s.manual then
        Client.sessions[s.vehicle:getId()]=nil
        if Client.departures then Client.departures[s.vehicle:getId()]=nil end
        local binding=Client.bindings[s.vehicle:getId()]
        if binding then binding.status=reason end
    end
    Client.active = nil
    Demo.release(s)
    ProjectALife.DrivingPassengers.cancelSession(Client,s)
    ProjectALife.DrivingDetach.cleanup(s,Client)
    if not isClient() and ProjectALife.VehicleArrivals then ProjectALife.VehicleArrivals.finished(Client,s) end
    if isClient() and not localOnly then Client.send(failed and "failed" or "done", { token = s.token,trip=s.manual and (s.trip or 0) or nil }) end
    if s.systemArrival then ProjectALife.DrivingLog.add(reason) else Client.message(reason) end
end

function Client.begin(args)
    if Client.active then return end
    Client.cancelLeash()
    local options, reason = Demo.options(args)
    if not options then
        if isClient() then Client.send("failed", { token = args.token }) end
        Client.message(reason)
        return
    end
    local npc = Demo.findNpc(args.uid, args.generation)
    local vehicle = getVehicleById(args.vehicleId)
    if not npc or not vehicle then
        if isClient() then Client.send("failed", { token = args.token }) end
        Client.message("The NPC or car is no longer loaded.")
        return
    end
    if options.route then
        options.routeLength,reason=Route.length(options.route,vehicle:getX(),vehicle:getY())
        if not options.routeLength then
            if isClient() then Client.send("failed",{token=args.token}) end
            Client.message(reason)
            return
        end
        options.timeout=Route.timeBudget(options.routeLength,options.speedKmh)
    end
    local now = getTimestampMs()
    local s = { npc = npc, vehicle = vehicle, uid = args.uid, generation = args.generation, token = args.token, player=getSpecificPlayer(0),
        direction = options.direction, distance = options.distance, timeout = options.timeout,
        speedKmh = options.speedKmh, cruiseSpeed = options.cruiseSpeed,
        route=options.route, routeLength=options.routeLength,boardingDepart=args.boardingDepart==true,
        created = now, last = now, alive = now, heartbeat = 0,
        x = vehicle:getX(), y = vehicle:getY(), manual=args.manual==true,trip=args.trip or 0,modeToken=args.modeToken,distributedCrew=args.distributedCrew==true }
    Client.active = s
    if s.manual then
        s.tuning=ProjectALife.DrivingTuning.copy(args.tuning or Client.tunings[vehicle:getId()])
        Client.tunings[vehicle:getId()]=ProjectALife.DrivingTuning.copy(s.tuning)
    end
    if s.manual then Client.sessions[vehicle:getId()]=s end
    s.onWaypointReached=Client.waypointReached
    local panel=ProjectALife.DrivingPanel
    if panel and s.route then panel.bind(s) end
    local specs = args.riders
    local left = args.leftBehind or 0
    if not specs then specs, left = Crew.choose(npc,vehicle,getSpecificPlayer(0),options.includeTeam) end
    Crew.attach(s,specs)
    Entry.init(s)
    Demo.hold(s)
    s.leftBehind = left
    Client.message("Preparing driving demo " .. Demo.version .. "; NPC approaching the car entrance.")
end

function Client.start(playerNum, direction, distance, config)
    config = config or {}
    local player = getSpecificPlayer(playerNum)
    if Client.active then Client.message("A demo is already running.") return end
    local cell = getCell()
    local npc, vehicle
    if config.vehicleId then vehicle = getVehicleById(config.vehicleId) else vehicle = Probe.nearest(cell:getVehicles(), player, false) end
    if config.uid then npc = Demo.findNpc(config.uid,config.generation) else npc = Demo.nearbyDriver(player,vehicle) end
    local ok, reason = pcall(Demo.preflight, player, npc, vehicle)
    if not ok then Client.message("Preflight failed: " .. tostring(reason)) return end
    if reason then Client.message(reason) return end
    local data = npc:getModData()
    local args = { uid = data.ProjectALifeUID, generation = data.ProjectALifeGeneration,
        vehicleId = vehicle:getId(), direction = direction, distance = distance,
        route=config.route, includeTeam=config.includeTeam,
        speedKmh = config.speedKmh or Client.speedKmh or Demo.defaultSpeedKmh, token = "singleplayer" }
    local options, invalid = Demo.options(args)
    if not options then Client.message(invalid) return end
    if options.route then
        local length, err = Route.length(options.route,vehicle:getX(),vehicle:getY())
        if not length then Client.message(err) return end
    end
    if isClient() then Client.send("start", args) else
        local success, err = pcall(Client.begin, args)
        if not success then Client.finish("Seat attachment failed: " .. tostring(err), true) end
    end
end

function Client.waypointReached(s,point)
    if ProjectALife.DrivingPursuit and ProjectALife.DrivingPursuit.active(s) then return end
    local radius=ProjectALife.DrivingTuning.value(s,"waypointRadius")
    local result=point.kind=="dismount" and "Dismount waypoint reached. Crew will get out after stopping." or ("Waypoint reached (within "..radius.." tiles).")
    if point.kind=="dismount" then
        Client.status=result..(#s.route>0 and (" "..#s.route.." later waypoints retained for the next drive.") or "")
    else
    Client.status=result..(#s.route>0 and (" " .. #s.route .. " queued; next target is waypoint 1.")
        or s.appendPending and " Waiting for the host to accept the next waypoint."
        or " Route queue is empty.")
    end
    s.status=Client.status
    ProjectALife.DrivingLog.add(string.format("Reached waypoint %.1f, %.1f within %.1f tiles; removed from queue. %d remaining.",
        point.x,point.y,radius,#s.route))
    local panel=ProjectALife.DrivingPanel
    if panel then panel.sync(s) end
    if isClient() then Client.send("routeProgress",{token=s.token,completed=s.completed}) end
end

function Client.appendRoute(points)
    local s=Client.active
    if not s then return end
    if s.appendPending then Client.message("Waiting for the host to accept the previous waypoint.") return end
    local additions,extra=Route.append(s,points)
    if not additions then Client.message(extra) return end
    if isClient() then
        s.appendSerial=(s.appendSerial or 0)+1
        s.appendPending={serial=s.appendSerial,points=additions,sent=getTimestampMs()}
        Client.send("appendRoute",{token=s.token,serial=s.appendSerial,completed=s.completed or 0,points=additions})
    else
        Route.extend(s,additions,extra)
        local panel=ProjectALife.DrivingPanel
        if panel then panel.sync(s) end
        Client.message("Added waypoint to the driving queue.")
    end
end

function Client.stop()
    local s = Client.active
    if not s then Client.message("No driving demo is active.") return end
    if s.manual or s.pursuit and s.pursuit.attack or ProjectALife.DrivingCarMode.get(s.vehicle:getId())=="attack" then
        s.stopRequested,s.resumeIntent=true,false
        s.stopSerial=(s.stopSerial or 0)+1
    end
    s.braking = true
    s.resumeAfterHandoff=nil
    s.stopReason=s.manual and "STOP requested; parked with route retained." or "STOP requested."
    Client.message("Stopping the demo...")
    if isClient() then Client.send("stop", { token = s.token, vehicleId = s.vehicle:getId() }) end
end

function Client.receiveOne(module, command, args)
    if module ~= "ALifeDrivingDemo" or type(args) ~= "table" then return end
    if command == "log" then ProjectALife.DrivingLog.add("Server: " .. tostring(args.text)) return end
    if command == "message" then Client.message(args.reason) return end
    if command == "testNpc" then
        Client.testNpc=args
        Client.testAnchor={uid=args.uid,generation=args.generation,vehicleId=args.vehicleId,radius=10}
        Client.message("Test trooper spawned. It holds position between drives.")
        return
    end
    if command == "begin" then
        local ok, err = pcall(Client.begin, args)
        if not ok then Client.finish("Seat attachment failed: " .. tostring(err), true) end
        return
    end
    local s = Client.active
    if not s or s.token ~= args.token then return end
    if command == "routeAppended" then
        if not s.appendPending or args.serial~=s.appendPending.serial then return end
        s.appendPending=nil
        if args.reason then Client.message(args.reason) return end
        local points=Route.copy(args.points)
        if not points then s.braking=true Client.message("Invalid route extension response; stopping.") return end
        for _,p in ipairs(points) do s.route[#s.route+1]=p end
        s.routeLength,s.timeout=args.routeLength,args.timeout
        local panel=ProjectALife.DrivingPanel
        if panel then panel.sync(s) end
        Client.message("Host accepted the added waypoint.")
    elseif command == "attackStart" or command == "attackDismount" or command == "attackUpdate" or command == "attackEnded" then ProjectALife.CarAttack.receive(s, command, args)
    elseif command == "pursuitUpdate" then ProjectALife.DrivingPursuit.applyUpdate(s, args)
    elseif command == "paceUpdate" then ProjectALife.DrivingTuning.applyRemote(s, args)
    elseif command == "alive" then s.alive = getTimestampMs()
    elseif command == "boarded" or command == "ready" or command == "exited" or command == "away" then s.ack = command
    elseif command == "brake" then s.braking=true s.stopReason=s.stopReason or args.reason or "Host requested braking; route retained."
    elseif command == "finish" then Client.finish(args.reason, true, true) end
end

function Client.impulse(vehicle, x, y, dx, dy, strength)
    if strength > 0.001 then vehicle:applyImpulseGeneric(x, y, vehicle:getZ(), dx, dy, 0, strength) end
end

function Client.prepare(s, now)
    local v = s.vehicle
    if s.seated then return true end
    if s.braking then Client.finish("Demo cancelled before moving.", false) return false end
    if v:getDriver() or Seats.vehicle(s.npc) then
        Client.finish("A seat changed while preparing the demo.", true)
        return false
    end
    if not s.releaseAt then
        s.originalBrakeForce = v:getBrakingForce()
        s.releaseAt = now
        v:setBrakingForce(0)
        v:setBraking(false)
        v:setPhysicsActive(true)
        Demo.pushWheels(v)
        print("[ALifeDrivingDemo] releasing parked brakes; previous force=" .. tostring(s.originalBrakeForce))
        return false
    end
    if now - s.releaseAt < 150 then
        v:setBrakingForce(0)
        return false
    end
    Demo.restoreBrakes(s)
    Demo.seat(s)
    s.seated = true
    Client.message("NPC seated; parked-brake release completed.")
    return true
end

function Client.engineSound(s, speed, dt)
    local v = s.vehicle
    if type(v.setEngineSpeed) ~= "function" or type(v.getEngineSpeed) ~= "function" then return end
    if s.originalRpm == nil then
        s.originalRpm = v:getEngineSpeed()
        local script = v:getScript()
        s.idleRpm = Probe.read(script, "getEngineIdleSpeed") or 900
    end
    local target = s.idleRpm
    if not s.braking and not s.obstacleSince then target = target + 600 + math.min(speed / 1.6, 1) * 600 end
    if not v:isEngineRunning() then target = 0 end
    if Client.perf.slice == true then
        local rpm = v:getEngineSpeed()
        v:setEngineSpeed(rpm + (target - rpm) * math.min(dt * 4, 1))
        return
    end
    v:setEngineSpeed(v:getEngineSpeed() + (target - v:getEngineSpeed()) * math.min(dt * 4, 1))
end

function Client.drive(s)
    s.controlTickAt=getTimestampMs()
    local now = getTimestampMs()
    if now >= Client.perfAt then Client.perfAt = now + 3000 Client.refreshSwitches() end
    local v, npc = s.vehicle, s.npc
    ProjectALife.DrivingBrakeRelease.guard(s)
    if s.brakeRecovery then
        if not ProjectALife.DrivingBrakeRelease.prepare(s,now) and not Client.brakeRecoveryExpired(s,now) then return end
        if s.brakeRecoverySince ~= nil then s.last = now end
        s.brakeRecovery,s.brakeRecoverySince=nil,nil
    end
    if not ProjectALife.DrivingPassengers.reconcileSession(s,now) then return end
    if s.detaching and s.detaching.stage=="distributed" then
        ProjectALife.DrivingDetach.clientTick(s,now)
        return
    end
    local waited=Demo.waitClock(s,now,s.terrainWaiting and not s.braking and not s.exitAt)
    ProjectALife.CarDump.tick(s,now)
    if s.appendPending and now-s.appendPending.sent>5000 then
        s.appendPending=nil s.braking=true
        s.stopReason="Route extension was not acknowledged; stopping the car."
        Client.message(s.stopReason)
    end
    local player = getSpecificPlayer(0)
    if isClient() and (not s.manual or not ProjectALife.DrivingHandoff.enabled()) and now - s.heartbeat >= 500 then
        s.heartbeat = now
        Client.send("heartbeat", { token = s.token, terrainWaiting = s.terrainWaiting,
            resumeIntent=(s.phase=="driving" or s.phase=="readywait" or Client.departures and Client.departures[s.vehicle:getId()]~=nil)
                and not s.braking and not s.exitRequested })
    end
    if (not s.manual or not s.entryComplete) and now - s.created - waited > s.timeout + Entry.timeout + Entry.exitTimeout then Client.finish("Demo time limit reached.", true) return end
    if not s.manual and s.started and not s.exitAt and s.phase~="seated" and now - s.started - waited > s.timeout then
        Client.finish("Driving time limit reached.", true) return
    end
    local preparingBrake=ProjectALife.DrivingBrakeRelease and ProjectALife.DrivingBrakeRelease.holding(v,npc)
    local driverGone=s.seated and not s.parkedAt and not s.exitAt and not preparingBrake
        and (Seats.vehicle(npc)~=v or v:getDriver()~=npc)
    if not s.emptyCrew and (npc:isDead() or driverGone and not ProjectALife.DrivingHandoff.carried(s,s)) then
        local ok,detail=pcall(ProjectALife.DrivingProtection.describe,s)
        ProjectALife.DrivingLog.add(ok and detail or "Crew loss diagnostic unavailable: "..tostring(detail))
        Client.finish(npc:isDead() and "Driver died; car stopped and crew released. Route and attachments retained."
            or "Driver left its reserved seat; car stopped and crew released. Route and attachments retained.",true)
        return
    end
    if not Demo.enabled() or not Demo.sessionAllowed() or not Probe.admin(player) and not ProjectALife.DrivingHandoff.assigned(s,player) then
        Client.finish("Demo conditions changed; stopped.", true) return
    end
    if isClient() and now - s.alive > 2500 then Client.finish("Server heartbeat lost; stopped.", true) return end
    local ownerChecked = false
    if isClient() and not s.emptyCrew and not s.distributedCrew and not ProjectALife.DrivingHandoff.carried(s,s) then
        local owner = npc:getOwnerPlayer()
        if not owner or owner:getOnlineID() ~= player:getOnlineID() then Client.finish("NPC ownership changed.", true) return end
        ownerChecked = true
    end
    local seatedNow = (s.seated and not s.parkedAt and not s.exitAt) == true
    local crewError
    if Client.perf.slice ~= true or now >= (s.crewCheckAt or 0) or s.crewCheckSeated ~= seatedNow then
        s.crewCheckAt, s.crewCheckSeated = now + Client.crewCheckMs, seatedNow
        crewError = Crew.valid(s,player,seatedNow)
    end
    if crewError then Client.finish(crewError,true) return end
    local localPhysics = v:isLocalPhysicSim() and (not isClient() or v:getNetPlayerId() == player:getOnlineID())
    if not s.startLogged then Client.logStart(s,localPhysics) end
    if localPhysics then ProjectALife.DrivingJoin.clientTick(s,now) end
    if localPhysics then ProjectALife.DrivingEscape.tick(s,now) end
    if s.manual and s.phase=="seated" then
        if not localPhysics then Client.finish("Vehicle physics authority was lost.",true) return end
        Client.idle(s,now)
        if ProjectALife.CarWatchdog then ProjectALife.CarWatchdog.idle(Client,s,now) end
        ProjectALife.DrivingDetach.clientTick(s,now)
        return
    end
    if not Client.entryTick(s, now, localPhysics) then return end
    if not localPhysics then
        if s.releaseAt or s.started or now - s.created > 5000 then Client.finish("Vehicle physics authority was not available.", true) end
        return
    end
    local forward = v:getForwardVector(ProjectALife.DrivingMotion.scratch("driveForward"))
    local heading = Demo.angle(forward:x(), forward:z())
    if not s.started then
        s.started, s.heading, s.startHeading, s.last = now, heading, heading, now
        if Demo.pushPending[v:getId()] then
            Demo.pushPending[v:getId()] = nil
            ProjectALife.DrivingLog.add("drive start: car=" .. tostring(v:getId()) .. " the driver sat down while the parked brake was still set; wheels pushed="
                .. tostring(Demo.pushWheels(v)))
        end
        if s.distance then s.straightGoal={x=s.x+math.cos(heading)*s.distance,y=s.y+math.sin(heading)*s.distance} end
        Client.message(s.attackDrive and "Attacking nearby player; saved route is paused." or s.route and ("Following " .. #s.route .. " waypoints with " .. (#s.riders+1) .. " NPCs; " .. (s.leftBehind or 0) .. " teammates left behind.") or s.direction == 0 and ("Driving " .. s.distance .. " tiles at " .. s.speedKmh .. " km/h. STOP is available.")
            or ("Driving at " .. s.speedKmh .. " km/h, then turning. STOP is available."))
    end
    local dt = (now - s.last) / 1000
    if dt <= 0 then return end
    local frameHold=false
    if dt>0.25 then
        if s.manual and s.route and (dt<=2 or s.systemArrival or s.carAction) and not s.braking then
            frameHold=true
            s.measuredYaw,s.yawSampleAt,s.yawSampleHeading=nil,now,heading
            if s.navigation then s.navigation.scanAt=0 end
            ProjectALife.DrivingLog.add(string.format("Control update delayed %.2fs; braking for this update, then rechecking the queued route.",dt))
        else
            s.braking=true
            s.stopReason=s.stopReason or string.format("Control update delayed %.2fs; parked with route retained. Press Start drive to resume.",dt)
        end
        dt=math.min(dt,0.1)
    end
    local elapsed = now - s.started
    local distance = math.sqrt((v:getX() - s.x) ^ 2 + (v:getY() - s.y) ^ 2)
    local progress = (v:getX() - s.x) * math.cos(s.startHeading) + (v:getY() - s.y) * math.sin(s.startHeading)
    local remaining = s.distance and (s.distance - progress) or nil
    local attack = ProjectALife.CarAttack and ProjectALife.CarAttack.active(s)
    local targetHeading, routeRemaining, finalPoint, navigationSpeed
    if not s.route and not s.straightGoal and elapsed >= Demo.duration then
        s.braking=true s.stopReason=s.stopReason or "Timed driving demo completed."
    end
    if not attack and distance>Demo.travelLimit(s) then
        s.braking=true s.stopReason=s.stopReason or "Route travel guard reached; parked with route retained."
    end
    if not v:isEngineRunning() then
        local guard = ProjectALife.CarHullGuard
        local engineWaiting = guard and guard.waitForEngine(s, now)
        if not v:isEngineRunning() then
            if engineWaiting then frameHold = true
            else s.braking=true s.stopReason=s.stopReason or "Engine stopped; parked with route retained." end
        end
    else s.hullEngineWait = nil end
    if v:getUpVectorDot() < 0.85 then Client.finish("Car tilted; demo aborted.", true) return end
    if isClient() and not s.distributedCrew and not ProjectALife.DrivingHandoff.carried(s,s) and not (ownerChecked and Client.perf.slice == true) then
        local owner = npc:getOwnerPlayer()
        if not owner or owner:getOnlineID() ~= player:getOnlineID() then Client.finish("NPC ownership changed.", true) return end
    end
    local velocity = v:getLinearVelocity(ProjectALife.DrivingMotion.scratch("driveVelocity"))
    local vx, vy = velocity:x(), velocity:z()
    local speed = math.sqrt(vx * vx + vy * vy)
    if not attack and ProjectALife.DrivingScripted.watch(s, now, speed) then vx, vy, speed = ProjectALife.DrivingScripted.velocity(s) end
    if not s.movedLogged and speed*3.6>=3 then
        s.movedLogged=true
        ProjectALife.DrivingLog.add(string.format("drive moving: car=%s speed=%.0f km/h %.1f s after the start",tostring(v:getId()),speed*3.6,(now-s.started)/1000))
    end
    if s.speedGuard and speed<=s.cruiseSpeed*1.05 then s.speedGuard=nil end
    if speed > math.max(2.5, (s.speedGuard or s.cruiseSpeed) * 1.25) then
        s.braking=true s.stopReason=s.stopReason or "Speed guard exceeded; parked with route retained."
    end
    if not attack and s.cars2~=false and ProjectALife.Cars2Drive then ProjectALife.Cars2Drive.tick(s,now,speed) end
    if not attack and ProjectALife.Cars6Drive then ProjectALife.Cars6Drive.tick(s,now,speed) end
    if ProjectALife.Cars9 then ProjectALife.Cars9.tick(s,now,speed,heading) end
    if ProjectALife.CarPlough then ProjectALife.CarPlough.tick(s,now,speed,heading) end
    if ProjectALife.CarSignals then ProjectALife.CarSignals.tick(s,now,speed) end
    if s.pursuit and ProjectALife.DrivingPursuit then ProjectALife.DrivingPursuit.tick(s,now) end
    if ProjectALife.CarDamage then ProjectALife.CarDamage.observe(s,now) end
    local pursuitWaiting = ProjectALife.DrivingPursuit and ProjectALife.DrivingPursuit.waiting(s)
    if ProjectALife.DrivingBlockade and not attack and not pursuitWaiting then ProjectALife.DrivingBlockade.tick(s,now,speed) end
    if not s.braking and attack then
        local hold
        targetHeading,navigationSpeed,hold=ProjectALife.CarAttack.steer(s,heading,speed,now)
        finalPoint,routeRemaining=false,nil
        s.obstacleSince=hold and (s.obstacleSince or now) or nil
        s.lastProgressAt=now
    elseif not s.braking and (s.route or s.straightGoal) then
        targetHeading,routeRemaining,finalPoint,navigationSpeed=ProjectALife.DrivingNavigation.update(s,heading,speed,now)
        if not s.route and finalPoint and routeRemaining<0.1 then
            s.braking=true s.stopReason="Destination reached; route queue completed."
        end
        pursuitWaiting = ProjectALife.DrivingPursuit and ProjectALife.DrivingPursuit.waiting(s)
        if s.route and #s.route==0 and not s.appendPending and not pursuitWaiting then
            s.braking=true s.stopReason=s.stopReason or "Destination reached; route queue completed."
        end
        local waiting=ProjectALife.DrivingNavigation.waitingForTerrain(s,navigationSpeed)
        if waiting~=s.terrainWaiting then
            ProjectALife.DrivingLog.add(waiting and "Waiting for terrain to load; no time limit. Crew and route retained."
                or "Terrain wait ended; checking the route again.")
            s.obstacleSince=nil
        end
        Demo.waitClock(s,now,waiting)
        if navigationSpeed<0.05 then
            s.obstacleSince=s.obstacleSince or now
            s.lastProgressAt=now
        else s.obstacleSince=nil end
    elseif not s.braking and now>=(s.nextTerrainCheck or 0) then
        s.nextTerrainCheck=now+100
        s.obstacle=Route.scan(v,heading,speed,nil,speed*0.35+speed*speed/5+1)
        s.obstacleSince=s.obstacle and (s.obstacleSince or now) or nil
    end
    if pursuitWaiting then s.lastProgressAt,s.obstacleSince,s.blockade=now,nil,nil end
    if s.cars2 and ProjectALife.Cars2Drive then ProjectALife.Cars2Drive.runOver(s,now) end
    if s.obstacleSince and s.obstacle and s.obstacle.reason=="zombie" and now-s.obstacleSince>20000 then
        Route.zombiePassUntil=now+30000
        ProjectALife.DrivingLog.add("Car "..tostring(v:getId())..": a zombie has blocked the road for 20 s; ignoring zombies for 30 s.")
    end
    s.progressX, s.progressY = s.progressX or s.x, s.progressY or s.y
    if (v:getX()-s.progressX)^2+(v:getY()-s.progressY)^2 > 0.0625 then
        s.progressX, s.progressY, s.lastProgressAt = v:getX(),v:getY(),now
        if s.recoveries and (v:getX()-s.recoverX)^2+(v:getY()-s.recoverY)^2>144 then
            s.recoveries,s.recoverX,s.recoverY=nil,nil,nil
        end
    end
    s.lastProgressAt = s.lastProgressAt or now
    if not attack and not s.obstacleSince and now-s.lastProgressAt > (ProjectALife.Cars5 and ProjectALife.Cars5.noProgressMs(10000) or 10000) then
        local n=s.navigation
        if n and (s.route or s.straightGoal) then
            s.lastProgressAt=now
            if ProjectALife.Cars5 then ProjectALife.Cars5.metrics.noProgress=ProjectALife.Cars5.metrics.noProgress+1 end
            ProjectALife.DrivingNavigation.report(s,"No progress for 10 seconds; checking space to back up and replan.")
            Client.logStall(s)
            s.recoverX,s.recoverY=s.recoverX or v:getX(),s.recoverY or v:getY()
            ProjectALife.DrivingScripted.recovered(s,s.scripted and "scripted" or "wheels")
        else
            s.braking,s.stalled=true,true s.stopReason=s.stopReason or "No navigation job is available; parked with route retained."
        end
    end
    s.yawSampleAt,s.yawSampleHeading=s.yawSampleAt or s.last,s.yawSampleHeading or s.heading
    if now-s.yawSampleAt>=40 then
        local measured=Demo.wrap(heading-s.yawSampleHeading)/((now-s.yawSampleAt)/1000)
        s.measuredYaw=(s.measuredYaw or measured)*0.35+measured*0.65
        s.yawSampleAt,s.yawSampleHeading=now,heading
    end
    local yawRate=s.measuredYaw or 0
    s.heading, s.last = heading, now
    Client.engineSound(s, speed, dt)
    if s.braking and speed < 0.05 and math.abs(yawRate) < 0.05 then
        s.finishReason = s.stopReason or s.stalled and "Car remained stalled; demo stopped and NPC released."
            or string.format("Demo stopped after %.1f tiles; NPC back outside the car.", distance)
        if s.manual and not s.exitRequested then Client.park(s,now)
        else Client.exitBegin(s, now) end
        return
    end
    local braking = s.braking or s.obstacleSince ~= nil or frameHold or pursuitWaiting
    local target=targetHeading or (s.startHeading+(s.direction~=0 and elapsed>=3000 and s.direction*math.pi/6 or 0))
    local desired=s.cruiseSpeed
    if navigationSpeed then desired=math.min(desired,navigationSpeed) end
    if s.damageCap then desired=math.min(desired,s.damageCap) end
    if s.ramCap then desired=math.min(desired,s.ramCap) end
    if s.cars6Cap then desired=math.min(desired,s.cars6Cap) end
    if s.cars9Cap then desired=math.min(desired,s.cars9Cap) end
    local unstuck=ProjectALife.CarPlough and ProjectALife.CarPlough.steer(s,now,speed,heading,not braking and desired or 0)
    if unstuck then target,desired,braking=unstuck.target,unstuck.speed,false end
    if ProjectALife.CarsObstacle and ProjectALife.CarsObstacle.ahead(s,now,speed,heading,target,desired) then desired,braking=0,true end
    local ax,ay,alpha=ProjectALife.DrivingControl.step(s,heading,target,yawRate,vx,vy,desired,
        routeRemaining or remaining,finalPoint or s.direction==0,braking,math.min(dt,0.1))
    if s.scripted and not attack then ProjectALife.DrivingScripted.step(s,heading,ax,ay,alpha,math.min(dt,0.1))
    else ProjectALife.DrivingControl.apply(s,heading,ax,ay,alpha,Client.impulse) end
    if now - (s.logged or 0) > 1000 then
        s.logged = now
        ProjectALife.DrivingLog.add(string.format("t=%.1f speed=%.2fkm/h target=%.2fkm/h distance=%.2f heading=%.1f error=%.1f yaw=%.3f targetYaw=%.3f torque=%.0f phase=%s",
            elapsed/1000,speed*3.6,(s.targetSpeed or 0)*3.6,distance,heading*180/math.pi,
            (s.headingError or 0)*180/math.pi,yawRate,s.targetYawRate or 0,s.turnTorque or 0,
            s.braking and "brake" or s.obstacleSince and "waiting" or s.detourPoints and "path" or "driving"))
        if s.navigation then
            local n=s.navigation
            local search=n.search
            ProjectALife.DrivingLog.add(string.format("Navigation: %s nodes=%s path=%s/%s remaining=%.1f waypoint=%s clearance=%.2f blocker=%s search=%s age=%.1fs goalLoaded=%s surfaceMode=%s queued=%d consumed=%d speedReason=%s driveMode=%s modeReason=%s",
                tostring(s.navigationStatus),tostring(search and search.expanded or s.plannedNodes or 0),
                tostring(n.path and n.index or 0),tostring(n.path and #n.path or 0),n.remaining or 0,
                tostring(s.waypoint),n.clearDistance or -1,tostring(s.obstacle and s.obstacle.reason or "none"),
                search and ((search.basePath and "extend:" or "replace:")..tostring(search.goalIndex)) or "idle",
                search and (now-search.started)/1000 or 0,search and tostring(search.goalLoaded) or "n/a",
                search and (search.roadOnly and "paved" or "mixed") or n.roadMode or "unknown",s.route and #s.route or 0,s.completed or 0,
                tostring(s.speedReason or "selected speed"),tostring(s.driveMode),tostring(s.driveModeReason)))
            ProjectALife.DrivingLog.add(ProjectALife.DrivingLog.motion(s))
        end
    end
end

function Client.spawnTest()
    if isClient() then Client.send("spawnTest",{}) return end
    local ok,reason=pcall(ProjectALife.DrivingDemoServer.spawnTest,getSpecificPlayer(0))
    Client.message(ok and reason or ("Test spawn failed: " .. tostring(reason)))
end

function Client.testTick()
    local info=Client.testNpc
    if not info then return end
    info.waitAt=info.waitAt or getTimestampMs()
    local npc=Demo.findNpc(info.uid,info.generation)
    if npc then
        npc:getModData().ProjectALifeDrivingTest=true
        Client.testAnchor=Client.testAnchor or {uid=info.uid,generation=info.generation,vehicleId=info.vehicleId,radius=10}
        if Client.active then return end
        local panel=ProjectALife.DrivingPanel
        if panel and not Client.active then
            if not panel.selectVehicle then
                if panel.window then panel.refreshSelection() end
                panel.uid,panel.generation=info.uid,info.generation
            end
        end
        Client.testNpc=nil
        Client.message("Test trooper ready. Select its car dot, then use Edit NPC attachments to choose it.")
    elseif getTimestampMs()-info.waitAt>15000 then
        Client.testNpc=nil
        Client.message("Test trooper has not loaded on this client yet. Use Edit NPC attachments when it appears.")
    end
end

function Client.tickOne()
    Client.testTick()
    if not Client.active then
        local ok,err=pcall(Client.leashTick)
        if not ok then Client.cancelLeash() Client.message("Trooper return failed: "..tostring(err)) end
    end
    if not Client.active then return end
    local ok, err = pcall(Client.drive, Client.active)
    if not ok then Client.finish("Demo error: " .. tostring(err), true) end
end
