require "ProjectALife/Driving/ALifeCarGuard"
ProjectALife = ProjectALife or {}
if ProjectALife.CarWatchdog then return ProjectALife.CarWatchdog end

local W = {
    settings = { stallMs = 5000, scanMs = 1000, leaveTiles = 60, fleeTiles = { 25, 50, 80 }, turns = { 0, 0.35, -0.35, 0.7, -0.7 },
        maxActions = 3, actionGapMs = 4000, resetMs = 60000, arriveTiles = 40, kmh = 40,
        stuckMs = 60000, stuckGapMs = 20000, stuckMoveTiles = 2.5, stuckResetTiles = 30, stuckNearTiles = 5 },
    metrics = { checks = 0, resumed = 0, fled = 0, continued = 0, ended = 0, walked = 0, refused = 0, deliberate = 0 },
    last = nil,
}
ProjectALife.CarWatchdog = W

function W.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars2_stall_watchdog") == true
end

function W.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function W.stuckOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars_stuck_seated") == true
end

function W.stuckAction(row, f, x, y, now)
    local c = W.settings
    local d = f.deliberate
    if not W.stuckOn() or f.parked ~= true or f.busy == true or not (f.npcCar == true or f.offline == true)
            or (d ~= nil and d ~= "bail")
            or (f.playerTiles ~= nil and f.playerTiles < c.stuckNearTiles) then
        row.stuckAt = nil
        return nil
    end
    if row.stuckAt == nil or (x - row.stuckX) ^ 2 + (y - row.stuckY) ^ 2 > c.stuckMoveTiles ^ 2 then
        if row.stuckAt ~= nil and row.stuckFx ~= nil and (x - row.stuckFx) ^ 2 + (y - row.stuckFy) ^ 2 > c.stuckResetTiles ^ 2 then
            row.stuckActs, row.stuckFx = 0, nil
        end
        row.stuckX, row.stuckY, row.stuckAt = x, y, now
        return nil
    end
    if now - row.stuckAt < c.stuckMs then return nil end
    if row.stuckLast ~= nil and now - row.stuckLast < c.stuckGapMs then return nil end
    row.stuckLast = now
    row.stuckActs = (row.stuckActs or 0) + 1
    if row.stuckFx == nil then row.stuckFx, row.stuckFy = x, y end
    local n = row.stuckActs
    if n == 1 and W.num(f.routeLeft, 0) > 0 then return "resume", "stuck_seated" end
    if n <= 2 then return "flee", "stuck_seated" end
    if f.arrival == true then return "walk", "stuck_seated" end
    return "end", "stuck_seated"
end

function W.decide(row, f, now)
    local c = W.settings
    if type(row) ~= "table" or type(f) ~= "table" then return nil, "no_facts" end
    if f.npcCar ~= true or f.engineOn ~= true or f.parked ~= true or f.busy == true then
        row.since = nil
        return nil, "not_idle"
    end
    if f.deliberate ~= nil then
        row.since = nil
        return nil, "deliberate:" .. tostring(f.deliberate)
    end
    row.since = row.since or now
    if now - row.since < c.stallMs then return nil, "waiting" end
    if row.actedAt ~= nil and now - row.actedAt < c.actionGapMs then return nil, "acted" end
    if row.actedAt ~= nil and now - row.actedAt > c.resetMs then row.actions = 0 end
    row.actions = W.num(row.actions, 0) + 1
    row.actedAt = now
    if row.actions > c.maxActions then
        if f.driveBy == true then return "end", "gave_up" end
        if f.arrival == true then return "walk", "gave_up" end
        return "end", "gave_up"
    end
    if W.num(f.routeLeft, 0) > 0 then return "resume", "route_left" end
    if f.driveBy == true then
        if W.num(f.playerTiles, 1e9) < c.leaveTiles then return "flee", "near_player" end
        return "end", "trip_over"
    end
    if f.traveler == true then
        if f.destTiles ~= nil and f.destTiles > c.arriveTiles then return "continue", "goal_far" end
        return nil, "arrived"
    end
    if f.arrival == true then return "walk", "arrival_over" end
    return "flee", "idle_lane"
end

function W.fleeRoute(x, y, heading, px, py, isRoad)
    local c = W.settings
    local hx, hy = math.cos(W.num(heading, 0)), math.sin(W.num(heading, 0))
    local ax, ay = hx, hy
    if px ~= nil and py ~= nil then
        local dx, dy = x - px, y - py
        local length = math.sqrt(dx * dx + dy * dy)
        if length > 0.5 then
            dx, dy = dx / length, dy / length
            if dx * hx + dy * hy < -0.2 then ax, ay = dx, dy end
        end
    end
    local base = math.atan2(ay, ax)
    local route = {}
    for _, tiles in ipairs(c.fleeTiles) do
        local chosen = nil
        for _, turn in ipairs(c.turns) do
            local point = { x = x + math.cos(base + turn) * tiles, y = y + math.sin(base + turn) * tiles }
            if isRoad == nil or isRoad(point.x, point.y) then
                chosen = point
                break
            end
        end
        local lab = ProjectALife.Experiments
        local roadBound = lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars9_leg_road") == true and isRoad ~= nil
        if chosen == nil and not roadBound then chosen = { x = x + math.cos(base) * tiles, y = y + math.sin(base) * tiles } end
        if chosen ~= nil then route[#route + 1] = chosen end
    end
    return route
end

function W.isRoad(x, y)
    local road = ProjectALife.Road
    if road == nil or type(road.isRoadSquare) ~= "function" or type(getCell) ~= "function" then return true end
    local square = getCell():getGridSquare(math.floor(x), math.floor(y), 0)
    if square == nil then return true end
    local ok, answer = pcall(road.isRoadSquare, square)
    return ok and answer == true
end

function W.nearestPlayer(x, y)
    local best = nil
    local function consider(p)
        if p == nil or type(p.getX) ~= "function" then return end
        local d = math.sqrt((p:getX() - x) ^ 2 + (p:getY() - y) ^ 2)
        if best == nil or d < best.d then best = { d = d, x = p:getX(), y = p:getY() } end
    end
    if type(getOnlinePlayers) == "function" then
        local list = getOnlinePlayers()
        if list ~= nil then for index = 0, list:size() - 1 do consider(list:get(index)) end end
    end
    if best == nil and type(getSpecificPlayer) == "function" then consider(getSpecificPlayer(0)) end
    return best
end

function W.markCar(car, kind)
    if car == nil or type(car.getModData) ~= "function" or kind == nil then return false end
    car:getModData().ProjectALifeCarAction = tostring(kind)
    if type(isServer) == "function" and isServer() and type(car.transmitModData) == "function" then car:transmitModData() end
    return true
end

function W.clearCar(car)
    if car == nil or type(car.getModData) ~= "function" then return false end
    if type(car.hasModData) == "function" and car:hasModData() ~= true then return false end
    local data = car:getModData()
    if type(data) ~= "table" or data.ProjectALifeCarAction == nil or data.ProjectALifeCarAction == "drive_by" then return false end
    data.ProjectALifeCarAction = nil
    if type(isServer) == "function" and isServer() and type(car.transmitModData) == "function" then car:transmitModData() end
    return true
end

function W.markOf(car)
    if car == nil or type(car.getModData) ~= "function" then return nil end
    if type(car.hasModData) == "function" and car:hasModData() ~= true then return nil end
    local data = car:getModData()
    return type(data) == "table" and data.ProjectALifeCarAction or nil
end

function W.deliberate(s, id)
    local health = ProjectALife.CarHullHealth
    if health and health.disabled and health.disabled(s.vehicle) then return "disabled" end
    if s.stopRequested == true or s.resumeIntent == false then return "stop" end
    local attack = ProjectALife.CarAttack
    if attack and attack.retained(s) then return "retained" end
    if s.bail ~= nil then return "bail" end
    if s.terrainWaiting then return "terrain" end
    if s.pursuit ~= nil and not s.pursuit.over then return "pursuit" end
    local c4 = ProjectALife.Cars4Server
    if c4 ~= nil and type(c4.fuel) == "table" and c4.fuel[id] ~= nil then return "fuel" end
    local action = ProjectALife.CarActionServer
    local record = action ~= nil and type(action.records) == "table" and action.records[id] or nil
    if record ~= nil and record.kind ~= "drive_by" then return "car_action:" .. tostring(record.kind) end
    local mark = W.markOf(s.vehicle)
    local remote = type(isClient) == "function" and isClient() == true
        and not (type(isServer) == "function" and isServer() == true)
    if record == nil and mark ~= nil and mark ~= "drive_by" and (action == nil or remote) then
        return "car_action:" .. tostring(mark)
    end
    local sleeping = ProjectALife.DrivingDemoClient
    if sleeping ~= nil and type(sleeping.sleeping) == "table" and sleeping.sleeping[id] then return "sleeping" end
    return nil
end

function W.factsFor(C, s, now)
    local v = s.vehicle
    local id = v:getId()
    local arrivals = ProjectALife.VehicleArrivals
    local journey = arrivals ~= nil and type(arrivals.journeys) == "table" and arrivals.journeys[id] or nil
    local action = ProjectALife.CarActionServer
    local record = action ~= nil and type(action.records) == "table" and action.records[id] or nil
    local drive = ProjectALife.Cars6Drive
    local flag = drive ~= nil and type(drive.flagOf) == "function" and drive.flagOf(s) or nil
    local driveBy = (record ~= nil and record.kind == "drive_by") or (type(journey) == "table" and journey.carAction == "drive_by")
        or s.carActionKind == "drive_by" or W.markOf(v) == "drive_by"
    local f = { npcCar = s.systemArrival == true or s.carAction == true or flag ~= nil or driveBy,
        engineOn = type(v.isEngineRunning) == "function" and v:isEngineRunning() == true,
        parked = s.phase == "seated" and s.manual == true,
        busy = s.exitRequested == true or s.exitAt ~= nil or s.parkPending ~= nil or s.drivePending ~= nil or s.detaching == true
            or s.joining ~= nil or s.joinPending ~= nil or (type(C.departures) == "table" and C.departures[id] ~= nil)
            or (type(C.pending) == "table" and C.pending[id] ~= nil),
        deliberate = W.deliberate(s, id), routeLeft = type(s.route) == "table" and #s.route or 0, driveBy = driveBy == true,
        traveler = flag ~= nil and not driveBy, arrival = s.systemArrival == true and not driveBy }
    if type(v.getModData) == "function" then
        local ok, data = pcall(v.getModData, v)
        f.offline = ok and type(data) == "table" and data.ProjectALifeCarOffline ~= nil
    end
    local near = W.nearestPlayer(v:getX(), v:getY())
    f.playerTiles = near ~= nil and near.d or nil
    f.player = near
    if flag ~= nil and type(flag.dest) == "table" and tonumber(flag.dest.x) ~= nil then
        f.dest = { x = tonumber(flag.dest.x), y = tonumber(flag.dest.y) }
        f.destTiles = math.sqrt((v:getX() - f.dest.x) ^ 2 + (v:getY() - f.dest.y) ^ 2)
    end
    return f
end

function W.speedOf(C, s)
    local id = s.vehicle:getId()
    local tunings = type(C.tunings) == "table" and C.tunings[id] or nil
    return W.num(s.speedKmh, nil) or (type(tunings) == "table" and W.num(tunings.speedKmh, nil)) or W.settings.kmh
end

function W.continueRoute(s, f)
    local offline = ProjectALife.CarOffline
    local v = s.vehicle
    if offline ~= nil and type(offline.chain) == "function" and f.dest ~= nil then
        local lane = ProjectALife.Cars9
        local roadChain = lane ~= nil and type(lane.roadChain) == "function" and lane.roadChain or offline.chain
        local ok, points = pcall(roadChain, v:getX(), v:getY(), f.dest.x, f.dest.y)
        if ok and type(points) == "table" and #points >= 1 then
            local out = {}
            for index = 1, math.min(#points, 8) do out[index] = { x = points[index].x, y = points[index].y } end
            return out
        end
    end
    local heading = W.num(s.heading, 0)
    if f.dest ~= nil then heading = math.atan2(f.dest.y - v:getY(), f.dest.x - v:getX()) end
    return W.fleeRoute(v:getX(), v:getY(), heading, nil, nil, W.isRoad)
end

function W.act(C, s, action, f, why)
    if s.stopRequested == true or s.resumeIntent == false then return false end
    local health = ProjectALife.CarHullHealth
    if health and health.disabled and health.disabled(s.vehicle) then return false end
    local v = s.vehicle
    local id = v:getId()
    W.last = tostring(id) .. ":" .. tostring(action) .. ":" .. tostring(why)
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" then
        pcall(log.add, "Car " .. tostring(id) .. " stall watchdog: idle in the lane, " .. tostring(action) .. " (" .. tostring(why) .. ").")
    end
    if action == "resume" or action == "flee" or action == "continue" then
        local route = s.route
        if action == "flee" then
            local p = f.player
            route = W.fleeRoute(v:getX(), v:getY(), W.num(s.heading, 0), p and p.x, p and p.y, W.isRoad)
        elseif action == "continue" then
            route = W.continueRoute(s, f)
        end
        if type(C.startDrive) ~= "function" or type(route) ~= "table" or #route == 0 then
            W.metrics.refused = W.metrics.refused + 1
            return false
        end
        C.startDrive(id, route, W.speedOf(C, s))
        local key = action == "resume" and "resumed" or action == "flee" and "fled" or "continued"
        W.metrics[key] = W.metrics[key] + 1
        return true
    end
    if action == "walk" and type(C.arrivalWalk) == "function" then
        C.arrivalWalk(s)
        W.metrics.walked = W.metrics.walked + 1
        return true
    end
    if type(C.getOut) == "function" then
        C.getOut(id)
        W.metrics.ended = W.metrics.ended + 1
        return true
    end
    W.metrics.refused = W.metrics.refused + 1
    return false
end

function W.idle(C, s, now)
    if not W.on() or s == nil or s.vehicle == nil then return end
    local signals = ProjectALife.CarSignals
    if signals ~= nil and type(signals.idleOff) == "function" then signals.idleOff(s) end
    local row = s.stallWatch
    if row == nil then
        row = { scanAt = 0 }
        s.stallWatch = row
    end
    if now < row.scanAt then return end
    row.scanAt = now + W.settings.scanMs
    W.metrics.checks = W.metrics.checks + 1
    local f = W.factsFor(C, s, now)
    local v = s.vehicle
    local guard = ProjectALife.CarGuard
    if guard ~= nil and type(guard.idleAction) == "function" then
        local idleAction, idleWhy = guard.idleAction(row, f, guard.gameMinutes())
        if idleAction ~= nil then
            W.act(C, s, idleAction, f, idleWhy)
            return
        end
    end
    local stuckAction, stuckWhy = W.stuckAction(row, f, v:getX(), v:getY(), now)
    if stuckAction ~= nil then
        W.metrics.stuck = (W.metrics.stuck or 0) + 1
        W.act(C, s, stuckAction, f, stuckWhy)
        return
    end
    local action, why = W.decide(row, f, now)
    if action == nil then
        if f.deliberate ~= nil then W.metrics.deliberate = W.metrics.deliberate + 1 end
        return
    end
    W.act(C, s, action, f, why)
end

function W.qaLine()
    local m = W.metrics
    return "[ALIFE-QA] CarWatchdog: row=" .. tostring(W.on()) .. " checks=" .. m.checks .. " resumed=" .. m.resumed .. " fled=" .. m.fled
        .. " continued=" .. m.continued .. " ended=" .. m.ended .. " walked=" .. m.walked .. " stuck=" .. tostring(m.stuck or 0) .. " refused=" .. m.refused .. " last=" .. tostring(W.last)
end

return W
