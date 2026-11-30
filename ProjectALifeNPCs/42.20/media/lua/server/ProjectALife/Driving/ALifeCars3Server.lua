require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeCars3"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Driving/ALifeCars2Server"
require "ProjectALife/Offline/ALifeSquadLedger"
require "ProjectALife/Offline/ALifeWorldHunt"
require "ProjectALife/World/ALifeRoadGraph"

ProjectALife = ProjectALife or {}

local C3 = ProjectALife.Cars3
local CO = ProjectALife.CarOffline

local S = {
    world = {},
    live = {},
    boards = {},
    settings = { tickMs = 5000, carsPerTick = 2 },
    nextTickMs = 0,
    cursor = 0,
}
ProjectALife.Cars3Server = S
local W = S.world
S.reboard = { tiles = 20, legs = 2, banMs = 1800000, keep = 64 }
S.legs, S.legCount, S.bans, S.banCount = {}, 0, {}, 0

function S.log(text)
    print("[ALIFE-CARS3] " .. tostring(text))
end

function W.hours()
    local hours = 0
    if type(getGameTime) == "function" then hours = getGameTime():getWorldAgeHours() end
    return hours
end

function W.ledger() return ProjectALife.SquadLedger end

function W.persistence() return ProjectALife.Persistence end

function W.cars2() return ProjectALife.Cars2Server end

function W.graph() return ProjectALife.RoadGraph end

function W.choice(factionId, count)
    local arrival = ProjectALife.VehicleArrivalVehicle
    if arrival == nil or type(arrival.choice) ~= "function" then return { script = "Base.CarNormal" } end
    local choice = arrival.choice(factionId, count)
    if type(choice) ~= "table" or type(choice.script) ~= "string" then return { script = "Base.CarNormal" } end
    return choice
end

function S.use(name, ...)
    local fn = W[name]
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

function S.reset()
    S.live, S.boards, S.nextTickMs, S.cursor, S.fallback = {}, {}, 0, 0, nil
    S.legs, S.legCount, S.bans, S.banCount = {}, 0, {}, 0
end

function S.store()
    local persistence = S.use("persistence")
    local value = persistence ~= nil and persistence.bucket("cars3", { cars = {}, seq = 0 }) or nil
    if type(value) ~= "table" then
        S.fallback = S.fallback or { cars = {}, seq = 0 }
        value = S.fallback
    end
    value.cars = type(value.cars) == "table" and value.cars or {}
    value.seq = tonumber(value.seq) or 0
    return value
end

function S.dirty()
    local persistence = S.use("persistence")
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function S.hours()
    return S.use("hours") or 0
end

function S.liveFind(q, car, now)
    if not C3.on("cars3_refuel") then return false end
    local r = C3.data.refuel
    local st = S.live[q.id]
    if st == nil then
        st = { startMs = now, slot = 0 }
        S.live[q.id] = st
    end
    if st.gaveUp == true then return false end
    if now - st.startMs >= r.liveGiveUpMs then
        st.gaveUp = true
        return false
    end
    local slot = math.floor((now - st.startMs) / r.liveSlotMs)
    if slot <= st.slot then return false end
    st.slot = slot
    local pct = C3.liveFind(q, slot, ProjectALife.Cars2.townGap(q))
    if pct == nil then return false end
    local cars2 = S.use("cars2")
    if cars2 == nil or cars2.use("applyRefuel", car, { source = "can", addPct = pct }, { id = q.vehicle.id }) ~= true then return false end
    S.live[q.id] = nil
    local hours = S.hours()
    local ledger = S.use("ledger")
    ledger.update(q.id, q.revision, function(row)
        local j = row.cars2
        j.state, j.stateHours, j.searched, j.finds, j.pulled = C3.stateAfter(), hours, 0, (tonumber(j.finds) or 0) + 1, nil
    end, true)
    C3.metrics.liveFinds = C3.metrics.liveFinds + 1
    S.log("crew of " .. tostring(q.id) .. " found fuel, " .. math.floor(pct) .. " percent")
    return true
end

function S.crewReady(q)
    for _, spec in ipairs(q.crew or {}) do
        if not CO.world.bodyReady(spec) then return false end
    end
    return true
end

function S.setDrive(q)
    local ledger = S.use("ledger")
    local hours = S.hours()
    ledger.update(q.id, q.revision, function(row)
        row.cars2.state, row.cars2.stateHours, row.cars2.pulled = "drive", hours, nil
    end, true)
end

function S.carsOff()
    local sweep = ProjectALife.CarSweep
    return sweep ~= nil and type(sweep.carsOff) == "function" and sweep.carsOff() == true
end

function S.banKey(q, car)
    local key = car ~= nil and type(car.getKeyId) == "function" and car:getKeyId() or nil
    return tostring(q ~= nil and q.id or "?") .. "|" .. tostring(key)
end

function S.reboardFacts(f, car, x, y, now, key)
    f.seatCap = true
    if f.hasDest ~= true or C3.num(f.dist, 0) < C3.data.refuel.boardMinTiles then return end
    f.banned = S.reboardBanned(key or car:getId(), x, y, now)
end

function S.reboardBanned(id, x, y, now)
    local r = S.reboard
    local untilMs = S.bans[id]
    if untilMs ~= nil then
        if now < untilMs then return true end
        S.bans[id] = nil
        S.banCount = math.max(0, S.banCount - 1)
    end
    local leg = S.legs[id]
    if leg == nil or CO.dist(x, y, leg.x, leg.y) >= r.tiles or leg.stuck + 1 < r.legs then return false end
    if S.banCount >= r.keep then S.bans, S.banCount = {}, 0 end
    S.bans[id] = now + r.banMs
    S.banCount = S.banCount + 1
    S.legs[id] = nil
    S.legCount = math.max(0, S.legCount - 1)
    C3.metrics.reboardBans = (C3.metrics.reboardBans or 0) + 1
    S.log("car " .. tostring(id) .. " moved under " .. r.tiles .. " tiles over " .. r.legs .. " legs; no re-boarding for "
        .. math.floor(r.banMs / 60000) .. " minutes, the crew walks")
    return true
end

function S.legStart(car, x, y, key)
    local r = S.reboard
    local id = key or car:getId()
    local leg = S.legs[id]
    if leg == nil then
        if S.legCount >= r.keep then S.legs, S.legCount = {}, 0 end
        S.legs[id] = { x = x, y = y, stuck = 0 }
        S.legCount = S.legCount + 1
        return
    end
    if CO.dist(x, y, leg.x, leg.y) < r.tiles then leg.stuck = leg.stuck + 1 else leg.stuck = 0 end
    leg.x, leg.y = x, y
end

function S.liveBoard(q, now)
    local ledger = S.use("ledger")
    if ledger == nil or type(q.cars2) ~= "table" then return false end
    if not C3.on("cars3_refuel") then
        S.setDrive(q)
        return true
    end
    if S.carsOff() then return false end
    if type(q.lock) ~= "table" or q.lock.state ~= "live" or q.stage ~= nil or q.vehicle == nil then return false end
    local car = CO.world.car(q.vehicle.id)
    if car == nil then return false end
    local st = S.boards[q.id]
    local mark = q.cars2.stateHours
    if st == nil or (C3.on("cars3_reboard_ban") and st.mark ~= mark) then
        st = { tries = 0, retryAt = 0, mark = mark }
        S.boards[q.id] = st
    end
    local x, y = CO.world.position(car)
    local dest = q.cars2.dest
    local hasDest = type(dest) == "table" and tonumber(dest.x) ~= nil and tonumber(dest.y) ~= nil
    local gap = hasDest and CO.dist(x, y, dest.x, dest.y) or 0
    local facts = { hasDest = hasDest, dist = gap, crewReady = S.crewReady(q), tries = st.tries, now = now, retryAt = st.retryAt }
    if C3.on("cars3_reboard_ban") then S.reboardFacts(facts, car, x, y, now, S.banKey(q, car)) end
    local decision, why = C3.boardDecision(facts)
    if decision == "wait" then return false end
    local hours = S.hours()
    if decision == "arrive" then
        S.boards[q.id] = nil
        ledger.update(q.id, q.revision, function(row) ProjectALife.Cars2.arrived(row, hours) end, true)
        return true
    end
    if decision == "give_up" then
        S.boards[q.id] = nil
        C3.metrics.boardGaveUp = C3.metrics.boardGaveUp + 1
        S.setDrive(q)
        S.log("crew of " .. tostring(q.id) .. " could not board: " .. tostring(why))
        return true
    end
    local speed = type(q.carTrip) == "table" and q.carTrip.speedKmh or ProjectALife.Cars2.data.destination.kmh
    local trip = CO.plan(x, y, dest.x, dest.y, speed, "park")
    if trip == nil then
        S.boards[q.id] = nil
        ledger.update(q.id, q.revision, function(row) ProjectALife.Cars2.arrived(row, hours) end, true)
        return true
    end
    local route = {}
    for index = 1, #trip.points do route[index] = { x = trip.points[index].x, y = trip.points[index].y } end
    CO.world.dropBinding(car:getId())
    local ok, reason = CO.world.seat(car, q.crew, route, trip, q.tuning)
    if not ok then
        st.tries, st.retryAt = st.tries + 1, now + C3.data.refuel.boardRetryMs
        C3.metrics.boardRetries = C3.metrics.boardRetries + 1
        return false, reason
    end
    S.boards[q.id] = nil
    if C3.on("cars3_reboard_ban") then S.legStart(car, x, y, S.banKey(q, car)) end
    ledger.update(q.id, q.revision, function(row)
        row.carTrip = trip
        row.x, row.y = x, y
        row.task = { kind = "car_trip", label = "driving", dest = trip.nodes[#trip.nodes] }
        row.cars2.state, row.cars2.stateHours, row.cars2.pulled = "drive", hours, nil
    end, true)
    C3.metrics.boards = C3.metrics.boards + 1
    S.log("crew of " .. tostring(q.id) .. " boards and drives on, " .. math.floor(trip.total) .. " tiles to go")
    return true
end

function S.townGapAt(x, y)
    local graph = S.use("graph")
    if graph == nil or graph.built ~= true or type(graph.nearest) ~= "function" then return nil end
    local id, gap = graph.nearest(x, y, "town")
    if id == nil then return nil end
    return gap
end

function S.hunterAdapter(q, length, onRoad, tx, ty)
    local members = type(q) == "table" and type(q.members) == "table" and #q.members or 0
    local plan = C3.hunterPlan({ length = length, onRoad = onRoad == true, members = members,
        roll = C3.hash(tostring(q.id) .. "|hcar"), townGap = S.townGapAt(tonumber(tx) or 0, tonumber(ty) or 0) })
    if plan.mounted then C3.metrics.mounted = C3.metrics.mounted + 1 else C3.metrics.foot = C3.metrics.foot + 1 end
    return plan
end

function S.hunterLanded(q, task, tx, ty)
    local c4 = ProjectALife.Cars4Server
    if c4 ~= nil and c4.rideBegin(q, task, tx, ty) == true then return true end
    return S.parkProp(q, task, tx, ty)
end

function S.parkProp(q, task, tx, ty)
    local w = type(task) == "table" and task.world or nil
    if type(w) ~= "table" or type(w.car) ~= "table" or w.car.inTown ~= true or not C3.on("cars3_hunter_car") then return false end
    local h = C3.data.hunter
    local store = S.store()
    local count = 0
    for _ in pairs(store.cars) do count = count + 1 end
    if count >= h.maxCars then return false, "cap" end
    local graph = S.use("graph")
    local id = graph ~= nil and graph.nearest(q.x, q.y) or nil
    local node = id ~= nil and graph.nodes[id] or nil
    if node == nil or CO.dist(q.x, q.y, node.x, node.y) > h.snapTiles then return false, "no_road" end
    local choice = S.use("choice", q.factionId, type(q.members) == "table" and #q.members or 1)
    local hours = S.hours()
    store.seq = store.seq + 1
    local snapshot = { script = choice.script, x = node.x, y = node.y, parts = {}, fuel = h.fuelFraction, newCar = true }
    if type(choice.color) == "table" then snapshot.hue, snapshot.sat, snapshot.val = choice.color.h, choice.color.s, choice.color.v end
    local rec = { id = "h3:" .. tostring(q.id) .. ":" .. tostring(store.seq), x = node.x, y = node.y, snapshot = snapshot, hours = hours,
        expires = hours + h.ttlHours, squad = q.id, hunter = true }
    store.cars[rec.id] = rec
    C3.metrics.carsMade = C3.metrics.carsMade + 1
    S.dirty()
    return rec
end

function S.carStep(rec, hours, now, off)
    local cars2 = S.use("cars2")
    if cars2 == nil then return false end
    local gap = cars2.nearestTiles(rec.x, rec.y)
    if gap == nil then return false end
    local ledger = S.use("ledger")
    local squad = ledger ~= nil and ledger.peek(rec.squad) or nil
    local alive = not off and type(squad) == "table" and type(squad.task) == "table" and squad.task.kind == "assassin"
    if C3.hunterCarDue(rec, { hours = hours, nearestTiles = gap, squadAlive = alive }) then
        local live = cars2.use("liveCar", rec.id)
        if live ~= nil and cars2.use("dropCar", live, rec) ~= true then return false end
        S.store().cars[rec.id] = nil
        C3.metrics.carsDropped = C3.metrics.carsDropped + 1
        S.dirty()
        return true
    end
    if off then return false end
    return cars2.carPresence(rec, gap, now) == true
end

function S.tick(now)
    now = now or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if now < S.nextTickMs then return 0 end
    S.nextTickMs = now + S.settings.tickMs
    local store = S.store()
    local off = not C3.on("cars3_hunter_car")
    local hours = S.hours()
    local work, seen, index, resume, wrapped = 0, 0, 0, S.cursor or 0, true
    for _, rec in pairs(store.cars) do
        index = index + 1
        if index > resume then
            if seen >= S.settings.carsPerTick then
                wrapped = false
                break
            end
            seen = seen + 1
            S.cursor = index
            if S.carStep(rec, hours, now, off) then work = work + 1 end
            if store.cars[rec.id] == nil then
                index = index - 1
                S.cursor = index
            end
        end
    end
    if wrapped then S.cursor = 0 end
    return work
end

function S.install()
    local hunt = ProjectALife.WorldHunt
    if hunt ~= nil and type(hunt.adapters) == "table" then hunt.adapters.car = S.hunterAdapter end
end

S.install()

return S
