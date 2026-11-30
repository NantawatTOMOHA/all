require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Driving/ALifeCars2"

ProjectALife = ProjectALife or {}
if ProjectALife.Cars4 then return ProjectALife.Cars4 end

local C4 = {
    data = {
        fuel = { lowPct = 10, pullPct = 4, pumpReach = 90, scanRadius = 36, scanPerTick = 450, rescanMs = 600000, rangeMul = 1.3,
            arriveTiles = 10, refuelMaxSec = 25, boardMinTiles = 8, boardRetryMs = 4000, boardTries = 6, stopAhead = 18,
            tickMs = 2000, carsPerTick = 3, watchReach = 140, giveUpMs = 240000, liveSlotMs = 30000, gotoCapMs = 150000 },
        ride = { maxCars = 2, snapTiles = 45, minTiles = 14, parkTiles = 22, waitMs = 90000, boardTries = 6, boardRetryMs = 3000,
            boardGiveUpMs = 45000, seats = 4, driveCapMs = 240000, ttlMs = 1200000, leaveTiles = 60, fuelFraction = 1, sweepMs = 30000,
            tickMs = 2000, arriveTiles = 14 },
        driveBy = { decel = 4, stepKmh = 5, minKmh = 30, passKmh = 55 },
    },
    metrics = { lowSeen = 0, pumpTrips = 0, refuels = 0, pulls = 0, finds = 0, boards = 0, boardRetries = 0, boardGaveUp = 0, scans = 0,
        pumpsFound = 0, rides = 0, rideBoards = 0, rideFails = 0, rideParked = 0, rideRemoved = 0, capped = 0 },
}
ProjectALife.Cars4 = C4

function C4.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C4.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function C4.reset()
    local fresh = {}
    for key in pairs(C4.metrics) do fresh[key] = 0 end
    C4.metrics = fresh
end

function C4.rangeTiles(fuelPct)
    local c2 = ProjectALife.Cars2
    local per = c2 ~= nil and c2.data.fuel.pctPerTile or 0.012
    local reserve = c2 ~= nil and c2.data.fuel.emptyPct or 0.5
    local left = C4.num(fuelPct, 0) - reserve
    if left < 0 then left = 0 end
    return left / per
end

function C4.fuelDecision(f)
    local r = C4.data.fuel
    if type(f) ~= "table" or not C4.on("cars4_live_fuel") then return "none", "off" end
    local pct = C4.num(f.fuelPct, 100)
    if pct > r.lowPct then return "none", "ok" end
    local range = C4.rangeTiles(pct)
    local left = f.tripLeft ~= nil and C4.num(f.tripLeft, 0) or nil
    if left ~= nil and pct > r.pullPct and range >= left * 1.2 then return "none", "enough" end
    local gap = f.pumpTiles ~= nil and C4.num(f.pumpTiles, 1e9) or nil
    if gap ~= nil and f.pumpPowered == true and gap <= r.pumpReach and range >= gap * r.rangeMul then return "pump", "station" end
    if pct <= r.pullPct then return "pull", "nearly_dry" end
    return "look", "no_station_yet"
end

function C4.nextCell(st, radius)
    st.dx = st.dx or -radius
    st.dy = st.dy or -radius
    if st.dx > radius then return nil end
    local dx, dy = st.dx, st.dy
    st.dy = st.dy + 1
    if st.dy > radius then
        st.dy = -radius
        st.dx = st.dx + 1
    end
    return dx, dy
end

function C4.pickPump(list, x, y, reach, bad)
    local best, bestGap
    for index = 1, #list do
        local p = list[index]
        if p.powered == true and not (bad ~= nil and bad[p.key] == true) then
            local gap = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
            if gap <= reach and (bestGap == nil or gap < bestGap) then best, bestGap = p, gap end
        end
    end
    return best, bestGap
end

function C4.boardDecision(f)
    local r = C4.data.fuel
    if type(f) ~= "table" then return "wait", "no_facts" end
    if f.hasDest ~= true or C4.num(f.dist, 0) < r.boardMinTiles then return "arrive", "at_destination" end
    if f.crewReady ~= true then
        if C4.num(f.tries, 0) >= r.boardTries then return "give_up", "crew_not_ready" end
        return "wait", "crew_not_ready"
    end
    if C4.num(f.now, 0) < C4.num(f.retryAt, 0) then return "wait", "retry" end
    return "board", "ok"
end

function C4.stopPoint(route, ahead)
    local left = ahead
    for index = 2, #route do
        local a, b = route[index - 1], route[index]
        local len = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
        if left <= len and len > 0 then
            local t = left / len
            return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t
        end
        left = left - len
    end
    local last = route[#route]
    if last == nil then return nil end
    return last.x, last.y
end

function C4.rideGate(f)
    local r = C4.data.ride
    if type(f) ~= "table" then return false, "no_facts" end
    if not C4.on("cars4_hunter_ride") then return false, "off" end
    if f.mounted ~= true or f.inTown ~= true then return false, "not_mounted" end
    if C4.num(f.rides, 0) >= r.maxCars then return false, "cap" end
    if C4.num(f.members, 0) < 1 then return false, "no_members" end
    return true, "ok"
end

function C4.rideNext(r, f)
    local d = C4.data.ride
    if f.squadAlive == false then return "remove", "hunt_over" end
    if r.phase == "wait" then
        if C4.num(f.bodies, 0) >= C4.num(f.want, 1) then return "spawn", "bodies_ready" end
        if C4.num(f.now, 0) - C4.num(r.since, 0) > d.waitMs then return "fail", "no_bodies" end
        return "wait", "bodies"
    end
    if r.phase == "board" then
        if f.carLive ~= true then return "fail", "car_gone" end
        if C4.num(r.tries, 0) >= d.boardTries or C4.num(f.now, 0) - C4.num(r.since, 0) > d.boardGiveUpMs then return "fail", "board" end
        if C4.num(f.now, 0) < C4.num(r.retryAt, 0) then return "wait", "retry" end
        return "seat", "try"
    end
    if r.phase == "drive" then
        if f.carLive ~= true then return "fail", "car_gone" end
        if f.arrived == true or C4.num(f.crewIn, 0) <= 0 then return "parked", "arrived" end
        if C4.num(f.now, 0) - C4.num(r.since, 0) > d.driveCapMs then return "parked", "time_cap" end
        return "wait", "driving"
    end
    if r.phase == "park" then
        if f.carLive ~= true then return "remove", "car_gone" end
        if C4.num(f.now, 0) - C4.num(r.since, 0) >= d.ttlMs and C4.num(f.nearest, 0) >= d.leaveTiles then return "remove", "ttl" end
        return "wait", "parked"
    end
    return "wait", "idle"
end

function C4.driveBy(kmh, record, car, xyFn, targetFn)
    if type(kmh) ~= "number" or not C4.on("cars4_driveby_pace") then return kmh end
    if type(record) ~= "table" or record.phase ~= "approach" or car == nil then return kmh end
    local sx, sy = xyFn(car)
    local tx, ty = targetFn(record)
    if sx == nil or tx == nil then return kmh end
    local gap = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    return C4.paceKmh(kmh, gap)
end

function C4.paceKmh(kmh, gap)
    local d = C4.data.driveBy
    local reach = ProjectALife.CarAction ~= nil and ProjectALife.CarAction.settings.passReach or 25
    local run = d.passKmh
    local fx = ProjectALife.CarsFx
    if fx ~= nil then reach, run = fx.reach(reach), fx.runKmh(run) end
    run = run / 3.6
    local over = gap - reach
    if over < 0 then over = 0 end
    local cap = math.sqrt(run * run + 2 * d.decel * over) * 3.6
    if kmh <= cap then return kmh end
    local stepped = math.floor(cap / d.stepKmh) * d.stepKmh
    if stepped < d.minKmh then stepped = d.minKmh end
    if stepped >= kmh then return kmh end
    C4.metrics.capped = C4.metrics.capped + 1
    return stepped
end

return C4
