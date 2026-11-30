ProjectALife = ProjectALife or {}
if ProjectALife.Cars6 then return ProjectALife.Cars6 end

local C6 = {
    data = {
        ram = { passMs = 2500, scanMs = 400, range = 18, coneDot = 0.7, maxAhead = 8, backoffAhead = 12, minHealth = 30, holdAvoidMs = 6000,
            stuckKmh = 2.5, stuckMs = 3000, contactTiles = 3.5, endTiles = 20, hitKmh = 10, hitTiles = 2.5 },
        goal = { refillAt = 1, refillPoints = 2, minGapTiles = 20, arriveTiles = 40, retryMs = 5000, backDot = -0.3, spacing = 2, honkTiles = 16 },
        react = { enterScore = 1.5, hitWeight = 2, missWeight = 1, halfLifeMs = 6000, aware = 25, shooterTiles = 70, threatTiles = 45,
            crashDropKmh = 12, scanMs = 500, parkMaxMs = 12000, parkMinMs = 1500, parkKmh = 3, slowKmh = 40, fightMs = 90000, calmMs = 25000,
            fleeBelow = 1, cooldownMs = 90000, maxPerCar = 2, perTick = 6, fleeTiles = 45 },
        park = { distances = { 12, 18, 24, 30 }, laterals = { 0, 5, 8 }, offRoad = 3, building = 2, buildingCap = 2, hidden = 2, distCost = 0.05,
            awayGain = 0.05, spotMin = 8 },
        traffic = { checkMs = 20000, retryMs = 20000, retryMaxSteps = 6, intervalHours = 1, perDay = 10, maxActive = 6, maxNear = 2, nearTiles = 250,
            graceHours = 0.5, roles = { { id = "traveler", weight = 10, minDay = 0 }, { id = "pull_up", weight = 0, minDay = 4 },
                { id = "drive_by", weight = 0, minDay = 8 } } },
        measured = { source = "recorded driving_zombies, 8 sessions, 5108 s, 5 players, 494 close approaches", approachTiles = 9, clearMs = 2000,
            hold = 0.66, slowed = 0.22, hard = 0.12, slowedFactor = 0.75, hardFactor = 0.5, hardAhead = 4, ploughShare = 0.16,
            steerZombies = 0.36, steerFree = 0.2, stopNearZombie = 0.31, stopThenLeave = 0.45 },
        style = { committedShare = 0.5, salt = 31 },
        design = { note = "where a crew parks when shot at has no measured data: park spot numbers are a design guess" },
        arrival = { noiseRadius = 45, noiseVolume = 45, zombiesWanted = 3, clearMs = 60000, settleDelayMs = 20000, restMs = 600000 },
        trip = { prepMinutes = 90, preferenceShare = 0.25 },
        selftest = { lowFuelPct = 20, lowCondition = 60, goalTiles = 25, goalKmh = 15, refuelGain = 5, resumeKmh = 10, resumeTiles = 15,
            arriveTiles = 40, goneMs = 20000, totalMs = 900000, steps = { { id = "spawn", ms = 45000 }, { id = "healthy_state", ms = 5000 },
                { id = "goal_drive", ms = 120000 }, { id = "arrive", ms = 300000 } } },
        stops = { { kind = "goal", find = "Destination reached" }, { kind = "stuck", find = "No progress" }, { kind = "stuck", find = "Escape blocked" },
            { kind = "stuck", find = "Speed guard" }, { kind = "obstacle", find = "obstacle" }, { kind = "obstacle", find = "blocked" },
            { kind = "obstacle", find = "No driveable" }, { kind = "obstacle", find = "terrain" }, { kind = "shot", find = "shot" } },
    },
    metrics = { ramStarts = 0, ramHolds = 0, ramPasses = 0, ramStuck = 0, ramTicks = 0, refills = 0, refillPoints = 0, refillRefused = 0,
        goalReached = 0, goalChanged = 0, stopGoal = 0, stopObstacle = 0, stopShot = 0, stopStuck = 0, stopOther = 0,
        shots = 0, hits = 0, misses = 0, reactions = 0, parked = 0, spotFound = 0, spotNone = 0, fights = 0, resumes = 0, flees = 0, dead = 0, done = 0,
        trafficRolls = 0, trafficSpawned = 0, trafficRefused = 0, trafficCapped = 0, trafficDespawned = 0, recoverRoadFirst = 0, recoverLabelled = 0,
        escapeDismount = 0, zEvents = 0, zHold = 0, zSlowed = 0, zHard = 0, zHardKept = 0, styleCommitted = 0, styleCautious = 0, stopZombie = 0 },
    refusedBy = {},
    cappedBy = {},
}
ProjectALife.Cars6 = C6

function C6.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C6.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function C6.count(name, amount)
    local m = C6.metrics
    m[name] = (m[name] or 0) + (amount or 1)
end

function C6.reset()
    for name in pairs(C6.metrics) do C6.metrics[name] = 0 end
    C6.refusedBy, C6.cappedBy = {}, {}
end

function C6.dist(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function C6.stopKind(reason)
    if type(reason) ~= "string" or reason == "" then return "other" end
    for _, rule in ipairs(C6.data.stops) do
        if string.find(reason, rule.find, 1, true) ~= nil then return rule.kind end
    end
    return "other"
end

function C6.noteStop(reason, bail)
    local kind = C6.stopKind(reason)
    if type(bail) == "table" then
        if bail.kind == "cars6" then kind = "shot"
        elseif bail.kind == "blockade" then kind = "obstacle"
        elseif bail.kind == "escape" then kind = "stuck" end
    end
    local key = "stop" .. string.upper(string.sub(kind, 1, 1)) .. string.sub(kind, 2)
    C6.count(key)
    if kind == "goal" then C6.count("goalReached") end
    return kind
end

function C6.ramRow(row)
    if type(row) ~= "table" then row = {} end
    row.state = row.state or "avoid"
    return row
end

function C6.ramDecide(row, f, now)
    local r = C6.data.ram
    row = C6.ramRow(row)
    if not C6.on("cars6_ramming") then
        row.state = "avoid"
        return "avoid", "row_off"
    end
    if f.reacting == true then
        row.state = "avoid"
        return "avoid", "reacting"
    end
    if f.style == "cautious" then
        row.state = "avoid"
        return "avoid", "cautious"
    end
    if f.health ~= nil and f.health < r.minHealth then
        row.state = "avoid"
        return "avoid", "damaged"
    end
    if f.goalTiles ~= nil and f.goalTiles < r.endTiles then
        row.state = "avoid"
        return "avoid", "arriving"
    end
    if row.holdUntil ~= nil and now < row.holdUntil then return "avoid", "hold" end
    local ahead = C6.num(f.ahead, 0)
    if row.state == "ram" then
        if ahead > r.backoffAhead then
            row.state, row.holdUntil = "avoid", now + r.holdAvoidMs
            C6.count("ramHolds")
            return "avoid", "horde"
        end
        local near = f.nearest ~= nil and f.nearest <= r.contactTiles
        if near and C6.num(f.speedKmh, 0) < r.stuckKmh then
            row.stuckSince = row.stuckSince or now
            if now - row.stuckSince >= r.stuckMs then
                row.state, row.holdUntil, row.stuckSince = "avoid", now + r.holdAvoidMs, nil
                C6.count("ramStuck")
                return "avoid", "stuck"
            end
        else
            row.stuckSince = nil
        end
        return "ram", "clear"
    end
    if ahead <= r.maxAhead then
        row.state = "ram"
        C6.count("ramStarts")
        return "ram", "enter"
    end
    return "avoid", "horde"
end

function C6.unitOf(id, salt)
    local h = (C6.num(id, 0) * 7919 + C6.num(salt, 0) * 104729) % 1000003
    h = (h * h + 12345) % 1000003
    h = (h * 31 + 17) % 1000003
    return (h % 1000) / 1000
end

function C6.crewStyle(id)
    local st = C6.data.style
    if C6.unitOf(id, st.salt) < st.committedShare then return "committed" end
    return "cautious"
end

function C6.zombieOutcome(id, seq, f)
    local m = C6.data.measured
    local u = C6.unitOf(C6.num(id, 0) * 131 + C6.num(seq, 0), 7)
    if u < m.hold then return "hold" end
    if u < m.hold + m.slowed then return "slowed" end
    local r = C6.data.ram
    local reason = C6.num(f.ahead, 0) >= m.hardAhead or (f.health ~= nil and f.health < r.minHealth)
        or (f.goalTiles ~= nil and f.goalTiles < r.endTiles)
    if reason then return "hard" end
    return "slowed"
end

function C6.zombieStep(row, f, now)
    local m = C6.data.measured
    row.zseq = row.zseq or 0
    local close = f.nearest ~= nil and f.nearest <= m.approachTiles
    if close then
        row.zlast = now
        if row.zout == nil then
            row.zseq = row.zseq + 1
            row.zout = C6.zombieOutcome(f.id, row.zseq, f)
            C6.count("zEvents")
            C6.count(row.zout == "hold" and "zHold" or row.zout == "slowed" and "zSlowed" or "zHard")
        end
    elseif row.zout ~= nil and now - (row.zlast or 0) >= m.clearMs then
        row.zout = nil
    end
    return row.zout
end

function C6.zombieCap(outcome, cruise)
    local m = C6.data.measured
    if outcome == "slowed" then return cruise * m.slowedFactor end
    if outcome == "hard" then return cruise * m.hardFactor end
    return nil
end

function C6.zombieHold(s, obstacle)
    if type(s) ~= "table" or s.cars6Hold ~= true or type(obstacle) ~= "table" or obstacle.reason ~= "zombie" then return false end
    return C6.on("cars6_ramming")
end

function C6.ramTouch(f)
    local r = C6.data.ram
    if f.nearest ~= nil and f.nearest <= r.hitTiles and C6.num(f.speedKmh, 0) >= r.hitKmh then
        C6.count("ramPasses")
        return true
    end
    return false
end

function C6.npcCar(s)
    if type(s) ~= "table" or not C6.on("cars6_recover") then return false end
    local row = s.cars6
    return type(row) == "table" and row.eligible == true
end

function C6.escapeBlocked(s, now)
    if not C6.npcCar(s) or s.bail ~= nil then return false end
    local blockade = ProjectALife.DrivingBlockade
    if blockade == nil or type(blockade.dismount) ~= "function" then return false end
    if blockade.dismount(s, "escape_blocked", "escape", now) ~= true then return false end
    C6.count("escapeDismount")
    return true
end

function C6.stageOf(s)
    local n = type(s.navigation) == "table" and s.navigation or {}
    local reason = tostring(s.stopReason or "")
    if s.escapeBlocked or string.find(reason, "Escape blocked", 1, true) ~= nil then return "escape_blocked" end
    if s.escapeReplan or s.escapeActive then return "escape" .. tostring(s.escapeReplans or 0) end
    if n.reverse then return "reverse" .. tostring(n.reverseCount or 0) end
    if n.recoveryStop then return "recovery_stop" end
    if n.noReverseSpace then return "no_reverse_space" end
    if type(s.blockade) == "table" and s.blockade.active then return "blockade" end
    if n.search ~= nil and n.path == nil then return "searching" end
    return "-"
end

function C6.taskOf(s, id)
    if type(s.bail) == "table" then return "bail:" .. tostring(s.bail.kind) .. ":" .. tostring(s.bail.why) end
    if s.carAction then return "car_action" end
    if s.pursuit ~= nil then return "pursuit" end
    local c4 = ProjectALife.Cars4Server
    local fuel = c4 ~= nil and type(c4.fuel) == "table" and c4.fuel[id] or nil
    if type(fuel) == "table" then return "fuel:" .. tostring(fuel.phase) end
    if s.exitAt or s.exitRequested then return "exit" end
    if s.parkPending or s.drivePending then return "park" end
    if s.systemArrival then return "arrival" end
    local journey = ProjectALife.Cars2Server
    if journey ~= nil and type(journey.flags) == "table" and journey.flags[id] ~= nil then return "traveler" end
    return "-"
end

function C6.holdKind(s, stage, task)
    local reason = tostring(s.stopReason or "")
    local n = type(s.navigation) == "table" and s.navigation or {}
    if s.terrainWaiting then return "deliberate:terrain" end
    if string.sub(task, 1, 4) == "bail" or string.sub(task, 1, 4) == "fuel" or task == "exit" or task == "park" then return "deliberate:" .. task end
    if string.find(reason, "Destination reached", 1, true) ~= nil then return "deliberate:arrived" end
    if stage == "escape_blocked" or stage == "no_reverse_space" or stage == "blockade" then return "failed:" .. stage end
    if string.find(reason, "No progress", 1, true) ~= nil or string.find(reason, "stalled", 1, true) ~= nil then return "failed:no_progress" end
    if string.find(tostring(s.navigationStatus or ""), "No driveable route", 1, true) ~= nil then return "failed:no_route" end
    if n.deadEndPath ~= nil then return "failed:dead_end" end
    return "-"
end

function C6.dumpFacts(s, car)
    if type(s) ~= "table" then return nil end
    local id = car ~= nil and car.getId ~= nil and car:getId() or nil
    local goal = ProjectALife.Cars6Drive ~= nil and type(ProjectALife.Cars6Drive.destOf) == "function" and s.vehicle ~= nil
        and ProjectALife.Cars6Drive.destOf(s) or nil
    local last = type(s.route) == "table" and s.route[#s.route] or nil
    local dest = "-"
    if goal ~= nil then dest = "goal:" .. math.floor(goal.x) .. "," .. math.floor(goal.y)
    elseif last ~= nil then dest = "route:" .. math.floor(C6.num(last.x, 0)) .. "," .. math.floor(C6.num(last.y, 0)) end
    local stage = C6.stageOf(s)
    local task = C6.taskOf(s, id)
    return { dest = dest, stage = stage, task = task, hold = C6.holdKind(s, stage, task) }
end

function C6.recoverSearch(search)
    if type(search) ~= "table" or not C6.on("cars6_recover") then return false end
    if search.roadOnly == true then
        C6.count("recoverRoadFirst")
        return true
    end
    search.fallbackWhy = search.fallbackWhy or "recovery replan, the car started off the road"
    C6.count("recoverLabelled")
    return false
end

function C6.honkPeople(s)
    if type(s) ~= "table" or not C6.on("cars6_goal") then return 0 end
    local o = s.obstacle
    if type(o) ~= "table" or (o.reason ~= "player" and o.reason ~= "A-Life NPC") then return 0 end
    if C6.num(o.distance, 1e9) > C6.data.goal.honkTiles then return 0 end
    return 1
end

function C6.refillPoints(f)
    local g = C6.data.goal
    if type(f) ~= "table" or type(f.dest) ~= "table" then return nil, "no_goal" end
    local gap = C6.dist(f.x, f.y, f.dest.x, f.dest.y)
    if gap < g.arriveTiles then return nil, "arriving" end
    if C6.num(f.left, 0) > g.refillAt then return nil, "enough" end
    local chain = type(f.chain) == "table" and f.chain or {}
    local hx, hy = math.cos(C6.num(f.heading, 0)), math.sin(C6.num(f.heading, 0))
    local out = {}
    local lastX, lastY = f.x, f.y
    for _, p in ipairs(chain) do
        if #out >= g.refillPoints then break end
        local dx, dy = p.x - f.x, p.y - f.y
        local span = math.sqrt(dx * dx + dy * dy)
        local ahead = span > 0.001 and (dx * hx + dy * hy) / span or 1
        if (#out > 0 or (span >= g.minGapTiles and ahead >= g.backDot)) and C6.dist(lastX, lastY, p.x, p.y) >= g.spacing then
            out[#out + 1] = { x = p.x, y = p.y }
            lastX, lastY = p.x, p.y
        end
    end
    if #out == 0 and #chain == 0 and gap >= g.minGapTiles then
        out[1] = { x = f.dest.x, y = f.dest.y }
    end
    if #out == 0 then return nil, "no_chain" end
    return out, "refill"
end

function C6.reactRow(row, now)
    if type(row) ~= "table" then row = {} end
    row.state = row.state or "travel"
    row.score = row.score or 0
    row.scoreAt = row.scoreAt or now or 0
    row.reactions = row.reactions or 0
    row.cooldownUntil = row.cooldownUntil or 0
    return row
end

function C6.decay(row, now)
    local half = C6.data.react.halfLifeMs
    local gap = math.max(0, now - row.scoreAt)
    row.score = row.score * (0.5 ^ (gap / half))
    row.scoreAt = now
end

function C6.shotSignal(f, speedBefore)
    local r = C6.data.react
    local miss = C6.num(f.suppression, 0) >= r.aware and f.suppressionRose == true
    local hit = false
    if f.damageHit == true then
        local drop = C6.num(speedBefore, 0) - C6.num(f.speedKmh, 0)
        hit = f.shooterTiles ~= nil and f.shooterTiles <= r.shooterTiles and drop < r.crashDropKmh
    end
    return hit, miss
end

function C6.reactStep(row, f, now)
    local r = C6.data.react
    row = C6.reactRow(row, now)
    local state = row.state
    local alive = C6.num(f.crewAlive, 0)
    if state == "travel" then
        C6.decay(row, now)
        if f.hit == true then
            row.score = row.score + r.hitWeight
            C6.count("hits")
        end
        if f.miss == true then
            row.score = row.score + r.missWeight
            C6.count("misses")
        end
        if row.score >= r.enterScore and alive > 0 and now >= row.cooldownUntil and row.reactions < r.maxPerCar then
            row.state, row.enteredAt = "reacting", now
            row.reactions = row.reactions + 1
            C6.count("reactions")
            return row.state, "shot"
        end
        return row.state, nil
    end
    if state == "reacting" then
        if alive == 0 then
            row.state = "dead"
            C6.count("dead")
            return row.state, "crew_dead"
        end
        local waited = now - row.enteredAt
        local stopped = C6.num(f.speedKmh, 99) <= r.parkKmh and waited >= r.parkMinMs
        if f.atSpot == true or stopped or waited >= r.parkMaxMs then
            row.state, row.parkedAt, row.lastThreatAt = "parked", now, now
            C6.count("parked")
            return row.state, f.atSpot == true and "at_spot" or stopped and "stopped" or "timeout"
        end
        return row.state, nil
    end
    if state == "parked" then
        if alive == 0 then
            row.state = "dead"
            C6.count("dead")
            return row.state, "crew_dead"
        end
        if f.hit == true or f.miss == true or (f.shooterTiles ~= nil and f.shooterTiles <= r.threatTiles) then row.lastThreatAt = now end
        if alive <= r.fleeBelow and C6.num(f.crewTotal, 0) >= 2 then
            row.state = "flee"
            C6.count("flees")
            return row.state, "crew_thin"
        end
        if now - row.lastThreatAt >= r.calmMs then
            if f.canResume == true then
                row.state, row.score, row.cooldownUntil = "travel", 0, now + r.cooldownMs
                C6.count("resumes")
                return row.state, "resume"
            end
            row.state = "done"
            C6.count("done")
            return row.state, "calm"
        end
        if now - row.parkedAt >= r.fightMs then
            row.state = "done"
            C6.count("done")
            return row.state, "fight_over"
        end
        return row.state, nil
    end
    return row.state, nil
end

function C6.spotScore(c, f, world)
    local p = C6.data.park
    if world.free(c.x, c.y) ~= true then return nil end
    local score = 0
    if world.paved(c.x, c.y) ~= true then score = score + p.offRoad end
    local walls = C6.num(world.walls(c.x, c.y), 0)
    score = score + p.building * math.min(p.buildingCap, walls)
    local sx, sy = f.shooter ~= nil and f.shooter.x or nil, f.shooter ~= nil and f.shooter.y or nil
    if sx ~= nil then
        if world.hidden(sx, sy, c.x, c.y) == true then score = score + p.hidden end
        score = score + (C6.dist(c.x, c.y, sx, sy) - C6.dist(f.x, f.y, sx, sy)) * p.awayGain
    end
    return score - c.dist * p.distCost
end

function C6.parkSpot(f, world)
    local p = C6.data.park
    local hx, hy = math.cos(C6.num(f.heading, 0)), math.sin(C6.num(f.heading, 0))
    local nx, ny = -hy, hx
    local best, bestScore
    for _, dist in ipairs(p.distances) do
        for _, lateral in ipairs(p.laterals) do
            for _, side in ipairs(lateral == 0 and { 1 } or { -1, 1 }) do
                local c = { x = f.x + hx * dist + nx * lateral * side, y = f.y + hy * dist + ny * lateral * side, dist = dist }
                local score = C6.spotScore(c, f, world)
                if score ~= nil and (bestScore == nil or score > bestScore) then best, bestScore = c, score end
            end
        end
    end
    if best == nil then
        C6.count("spotNone")
        return nil, "no_spot"
    end
    C6.count("spotFound")
    return { x = best.x, y = best.y, score = bestScore }, "spot"
end

function C6.day(hours)
    return math.floor(C6.num(hours, 0) / 24)
end

function C6.roleOpen(role, day)
    return day >= role.minDay and role.weight > 0
end

function C6.trafficRole(day, unit)
    local roles = C6.data.traffic.roles
    local total = 0
    for _, role in ipairs(roles) do
        if C6.roleOpen(role, day) then total = total + role.weight end
    end
    if total <= 0 then return nil end
    local point = (C6.num(unit, 0) % 1) * total
    local last
    for _, role in ipairs(roles) do
        if C6.roleOpen(role, day) then
            last = role.id
            point = point - role.weight
            if point < 0 then return role.id end
        end
    end
    return last
end

function C6.trafficRow(row)
    if type(row) ~= "table" then row = {} end
    row.day = row.day or -1
    row.spawnedToday = row.spawnedToday or 0
    row.lastSpawnHours = row.lastSpawnHours or -1e9
    row.nextCheckMs = row.nextCheckMs or 0
    row.retryMs = row.retryMs or 0
    row.fails = row.fails or 0
    return row
end

function C6.cap(reason)
    C6.cappedBy[reason] = (C6.cappedBy[reason] or 0) + 1
    C6.count("trafficCapped")
    return nil, reason
end

function C6.trafficCaps()
    local match = ProjectALife.CarCrewMatch
    if match ~= nil and type(match.traffic) == "function" then return match.traffic(C6.data.traffic) end
    return C6.data.traffic
end

function C6.trafficDecide(row, f, nowMs)
    local t = C6.trafficCaps()
    row = C6.trafficRow(row)
    if not C6.on("cars6_traffic") then return nil, "off" end
    local options = ProjectALife.Options
    if options ~= nil and type(options.carTrafficOff) == "function" and options.carTrafficOff() then return nil, "traffic_off" end
    if nowMs < row.nextCheckMs then return nil, "wait" end
    row.nextCheckMs = nowMs + t.checkMs
    if C6.num(f.players, 0) < 1 then return nil, "no_players" end
    if f.busy == true then return nil, "busy" end
    local hours = C6.num(f.hours, 0)
    if hours < t.graceHours then return nil, "grace" end
    local day = C6.day(hours)
    if day ~= row.day then row.day, row.spawnedToday = day, 0 end
    if row.spawnedToday >= t.perDay then return C6.cap("day_cap") end
    if C6.num(f.active, 0) >= t.maxActive then return C6.cap("active_cap") end
    if C6.num(f.near, 0) >= t.maxNear then return C6.cap("near_cap") end
    if hours - row.lastSpawnHours < t.intervalHours then return nil, "cooldown" end
    if nowMs < row.retryMs then return nil, "retry" end
    return "roll", C6.trafficRole(day, f.unit)
end

function C6.trafficNote(row, outcome, hours, nowMs)
    local t = C6.data.traffic
    row = C6.trafficRow(row)
    C6.count("trafficRolls")
    if type(outcome) == "string" and string.sub(outcome, 1, 8) == "spawned:" then
        row.lastSpawnHours, row.spawnedToday, row.fails = hours, row.spawnedToday + 1, 0
        C6.count("trafficSpawned")
        return true
    end
    row.fails = math.min(t.retryMaxSteps, row.fails + 1)
    row.retryMs = nowMs + t.retryMs * row.fails
    local key = type(outcome) == "string" and string.match(outcome, "^[^:]+") or "unknown"
    if key == "spawn_failed" and C6.on("mpcars_seed_graph") then key = string.match(outcome, "^[^:]+:?[^:]*") or key end
    C6.refusedBy[key] = (C6.refusedBy[key] or 0) + 1
    C6.count("trafficRefused")
    return false
end

function C6.arrivalPlan(f)
    local a = C6.data.arrival
    if not C6.on("cars6_arrival") then return nil, "off" end
    local steps = { { id = "park", ms = 0 } }
    if C6.num(f.zombiesNear, 0) < a.zombiesWanted then
        steps[#steps + 1] = { id = "noise", radius = a.noiseRadius, volume = a.noiseVolume }
    end
    steps[#steps + 1] = { id = "clear", ms = a.clearMs }
    steps[#steps + 1] = { id = "settle", ms = a.settleDelayMs }
    steps[#steps + 1] = { id = "rest", ms = a.restMs }
    return steps, "plan"
end

function C6.tripPreferred(minutes, unit)
    local t = C6.data.trip
    if not C6.on("cars6_arrival") then return false end
    if C6.num(minutes, 0) < t.prepMinutes then return false end
    return C6.num(unit, 1) < t.preferenceShare
end

function C6.selftestNew(now)
    return { step = 1, stepAt = now, startAt = now, results = {}, base = {}, done = false, started = false }
end

function C6.selftestBase(run, f)
    run.base = { refuels = f.refuels or 0, finds = f.finds or 0, boards = f.boards or 0, fuelPct = f.fuelPct or 0, x = f.x, y = f.y }
end

function C6.selftestCheck(name, run, f, now)
    local st = C6.data.selftest
    local waited = now - run.stepAt
    local limit = st.steps[run.step].ms
    local late = waited >= limit
    local fixed = C6.num(f.refuels, 0) + C6.num(f.finds, 0)
    local fixedBase = C6.num(run.base.refuels, 0) + C6.num(run.base.finds, 0)
    if name == "spawn" then
        if f.carFound == true then
            return true, "car " .. tostring(f.carId) .. ", fuel " .. math.floor(C6.num(f.fuelPct, 0)) .. " percent, condition "
                .. math.floor(C6.num(f.condition, 0)) .. " percent, goal " .. tostring(f.destName or "none") .. " "
                .. math.floor(C6.num(f.destTiles, 0)) .. " tiles"
        end
        if late then return false, "no traveler car appeared in " .. math.floor(limit / 1000) .. " s (" .. tostring(f.outcome or "no director answer") .. ")" end
    elseif name == "healthy_state" then
        local healthy = C6.num(f.fuelPct, 0) >= 95 and C6.num(f.engineCondition, 0) >= 90
            and C6.num(f.engineQuality, 0) >= 90 and C6.num(f.batteryCharge, 0) >= 0.9
        return healthy, healthy and "engine, battery and fuel are ready for travel" or "new car has insufficient engine, battery or fuel health"
    elseif name == "low_state" then
        local fuel, cond = C6.num(f.fuelPct, 100), C6.num(f.condition, 100)
        if fuel <= st.lowFuelPct and cond <= st.lowCondition then
            return true, "fuel " .. math.floor(fuel) .. " percent, condition " .. math.floor(cond) .. " percent"
        end
        return false, "fuel " .. math.floor(fuel) .. " percent (max " .. st.lowFuelPct .. "), condition " .. math.floor(cond) .. " percent (max " .. st.lowCondition .. ")"
    elseif name == "goal_drive" then
        if C6.num(f.moved, 0) >= st.goalTiles and C6.num(f.top, 0) >= st.goalKmh then
            return true, "moved " .. math.floor(f.moved) .. " tiles, top " .. math.floor(f.top) .. " km/h toward " .. tostring(f.destName or "its goal")
        end
        if f.fuelPhase ~= nil or fixed > fixedBase then
            return true, "fuel stop took over after " .. math.floor(C6.num(f.moved, 0)) .. " tiles, top " .. math.floor(C6.num(f.top, 0)) .. " km/h"
        end
        if late then return false, "moved " .. math.floor(C6.num(f.moved, 0)) .. " tiles, top " .. math.floor(C6.num(f.top, 0)) .. " km/h in " .. math.floor(limit / 1000) .. " s" end
    elseif name == "fuel_stop" then
        if f.fuelPhase ~= nil or fixed > fixedBase then
            return true, tostring(f.fuelMode or "stop") .. ", phase " .. tostring(f.fuelPhase or "done") .. ", fuel " .. math.floor(C6.num(f.fuelPct, 0)) .. " percent"
        end
        if late then return false, "no fuel stop in " .. math.floor(limit / 1000) .. " s, fuel " .. math.floor(C6.num(f.fuelPct, 0)) .. " percent, player gap " .. tostring(f.playerGap or "?") end
    elseif name == "refuel" then
        if fixed > fixedBase or f.fuelPhase == "board" or C6.num(f.fuelPct, 0) >= C6.num(run.base.fuelPct, 0) + st.refuelGain then
            local how = C6.num(f.finds, 0) > C6.num(run.base.finds, 0) and "found fuel" or "pump or can"
            return true, how .. ", fuel " .. math.floor(C6.num(f.fuelPct, 0)) .. " percent"
        end
        if f.fuelPhase == nil and waited >= st.goneMs then return false, "the fuel stop ended without fuel, the crew gave up" end
        if late then return false, "no fuel added in " .. math.floor(limit / 1000) .. " s, phase " .. tostring(f.fuelPhase) end
    elseif name == "board" then
        if C6.num(f.boards, 0) > C6.num(run.base.boards, 0) then return true, "crew seated again after " .. math.floor(waited / 1000) .. " s" end
        if late then return false, "crew did not board in " .. math.floor(limit / 1000) .. " s, phase " .. tostring(f.fuelPhase) end
    elseif name == "resume" then
        local gap = f.x ~= nil and run.base.x ~= nil and C6.dist(f.x, f.y, run.base.x, run.base.y) or 0
        if C6.num(f.speedKmh, 0) >= st.resumeKmh or gap >= st.resumeTiles then
            return true, "driving again, " .. math.floor(C6.num(f.speedKmh, 0)) .. " km/h, " .. math.floor(gap) .. " tiles from the stop"
        end
        if late then return false, "car did not move on in " .. math.floor(limit / 1000) .. " s" end
    elseif name == "arrive" then
        if f.handedOff == true then return true, "handed to the offline journey toward " .. tostring(f.destName or "its goal") .. ", " .. math.floor(C6.num(f.destTiles, 0)) .. " tiles left" end
        if f.destTiles ~= nil and f.destTiles <= st.arriveTiles then return true, "reached its goal" end
        if late then return false, "neither handed offline nor at the goal in " .. math.floor(limit / 1000) .. " s, " .. math.floor(C6.num(f.destTiles, 0)) .. " tiles left" end
    end
    return nil
end

function C6.selftestStep(run, f, now)
    local st = C6.data.selftest
    local out = {}
    if run.started ~= true then
        run.started = true
        C6.selftestBase(run, f)
    end
    local guard = 0
    while not run.done and guard < 12 do
        guard = guard + 1
        local name = st.steps[run.step].id
        local ok, reason = C6.selftestCheck(name, run, f, now)
        if ok == nil and now - run.startAt >= st.totalMs then ok, reason = false, "self-test time cap" end
        if ok == nil then break end
        local row = { step = name, ok = ok, reason = reason }
        out[#out + 1] = row
        run.results[#run.results + 1] = row
        run.step, run.stepAt = run.step + 1, now
        if not ok then
            for index = run.step, #st.steps do
                local rest = { step = st.steps[index].id, ok = false, reason = "not reached, " .. name .. " failed" }
                out[#out + 1] = rest
                run.results[#run.results + 1] = rest
            end
            run.done = true
        elseif run.step > #st.steps then
            run.done = true
        else
            C6.selftestBase(run, f)
        end
    end
    return out
end

function C6.selftestLine(row)
    return "[ALIFE-CARS-SELFTEST] " .. (row.ok and "PASS " or "FAIL ") .. row.step .. ": " .. tostring(row.reason)
end

function C6.selftestSummary(run)
    local pass = 0
    for _, row in ipairs(run.results) do if row.ok then pass = pass + 1 end end
    return "[ALIFE-CARS-SELFTEST] " .. (pass == #run.results and "PASS" or "FAIL") .. " summary: " .. pass .. " of " .. #run.results .. " steps"
end

function C6.qaLine()
    local m = C6.metrics
    local refused = {}
    for key, value in pairs(C6.refusedBy) do refused[#refused + 1] = key .. "=" .. value end
    table.sort(refused)
    return "cars6 qa: goalReached=" .. m.goalReached .. " goalChanged=" .. m.goalChanged .. " refills=" .. m.refills .. "/" .. m.refillPoints
        .. " refillRefused=" .. m.refillRefused .. " stops goal=" .. m.stopGoal .. " obstacle=" .. m.stopObstacle .. " shot=" .. m.stopShot
        .. " stuck=" .. m.stopStuck .. " other=" .. m.stopOther .. " ram starts=" .. m.ramStarts .. " passes=" .. m.ramPasses
        .. " holds=" .. m.ramHolds .. " stuck=" .. m.ramStuck .. " shots hits=" .. m.hits .. " misses=" .. m.misses
        .. " reactions=" .. m.reactions .. " parked=" .. m.parked .. " spots=" .. m.spotFound .. "/" .. m.spotNone
        .. " resumes=" .. m.resumes .. " flees=" .. m.flees .. " dead=" .. m.dead .. " done=" .. m.done
        .. " traffic rolls=" .. m.trafficRolls .. " spawned=" .. m.trafficSpawned .. " refused=" .. m.trafficRefused
        .. " capped=" .. m.trafficCapped .. " despawned=" .. m.trafficDespawned .. " recover road=" .. m.recoverRoadFirst .. " labelled=" .. m.recoverLabelled
        .. " escapeOut=" .. m.escapeDismount .. " zombie events=" .. m.zEvents .. " hold=" .. m.zHold .. " slowed=" .. m.zSlowed .. " hard=" .. m.zHard
        .. " style committed=" .. m.styleCommitted .. " cautious=" .. m.styleCautious .. " stopZombie=" .. m.stopZombie .. (#refused > 0 and (" by " .. table.concat(refused, ",")) or "")
end

return C6
