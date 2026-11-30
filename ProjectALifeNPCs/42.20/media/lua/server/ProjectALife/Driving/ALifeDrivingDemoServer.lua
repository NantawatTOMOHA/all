require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingProbe"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingEngine"
require "ProjectALife/Driving/ALifeDrivingRoute"

local Demo = ProjectALife.DrivingDemo
local Probe = ProjectALife.DrivingProbe
local Entry = ProjectALife.DrivingEntry
local Crew, Engine, Route = ProjectALife.DrivingCrew, ProjectALife.DrivingEngine, ProjectALife.DrivingRoute
local Server = { serial = 0, last = setmetatable({}, { __mode = "k" }),sessions={},bindings={},requests=setmetatable({},{__mode="k"}) }
ProjectALife.DrivingDemoServer = Server

function Server.send(player, command, args)
    if args.vehicleId then ProjectALife.DrivingFleet.checkVehicle(Server,args.vehicleId,getVehicleById(args.vehicleId)) end
    local binding=args.vehicleId and Server.bindings[args.vehicleId]
    if binding then
        ProjectALife.DrivingFleet.rememberVehicle(binding,getVehicleById(args.vehicleId))
        args.vehicleIdentity=binding.vehicleIdentity
    elseif args.vehicleId then
        args.vehicleIdentity=ProjectALife.DrivingFleet.vehicleIdentity(getVehicleById(args.vehicleId))
    end
    if Server.active and Server.active.manual and args.token==Server.active.token then args.trip=Server.active.trip or 0 end
    local request=Server.requests[player] and Server.requests[player][args.vehicleId]
    if request and args.request==request.id then request.command,request.args=command,args end
    sendServerCommand(player, "ALifeDrivingDemo", command, args)
end

function Server.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Server.sweepPlayers()
    if not Server.coreOn("core_drive_player_sweep") then return end
    local now = getTimestampMs()
    if now < (Server.sweepAt or 0) then return end
    Server.sweepAt = now + 60000
    if type(isServer) ~= "function" or isServer() ~= true or type(getOnlinePlayers) ~= "function" then return end
    local list = getOnlinePlayers()
    if list == nil then return end
    local live = {}
    for index = 0, list:size() - 1 do live[list:get(index)] = true end
    for _, name in ipairs({ "last", "requests", "testNpcs" }) do
        local rows = Server[name]
        if type(rows) == "table" then
            local gone = {}
            for player in pairs(rows) do
                if not live[player] then gone[#gone + 1] = player end
            end
            for _, player in ipairs(gone) do rows[player] = nil end
        end
    end
    local preset = ProjectALife.DrivingPresetServer
    if preset ~= nil and type(preset.sweepPlayers) == "function" then preset.sweepPlayers(live) end
end

function Server.releaseAuthority(s)
    if s.authorityReleased or not s.authorityGranted then return end
    local driver=s.vehicle:getDriver()
    if driver and driver~=s.npc then
        s.authorityReleased=true
        ProjectALife.DrivingLog.add("Player/other driver took over; keeping its native vehicle authority.")
        return
    end
    s.vehicle:authorizationServerOnSeat(s.player,false)
    s.authorityReleased=true
end

function Server.finish(reason)
    local s = Server.active
    if not s then return end
    if s.manual then Server.sessions[s.vehicle:getId()]=nil end
    Server.active = nil
    Demo.release(s)
    ProjectALife.DrivingPassengers.cancelSession(Server,s)
    ProjectALife.DrivingDetach.cleanup(s,Server)
    if ProjectALife.VehicleArrivals then ProjectALife.VehicleArrivals.finished(Server,s) end
    local ok, err = pcall(Server.releaseAuthority,s)
    if not ok then print("[ALifeDrivingDemo] authority cleanup: " .. tostring(err)) end
    pcall(Server.send, s.player, "finish", { token = s.token, reason = reason,trip=s.manual and (s.trip or 0) or nil })
    print("[ALifeDrivingDemo] finished " .. reason)
end

function Server.start(player, args)
    if Server.active then return "A demo is already running. Use Stop first." end
    local options, invalid = Demo.options(args)
    if not options then return invalid end
    local now = getTimestampMs()
    if not args.manual and Server.last[player] and now - Server.last[player] < 2000 then return "Wait two seconds before trying again." end
    Server.last[player] = now
    local npc = Demo.findNpc(args.uid, args.generation)
    local vehicle = type(args.vehicleId) == "number" and getVehicleById(args.vehicleId) or nil
    local reason = Demo.preflight(player, npc, vehicle,args.manual)
    if reason then return reason end
    if options.route then
        options.routeLength, reason = Route.length(options.route, vehicle:getX(), vehicle:getY())
        if reason then return reason end
        options.timeout=Route.timeBudget(options.routeLength,options.speedKmh)
    end
    Server.serial = Server.serial + 1
    local s = { player = player, npc = npc, vehicle = vehicle, uid = args.uid, generation = args.generation,
        token = tostring(now) .. ":" .. Server.serial, started = now, heartbeat = now,
        direction = options.direction, distance = options.distance, timeout = options.timeout, speedKmh = options.speedKmh,
        route=options.route, routeLength=options.routeLength,boardingDepart=args.boardingDepart==true,modeToken=args.modeToken,
        x = vehicle:getX(), y = vehicle:getY(),manual=args.manual==true,trip=0 }
    Server.active = s
    if s.manual then s.tuning=ProjectALife.DrivingTuning.copy(Server.tunings[vehicle:getId()]) end
    if s.manual then Server.sessions[vehicle:getId()]=s end
    local specs,left=args.riders,0
    if not specs then specs,left=Crew.choose(npc, vehicle, player, options.includeTeam) end
    Crew.attach(s, specs)
    Entry.init(s)
    if s.manual and ProjectALife.DrivingMultiplayer.enabled() then
        ProjectALife.DrivingPassengers.begin(Server,vehicle,s,"board")
    end
    Demo.hold(s)
    Server.send(player, "begin", { token = s.token, uid = s.uid, generation = s.generation,
        vehicleId = vehicle:getId(), direction = s.direction, distance = s.distance, speedKmh = s.speedKmh,
        route=s.route, riders=specs, leftBehind=left,manual=s.manual,boardOnly=s.manual,request=args.request,tuning=s.tuning,
        boardingDepart=s.boardingDepart,boardingRoute=s.boardingDepart and s.route or nil,modeToken=s.modeToken,distributedCrew=s.distributedCrew==true })
    print("[ALifeDrivingDemo] approaching " .. s.uid .. " vehicle=" .. vehicle:getId())
end

function Server.engineReady(s)
    if not s.vehicle:isEngineRunning() then return end
    s.phase, s.entryComplete, s.driveAt = "driving", true, getTimestampMs()
    Crew.phase(s, "driving")
    Server.send(s.player, "ready", {token=s.token})
end

function Server.entry(s, command, args)
    local v = s.vehicle
    if s.distributedCrew and command=="exit" and (s.phase=="driving" or s.phase=="seated" or s.phase=="starting" or s.phase=="boarding" or s.phase=="crewexit") then
        return ProjectALife.DrivingDistributed.serverExit(s,args)
    end
    if command == "board" and s.phase == "approach" then
        local reason = Demo.preflight(s.player, s.npc, v,s.manual)
        if reason then return reason end
        local serverNear=Entry.near(s, Entry.point(v), Entry.serverBoardReach) and Crew.near(s)
        local confirmed=args and Entry.confirm(s,args.arrivals,s.player)
        if not serverNear and not confirmed then
            s.boardPendingAt = s.boardPendingAt or getTimestampMs()
            return
        end
        if confirmed and not serverNear then
            local detail="Accepted owner-confirmed door arrival: " .. ProjectALife.DrivingLog.safeSnapshot(s)
            ProjectALife.DrivingLog.add(detail)
            Server.send(s.player,"log",{text=detail})
        end
        s.boardPendingAt = nil
        Demo.seat(s)
        s.phase = "boarding"
        s.authorityGranted=true
        v:authorizationServerOnSeat(s.player, false)
        v:authorizationServerOnSeat(s.player, true)
        if v:getNetPlayerId()~=s.player:getOnlineID() then return "Vehicle physics ownership could not be granted to this host." end
        Server.send(s.player, "boarded", { token = s.token })
    elseif command == "ready" and s.phase == "boarding" then
        if v:getDriver() ~= s.npc then return "NPC driver attachment lost." end
        local invalid = Crew.valid(s,s.player,true)
        if invalid then return invalid end
        local engineError = Engine.start(s)
        if engineError then return engineError end
        s.phase, s.engineAt = "starting", getTimestampMs()
        Server.engineReady(s)
    elseif command == "exit" and (s.phase == "driving" or s.phase == "boarding" or s.phase == "starting" or s.phase=="seated") then
        local position=args and args.vehiclePosition
        if position and not Entry.vehicleMatches(v,position) or Demo.speed(v)>0.15 then
            s.exitPendingAt=s.exitPendingAt or getTimestampMs()
            s.exitPendingArgs=args
            return
        end
        s.exitPendingAt=nil
        if s.phase ~= "driving" then Engine.cancel(s) end
        s.entryComplete = true
        Demo.release(s)
        Server.releaseAuthority(s)
        Engine.shutDown(s)
        s.phase, s.exitAt = "parking", getTimestampMs()
        Crew.phase(s,"parking")
        Demo.hold(s)
        Server.send(s.player, "exited", { token = s.token })
    elseif command == "away" and s.phase == "parking" then
        s.phase = "walkaway"
        Crew.phase(s,"walkaway")
        Server.send(s.player, "away", { token = s.token })
    end
end

function Server.spawnTest(player)
    if not Probe.admin(player) or not Demo.enabled() or not Demo.solo() then return "Test spawning needs an enabled solo admin lab." end
    Server.testNpcs=Server.testNpcs or {}
    local previous=Server.testNpcs[player]
    if previous and previous.pending then return "Test trooper spawn is still pending." end
    local existing=previous and Demo.findNpc(previous.uid,previous.generation)
    local car=Probe.nearest(getCell():getVehicles(),player,false)
    local function deliver(npc)
        local data=npc:getModData()
        data.ProjectALifeDrivingTest=true
        local result={uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,
            vehicleId=car and car:getId() or nil,leashRadius=10}
        Server.testNpcs[player]=result
        if isServer() then Server.send(player,"testNpc",result)
        else ProjectALife.DrivingDemoClient.testNpc=result end
    end
    if existing and not existing:isDead() then deliver(existing) return "Selected the existing stationary test trooper." end
    require "ProjectALife/Admin/ALifeDebugService"
    local service=ProjectALife.DebugService
    local x,y=player:getX()+3,player:getY()
    if car and Demo.distance(player,car)<12 then
        local door=Entry.point(car)
        if door then
            local dx,dy=door.x-car:getX(),door.y-car:getY()
            local len=math.sqrt(dx*dx+dy*dy)
            if len>0.1 then x,y=door.x+dx/len*2,door.y+dy/len*2 end
        end
    end
    local point
    for radius=0,4 do
        for i=0,7 do
            local px,py=x+math.cos(i*math.pi/4)*radius,y+math.sin(i*math.pi/4)*radius
            local square=getCell():getGridSquare(math.floor(px),math.floor(py),math.floor(player:getZ()))
            if square and square:isFree(false) then point={x=px,y=py} break end
        end
        if point then break end
    end
    if not point then return "No clear spawn spot within four tiles. Move to an open area." end
    x,y=point.x,point.y
    Server.serial=Server.serial+1
    local id="driving-test:" .. tostring(getTimestampMs()) .. ":" .. Server.serial
    local ok,reason=service.spawnEncounter(player,{requestId=id,profileId="k93_ksp_post_02",count=1,mode="guard",
        x=x,y=y,z=player:getZ(),slots={{x=x,y=y,z=player:getZ()}},distance=0,radius=6,playerKeepOut=0,
        stationary=true,leashRadius=10,invulnerable=true,playerStance="friendly",supportPolicy="disabled",persistent=false,
        arrival="foot",spawnDelayMs=0,adminPick=true,
        moduleOverrides={idleLife="off",search="off",patrolRest="off",radioman="off"}},true)
    if not ok then return "Test spawn refused: " .. tostring(reason) end
    Server.testNpcs[player]={pending=true,id=id,started=getTimestampMs()}
    local function completed(result)
        if not Server.testNpcs[player] or Server.testNpcs[player].id~=id then return end
        local uid=result.actorUids and result.actorUids[1]
        local binding=uid and ProjectALife.Watchdog and ProjectALife.Watchdog.bindings[uid]
        if result.ok and binding and binding.shell then deliver(binding.shell)
        else
            Server.testNpcs[player]=nil
            local text="Test trooper spawn failed: " .. tostring(result.reason or "NPC binding unavailable")
            ProjectALife.DrivingLog.add(text)
            if isServer() then Server.send(player,"message",{reason=text}) else ProjectALife.DrivingDemoClient.message(text) end
        end
    end
    Server.testNpcs[player].completed=completed
    local watching,why=service.watchGroup(id,completed)
    ProjectALife.DrivingLog.add(string.format("Spawn request %s at %.1f,%.1f: %s",id,x,y,tostring(why or watching)))
    return "Spawning one stationary test trooper beside you."
end

function Server.spawnTick()
    local now=getTimestampMs()
    if now<(Server.spawnPollAt or 0) then return end
    Server.spawnPollAt=now+500
    for player,pending in pairs(Server.testNpcs or {}) do
        if pending.pending then
            local service=ProjectALife.DebugService
            local status=service and service.groupStatus and service.groupStatus(pending.id)
            if status and status.completed then pending.completed(status)
            elseif now-pending.started>60000 then pending.completed({ok=false,reason="A-Life spawn request timed out; retry the button."}) end
        end
    end
end

function Server.append(s,args)
    if not Route.finite(args.serial) or args.serial~=math.floor(args.serial) then return end
    if s.lastAppend and args.serial==s.lastAppend.serial then Server.send(s.player,"routeAppended",s.lastAppend) return end
    if args.serial~=(s.appendSerial or 0)+1 then return end
    s.appendSerial=args.serial
    local response={token=s.token,serial=args.serial}
    local additions,extra
    if not s.route or not Route.progress(s,args.completed) then response.reason="Invalid waypoint progress; route extension rejected."
    else
        additions,extra=Route.append(s,args.points)
        if not additions then response.reason=extra end
    end
    if additions then
        Route.extend(s,additions,extra)
        response.points,response.routeLength,response.timeout=additions,s.routeLength,s.timeout
    end
    s.lastAppend=response
    Server.send(s.player,"routeAppended",response)
end

function Server.commandOne(module, command, player, args)
    if module ~= "ALifeDrivingDemo" or not isServer() or type(args) ~= "table" then return end
    if not Probe.admin(player) and not ProjectALife.DrivingHandoff.sessionCommand(player,args,command) then return end
    if command == "spawnTest" then
        local ok,result=pcall(Server.spawnTest,player)
        Server.send(player,"message",{reason=ok and result or ("Test spawn failed: " .. tostring(result))})
        return
    end
    if command == "start" then
        local ok, reason = pcall(Server.start, player, args)
        if not ok then
            if Server.active and Server.active.player == player then Server.finish("Server could not start the demo.") end
            print("[ALifeDrivingDemo] start error: " .. tostring(reason))
            reason = "Demo start failed. Check the ALifeDrivingDemo log entry."
        end
        if reason then Server.send(player, "message", { reason = reason }) end
        return
    end
    local s = Server.active
    if not s or s.player ~= player or args.token ~= s.token then return end
    if command == "routeProgress" then
        if s.route and not (ProjectALife.DrivingPursuit and ProjectALife.DrivingPursuit.active(s)) then Route.progress(s,args.completed) end
    elseif command == "appendRoute" then
        local ok,err=pcall(Server.append,s,args)
        if not ok then Server.finish("Route extension failed: " .. tostring(err)) end
    elseif command == "heartbeat" then
        if s.manual and ProjectALife.DrivingHandoff.enabled() then return end
        s.heartbeat = getTimestampMs()
        s.resumeIntent=args.resumeIntent~=false
        Demo.waitClock(s,s.heartbeat,args.terrainWaiting==true and s.phase=="driving" and not s.exitAt)
        Server.send(player, "alive", { token = s.token })
    elseif command == "stop" then
        s.resumeAfterHandoff=nil
        s.boardingDepart=nil
        s.stopRequested=true
        s.resumeIntent=false
        Server.send(player, "brake", { token = s.token })
    elseif command == "done" then
        Server.finish("Demo stopped; NPC released.")
    elseif command == "failed" then
        Server.finish("Demo aborted on the client; NPC released.")
    elseif command == "board" or command == "ready" or command == "exit" or command == "away" then
        local ok, err = pcall(Server.entry, s, command, args)
        if not ok or err then Server.finish("Entry/exit stopped: " .. tostring(err)) end
    end
end

function Server.tickOne()
    Server.spawnTick()
    local s = Server.active
    if not s then return end
    local ok, reason = pcall(Server.watch, s)
    if not ok then reason = "Server watchdog failed; demo stopped." end
    if reason then Server.finish(reason) end
end

function Server.watch(s)
    local now = getTimestampMs()
    if not Demo.enabled() then return "Demo disabled." end
    if not Demo.sessionAllowed() then return "Another player joined; enable multiplayer testing for this profile." end
    if now - s.heartbeat > 3000 then return "Client heartbeat lost; demo stopped." end
    local waited=Demo.waitClock(s,now,s.terrainWaiting and s.phase=="driving" and not s.exitAt)
    if not s.manual and now - s.started - waited > s.timeout + Entry.timeout + Entry.exitTimeout then return "Demo time limit reached." end
    if not s.entryComplete and now - s.started > (s.entryTimeout or Entry.timeout) then return "NPC entry timed out." end
    if not s.manual and s.driveAt and not s.exitAt and s.phase~="seated" and now - s.driveAt - waited > s.timeout then return "Driving time limit reached." end
    if s.exitAt and now - s.exitAt > Entry.exitTimeout then return "NPC exit timed out." end
    local driverGone=(s.phase == "boarding" or s.phase == "starting" or s.phase == "driving" or s.phase=="seated")
        and s.vehicle:getDriver() ~= s.npc
    local carried=ProjectALife.DrivingHandoff and ProjectALife.DrivingHandoff.carried(s,s)
    if not s.emptyCrew and (s.npc:isDead() or driverGone and not carried) then
        local detailed,detail=pcall(ProjectALife.DrivingProtection.describe,s)
        ProjectALife.DrivingLog.add(detailed and detail or "Crew loss diagnostic unavailable: "..tostring(detail))
        return s.npc:isDead() and "Driver died; car stopped and crew released."
            or "Driver left its reserved seat; car stopped and crew released."
    end
    local crewError = Crew.valid(s,s.player,s.phase == "boarding" or s.phase == "starting" or s.phase == "driving" or s.phase=="seated")
    if crewError then return crewError end
    if s.phase == "starting" then
        local engineError=Engine.poll(s,now)
        Server.engineReady(s)
        if s.phase == "starting" and (engineError or now-s.engineAt > 10000) then
            engineError=engineError or "Engine failed to start after ignition retries."
            if not s.systemArrival then return engineError end
            Engine.park(s,engineError)
            Server.send(s.player,"engineParked",{token=s.token,reason=engineError})
            ProjectALife.DrivingLog.add(s.stopReason)
        end
    end
    if s.exitPendingAt then
        local refused=Server.entry(s,"exit",s.exitPendingArgs)
        if refused then return refused end
        if s.exitPendingAt and now-s.exitPendingAt>3500 then
            return "Car position/speed did not synchronize with the host; exit cancelled. " .. ProjectALife.DrivingLog.safeSnapshot(s)
        end
    end
    if s.exitAt and s.vehicle:getDriver() and s.vehicle:getDriver()~=s.npc then return "Player took over the car; NPC control released." end
    if s.boardPendingAt then
        if Entry.near(s, Entry.point(s.vehicle), Entry.serverBoardReach) and Crew.near(s) then
            local refused=Server.entry(s, "board")
            if refused then return refused end
        elseif now - s.boardPendingAt > 3500 then
            return "Door arrival could not be confirmed. " .. ProjectALife.DrivingLog.safeSnapshot(s)
        end
    end
    if not (s.pursuit and s.pursuit.attack and not s.pursuit.over)
            and (s.vehicle:getX() - s.x) ^ 2 + (s.vehicle:getY() - s.y) ^ 2 > Demo.travelLimit(s) ^ 2 then
        return "Demo distance limit reached."
    end
    if not Probe.admin(s.player) and not ProjectALife.DrivingHandoff.assigned(s,s.player) then return "Admin session ended." end
end
