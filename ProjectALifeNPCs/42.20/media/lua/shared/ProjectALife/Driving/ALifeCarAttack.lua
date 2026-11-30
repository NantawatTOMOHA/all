ProjectALife = ProjectALife or {}
local A = { tooltip = "Attack mode starts automatically when a seated NPC passenger engages a player through normal hostility or retaliation. Requires an NPC driver and at least one hostile or retaliating passenger; player-occupied cars cannot auto-attack. Armed engaging passengers can fire. Switching mode resumes the saved route; STOP keeps the car parked." }
A.turn = { reverseMs = 3200, reverseTiles = 8, forwardMs = 3000, faceAngle = 0.85, reverseSpeed = 3.3, forwardSpeed = 3.3, angle = 1.1 }
ProjectALife.CarAttack = A

function A.active(s)
    return type(s) == "table" and type(s.pursuit) == "table" and s.pursuit.attack == true and s.pursuit.over ~= true
end

function A.retained(s)
    if type(s) ~= "table" then return false end
    if s.retainCrew == true then return true end
    local car = s.vehicle
    if car == nil or type(car.getModData) ~= "function" then return false end
    local data = car:getModData()
    return type(data) == "table" and data.ProjectALifeRetainCrew == true
end

function A.crew(owner, car)
    if not owner or not car then return end
    local binding = owner.bindings and owner.bindings[car:getId()]
    local session = owner.sessions and owner.sessions[car:getId()]
    local registry, fleet = ProjectALife.ActorRegistry, ProjectALife.DrivingFleet
    if not binding or not session or not registry or not fleet then return end
    if session.phase ~= "seated" and session.phase ~= "driving" then return end
    if session.exitAt or session.exitRequested or session.detaching or session.joining or session.joinPending
            or session.drivePending or session.parkPending or session.bail then return end
    local driver, passengers, seats, crew = false, 0, {}, {}
    for _, spec in ipairs(binding.crew or {}) do
        local npc = ProjectALife.DrivingDemo.findNpc(spec.uid, spec.generation)
        local actor = registry.read(spec.uid)
        -- A dead passenger is skipped, not a reason to stand the whole crew down.
        local fallen = spec.seat ~= 0 and (spec.deathGeneration or npc and npc:isDead())
        if not fallen then
            if not npc or npc:isDead() or spec.deathGeneration or not fleet.occupant(car, spec, npc)
                    or not actor or actor.generation ~= spec.generation then return end
            seats[spec.seat] = npc
            crew[#crew + 1] = { spec = spec, actor = actor, shell = npc }
            if spec.seat == 0 then driver = true else passengers = passengers + 1 end
        end
    end
    for seat = 0, car:getMaxPassengers() - 1 do
        local occupant = car:getCharacter(seat)
        if occupant and occupant ~= seats[seat] and not occupant:isDead() then return end
    end
    if driver and passengers > 0 then return crew end
end

function A.opposes(actor, player)
    if not actor or not player then return false end
    local relations, policy = ProjectALife.Relations, ProjectALife.TargetPolicy
    return relations and relations.hostileToPlayer and relations.hostileToPlayer(actor, player) == true
        or policy and policy.retaliates and policy.retaliates(actor, player) == true or false
end

function A.eligible(owner, car, player)
    local crew = A.crew(owner, car)
    for _, row in ipairs(crew or {}) do
        if row.spec.seat ~= 0 and A.opposes(row.actor, player) then return true end
    end
    return false
end

function A.armed(shell)
    local weapons = ProjectALife.Weapons
    local weapon = weapons and weapons.current(shell) or shell:getPrimaryHandItem()
    return weapon ~= nil and weapon:isRanged() == true
end

function A.available(owner, car, player)
    if isClient() then
        local mp = ProjectALife.DrivingMultiplayer
        local id = car and car:getId()
        local remote = id and mp and mp.remote[id]
        local binding = id and owner.bindings[id]
        local state = remote or binding
        return state ~= nil and state.attackEligible == true and mp.receivedAt ~= nil
            and getTimestampMs() - mp.receivedAt < 2000
    end
    return A.eligible(owner, car, player)
end

function A.ignores(car, object)
    local owner = isServer() and ProjectALife.DrivingDemoServer or ProjectALife.DrivingDemoClient
    local s = owner and owner.sessions[car:getId()]
    local p = s and s.pursuit
    if not p or not p.attack or p.over or s.braking or s.stopRequested or s.exitRequested or s.bail then return false end
    if p.remote and getTimestampMs() - (p.receivedAt or 0) > 2000 then return false end
    local target = p.attackTarget
    return target ~= nil and (object == target or object == target:getVehicle())
end

function A.receive(s, command, args)
    if args.trip ~= (s.trip or 0) then return end
    local C = ProjectALife.DrivingDemoClient
    if command == "attackDismount" or command == "attackStart" then
        if not ProjectALife.DrivingRoute.finite(args.serial) or args.serial <= (s.attackSerial or 0)
                or s.stopRequested then return end
        s.attackSerial = args.serial
    end
    if command == "attackStart" then
        if args.automatic == true and not s.exitRequested and not s.drivePending
                and ProjectALife.DrivingCarMode.get(s.vehicle:getId()) ~= "player"
                and not (C.modeRequests and C.modeRequests[s.vehicle:getId()]) then
            C.carModes[s.vehicle:getId()] = "attack"
        end
        if ProjectALife.DrivingCarMode.get(s.vehicle:getId()) ~= "attack" or s.phase ~= "seated"
                or s.stopRequested or s.exitRequested or s.drivePending then return end
        C.startDrive(s.vehicle:getId(), nil, args.speedKmh, true)
    elseif command == "attackUpdate" then
        A.applyUpdate(s, args)
    elseif command == "attackEnded" then
        if not ProjectALife.DrivingRoute.finite(args.serial) or args.serial <= (s.attackSerial or 0) then return end
        if not A.restoreContinuation(s, args) then return end
        A.finish(s, args.resume == true, getTimestampMs())
        s.attackSerial = args.serial or s.attackSerial
    elseif command == "attackDismount" then
        if not A.restoreContinuation(s, args) then return end
        if s.phase == "driving" or s.phase == "seated" or s.phase == "readywait" then
            ProjectALife.DrivingBlockade.dismount(s, args.reason, "attack", getTimestampMs())
            s.exitRequested = true
            s.braking = true
            if s.phase == "seated" then C.getOut(s.vehicle:getId()) end
        end
    end
end

function A.begin(s, now)
    if not s.pursuit or not s.pursuit.attack then
        s.pursuit = { attack = true, over = false, startedAt = now }
        s.scripted, s.scriptVx, s.scriptVy, s.scriptYaw = nil, nil, nil, nil
        s.stallAt, s.stallX, s.stallY = nil, nil, nil
        local brakes = ProjectALife.DrivingBrakeRelease
        if brakes and brakes.authority and brakes.authority(s.vehicle)
                and type(s.vehicle.setPhysicsActive) == "function" then s.vehicle:setPhysicsActive(true) end
        s.navigation, s.detourPoints, s.straightGoal = nil, nil, nil
        s.obstacle, s.obstacleSince, s.pathCurvature = nil, nil, nil
        s.reversing, s.plannedReverse, s.blockade = nil, nil, nil
        s.ram, s.ramCap = nil, nil
        s.ploughUnstuck, s.cars9, s.cars9Pull, s.cars9Cap = nil, nil, nil, nil
        s.cars6, s.cars6Cap, s.cars4Hit, s.cars4HitSince = nil, nil, nil, nil
        if s.cars2 then s.cars2.hornOn = false end
    end
    return s.pursuit
end

function A.restoreContinuation(s, args)
    if args.transferId == nil then return true end
    local R = ProjectALife.DrivingRoute
    if not R.finite(args.transferId) or args.transferId <= 0 or args.transferId < (s.attackTransferId or 0) then return false end
    if args.transferId == s.attackTransferId then return true end
    local route = R.transfer(args.continuation)
    if not route then return false end
    if s.pursuit and not s.pursuit.attack then s.pursuit = nil end
    s.route, s.waypoint, s.completed, s.pursuitRoute = route, 1, 0, nil
    s.attackTransferId, s.attackTakeoverTrip = args.transferId, s.trip or 0
    return true
end

function A.applyUpdate(s, args)
    local R = ProjectALife.DrivingRoute
    if args.token ~= s.token or args.trip ~= (s.trip or 0) or args.vehicleId ~= s.vehicle:getId()
            or s.stopRequested or s.braking or s.exitRequested or s.bail
            or not R.finite(args.serial) or args.serial <= (s.attackSerial or 0)
            or not R.finite(args.x) or not R.finite(args.y) then return false end
    if not A.restoreContinuation(s, args) then return false end
    local now = getTimestampMs()
    local p = A.begin(s, now)
    s.attackSerial, s.attackTakeoverTrip = args.serial, s.trip or 0
    p.remote, p.receivedAt = true, now
    p.point = { x = args.x, y = args.y, seen = args.seen == true }
    local players = getOnlinePlayers()
    p.attackTarget = nil
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if player:getOnlineID() == args.targetId then p.attackTarget = player break end
    end
    return true
end

function A.finish(s, resume, now)
    if s.pursuit and s.pursuit.attack then s.pursuit = nil end
    s.attackDrive = nil
    s.navigation, s.detourPoints, s.pathCurvature = nil, nil, nil
    s.reversing, s.plannedReverse, s.obstacle, s.obstacleSince = nil, nil, nil, nil
    s.turnIntegral, s.speedIntegral, s.blockade = nil, nil, nil
    s.lastProgressAt, s.progressX, s.progressY = now, s.vehicle:getX(), s.vehicle:getY()
    s.x, s.y = s.progressX, s.progressY
    if resume and s.route and #s.route > 0 and not s.stopRequested and not s.exitRequested then
        s.braking, s.resumeIntent = nil, true
        local R = ProjectALife.DrivingRoute
        s.routeLength = R.length(s.route, s.x, s.y)
        s.stopReason = nil
        s.navigationStatus = "Threat cleared; resuming saved route."
    else
        s.braking, s.resumeIntent = true, false
        s.stopReason = "Attack ended; car stopping."
    end
end

function A.steer(s, heading, speed, now)
    local p, v = s.pursuit, s.vehicle
    local point = p and p.point
    local D, R = ProjectALife.DrivingDemo, ProjectALife.DrivingRoute
    if s.stopRequested or s.braking or s.exitRequested or s.bail then
        if p then p.turnaround = nil end
        s.speedReason = "Attack: stopping"
        return heading, 0, true
    end
    if not point or p.remote and now - (p.receivedAt or 0) > 1500 then
        if p then p.turnaround = nil end
        s.speedReason = "Waiting for attack target"
        return heading, 0, true
    end
    local x, y = point.x, point.y
    local target = p.attackTarget
    if point.seen and target and not target:isDead() then x, y = target:getX(), target:getY() end
    local dx, dy = x - v:getX(), y - v:getY()
    local gap = math.sqrt(dx * dx + dy * dy)
    local bearing = gap > 0.1 and math.atan2(dy, dx) or heading
    local error = D.wrap(bearing - heading)
    local maneuver = p.turnaround
    if maneuver and (math.abs(error) <= A.turn.faceAngle or target and maneuver.target and maneuver.target ~= target) then
        p.turnaround, maneuver = nil, nil
    end
    if not maneuver and math.abs(error) > 2.1 and gap < 18 then
        local side = math.sin(error) < 0 and -1 or 1
        if math.abs(math.sin(error)) < 0.05 then side = v:getId() % 2 == 0 and -1 or 1 end
        maneuver = { phase = "reverse", side = side, target = target }
        p.turnaround = maneuver
    end
    if maneuver and not maneuver.target then maneuver.target = target end
    if maneuver and maneuver.phase == "reverse" and maneuver.startedAt
            and (now - maneuver.startedAt >= A.turn.reverseMs
                or (v:getX() - maneuver.x)^2 + (v:getY() - maneuver.y)^2 >= A.turn.reverseTiles^2) then
        maneuver.phase, maneuver.startedAt = "forward", nil
    elseif maneuver and maneuver.phase == "forward" and maneuver.startedAt
            and now - maneuver.startedAt >= A.turn.forwardMs then
        maneuver.phase, maneuver.startedAt = "reverse", nil
    end
    local reverse = maneuver ~= nil and maneuver.phase == "reverse"
    local change = reverse ~= (s.reversing == true)
    if change and speed > 0.4 then
        s.navigationStatus = "Chasing player: braking before turning"
        s.speedReason = "Attack: changing direction"
        return heading, 0, true
    end
    s.reversing, s.plannedReverse = reverse, reverse
    if maneuver and not maneuver.startedAt then
        maneuver.startedAt, maneuver.x, maneuver.y = now, v:getX(), v:getY()
        s.turnIntegral, s.speedIntegral = nil, nil
    end
    local aim = maneuver and D.wrap(heading + maneuver.side * A.turn.angle) or bearing
    local turn = D.wrap(aim - heading)
    s.pathCurvature = maneuver and (reverse and -1 or 1) * 2 * math.sin(turn) / 6 or nil
    local cruise = math.min(s.cruiseSpeed or 60 / 3.6,
        reverse and A.turn.reverseSpeed or maneuver and A.turn.forwardSpeed or 60 / 3.6)
    if not maneuver then cruise = math.max(2.5, cruise * math.max(0.2, 1 - math.abs(turn) / 2)) end
    local direction = reverse and D.wrap(heading + math.pi) or heading
    local reach = math.max(4, speed * 0.4 + speed * speed / 5)
    local blocker = R.scan(v, direction, speed, nil, reach)
    s.obstacle = blocker
    s.terrainWaiting = blocker and blocker.reason == "unloaded road" or false
    if blocker then
        local clear = math.max(0, (tonumber(blocker.distance) or 0) - 1.5)
        cruise = math.min(cruise, math.sqrt(4 * clear))
    end
    if not point.seen and gap < 3 then cruise = 0 end
    s.navigationStatus = reverse and "Chasing player: reversing to turn"
        or maneuver and "Chasing player: turning front toward target" or "Chasing player directly"
    s.speedReason = blocker and "Attack: " .. blocker.reason or "Attack: intercept player"
    return aim, cruise, cruise < 0.05
end

return A
