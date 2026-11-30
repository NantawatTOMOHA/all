require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeCars3"
require "ProjectALife/Driving/ALifeCars4"
require "ProjectALife/Driving/ALifeCarLife"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCars2Server"
require "ProjectALife/Driving/ALifeCars3Server"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/World/ALifeRoadGraph"

ProjectALife = ProjectALife or {}

local C4 = ProjectALife.Cars4
local CO = ProjectALife.CarOffline

local S = {
    world = {},
    fuel = {},
    pumps = {},
    scans = {},
    bad = {},
    rides = {},
    cursor = 0,
    nextFuelMs = 0,
    nextRideMs = 0,
    nextSweepMs = 0,
}
ProjectALife.Cars4Server = S
local W = S.world

function S.log(text)
    print("[ALIFE-CARS4] " .. tostring(text))
end

function S.reset()
    S.fuel, S.pumps, S.scans, S.bad, S.rides = {}, {}, {}, {}, {}
    S.cursor, S.nextFuelMs, S.nextRideMs, S.nextSweepMs = 0, 0, 0, 0
end

function S.use(name, ...)
    local fn = W[name]
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

function W.hours()
    if type(getGameTime) == "function" then return getGameTime():getWorldAgeHours() end
    return 0
end

function W.ledger() return ProjectALife.SquadLedger end

function W.graph() return ProjectALife.RoadGraph end

function W.cars2() return ProjectALife.Cars2Server end

function W.hosted() return type(isServer) == "function" and isServer() == true end

function W.fuelPct(car) return car:getRemainingFuelPercentage() end

function W.session(id)
    local owner = CO.world.owner()
    local s = owner ~= nil and type(owner.sessions) == "table" and owner.sessions[id] or nil
    if type(s) ~= "table" or type(s.route) ~= "table" then return nil end
    return s
end

function W.reroute(id, points)
    local s = S.use("session", id)
    if s == nil or s.bail ~= nil or s.braking or s.exitAt or (s.phase ~= nil and s.phase ~= "driving") then return false end
    s.route, s.waypoint = points, 1
    local n = s.navigation
    if type(n) == "table" then
        n.path, n.search, n.reverse = nil, nil, nil
        n.offPath, n.retryAt, n.scanAt = true, 0, 0
        n.obstacle, n.clearDistance = nil, math.huge
    end
    s.reversing, s.plannedReverse = nil, nil
    return true
end

function W.exitBody(npc, car)
    local seats = ProjectALife.DrivingSeats
    if (seats and seats.vehicle(npc) or npc:getVehicle()) == car then
        if seats then seats.exit(car, npc) else car:exitRSync(npc) end
    end
    ProjectALife.DrivingEntry.clear(npc)
    npc:setCollidable(true)
end

function W.unseat(car, spec)
    local npc = CO.world.crewBody(spec)
    if npc == nil or car == nil then return false end
    return pcall(W.exitBody, npc, car)
end

function W.inCar(car, spec)
    local npc = CO.world.crewBody(spec)
    local seats = ProjectALife.DrivingSeats
    return npc ~= nil and (seats and seats.vehicle(npc) or npc:getVehicle()) == car
end

function W.scanSquare(cx, cy, z, dx, dy)
    local cell = getCell()
    local square = cell ~= nil and cell:getGridSquare(cx + dx, cy + dy, z) or nil
    local objects = square ~= nil and square:getObjects() or nil
    if objects == nil then return nil end
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local units = object:getPipedFuelAmount()
        if units > 0 then
            local powered = square:hasGridPower() or (SandboxVars.AllowExteriorGenerator and square:haveElectricity())
            return { x = cx + dx, y = cy + dy, z = z, powered = powered == true }
        end
    end
    return nil
end

function W.pumpNear(car)
    local life = ProjectALife.CarLifeServer
    if life ~= nil and type(life.findPump) == "function" then return life.findPump(car) end
    return nil
end

function W.applyRefuel(car, plan, info)
    local life = ProjectALife.CarLifeServer
    local defaults = life ~= nil and life.defaults or nil
    if defaults ~= nil and type(defaults.applyFix) == "function" then return defaults.applyFix(car, "refuel", plan, info) == true end
    return false
end

function W.nearestPlayer(x, y)
    local best
    for _, p in ipairs(CO.world.players()) do
        local d = CO.dist(p.x, p.y, x, y)
        if best == nil or d < best then best = d end
    end
    return best
end

function W.shutOff(car)
    car:setHeadlightsOn(false)
    if car:isEngineRunning() then car:shutOff() end
end

function S.routeLeft(car)
    local points = CO.world.remaining(car)
    local sum, x, y = 0, car:getX(), car:getY()
    for index = 1, #points do
        sum = sum + CO.dist(x, y, points[index].x, points[index].y)
        x, y = points[index].x, points[index].y
    end
    return sum, points
end

function S.pumpKey(p)
    return tostring(p.x) .. ":" .. tostring(p.y)
end

function S.addPump(p)
    p.key = S.pumpKey(p)
    for index = 1, #S.pumps do
        if S.pumps[index].key == p.key then
            S.pumps[index].powered = p.powered
            return false
        end
    end
    S.pumps[#S.pumps + 1] = p
    C4.metrics.pumpsFound = C4.metrics.pumpsFound + 1
    return true
end

function S.scanStep(car, st)
    local r = C4.data.fuel
    for _ = 1, r.scanPerTick do
        local dx, dy = C4.nextCell(st, r.scanRadius)
        if dx == nil then
            st.done = true
            return true
        end
        local found = S.use("scanSquare", st.cx, st.cy, st.z, dx, dy)
        if found ~= nil then S.addPump(found) end
    end
    return false
end

function S.routeTo(car, p, speed)
    local x, y = car:getX(), car:getY()
    local trip = CO.plan(x, y, p.x, p.y, speed, "park")
    local route = {}
    if trip ~= nil then
        for index = 2, #trip.points - 1 do route[#route + 1] = { x = trip.points[index].x, y = trip.points[index].y } end
    end
    route[#route + 1] = { x = p.x, y = p.y, kind = "dismount" }
    return route
end

function S.begin(entry, car, mode, now, target)
    local left, remaining = S.routeLeft(car)
    local st = { mode = mode, since = now, crew = entry.crew, dest = entry.dest, tuning = entry.tuning, speed = entry.speedKmh or 60,
        carId = entry.carId, slot = 0, tries = 0, retryAt = 0 }
    local route
    if mode == "pump" then
        route = S.routeTo(car, target, st.speed)
        st.pump = target
    else
        local ahead = { { x = car:getX(), y = car:getY() } }
        for index = 1, #remaining do ahead[#ahead + 1] = remaining[index] end
        local sx, sy = C4.stopPoint(ahead, C4.data.fuel.stopAhead)
        if sx == nil then sx, sy = car:getX(), car:getY() end
        st.stop = { x = sx, y = sy }
        route = { { x = sx, y = sy, kind = "dismount" } }
    end
    if S.use("reroute", entry.carId, route) ~= true then return nil end
    st.phase = "goto"
    S.fuel[entry.carId] = st
    if mode == "pump" then C4.metrics.pumpTrips = C4.metrics.pumpTrips + 1 else C4.metrics.pulls = C4.metrics.pulls + 1 end
    S.log("car " .. tostring(entry.carId) .. " low on fuel, " .. (mode == "pump" and "drives to a station" or "pulls over"))
    return st
end

function S.refuelNow(st, car, now)
    local life = ProjectALife.CarLife
    local pump = S.use("pumpNear", car)
    local plan = life.refuelSource({ fuelPct = S.use("fuelPct", car), canPct = 0, pump = pump })
    if plan == nil then
        if st.pump ~= nil then S.bad[st.pump.key] = true end
        st.phase, st.mode, st.since = "search", "pull", now
        return false
    end
    local seconds = math.min(plan.seconds, C4.data.fuel.refuelMaxSec)
    st.plan, st.fixAt, st.phase = plan, now + seconds * 1000, "refuel"
    return true
end

function S.boardBack(st, car, now)
    local r = C4.data.fuel
    local x, y = car:getX(), car:getY()
    local hasDest = type(st.dest) == "table" and tonumber(st.dest.x) ~= nil and tonumber(st.dest.y) ~= nil
    local ready = true
    for _, spec in ipairs(st.crew or {}) do
        if not CO.world.bodyReady(spec) then ready = false end
    end
    local decision = C4.boardDecision({ hasDest = hasDest, dist = hasDest and CO.dist(x, y, st.dest.x, st.dest.y) or 0, crewReady = ready,
        tries = st.tries, now = now, retryAt = st.retryAt })
    if decision == "wait" then return false end
    if decision ~= "board" then
        if decision == "give_up" then C4.metrics.boardGaveUp = C4.metrics.boardGaveUp + 1 end
        S.fuel[st.carId] = nil
        S.log("car " .. tostring(st.carId) .. " crew stays put: " .. decision)
        return true
    end
    local trip = CO.plan(x, y, st.dest.x, st.dest.y, st.speed, "park")
    if trip == nil then
        S.fuel[st.carId] = nil
        return true
    end
    local route = {}
    for index = 1, #trip.points do route[index] = { x = trip.points[index].x, y = trip.points[index].y } end
    for _, spec in ipairs(st.crew or {}) do S.use("unseat", car, spec) end
    CO.world.dropBinding(st.carId)
    local ok = CO.world.seat(car, st.crew, route, trip, st.tuning)
    if not ok then
        st.tries, st.retryAt = st.tries + 1, now + r.boardRetryMs
        C4.metrics.boardRetries = C4.metrics.boardRetries + 1
        return false
    end
    S.fuel[st.carId] = nil
    C4.metrics.boards = C4.metrics.boards + 1
    S.log("car " .. tostring(st.carId) .. " crew boards again, " .. math.floor(trip.total) .. " tiles to go")
    return true
end

function S.fuelStep(st, now)
    local car = CO.world.car(st.carId)
    if car == nil then
        S.fuel[st.carId] = nil
        return false
    end
    local r = C4.data.fuel
    local x, y = car:getX(), car:getY()
    if st.phase == "goto" then
        local goal = st.pump or st.stop
        local near = CO.dist(x, y, goal.x, goal.y) <= r.arriveTiles
        if near or S.use("session", st.carId) == nil then
            if st.mode == "pump" then return S.refuelNow(st, car, now) end
            st.phase, st.since = "search", now
            return true
        end
        if now - st.since > r.gotoCapMs then
            if st.pump ~= nil then S.bad[st.pump.key] = true end
            st.phase, st.mode, st.since = "search", "pull", now
        end
        return false
    end
    if st.phase == "refuel" then
        if now < st.fixAt then return false end
        local info = { id = st.carId }
        if S.use("applyRefuel", car, st.plan, info) ~= true then
            if st.pump ~= nil then S.bad[st.pump.key] = true end
            st.phase, st.mode, st.since = "search", "pull", now
            return false
        end
        C4.metrics.refuels = C4.metrics.refuels + 1
        st.phase = "board"
        S.log("car " .. tostring(st.carId) .. " crew refuels at the pump")
        return true
    end
    if st.phase == "search" then
        if now - st.since >= r.giveUpMs then
            S.fuel[st.carId] = nil
            return false
        end
        local slot = math.floor((now - st.since) / r.liveSlotMs)
        if slot <= st.slot then return false end
        st.slot = slot
        local c3 = ProjectALife.Cars3
        local gap = S.use("townGap", x, y)
        local pct = c3.liveFind({ id = "c4:" .. tostring(st.carId) }, slot, gap)
        if pct == nil then return false end
        if S.use("cars2") == nil or S.use("cars2").use("applyRefuel", car, { source = "can", addPct = pct }, { id = st.carId }) ~= true then return false end
        C4.metrics.finds = C4.metrics.finds + 1
        st.phase = "board"
        S.log("car " .. tostring(st.carId) .. " crew found fuel, " .. math.floor(pct) .. " percent")
        return true
    end
    if st.phase == "board" then return S.boardBack(st, car, now) end
    return false
end

function W.townGap(x, y)
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.nearest) ~= "function" then return nil end
    local id, gap = graph.nearest(x, y, "town")
    if id == nil then return nil end
    return gap
end

function S.watch(entry, now)
    local car = CO.world.car(entry.carId)
    if car == nil or S.use("session", entry.carId) == nil then return false end
    local r = C4.data.fuel
    local x, y = car:getX(), car:getY()
    local near = S.use("nearestPlayer", x, y)
    if near == nil or near > r.watchReach then return false end
    local pct = S.use("fuelPct", car)
    if pct > r.lowPct then return false end
    local left = S.routeLeft(car)
    local scan = S.scans[entry.carId]
    local pump = C4.pickPump(S.pumps, x, y, r.pumpReach, S.bad)
    local gap
    if pump ~= nil then gap = CO.dist(x, y, pump.x, pump.y) end
    local decision = C4.fuelDecision({ fuelPct = pct, tripLeft = left, pumpTiles = gap, pumpPowered = pump ~= nil and pump.powered == true })
    if decision == "none" then return false end
    if decision == "pump" then
        S.scans[entry.carId] = nil
        return S.begin(entry, car, "pump", now, pump) ~= nil
    end
    if decision == "pull" then
        S.scans[entry.carId] = nil
        return S.begin(entry, car, "pull", now, nil) ~= nil
    end
    if scan == nil or (scan.done == true and now >= (scan.nextAt or 0)) then
        scan = { cx = math.floor(x), cy = math.floor(y), z = math.floor(car:getZ()), startMs = now }
        S.scans[entry.carId] = scan
        C4.metrics.scans = C4.metrics.scans + 1
        C4.metrics.lowSeen = C4.metrics.lowSeen + 1
    end
    if scan.done ~= true then
        if S.scanStep(car, scan) then scan.nextAt = now + r.rescanMs end
        return true
    end
    return false
end

function S.fuelTick(now)
    if not C4.on("cars4_live_fuel") or S.use("hosted") == true then return 0 end
    local work = 0
    for id, st in pairs(S.fuel) do
        if S.fuelStep(st, now) then work = work + 1 end
        if st.dead == true then S.fuel[id] = nil end
    end
    local entries = CO.world.liveBindings()
    local total = #entries
    local budget = C4.data.fuel.carsPerTick
    for _ = 1, math.min(total, budget) do
        S.cursor = S.cursor % total + 1
        local entry = entries[S.cursor]
        if entry ~= nil and S.fuel[entry.carId] == nil and S.ridesCar(entry.carId) == false then
            if S.watch(entry, now) then work = work + 1 end
        end
    end
    return work
end

function S.ridesCar(carId)
    for _, r in pairs(S.rides) do
        if r.carId == carId then return true end
    end
    return false
end

function S.rideCount()
    local count = 0
    for _ in pairs(S.rides) do count = count + 1 end
    return count
end

function S.rideBegin(q, task, tx, ty)
    local w = type(task) == "table" and task.world or nil
    local car = type(w) == "table" and w.car or nil
    local members = type(q) == "table" and type(q.members) == "table" and #q.members or 0
    local ok = C4.rideGate({ mounted = type(car) == "table", inTown = type(car) == "table" and car.inTown == true,
        rides = S.rideCount(), members = members })
    if not ok or S.rides[q.id] ~= nil then return false end
    S.rides[q.id] = { id = "r4:" .. tostring(q.id), squad = q.id, phase = "wait", since = CO.nowMs(), tx = tx, ty = ty, tries = 0, retryAt = 0 }
    return true
end

function S.rideSpecs(q, car)
    local specs = {}
    for _, uid in ipairs(q.renderedUids or {}) do
        local spec = { uid = uid, seat = #specs }
        if CO.world.bodyReady(spec) then specs[#specs + 1] = spec end
    end
    local out = {}
    for _, spec in ipairs(specs) do
        local free = car == nil or (car:isSeatInstalled(spec.seat) and ProjectALife.DrivingEntry.point(car, spec.seat) ~= nil)
        if not free then break end
        out[#out + 1] = spec
    end
    return out
end

function S.ridePlan(q, r, task)
    local graph = S.use("graph")
    if graph == nil or graph.built ~= true then return nil, "no_graph" end
    local d = C4.data.ride
    local id = graph.nearest(q.x, q.y)
    local node = id ~= nil and graph.nodes[id] or nil
    if node == nil or CO.dist(q.x, q.y, node.x, node.y) > d.snapTiles then return nil, "no_road" end
    local fix = type(task) == "table" and type(task.fix) == "table" and task.fix or { x = r.tx, y = r.ty }
    local pid = graph.nearest(tonumber(fix.x) or r.tx, tonumber(fix.y) or r.ty)
    local park = pid ~= nil and graph.nodes[pid] or nil
    if park == nil then return nil, "no_park" end
    local trip = CO.plan(node.x, node.y, park.x, park.y, 50, "park")
    if trip == nil or trip.total < d.minTiles then return nil, "short" end
    return { node = node, park = park, trip = trip }
end

function S.rideCar(q, r, plan)
    local S3 = ProjectALife.Cars3Server
    local choice = S3.use("choice", q.factionId, type(q.members) == "table" and #q.members or 1)
    local snapshot = { script = choice.script, x = plan.node.x, y = plan.node.y, parts = {}, fuel = C4.data.ride.fuelFraction, newCar = true }
    if type(choice.color) == "table" then snapshot.hue, snapshot.sat, snapshot.val = choice.color.h, choice.color.s, choice.color.v end
    local first = plan.trip.points[2] or plan.park
    local heading = math.atan2(first.y - plan.node.y, first.x - plan.node.x)
    local car, why = CO.world.createCar(snapshot, plan.node.x, plan.node.y, heading, nil, nil)
    if car == nil then return nil, why end
    car:getModData().ProjectALifeCars4Ride = r.id
    return car
end

function S.rideCleanup(r, car, force)
    if car ~= nil then
        for _, spec in ipairs(r.crew or {}) do S.use("unseat", car, spec) end
        CO.world.dropBinding(car:getId())
        pcall(W.shutOff, car)
    end
    r.crew = nil
end

function S.rideFail(q, r, why, car)
    C4.metrics.rideFails = C4.metrics.rideFails + 1
    S.log("ride of " .. tostring(r.squad) .. " fails: " .. tostring(why))
    S.rideCleanup(r, car)
    if car ~= nil and not S.keptForPlayer(car) then CO.world.removeCar(car) end
    S.rides[r.squad] = nil
    local S3 = ProjectALife.Cars3Server
    if S3 ~= nil and q ~= nil then pcall(S3.parkProp, q, { world = { car = { inTown = true } } }, r.tx, r.ty) end
end

function S.rideStep(r, now)
    local ledger = S.use("ledger")
    local q = ledger ~= nil and ledger.peek(r.squad) or nil
    local task = q ~= nil and q.task or nil
    local alive = q ~= nil and type(task) == "table" and task.kind == "assassin"
    local car = r.carId ~= nil and CO.world.car(r.carId) or nil
    local x, y = nil, nil
    if car ~= nil then x, y = car:getX(), car:getY() end
    local near = S.use("nearestPlayer", x or (q ~= nil and q.x or 0), y or (q ~= nil and q.y or 0)) or 1e9
    local facts = { now = now, squadAlive = alive, carLive = car ~= nil, nearest = near }
    local specs = r.crew
    if r.phase == "wait" and alive then
        specs = S.rideSpecs(q, nil)
        facts.bodies, facts.want = #specs, math.min(#(q.renderedUids or {}), C4.data.ride.seats)
        if facts.want < 1 then facts.want = 1 end
    end
    if r.phase == "drive" and car ~= nil then
        local crewIn = 0
        for _, spec in ipairs(r.crew or {}) do
            if S.use("inCar", car, spec) == true then crewIn = crewIn + 1 end
        end
        facts.crewIn = crewIn
        facts.arrived = CO.dist(x, y, r.park.x, r.park.y) <= C4.data.ride.arriveTiles and crewIn == 0
    end
    local action, why = C4.rideNext(r, facts)
    if action == "wait" then return false end
    if action == "fail" then
        S.rideFail(q, r, why, car)
        return true
    end
    if action == "remove" then
        if car ~= nil and near < C4.data.ride.leaveTiles and why ~= "car_gone" then return false end
        S.rideCleanup(r, car)
        if car ~= nil and not S.keptForPlayer(car) and CO.world.removeCar(car) ~= true then return false end
        S.rides[r.squad] = nil
        C4.metrics.rideRemoved = C4.metrics.rideRemoved + 1
        return true
    end
    if action == "spawn" then
        local plan, reason = S.ridePlan(q, r, task)
        if plan == nil then
            S.rideFail(q, r, reason, nil)
            return true
        end
        local made, madeWhy = S.rideCar(q, r, plan)
        if made == nil then
            S.rideFail(q, r, madeWhy, nil)
            return true
        end
        r.carId, r.park, r.plan, r.phase, r.since = made:getId(), plan.park, plan, "board", now
        r.crew = S.rideSpecs(q, made)
        if #r.crew < 1 then
            S.rideFail(q, r, "no_seats", made)
            return true
        end
        return true
    end
    if action == "seat" then
        local route = {}
        for index = 1, #r.plan.trip.points do route[index] = { x = r.plan.trip.points[index].x, y = r.plan.trip.points[index].y } end
        CO.world.dropBinding(car:getId())
        local ok, reason = CO.world.seat(car, r.crew, route, r.plan.trip, nil)
        if not ok then
            r.tries, r.retryAt = r.tries + 1, now + C4.data.ride.boardRetryMs
            C4.metrics.boardRetries = C4.metrics.boardRetries + 1
            return false, reason
        end
        r.phase, r.since = "drive", now
        C4.metrics.rides = C4.metrics.rides + 1
        S.log("hunters of " .. tostring(r.squad) .. " drive in, " .. math.floor(r.plan.trip.total) .. " tiles")
        return true
    end
    if action == "parked" then
        S.rideCleanup(r, car)
        r.phase, r.since = "park", now
        C4.metrics.rideParked = C4.metrics.rideParked + 1
        S.log("hunters of " .. tostring(r.squad) .. " park and get out (" .. tostring(why) .. ")")
        return true
    end
    return false
end

function S.keptForPlayer(car)
    local sweep = ProjectALife.CarSweep
    return sweep ~= nil and type(sweep.keepForPlayer) == "function" and sweep.keepForPlayer(car, "ProjectALifeCars4Ride") == true
end

function S.rideCollectOn()
    return C4.on("carsweep_ride_collect")
end

function W.sweepCars(known)
    if type(getCell) ~= "function" or ProjectALife.VehicleList == nil then return 0 end
    local cell = getCell()
    local list = cell ~= nil and cell:getVehicles() or nil
    local removed = 0
    if list == nil then return 0 end
    local later = S.rideCollectOn() and {} or nil
    ProjectALife.VehicleList.eachIn(list, function(car)
        local data = car ~= nil and car:hasModData() == true and car:getModData() or nil
        local tag = data ~= nil and data.ProjectALifeCars4Ride or nil
        if tag ~= nil and known[tag] ~= true then
            local near = S.use("nearestPlayer", car:getX(), car:getY())
            if (near == nil or near >= C4.data.ride.leaveTiles) and not S.keptForPlayer(car) then
                if later ~= nil then later[#later + 1] = car
                elseif CO.world.removeCar(car) == true then removed = removed + 1 end
            end
        end
    end)
    for _, car in ipairs(later or {}) do
        if CO.world.removeCar(car) == true then removed = removed + 1 end
    end
    return removed
end

function S.sweep(now)
    if now < S.nextSweepMs then return 0 end
    S.nextSweepMs = now + C4.data.ride.sweepMs
    local known = {}
    for _, r in pairs(S.rides) do known[r.id] = true end
    local removed = S.use("sweepCars", known) or 0
    C4.metrics.rideRemoved = C4.metrics.rideRemoved + removed
    return removed
end

function S.rideTick(now)
    if now < S.nextRideMs then return 0 end
    S.nextRideMs = now + C4.data.ride.tickMs
    local work = 0
    for _, r in pairs(S.rides) do
        local ok, done = pcall(S.rideStep, r, now)
        if ok and done == true then work = work + 1 end
        if not ok then
            S.log("ride error " .. tostring(done))
            S.rides[r.squad] = nil
        end
    end
    return work + S.sweep(now)
end

function S.tick(now)
    now = now or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if now < S.nextFuelMs and now < S.nextRideMs and C4.on("perff_cars4_idle") then return 0 end
    local work = 0
    if now >= S.nextFuelMs then
        S.nextFuelMs = now + C4.data.fuel.tickMs
        work = work + S.fuelTick(now)
    end
    if C4.on("cars4_hunter_ride") or S.rideCount() > 0 then work = work + S.rideTick(now) end
    return work
end

return S
