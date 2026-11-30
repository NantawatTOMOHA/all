require "ProjectALife/Driving/ALifeCarAttack"
require "ProjectALife/Driving/ALifeCarActionServer"
require "ProjectALife/Driving/ALifeCarAttackEngagement"
require "ProjectALife/Driving/ALifeCarHullGuard"

local A = ProjectALife.CarAttack
local S = ProjectALife.CarActionServer
local P = ProjectALife.DrivingPursuit
local Attack = { records = {}, suppressed = {}, nextAt = 0, range = 45, stuckMs = 12000 }
ProjectALife.CarAttackServer = Attack

function Attack.visible(owner, car, player)
    if player:isDead() or player:getVehicle() == car or math.abs(player:getZ() - car:getZ()) > 0.5 then return false end
    local engagement = ProjectALife.CarAttackEngagement
    for _, row in ipairs(A.crew(owner, car) or {}) do
        if row.spec.seat ~= 0 and engagement.engages(row.actor, row.shell, player, S.now(), true) then return true end
    end
    return false
end

function Attack.engaged(owner, car, player)
    local engagement = ProjectALife.CarAttackEngagement
    for _, row in ipairs(A.crew(owner, car) or {}) do
        if row.spec.seat ~= 0 and engagement.engages(row.actor, row.shell, player, S.now(), false) then return true end
    end
    return false
end

function Attack.refreshSuppression(owner, id, now)
    local held = Attack.suppressed[id]
    if not held then return end
    if owner.sleeping and owner.sleeping[id] then held.lostAt = nil return end
    local car = getVehicleById(id)
    if car ~= held.car or not ProjectALife.PursuitServer.connected(held.target) then Attack.suppressed[id] = nil return end
    local perception = ProjectALife.Perception
    for _, row in ipairs(A.crew(owner, car) or {}) do
        local hit = perception and perception.attackers and perception.attackers[row.actor.uid]
        if row.spec.seat ~= 0 and hit and hit.attacker == held.target and (hit.atMs or 0) > held.at then
            Attack.suppressed[id] = nil return
        end
    end
    local nearby = P.dist(car:getX(), car:getY(), held.target:getX(), held.target:getY()) <= Attack.range
    if nearby and Attack.visible(owner, car, held.target) then held.lostAt = nil
    else held.lostAt = held.lostAt or now end
    if held.lostAt and now - held.lostAt >= 12000 then Attack.suppressed[id] = nil end
end

function Attack.find(owner, car)
    local nearby = false
    local locator = ProjectALife.PlayerLocator
    for _, player in ipairs(locator and locator.list() or {}) do
        if not player:isDead() and player:getVehicle() ~= car and math.abs(player:getZ() - car:getZ()) <= 0.5
                and P.dist(car:getX(), car:getY(), player:getX(), player:getY()) <= Attack.range then
            nearby = true
            break
        end
    end
    if not nearby then return end
    local best, distance = nil, Attack.range
    local engagement = ProjectALife.CarAttackEngagement
    local held = Attack.suppressed[car:getId()]
    for _, row in ipairs(A.crew(owner, car) or {}) do
        local player = row.spec.seat ~= 0 and engagement.pick(row.actor, row.shell, S.now()) or nil
        if player and (not held or held.car ~= car or held.target ~= player) then
            local gap = P.dist(car:getX(), car:getY(), player:getX(), player:getY())
            if gap <= distance and player:getVehicle() ~= car and math.abs(player:getZ() - car:getZ()) <= 0.5 then
                best, distance = player, gap
            end
        end
    end
    return best
end

function Attack.activate(owner, id, target, now, automatic)
    local s, car = owner.sessions[id], getVehicleById(id)
    local mode = owner.carModes[id] or "npc"
    local record = { vehicleId = id, car = car, target = { player = target }, kind = "drive_by", phase = "chase",
        pursuitEncounter = true, attack = true, automatic = automatic == true, hostileScope = true, deadline = now + 180000,
        previousCarAction = s.carAction, previousMode = mode ~= "attack" and mode or s.attackPreviousMode or "npc",
        lastSeen = { x = target:getX(), y = target:getY(), z = target:getZ() }, startAt = now }
    if not Attack.transfer(owner, s, record, now) then return end
    Attack.records[id] = record
    owner.carModes[id] = "attack"
    owner.allowRiders = owner.allowRiders or {}
    owner.allowRiders[id] = false
    if s.phase == "seated" then s.braking, s.resumeIntent = nil, true end
    ProjectALife.DrivingMultiplayer.broadcastAt = 0
    return record
end

function Attack.auto(owner, id, now)
    if Attack.records[id] or owner.sleeping and owner.sleeping[id] or owner.modeRequests and owner.modeRequests[id] then return end
    local s = owner.sessions[id]
    local mode = owner.carModes[id] or "npc"
    if not s or mode == "player" or mode == "attack" or s.stopRequested or s.braking
            or s.pursuit and s.pursuit.attack and not s.pursuit.over then return end
    local car = getVehicleById(id)
    local health = ProjectALife.CarHullHealth
    if health and health.disabled and health.disabled(car) then return end
    if not A.crew(owner, car) then return end
    local target = Attack.find(owner, car)
    if target then Attack.activate(owner, id, target, now, true) end
end

function Attack.horn(record, now, active)
    local car = record.car
    if record.hornOn and (not active or now >= record.hornUntil) then
        car:onHornStop()
        record.hornOn = false
    end
    if active and not record.hornOn and now >= (record.hornAt or 0) and car:getBatteryCharge() > 0 then
        car:onHornStart()
        record.hornOn, record.hornUntil, record.hornAt = true, now + 600, now + 4000
        addSound(nil, math.floor(car:getX()), math.floor(car:getY()), math.floor(car:getZ()), 70, 70)
    end
end

function Attack.sequence(record)
    Attack.serial = (Attack.serial or 0) + 1
    record.serial = Attack.serial
    return record.serial
end

function Attack.transfer(owner, session, record, now)
    local id = record.vehicleId
    local prior, pursuit = S.records[id], session.pursuit
    if pursuit and (pursuit.attack or pursuit.over) then pursuit = nil end
    local route
    if pursuit then
        route = ProjectALife.DrivingRoute.transfer(prior and prior.pursuitExit or pursuit.exit or session.pursuitRoute or {})
        if not route then return false end
    end
    if prior or pursuit then
        local offline = ProjectALife.CarOffline
        local squad = offline and offline.byVehicle and offline.byVehicle(id)
        if squad and squad.natural and squad.natural.pursuit then
            local ledger = offline.world and offline.world.ledger and offline.world.ledger()
            if not ledger or not ledger.update(squad.id, squad.revision, function(row) row.natural.pursuit = nil end) then return false end
        end
        if prior then
            if prior.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(prior.fireRows, now, true) end
            local leave = ProjectALife.CarLeaveServer
            local deferred = leave and leave.entries and leave.entries[id]
            if deferred and deferred.record == prior then leave.flag(record.car, nil) leave.drop(deferred) end
            S.finish(prior, "attack_takeover")
            record.previousCarAction = nil
        end
        if pursuit then
            pursuit.over = true
            session.pursuit, session.pursuitRoute = nil, nil
            session.route, session.waypoint, session.completed = route, 1, 0
            record.continuation, record.transferId = route, Attack.sequence(record)
            session.attackTransferId, session.attackTakeoverTrip = record.transferId, session.trip or 0
        end
    end
    local arrivals = ProjectALife.VehicleArrivals
    local journey = arrivals and arrivals.journeys and arrivals.journeys[id]
    if journey then
        record.journey, record.arrivalRemaining = journey, math.max(0, (journey.deadline or now) - now)
        journey.deadline = math.huge
    end
    return true
end

function Attack.resumeArrival(record, why, dismount, now)
    local arrivals = ProjectALife.VehicleArrivals
    local journey = arrivals and arrivals.journeys and arrivals.journeys[record.vehicleId]
    if not journey or journey ~= record.journey then return end
    journey.deadline = why == "stopped" and math.huge or now + record.arrivalRemaining
    if dismount then
        journey.pursuitEnded, journey.followPlayer = true, false
        journey.target = record.lastSeen or journey.target
    end
end

function Attack.cancel(owner, id, why, dismount)
    local record = Attack.records[id]
    local sleeping = owner.sleeping and owner.sleeping[id]
    local session = owner.sessions[id] or sleeping and sleeping.session
    owner.carModes[id] = record and record.previousMode or "npc"
    owner.allowRiders = owner.allowRiders or {}
    owner.allowRiders[id] = owner.carModes[id] == "mixed" or owner.carModes[id] == "player"
    if not record then return end
    Attack.resumeArrival(record, why, dismount, S.now())
    if why == "mode changed" or why == "pursuit timed out" then
        Attack.suppressed[id] = { car = record.car, target = record.target.player, at = S.now() }
    end
    Attack.horn(record, S.now(), false)
    if record.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(record.fireRows, S.now(), true) end
    if session and session.vehicle == record.car then
        if session.pursuit then session.pursuit.over = true end
        if dismount then
            ProjectALife.DrivingBlockade.dismount(session, why, "attack", S.now())
            session.exitRequested = true
            local registry = ProjectALife.ActorRegistry
            for _, spec in ipairs(S.crewOf(record)) do
                local actor = registry.read(spec.uid)
                if actor and actor.generation == spec.generation and record.lastSeen then
                    registry.updateTransient(actor.uid, actor.revision, function(row)
                        row.memory.arrivalObjective = { x = record.lastSeen.x, y = record.lastSeen.y,
                            z = record.lastSeen.z, untilMs = S.now() + 60000 }
                    end)
                end
            end
        end
        local resume = not dismount and why ~= "stopped" and why ~= "crew exiting"
            and not session.stopRequested and not session.exitRequested and # (session.route or {}) > 0
            and not (owner.modeRequests and owner.modeRequests[id])
        A.finish(session, resume, S.now())
        if sleeping then
            sleeping.resume = resume
            local restored = sleeping.restored
            if restored and restored ~= session then
                A.finish(restored, resume, S.now())
                restored.stopRequested = session.stopRequested
                restored.boardingDepart = resume
            end
            ProjectALife.DrivingLifecycle.offerChanged(sleeping)
        end
        session.attackPreviousMode = nil
        session.carAction = record.previousCarAction
        session.stopReason = "Attack ended: " .. why
        if isServer() and session.player then
            owner.send(session.player, dismount and "attackDismount" or "attackEnded", {
                token = session.token, trip = session.trip or 0, vehicleId = id, reason = session.stopReason, resume = resume,
                serial = Attack.sequence(record), transferId = record.transferId, continuation = record.continuation })
        elseif dismount and session.phase == "seated" then
            ProjectALife.DrivingDemoClient.getOut(id)
        end
    end
    Attack.records[id] = nil
    ProjectALife.DrivingMultiplayer.broadcastAt = 0
end

function Attack.target(record, owner)
    return function()
        local player, car = record.target.player, record.car
        if not ProjectALife.PursuitServer.connected(player) then return nil end
        local seen = Attack.visible(owner, car, player)
        if seen then record.lastSeen = { x = player:getX(), y = player:getY(), z = player:getZ() } end
        local point = record.lastSeen
        if not point then return nil end
        return { x = point.x, y = point.y, seen = seen, dead = player:isDead() }
    end
end

-- Attack-mode passengers also shoot zombies near the car. The player target stays first: it is
-- listed as a held candidate, so a seat that sees the player in range does not turn to a zombie.
function Attack.zombies(id, car, record, now)
    local fire, defence, rules = ProjectALife.CarFireServer, ProjectALife.CarDefenceServer, ProjectALife.CarFire
    if not fire or not defence or not rules or type(fire.beat) ~= "function" then return 0 end
    local rows = defence.rows(car)
    if #rows == 0 then return 0 end
    local targets = {}
    local player = record and record.target and record.target.player
    if player and not player:isDead() and player:getVehicle() ~= car then
        targets[1] = { kind = "player", x = player:getX(), y = player:getY(), z = player:getZ(), ref = player, hold = true }
    end
    return fire.beat({ vehicleId = id, car = car, rows = rows, targets = targets, zombies = true, secondary = true,
        protected = defence.outside(car, player), now = now })
end

function Attack.step(owner, id, now)
    local s, binding = owner.sessions[id], owner.bindings[id]
    local record = Attack.records[id]
    local car = getVehicleById(id)
    if not binding or not car or record and record.car ~= car then Attack.cancel(owner, id, "car or crew unavailable") return end
    if record and now >= record.deadline then Attack.cancel(owner, id, "pursuit timed out") return end
    if owner.sleeping and owner.sleeping[id] then
        if record then
            Attack.horn(record, now, false)
            record.progress = nil
        end
        return
    end
    if not s then Attack.cancel(owner, id, "crew left the car") return end
    local guard = ProjectALife.CarHullGuard
    if guard then guard.observe(car, s) end
    local health = ProjectALife.CarHullHealth
    if record and (health and health.disabled and health.disabled(car)
            or type(car.isBurnt) == "function" and car:isBurnt()) then
        Attack.cancel(owner, id, "vehicle disabled", true) return
    end
    if s.bail or s.exitRequested then Attack.cancel(owner, id, "crew exiting", record ~= nil) return end
    if record and not s.stopRequested and (not car:isEngineWorking() or car:getRemainingFuelPercentage() <= 0
            or record.running and not car:isEngineRunning()) then
        Attack.cancel(owner, id, "vehicle disabled", true) return
    end
    if s.stopRequested or s.braking or s.resumeIntent == false and record and record.running then
        Attack.cancel(owner, id, "stopped") return
    end
    if s.phase ~= "seated" and s.phase ~= "driving" then return end
    pcall(Attack.zombies, id, car, record, now)
    if not record then
        if not A.crew(owner, car) then Attack.cancel(owner, id, "crew unavailable") return end
        local target = Attack.find(owner, car)
        if not target then return end
        record = Attack.activate(owner, id, target, now, false)
        if not record then return end
    end
    local target = record.target.player
    if not ProjectALife.PursuitServer.connected(target) then Attack.cancel(owner, id, "target unavailable") return end
    if not record.running and s.drivePending then
        if now - record.startAt >= 10000 then Attack.cancel(owner, id, "unable to start", true) end
        return
    end
    if not Attack.engaged(owner, car, target) then Attack.cancel(owner, id, "passengers disengaged") return end
    if not car:isEngineWorking() or car:getRemainingFuelPercentage() <= 0 then
        Attack.cancel(owner, id, "vehicle disabled", true) return
    end
    if s.phase == "seated" then
        if record.running and record.session ~= s then return end
        if record.running then Attack.cancel(owner, id, "stopped") return end
        if now - record.startAt >= 10000 then Attack.cancel(owner, id, "unable to start", true) return end
        if now >= (record.startSentAt or 0) then
            record.startSentAt = now + 2000
            if isServer() then owner.send(s.player, "attackStart", {token = s.token, trip = s.trip or 0,
                vehicleId = id, serial = Attack.sequence(record), speedKmh = s.speedKmh or 60, automatic = record.automatic})
            else ProjectALife.DrivingDemoClient.startDrive(id, nil, s.speedKmh or 60, true) end
        end
        return
    end
    record.running = true
    s.carAction = true
    if record.session ~= s or not s.pursuit then
        if record.session ~= s then record.progress = nil end
        record.session = s
        A.begin(s, now)
        record.observe = Attack.target(record, owner)
        s.pursuit.attackTarget = target
    end
    local point = record.observe()
    if not point then Attack.cancel(owner, id, "target unavailable") return end
    if point.seen then record.lostAt = nil else record.lostAt = record.lostAt or now end
    if not point.seen and now - record.lostAt >= 12000 then Attack.cancel(owner, id, "lost sight") return end
    if P.dist(car:getX(), car:getY(), point.x, point.y) > 130 then Attack.cancel(owner, id, "too far") return end
    s.pursuit.point = point
    if not record.progress or P.dist(car:getX(), car:getY(), record.progress.x, record.progress.y) >= 3 then
        record.progress = { x = car:getX(), y = car:getY(), at = now }
    elseif not s.terrainWaiting and now - record.progress.at >= Attack.stuckMs then
        Attack.cancel(owner, id, "vehicle stuck", true) return
    end
    if s.terrainWaiting then record.progress.at = now end
    Attack.horn(record, now, true)
    S.fireWindow(record, car)
    if record.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(record.fireRows, now, false) end
    if isServer() and s.player then
        record.serial = Attack.sequence(record)
        owner.send(s.player, "attackUpdate", { token = s.token, trip = s.trip or 0, vehicleId = id,
            serial = record.serial, x = point.x, y = point.y, seen = point.seen, targetId = target:getOnlineID(),
            transferId = record.transferId, continuation = record.continuation })
    end
end

function Attack.tick()
    if isClient() then return end
    local now = S.now()
    if now < Attack.nextAt then return end
    Attack.nextAt = now + 200
    local owner = S.owner()
    local fire = ProjectALife.CarFireServer
    if not owner then
        if fire and fire.refreshAlerts then fire.refreshAlerts(nil, now) end
        return
    end
    owner.carModes = owner.carModes or {}
    for id in pairs(Attack.records) do
        if not owner.carModes or owner.carModes[id] ~= "attack" then
            local mode = owner.carModes and owner.carModes[id]
            Attack.cancel(owner, id, owner.sessions[id] and owner.sessions[id].stopRequested and "stopped" or "mode changed")
            owner.carModes[id] = mode
            owner.allowRiders[id] = mode == "mixed" or mode == "player"
        end
    end
    for id in pairs(Attack.suppressed) do Attack.refreshSuppression(owner, id, now) end
    for id in pairs(owner.sessions or {}) do Attack.auto(owner, id, now) end
    for id, mode in pairs(owner.carModes or {}) do
        if mode == "attack" then Attack.step(owner, id, now) end
    end
    if fire and fire.refreshAlerts then fire.refreshAlerts(owner, now) end
end

if Events and Events.OnTick then ProjectALife.Handlers.add("OnTick", "ALifeCarAttackServer", Attack.tick) end
return Attack
