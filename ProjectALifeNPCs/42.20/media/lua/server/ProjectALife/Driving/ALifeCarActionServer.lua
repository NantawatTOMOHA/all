require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarFire"
require "ProjectALife/Driving/ALifeCarAction"
require "ProjectALife/Driving/ALifeCarAttackEngagement"
require "ProjectALife/Driving/ALifePursuitServer"
require "ProjectALife/Behaviours/ALifeVehicleRules"

ProjectALife = ProjectALife or {}

local Car = ProjectALife.CarAction
local Rules = ProjectALife.VehicleRules

local Server = {
    records = {},
    adapters = {},
    nextTickMs = 0,
    metrics = { ticks = 0, started = 0, refused = 0, orders = 0, finished = 0 },
}
ProjectALife.CarActionServer = Server

function Server.reset()
    Server.records = {}
    Server.nextTickMs = 0
    Server.metrics = { ticks = 0, started = 0, refused = 0, orders = 0, finished = 0 }
end

function Server.now()
    if type(Server.adapters.now) == "function" then return Server.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Server.owner()
    if type(Server.adapters.owner) == "function" then return Server.adapters.owner() end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.owner) == "function" then return arrivals.owner() end
    return nil
end

function Server.vehicle(id)
    if type(Server.adapters.vehicle) == "function" then return Server.adapters.vehicle(id) end
    if type(getVehicleById) ~= "function" then return nil end
    local read, car = pcall(getVehicleById, id)
    if read then return car end
    return nil
end

function Server.shellFor(uid, generation)
    if type(Server.adapters.shellFor) == "function" then return Server.adapters.shellFor(uid, generation) end
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.findNpc) ~= "function" then return nil end
    local read, shell = pcall(demo.findNpc, uid, generation)
    if read then return shell end
    return nil
end

function Server.actorFor(uid)
    if type(Server.adapters.actorFor) == "function" then return Server.adapters.actorFor(uid) end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    local read, actor = pcall(registry.read, uid)
    if read then return actor end
    return nil
end

function Server.switches()
    local settings = ProjectALife.Settings
    local world
    if type(settings) == "table" then world = settings.current end
    if type(world) ~= "table" then return {} end
    return {
        carDriveBy = world.carDriveBy,
        carPullUp = world.carPullUp,
        carReinforcements = world.carReinforcements,
        carDriveOff = world.carDriveOff,
        driveByWeaveTiles = world.carDriveByWeaveTiles,
        pursuit = world.carPursuit,
        pursuitRam = world.carPursuitRam,
        driverSkill = world.carDriverSkill,
        pursuitSeconds = world.carPursuitSeconds,
        hullCover = world.carHullCover,
    }
end

function Server.moduleAllows(actor)
    local registry = ProjectALife.ModuleRegistry
    if registry == nil or type(registry.allows) ~= "function" or type(actor) ~= "table" then return true end
    local allowed = true
    pcall(function() allowed = registry.allows(actor, "carcrew") ~= false end)
    return allowed
end

function Server.liveRecords()
    local count = 0
    for _ in pairs(Server.records) do count = count + 1 end
    return count
end

function Server.readXyz(body)
    return body:getX(), body:getY(), body:getZ()
end

function Server.xy(body)
    local read, x, y, z = pcall(Server.readXyz, body)
    if not read then return nil, nil, nil end
    return x, y, z
end

function Server.fuelShare(car)
    local share = 0
    pcall(function()
        if car == nil or type(car.getPartById) ~= "function" then return end
        local tank = car:getPartById("GasTank")
        if tank == nil or type(tank.getContainerCapacity) ~= "function" then return end
        local capacity = tonumber(tank:getContainerCapacity()) or 0
        if capacity <= 0 then return end
        share = (tonumber(tank:getContainerContentAmount()) or 0) / capacity * 100
    end)
    return share
end

function Server.readSpeed(car)
    return math.abs(tonumber(car:getCurrentSpeedKmHour()) or 0)
end

function Server.speedKmh(car)
    local read, speed = pcall(Server.readSpeed, car)
    if read then return speed end
    return 0
end

function Server.readHeading(car)
    if car == nil or type(car.getForwardVector) ~= "function" or Vector3f == nil then return nil end
    local scratch = Server.headingScratch
    if scratch == nil then
        scratch = Vector3f.new()
        Server.headingScratch = scratch
    end
    local forward = car:getForwardVector(scratch)
    if forward == nil then return nil end
    return math.atan2(forward:z(), forward:x())
end

function Server.heading(car)
    local read, heading = pcall(Server.readHeading, car)
    if read then return heading end
    return nil
end

function Server.hull(car)
    local x, y = Server.xy(car)
    local heading = Server.heading(car)
    if x == nil or heading == nil then return nil end
    local halfWidth, halfLength, engine = 1.0, 2.3, 1
    pcall(function()
        local route = ProjectALife.DrivingRoute
        if route ~= nil and type(route.dimensions) == "function" then
            local w, l = route.dimensions(car, 0)
            if tonumber(w) ~= nil and tonumber(l) ~= nil then halfWidth, halfLength = tonumber(w), tonumber(l) end
        end
    end)
    pcall(function()
        local area = car:getScript():getAreaById("Engine")
        local at = area ~= nil and tonumber(area:getY()) or nil
        if at ~= nil and at < 0 then engine = -1 end
    end)
    return { x = x, y = y, heading = heading, halfWidth = halfWidth, halfLength = halfLength, engine = engine }
end

function Server.seatSideName(car, seat)
    local side
    pcall(function()
        if car == nil or type(car.getPassengerDoor) ~= "function" then return end
        local door = car:getPassengerDoor(seat)
        if door == nil or type(door.getId) ~= "function" then return end
        local id = tostring(door:getId() or "")
        if string.find(id, "Left", 1, true) then side = "left"
        elseif string.find(id, "Right", 1, true) then side = "right" end
    end)
    return side
end

function Server.targetSide(car, seat, tx, ty)
    local sx, sy = Server.xy(car)
    if sx == nil or tx == nil then return nil end
    local heading = Server.heading(car)
    if heading == nil then return nil end
    local bearing = math.atan2(ty - sy, tx - sx)
    return ProjectALife.CarFire.sideOf(ProjectALife.DrivingRoute.wrap(bearing - heading))
end

function Server.crewOf(record)
    local owner = Server.owner()
    local binding = owner ~= nil and owner.bindings ~= nil and owner.bindings[record.vehicleId] or nil
    if type(binding) ~= "table" or type(binding.crew) ~= "table" then return {} end
    return binding.crew
end

function Server.readVehicle(shell)
    local seats = ProjectALife.DrivingSeats
    return seats and seats.vehicle(shell) or shell:getVehicle()
end

function Server.seatedCount(record, car)
    local seated = 0
    for _, spec in ipairs(Server.crewOf(record)) do
        local shell = Server.shellFor(spec.uid, spec.generation)
        if shell ~= nil then
            local read, inCar = pcall(Server.readVehicle, shell)
            if read and inCar == car then seated = seated + 1 end
        end
    end
    return seated
end

function Server.targetPoint(record)
    if type(record.target) ~= "table" then return nil end
    local player = record.target.player
    if player ~= nil then
        local x, y, z = Server.xy(player)
        if x ~= nil then return x, y, z end
    end
    return tonumber(record.target.x), tonumber(record.target.y), tonumber(record.target.z) or 0
end

Server.optionKeys = { "moraleBroken", "dry", "odds", "oddsHeldMs", "inContact", "disengaged",
    "hasRadio", "raidWaves", "callPending", "callsMade", "hoursSinceCall", "worldSlots",
    "roadReaches", "lostShare", "leaderDown", "holdingField", "warningOn", "playerDangerous",
    "robberyBloc", "robberyReady", "mission" }

function Server.startFacts(kind, car, options)
    options = type(options) == "table" and options or {}
    local facts = {
        switches = Server.switches(),
        moduleAllows = options.moduleAllows,
        liveRecords = Server.liveRecords(),
        hasRecord = Server.records[options.vehicleId] ~= nil,
        crewSize = tonumber(options.crewSize) or 0,
        seatedCrew = tonumber(options.seatedCrew) or 0,
        shooters = tonumber(options.shooters) or 0,
        freeSeats = tonumber(options.freeSeats) or 0,
        carLoaded = car ~= nil,
        carPlayerOwned = options.carPlayerOwned,
        carWrecked = options.carWrecked,
        carUpright = options.carUpright ~= false,
        carFuel = options.carFuel,
        carEngineWorks = options.carEngineWorks ~= false,
        carDistance = options.carDistance,
        targetKnown = options.targetKnown,
        hostileScope = options.hostileScope,
        corridorDistance = options.corridorDistance,
        groupId = options.groupId,
        playerKey = options.playerKey,
    }
    for _, key in ipairs(Server.optionKeys) do
        if options[key] ~= nil then facts[key] = options[key] end
    end
    if car ~= nil then
        if facts.carFuel == nil then facts.carFuel = Server.fuelShare(car) end
        if facts.carWrecked == nil then
            local wrecked = false
            pcall(function() wrecked = car:isBurntOrSmashed() == true end)
            facts.carWrecked = wrecked
        end
        if facts.carPlayerOwned == nil then
            local mode = ProjectALife.DrivingCarMode
            if mode ~= nil and type(mode.player) == "function" then
                local owned = false
                pcall(function() owned = mode.player(options.vehicleId) == true end)
                facts.carPlayerOwned = owned
            end
        end
    end
    return facts
end

Server.passExtendTiles = { 18, 36 }

function Server.sites()
    if type(Server.adapters.sites) == "function" then return Server.adapters.sites() end
    local ok, sites = pcall(require, "ProjectALife/Driving/ALifeVehicleArrivalSites")
    if ok and type(sites) == "table" then return sites end
    return ProjectALife.VehicleArrivalSites
end

function Server.passRoute(player, target)
    local sites = Server.sites()
    if type(sites) ~= "table" or type(sites.context) ~= "function" or type(sites.find) ~= "function" then
        return nil, "sites_unavailable"
    end
    if type(target) ~= "table" or tonumber(target.x) == nil then return nil, "no_target" end
    local scene, site, why
    local ok = pcall(function()
        scene = sites.context(player)
        site, why = sites.find(scene, target)
    end)
    if not ok then return nil, "site_scan_failed" end
    if site == nil or type(site.route) ~= "table" or #site.route < 2 then return nil, why or "no_road_to_target" end

    local route, reason = Server.extendPast(sites, scene, site.route, Server.passExtendTiles)
    if route == nil then return nil, reason end
    return route, site
end

Server.exitExtendTiles = { 30, 60, 90 }

function Server.extendPast(sites, scene, source, reaches)
    if type(source) ~= "table" or #source < 2 then return nil, "no_route" end
    local route = {}
    for index = 1, #source do
        local point = source[index]
        route[index] = { x = point.x, y = point.y }
    end
    local arrived = #route
    local last, before = route[#route], route[#route - 1]
    local dx, dy = last.x - before.x, last.y - before.y
    local span = math.sqrt(dx * dx + dy * dy)
    if span > 0.001 then
        for _, reach in ipairs(reaches or Server.passExtendTiles) do
            local x, y = last.x + dx / span * reach, last.y + dy / span * reach
            local onRoad = true
            if type(sites) == "table" and type(sites.road) == "function" then
                local asked, answer = pcall(sites.road, scene, x, y)
                onRoad = asked and answer ~= false
            end
            if not onRoad then break end
            route[#route + 1] = { x = x, y = y }
        end
    end
    if #route <= arrived and span > 0.001 then Server.passBend(sites, scene, route, last, dx / span, dy / span) end
    if #route <= arrived then return nil, "no_room_to_pass" end
    return route
end

Server.passBendRadians = { 0, 0.3, -0.3, 0.6, -0.6 }
Server.passBendStep = 6
Server.passBendSteps = 8
Server.passBendMinTiles = 18

function Server.passBend(sites, scene, route, last, ux, uy)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("cars7_pass_bend") ~= true then return false end
    if type(sites) ~= "table" or type(sites.road) ~= "function" then return false end
    local best, bestReach
    for _, angle in ipairs(Server.passBendRadians) do
        local c, s = math.cos(angle), math.sin(angle)
        local vx, vy = ux * c - uy * s, ux * s + uy * c
        local reach = 0
        for step = 1, Server.passBendSteps do
            local d = step * Server.passBendStep
            local asked, answer = pcall(sites.road, scene, last.x + vx * d, last.y + vy * d)
            if not (asked and answer ~= false) then break end
            reach = d
        end
        if reach >= Server.passBendMinTiles and (bestReach == nil or reach > bestReach) then best, bestReach = { vx, vy }, reach end
    end
    if best == nil then return false end
    route[#route + 1] = { x = last.x + best[1] * bestReach, y = last.y + best[2] * bestReach }
    return true
end

Server.besideTiles = 3
Server.besideReach = 30

Server.weave = { reach = 45, step = 4, wavelength = 24, maxPoints = 60, defaultTiles = 2, maxTiles = 4 }

function Server.driveByWeave()
    local value = tonumber(Server.switches().driveByWeaveTiles)
    if value == nil or value ~= value then value = Server.weave.defaultTiles end
    if value < 0 then value = 0 end
    if value > Server.weave.maxTiles then value = Server.weave.maxTiles end
    return value
end

function Server.weaveRoute(sites, scene, source, target, amplitude)
    amplitude = tonumber(amplitude) or 0
    if amplitude <= 0 or type(source) ~= "table" or #source < 2 or type(target) ~= "table" then return source end
    local tx, ty = tonumber(target.x), tonumber(target.y)
    if tx == nil or ty == nil then return source end
    local cfg = Server.weave
    local wave = cfg.wavelength
    if ProjectALife.Driveby2 ~= nil then wave, amplitude = ProjectALife.Driveby2.weave(wave, amplitude) end
    local step = cfg.step
    local dense, along
    for _ = 1, 4 do
        dense, along = { { x = source[1].x, y = source[1].y, kind = source[1].kind } }, { 0 }
        local total = 0
        for index = 2, #source do
            local a, b = source[index - 1], source[index]
            local span = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
            local pieces = math.max(1, math.ceil(span / step))
            for piece = 1, pieces do
                local share = piece / pieces
                total = total + span / pieces
                dense[#dense + 1] = { x = a.x + (b.x - a.x) * share, y = a.y + (b.y - a.y) * share,
                    kind = piece == pieces and b.kind or nil }
                along[#along + 1] = total
            end
        end
        if #dense <= cfg.maxPoints then break end
        step = step * 2
    end
    if #dense > cfg.maxPoints then return source end
    local first, last
    for index, point in ipairs(dense) do
        if math.sqrt((point.x - tx) ^ 2 + (point.y - ty) ^ 2) <= cfg.reach then
            first = first or index
            last = index
        end
    end
    if first == nil or last - first < 3 then return source end
    local base = {}
    for index, point in ipairs(dense) do base[index] = { x = point.x, y = point.y } end
    local from, to = along[first], along[last]
    for index = first + 1, last - 1 do
        local dx, dy = base[index + 1].x - base[index - 1].x, base[index + 1].y - base[index - 1].y
        local span = math.sqrt(dx * dx + dy * dy)
        if span > 0.001 then
            local nx, ny = -dy / span, dx / span
            local share = (along[index] - from) / (to - from)
            local offset = amplitude * math.sin(math.pi * share) * math.sin(2 * math.pi * (along[index] - from) / wave)
            for _, scale in ipairs({ 1, 0.5, 0 }) do
                local x, y = base[index].x + nx * offset * scale, base[index].y + ny * offset * scale
                if scale == 0 or Server.roadLine(sites, scene, base[index].x, base[index].y, x, y) then
                    dense[index].x, dense[index].y = x, y
                    break
                end
            end
        end
    end
    return dense
end

function Server.roadLine(sites, scene, ax, ay, bx, by)
    if type(sites) ~= "table" or type(sites.road) ~= "function" then return true end
    local span = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    local steps = math.max(1, math.ceil(span / 1.5))
    for step = 1, steps do
        local x, y = ax + (bx - ax) * step / steps, ay + (by - ay) * step / steps
        local asked, answer = pcall(sites.road, scene, x, y)
        if not asked or answer == false or answer == nil then return false end
    end
    return true
end

function Server.besideRoute(sites, scene, source, target)
    if type(source) ~= "table" or #source < 2 or type(target) ~= "table" then return nil, "no_route" end
    local px, py = tonumber(target.x), tonumber(target.y)
    if px == nil or py == nil then return nil, "no_target" end
    local last, before = source[#source], source[#source - 1]
    local dx, dy = last.x - before.x, last.y - before.y
    local span = math.sqrt(dx * dx + dy * dy)
    if span < 0.001 then return nil, "no_heading" end
    local ux, uy = dx / span, dy / span
    local nx, ny = -uy, ux
    local along = (px - last.x) * ux + (py - last.y) * uy
    along = math.max(-(span - 1), math.min(Server.besideReach, along))
    local fx, fy = last.x + ux * along, last.y + uy * along
    local side = (px - fx) * nx + (py - fy) * ny
    local offsets = { 0 }
    if math.abs(side) < Server.besideTiles - 0.5 then
        offsets = { side - Server.besideTiles, side + Server.besideTiles }
        if side < 0 then offsets = { side + Server.besideTiles, side - Server.besideTiles } end
    end
    for _, offset in ipairs(offsets) do
        local sx, sy = fx + nx * offset, fy + ny * offset
        if Server.roadLine(sites, scene, last.x, last.y, sx, sy) then
            local route = {}
            for index = 1, #source - 1 do route[index] = { x = source[index].x, y = source[index].y, kind = source[index].kind } end
            route[#route + 1] = { x = sx, y = sy, kind = "dismount" }
            return route
        end
    end
    return nil, "no_road_beside_target"
end

function Server.adopt(kind, vehicleId, options)
    if Server.attackOwns({vehicleId=vehicleId}) then return nil, "attack_active" end
    options = type(options) == "table" and options or {}
    local now = Server.now()
    local record = {
        kind = kind, phase = Car.phases[kind] ~= nil and Car.phases[kind][1] or "done",
        startedAtMs = now, laps = 0, oneLap = true, adopted = true,
        vehicleId = vehicleId, target = options.target, nextShotMs = {},
    }
    Car.stamp(record, "phaseUntilMs", now, Car.phaseMs(kind, record.phase) * 4)
    Car.stamp(record, "staleAtMs", now, Car.settings.staleMs)
    Server.records[vehicleId] = record
    ProjectALife.PursuitServer.attach(record, options.pursuit)
    Server.metrics.started = Server.metrics.started + 1
    Server.log("car action adopted: " .. tostring(kind) .. " car=" .. tostring(vehicleId))
    if kind == "drive_by" and ProjectALife.Driveby2 ~= nil then ProjectALife.Driveby2.adopted(record) end
    return record
end

Server.speedFor = { approach = "approachKmh", run = "passKmh", break_off = "exitKmh", chase = "chaseKmh", done = "exitKmh" }

function Server.flag(name, default)
    local value = Server.switches()[name]
    if value == nil then return default end
    return value == true
end

function Server.skillOn()
    return Server.flag("driverSkill", true) and ProjectALife.DriverSkill ~= nil
end

function Server.pursuitOn()
    return Server.flag("pursuit", true) and ProjectALife.DrivingPursuit ~= nil
end

function Server.pursuitMs()
    local value = tonumber(Server.switches().pursuitSeconds)
    if value == nil or value ~= value then value = 60 end
    return math.max(10, math.min(300, value)) * 1000
end

function Server.driverUid(record)
    for _, spec in ipairs(Server.crewOf(record)) do
        if tonumber(spec.seat) == 0 then return spec.uid end
    end
    return nil
end

function Server.session(record)
    local owner = Server.owner()
    return owner ~= nil and type(owner.sessions) == "table" and owner.sessions[record.vehicleId] or nil
end

function Server.attackOwns(record)
    if record.attack then return false end
    local session = Server.session(record)
    local attack = ProjectALife.CarAttack
    return attack and type(attack.active) == "function" and attack.active(session)
        or session and session.pursuit and session.pursuit.attack == true and not session.pursuit.over or false
end

function Server.retire(record, reason)
    if record.fireRows and ProjectALife.CarFireServer then
        ProjectALife.CarFireServer.settleRows(record.fireRows, Server.now(), true)
    end
    if Server.records[record.vehicleId] == record then Server.records[record.vehicleId] = nil end
    record.chasing, record.phase, record.reason = false, "done", reason
end

function Server.drivebyChaseOn()
    local experiments = ProjectALife.Experiments
    return experiments == nil or type(experiments.enabled) ~= "function" or experiments.enabled("ghsync_driveby_chase")
end

function Server.pursuitWanted(record, car)
    if Server.attackOwns(record) then return false end
    if not (record.pursuitEncounter or Server.drivebyChaseOn()) then return false end
    if not Server.pursuitOn() or record.chased or record.hostileScope ~= true then return false end
    local player = type(record.target) == "table" and record.target.player or nil
    if player == nil then return false end
    local dead = false
    pcall(function() dead = player:isDead() == true end)
    if dead or Server.seatedCount(record, car) <= 0 then return false end
    local session = Server.session(record)
    return session ~= nil and session.pursuit == nil
end

function Server.sightClear(sx, sy, sz, tx, ty, tz)
    if type(Server.adapters.sightClear) == "function" then return Server.adapters.sightClear(sx, sy, sz, tx, ty, tz) end
    local sight = ProjectALife.Sight
    if sight == nil or type(sight.between) ~= "function" then return true end
    local answer
    local read = pcall(function() answer = sight.between(sx, sy, sz, tx, ty, tz) end)
    if not read then return true end
    return not (type(sight.hides) == "function" and sight.hides(answer))
end

function Server.chaseTarget(record)
    local player = record.target.player
    local last, seenAt, seen = nil, -1e9, true
    return function()
        local x, y, dead
        pcall(function() x, y, dead = player:getX(), player:getY(), player:isDead() == true end)
        if x == nil or not ProjectALife.PursuitServer.connected(player) then return nil end
        local now = Server.now()
        local vx, vy = 0, 0
        if last ~= nil and now > last.at then
            vx, vy = (x - last.x) / ((now - last.at) / 1000), (y - last.y) / ((now - last.at) / 1000)
            local speed = math.sqrt(vx * vx + vy * vy)
            if speed > 12 then vx, vy = vx / speed * 12, vy / speed * 12 end
        end
        last = { x = x, y = y, at = now }
        if now - seenAt >= 500 then
            seenAt = now
            seen = true
            local leader = Server.crewOf(record)[1]
            local shell = leader ~= nil and Server.shellFor(leader.uid, leader.generation) or nil
            if shell ~= nil then
                local sx, sy, sz = Server.xy(shell)
                local _, _, pz = Server.xy(player)
                if sx ~= nil then seen = Server.sightClear(sx, sy, sz or 0, x, y, pz or sz or 0) end
            end
        end
        return { x = x, y = y, vx = vx, vy = vy, seen = seen, dead = dead }
    end
end

function Server.beginChase(record)
    if Server.attackOwns(record) then return false end
    local session = Server.session(record)
    local pursuit = ProjectALife.DrivingPursuit
    if session == nil or pursuit == nil then return false end
    local exit = {}
    for index = session.waypoint or 1, #(session.route or {}) do
        local point = session.route[index]
        exit[#exit + 1] = { x = point.x, y = point.y, kind = point.kind }
    end
    record.pursuitExit = record.pursuitExit or exit
    local started = pursuit.begin(session, { target = Server.chaseTarget(record), exit = record.pursuitExit, ram = Server.flag("pursuitRam", false),
        tracking = record.pursuitEncounter ~= nil,
        maxMs = record.pursuitDeadline and math.max(1, record.pursuitDeadline - Server.now()) or Server.pursuitMs() }, Server.now())
    if started == nil then return false end
    record.chasing = true
    Server.log("drive-by chase begins: car=" .. tostring(record.vehicleId) .. " ram=" .. tostring(started.ram))
    return true
end

function Server.chaseState(record)
    local session = Server.session(record)
    if session == nil or session.pursuit == nil then return true, "no_session" end
    if session.pursuit.over then return true, session.pursuit.why end
    return false
end

function Server.chaseDone(vehicleId)
    local record = Server.records[vehicleId]
    if record == nil or record.chasing ~= true then return false end
    record.chaseContact = true
    Server.finish(record, "chase_contact")
    return true
end

function Server.bailed(vehicleId, session)
    local bail = type(session) == "table" and session.bail or nil
    if bail == nil then return false end
    local record = Server.records[vehicleId]
    if record ~= nil then Server.finish(record, "bail_" .. tostring(bail.why)) end
    return true
end

function Server.bailOutcome(binding, session, car)
    local player = type(binding) == "table" and binding.player or nil
    local crew = type(binding) == "table" and binding.crew or {}
    local relations, warning = ProjectALife.Relations, ProjectALife.ModuleWarning
    local outcome, point = "fight", nil
    if player ~= nil and relations ~= nil and type(relations.hostileToPlayer) == "function" then
        local hostile = false
        for _, spec in ipairs(crew) do
            local actor = Server.actorFor(spec.uid)
            if actor ~= nil then
                local ok, answer = pcall(relations.hostileToPlayer, actor, player)
                hostile = hostile or (ok and answer == true)
                if warning ~= nil and type(warning.kosFor) == "function" then
                    local asked, kos = pcall(warning.kosFor, actor, player)
                    hostile = hostile or (asked and kos == true)
                end
            end
            if hostile then break end
        end
        if not hostile then
            local px, py = Server.xy(player)
            local cx, cy = Server.xy(car)
            if px ~= nil and cx ~= nil then
                local dx, dy = cx - px, cy - py
                local length = math.sqrt(dx * dx + dy * dy)
                if length < 0.5 then dx, dy, length = 1, 0, 1 end
                outcome, point = "flee", { x = cx + dx / length * 45, y = cy + dy / length * 45, z = 0 }
            end
        end
    end
    local bail = type(session) == "table" and session.bail or {}
    Server.log("bail: car=" .. tostring(car ~= nil and car:getId() or "?") .. " why=" .. tostring(bail.why) .. " kind=" .. tostring(bail.kind)
        .. " outcome=" .. outcome .. " crew=" .. tostring(#crew))
    return outcome, point
end

function Server.skillOf(record)
    if record.skill == nil then record.skill = ProjectALife.DriverSkill.of(Server.driverUid(record)) end
    return record.skill
end

function Server.setSpeed(record, kmh)
    if Server.attackOwns(record) then return false end
    local owner = Server.owner()
    local session = owner ~= nil and type(owner.sessions) == "table" and owner.sessions[record.vehicleId] or nil
    if record.speedKmh == kmh and session ~= nil and record.speedToken == session.token then return false end
    local tuning = ProjectALife.DrivingTuning
    if session == nil or tuning == nil or type(tuning.apply) ~= "function" then return false end
    local applied = false
    pcall(function()
        local values = tuning.copy(session.tuning)
        local skill = ProjectALife.DriverSkill
        if not record.pursuitEncounter and Server.skillOn() and skill ~= nil then
            values.speedKmh = kmh * skill.speedMultiplier(Server.skillOf(record))
            local field = type(tuning.byKey) == "table" and tuning.byKey.cornering or nil
            if field ~= nil then values.cornering = tuning.default(field) * skill.cornerMultiplier(Server.skillOf(record)) end
        else
            values.speedKmh = kmh
        end
        if tuning.byKey and tuning.byKey.speedKmh then values.speedKmh = math.min(values.speedKmh, tuning.maxOf(tuning.byKey.speedKmh)) end
        tuning.apply(session, values)
        if record.style ~= nil then session.style = record.style end
        applied = true
    end)
    if applied then
        record.speedKmh, record.speedToken = kmh, session.token
        owner.tunings[record.vehicleId] = tuning.copy(session.tuning)
        if isServer() and session.player ~= nil and not record.pursuitEncounter then
            record.paceSerial = (record.paceSerial or 0) + 1
            owner.send(session.player, "paceUpdate", { token = session.token, trip = session.trip or 0,
                vehicleId = record.vehicleId, serial = record.paceSerial, tuning = session.tuning, style = record.style })
        end
    end
    return applied
end

function Server.styleFor(record)
    local style = ProjectALife.DrivingStyle
    if style == nil then return nil end
    local role
    if record.hostileScope == false then
        role = "civilian"
    elseif record.hostileScope == true and (record.phase == "break_off" or record.phase == "chase" or record.phase == "done") then
        role = "hostile_active"
    end
    if ProjectALife.Cars5 ~= nil then role = ProjectALife.Cars5.driveByRole(record, role) end
    return style.pick(role, style.baseId())
end

function Server.paceDriveBy(record)
    local key = Server.speedFor[record.phase]
    if key == nil then return false end
    local fire, style = ProjectALife.CarFire, ProjectALife.DrivingStyle
    local kmh = Car.settings[key]
    record.style = Server.styleFor(record)
    if record.phase == "run" and fire ~= nil then
        kmh = fire.passKmh(fire.mode())
    elseif style ~= nil and record.style ~= nil then
        kmh = style.scaleKmh(kmh, record.style)
    end
    if ProjectALife.Anim3 ~= nil then kmh = ProjectALife.Anim3.driveKmh(kmh, record.phase) end
    if ProjectALife.CarsFx ~= nil then kmh = ProjectALife.CarsFx.phaseKmh(kmh, record.phase) end
    if ProjectALife.Cars4 ~= nil then kmh = ProjectALife.Cars4.driveBy(kmh, record, Server.vehicle(record.vehicleId), Server.xy, Server.targetPoint) end
    local applied = Server.setSpeed(record, kmh)
    if ProjectALife.Driveby2 ~= nil then ProjectALife.Driveby2.paced(record, kmh, applied) end
    return applied
end

function Server.finishDriveBy(vehicleId, car, crew)
    local record = Server.records[vehicleId]
    if record ~= nil then Server.finish(record, "drove_off") end
    local service, registry = ProjectALife.DebugService, ProjectALife.ActorRegistry
    local purged = 0
    for _, spec in ipairs(type(crew) == "table" and crew or {}) do
        pcall(function()
            local actor = registry ~= nil and registry.read(spec.uid) or nil
            if actor ~= nil and service ~= nil and type(service.purgeActor) == "function"
                    and service.purgeActor(actor, "drive_by_gone") then
                purged = purged + 1
            end
        end)
    end
    local arrival = ProjectALife.VehicleArrivalVehicle
    if car ~= nil and arrival ~= nil and type(arrival.remove) == "function" then pcall(arrival.remove, car) end
    Server.log("drive-by gone: car=" .. tostring(vehicleId) .. " crew removed=" .. purged)
    return purged
end

function Server.drive(record, route)
    if Server.attackOwns(record) then return false, "attack_active" end
    local lifecycle, tuning = ProjectALife.DrivingLifecycle, ProjectALife.DrivingTuning
    local arrivals = ProjectALife.VehicleArrivals
    local owner = Server.owner()
    local car = Server.vehicle(record.vehicleId)
    if lifecycle == nil or owner == nil or car == nil then return false, "driving_unavailable" end
    if type(route) ~= "table" or #route < 2 then return false, "no_route" end
    local crew = Server.crewOf(record)
    if #crew == 0 then return false, "no_crew_binding" end
    local started, why = false, nil
    pcall(function()
        local id, now = record.vehicleId, Server.now()
        local copy = tuning ~= nil and type(tuning.copy) == "function" and tuning.copy() or nil
        if copy ~= nil and ProjectALife.CarsFx ~= nil then ProjectALife.CarsFx.cruise(copy, record.kind) end
        local old = { systemArrival = false, tuning = copy, route = route,
            speedKmh = copy ~= nil and copy.speedKmh or nil,
            cruiseSpeed = copy ~= nil and copy.speedKmh ~= nil and copy.speedKmh / 3.6 or nil }
        local session, reason = lifecycle.create(owner, old, car, crew,
            lifecycle.operation("car-action", id, now), route)
        if session == nil then why = reason return end
        owner.tunings = owner.tunings or {}
        owner.allowRiders = owner.allowRiders or {}
        owner.carModes = owner.carModes or {}
        owner.tunings[id] = copy
        owner.allowRiders[id] = false
        owner.carModes[id] = "npc"
        if type(isServer) == "function" and isServer() then
            local held = lifecycle.suspend(owner, session, false)
            if held == nil then why = "no_controller" return end
            held.resume, held.handoff = true, true
        else
            local binding = type(owner.bindings) == "table" and owner.bindings[id] or nil
            if binding ~= nil and type(owner.departures) == "table" then
                owner.departures[id] = { revision = binding.revision,
                    options = { route = route, speedKmh = copy ~= nil and copy.speedKmh or nil } }
            else
                Server.log("car action has no departure order: car=" .. tostring(id) .. " binding=" .. tostring(binding ~= nil))
            end
        end
        session.carAction = true
        record.sessionToken = session.token
        if arrivals ~= nil and type(arrivals.active) == "table" then arrivals.active[id] = car end
        started = true
    end)
    if not started then
        Server.log("car action could not drive: car=" .. tostring(record.vehicleId) .. " reason=" .. tostring(why))
        return false, why or "drive_failed"
    end
    Server.log("car action driving: car=" .. tostring(record.vehicleId) .. " points=" .. #route)
    return true
end

function Server.begin(kind, vehicleId, options)
    if Server.attackOwns({vehicleId=vehicleId}) then return nil, "attack_active" end
    options = type(options) == "table" and options or {}
    options.vehicleId = vehicleId
    local car = Server.vehicle(vehicleId)
    local now = Server.now()
    local facts = Server.startFacts(kind, car, options)
    local record, reason = Car.begin(kind, facts, now)
    if record == nil then
        Server.metrics.refused = Server.metrics.refused + 1
        Server.log("car action refused: " .. tostring(kind) .. " car=" .. tostring(vehicleId)
            .. " reason=" .. tostring(reason))
        return nil, reason
    end
    record.vehicleId = vehicleId
    record.target = options.target
    record.route = options.route
    Server.records[vehicleId] = record
    Server.metrics.started = Server.metrics.started + 1
    Server.log("car action started: " .. tostring(kind) .. " car=" .. tostring(vehicleId))
    return record
end

function Server.log(line)
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" then pcall(log.add, line) end
end

function Server.driveByFacts(record, car)
    local tx, ty = Server.targetPoint(record)
    local facts = { abort = false }
    if car == nil then
        facts.abort = true
        return facts
    end
    local sx, sy = Server.xy(car)
    if sx == nil or tx == nil then
        facts.abort = true
        return facts
    end
    local distance = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    local reach = Car.reach()
    facts.onPassLeg = distance <= reach
    facts.passDone = record.phase == "run" and distance > reach
    facts.canLapAgain = record.oneLap ~= true and Server.seatedCount(record, car) > 0
    if record.phase == "break_off" then facts.chase = Server.pursuitWanted(record, car) end
    if record.phase == "chase" then
        facts.chaseOver, facts.chaseWhy = Server.chaseState(record)
        if Server.seatedCount(record, car) <= 0 and record.chaseContact ~= true then facts.abort = true end
    elseif Server.seatedCount(record, car) <= 0 then facts.abort = true end
    return facts
end

function Server.fireFacts(record, car, spec, shell)
    local tx, ty, tz = Server.targetPoint(record)
    local sx, sy = Server.xy(shell)
    local facts = {
        seatIsDriver = tonumber(spec.seat) == 0,
        speedKmh = Server.speedKmh(car),
        pursuit = record.pursuitEncounter ~= nil,
        hostileScope = record.hostileScope ~= false,
        fireMode = ProjectALife.CarFire.mode(),
        targetDistance = 1e9,
    }
    if tx ~= nil and sx ~= nil then
        facts.targetDistance = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    end
    local seat = tonumber(spec.seat) or 0
    facts.windowSideOpen = Rules ~= nil and type(Rules.openingAt) == "function"
        and Rules.openingAt(car, seat) == true or false
    if facts.windowSideOpen then
        local want = Server.targetSide(car, seat, tx, ty)
        local mine = Server.seatSideName(car, seat)
        if want ~= nil and mine ~= nil and want ~= mine then facts.windowSideOpen = false end
        if want == "ahead" or want == "behind" then facts.windowSideOpen = false end
    end
    if not facts.windowSideOpen and ProjectALife.Cars5 ~= nil and Rules ~= nil and type(Rules.openingAt) == "function"
            and Rules.openingAt(car, seat) == true then
        facts.windowSideOpen = ProjectALife.Cars5.sideFallback(Server, record, car, seat, Server.targetSide(car, seat, tx, ty))
    end
    facts.lineOfSight = true
    if tx ~= nil and sx ~= nil then
        local _, _, sz = Server.xy(shell)
        facts.lineOfSight = Server.sightClear(sx, sy, sz or 0, tx, ty, tz or sz or 0)
    end
    facts.targetZ = tz
    return facts
end

function Server.shoot(record, actor, shell, tx, ty, tz, now)
    if Server.attackOwns(record) or ProjectALife.CarFire.driver(shell) then return false end
    if record.attack and not ProjectALife.CarAttack.armed(shell) then return false end
    if record.attack and not ProjectALife.CarAttackEngagement.engages(actor, shell,
            record.target and record.target.player, now, true) then return false end
    record.nextShotMs = record.nextShotMs or {}
    if now < (record.nextShotMs[actor.uid] or 0) then return false end
    local player = type(record.target) == "table" and record.target.player or nil
    local combat = ProjectALife.Combat
    local fireServer, fire, skill = ProjectALife.CarFireServer, ProjectALife.CarFire, ProjectALife.DriverSkill
    record.fireRows = record.fireRows or {}
    local rs = record.fireRows[actor.uid]
    if rs == nil then
        rs = { nextShot = 0 }
        record.fireRows[actor.uid] = rs
    end
    if fireServer ~= nil then
        if not fireServer.guard(rs, actor, shell, now, { x = tx, y = ty, z = tz or 0 }) then return false end
    end
    if fire ~= nil then
        local chance = fire.accuracy(Server.speedKmh(Server.vehicle(record.vehicleId)))
        if Server.skillOn() then chance = math.min(1, chance * (0.5 + skill.of(actor.uid))) end
        chance = chance * (tonumber(record.penalty) or 1)
        record.rounds = (record.rounds or 0) + 1
        local roll = skill ~= nil and skill.hash(tostring(record.vehicleId) .. ":" .. tostring(actor.uid) .. ":" .. record.rounds)
            or ZombRand(1000000) / 1000000
        if roll >= chance then
            record.misses = (record.misses or 0) + 1
            local gap = Car.settings.shotMinMs
            if ProjectALife.Driveby2 ~= nil then
                ProjectALife.Driveby2.shot(record, shell)
                gap = ProjectALife.Driveby2.pace(record, shell, actor.uid, gap, now)
            end
            record.nextShotMs[actor.uid] = now + gap
            if fireServer ~= nil then
                fireServer.missAt(actor, shell, { kind = player ~= nil and "player" or "point", x = tx, y = ty, z = tz or 0, ref = player })
            end
            return true
        end
    end
    local sent = false
    if player ~= nil and combat ~= nil and type(combat.resolveAttack) == "function" then
        if type(combat.setPosture) == "function" then pcall(combat.setPosture, actor, shell, true, now) end
        local ok, fired = pcall(combat.resolveAttack, actor, shell, player, false)
        sent = ok and fired == true
    end
    if not sent then
        local gunner = ProjectALife.ModuleGunner
        if gunner ~= nil and type(gunner.order) == "function" then
            pcall(function() sent = gunner.order(actor, shell, { x = tx, y = ty, z = tz or 0 }, now) == true end)
        end
    end
    -- A passenger whose gun cannot reach the target (a pistol across a wide street) still leans out
    -- and aims. It fires anyway; the round is spent and passes wide, since it cannot hit from there.
    if not sent and player ~= nil and fireServer ~= nil then
        pcall(function()
            local weapon = fireServer.use("weapon", shell)
            local reach = weapon ~= nil and tonumber(fireServer.use("reachOf", shell, weapon)) or nil
            local sx, sy = Server.xy(shell)
            if reach ~= nil and sx ~= nil and (tx - sx) ^ 2 + (ty - sy) ^ 2 > reach * reach then
                sent = fireServer.missAt(actor, shell, { kind = "player", x = tx, y = ty, z = tz or 0, ref = player }) == true
            end
        end)
    end
    local interval = Car.settings.shotMinMs
    pcall(function()
        local weapons = ProjectALife.Weapons
        local weapon = weapons ~= nil and type(weapons.current) == "function" and weapons.current(shell) or shell:getPrimaryHandItem()
        if weapons ~= nil and weapon ~= nil and type(weapons.fireIntervalMs) == "function" then
            interval = math.max(Car.settings.shotMinMs, tonumber(weapons.fireIntervalMs(weapon)) or interval)
        end
    end)
    if ProjectALife.Driveby2 ~= nil then
        if sent then ProjectALife.Driveby2.shot(record, shell) end
        interval = ProjectALife.Driveby2.pace(record, shell, actor.uid, interval, now)
    end
    record.nextShotMs[actor.uid] = now + interval
    return sent
end

function Server.windowsDown(record, car)
    if record.windowsDown == true or car == nil then return 0 end
    record.windowsDown = true
    local opened = 0
    for _, spec in ipairs(Server.crewOf(record)) do
        local seat = tonumber(spec.seat) or 0
        if seat ~= 0 then
            pcall(function()
                local door = car:getPassengerDoor(seat)
                local part = door ~= nil and door:getChildWindow() or nil
                local window = part ~= nil and part:getWindow() or nil
                if window == nil or window:isDestroyed() or window:isOpen() then return end
                window:setOpen(true)
                if type(car.transmitPartWindow) == "function" then car:transmitPartWindow(part) end
                opened = opened + 1
            end)
        end
    end
    return opened
end

function Server.hostileScope(record)
    if record.attack then
        local crew = ProjectALife.CarAttack.crew(Server.owner(), Server.vehicle(record.vehicleId))
        for _, row in ipairs(crew or {}) do
            if row.spec.seat ~= 0 and ProjectALife.CarAttackEngagement.engages(row.actor, row.shell,
                    record.target and record.target.player, Server.now(), false) then return true, "attack" end
        end
        return false, "not_engaging"
    end
    if record.qa == true then return true, "qa" end
    if type(Server.adapters.hostileScope) == "function" then return Server.adapters.hostileScope(record) end
    local player = type(record.target) == "table" and record.target.player or nil
    local relations, warning = ProjectALife.Relations, ProjectALife.ModuleWarning
    if player == nil or relations == nil or type(relations.hostileToPlayer) ~= "function" then return true, "no_relations" end
    local hostile, leader = false, nil
    for _, spec in ipairs(Server.crewOf(record)) do
        local actor = Server.actorFor(spec.uid)
        if actor ~= nil then
            leader = leader or actor
            local ok, answer = pcall(relations.hostileToPlayer, actor, player)
            if ok and answer == true then hostile = true end
        end
    end
    if not hostile then return false, "not_hostile" end
    if warning ~= nil and type(warning.kosFor) == "function" and leader ~= nil then
        local ok, kos, _, raid = pcall(warning.kosFor, leader, player)
        if ok and kos ~= true and raid ~= true then return false, "warns_first" end
    end
    return true, "hostile"
end

Server.scopeRefreshMs = 3000

function Server.refreshScope(record, now)
    if record.scopeAt ~= nil and now - record.scopeAt < Server.scopeRefreshMs then return record.hostileScope end
    local scope, why = Server.hostileScope(record)
    record.scopeAt = now
    if scope ~= record.hostileScope or record.scopeWhy == nil then
        Server.log((record.kind == "pull_up" and "pull-up" or "drive-by") .. " " .. (scope and "fires" or "holds fire") .. ": car=" .. tostring(record.vehicleId) .. " reason=" .. tostring(why))
    end
    record.hostileScope, record.scopeWhy = scope, why
    return scope
end

function Server.fireWindow(record, car)
    if Server.attackOwns(record) then return 0 end
    if record.phase ~= "run" and not (record.phase == "chase" and record.pursuitEncounter) then return 0 end
    Server.windowsDown(record, car)
    local now = Server.now()
    Server.refreshScope(record, now)
    local tx, ty, tz = Server.targetPoint(record)
    if tx == nil then return 0 end
    local ordered = 0
    for _, spec in ipairs(Server.crewOf(record)) do
        local shell = Server.shellFor(spec.uid, spec.generation)
        local actor = shell ~= nil and Server.actorFor(spec.uid) or nil
        if shell ~= nil and actor ~= nil then
            local facts = Server.fireFacts(record, car, spec, shell)
            if Car.firing(record, facts, now) and Server.shoot(record, actor, shell, tx, ty, tz, now) then
                ordered = ordered + 1
            end
        end
    end
    Server.metrics.orders = Server.metrics.orders + ordered
    return ordered
end

function Server.factsFor(record, car)
    if record.kind == "drive_by" then return Server.driveByFacts(record, car) end
    if record.kind == "drive_off" and ProjectALife.CarLeaveServer ~= nil then
        return ProjectALife.CarLeaveServer.facts(record, car)
    end
    if record.kind == "pull_up" and ProjectALife.CarPullUpServer ~= nil then
        return ProjectALife.CarPullUpServer.facts(record, car)
    end
    return {}
end

function Server.finish(record, reason)
    Server.records[record.vehicleId] = nil
    local watchdog = ProjectALife.CarWatchdog
    if watchdog ~= nil and type(watchdog.clearCar) == "function" then watchdog.clearCar(Server.vehicle(record.vehicleId)) end
    Server.metrics.finished = Server.metrics.finished + 1
    Server.log("car action done: " .. tostring(record.kind) .. " car=" .. tostring(record.vehicleId)
        .. " reason=" .. tostring(reason))
end

function Server.step(record, now)
    if Server.attackOwns(record) then Server.retire(record, "attack_takeover") return "done", "attack_takeover" end
    local car = Server.vehicle(record.vehicleId)
    if record.pursuitEncounter then
        Server.refreshScope(record, now)
        local why = not Server.pursuitOn() and "disabled" or record.hostileScope ~= true and "not_hostile" or nil
        if not why then why = ProjectALife.PursuitServer.update(record, now) end
        if why then ProjectALife.PursuitServer.finish(record, why) return "done", why end
        local session = Server.session(record)
        if session == nil then return record.phase, "handoff" end
        if session.phase ~= "driving" then return record.phase, "boarding" end
        record.phase = "chase"
        if car ~= nil then Server.fireWindow(record, car) end
        if record.fireRows and ProjectALife.CarFireServer then ProjectALife.CarFireServer.settleRows(record.fireRows, now, false) end
        return record.phase, "pursuing"
    end
    local facts = Server.factsFor(record, car)
    local before = record.phase
    local phase, reason = Car.advance(record, facts, now)
    if phase ~= before then
        Server.log("car action phase: " .. tostring(record.kind) .. " car=" .. tostring(record.vehicleId) .. " "
            .. tostring(before) .. " -> " .. tostring(phase) .. " reason=" .. tostring(reason))
        if record.kind == "drive_by" and ProjectALife.Driveby2 ~= nil then ProjectALife.Driveby2.phase(record, before, phase, now) end
    end
    if phase == "chase" and record.kind == "drive_by" and not record.chasing then Server.beginChase(record) end
    if record.kind == "drive_by" and record.adopted == true then Server.paceDriveBy(record) end
    if phase == "run" and car ~= nil then Server.fireWindow(record, car) end
    if record.fireRows ~= nil and ProjectALife.CarFireServer ~= nil then
        local hold = ProjectALife.Driveby2 ~= nil and ProjectALife.Driveby2.holdAim(record)
        ProjectALife.CarFireServer.settleRows(record.fireRows, now, phase ~= "run" and not hold)
    end
    if phase == "done" and record.kind == "drive_off" and ProjectALife.CarLeaveServer ~= nil then
        ProjectALife.CarLeaveServer.after(record, reason)
    end
    if phase == "done" and record.kind == "pull_up" and ProjectALife.CarPullUpServer ~= nil then
        ProjectALife.CarPullUpServer.after(record, reason)
    end
    if phase == "done" and record.adopted ~= true then Server.finish(record, reason) end
    return phase, reason
end

function Server.protects(vehicleId)
    local record = Server.records[vehicleId]
    if record == nil then return false end
    return Car.protectedCar(record, Server.now())
end

function Server.tick()
    local probe = ProjectALife.Profiler
    local mark = probe ~= nil and probe.on and probe.nowMs() or nil
    local result = Server.tickBody()
    if mark ~= nil then probe.tickSpan("car", "actions", mark) end
    return result
end

function Server.tickBody()
    if type(isClient) == "function" and isClient() and not ProjectALife.MpGate.hostRuns() then return end
    local now = Server.now()
    if ProjectALife.Driveby2 ~= nil then ProjectALife.Driveby2.tick(Server, now) end
    if now < Server.nextTickMs then return end
    Server.nextTickMs = now + Car.settings.beatMs
    Server.metrics.ticks = Server.metrics.ticks + 1
    for vehicleId, record in pairs(Server.records) do
        if record.vehicleId == nil then record.vehicleId = vehicleId end
        Server.step(record, now)
    end
end

if Events ~= nil and Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCarActionServer", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeCarActionServer", Server.tick) or Server.tick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:Server.tick", Server.tick) or Server.tick) end end

return Server
