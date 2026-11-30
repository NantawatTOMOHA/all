require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarAction"

ProjectALife = ProjectALife or {}

local Car = ProjectALife.CarAction

local Leave = {
    entries = {},
    adapters = {},
    defaults = {},
    nextTickMs = 0,
    nextSweepMs = 0,
    settings = {
        lifeMs = 600000,
        abandonMs = 60000,
        abandonReach = 60,
        scanMs = 3000,
        noRouteBackoffMs = 30000,
        doorReach = 2.2,
        walkRetryMs = 1500,
        walkTimeoutMs = 12000,
        walkRetries = 8,
        aboardShare = 0.8,
        wheelSettleMs = 400,
        fearShare = 0.5,
        contactTiles = 3,
        threatTiles = 40,
        zombieTiles = 8,
        blockRadius = 10,
        goneReach = 120,
        awayTiles = 60,
        awayUnseenMs = 8000,
        chaseTiles = 70,
        chaseSeenMs = 20000,
        sweepMs = 30000,
        entryCap = 8,
        routeBudget = 1024,
    },
    metrics = { deferred = 0, released = 0, wrecked = 0, started = 0, refused = 0, refusedBy = {}, aboard = 0, left = 0, aborted = 0, swept = 0 },
}
ProjectALife.CarLeaveServer = Leave

function Leave.reset()
    Leave.entries = {}
    Leave.nextTickMs = 0
    Leave.nextSweepMs = 0
    Leave.metrics = { deferred = 0, released = 0, wrecked = 0, started = 0, refused = 0, refusedBy = {}, aboard = 0, left = 0, aborted = 0, swept = 0 }
end

function Leave.use(name, ...)
    local adapter = Leave.adapters[name]
    if type(adapter) == "function" then return adapter(...) end
    local default = Leave.defaults[name]
    if type(default) == "function" then return default(...) end
    return nil
end

function Leave.now()
    return Leave.use("now") or 0
end

function Leave.log(line)
    Leave.use("log", line)
end

function Leave.refuse(reason)
    Leave.metrics.refused = Leave.metrics.refused + 1
    local by = Leave.metrics.refusedBy
    by[reason] = (by[reason] or 0) + 1
end

function Leave.defaults.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Leave.defaults.log(line)
    print("[ALIFE-CAR] " .. tostring(line))
end

function Leave.defaults.actorFor(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local actor
    pcall(function() actor = registry.read(uid) end)
    return actor
end

function Leave.defaults.shellFor(uid, generation)
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.findNpc) ~= "function" then return nil end
    local shell
    pcall(function() shell = demo.findNpc(uid, generation) end)
    return shell
end

function Leave.defaults.car(id)
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.vehicle) == "function" then return server.vehicle(id) end
    return nil
end

function Leave.defaults.owner()
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.owner) == "function" then return server.owner() end
    return nil
end

function Leave.defaults.switches()
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.switches) == "function" then return server.switches() end
    return {}
end

function Leave.defaults.players()
    local out = {}
    if type(getOnlinePlayers) ~= "function" then return out end
    pcall(function()
        local list = getOnlinePlayers()
        for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
    end)
    return out
end

function Leave.defaults.dry(shell, now)
    local survival = ProjectALife.Survival
    if survival == nil or type(survival.dry) ~= "function" or type(survival.carriesFirearm) ~= "function" then
        return nil
    end
    local carries, dry = false, false
    pcall(function()
        carries = survival.carriesFirearm(shell) == true
        dry = survival.dry(shell, now) == true
    end)
    if not carries then return nil end
    return dry
end

function Leave.defaults.afraid(actor, shell, now)
    local afraid = false
    pcall(function()
        local panic = ProjectALife.ModulePanic
        if panic ~= nil and type(panic.fearLive) == "function" and panic.fearLive(shell, now) == true then
            afraid = true
            return
        end
        local survival = ProjectALife.Survival
        if survival ~= nil and type(survival.healthRatio) == "function"
                and (tonumber(survival.healthRatio(actor, shell)) or 1) < (tonumber(survival.retreatHealth) or 0) then
            afraid = true
        end
    end)
    return afraid
end

function Leave.defaults.hostiles(shell, reach)
    local players = 0
    local x, y
    pcall(function() x, y = shell:getX(), shell:getY() end)
    if x == nil then return 0, 0, nil end
    local nearest
    for _, player in ipairs(Leave.use("players")) do
        pcall(function()
            if type(player.isDead) == "function" and player:isDead() then return end
            local px, py = player:getX(), player:getY()
            local dx, dy = px - x, py - y
            local gap = math.sqrt(dx * dx + dy * dy)
            if gap <= reach then
                players = players + 1
                if nearest == nil or gap < nearest.gap then nearest = { x = px, y = py, gap = gap } end
            end
        end)
    end
    local zombies = 0
    pcall(function()
        local withdraw = ProjectALife.ModuleWithdraw
        if withdraw ~= nil and type(withdraw.countCrowd) == "function" then
            zombies = tonumber(withdraw.countCrowd(shell, math.min(reach, Leave.settings.zombieTiles), 40)) or 0
        end
    end)
    return players, zombies, nearest
end

function Leave.defaults.doorPoint(car, seat)
    local entry = ProjectALife.DrivingEntry
    if entry == nil or type(entry.point) ~= "function" then return nil end
    local point
    pcall(function() point = entry.point(car, seat) end)
    if type(point) ~= "table" then return nil end
    return { x = point.x, y = point.y, z = 0 }
end

function Leave.defaults.move(actor, shell, target)
    local movement = ProjectALife.Movement
    if movement == nil or type(movement.begin) ~= "function" then return nil, "movement_unavailable" end
    return movement.begin(actor, shell, target, { pace = "run", tolerance = 0.8, timeoutMs = Leave.settings.walkTimeoutMs,
        entranceClaim = false, doorsOnly = false })
end

function Leave.defaults.seat(entry, car, member, actor)
    local demo, boarding = ProjectALife.DrivingDemo, ProjectALife.DrivingBoarding
    if demo == nil or boarding == nil then return false, "driving_unavailable" end
    if member.seat == 0 then
        local keys = require "ProjectALife/Driving/ALifeVehicleArrivalKeys"
        local granted, why = keys.grant(car, member.npc, actor)
        if not granted then return false, tostring(why or "no_keys") end
    end
    local ok, why = pcall(function()
        demo.hold(member)
        boarding.seat(member)
    end)
    if not ok then return false, tostring(why) end
    return true
end

function Leave.defaults.wheels(car, now)
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.freeWheels) ~= "function" then return false end
    return demo.freeWheels(car, now)
end

function Leave.defaults.wheelsReady(car, now)
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.wheelsReady) ~= "function" then return true end
    return demo.wheelsReady(car, now, Leave.settings.wheelSettleMs)
end

function Leave.defaults.unseat(member)
    local demo, lifecycle = ProjectALife.DrivingDemo, ProjectALife.DrivingLifecycle
    pcall(function()
        if demo ~= nil and type(demo.release) == "function" then demo.release(member) end
        if lifecycle ~= nil and type(lifecycle.forget) == "function" then lifecycle.forget(member) end
    end)
end

function Leave.defaults.forget(member)
    local lifecycle = ProjectALife.DrivingLifecycle
    if lifecycle ~= nil and type(lifecycle.forget) == "function" then pcall(lifecycle.forget, member) end
end

function Leave.defaults.wreck(car)
    local arrival = ProjectALife.VehicleArrivalVehicle
    if arrival == nil or type(arrival.wreck) ~= "function" then return false end
    return pcall(arrival.wreck, car)
end

function Leave.defaults.park(car)
    local arrival = ProjectALife.VehicleArrivalVehicle
    if arrival == nil or type(arrival.park) ~= "function" then return false end
    return pcall(arrival.park, car)
end

function Leave.defaults.escapeRoute(entry, car, threat)
    local sites, server = ProjectALife.VehicleArrivalSites, ProjectALife.CarActionServer
    if sites == nil or server == nil or type(sites.context) ~= "function" or type(sites.connected) ~= "function" then
        return nil, "sites_unavailable"
    end
    local x, y
    pcall(function() x, y = car:getX(), car:getY() end)
    if x == nil then return nil, "no_car_position" end
    local route, why
    pcall(function()
        local scene = sites.context(nil)
        if threat ~= nil then
            local radius = Leave.settings.blockRadius
            for dx = -radius, radius do
                for dy = -radius, radius do
                    if dx * dx + dy * dy <= radius * radius then
                        local tx, ty = math.floor(threat.x + dx), math.floor(threat.y + dy)
                        scene.squares[tx] = scene.squares[tx] or {}
                        scene.squares[tx][ty] = { key = tx .. ":" .. ty, reason = "threat" }
                    end
                end
            end
        end
        local destination = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5 }
        local site = sites.connected(scene, destination, { remaining = Leave.settings.routeBudget })
        if site == nil or type(site.route) ~= "table" or #site.route == 0 then why = "no_escape_road" return end
        local out = {}
        for index = #site.route - 1, 1, -1 do
            out[#out + 1] = { x = site.route[index].x, y = site.route[index].y }
        end
        out[#out + 1] = { x = site.x, y = site.y }
        if #out < 2 then
            table.insert(out, 1, { x = destination.x, y = destination.y })
        end
        route = server.extendPast(sites, scene, out, server.exitExtendTiles) or out
    end)
    if route == nil then return nil, why or "route_failed" end
    return route
end

function Leave.defaults.drive(record, route)
    local server = ProjectALife.CarActionServer
    if server == nil then return false, "driving_unavailable" end
    return server.drive(record, route)
end

function Leave.defaults.sees(player, car)
    local fairness = ProjectALife.Fairness
    if fairness == nil or type(fairness.playerSees) ~= "function" then return false end
    return fairness.playerSees(player, car) == true
end

function Leave.defaults.finishAway(vehicleId, car, crew)
    local server = ProjectALife.CarActionServer
    if server == nil then return 0 end
    return server.finishDriveBy(vehicleId, car, crew)
end

function Leave.defaults.begin(vehicleId, options)
    local server = ProjectALife.CarActionServer
    if server == nil then return nil, "no_server" end
    return server.begin("drive_off", vehicleId, options)
end

function Leave.defaults.startFacts(car, options)
    local server = ProjectALife.CarActionServer
    if server == nil then return {} end
    return server.startFacts("drive_off", car, options)
end

function Leave.defaults.record(vehicleId)
    local server = ProjectALife.CarActionServer
    if server == nil then return nil end
    return server.records[vehicleId]
end

function Leave.defaults.cars()
    local out = {}
    if type(getCell) ~= "function" then return out end
    pcall(function()
        local iterator = getCell():getVehicles():iterator()
        while iterator:hasNext() do out[#out + 1] = iterator:next() end
    end)
    return out
end

function Leave.owner()
    return Leave.use("owner")
end

function Leave.binding(id)
    local owner = Leave.owner()
    if type(owner) ~= "table" or type(owner.bindings) ~= "table" then return nil end
    return owner.bindings[id]
end

function Leave.survivors(entry)
    local alive, dead = {}, 0
    for _, spec in ipairs(entry.crew) do
        local actor = Leave.use("actorFor", spec.uid)
        if actor == nil or actor.lifecycle == "dead" then
            dead = dead + 1
        else
            alive[#alive + 1] = { spec = spec, actor = actor }
        end
    end
    return alive, dead
end

function Leave.flag(car, value)
    pcall(function() car:getModData().ProjectALifeDeferredWreck = value end)
end

function Leave.defer(vehicleId, car, drop)
    local reinforce = ProjectALife.CarReinforceServer
    local incident = reinforce ~= nil and reinforce.incidents[vehicleId] or nil
    local mission = type(drop) == "table" and drop.mission or nil
    if car == nil then return false end
    if mission ~= nil then
        if type(drop.crew) ~= "table" or #drop.crew == 0 then return false end
    elseif incident == nil then
        return false
    end
    if Leave.use("switches").carDriveOff == false then return false end
    if Leave.entries[vehicleId] ~= nil then return true end
    local count = 0
    for _ in pairs(Leave.entries) do count = count + 1 end
    if count >= Leave.settings.entryCap then return false end
    local crew = {}
    for _, spec in ipairs(mission ~= nil and drop.crew or incident.crew) do
        crew[#crew + 1] = { uid = spec.uid, generation = spec.generation, seat = spec.seat }
    end
    Leave.entries[vehicleId] = {
        id = vehicleId,
        crew = crew,
        mission = mission,
        state = "parked",
        deferredAtMs = Leave.now(),
        nextScanMs = 0,
        members = {},
    }
    Leave.flag(car, true)
    Leave.metrics.deferred = Leave.metrics.deferred + 1
    Leave.log("car kept for a drive-off: car=" .. tostring(vehicleId) .. " crew=" .. #crew .. " mission=" .. tostring(mission))
    return true
end

function Leave.drop(entry)
    Leave.entries[entry.id] = nil
end

function Leave.wreck(entry, why)
    local car = Leave.use("car", entry.id)
    if car ~= nil then
        Leave.use("wreck", car)
        Leave.flag(car, nil)
    end
    Leave.metrics.wrecked = Leave.metrics.wrecked + 1
    Leave.log("deferred car wrecked: car=" .. tostring(entry.id) .. " why=" .. tostring(why))
    Leave.drop(entry)
end

function Leave.release(entry, why)
    local car = Leave.use("car", entry.id)
    if car ~= nil then
        Leave.use("park", car)
        Leave.flag(car, nil)
    end
    Leave.metrics.released = Leave.metrics.released + 1
    Leave.log("deferred car released: car=" .. tostring(entry.id) .. " why=" .. tostring(why))
    Leave.drop(entry)
end

function Leave.seatsFree(car)
    local free = 0
    pcall(function()
        for seat = 0, car:getMaxPassengers() - 1 do
            if car:isSeatInstalled(seat) and car:getCharacter(seat) == nil then free = free + 1 end
        end
    end)
    return free
end

function Leave.gather(entry, alive, now)
    local facts = { shells = 0, afraid = 0, carriers = 0, dry = 0, players = 0, zombies = 0 }
    local reach = Leave.settings.threatTiles
    local threat
    for _, member in ipairs(alive) do
        local shell = Leave.use("shellFor", member.spec.uid, member.spec.generation)
        member.shell = shell
        if shell ~= nil then
            facts.shells = facts.shells + 1
            if Leave.use("afraid", member.actor, shell, now) == true then facts.afraid = facts.afraid + 1 end
            local dry = Leave.use("dry", shell, now)
            if dry ~= nil then
                facts.carriers = facts.carriers + 1
                if dry == true then facts.dry = facts.dry + 1 end
            end
            if not facts.counted then
                facts.counted = true
                local players, zombies, nearest = Leave.use("hostiles", shell, reach)
                facts.players, facts.zombies = players or 0, zombies or 0
                threat = nearest
            end
        end
    end
    facts.threat = threat
    return facts
end

function Leave.options(entry, alive, car, facts, now)
    local survivors = #alive
    local odds = survivors > 0 and (facts.players + facts.zombies) / survivors or 0
    if odds >= Car.settings.odds then
        entry.oddsSince = entry.oddsSince or now
    else
        entry.oddsSince = nil
    end
    local nearest = 1e9
    local x, y
    pcall(function() x, y = car:getX(), car:getY() end)
    for _, member in ipairs(alive) do
        if member.shell ~= nil and x ~= nil then
            local sx, sy
            pcall(function() sx, sy = member.shell:getX(), member.shell:getY() end)
            if sx ~= nil then
                local gap = math.sqrt((sx - x) ^ 2 + (sy - y) ^ 2)
                if gap < nearest then nearest = gap end
            end
        end
    end
    return {
        vehicleId = entry.id,
        crewSize = survivors,
        freeSeats = Leave.seatsFree(car) + (entry.state == "board" and survivors or 0),
        carDistance = nearest,
        mission = entry.mission,
        moraleBroken = facts.shells > 0 and facts.afraid / facts.shells >= Leave.settings.fearShare or false,
        dry = facts.carriers > 0 and facts.dry == facts.carriers or false,
        odds = odds,
        oddsHeldMs = entry.oddsSince ~= nil and (now - entry.oddsSince) or 0,
        inContact = entry.contact == true,
        disengaged = false,
        groupId = "car:" .. tostring(entry.id),
    }
end

function Leave.touched(shell)
    local players, zombies = Leave.use("hostiles", shell, Leave.settings.contactTiles)
    return (players or 0) + (zombies or 0) > 0
end

function Leave.driverFree(entry, shell)
    entry.contact = Leave.touched(shell)
    return not entry.contact
end

function Leave.assign(entry, alive)
    local taken = {}
    local driver
    for _, member in ipairs(alive) do
        if member.spec.seat == 0 then driver = member end
    end
    driver = driver or alive[1]
    local plan = {}
    plan[driver.spec.uid] = 0
    taken[0] = true
    for _, member in ipairs(alive) do
        if member ~= driver then
            local seat = member.spec.seat
            if seat == nil or seat == 0 or taken[seat] then seat = nil end
            plan[member.spec.uid] = seat
            if seat ~= nil then taken[seat] = true end
        end
    end
    local spare = 1
    for _, member in ipairs(alive) do
        if plan[member.spec.uid] == nil then
            while taken[spare] do spare = spare + 1 end
            plan[member.spec.uid] = spare
            taken[spare] = true
        end
    end
    entry.driverUid = driver.spec.uid
    for _, member in ipairs(alive) do
        entry.members[member.spec.uid] = { spec = member.spec, actor = member.actor, seat = plan[member.spec.uid],
            walkAt = 0, retries = 0, boarded = false, skipped = false }
    end
    return plan
end

function Leave.startAction(entry, car, alive, facts, now)
    local route, why = Leave.use("escapeRoute", entry, car, facts.threat)
    if route == nil then
        entry.nextScanMs = now + Leave.settings.noRouteBackoffMs
        Leave.refuse(tostring(why or "no_escape_route"))
        return false, why
    end
    local options = Leave.options(entry, alive, car, facts, now)
    local record, refused = Leave.use("begin", entry.id, options)
    if record == nil then
        Leave.refuse(tostring(refused))
        return false, refused
    end
    record.route = route
    entry.route = route
    entry.record = record
    entry.state = "board"
    entry.boardStartMs = now
    entry.reason = record.leaveReason
    Leave.assign(entry, alive)
    Leave.metrics.started = Leave.metrics.started + 1
    Leave.log("drive-off started: car=" .. tostring(entry.id) .. " reason=" .. tostring(record.leaveReason)
        .. " crew=" .. #alive .. " route=" .. #route)
    return true
end

function Leave.scan(entry, now)
    local car = Leave.use("car", entry.id)
    if car == nil then return Leave.drop(entry) end
    local alive = Leave.survivors(entry)
    if #alive == 0 then return Leave.release(entry, "crew_gone") end
    if now - entry.deferredAtMs > Leave.settings.lifeMs then return Leave.release(entry, "expired") end
    if now < entry.nextScanMs then return end
    entry.nextScanMs = now + Leave.settings.scanMs
    local facts = Leave.gather(entry, alive, now)
    if facts.shells == 0 then return end
    local options = Leave.options(entry, alive, car, facts, now)
    if options.carDistance > Leave.settings.abandonReach then
        entry.farSince = entry.farSince or now
        if now - entry.farSince >= Leave.settings.abandonMs then return Leave.release(entry, "abandoned") end
    else
        entry.farSince = nil
    end
    local startFacts = Leave.use("startFacts", car, options)
    if Car.leaveReason(startFacts, now) == nil then return end
    Leave.startAction(entry, car, alive, facts, now)
end

function Leave.walk(member, shell, car, now)
    local door = Leave.use("doorPoint", car, member.seat)
    if door == nil then member.skipped = true return end
    local sx, sy
    pcall(function() sx, sy = shell:getX(), shell:getY() end)
    if sx == nil then return end
    local gap = math.sqrt((door.x - sx) ^ 2 + (door.y - sy) ^ 2)
    member.gap = gap
    if gap <= Leave.settings.doorReach then return true end
    if now >= member.walkAt then
        member.walkAt = now + Leave.settings.walkRetryMs
        member.retries = member.retries + 1
        if member.retries > Leave.settings.walkRetries then
            member.skipped = true
            return false
        end
        Leave.use("move", member.actor, shell, door)
    end
    return false
end

function Leave.board(entry, now)
    local car = Leave.use("car", entry.id)
    if car == nil then return Leave.abort(entry, "car_gone") end
    local pending, boarded, wanted = 0, 0, 0
    if not entry.wheelsFree then
        entry.wheelsFree = true
        Leave.use("wheels", car, now)
        Leave.log("drive-off wheels: car=" .. tostring(entry.id) .. " brake released while the driver seat is empty")
    end
    local driver = entry.members[entry.driverUid]
    if driver ~= nil and not driver.boarded then
        local driverShell = Leave.use("shellFor", entry.driverUid, driver.spec.generation)
        if driverShell ~= nil then Leave.driverFree(entry, driverShell) end
    end
    for uid, member in pairs(entry.members) do
        local actor = Leave.use("actorFor", uid)
        if actor == nil or actor.lifecycle == "dead" then
            member.skipped = true
        elseif not member.boarded and not member.skipped then
            local shell = Leave.use("shellFor", uid, member.spec.generation)
            if shell ~= nil then
                member.actor = actor
                local ready = Leave.walk(member, shell, car, now)
                if ready == true and uid ~= entry.driverUid and Leave.touched(shell) then ready = false end
                if ready == true and uid == entry.driverUid and entry.contact == true then ready = false end
                if ready == true and uid == entry.driverUid and Leave.use("wheelsReady", car, now) == false then ready = false end
                if ready == true then
                    local seated = { npc = shell, uid = uid, generation = member.spec.generation, vehicle = car,
                        seat = member.seat, phase = "seated", riders = {} }
                    local ok, why = Leave.use("seat", entry, car, seated, actor)
                    if ok then
                        member.boarded = true
                        member.held = seated
                    else
                        member.skipped = true
                        Leave.log("could not seat: car=" .. tostring(entry.id) .. " uid=" .. tostring(uid) .. " why=" .. tostring(why))
                    end
                end
            end
        end
        if not member.skipped then wanted = wanted + 1 end
        if member.boarded then boarded = boarded + 1 end
        if not member.boarded and not member.skipped then pending = pending + 1 end
    end
    local everyone = pending == 0 and boarded > 0
    local late = now - entry.boardStartMs >= (Car.settings.boardMs * Leave.settings.aboardShare)
    if driver ~= nil and driver.boarded and (everyone or late) then
        if not entry.aboard then
            entry.aboard = true
            Leave.metrics.aboard = Leave.metrics.aboard + 1
            Leave.rebind(entry)
        end
    end
end

function Leave.rebind(entry)
    local binding = Leave.binding(entry.id)
    if type(binding) ~= "table" then return end
    local crew = {}
    for uid, member in pairs(entry.members) do
        if member.boarded then
            crew[#crew + 1] = { uid = uid, generation = member.spec.generation, seat = member.seat }
        end
    end
    table.sort(crew, function(a, b) return a.seat < b.seat end)
    binding.crew = crew
    binding.status = "Crew leaving by car."
end

function Leave.unseatAll(entry)
    for _, member in pairs(entry.members) do
        if member.held ~= nil then
            Leave.use("unseat", member.held)
            member.held = nil
            member.boarded = false
        end
    end
end

function Leave.abort(entry, why)
    Leave.unseatAll(entry)
    Leave.metrics.aborted = Leave.metrics.aborted + 1
    Leave.log("drive-off aborted: car=" .. tostring(entry.id) .. " why=" .. tostring(why))
    local record = entry.record
    if record ~= nil then record.phase = "done" end
    Leave.release(entry, "drive_off_" .. tostring(why))
end

function Leave.depart(entry, now)
    local record = entry.record
    local ok, why = Leave.use("drive", record, entry.route)
    if not ok then return Leave.abort(entry, tostring(why or "drive_failed")) end
    for _, member in pairs(entry.members) do
        if member.held ~= nil then Leave.use("forget", member.held) end
    end
    entry.state = "leave"
    entry.leftAtMs = now
    Leave.log("drive-off driving: car=" .. tostring(entry.id))
end

function Leave.watchGone(entry, car, now)
    local owner = Leave.owner()
    local sessions = type(owner) == "table" and owner.sessions or nil
    local ended = entry.state == "leave" and type(sessions) == "table" and sessions[entry.id] == nil
        and now - (entry.leftAtMs or now) > 3000
    local x, y
    pcall(function() x, y = car:getX(), car:getY() end)
    if x == nil then
        if ended then entry.gone = true end
        return
    end
    local nearest = 1e9
    local settings = Leave.settings
    for _, player in ipairs(Leave.use("players")) do
        pcall(function()
            if type(player.isDead) == "function" and player:isDead() then return end
            local gap = math.sqrt((player:getX() - x) ^ 2 + (player:getY() - y) ^ 2)
            if gap < nearest then nearest = gap end
            if gap <= settings.chaseTiles and Leave.use("sees", player, car) == true then entry.seenAtMs = now end
        end)
    end
    local seenRecently = entry.seenAtMs ~= nil and now - entry.seenAtMs <= settings.chaseSeenMs
    entry.pursued = nearest <= settings.chaseTiles and seenRecently
    if nearest > settings.goneReach then entry.gone = true return end
    if ended then entry.gone = not entry.pursued return end
    local unseen = entry.seenAtMs == nil or now - entry.seenAtMs > settings.awayUnseenMs
    if nearest > settings.awayTiles and unseen then entry.gone = true end
end

function Leave.step(entry, now)
    if entry.state == "parked" then return Leave.scan(entry, now) end
    local record = entry.record
    local car = Leave.use("car", entry.id)
    if car == nil then
        if record ~= nil then record.phase = "done" end
        return Leave.drop(entry)
    end
    if entry.state == "board" then
        if record ~= nil and record.phase == "leave" and entry.aboard then return Leave.depart(entry, now) end
        return Leave.board(entry, now)
    end
    if entry.state == "leave" then return Leave.watchGone(entry, car, now) end
end

function Leave.facts(record, car)
    local entry = Leave.entries[record.vehicleId]
    if entry == nil then return { abort = true } end
    local alive = Leave.survivors(entry)
    local options = {
        vehicleId = entry.id,
        crewSize = #alive,
        freeSeats = Leave.seatsFree(car) + #alive,
        carDistance = 0,
        inContact = entry.state == "board" and not entry.aboard and entry.contact == true,
        disengaged = false,
    }
    local facts = Leave.use("startFacts", car, options)
    facts.crewCalled = true
    facts.aboard = entry.aboard == true
    facts.gone = entry.gone == true
    facts.pursued = entry.pursued == true
    if #alive == 0 then facts.abort = true end
    return facts
end

function Leave.after(record, reason)
    local entry = Leave.entries[record.vehicleId]
    if entry == nil then return end
    if reason == "left" then
        local car = Leave.use("car", entry.id)
        local binding = Leave.binding(entry.id)
        Leave.use("finishAway", entry.id, car, binding ~= nil and binding.crew or {})
        Leave.flag(car, nil)
        Leave.metrics.left = Leave.metrics.left + 1
        Leave.log("drive-off done: car=" .. tostring(entry.id))
        Leave.drop(entry)
        return
    end
    Leave.abort(entry, tostring(reason))
end

function Leave.flagged(car)
    if type(car.hasModData) == "function" and car:hasModData() ~= true then return false end
    return car:getModData().ProjectALifeDeferredWreck == true
end

function Leave.sweep(now)
    if now < Leave.nextSweepMs then return 0 end
    Leave.nextSweepMs = now + Leave.settings.sweepMs
    local removed = 0
    for _, car in ipairs(Leave.use("cars")) do
        local read, flagged = pcall(Leave.flagged, car)
        if read and flagged == true then
            local id
            pcall(function() id = car:getId() end)
            if id ~= nil and Leave.entries[id] == nil then
                Leave.use("park", car)
                Leave.flag(car, nil)
                removed = removed + 1
                Leave.metrics.swept = Leave.metrics.swept + 1
                Leave.log("deferred car released by the sweep: car=" .. tostring(id))
            end
        end
    end
    return removed
end

function Leave.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = Leave.tickBody()
    if mark ~= nil then probe.tickSpan("car", "leave", mark) end
    return result
end

function Leave.tickBody()
    if type(isClient) == "function" and isClient() and not ProjectALife.MpGate.hostRuns() then return end
    local now = Leave.now()
    if now < Leave.nextTickMs then return end
    Leave.nextTickMs = now + Car.settings.beatMs
    local list = Leave.beatList
    if list == nil then
        list = {}
        Leave.beatList = list
    end
    for index = #list, 1, -1 do list[index] = nil end
    for _, entry in pairs(Leave.entries) do list[#list + 1] = entry end
    for index = 1, #list do Leave.step(list[index], now) end
    Leave.sweep(now)
end

if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCarLeaveServer", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeCarLeaveServer", Leave.tick) or Leave.tick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:Leave.tick", Leave.tick) or Leave.tick) end end

return Leave
