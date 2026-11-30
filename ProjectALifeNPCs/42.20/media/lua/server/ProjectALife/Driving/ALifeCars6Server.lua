require "ProjectALife/Driving/ALifeCars6"

ProjectALife = ProjectALife or {}

local C6 = ProjectALife.Cars6

local S = {
    world = {},
    rows = {},
    traffic = nil,
    roll = nil,
    nextGateMs = 0,
    nextScanMs = 0,
    nextReportMs = 0,
    lastReport = "",
    gateMs = 250,
    reportMs = 60000,
    metrics = { scans = 0, watched = 0, skipped = 0, hostileMarked = 0, fleeSet = 0, dismounts = 0, spotRoutes = 0, errors = 0 },
}
ProjectALife.Cars6Server = S

function S.say(tag, line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil then return sd.say(tag, line) end
    print(line)
    return true
end
local W = S.world

function S.log(text)
    ProjectALife.Cars6Server.say("CARS6", "[ALIFE-CARS6] " .. tostring(text))
end

function S.use(name, ...)
    local fn = W[name]
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

function S.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function S.idLess(a, b)
    return tostring(a) < tostring(b)
end

function S.reset()
    S.rows, S.traffic, S.roll, S.nextGateMs, S.nextScanMs, S.nextReportMs, S.lastReport = {}, nil, nil, 0, 0, 0, ""
    S.selftest, S.idsBuf, S.scanStart = nil, nil, nil
    S.metrics = { scans = 0, watched = 0, skipped = 0, hostileMarked = 0, fleeSet = 0, dismounts = 0, spotRoutes = 0, errors = 0 }
end

function W.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function W.hours()
    if type(getGameTime) == "function" then return getGameTime():getWorldAgeHours() end
    return 0
end

function W.unit()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function W.owner()
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.owner) == "function" then return arrivals.owner() end
    return nil
end

function W.sessions()
    local owner = W.owner()
    return owner ~= nil and type(owner.sessions) == "table" and owner.sessions or nil
end

function W.crew(id)
    local owner = W.owner()
    local binding = owner ~= nil and type(owner.bindings) == "table" and owner.bindings[id] or nil
    return type(binding) == "table" and type(binding.crew) == "table" and binding.crew or {}
end

function W.alive(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return true end
    local record = registry.read(uid)
    return record ~= nil and record.lifecycle ~= "dead"
end

function W.suppression(uid)
    local sup = ProjectALife.Suppression
    if sup == nil or type(sup.value) ~= "function" then return 0 end
    return tonumber(sup.value(uid, sup.nowMs())) or 0
end

function W.damageTotal(car)
    local damage = ProjectALife.CarDamage
    if damage == nil or type(damage.read) ~= "function" then return nil, 4 end
    local snapshot = damage.read(car)
    if snapshot == nil then return nil, damage.settings.hitPoints end
    return damage.total(snapshot), damage.settings.hitPoints
end

function W.speed(car)
    local ok, speed = pcall(car.getCurrentSpeedKmHour, car)
    if ok and tonumber(speed) ~= nil then return math.abs(speed) end
    return 0
end

function W.players()
    local out = {}
    if type(getOnlinePlayers) == "function" then
        local list = getOnlinePlayers()
        for index = 0, (list ~= nil and list:size() or 0) - 1 do out[#out + 1] = list:get(index) end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        local p = getSpecificPlayer(0)
        if p ~= nil then out[1] = p end
    end
    return out
end

function W.shooter(x, y)
    local best
    for _, player in ipairs(W.players()) do
        if player:isDead() ~= true then
            local gap = C6.dist(x, y, player:getX(), player:getY())
            if gap <= C6.data.react.shooterTiles and (best == nil or gap < best.dist) then
                best = { x = player:getX(), y = player:getY(), z = player:getZ(), dist = gap, player = player }
            end
        end
    end
    return best
end

function W.spotWorld(s)
    local Route = ProjectALife.DrivingRoute
    local scene = Route.scene(s.vehicle, s.tuning)
    local road = ProjectALife.Road
    local world = {}
    function world.free(x, y)
        for dx = -1, 1 do
            for dy = -1, 1 do
                local tile = Route.square(scene, x + dx, y + dy)
                if tile.sq == nil or tile.reason ~= nil or tile.roadside ~= nil then return false end
            end
        end
        return true
    end
    function world.paved(x, y)
        local tile = Route.square(scene, x, y)
        if tile.sq == nil or road == nil then return false end
        return road.isRoadSquare(tile.sq) == true or road.isPavedSurface(tile.sq) == true
    end
    function world.walls(x, y)
        local count = 0
        for dx = -3, 3 do
            for dy = -3, 3 do
                local tile = Route.square(scene, x + dx, y + dy)
                if tile.reason == "solid obstacle" then count = count + 1 end
            end
        end
        return count
    end
    function world.hidden(sx, sy, x, y)
        local sight = ProjectALife.Sight
        if sight == nil or type(sight.between) ~= "function" or type(sight.hides) ~= "function" then return false end
        local answer = sight.between(sx, sy, 0, x, y, 0)
        return answer ~= nil and sight.hides(answer) == true
    end
    return world
end

function W.spot(s, f)
    return C6.parkSpot(f, W.spotWorld(s))
end

function W.hostile(crew, player)
    local careful = ProjectALife.ModuleCareful
    local action = ProjectALife.CarActionServer
    if careful == nil or type(careful.onHitByPlayer) ~= "function" or action == nil then return 0 end
    local marked = 0
    for _, spec in ipairs(crew) do
        local shell = action.shellFor(spec.uid, spec.generation)
        if shell ~= nil and careful.onHitByPlayer(player, shell, nil) == true then marked = marked + 1 end
    end
    return marked
end

function W.flee(crew, point)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return 0 end
    local set = 0
    for _, spec in ipairs(crew) do
        local actor = registry.read(spec.uid)
        if actor ~= nil and actor.lifecycle ~= "dead" then
            registry.updateTransient(actor.uid, actor.revision, function(record)
                record.memory.arrivalObjective = { x = point.x, y = point.y, z = 0, untilMs = W.now() + 300000 }
            end)
            set = set + 1
        end
    end
    return set
end

function W.canResume()
    return false
end

function W.actionCar(id)
    local action = ProjectALife.CarActionServer
    return action ~= nil and type(action.records) == "table" and action.records[id] ~= nil
end

function W.dismount(s, now)
    local blockade = ProjectALife.DrivingBlockade
    if blockade == nil or type(blockade.dismount) ~= "function" then return false end
    return blockade.dismount(s, "shot", "cars6", now) == true
end

function S.eligible(id, s)
    if type(s) ~= "table" or s.vehicle == nil or s.pursuit ~= nil or s.carAction == true then return false end
    if s.systemArrival ~= true then
        local journey = ProjectALife.Cars2Server
        if journey == nil or type(journey.flags) ~= "table" or journey.flags[id] == nil then return false end
    end
    return S.use("actionCar", id) ~= true
end

function S.crewFacts(id)
    local crew = S.use("crew", id) or {}
    local alive, top = 0, 0
    for _, spec in ipairs(crew) do
        if S.use("alive", spec.uid) ~= false then alive = alive + 1 end
        local level = S.use("suppression", spec.uid) or 0
        if level > top then top = level end
    end
    return crew, alive, #crew, top
end

function S.facts(id, s, row, now)
    local car = s.vehicle
    local crew, alive, total, top = S.crewFacts(id)
    local x, y = car:getX(), car:getY()
    local damage, hitPoints = S.use("damageTotal", car)
    local lost = 0
    if damage ~= nil then
        if row.damage ~= nil then lost = row.damage - damage end
        row.damage = damage
    end
    local shooter = S.use("shooter", x, y)
    local f = { crew = crew, crewAlive = alive, crewTotal = total, suppression = top, suppressionRose = top > (row.lastSupp or 0) + 1,
        damageHit = lost >= (hitPoints or 4), speedKmh = S.use("speed", car) or 0, shooter = shooter,
        shooterTiles = shooter ~= nil and shooter.dist or nil, x = x, y = y, heading = tonumber(s.heading) or 0 }
    f.hit, f.miss = C6.shotSignal(f, row.lastSpeed)
    f.atSpot = row.spot ~= nil and C6.dist(x, y, row.spot.x, row.spot.y) <= C6.data.park.spotMin
    f.canResume = S.use("canResume", id, s) == true
    row.lastSupp, row.lastSpeed = top, f.speedKmh
    return f
end

function S.begin(id, s, row, f, now)
    local react = C6.data.react
    if not S.use("dismount", s, now) then return false end
    S.metrics.dismounts = S.metrics.dismounts + 1
    local spot = S.use("spot", s, f)
    if spot ~= nil then
        row.spot = spot
        s.route, s.waypoint = { { x = spot.x, y = spot.y, kind = "dismount" } }, 1
        S.metrics.spotRoutes = S.metrics.spotRoutes + 1
    end
    s.cruiseSpeed = math.min(tonumber(s.cruiseSpeed) or 99, react.slowKmh / 3.6)
    if f.shooter ~= nil and f.shooter.player ~= nil then
        S.metrics.hostileMarked = S.metrics.hostileMarked + (S.use("hostile", f.crew, f.shooter.player) or 0)
    end
    S.log("car " .. tostring(id) .. " shot at: park " .. (spot ~= nil and (math.floor(spot.x) .. "," .. math.floor(spot.y)) or "in place")
        .. " crew=" .. f.crewAlive .. "/" .. f.crewTotal .. " supp=" .. math.floor(f.suppression) .. " hit=" .. tostring(f.hit))
    return true
end

function S.settle(id, s, row, event, f, now)
    if event == "shot" then
        S.begin(id, s, row, f, now)
    elseif row.state == "parked" then
        C6.count("fights")
        if event ~= "at_spot" and type(s.route) == "table" then
            s.route, s.waypoint = { { x = f.x, y = f.y, kind = "dismount" } }, 1
        end
        S.log("car " .. tostring(id) .. " parked (" .. event .. "), crew out, engaging")
    elseif row.state == "flee" then
        local away = f.shooter ~= nil and { x = f.x + (f.x - f.shooter.x), y = f.y + (f.y - f.shooter.y) } or { x = f.x + 40, y = f.y }
        local span = math.max(1, C6.dist(f.x, f.y, away.x, away.y))
        local point = { x = f.x + (away.x - f.x) / span * C6.data.react.fleeTiles, y = f.y + (away.y - f.y) / span * C6.data.react.fleeTiles }
        S.metrics.fleeSet = S.metrics.fleeSet + (S.use("flee", f.crew, point) or 0)
        S.log("car " .. tostring(id) .. " crew thin, survivors flee")
    else
        S.log("car " .. tostring(id) .. " reaction ends: " .. tostring(event))
    end
end

function S.watch(id, s, now)
    local row = C6.reactRow(S.rows[id], now)
    S.rows[id] = row
    if row.state == "travel" and (s.bail ~= nil or s.braking or s.exitAt or s.phase ~= "driving") then
        row.damage = nil
        return
    end
    if row.state == "done" or row.state == "flee" or row.state == "dead" then return end
    S.metrics.watched = S.metrics.watched + 1
    local f = S.facts(id, s, row, now)
    local state, event = C6.reactStep(row, f, now)
    if event ~= nil then S.settle(id, s, row, event, f, now) end
    return state
end

function S.scan(now)
    S.metrics.scans = S.metrics.scans + 1
    local sessions = S.use("sessions")
    if sessions == nil then return end
    local rotate = S.coreOn("core_cars6_scan_rotate")
    local budget = C6.data.react.perTick
    local ids = S.idsBuf
    if ids == nil then
        ids = {}
        S.idsBuf = ids
    end
    for index = #ids, 1, -1 do ids[index] = nil end
    for id, s in pairs(sessions) do
        if S.eligible(id, s) then
            if rotate then
                ids[#ids + 1] = id
            else
                if budget <= 0 then break end
                budget = budget - 1
                S.watch(id, s, now)
            end
        else
            S.metrics.skipped = S.metrics.skipped + 1
        end
    end
    local count = #ids
    if rotate and count > 0 then
        table.sort(ids, S.idLess)
        local take = math.min(count, C6.data.react.perTick)
        local start = (S.scanStart or 0) % count
        for k = 1, take do
            local id = ids[(start + k - 1) % count + 1]
            if sessions[id] ~= nil then S.watch(id, sessions[id], now) end
        end
        S.scanStart = (start + take) % count
    end
    for id, row in pairs(S.rows) do
        if sessions[id] == nil then
            if row.state == "reacting" then
                C6.count("parked")
                C6.count("fights")
                S.log("car " .. tostring(id) .. " session closed at its park spot, crew out, engaging")
            end
            S.rows[id] = nil
        end
    end
end

function W.director()
    return ProjectALife.EncounterDirector
end

function W.encounters()
    return ProjectALife.Encounters
end

function W.travelerCount(px, py)
    local active, near = 0, 0
    local range = C6.data.traffic.nearTiles
    local ledger = ProjectALife.SquadLedger
    local seen = {}
    if ledger ~= nil and type(ledger.ids) == "function" then
        for _, qid in ipairs(ledger.ids()) do
            local q = ledger.peek(qid)
            local j = q ~= nil and q.cars2 or nil
            if type(j) == "table" and (j.state == "drive" or j.state == "fuel_out" or j.state == "find_fuel" or j.state == "board") then
                active = active + 1
                if q.vehicle ~= nil and q.vehicle.id ~= nil then seen[q.vehicle.id] = true end
                if px ~= nil and C6.dist(px, py, tonumber(q.x) or 1e9, tonumber(q.y) or 1e9) <= range then near = near + 1 end
            end
        end
    end
    local sessions = S.use("sessions")
    local journey = ProjectALife.Cars2Server
    if sessions ~= nil and journey ~= nil and type(journey.flags) == "table" then
        for id, s in pairs(sessions) do
            local arrivals = ProjectALife.VehicleArrivals
            local failed = arrivals ~= nil and type(arrivals.authorityFailed) == "function" and arrivals.authorityFailed(id)
            if journey.flags[id] ~= nil and seen[id] ~= true and not failed and type(s) == "table" and s.vehicle ~= nil then
                active = active + 1
                if px ~= nil and C6.dist(px, py, s.vehicle:getX(), s.vehicle:getY()) <= range then near = near + 1 end
            end
        end
    end
    return active, near
end

function S.rollPrepOn(director)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf_cars6_roll_prep") ~= true then return false end
    if director.enabled ~= true or type(director.encounterOn) ~= "function" or director.encounterOn() ~= true then return false end
    return type(director.prepStart) == "function" and type(director.busy) == "function" and not director.busy()
end

function W.rollTraffic(role, hours, nowMs)
    local director, encounters = S.use("director"), S.use("encounters")
    if director == nil or encounters == nil or type(director.rollOnce) ~= "function" then return nil, "unavailable" end
    local player = director.anyPlayer()
    if player == nil then return nil, "no_players" end
    local rules = ProjectALife.FactionSpawnRules
    local before = director.metrics ~= nil and director.metrics.accepted or 0
    local keep = encounters.onlyId
    director.lastRoll = { hours = hours }
    director.metrics.rolls = (director.metrics.rolls or 0) + 1
    if S.rollPrepOn(director) then
        local ok, err = pcall(director.prepStart, nowMs, hours, player, { onlyId = role, traffic = true })
        if not ok then return nil, "error:" .. tostring(err) end
        return { before = before, role = role, prep = true }
    end
    if rules ~= nil and type(director.professionOf) == "function" then rules.professionContext = director.professionOf(player) end
    encounters.onlyId, director.trafficRoll = role, true
    local ok, placed = pcall(director.rollOnce, nowMs, hours, player, director.placeBudgetMs)
    encounters.onlyId, director.trafficRoll = keep, nil
    if rules ~= nil then rules.professionContext = nil end
    if not ok then return nil, "error:" .. tostring(placed) end
    return { before = before, role = role }
end

function W.rollOutcome(handle)
    local director = S.use("director")
    if director == nil then return "unavailable", false end
    if director.rollPending ~= nil or handle.prep == true and type(director.prep) == "table" and director.prep.traffic == true then
        return nil, true
    end
    local accepted = director.metrics ~= nil and director.metrics.accepted or 0
    local outcome = tostring(director.lastOutcome)
    if accepted > handle.before and string.sub(outcome, 1, 8) ~= "spawned:" then outcome = "spawned:" .. tostring(handle.role) end
    return outcome, false
end

function S.settleRoll(now, hours)
    local roll = S.roll
    if roll == nil then return end
    local outcome, pending = S.use("rollOutcome", roll.handle)
    if pending == true then
        if now - roll.at > 120000 then S.roll = nil end
        return
    end
    S.roll = nil
    S.lastTraffic = tostring(roll.role) .. " -> " .. tostring(outcome)
    local ok = C6.trafficNote(S.traffic, outcome, hours, now)
    S.log("traffic roll " .. tostring(roll.role) .. " -> " .. tostring(outcome) .. (ok and "" or " (retry later)"))
end

function S.trafficTick(now)
    if not C6.on("cars6_traffic") then return end
    local hours = S.use("hours") or 0
    S.traffic = C6.trafficRow(S.traffic)
    if S.roll ~= nil then
        S.settleRoll(now, hours)
        return
    end
    if now < (S.traffic.nextCheckMs or 0) then return end
    local director = S.use("director")
    local player = director ~= nil and director.enabled == true and type(director.anyPlayer) == "function" and director.anyPlayer() or nil
    local px, py
    if player ~= nil then px, py = player:getX(), player:getY() end
    local active, near = S.use("travelerCount", px, py)
    local f = { players = player ~= nil and 1 or 0, hours = hours, busy = director ~= nil and director.rollPending ~= nil,
        active = active or 0, near = near or 0, unit = S.use("unit") }
    local decision, role = C6.trafficDecide(S.traffic, f, now)
    if decision ~= "roll" or role == nil then return end
    local handle, why = S.use("rollTraffic", role, hours, now)
    if handle == nil then
        S.lastTraffic = tostring(role) .. " -> " .. tostring(why)
        C6.trafficNote(S.traffic, tostring(why), hours, now)
        return
    end
    S.roll = { handle = handle, role = role, at = now }
    S.settleRoll(now, hours)
end

function W.car(id)
    if type(getVehicleById) ~= "function" then return nil end
    return getVehicleById(id)
end

function W.flagIds()
    local journey = ProjectALife.Cars2Server
    local out = {}
    if journey ~= nil and type(journey.flags) == "table" then
        for id in pairs(journey.flags) do out[#out + 1] = id end
    end
    return out
end

function W.flag(id)
    local journey = ProjectALife.Cars2Server
    return journey ~= nil and type(journey.flags) == "table" and journey.flags[id] or nil
end

function W.condition(car)
    local health = ProjectALife.CarHullHealth
    local value = health and health.percentage and health.percentage(car)
    if value ~= nil then return value end
    local total, count = 0, 0
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        if part:getInventoryItem() ~= nil then
            total = total + part:getCondition()
            count = count + 1
        end
    end
    return count > 0 and total / count or 100
end

function W.fuelPct(car)
    return car:getRemainingFuelPercentage()
end

function W.fuelState(id)
    local c4 = ProjectALife.Cars4Server
    local st = c4 ~= nil and type(c4.fuel) == "table" and c4.fuel[id] or nil
    local m = ProjectALife.Cars4 ~= nil and ProjectALife.Cars4.metrics or {}
    return st ~= nil and st.phase or nil, st ~= nil and st.mode or nil, m.refuels or 0, m.finds or 0, m.boards or 0
end

function W.handedOff(id)
    local offline = ProjectALife.CarOffline
    return offline ~= nil and type(offline.byVehicle) == "function" and offline.byVehicle(id) ~= nil
end

function W.outcome()
    local director = S.use("director")
    return director ~= nil and director.lastOutcome or nil
end

function W.say(player, text)
    if player ~= nil and type(player.Say) == "function" then player:Say(text) end
end

function S.selfTestEmit(rows, now)
    local t = S.selftest
    for _, row in ipairs(rows) do
        local line = C6.selftestLine(row)
        print(line)
        local dump = ProjectALife.CarDump
        if dump ~= nil and type(dump.write) == "function" then pcall(dump.write, "[" .. tostring(now) .. "] " .. line, now) end
        S.use("say", t.player, "A-Life car test " .. (row.ok and "PASS " or "FAIL ") .. row.step .. ": " .. tostring(row.reason))
    end
end

function S.selfTestBegin(player)
    if not C6.on("cars6_selftest") then return false end
    local known = {}
    for _, id in ipairs(S.use("flagIds") or {}) do known[id] = true end
    S.selftest = { run = C6.selftestNew(S.use("now") or 0), known = known, player = player, top = 0 }
    print("[ALIFE-CARS-SELFTEST] start: traveler car with crew near the player, healthy_state, goal_drive, arrive")
    S.use("say", player, "A-Life car test started")
    return true
end

function S.selfTestAbort(why)
    local t = S.selftest
    if t == nil then return false end
    local now = S.use("now") or 0
    local rows = {}
    for _, step in ipairs(C6.data.selftest.steps) do
        rows[#rows + 1] = { step = step.id, ok = false, reason = step.id == "spawn" and ("spawn refused: " .. tostring(why)) or "not reached, spawn failed" }
    end
    t.run.results = rows
    S.selfTestEmit(rows, now)
    print(C6.selftestSummary(t.run))
    S.selftest = nil
    return true
end

function S.selfTestFacts(t, now)
    local f = { outcome = S.use("outcome") }
    if t.carId == nil then
        for _, id in ipairs(S.use("flagIds") or {}) do
            if t.known[id] ~= true and S.use("car", id) ~= nil then t.carId = id break end
        end
    end
    local car = t.carId ~= nil and S.use("car", t.carId) or nil
    local flag = t.carId ~= nil and S.use("flag", t.carId) or nil
    local dest = flag ~= nil and type(flag.dest) == "table" and flag.dest or nil
    f.handedOff = t.carId ~= nil and S.use("handedOff", t.carId) == true
    f.carId = t.carId
    if dest ~= nil then f.destName = dest.name end
    if car ~= nil then
        local x, y = car:getX(), car:getY()
        t.startX, t.startY = t.startX or x, t.startY or y
        t.lastX, t.lastY = x, y
        f.carFound = true
        f.x, f.y = x, y
        f.fuelPct = S.use("fuelPct", car)
        f.condition = S.use("condition", car)
        local engine = car:getPartById("Engine")
        f.engineCondition = engine ~= nil and engine:getCondition() or 0
        f.engineQuality, f.batteryCharge = car:getEngineQuality(), car:getBatteryCharge()
        f.speedKmh = S.use("speed", car) or 0
        if f.speedKmh > t.top then t.top = f.speedKmh end
        local player = S.use("shooter", x, y)
        f.playerGap = player ~= nil and math.floor(player.dist) or nil
    else
        f.carFound = t.startX ~= nil
        f.x, f.y = t.lastX, t.lastY
        f.fuelPct, f.condition, f.speedKmh = t.fuelPct or 0, t.condition or 100, 0
    end
    if f.fuelPct ~= nil then t.fuelPct = f.fuelPct end
    if f.condition ~= nil then t.condition = f.condition end
    f.top = t.top
    f.moved = t.startX ~= nil and f.x ~= nil and C6.dist(f.x, f.y, t.startX, t.startY) or 0
    if dest ~= nil and f.x ~= nil then f.destTiles = C6.dist(f.x, f.y, dest.x, dest.y) end
    if t.carId ~= nil then
        f.fuelPhase, f.fuelMode, f.refuels, f.finds, f.boards = S.use("fuelState", t.carId)
    end
    return f
end

function S.selfTestTick(now)
    local t = S.selftest
    if t == nil then return end
    local f = S.selfTestFacts(t, now)
    local rows = C6.selftestStep(t.run, f, now)
    if #rows > 0 then S.selfTestEmit(rows, now) end
    if t.run.done then
        print(C6.selftestSummary(t.run))
        S.use("say", t.player, "A-Life car test " .. string.sub(C6.selftestSummary(t.run), 23))
        S.selftest = nil
    end
end

function S.arrive(x, y, why)
    local plan = C6.arrivalPlan({ zombiesNear = 0 })
    if plan == nil then return false end
    for _, step in ipairs(plan) do
        if step.id == "noise" then
            if S.use("squareLoaded", x, y) ~= true then return false end
            S.use("noise", x, y, step.radius, step.volume)
            C6.count("arrivalNoise")
            S.log("arrival at " .. math.floor(x) .. "," .. math.floor(y) .. " (" .. tostring(why) .. "): engine noise, then clear, settle, rest")
            return true
        end
    end
    return false
end

function W.squareLoaded(x, y)
    return type(getCell) == "function" and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil
end

function W.noise(x, y, radius, volume)
    if type(addSound) ~= "function" then return false end
    addSound(nil, math.floor(x), math.floor(y), 0, radius, volume)
    return true
end

function S.report(now)
    if now < S.nextReportMs then return end
    S.nextReportMs = now + S.reportMs
    local journey = ProjectALife.Cars2Server
    if journey ~= nil and type(journey.metrics) == "table" then
        C6.metrics.trafficDespawned = (journey.metrics.carsRemoved or 0) + (journey.metrics.cleaned or 0)
    end
    local line = C6.qaLine()
    if line == S.lastReport then return end
    S.lastReport = line
    S.log(line)
    local dump = ProjectALife.CarDump
    if dump ~= nil and type(dump.write) == "function" then pcall(dump.write, "[" .. tostring(now) .. "] CARS6 " .. line, now) end
end

function S.tick(now)
    now = now or S.use("now") or 0
    if now < S.nextGateMs then return 0 end
    S.nextGateMs = now + S.gateMs
    if C6.on("cars6_react_fire") and now >= S.nextScanMs then
        S.nextScanMs = now + C6.data.react.scanMs
        S.scan(now)
    end
    S.trafficTick(now)
    if S.selftest ~= nil then S.selfTestTick(now) end
    S.report(now)
    return 1
end

return S
