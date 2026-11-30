require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.CarOffline then return ProjectALife.CarOffline end

local CO = {
    settings = { roadFactor = 0.8, tilesPerKmh = 30, minTiles = 8, maxTiles = 6000, reach = 80, leave = 96, dwellMs = 20000, stageGapMs = 8000,
        pendingMs = 25000, retryMs = 15000, logMs = 30000, scanMs = 1000, reconcileMs = 5000, syncMs = 5000,
        sweepInset = 1, sweepHoldMs = 120000, authorityRetryMs = 15000, authorityBackoffMs = 600000, authorityFails = 3 },
    metrics = { started = 0, retargeted = 0, arrived = 0, staged = 0, released = 0, refused = 0, reconciled = 0,
        duplicates = 0, lost = 0, rolledBack = 0, steps = 0, swept = 0, held = 0, heldExpired = 0, authorityLost = 0 },
    logAt = {},
    world = {},
    nextScanMs = 0,
    nextReconcileMs = 0,
}
ProjectALife.CarOffline = CO

function CO.say(tag, line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil then return sd.say(tag, line) end
    print(line)
    return true
end

CO.refusals = {
    too_close = "The spot is too close for an offline trip.",
    too_far = "The spot is too far for an offline trip.",
    unreachable = "No road connects the car to that spot.",
    no_crew = "The car has no crew link.",
    off = "Offline car trips are switched off.",
    ledger = "The squad ledger is unavailable.",
    not_loaded = "The car is not loaded.",
    removal = "The car could not be taken offline.",
    crew = "A crew member could not be taken offline.",
}

CO.neutral = "Crew is away from you: the car travels offline"
CO.orders = {}

function CO.flag(name, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return fallback end
    local value = vars[name]
    if value == nil then return fallback end
    return value == true
end

function CO.enabled()
    if not ProjectALife.Options.carsEnabled() then return false end
    return CO.flag("Car_OfflineTrips", true)
end

function CO.nowMs()
    if type(CO.world.nowMs) == "function" then return CO.world.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function CO.hours()
    if type(CO.world.hours) == "function" then return CO.world.hours() end
    return 0
end

function CO.copy(value, depth)
    depth = depth or 0
    if type(value) ~= "table" or depth > 6 then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = CO.copy(item, depth + 1) end
    return out
end

function CO.dist(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function CO.reason(code)
    return CO.refusals[code] or tostring(code)
end

function CO.tilesPerHour(kmh)
    local speed = tonumber(kmh) or 60
    return math.max(1, speed * CO.settings.tilesPerKmh * CO.settings.roadFactor)
end

function CO.lengths(points)
    local total = 0
    for index = 2, #points do
        local a, b = points[index - 1], points[index]
        total = total + CO.dist(a.x, a.y, b.x, b.y)
    end
    return total
end

CO.road = { sampleTiles = 64, maxSamples = 160, planSnap = 40, posSnap = 24, stageSnap = 48, ring = 3, retryMs = 5000,
    retryMaxMs = 60000, nearCell = 16, nearMax = 64, rehydrateMs = 30000, loadStep = 8 }
CO.roadRetry = {}
CO.nearCache = {}
CO.nearCount = 0
CO.rehydrating = {}
CO.carhyd = { seen = {}, lost = {}, gapMs = 5000 }

function CO.roadIndexEmpty()
    local g = ProjectALife.RoadGraph
    if g == nil or type(g.snapToRoad) ~= "function" then return true end
    local idx = g.roadIndex
    if idx == nil and type(g.buildRoadIndex) == "function" then
        local ok, built = pcall(g.buildRoadIndex)
        idx = ok and built or nil
    end
    return idx == nil or (tonumber(idx.count) or 0) == 0
end

function CO.snap(x, y, radius)
    local g = ProjectALife.RoadGraph
    if g == nil or type(g.snapToRoad) ~= "function" then return nil end
    local ok, p = pcall(g.snapToRoad, x, y, radius)
    if ok and type(p) == "table" and p.x ~= nil then return p.x, p.y end
    return nil
end

function CO.roadOn()
    return CO.on("car_road_bound")
end

function CO.atRoad(trip, travelled)
    local x, y, heading, index = CO.at(trip, travelled)
    if CO.roadOn() then
        local sx, sy = CO.snap(x, y, CO.road.posSnap)
        if sx ~= nil then x, y = sx, sy end
    end
    return x, y, heading, index
end

function CO.roadPoints(points)
    local r = CO.road
    if #points < 2 or CO.roadIndexEmpty() then return points end
    local total = CO.lengths(points)
    local step = math.max(r.sampleTiles, total / r.maxSamples)
    local out = { points[1] }
    for index = 2, #points do
        local a, b = points[index - 1], points[index]
        local len = CO.dist(a.x, a.y, b.x, b.y)
        local n = math.floor(len / step)
        for k = 1, n do
            local t = k / (n + 1)
            local px, py = a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t
            local sx, sy = CO.snap(px, py, r.planSnap)
            if sx ~= nil then out[#out + 1] = { x = sx, y = sy } end
        end
        if index == #points then
            local sx, sy = CO.snap(b.x, b.y, r.planSnap)
            out[#out + 1] = sx ~= nil and { x = sx, y = sy, id = b.id } or b
        else
            out[#out + 1] = b
        end
    end
    return out
end

function CO.roadSquare(x, y)
    local lane = ProjectALife.Cars9
    if lane == nil or type(lane.placementRefusal) ~= "function" or type(lane.nearest) ~= "function" or type(lane.roadAt) ~= "function"
            or type(lane.on) ~= "function" then
        return x, y, "unchecked"
    end
    if not lane.on("place_road") or lane.roadAt(x, y) == nil then return x, y, "unchecked" end
    local why = lane.placementRefusal(x, y, 0)
    if why == nil then return x, y end
    local nx, ny = lane.nearest(x, y, CO.road.planSnap, 2)
    if nx ~= nil and lane.placementRefusal(nx, ny, 0) == nil then return nx, ny, "moved" end
    return nil, nil, why
end

function CO.squareLoaded(x, y)
    if type(getCell) ~= "function" then return false end
    local cell = getCell()
    return cell ~= nil and cell:getGridSquare(math.floor(x), math.floor(y), 0) ~= nil
end

function CO.loadedAround(x, y)
    local r = CO.road
    local sig, all = "", true
    for dx = -r.planSnap, r.planSnap, r.loadStep do
        local bits = 0
        for dy = -r.planSnap, r.planSnap, r.loadStep do
            bits = bits * 2
            if CO.squareLoaded(x + dx, y + dy) then bits = bits + 1 else all = false end
        end
        sig = sig .. tostring(bits) .. "."
    end
    return sig, all
end

function CO.destRefusal(x, y)
    if not CO.squareLoaded(x, y) then
        if CO.offRoadGuard() and CO.snap(x, y, CO.road.planSnap) == nil then return "no_road_in_reach" end
        return nil
    end
    local _, all = CO.loadedAround(x, y)
    if not all then return nil end
    local px, _, note = CO.roadSquare(x, y)
    if px == nil then return note end
    return nil
end

function CO.offRoadGuard()
    return CO.on("car_dest_offroad_guard") and CO.roadOn() and not CO.roadIndexEmpty()
end

function CO.destSpot(x, y)
    local sx, sy
    if CO.roadOn() and not CO.roadIndexEmpty() then sx, sy = CO.snap(x, y, CO.road.planSnap) end
    local state = "index"
    if sx == nil then sx, sy, state = x, y, "unchecked" end
    local px, py, note = CO.roadSquare(sx, sy)
    if px == nil then
        local _, all = CO.loadedAround(sx, sy)
        if all then return nil, nil, note end
        return sx, sy, state
    end
    if note ~= "unchecked" then state = "square"
    elseif state == "unchecked" and CO.offRoadGuard() then return nil, nil, "no_road_data" end
    return px, py, state
end

function CO.nearestNode(graph, x, y)
    if not CO.roadOn() then return (graph.nearest(x, y)) end
    local r = CO.road
    local key = math.floor(x / r.nearCell) .. ":" .. math.floor(y / r.nearCell)
    local hit = CO.nearCache[key]
    if hit ~= nil and graph.nodes[hit] ~= nil then return hit end
    local id = graph.nearest(x, y)
    if id ~= nil then
        if CO.nearCount >= r.nearMax then CO.nearCache, CO.nearCount = {}, 0 end
        CO.nearCache[key] = id
        CO.nearCount = CO.nearCount + 1
    end
    return id
end

function CO.chain(sx, sy, dx, dy)
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.nodes) ~= "table" or type(graph.nearest) ~= "function" then
        return {}, true
    end
    local from = CO.nearestNode(graph, sx, sy)
    local to = CO.nearestNode(graph, dx, dy)
    if from == nil or to == nil then return {}, true end
    local nodes = graph.route(from, to)
    if nodes == nil then return nil end
    local points = {}
    for _, id in ipairs(nodes) do
        local node = graph.nodes[id]
        if node ~= nil then points[#points + 1] = { x = node.x, y = node.y, id = id } end
    end
    if #points >= 2 then
        if CO.dist(sx, sy, points[2].x, points[2].y) <= CO.dist(points[1].x, points[1].y, points[2].x, points[2].y) then
            table.remove(points, 1)
        end
    end
    if #points >= 2 then
        local last, before = points[#points], points[#points - 1]
        if CO.dist(dx, dy, before.x, before.y) <= CO.dist(last.x, last.y, before.x, before.y) then
            table.remove(points)
        end
    end
    return points, false
end

function CO.plan(sx, sy, dx, dy, kmh, command, limit)
    local direct = CO.dist(sx, sy, dx, dy)
    if direct < CO.settings.minTiles then return nil, "too_close" end
    local middle, straight = CO.chain(sx, sy, dx, dy)
    if middle == nil then return nil, "unreachable" end
    local points = { { x = sx, y = sy } }
    for _, p in ipairs(middle) do points[#points + 1] = { x = p.x, y = p.y, id = p.id } end
    points[#points + 1] = { x = dx, y = dy }
    local total = CO.lengths(points)
    if total > (tonumber(limit) or CO.settings.maxTiles) then return nil, "too_far" end
    local nodes = {}
    for _, p in ipairs(points) do if p.id ~= nil then nodes[#nodes + 1] = p.id end end
    if CO.roadOn() then
        points = CO.roadPoints(points)
        total = CO.lengths(points)
        dx, dy = points[#points].x, points[#points].y
    end
    return { points = points, total = total, travelled = 0, speedKmh = tonumber(kmh) or 60, nodes = nodes,
        destX = dx, destY = dy, command = command or "park", straight = straight == true, loop = command == "patrol" }
end

function CO.parked(x, y, kmh, command)
    return { points = { { x = x, y = y }, { x = x, y = y } }, total = 0, travelled = 0, speedKmh = tonumber(kmh) or 60,
        nodes = {}, destX = x, destY = y, command = command or "park", done = true }
end

function CO.at(trip, travelled)
    local points = trip.points
    local left = math.max(0, travelled)
    for index = 2, #points do
        local a, b = points[index - 1], points[index]
        local len = CO.dist(a.x, a.y, b.x, b.y)
        if left <= len or index == #points then
            local t = len > 0 and math.min(1, left / len) or 1
            local heading = math.atan2(b.y - a.y, b.x - a.x)
            return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, heading, index
        end
        left = left - len
    end
    local first = points[1]
    return first.x, first.y, 0, 1
end

function CO.remaining(q)
    local trip = q.carTrip
    if type(trip) ~= "table" then return 0 end
    if trip.done == true then return 0 end
    return math.max(0, (tonumber(trip.total) or 0) - (tonumber(trip.travelled) or 0))
end

function CO.etaHours(q)
    local trip = q.carTrip
    if type(trip) ~= "table" or trip.done == true or trip.loop == true then return nil end
    return CO.remaining(q) / (CO.tilesPerHour(trip.speedKmh) * (tonumber(trip.speedMul) or 1))
end

function CO.lock(q)
    return type(q.lock) == "table" and q.lock or { state = "offline", gen = 0 }
end

function CO.isOffline(q)
    return type(q) == "table" and q.vehicle ~= nil and CO.lock(q).state == "offline"
end

function CO.log(kind, squad, text, force)
    local now = CO.nowMs()
    local key = tostring(kind) .. ":" .. tostring(squad)
    local last = CO.logAt[key]
    if force ~= true and last ~= nil and now - last < CO.settings.logMs then return false end
    CO.logAt[key] = now
    ProjectALife.CarOffline.say("CARS", "[ALIFE-CARS] " .. tostring(kind) .. " " .. tostring(text))
    return true
end

function CO.anomaly(kind, q, extra, carId)
    local dump = ProjectALife.CarDump
    local id = carId or (q ~= nil and q.vehicle ~= nil and q.vehicle.id) or nil
    local fields = { id = id, x = q ~= nil and q.x or 0, y = q ~= nil and q.y or 0, kmh = 0, kind = "offline" }
    CO.metrics[kind] = (CO.metrics[kind] or 0) + 1
    if dump ~= nil and type(dump.anomaly) == "function" then
        local ok, done = pcall(dump.anomaly, kind, fields, "squad=" .. tostring(q ~= nil and q.id or "?") .. " " .. tostring(extra or ""), CO.nowMs())
        return ok and done
    end
    ProjectALife.CarOffline.say("CARS", "[ALIFE-CARS] ANOMALY " .. kind .. " car=" .. tostring(id) .. " " .. tostring(extra or ""))
    return true
end

function CO.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function CO.sweepEntry(trip, from, gain, players, radius)
    local points = trip.points
    local count = type(points) == "table" and #points or 0
    if count < 2 or gain <= 0 or #players == 0 then return nil end
    local ax, ay, _, index = CO.at(trip, from)
    local left, walked, guard = gain, 0, 0
    local r2 = radius * radius
    while left > 0 and guard <= count + 1 do
        guard = guard + 1
        local b = points[index]
        local len = CO.dist(ax, ay, b.x, b.y)
        if len > 0 then
            local step = math.min(len, left)
            local ux, uy = (b.x - ax) / len, (b.y - ay) / len
            local best
            for _, p in ipairs(players) do
                local px, py = ax - p.x, ay - p.y
                local c = px * px + py * py - r2
                if c <= 0 then
                    best = 0
                    break
                end
                local half = px * ux + py * uy
                local disc = half * half - c
                if disc >= 0 then
                    local t = -half - math.sqrt(disc)
                    if t >= 0 and t <= step and (best == nil or t < best) then best = t end
                end
            end
            if best ~= nil then return walked + best end
            walked = walked + step
            left = left - step
        end
        ax, ay = b.x, b.y
        index = index + 1
        if index > count then
            if trip.loop ~= true then return nil end
            ax, ay, index = points[1].x, points[1].y, 2
        end
    end
    return nil
end

function CO.sweepLimit(q, trip, gain)
    if not CO.on("carsnat_sweep") or type(CO.world.players) ~= "function" then return gain, false end
    local players = CO.world.players()
    if #players == 0 then return gain, false end
    local s = CO.settings
    local x, y = CO.at(trip, tonumber(trip.travelled) or 0)
    local near = CO.nearest(players, x, y)
    if near > s.leave then trip.heldAt = nil end
    if near <= s.reach then
        local now = CO.nowMs()
        local since = tonumber(trip.heldAt)
        if since == nil or now < since then
            trip.heldAt = now
            since = now
        end
        if now - since <= s.sweepHoldMs then
            CO.metrics.held = CO.metrics.held + 1
            return 0, true
        end
        CO.metrics.heldExpired = CO.metrics.heldExpired + 1
        return gain, false
    end
    local entry = CO.sweepEntry(trip, tonumber(trip.travelled) or 0, gain, players, s.reach - s.sweepInset)
    if entry == nil then return gain, false end
    CO.metrics.swept = CO.metrics.swept + 1
    return entry, true
end

function CO.stepKmh(trip)
    local kmh = tonumber(trip.speedKmh) or 60
    local od = ProjectALife.OfflineDirector
    if CO.on("offline_tick_slow") and od ~= nil and type(od.slow) == "table" then kmh = math.max(kmh, tonumber(od.slow.carSpeedKmh) or kmh) end
    return kmh
end

function CO.step(q, hours, elapsed)
    local trip = q.carTrip
    if type(trip) ~= "table" or trip.done == true or trip.paused == true or q.crewFailure ~= nil then return false end
    if CO.lock(q).state ~= "offline" then return false end
    local gain = math.max(0, tonumber(elapsed) or 0) * CO.tilesPerHour(CO.stepKmh(trip)) * (tonumber(trip.speedMul) or 1)
    local c2 = q.cars2 ~= nil and ProjectALife.Cars2 or nil
    local stopped
    local total = tonumber(trip.total) or 0
    local clamped
    gain, clamped = CO.sweepLimit(q, trip, gain)
    if clamped and gain <= 0 then return true end
    if c2 ~= nil then gain, stopped = c2.limit(q, math.min(gain, math.max(0, total - (tonumber(trip.travelled) or 0)))) end
    trip.travelled = (tonumber(trip.travelled) or 0) + gain
    CO.metrics.steps = CO.metrics.steps + 1
    if trip.loop == true and total > 0 then
        trip.travelled = trip.travelled % total
    elseif trip.travelled >= total then
        trip.travelled = total
        trip.done = true
        q.x, q.y = trip.destX, trip.destY
        q.task = { kind = "car_parked", label = "parked", stationary = true, completedHours = hours }
        CO.metrics.arrived = CO.metrics.arrived + 1
        if c2 ~= nil then c2.arrived(q, hours) end
        return "arrived"
    end
    if stopped == "fuel_out" then
        local sx, sy, heading = CO.atRoad(trip, trip.travelled)
        q.x, q.y, trip.heading = sx, sy, heading
        trip.done = true
        q.task = { kind = "car_parked", label = "out of fuel", stationary = true, completedHours = hours }
        c2.fuelOut(q, hours)
        return "fuel_out"
    end
    local x, y, heading = CO.atRoad(trip, trip.travelled)
    q.x, q.y, trip.heading = x, y, heading
    return true
end

function CO.serviceStep(q, hours, elapsed)
    local ok, result = pcall(CO.step, q, hours, elapsed)
    if q.cars2 ~= nil and ProjectALife.Cars2 ~= nil then pcall(ProjectALife.Cars2.service, q, hours, elapsed) end
    if q.cs ~= nil and ProjectALife.CarsStart ~= nil then pcall(ProjectALife.CarsStart.tripStep, q, hours, ok and result or false) end
    q.lastSimulatedHours = hours
    if not ok then
        CO.log("offline_step_error", q.id, "squad=" .. tostring(q.id) .. " " .. tostring(result))
        return false
    end
    if result == "arrived" then
        CO.log("offline_arrived", q.id, "car=" .. tostring(q.vehicle.id) .. " squad=" .. tostring(q.id)
            .. " at=" .. math.floor(q.x) .. "," .. math.floor(q.y), true)
    end
    return result
end

function CO.sweepStray(uid)
    local watchdog, guard = ProjectALife.Watchdog, ProjectALife.OrphanGuard
    if watchdog == nil or guard == nil or type(guard.reloadFind) ~= "function" or type(guard.dropBody) ~= "function"
            or type(watchdog.lostSquares) ~= "table" or type(getCell) ~= "function" then
        return 0
    end
    local cell = getCell()
    if cell == nil then return 0 end
    for index = #watchdog.lostSquares, 1, -1 do
        local entry = watchdog.lostSquares[index]
        if entry.uid == uid and cell:getGridSquare(entry.x, entry.y, entry.z) ~= nil then
            local zombie = guard.reloadFind(cell, entry)
            watchdog.dropLost(index)
            if zombie ~= nil and guard.dropBody(zombie) then
                guard.orphansRemoved = (guard.orphansRemoved or 0) + 1
                CO.metrics.strays = (CO.metrics.strays or 0) + 1
                CO.log("stray_removed", uid, "uid=" .. tostring(uid) .. " at=" .. entry.x .. "," .. entry.y, true)
                return 1
            end
            return 0
        end
    end
    return 0
end

function CO.takenOffline(id)
    local at = CO.orders[id]
    if at == nil then return false end
    CO.orders[id] = nil
    return true
end

function CO.divert(owner, id, route, speed)
    if not CO.enabled() then return false end
    local binding = owner.bindings[id]
    local dest = type(route) == "table" and route[#route] or nil
    if binding == nil or type(dest) ~= "table" then return false end
    if isClient() then
        owner.vehicleRequest(id, "carOffline", { route = route, speedKmh = speed, command = "park" })
        return true
    end
    local tunings = owner.tunings
    local started, reason = CO.begin({ carId = id, crew = binding.crew, dest = { x = dest.x, y = dest.y }, command = "park",
        speedKmh = speed, tuning = tunings ~= nil and tunings[id] or nil })
    if started ~= nil then
        CO.orders[id] = CO.nowMs()
        owner.message(CO.neutral, id)
    else
        owner.message(reason, id)
    end
    return true
end

function CO.mapState(q)
    if type(q) ~= "table" or q.vehicle == nil then return nil end
    local trip = q.carTrip
    local parked = type(trip) == "table" and trip.done == true
    return { state = parked and "parked" or "car", id = q.vehicle.id, x = parked and q.x or nil, y = parked and q.y or nil }
end

function CO.mapRoute(q)
    local trip = q.carTrip
    if type(trip) ~= "table" or trip.done == true then return nil end
    local flat = { math.floor(q.x), math.floor(q.y) }
    local _, _, _, index = CO.at(trip, trip.travelled)
    for i = index, #trip.points do
        flat[#flat + 1] = math.floor(trip.points[i].x)
        flat[#flat + 1] = math.floor(trip.points[i].y)
    end
    return flat
end

function CO.decorate(row, q)
    if type(row) ~= "table" or type(q) ~= "table" or q.vehicle == nil then return row end
    local info = CO.mapState(q)
    row.veh = info.state
    row.vid = info.id
    if info.x ~= nil then row.vx, row.vy = math.floor(info.x), math.floor(info.y) end
    local flat = CO.mapRoute(q)
    if flat ~= nil and #flat >= 4 then
        row.route = flat
        row.dx, row.dy = flat[#flat - 1], flat[#flat]
        row.moving = true
    end
    row.eta = CO.etaHours(q)
    return row
end

function CO.vehicleSquads()
    local ledger = CO.world.ledger and CO.world.ledger() or nil
    local out = {}
    if ledger == nil then return out, nil end
    for _, id in ipairs(ledger.ids()) do
        local q = ledger.peek(id)
        if q ~= nil and q.vehicle ~= nil and q.state ~= "wiped" then out[#out + 1] = q end
    end
    return out, ledger
end

function CO.byVehicle(carId)
    local fallback, ambiguous
    local loaded = CO.world.car and CO.world.car(carId)
    for _, q in ipairs((CO.vehicleSquads())) do
        if q.vehicle.id == carId then
            if loaded and CO.lock(q).state == "live" and CO.world.car(carId, q) == loaded then return q end
            if fallback then ambiguous = true else fallback = q end
        end
    end
    return not loaded and not ambiguous and fallback or nil
end

function CO.decide(q, tag, seen)
    if q == nil then return "remove", "orphan" end
    local lock = CO.lock(q)
    if lock.state == "offline" then
        if tag.gen <= lock.gen then return "remove", "duplicate" end
        return "remove", "stale"
    end
    if tag.gen == lock.gen then
        if seen ~= nil and seen[q.id] then return "remove", "duplicate" end
        return "adopt", "live"
    end
    return "remove", "stale"
end

function CO.crewReady(q)
    local w = CO.world
    if type(w.crewState) ~= "function" then return true end
    local reason
    if #(q.crew or {}) == 0 then reason = "no_crew" end
    for _, spec in ipairs(q.crew or {}) do
        local state = w.crewState(spec)
        if state ~= "ok" then reason = tostring(state) .. ":" .. tostring(spec.uid) break end
    end
    if reason == nil then return true end
    if q.crewFailure ~= reason then
        local ledger = w.ledger()
        ledger.update(q.id, q.revision, function(r) r.crewFailure = reason end, true)
        CO.log("offline_crew_blocked", q.id, "squad=" .. tostring(q.id) .. " reason=" .. reason .. "; trip held, no replacement crew", true)
    end
    return false
end

function CO.checkpoint(q, car, now)
    local w = CO.world
    local x, y = w.position(car)
    local vehicle = w.snapshot(car)
    vehicle.id = w.id(car)
    local trip = CO.copy(q.carTrip)
    local route = w.remaining(car)
    if route ~= nil then
        trip.points, trip.nodes = { { x = x, y = y } }, {}
        for _, point in ipairs(route) do trip.points[#trip.points + 1] = CO.copy(point) end
        if #trip.points == 1 then trip.points[2] = { x = x, y = y } end
        local last = trip.points[#trip.points]
        trip.destX, trip.destY = last.x, last.y
        trip.total, trip.travelled = CO.lengths(trip.points), 0
        trip.done = #route == 0
        if type(w.paused) == "function" then trip.paused = w.paused(car) end
    end
    return w.ledger().update(q.id, q.revision, function(r)
        r.vehicle, r.carTrip = vehicle, trip
        r.x, r.y, r.syncMs = x, y, now
    end)
end

function CO.adopt(q, car, now)
    local w = CO.world
    if q.stage ~= nil or now < (tonumber(q.stageRetryMs) or 0) or type(w.managed) ~= "function" or w.managed(car, q) then return false end
    if not CO.crewReady(q) then return false end
    if CO.adoptDuplicate(q, car) then return false end
    if type(w.canRestore) == "function" then
        local ok, why = w.canRestore(car, q.crew)
        if not ok then CO.log("offline_adopt_wait", q.id, "squad=" .. tostring(q.id) .. " reason=" .. tostring(why)) return false end
    end
    local updated = CO.checkpoint(q, car, now)
    if updated == nil then return false end
    local staged = w.ledger().update(updated.id, updated.revision, function(r)
        r.stage = { atMs = now, carId = w.id(car), adopted = true }
    end)
    if staged == nil then return false end
    for _, spec in ipairs(staged.crew) do
        if not w.bodyReady(spec) then w.wake(car, spec, staged.x, staged.y, staged.id, CO.lock(staged).gen) end
    end
    CO.log("offline_reconnect", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(w.id(car)) .. "; restoring saved crew on existing car", true)
    return true
end

function CO.guardOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("car_flicker_guard") == true
end

function CO.keptCar(car, quiet)
    local w = CO.world
    return car ~= nil and type(w.playerKeeps) == "function" and w.playerKeeps(car, quiet) == true
end

function CO.claimed(car)
    local w = CO.world
    if CO.keptCar(car) then return true end
    if not CO.guardOn() or car == nil then return false end
    if type(w.claimed) == "function" and w.claimed(car) then return true end
    if type(w.playerSeated) == "function" and w.playerSeated(car) then
        if type(w.claim) == "function" then w.claim(car) end
        return true
    end
    return false
end

function CO.orphanBackoff(id, now)
    CO.orphans = CO.orphans or {}
    local row = CO.orphans[id]
    if row == nil or now - row.at > 60000 then
        CO.orphans[id] = { at = now, n = 1 }
        return false
    end
    row.n = row.n + 1
    if row.n > 2 then
        if not row.told then
            row.told = true
            CO.log("offline_orphan_stuck", id, "car=" .. tostring(id) .. "; orphan removal did not stick, left alone", true)
        end
        return true
    end
    return false
end

function CO.reconcile(now)
    local w = CO.world
    if type(w.taggedCars) ~= "function" then return 0 end
    if CO.guardOn() and type(w.clientSide) == "function" and w.clientSide() then return 0 end
    local squads, ledger = CO.vehicleSquads()
    if ledger == nil then return 0 end
    local byId = {}
    for _, q in ipairs(squads) do byId[q.id] = q end
    local seen, handled, liveSquads = {}, 0, {}
    local entries = w.taggedCars()
    table.sort(entries, function(a, b)
        if a.squad ~= b.squad then return tostring(a.squad) < tostring(b.squad) end
        local q = byId[a.squad]
        local ap = q ~= nil and a.id == q.vehicle.id
        local bp = q ~= nil and b.id == q.vehicle.id
        if ap ~= bp then return ap end
        return tostring(a.id) < tostring(b.id)
    end)
    for _, entry in ipairs(entries) do
        local q = byId[entry.squad]
        local action, why = CO.decide(q, entry, seen)
        if action == "remove" and CO.carhydOn() and CO.readoptable(q, entry, seen) then
            local back = CO.readopt(q, entry, now)
            if back ~= nil then q, action, why = back, "adopt", "readopt" end
        end
        if action == "adopt" then
            seen[q.id] = true
            liveSquads[q.id] = entry
            if q.vehicle.id ~= entry.id then
                q = ledger.update(q.id, q.revision, function(r) r.vehicle.id = entry.id end) or q
                CO.metrics.reconciled = CO.metrics.reconciled + 1
                CO.log("offline_adopt", q.id, "car=" .. tostring(entry.id) .. " squad=" .. tostring(q.id), true)
            end
            CO.adopt(q, entry.car, now)
        elseif CO.claimed(entry.car) or (why == "orphan" and CO.guardOn() and CO.orphanBackoff(entry.id, now)) then
            CO.metrics.kept = (CO.metrics.kept or 0) + 1
        else
            if w.removeCar(entry.car) then
                handled = handled + 1
                if why == "orphan" then
                    CO.log("offline_orphan_removed", entry.squad, "car=" .. tostring(entry.id) .. " squad=" .. tostring(entry.squad), true)
                else
                    CO.metrics.duplicates = CO.metrics.duplicates + 1
                    CO.anomaly("duplicate_car", q, "why=" .. why, entry.id)
                end
            end
        end
    end
    for _, q in ipairs(squads) do
        local lock = CO.lock(q)
        if lock.state == "live" and liveSquads[q.id] == nil and q.stage == nil
                and now - (tonumber(lock.since) or 0) > CO.settings.pendingMs then
            CO.log("offline_car_wait", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(q.vehicle.id)
                .. "; waiting for saved car to load, no replacement spawned")
        end
    end
    return handled
end

function CO.lose(q, ledger, now)
    CO.anomaly("offline_car_lost", q, "lock=live no car; returning to offline")
    CO.metrics.lost = CO.metrics.lost + 1
    local gen = CO.lock(q).gen + 1
    return ledger.update(q.id, q.revision, function(r)
        r.lock = { state = "offline", gen = gen, since = now }
        r.stage = nil
        r.lastSimulatedHours = CO.hours()
    end, true)
end

function CO.crewSpecs(binding)
    local out = {}
    for _, spec in ipairs(binding.crew or {}) do
        out[#out + 1] = { uid = spec.uid, generation = spec.generation, seat = spec.seat, name = spec.name }
    end
    return out
end

function CO.trackLive(car, crew, tuning, natural)
    local w = CO.world
    local id = w.id(car)
    local existing = CO.byVehicle(id)
    if existing then return existing.id end
    if #(crew or {}) == 0 then return nil, "no_crew" end
    local ledger = w.ledger()
    if ledger == nil then return nil, "ledger" end
    local x, y = w.position(car)
    local created, why = ledger.create({ name = "Traffic " .. tostring(id), factionId = w.faction(crew[1].uid),
        x = x, y = y, members = {}, task = { kind = "car_trip", label = "driving" } })
    if created == nil then return nil, why end
    local snapshot = w.snapshot(car)
    snapshot.id = id
    local q = ledger.update(created.id, created.revision, function(r)
        r.vehicle, r.crew = snapshot, CO.crewSpecs({ crew = crew })
        r.carTrip = CO.parked(x, y, tuning and tuning.speedKmh, "park")
        r.lock = { state = "live", gen = 1, since = CO.nowMs() }
        r.tuning, r.natural = CO.copy(tuning), CO.copy(natural)
        if r.natural and not r.natural.keep then r.natural.expiresHours = CO.hours() + 6 end
        r.lastSimulatedHours, r.decisionDueHours = CO.hours(), CO.hours() + 1000000
        if ProjectALife.Cars2 then ProjectALife.Cars2.attach(r, { carId = id }) end
    end)
    if q == nil then ledger.remove(created.id, created.revision, "traffic_failed") return nil, "ledger" end
    w.tag(car, q.id, 1)
    if w.claimCrew and not w.claimCrew(q.crew, q.id) then
        CO.forgetNatural(id, "crew_claim_failed")
        return nil, "crew_claim_failed"
    end
    CO.checkpoint(q, car, CO.nowMs())
    return q.id
end

function CO.forgetNatural(carId, reason)
    local q = CO.byVehicle(carId)
    if q == nil or q.natural == nil then return false end
    local w, ledger = CO.world, CO.world.ledger()
    if not ledger.remove(q.id, q.revision, reason or "arrival_complete") then return false end
    local car = w.car(carId)
    if car and w.untag then w.untag(car) end
    for _, spec in ipairs(q.crew or {}) do if w.unstow then w.unstow(spec, q.id) end end
    return true
end

function CO.expireNatural(q)
    if not CO.isOffline(q) or q.natural == nil or q.natural.keep
            or CO.hours() < (tonumber(q.natural.expiresHours) or math.huge) then return false end
    local w = CO.world
    if w.car(q.vehicle.id, q) ~= nil or type(w.retireNatural) ~= "function" or not w.retireNatural(q.crew) then return false end
    local ledger = w.ledger()
    local fresh = ledger.read(q.id)
    return fresh ~= nil and ledger.remove(q.id, fresh.revision, "natural_trip_expired") or false
end

function CO.begin(args)
    if not CO.enabled() then return nil, CO.reason("off") end
    local w = CO.world
    local specs = type(args.crew) == "table" and args.crew or {}
    if #specs == 0 then return nil, CO.reason("no_crew") end
    local car = w.car(args.carId)
    if car == nil then return nil, CO.reason("not_loaded") end
    if CO.keptCar(car) then
        CO.metrics.refused = CO.metrics.refused + 1
        return nil, CO.reason("removal")
    end
    for _, spec in ipairs(specs) do
        local state = w.crewState(spec)
        if state ~= "ok" then
            CO.metrics.refused = CO.metrics.refused + 1
            return nil, state == "dead" and "An attached NPC is dead. Edit NPC attachments and save a living driver."
                or "An attached NPC no longer exists. Replace it in Edit NPC attachments."
        end
    end
    local superseded, heldBy = CO.beginHolders(specs, args.carId)
    if heldBy ~= nil then return nil, CO.reason("crew") end
    local x, y = w.position(car)
    local trip, why
    if args.dest == nil then
        trip = CO.parked(x, y, args.speedKmh, args.command)
    else
        trip, why = CO.plan(x, y, args.dest.x, args.dest.y, args.speedKmh, args.command)
    end
    if trip == nil then
        CO.metrics.refused = CO.metrics.refused + 1
        return nil, CO.reason(why)
    end
    local ledger = w.ledger()
    if ledger == nil then return nil, CO.reason("ledger") end
    local snapshot = w.snapshot(car)
    snapshot.id = args.carId
    local created, createError = ledger.create({ name = "Car " .. tostring(args.carId), factionId = w.faction(specs[1].uid), x = x, y = y,
        members = {}, task = trip.done == true and { kind = "car_parked", label = "parked", stationary = true }
            or { kind = "car_trip", label = "driving", dest = trip.nodes[#trip.nodes] } })
    if created == nil then
        return nil, createError == "squad_cap_reached" and "Too many offline squads exist to keep another car." or CO.reason("ledger")
    end
    local hours = CO.hours()
    local updated = ledger.update(created.id, created.revision, function(q)
        q.vehicle, q.crew, q.carTrip = snapshot, CO.crewSpecs({ crew = specs }), trip
        q.lock = { state = "offline", gen = 1, since = CO.nowMs() }
        q.lastSimulatedHours = hours
        q.tuning = args.tuning
        q.decisionDueHours = hours + 1000000
        if ProjectALife.Cars2 ~= nil then ProjectALife.Cars2.attach(q, args) end
    end)
    if updated == nil then
        local fresh = ledger.read(created.id)
        if fresh ~= nil then ledger.remove(fresh.id, fresh.revision, "car_offline_failed") end
        return nil, CO.reason("ledger")
    end
    w.tag(car, created.id, 1)
    if w.dropBinding ~= nil then w.dropBinding(args.carId) end
    local stowed = true
    for _, spec in ipairs(specs) do
        if not w.stow(car, spec, created.id, x, y) then stowed = false end
    end
    if not stowed then
        CO.abort(created.id, specs)
        CO.metrics.refused = CO.metrics.refused + 1
        return nil, CO.reason("crew")
    end
    if not w.removeCar(car) then
        CO.abort(created.id, specs)
        CO.metrics.refused = CO.metrics.refused + 1
        return nil, CO.reason("removal")
    end
    CO.supersede(superseded, created.id)
    CO.metrics.started = CO.metrics.started + 1
    CO.log("offline_trip", created.id, "car=" .. tostring(args.carId) .. " squad=" .. tostring(created.id)
        .. " from=" .. math.floor(x) .. "," .. math.floor(y) .. " to=" .. math.floor(trip.destX) .. "," .. math.floor(trip.destY)
        .. " eta=" .. string.format("%.1f", trip.total / CO.tilesPerHour(trip.speedKmh)) .. "h", true)
    return created.id
end

function CO.abort(id, specs)
    local w = CO.world
    local ledger = w.ledger()
    local fresh = ledger ~= nil and ledger.read(id) or nil
    if fresh ~= nil then ledger.remove(fresh.id, fresh.revision, "car_offline_aborted") end
    for _, spec in ipairs(specs or {}) do w.unstow(spec) end
    local car = fresh ~= nil and w.car(fresh.vehicle.id) or nil
    if car ~= nil and w.untag ~= nil then w.untag(car) end
end

function CO.retarget(q, dest, command, kmh)
    local ledger = CO.world.ledger()
    if ledger == nil or not CO.isOffline(q) then return nil, CO.reason("ledger") end
    local trip, why = CO.plan(q.x, q.y, dest.x, dest.y, kmh or q.carTrip.speedKmh, command)
    if trip == nil then return nil, CO.reason(why) end
    local updated = ledger.update(q.id, q.revision, function(r)
        r.carTrip = trip
        r.task = { kind = "car_trip", label = "driving", dest = trip.nodes[#trip.nodes] }
        r.lastSimulatedHours = CO.hours()
    end)
    if updated ~= nil then CO.metrics.retargeted = CO.metrics.retargeted + 1 end
    return updated ~= nil and q.id or nil
end

function CO.nearest(players, x, y)
    local best = math.huge
    for _, p in ipairs(players) do
        local d = CO.dist(p.x, p.y, x, y)
        if d < best then best = d end
    end
    return best
end

function CO.drivableNear(x, y)
    local road = ProjectALife.Road
    if road == nil or type(road.isRoadSquare) ~= "function" or type(getCell) ~= "function" then return x, y end
    local cell = getCell()
    if cell == nil then return x, y end
    local bx, by = math.floor(x), math.floor(y)
    local ring = CO.road.ring
    local function good(px, py)
        local sq = cell:getGridSquare(px, py, 0)
        if sq == nil then return true end
        local ok, a = pcall(road.isRoadSquare, sq)
        if ok and a == true then return true end
        if type(road.isPavedSurface) == "function" then
            local ok2, b = pcall(road.isPavedSurface, sq)
            return ok2 and b == true
        end
        return false
    end
    if good(bx, by) then return x, y end
    for r = 1, ring do
        for dx = -r, r do
            for dy = -r, r do
                if (dx == -r or dx == r or dy == -r or dy == r) and good(bx + dx, by + dy) then return bx + dx + 0.5, by + dy + 0.5 end
            end
        end
    end
    return nil
end

function CO.stageSpot(q, x, y, now)
    local r = CO.road
    local st = CO.roadRetry[q.id]
    if st ~= nil and now < st.at then return nil end
    if CO.roadIndexEmpty() then
        local lane = ProjectALife.Cars9
        if lane == nil or not lane.on("place_road") then return x, y end
        local nx, ny = lane.nearest(x, y, lane.data.placeSnap, 2)
        if nx ~= nil then return nx, ny end
        local tries = (st ~= nil and st.n or 0) + 1
        CO.roadRetry[q.id] = { n = tries, at = now + math.min(r.retryMaxMs, r.retryMs * 2 ^ (tries - 1)) }
        return nil
    end
    local px, py = CO.snap(x, y, r.stageSnap)
    if px ~= nil then px, py = CO.drivableNear(px, py) end
    if px == nil then
        local n = (st ~= nil and st.n or 0) + 1
        CO.roadRetry[q.id] = { n = n, at = now + math.min(r.retryMaxMs, r.retryMs * 2 ^ (n - 1)) }
        CO.metrics.roadRefused = (CO.metrics.roadRefused or 0) + 1
        CO.log("offline_stage_no_road", q.id, "squad=" .. tostring(q.id) .. " at=" .. math.floor(x) .. "," .. math.floor(y) .. " try=" .. n)
        return nil
    end
    CO.roadRetry[q.id] = nil
    if CO.world.squareLoaded ~= nil and not CO.world.squareLoaded(px, py) then return nil end
    return px, py
end

function CO.carhydOn()
    return CO.on("carhyd_adopt_first")
end

function CO.taggedFor(squadId)
    local w = CO.world
    if type(w.taggedCars) ~= "function" then return nil end
    for _, entry in ipairs(w.taggedCars()) do
        if entry.squad == squadId then return entry end
    end
    return nil
end

-- grace runs from the first tick the area is seen loaded; a tagged car of the squad is adopted by reconcile
function CO.carhydWait(q, now)
    local st = CO.carhyd
    local gen = CO.lock(q).gen
    local row = st.seen[q.id]
    if row == nil or row.gen ~= gen or now - (row.last or 0) > st.gapMs then
        row = { at = now, gen = gen }
        st.seen[q.id] = row
    end
    row.last = now
    if CO.taggedFor(q.id) ~= nil then
        CO.nextReconcileMs = math.min(CO.nextReconcileMs, now)
        CO.log("offline_rehydrate_wait", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(q.vehicle.id)
            .. "; a car tagged for the squad is loaded, adopting it")
        return true
    end
    if now - row.at < CO.road.rehydrateMs then return true end
    st.seen[q.id] = nil
    return false
end

function CO.readoptable(q, entry, seen)
    if q == nil or entry == nil or q.stage ~= nil or (seen ~= nil and seen[q.id]) then return false end
    local lock = CO.lock(q)
    if lock.state == "live" then return CO.world.car(q.vehicle.id, q) == nil end
    return lock.state == "offline" and CO.carhyd.lost[q.id] ~= nil and CO.carhyd.lost[q.id] == lock.gen
end

function CO.readopt(q, entry, now)
    local w = CO.world
    local gen = CO.lock(q).gen + 1
    local updated = w.ledger().update(q.id, q.revision, function(r)
        r.lock = { state = "live", gen = gen, since = now }
        r.vehicle.id = entry.id
        r.stage = nil
    end)
    if updated == nil then return nil end
    local tagGen = entry.gen
    w.tag(entry.car, q.id, gen)
    entry.gen = gen
    CO.carhyd.lost[q.id], CO.carhyd.seen[q.id] = nil, nil
    CO.metrics.readopted = (CO.metrics.readopted or 0) + 1
    CO.log("offline_readopt", q.id, "car=" .. tostring(entry.id) .. " squad=" .. tostring(q.id) .. " tag=" .. tostring(tagGen)
        .. " gen=" .. gen .. "; saved car kept instead of removed", true)
    return updated
end

function CO.cardupOn()
    return CO.on("cardup_one_crew_car")
end

function CO.crewNames(record, uid)
    for _, spec in ipairs(type(record.crew) == "table" and record.crew or {}) do
        if type(spec) == "table" and spec.uid == uid then return true end
    end
    return false
end

-- other car records named by the crew's memory.carCrew that still list the NPC; held and seen count living crew members
function CO.crewHolders(crew, selfId)
    local w = CO.world
    local out, held, seen = {}, 0, 0
    local ledger = type(w.ledger) == "function" and w.ledger() or nil
    if ledger == nil or type(w.actor) ~= "function" then return out, held, seen end
    for _, spec in ipairs(crew or {}) do
        local actor = type(spec) == "table" and w.actor(spec.uid) or nil
        if actor ~= nil and actor.lifecycle ~= "dead" then
            seen = seen + 1
            local claim = type(actor.memory) == "table" and actor.memory.carCrew or nil
            local id = type(claim) == "table" and claim.squad or nil
            if id ~= nil and id ~= selfId then
                local other = out[id] or ledger.peek(id)
                if type(other) == "table" and other.vehicle ~= nil and other.state ~= "wiped" and CO.crewNames(other, spec.uid) then
                    out[id] = other
                    held = held + 1
                end
            end
        end
    end
    return out, held, seen
end

function CO.soleHolder(crew, selfId)
    local holders, held, seen = CO.crewHolders(crew, selfId)
    local only, count = nil, 0
    for _, other in pairs(holders) do only, count = other, count + 1 end
    if count == 1 and held == seen then return only, count end
    return nil, count
end

function CO.carKept(car)
    local w = CO.world
    if car == nil then return false end
    local mode = ProjectALife.DrivingCarMode
    if mode ~= nil and type(mode.player) == "function" and mode.player(w.id(car)) == true then return true end
    if type(w.claimed) == "function" and w.claimed(car) then return true end
    if type(w.playerSeated) == "function" and w.playerSeated(car) then return true end
    return false
end

-- foreign: a holder whose record does not tag this car; same: holders that tag this car
function CO.holdersFor(crew, carId)
    local w = CO.world
    local holders = CO.crewHolders(crew, nil)
    local car = type(w.car) == "function" and w.car(carId) or nil
    local tagged = nil
    if car ~= nil and type(w.tagSquad) == "function" then tagged = w.tagSquad(car) end
    local foreign, same = nil, {}
    for id, other in pairs(holders) do
        if tagged ~= nil and id == tagged then same[#same + 1] = id
        elseif foreign == nil then foreign = other end
    end
    return foreign, same
end

function CO.beginHolders(specs, carId)
    if not CO.cardupOn() then return {}, nil end
    local foreign, same = CO.holdersFor(specs, carId)
    if foreign ~= nil then
        CO.metrics.beginHeld = (CO.metrics.beginHeld or 0) + 1
        CO.log("offline_begin_held", carId, "car=" .. tostring(carId) .. " holder=" .. tostring(foreign.id)
            .. "; the crew belongs to another car record, no second record made")
    end
    return same, foreign
end

function CO.supersede(ids, newId)
    local ledger = CO.world.ledger()
    for _, id in ipairs(ids or {}) do
        local fresh = ledger ~= nil and id ~= newId and ledger.read(id) or nil
        if fresh ~= nil and ledger.remove(fresh.id, fresh.revision, "car_offline_superseded") then
            CO.carhyd.seen[id], CO.carhyd.lost[id] = nil, nil
            CO.metrics.superseded = (CO.metrics.superseded or 0) + 1
            CO.log("offline_superseded", id, "squad=" .. tostring(id) .. " by=" .. tostring(newId) .. "; the new record replaces it", true)
        end
    end
end

function CO.retire(q, holder, where, carId)
    local ledger = CO.world.ledger()
    local fresh = ledger ~= nil and ledger.read(q.id) or nil
    if fresh == nil or not ledger.remove(fresh.id, fresh.revision, "crew_in_other_car") then return false end
    CO.carhyd.seen[q.id], CO.carhyd.lost[q.id] = nil, nil
    CO.metrics.crewRetired = (CO.metrics.crewRetired or 0) + 1
    CO.anomaly("crew_two_cars", q, "retired=" .. tostring(q.id) .. " holder=" .. tostring(holder.id) .. " at=" .. tostring(where), carId)
    CO.log("offline_crew_elsewhere", q.id, "squad=" .. tostring(q.id) .. " holder=" .. tostring(holder.id) .. " at=" .. tostring(where)
        .. "; the crew belongs to another car record, this record makes no car", true)
    return true
end

-- an offline record whose whole crew belongs to another car record makes no second car
function CO.stageDuplicate(q)
    if not CO.cardupOn() then return false end
    local holder, count = CO.soleHolder(q.crew, q.id)
    if holder ~= nil then return CO.retire(q, holder, "stage") end
    if count > 0 then
        CO.log("offline_crew_split", q.id, "squad=" .. tostring(q.id) .. " holders=" .. tostring(count)
            .. "; part of the crew belongs to other car records")
    end
    return false
end

-- a live record with its car loaded: a holder with its own loaded car keeps the crew, else this record takes it back
function CO.adoptDuplicate(q, car)
    if not CO.cardupOn() then return false end
    local w = CO.world
    local holders, held, seen = CO.crewHolders(q.crew, q.id)
    local only, count = nil, 0
    for _, other in pairs(holders) do only, count = other, count + 1 end
    if count == 0 then return false end
    if count == 1 and held == seen and CO.lock(only).state == "live" and not CO.carKept(car) then
        local theirs = w.car(only.vehicle.id, only)
        if theirs ~= nil and theirs ~= car then return CO.retire(q, only, "adopt", w.id(car)) end
    end
    if type(w.reclaimCrew) == "function" and w.reclaimCrew(q.crew, q.id) then
        CO.metrics.crewReclaimed = (CO.metrics.crewReclaimed or 0) + 1
        CO.log("offline_crew_reclaimed", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(w.id(car))
            .. "; the record whose car is loaded takes the crew back", true)
    end
    return false
end

function CO.qaLine()
    local m = CO.metrics
    return "[ALIFE-QA] CarOffline: row=" .. tostring(CO.cardupOn()) .. " records=" .. tostring(#(CO.vehicleSquads()))
        .. " staged=" .. tostring(m.staged or 0) .. " released=" .. tostring(m.released or 0) .. " lost=" .. tostring(m.lost or 0)
        .. " dup=" .. tostring(m.duplicates or 0) .. " readopt=" .. tostring(m.readopted or 0) .. " kept=" .. tostring(m.kept or 0)
        .. " staleBind=" .. tostring(m.staleBindings or 0) .. " staleKept=" .. tostring(m.staleKept or 0)
        .. " retired=" .. tostring(m.crewRetired or 0) .. " reclaimed=" .. tostring(m.crewReclaimed or 0)
        .. " held=" .. tostring(m.beginHeld or 0) .. " superseded=" .. tostring(m.superseded or 0)
end

function CO.rehydrate(q, ledger, now, players)
    local w = CO.world
    local lock = CO.lock(q)
    if lock.state ~= "live" or q.stage ~= nil or #players == 0 then return false end
    if now - (tonumber(lock.since) or now) < CO.road.rehydrateMs then return false end
    if CO.nearest(players, q.x, q.y) > CO.settings.reach or not w.squareLoaded(q.x, q.y) then return false end
    if type(w.clientSide) == "function" and w.clientSide() then return false end
    if CO.carhydOn() and CO.carhydWait(q, now) then return false end
    local n = (CO.rehydrating[q.id] or 0) + 1
    CO.rehydrating[q.id] = n
    CO.metrics.rehydrated = (CO.metrics.rehydrated or 0) + 1
    CO.log("offline_rehydrate", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(q.vehicle.id) .. " at=" .. math.floor(q.x) .. "," .. math.floor(q.y)
        .. " n=" .. n .. "; saved car did not load, re-creating from the record")
    local lost = CO.lose(q, ledger, now) ~= nil
    if lost and CO.carhydOn() then CO.carhyd.lost[q.id] = CO.lock(q).gen + 1 end
    return lost
end

function CO.fitSeats(crew, usable)
    local open, owner, out, moved = {}, {}, {}, false
    for _, seat in ipairs(usable) do open[seat] = true end
    for i, spec in ipairs(crew) do
        out[i] = CO.copy(spec)
        if open[spec.seat] and owner[spec.seat] == nil then owner[spec.seat] = i end
    end
    for i, spec in ipairs(out) do
        if owner[spec.seat] ~= i then
            if spec.seat == 0 then return nil end
            local free
            for _, seat in ipairs(usable) do
                if seat > 0 and owner[seat] == nil then free = seat break end
            end
            if free == nil then return nil end
            owner[free], spec.seat, moved = i, free, true
        end
    end
    return out, moved
end

function CO.fitCrew(car, crew)
    local w = CO.world
    if type(w.usableSeats) ~= "function" then return crew, false end
    local usable = w.usableSeats(car)
    local fit, moved = CO.fitSeats(crew, usable)
    if fit ~= nil or type(w.installSeat) ~= "function" then return fit, moved end
    local have = {}
    for _, seat in ipairs(usable) do have[seat] = true end
    for _, spec in ipairs(crew) do
        if not have[spec.seat] and w.installSeat(car, spec.seat) then have[spec.seat] = true end
    end
    usable = w.usableSeats(car)
    return CO.fitSeats(crew, usable)
end

function CO.stage(q, now)
    local w = CO.world
    local ledger = w.ledger()
    if ledger == nil or not CO.isOffline(q) then return nil end
    if now < (tonumber(q.stageRetryMs) or 0) then return nil end
    if not w.squareLoaded(q.x, q.y) then return nil end
    if not CO.crewReady(q) then return nil end
    if CO.stageDuplicate(q) then return nil end
    local sx, sy = q.x, q.y
    if q.cs ~= nil and ProjectALife.CarsStart ~= nil then
        local good, gx, gy = ProjectALife.CarsStart.stageGate(q, w.players(), now)
        if not good or not w.squareLoaded(gx, gy) then return nil end
        sx, sy = gx, gy
    elseif CO.roadOn() then
        sx, sy = CO.stageSpot(q, sx, sy, now)
        if sx == nil then return nil end
    end
    local gen = CO.lock(q).gen + 1
    local heading = q.carTrip.heading or 0
    local locked = ledger.update(q.id, q.revision, function(r)
        r.lock = { state = "live", gen = gen, since = now }
        r.stage = { atMs = now }
    end)
    if locked == nil then return nil end
    local car, why = w.createCar(q.vehicle, sx, sy, heading, q.id, gen)
    if car == nil then
        CO.log("offline_stage_failed", q.id, "squad=" .. tostring(q.id) .. " " .. tostring(why))
        local fresh = ledger.read(q.id)
        if fresh ~= nil then
            ledger.update(fresh.id, fresh.revision, function(r)
                r.lock = { state = "offline", gen = gen + 1, since = now }
                r.stage = nil
                r.stageRetryMs = now + CO.settings.retryMs
            end, true)
        end
        return nil
    end
    local crew, moved = CO.fitCrew(car, q.crew)
    if crew == nil then
        w.removeCar(car)
        CO.log("offline_stage_failed", q.id, "squad=" .. tostring(q.id) .. " too_few_seats crew=" .. #q.crew)
        local fresh = ledger.read(q.id)
        if fresh ~= nil then
            ledger.update(fresh.id, fresh.revision, function(r)
                r.lock = { state = "offline", gen = gen + 1, since = now }
                r.stage = nil
                r.stageRetryMs = now + CO.settings.retryMs
            end, true)
        end
        return nil
    end
    local carId = w.id(car)
    local snapshot = w.snapshot(car)
    snapshot.id = carId
    local fresh = ledger.read(q.id)
    ledger.update(fresh.id, fresh.revision, function(r)
        r.vehicle = snapshot
        r.stage.carId = carId
        if moved then r.crew = CO.copy(crew) end
    end, true)
    if moved then CO.log("offline_seats_moved", q.id, "squad=" .. tostring(q.id) .. " car=" .. tostring(carId), true) end
    for _, spec in ipairs(crew) do w.wake(car, spec, q.x, q.y, q.id, gen) end
    CO.metrics.staged = CO.metrics.staged + 1
    if ProjectALife.CarsStart ~= nil then ProjectALife.CarsStart.onStaged(q) end
    CO.log("offline_stage", q.id, "car=" .. tostring(carId) .. " squad=" .. tostring(q.id) .. " at=" .. math.floor(q.x) .. "," .. math.floor(q.y), true)
    return carId
end

function CO.finishStage(q, now)
    local w = CO.world
    local ledger = w.ledger()
    local car = w.car(q.stage.carId, q)
    if car == nil then return CO.rollback(q, now, "car_gone") end
    if not CO.crewReady(q) then return false end
    local ready = true
    for _, spec in ipairs(q.crew) do
        if not w.bodyReady(spec) then ready = false end
    end
    if ready then
        local trip = q.carTrip
        local route = {}
        if trip.done ~= true then
            local _, _, _, index = CO.at(trip, trip.travelled)
            for i = index, #trip.points do route[#route + 1] = { x = trip.points[i].x, y = trip.points[i].y } end
        end
        local ok, why = w.seat(car, q.crew, route, trip, q.tuning, q.natural)
        if ok then
            local fresh = ledger.read(q.id)
            if fresh ~= nil then ledger.update(fresh.id, fresh.revision, function(r) r.stage, r.crewFailure = nil, nil end, true) end
            if q.natural and w.restoreNatural then w.restoreNatural(q, car) end
            return true
        end
        CO.log("offline_seat_failed", q.id, "squad=" .. tostring(q.id) .. " " .. tostring(why))
    end
    if now - (tonumber(q.stage.atMs) or now) > CO.settings.pendingMs then
        return CO.rollback(q, now, "crew_not_ready")
    end
    return false
end

function CO.rollback(q, now, why)
    local w = CO.world
    local ledger = w.ledger()
    local car = q.stage ~= nil and w.car(q.stage.carId, q) or nil
    if q.stage ~= nil and q.stage.adopted == true then
        ledger.update(q.id, q.revision, function(r)
            r.stage = nil
            r.stageRetryMs = now + CO.settings.retryMs
        end, true)
        CO.log("offline_reconnect_wait", q.id, "squad=" .. tostring(q.id) .. " why=" .. tostring(why) .. "; existing car retained")
        return false
    end
    for _, spec in ipairs(q.crew or {}) do w.stow(car, spec, q.id, q.x, q.y) end
    if car ~= nil then w.removeCar(car) end
    local fresh = ledger.read(q.id)
    if fresh ~= nil then
        ledger.update(fresh.id, fresh.revision, function(r)
            r.lock = { state = "offline", gen = CO.lock(r).gen + 1, since = now }
            r.stage = nil
            r.stageRetryMs = now + CO.settings.retryMs
        end, true)
    end
    CO.metrics.rolledBack = CO.metrics.rolledBack + 1
    CO.log("offline_stage_rollback", q.id, "squad=" .. tostring(q.id) .. " why=" .. tostring(why), true)
    return false
end

function CO.release(q, now)
    local w = CO.world
    local ledger = w.ledger()
    local car = w.car(q.vehicle.id, q)
    if car == nil or ledger == nil then return nil end
    if CO.keptCar(car) then return nil end
    if not CO.crewReady(q) then return nil end
    local x, y = w.position(car)
    local snapshot = w.snapshot(car)
    snapshot.id = q.vehicle.id
    local trip = q.carTrip
    local route = w.remaining(car)
    local dest
    if type(route) == "table" and #route > 0 then
        local last = route[#route]
        dest = { x = last.x, y = last.y }
    else
        dest = { x = trip.destX, y = trip.destY }
    end
    if q.cars2 and q.cars2.state == "drive" and q.cars2.dest then dest = q.cars2.dest end
    local planned
    if CO.dist(x, y, dest.x, dest.y) >= CO.settings.minTiles and (trip.loop == true or trip.done ~= true or #(route or {}) > 0) then
        planned = CO.plan(x, y, dest.x, dest.y, trip.speedKmh, trip.command)
    end
    if planned == nil then
        planned = { points = { { x = x, y = y }, { x = x, y = y } }, total = 0, travelled = 0, speedKmh = trip.speedKmh,
            nodes = {}, destX = x, destY = y, command = trip.command, done = true }
    end
    if trip.speedMul ~= nil then planned.speedMul, planned.auto = trip.speedMul, trip.auto end
    planned.paused = trip.paused
    if type(w.paused) == "function" then
        local paused = w.paused(car)
        if paused ~= nil then planned.paused = paused end
    end
    local gen = CO.lock(q).gen + 1
    local updated = ledger.update(q.id, q.revision, function(r)
        r.vehicle, r.carTrip = snapshot, planned
        r.x, r.y = x, y
        r.lock = { state = "offline", gen = gen, since = now }
        r.stage = nil
        r.lastSimulatedHours = CO.hours()
        if planned.done == true then r.task = { kind = "car_parked", label = "parked", stationary = true, completedHours = CO.hours() } end
    end)
    if updated == nil then return nil end
    w.tag(car, q.id, gen)
    if w.dropBinding ~= nil then w.dropBinding(q.vehicle.id) end
    local stowed = true
    for _, spec in ipairs(q.crew) do
        if not w.stow(car, spec, q.id, x, y) then stowed = false end
    end
    if not stowed or not w.removeCar(car) then
        CO.log("offline_release_failed", q.id, "squad=" .. tostring(q.id), true)
        local fresh = ledger.read(q.id)
        if fresh ~= nil then
            ledger.update(fresh.id, fresh.revision, function(r) r.lock = { state = "live", gen = gen + 1, since = now } end, true)
            if w.car(q.vehicle.id) ~= nil then w.tag(car, q.id, gen + 1) end
        end
        return nil
    end
    CO.metrics.released = CO.metrics.released + 1
    if ProjectALife.CarsStart ~= nil then ProjectALife.CarsStart.onReleased(q) end
    CO.log("offline_trip", q.id, "car=" .. tostring(q.vehicle.id) .. " squad=" .. tostring(q.id) .. " from=" .. math.floor(x) .. ","
        .. math.floor(y) .. " to=" .. math.floor(dest.x) .. "," .. math.floor(dest.y) .. " eta="
        .. string.format("%.1f", (planned.total or 0) / CO.tilesPerHour(planned.speedKmh)) .. "h", true)
    return updated
end

function CO.authorityLost(carId)
    local w = CO.world
    local ledger = w.ledger()
    local q = ledger ~= nil and CO.byVehicle(carId) or nil
    if q == nil or CO.lock(q).state ~= "live" then return false end
    local now = CO.nowMs()
    local fresh = ledger.read(q.id)
    if fresh == nil then return false end
    CO.metrics.authorityLost = CO.metrics.authorityLost + 1
    if w.dropBinding ~= nil then w.dropBinding(carId) end
    local fails = (tonumber(fresh.authFails) or 0) + 1
    ledger.update(fresh.id, fresh.revision, function(r)
        r.stage = { atMs = now, carId = carId }
        r.authFails = fails
    end, true)
    fresh = ledger.read(q.id)
    if fresh == nil then return false end
    CO.rollback(fresh, now, "authority")
    if fails >= CO.settings.authorityFails then
        local back = ledger.read(q.id)
        if back ~= nil then
            ledger.update(back.id, back.revision, function(r) r.stageRetryMs = now + CO.settings.authorityBackoffMs end, true)
        end
    end
    return true
end

function CO.tick(now)
    local w = CO.world
    if not CO.enabled() or type(w.ledger) ~= "function" then return 0 end
    now = now or CO.nowMs()
    if now < CO.nextScanMs then return 0 end
    local scanGap = CO.settings.scanMs
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 then scanGap = scanGap * perf.shed("traffic") end
    CO.nextScanMs = now + scanGap
    local squads, ledger = CO.vehicleSquads()
    if ledger == nil then return 0 end
    local players = w.players()
    local work = 0
    if now >= CO.nextReconcileMs then
        CO.nextReconcileMs = now + CO.settings.reconcileMs
        work = work + CO.reconcile(now)
        squads = CO.vehicleSquads()
    end
    for _, q in ipairs(squads) do
        local lock = CO.lock(q)
        if lock.state == "offline" then
            if CO.expireNatural(q) then work = work + 1
            elseif #players > 0 and CO.nearest(players, q.x, q.y) <= CO.settings.reach
                    and now - (tonumber(lock.since) or 0) >= CO.settings.stageGapMs then
                if CO.stage(q, now) ~= nil then work = work + 1 end
            end
        elseif q.stage ~= nil then
            if CO.finishStage(q, now) then work = work + 1 end
        elseif w.car(q.vehicle.id, q) ~= nil then
            local car = w.car(q.vehicle.id, q)
            local x, y = w.position(car)
            if (#players == 0 or CO.nearest(players, x, y) > CO.settings.leave)
                    and now - (tonumber(lock.since) or 0) >= CO.settings.dwellMs and not CO.claimed(car) then
                if CO.release(q, now) ~= nil then work = work + 1 end
            elseif now - (tonumber(q.syncMs) or 0) > CO.settings.syncMs then
                CO.checkpoint(q, car, now)
            end
        elseif CO.on("car_rehydrate") and CO.rehydrate(q, ledger, now, players) then
            work = work + 1
        end
    end
    return work
end

return CO
