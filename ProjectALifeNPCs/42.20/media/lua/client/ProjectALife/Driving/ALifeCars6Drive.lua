require "ProjectALife/Driving/ALifeCars6"

ProjectALife = ProjectALife or {}

local C6 = ProjectALife.Cars6

local D = { metrics = { scans = 0, skipped = 0, noWorld = 0 } }
ProjectALife.Cars6Drive = D

function D.flagOf(s)
    local id = s.vehicle:getId()
    local journey = ProjectALife.Cars2Server
    local flags = journey ~= nil and type(journey.flags) == "table" and journey.flags or nil
    local flag = flags ~= nil and flags[id] or nil
    if flag == nil and ProjectALife.Cars2Drive ~= nil and type(ProjectALife.Cars2Drive.remote) == "table" then
        flag = ProjectALife.Cars2Drive.remote[id]
    end
    return flag
end

function D.destOf(s)
    local flag = D.flagOf(s)
    if type(flag) ~= "table" or type(flag.dest) ~= "table" then return nil end
    local x, y = tonumber(flag.dest.x), tonumber(flag.dest.y)
    if x == nil or y == nil then return nil end
    return { x = x, y = y }
end

function D.eligible(s)
    if s.systemArrival == true or s.carAction == true then return true end
    return D.flagOf(s) ~= nil
end

function D.row(s)
    local row = s.cars6
    if row == nil then
        row = { ram = C6.ramRow(nil), nextAt = 0, braking = false, refillAt = 0, eligibleAt = 0, eligible = false, passSet = false,
            style = C6.crewStyle(s.vehicle:getId()) }
        C6.count(row.style == "committed" and "styleCommitted" or "styleCautious")
        s.cars6 = row
    end
    return row
end

function D.ahead(v, range)
    local drive = ProjectALife.Cars2Drive
    if drive == nil or type(drive.ahead) ~= "function" then
        D.metrics.noWorld = D.metrics.noWorld + 1
        return 0, nil
    end
    return drive.ahead(v, v:getX(), v:getY(), range)
end

function D.health(s)
    local health = ProjectALife.CarHullHealth
    local value = health and health.percentage and health.percentage(s.vehicle)
    if value ~= nil then return value end
    local state = s.damageState
    if type(state) ~= "table" then return nil end
    local engine, body = tonumber(state.engine), tonumber(state.body)
    if engine == nil or body == nil then return nil end
    return math.min(engine, body)
end

function D.goalTiles(s, v)
    local route = s.route
    if type(route) ~= "table" or #route == 0 then return nil end
    local last = route[#route]
    if type(last) ~= "table" or last.kind ~= "dismount" then return nil end
    return C6.dist(v:getX(), v:getY(), last.x, last.y)
end

function D.chain(x, y, dest)
    local offline = ProjectALife.CarOffline
    if offline == nil or type(offline.chain) ~= "function" then return nil end
    local lane = ProjectALife.Cars9
    if lane ~= nil and type(lane.roadChain) == "function" then
        local snapped = lane.roadChain(x, y, dest.x, dest.y)
        if snapped ~= nil then return snapped end
    end
    local points = offline.chain(x, y, dest.x, dest.y)
    return points
end

function D.stops(s, row)
    local braking = s.braking == true
    if braking and not row.braking then
        C6.noteStop(s.stopReason, s.bail)
        if type(s.obstacle) == "table" and s.obstacle.reason == "zombie" and (tonumber(s.obstacle.distance) or 99) <= 7 then C6.count("stopZombie") end
    end
    row.braking = braking
end

function D.ram(s, v, row, now, speedKmh)
    local Route = ProjectALife.DrivingRoute
    s.cars6Hold, s.cars6Cap = nil, nil
    if Route and Route.carPass then Route.carPass[v:getId()] = nil end
    row.passSet = false
end

function D.refill(s, v, row, now)
    local g = C6.data.goal
    if now < row.refillAt or type(s.route) ~= "table" or #s.route > g.refillAt then return end
    if s.braking or s.exitAt or s.bail ~= nil or s.phase ~= "driving" then return end
    local dest = D.destOf(s)
    if dest == nil then return end
    if row.dest == nil or C6.dist(row.dest.x, row.dest.y, dest.x, dest.y) > 1 then
        if row.dest ~= nil then C6.count("goalChanged") end
        row.dest = dest
    end
    local x, y = v:getX(), v:getY()
    local points, why = C6.refillPoints({ x = x, y = y, heading = s.heading, dest = dest, left = #s.route, chain = D.chain(x, y, dest) })
    if points == nil then
        if why ~= "arriving" and why ~= "enough" then C6.count("refillRefused") end
        row.refillAt = now + g.retryMs
        return
    end
    local Route = ProjectALife.DrivingRoute
    local additions, extra = Route.append(s, points)
    if additions == nil then
        C6.count("refillRefused")
        row.refillAt = now + g.retryMs
        return
    end
    Route.extend(s, additions, extra)
    C6.count("refills")
    C6.count("refillPoints", #additions)
    row.refillAt = now + 1000
end

function D.tick(s, now, speed)
    if ProjectALife.CarAttack and ProjectALife.CarAttack.active(s) then return end
    local v = s.vehicle
    if v == nil then return end
    s.cars6Hold, s.cars6Cap = nil, nil
    local row = D.row(s)
    D.stops(s, row)
    if now < row.nextAt then return end
    row.nextAt = now + C6.data.ram.scanMs
    if now >= row.eligibleAt then
        row.eligibleAt = now + 2000
        row.eligible = D.eligible(s)
    end
    if not row.eligible then
        D.metrics.skipped = D.metrics.skipped + 1
        return
    end
    D.metrics.scans = D.metrics.scans + 1
    if s.braking or s.exitAt or s.phase ~= "driving" then
        s.cars6Hold, s.cars6Cap = nil, nil
        if row.passSet then
            local Route = ProjectALife.DrivingRoute
            if Route ~= nil then Route.carPass[v:getId()] = nil end
            row.passSet = false
        end
        return
    end
    D.ram(s, v, row, now, speed * 3.6)
    if C6.on("cars6_goal") then D.refill(s, v, row, now) end
end

return D
