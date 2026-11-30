require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}
if ProjectALife.CarLife then return ProjectALife.CarLife end

local CL = {
    settings = {
        scanMs = 1000, rollMs = 20000, noticeReach = 45, noticeChance = 0.2, sliceCars = 24,
        maxAttempts = 3, abortThreatTiles = 14, carRefuseMs = 600000, reserveMs = 180000,
        pctPerTile = 0.012, reservePct = 8, startMinPct = 12, batteryMin = 0.15, engineDead = 10,
        townRadius = 90, urbanThreshold = 1.0, ditchMargin = 60, ditchStep = 12, minDitchTiles = 8, minFootTiles = 40,
        returnChance = 0.8, reacquireChance = 0.5, footMs = 1800000, returnWaitMs = 120000,
        stopEveryTiles = 700, stopMs = 60000, boardShare = 0.8, wetFactor = 0.8,
        carryDonorKeepPct = 10, tyreSwapSeconds = 60, batterySwapSeconds = 40,
    },
    exit = {
        fireHealth = 15, crashKmh = 35, crashDamage = 35, crashWindowMs = 2000, downHealth = 0.3,
        engineDead = 10, fuelEmpty = 0.5, stuckSeconds = 25, stuckRecoveries = 2, standTiles = 12,
        blockSeconds = 12, assaultMin = 28, assaultMax = 40, hordeCount = 25, hordeAbandonMs = 20000,
        gauntletTiles = 200, gauntletKmh = 30, limpKmh = 15,
    },
    fates = { explosionDeath = 0.35, burnDeathExtra = 0.5, burnDeathMs = 6000, explosionDamage = 0.4, coastKmh = 12, takeoverHealth = 0.5 },
    weights = { town = 0.6, zone = 0.6, rooms = 1.0 },
    strict = { [0] = { chance = 0.6, threshold = 1.3 }, [1] = { chance = 1, threshold = 1 }, [2] = { chance = 1, threshold = 0.75 } },
    tagBonus = { mechanic = 0.25, burglar = 0.25, engineer = 0.25, driver = 0.1 },
    optionRows = {
        life = { "Car_LifeEnabled", "bool", false },
        breakIn = { "Car_BreakInChance", "pct", 60 },
        hotwire = { "Car_HotwireChance", "pct", 35 },
        refuel = { "Car_RefuelEnabled", "bool", true },
        ditch = { "Car_DitchBeforeCity", "bool", true },
        exits = { "Car_ExitRules", "int", 1, 0, 2 },
        fire = { "Car_FireFromCar", "int", 2, 0, 2 },
    },
    methods = {
        open = { seconds = { 2, 4 }, noise = 2 },
        key = { seconds = { 3, 5 }, noise = 0 },
        start = { seconds = { 2, 3 }, noise = 3 },
        force = { seconds = { 8, 16 }, noise = 18, option = "breakIn", scale = 1.0, aptLow = 0.7, aptSpan = 0.6, jam = 0.15, floor = 0.05, ceil = 0.95 },
        smash = { seconds = { 4, 8 }, noise = 30, option = "breakIn", scale = 0.95, aptLow = 0.9, aptSpan = 0.2, cut = 0.25, floor = 0.05, ceil = 0.95 },
        hotwire = { seconds = { 25, 50 }, noise = 4, option = "hotwire", scale = 1.0, aptLow = 0.4, aptSpan = 1.2, burn = 0.1, floor = 0.02, ceil = 0.9 },
    },
    sources = {
        can = { seconds = 12, noise = 0, fill = 40 },
        pump = { seconds = 25, noise = 6, fill = 70, reach = 25 },
        siphon = { seconds = 30, noise = 3, fill = 35, reach = 30 },
    },
    destKinds = {
        outpost = { weight = 3, minTiles = 150, maxTiles = 1500, mode = "ride" },
        settlement = { weight = 3, minTiles = 150, maxTiles = 2000, mode = "ride" },
        resource = { weight = 2, minTiles = 100, maxTiles = 1200, mode = "ride" },
        player_area = { weight = 1, minTiles = 200, maxTiles = 1200, mode = "ride" },
        patrol_loop = { weight = 2, minTiles = 120, maxTiles = 900, mode = "loop" },
        evac = { weight = 0, minTiles = 100, maxTiles = 3000, mode = "ride" },
    },
    prefer = { military = { truck = 2, van = 1.5 }, police = { interceptor = 2, van = 1.2 } },
    phases = { "approach", "entry", "inspect", "refuel", "board", "trip", "stop", "ditch", "foot", "back", "arrive", "exit", "done", "abort" },
    phaseMs = { approach = 40000, entry = 120000, inspect = 8000, refuel = 120000, board = 30000, trip = 1800000, stop = 240000,
        ditch = 40000, foot = 1800000, back = 600000, arrive = 20000, exit = 30000 },
    reservations = {},
    seq = 0,
    metrics = { started = 0, aborted = 0, aborts = {}, exits = {}, entries = 0, refuels = 0, ditched = 0, returned = 0, rolls = 0 },
}
ProjectALife.CarLife = CL

function CL.reset()
    CL.reservations = {}
    CL.seq = 0
    CL.metrics = { started = 0, aborted = 0, aborts = {}, exits = {}, entries = 0, refuels = 0, ditched = 0, returned = 0, rolls = 0 }
end

function CL.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function CL.clamp(value, low, high)
    value = CL.num(value, low)
    if value < low then return low end
    if value > high then return high end
    return value
end

function CL.roll()
    if type(CL.world) == "table" and type(CL.world.roll) == "function" then return CL.world.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    CL.lcg = ((CL.lcg or 12345) * 1103515245 + 12345) % 2147483648
    return CL.lcg / 2147483648
end

function CL.between(range, roll)
    return range[1] + (range[2] - range[1]) * CL.clamp(roll, 0, 1)
end

function CL.hash(text)
    local hash = 17
    local key = tostring(text)
    for index = 1, #key do
        hash = (hash * 131 + string.byte(key, index) + 1) % 1000003
        hash = (hash * hash + 7) % 1000003
    end
    return hash / 1000003
end

function CL.opts()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local out = {}
    for name, row in pairs(CL.optionRows) do
        local value = row[3]
        if type(vars) == "table" and vars[row[1]] ~= nil then value = vars[row[1]] end
        if row[2] == "bool" then
            if type(value) ~= "boolean" then value = row[3] end
        elseif row[2] == "pct" then
            value = math.floor(CL.clamp(value, 0, 100)) / 100
        else
            value = math.floor(CL.clamp(value, row[4], row[5]))
        end
        out[name] = value
    end
    if not ProjectALife.Options.carsEnabled() then out.life = false end
    return out
end

function CL.aptitude(uid, tags)
    local bonus = 0
    if type(tags) == "table" then
        for tag, add in pairs(CL.tagBonus) do
            if tags[tag] == true and add > bonus then bonus = add end
        end
    end
    return CL.clamp(CL.hash(tostring(uid) .. "|mech") * 0.75 + bonus, 0, 1)
end

function CL.best(members)
    local best, who = 0, nil
    for _, member in ipairs(members or {}) do
        local value = CL.aptitude(member.uid, member.tags)
        if value >= best then best, who = value, member.uid end
    end
    return best, who
end

function CL.eligible(f)
    if type(f) ~= "table" then return false, "no_facts" end
    local o = f.opts or CL.opts()
    if o.life ~= true then return false, "option_off" end
    if f.calm ~= true then return false, "not_calm" end
    if f.excluded == true then return false, "excluded_squad" end
    if f.carOccupied == true then return false, "occupied" end
    if f.carUpright == false then return false, "car_on_roof" end
    if f.playerCar == true then return false, "player_car" end
    if f.inBase == true then return false, "in_base" end
    if CL.num(f.seats, 0) < CL.num(f.crewSize, 1) then return false, "too_few_seats" end
    local owner = CL.reservedBy(f.carKey, f.now)
    if owner ~= nil and owner ~= f.tripId then return false, "reserved" end
    if CL.num(f.refusedUntil, 0) > CL.num(f.now, 0) then return false, "refused_recently" end
    return true
end

function CL.weight(f)
    local row = CL.prefer[tostring(f.faction or "")]
    local scale = 1
    if row ~= nil and row[f.carClass or ""] ~= nil then scale = row[f.carClass] end
    return scale
end

function CL.notice(f, now, roll)
    local ok, why = CL.eligible(f)
    if not ok then return false, why end
    if CL.num(f.rollAt, 0) > now then return false, "roll_wait" end
    if CL.num(f.distance, 1e9) > CL.settings.noticeReach then return false, "too_far" end
    CL.metrics.rolls = CL.metrics.rolls + 1
    local chance = CL.clamp(CL.settings.noticeChance * CL.weight(f), 0, 1)
    if roll < chance then return true, "noticed" end
    return false, "no_interest"
end

function CL.chanceFor(method, f)
    local m = CL.methods[method]
    if m == nil then return 0 end
    if m.option == nil then return 1 end
    local base = CL.num((f.opts or CL.opts())[m.option], 0)
    if base <= 0 then return 0 end
    local apt = CL.num(f.aptitude, 0.5)
    return CL.clamp(base * m.scale * (m.aptLow + m.aptSpan * apt), m.floor, m.ceil)
end

function CL.entryStep(trip, f)
    local e = trip.entry
    if e.inside ~= true then
        if f.unlocked == true then return "open" end
        if f.keyOwned == true then return "key" end
        local jammed = e.jammed or {}
        if f.urgent ~= true and jammed.force ~= true and CL.chanceFor("force", f) > 0 then return "force" end
        if CL.chanceFor("smash", f) > 0 then return "smash" end
        return nil, "cannot_enter"
    end
    if e.started == true then return nil, "running" end
    if f.keyOwned == true or f.keysInIgnition == true or f.hotwired == true then return "start" end
    local jammed = e.jammed or {}
    if jammed.hotwire ~= true and CL.chanceFor("hotwire", f) > 0 then return "hotwire" end
    return nil, "cannot_start"
end

function CL.beginAttempt(trip, method, f, now, rolls)
    local m = CL.methods[method]
    if m == nil then return nil, "bad_method" end
    rolls = rolls or CL.roll
    local chance = CL.chanceFor(method, f)
    local verdict = "done"
    if m.option ~= nil then
        local r = rolls()
        if r >= chance then
            verdict = "fail"
            if m.jam ~= nil and rolls() < m.jam then verdict = "jam" end
            if m.burn ~= nil and rolls() < m.burn then verdict = "burn" end
        elseif m.cut ~= nil and rolls() < m.cut then
            verdict = "cut"
        end
    end
    local seconds = CL.between(m.seconds, rolls())
    trip.entry.pending = { method = method, atMs = now + seconds * 1000, verdict = verdict, noise = m.noise, seconds = seconds }
    return trip.entry.pending
end

function CL.settleAttempt(trip, f, now)
    local e = trip.entry
    local p = e.pending
    if p == nil then return nil end
    if f ~= nil and f.threatNear == true then
        e.pending = nil
        return "interrupted", p
    end
    if now < p.atMs then return nil end
    e.pending = nil
    e.attempts = (e.attempts or 0) + 1
    local verdict = p.verdict
    if verdict == "done" or verdict == "cut" then
        if p.method == "start" or p.method == "hotwire" then e.started = true else e.inside = true end
        e.attempts = 0
    elseif verdict == "jam" then
        e.jammed = e.jammed or {}
        e.jammed[p.method] = true
    elseif verdict == "burn" then
        e.jammed = e.jammed or {}
        e.jammed.hotwire = true
        e.hotwireBroken = true
    end
    return verdict, p
end

function CL.fuelNeedPct(tiles)
    return CL.clamp(CL.num(tiles, 0) * CL.settings.pctPerTile + CL.settings.reservePct, 0, 95)
end

function CL.inspect(f)
    local o = f.opts or CL.opts()
    local s = CL.settings
    if CL.num(f.engine, 100) <= s.engineDead then return { ok = false, reason = "dead_engine" } end
    if CL.num(f.tyresBad, 0) > 0 then
        if f.carriesTyre == true then return { ok = false, fix = "tyre" } end
        return { ok = false, reason = "flat_tyres" }
    end
    if CL.num(f.battery, 1) < s.batteryMin then
        if f.batteryDonor == true then return { ok = false, fix = "battery" } end
        return { ok = false, reason = "dead_battery" }
    end
    local need = CL.fuelNeedPct(f.tripTiles)
    local fuel = CL.num(f.fuelPct, 0)
    if fuel < need or fuel < s.startMinPct then
        if o.refuel ~= true then return { ok = false, reason = "no_fuel" } end
        return { ok = false, fix = "refuel", need = need }
    end
    return { ok = true }
end

function CL.refuelSource(f)
    local src = CL.sources
    local fuel = CL.num(f.fuelPct, 0)
    local enough = math.max(CL.fuelNeedPct(f.tripTiles), CL.settings.startMinPct)
    local best
    local function offer(name, add)
        if add <= 0 then return end
        local row = src[name]
        local pick = { source = name, seconds = row.seconds, noise = row.noise, addPct = math.min(row.fill, add) }
        if fuel + pick.addPct >= CL.settings.startMinPct and best == nil then best = pick end
        if fuel + pick.addPct >= enough and (best == nil or fuel + best.addPct < enough) then best = pick end
    end
    if CL.num(f.canPct, 0) > 0 then offer("can", f.canPct) end
    local pump = f.pump
    if type(pump) == "table" and pump.powered == true and CL.num(pump.distance, 1e9) <= src.pump.reach then offer("pump", CL.num(pump.pct, 0)) end
    local donor = f.donor
    if type(donor) == "table" and CL.num(donor.distance, 1e9) <= src.siphon.reach then
        offer("siphon", CL.num(donor.fuelPct, 0) - CL.settings.carryDonorKeepPct)
    end
    if best == nil then return nil, "no_fuel_source" end
    return best
end

function CL.pickDest(f, roll)
    local total, rows = 0, {}
    for _, site in ipairs(f.sites or {}) do
        local kind = CL.destKinds[site.kind]
        local tiles = CL.num(site.tiles, 0)
        local weight = kind ~= nil and kind.weight or 0
        if kind ~= nil and tiles >= kind.minTiles and tiles <= kind.maxTiles and weight > 0 then
            total = total + weight
            rows[#rows + 1] = { site = site, upto = total }
        end
    end
    if total <= 0 then return nil, "no_destination" end
    local mark = CL.clamp(roll, 0, 0.999999) * total
    for _, row in ipairs(rows) do
        if mark < row.upto then
            local mode = CL.destKinds[row.site.kind].mode
            if f.traveler == true then mode = "traveler" end
            return row.site, mode
        end
    end
    return rows[#rows].site, CL.destKinds[rows[#rows].site.kind].mode
end

function CL.seats(members, seatCount)
    local list = {}
    for _, m in ipairs(members) do list[#list + 1] = m end
    table.sort(list, function(a, b)
        local da, db = CL.num(a.drive, 0), CL.num(b.drive, 0)
        if da ~= db then return da > db end
        return tostring(a.uid) < tostring(b.uid)
    end)
    local out, rest = {}, {}
    if list[1] ~= nil then out[list[1].uid] = 0 end
    for index = 2, #list do rest[#rest + 1] = list[index] end
    table.sort(rest, function(a, b)
        if (a.leader == true) ~= (b.leader == true) then return a.leader == true end
        if (a.medic == true) ~= (b.medic == true) then return b.medic == true end
        if (a.armed == true) ~= (b.armed == true) then return a.armed == true end
        return tostring(a.uid) < tostring(b.uid)
    end)
    for index, m in ipairs(rest) do
        if index >= seatCount then return nil, "too_few_seats" end
        out[m.uid] = index
    end
    return out, list[1] ~= nil and list[1].uid or nil
end

function CL.urbanScore(f)
    local w = CL.weights
    local score = 0
    if f.townDist ~= nil and CL.num(f.townDist, 1e9) <= CL.num(f.townRadius, CL.settings.townRadius) then score = score + w.town end
    if f.zoneTown == true then score = score + w.zone end
    return score + CL.clamp(f.roomShare, 0, 1) * w.rooms
end

function CL.isUrban(f)
    return CL.urbanScore(f) >= CL.settings.urbanThreshold
end

function CL.ditchOnRoute(route, urbanAt, margin)
    if type(route) ~= "table" or #route < 2 or type(urbanAt) ~= "function" then return nil, "no_route" end
    margin = CL.num(margin, CL.settings.ditchMargin)
    local step = CL.settings.ditchStep
    local samples, dist = {}, 0
    for index = 1, #route - 1 do
        local a, b = route[index], route[index + 1]
        local length = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
        local pieces = math.max(1, math.floor(length / step))
        for piece = 0, pieces - 1 do
            local t = piece / pieces
            samples[#samples + 1] = { x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, dist = dist + length * t, leg = index }
        end
        dist = dist + length
    end
    local last = route[#route]
    samples[#samples + 1] = { x = last.x, y = last.y, dist = dist, leg = #route - 1 }
    local firstUrban
    for index, sample in ipairs(samples) do
        sample.urban = urbanAt(sample.x, sample.y) == true
        if sample.urban then firstUrban = index break end
    end
    if firstUrban == nil then return nil, "no_urban" end
    if firstUrban == 1 then return nil, "starts_urban" end
    local want = samples[firstUrban].dist - margin
    for index = firstUrban - 1, 1, -1 do
        local sample = samples[index]
        if sample.dist <= want and not sample.urban then
            if sample.dist < CL.settings.minDitchTiles then return nil, "too_close" end
            return { x = sample.x, y = sample.y, dist = sample.dist, leg = sample.leg, ahead = samples[firstUrban], total = dist }
        end
    end
    return nil, "too_close"
end

function CL.carCheck(f)
    if f.exists ~= true then return "gone" end
    if f.tagOther == true then return "stolen" end
    if f.occupiedByOther == true then return "occupied" end
    if f.wrecked == true or CL.num(f.engine, 100) <= CL.settings.engineDead then return "broken" end
    return "ok"
end

CL.exitRules = {
    { id = "fire", mode = "bail_fast", chance = 1, fixed = true, test = function(f, x, k)
        return f.burning == true or not f.hullManaged and CL.num(f.health, 100) <= x.fireHealth * k end },
    { id = "crash", mode = "bail", chance = 0.9, test = function(f, x, k)
        return CL.num(f.impactKmh, 0) >= x.crashKmh * k or CL.num(f.damageJump, 0) >= x.crashDamage * k end },
    { id = "driver_down", mode = "takeover", chance = 1, fixed = true, test = function(f, x)
        return f.driverDead == true or (f.driverHealth ~= nil and CL.num(f.driverHealth, 1) < x.downHealth) end },
    { id = "dead_engine", mode = "bail", chance = 1, fixed = true, test = function(f, x)
        return f.engineFailed == true or CL.num(f.engine, 100) <= x.engineDead end },
    { id = "no_fuel", mode = "bail", chance = 1, fixed = true, test = function(f, x)
        return f.fuelPct ~= nil and CL.num(f.fuelPct, 100) <= x.fuelEmpty end },
    { id = "tyre_shot", mode = "bail", chance = 0.8, test = function(f, x)
        if CL.num(f.tyresBad, 0) <= 0 then return false end
        if f.armoured == true then return true, "armoured" end
        return true end },
    { id = "stuck", mode = "bail", chance = 1, fixed = true, test = function(f, x, k)
        return CL.num(f.stuckSeconds, 0) >= x.stuckSeconds * k and CL.num(f.recoveries, 0) >= x.stuckRecoveries end },
    { id = "suppressed", mode = "bail", chance = 0.85, test = function(f, x)
        if f.suppressed ~= true then return false end
        if f.armoured == true then return false end
        if CL.num(f.destTiles, 0) >= x.gauntletTiles and CL.num(f.speedKmh, 0) >= x.gauntletKmh and f.driverOk ~= false then
            return false, "gauntlet"
        end
        return true end },
    { id = "player_stop", mode = "stand", chance = 1, fixed = true, test = function(f, x)
        return f.playerStop == true and CL.num(f.playerDist, 1e9) <= x.standTiles end },
    { id = "roadblock", mode = "bail", chance = 1, fixed = true, test = function(f, x, k)
        return CL.num(f.blockedSeconds, 0) >= x.blockSeconds * k and f.rerouted == true end },
    { id = "assault", mode = "assault", chance = 0.9, test = function(f, x)
        local d = CL.num(f.targetDist, 1e9)
        return f.targetSpotted == true and f.finalApproach == true and d >= x.assaultMin and d <= x.assaultMax end },
    { id = "horde", mode = "bail", chance = 1, fixed = true, test = function(f, x)
        if CL.num(f.hordeCount, 0) < x.hordeCount then return false end
        if f.bypassTried ~= true then return false, "bypass" end
        return CL.num(f.hordeMs, 0) >= x.hordeAbandonMs end },
    { id = "arrived", mode = "orderly", chance = 1, fixed = true, test = function(f)
        return f.arrived == true end },
}

function CL.exitCheck(trip, f, roll)
    local o = f.opts or CL.opts()
    local strict = CL.strict[o.exits] or CL.strict[1]
    for _, rule in ipairs(CL.exitRules) do
        local hit, detail = rule.test(f, CL.exit, strict.threshold)
        if hit == true then
            local chance = rule.fixed == true and rule.chance or CL.clamp(rule.chance * strict.chance, 0, 1)
            if detail == "armoured" then chance = chance * 0.5 end
            local value = roll
            if type(roll) == "function" then value = roll() end
            if value < chance then return rule.id, rule.mode, detail end
        elseif detail == "gauntlet" and trip ~= nil then
            trip.gauntlet = true
        elseif detail == "bypass" and trip ~= nil then
            trip.bypass = true
        end
    end
    return nil
end

function CL.exitPlan(mode, members, f)
    f = f or {}
    local list = {}
    for _, m in ipairs(members or {}) do list[#list + 1] = m end
    table.sort(list, function(a, b) return CL.num(a.seat, 0) < CL.num(b.seat, 0) end)
    local fast = mode == "bail_fast" or mode == "bail"
    local coverSide = "rear"
    if f.threatSide == "left" then coverSide = "right" elseif f.threatSide == "right" then coverSide = "left" end
    local wounded = {}
    for _, m in ipairs(list) do
        if CL.num(m.hp, 1) < 0.5 then wounded[#wounded + 1] = m end
    end
    table.sort(wounded, function(a, b) return CL.num(a.hp, 1) < CL.num(b.hp, 1) end)
    local medic
    for _, m in ipairs(list) do
        if m.medic == true and CL.num(m.hp, 1) >= 0.5 then medic = m break end
    end
    local target
    if medic ~= nil then
        for _, w in ipairs(wounded) do
            if w.uid ~= medic.uid then target = w break end
        end
    end
    local plan = {}
    for index, m in ipairs(list) do
        local order = fast and 1 or index
        if not fast and CL.num(m.seat, 0) == 0 then order = #list + 1 end
        local task = mode == "assault" and "approach" or "cover"
        if medic ~= nil and target ~= nil and m.uid == medic.uid then task = "tend" end
        plan[#plan + 1] = { uid = m.uid, seat = m.seat, order = order, side = coverSide, task = task, weaponOut = true,
            tendUid = task == "tend" and target.uid or nil, carried = CL.num(m.hp, 1) < 0.35 }
    end
    table.sort(plan, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return CL.num(a.seat, 0) < CL.num(b.seat, 0)
    end)
    return plan
end

function CL.fireRule(f, o)
    o = o or CL.opts()
    return ProjectALife.CarFire.rule(f, o.fire)
end

function CL.fate(f, rolls)
    rolls = rolls or CL.roll
    local x = CL.fates
    local out = { crew = {}, release = false }
    if f.carDestroyed == true then
        out.release = true
        out.explosion = true
        local chance = x.explosionDeath
        if CL.num(f.burnMs, 0) >= x.burnDeathMs then chance = chance + x.burnDeathExtra end
        for _, m in ipairs(f.crew or {}) do
            if m.inside == true and CL.num(m.hp, 1) > 0 then
                if rolls() < chance then
                    out.crew[m.uid] = "dead"
                else
                    out.crew[m.uid] = "bail_burning"
                end
            end
        end
        out.damage = x.explosionDamage
    end
    if f.driverDead == true then
        if CL.num(f.speedKmh, 0) > x.coastKmh then out.driver = "coast" else out.driver = "brake" end
        local best, bestHp
        for _, m in ipairs(f.crew or {}) do
            if m.inside == true and CL.num(m.seat, 0) ~= 0 and CL.num(m.hp, 0) >= x.takeoverHealth and out.crew[m.uid] == nil then
                if bestHp == nil or m.hp > bestHp then best, bestHp = m.uid, m.hp end
            end
        end
        out.takeover = best
        out.crashExpected = best == nil and CL.num(f.speedKmh, 0) > x.coastKmh
    end
    local alive = 0
    for _, m in ipairs(f.crew or {}) do
        if CL.num(m.hp, 0) > 0 and out.crew[m.uid] ~= "dead" then alive = alive + 1 end
    end
    if alive == 0 then out.release = true end
    return out
end

function CL.reserve(carKey, tripId, now, ms)
    if carKey == nil then return false, "no_car" end
    local row = CL.reservations[carKey]
    now = CL.num(now, 0)
    if row ~= nil and row.untilMs > now and row.trip ~= tripId then return false, row.trip end
    CL.reservations[carKey] = { trip = tripId, untilMs = now + CL.num(ms, CL.settings.reserveMs) }
    return true
end

function CL.reservedBy(carKey, now)
    local row = CL.reservations[carKey]
    if row == nil then return nil end
    if row.untilMs <= CL.num(now, 0) then
        CL.reservations[carKey] = nil
        return nil
    end
    return row.trip
end

function CL.release(carKey, tripId)
    local row = CL.reservations[carKey]
    if row ~= nil and (tripId == nil or row.trip == tripId) then CL.reservations[carKey] = nil end
end

function CL.new(f, now)
    CL.seq = CL.seq + 1
    local trip = {
        id = "cl:" .. tostring(f.groupId) .. ":" .. CL.seq,
        groupId = f.groupId, squadId = f.squadId, carId = f.carId, carKey = f.carKey or tostring(f.carId),
        carTag = f.carTag, faction = f.faction, mode = "ride", leg = 1, startedAtMs = now,
        entry = { attempts = 0 }, crew = f.crew or {}, seats = f.seats, driverUid = f.driverUid,
        dest = f.dest, phase = "approach",
    }
    CL.metrics.started = CL.metrics.started + 1
    CL.reserve(trip.carKey, trip.id, now)
    CL.enter(trip, "approach", now)
    return trip
end

function CL.enter(trip, phase, now)
    trip.phase = phase
    trip.phaseAtMs = now
    local ms = CL.phaseMs[phase]
    if ms ~= nil then trip.phaseUntilMs = now + ms else trip.phaseUntilMs = nil end
    return phase
end

function CL.abort(trip, reason, now)
    CL.metrics.aborted = CL.metrics.aborted + 1
    CL.metrics.aborts[reason] = (CL.metrics.aborts[reason] or 0) + 1
    trip.reason = reason
    CL.release(trip.carKey, trip.id)
    CL.enter(trip, "abort", now)
    return "abort", reason
end

function CL.finish(trip, reason, now)
    trip.reason = reason
    CL.release(trip.carKey, trip.id)
    CL.enter(trip, "done", now)
    return "done", reason
end

function CL.leave(trip, mode, reason, now)
    CL.metrics.exits[reason] = (CL.metrics.exits[reason] or 0) + 1
    trip.exitReason, trip.exitMode = reason, mode
    CL.enter(trip, "exit", now)
    return "exit", reason
end

function CL.advance(trip, f, now)
    local phase = trip.phase
    f = f or {}
    if phase == "done" or phase == "abort" then return phase, trip.reason end
    if f.carGone == true and phase ~= "foot" and phase ~= "back" and phase ~= "exit" then return CL.abort(trip, "car_gone", now) end
    if trip.phaseUntilMs ~= nil and now > trip.phaseUntilMs then
        if phase == "trip" or phase == "stop" then return CL.leave(trip, "bail", "phase_timeout", now) end
        if phase == "exit" or phase == "arrive" or phase == "ditch" then return CL.finish(trip, "dismount_timeout", now) end
        if phase == "foot" then return CL.enter(trip, "back", now), "foot_timeout" end
        return CL.abort(trip, phase .. "_timeout", now)
    end
    if phase == "approach" then
        if f.reserved == true then return CL.abort(trip, "reserved", now) end
        if f.threat == true then return CL.abort(trip, "threat", now) end
        if f.taken == true then return CL.abort(trip, "car_taken", now) end
        if f.atCar == true then return CL.enter(trip, "entry", now), "at_car" end
        if f.stuckWalk == true then return CL.abort(trip, "walk_stuck", now) end
    elseif phase == "entry" then
        if f.threat == true then return CL.abort(trip, "interrupted", now) end
        local e = trip.entry
        if e.inside == true and e.started == true then
            CL.metrics.entries = CL.metrics.entries + 1
            return CL.enter(trip, "inspect", now), "started"
        end
        if (e.attempts or 0) >= CL.settings.maxAttempts then return CL.abort(trip, "gave_up", now) end
        if f.cannotEnter == true then return CL.abort(trip, f.cannotEnterWhy or "cannot_enter", now) end
    elseif phase == "inspect" then
        local verdict = CL.inspect(f)
        trip.inspect = verdict
        if verdict.ok then return CL.enter(trip, "board", now), "ok" end
        if verdict.fix == nil then return CL.abort(trip, verdict.reason, now) end
        trip.fix = verdict.fix
        return CL.enter(trip, "refuel", now), verdict.fix
    elseif phase == "refuel" then
        if f.fixDone == true then
            CL.metrics.refuels = CL.metrics.refuels + 1
            return CL.enter(trip, "inspect", now), "fixed"
        end
        if f.fixFailed == true then return CL.abort(trip, f.fixWhy or "no_fuel", now) end
        if f.threat == true then return CL.abort(trip, "interrupted", now) end
    elseif phase == "board" then
        if f.boardFailed == true then return CL.abort(trip, f.boardWhy or "board_failed", now) end
        if f.allSeated == true then return CL.enter(trip, "trip", now), "seated" end
        if f.driverSeated == true and CL.num(f.seatedShare, 0) >= CL.settings.boardShare
                and now - (trip.phaseAtMs or now) >= CL.phaseMs.board * CL.settings.boardShare then
            return CL.enter(trip, "trip", now), "seated_most"
        end
    elseif phase == "trip" then
        local id, mode, detail = CL.exitCheck(trip, f.exit or {}, f.roll or CL.roll)
        if id ~= nil then return CL.leave(trip, mode, id, now) end
        if f.ditchReached == true and trip.mode == "ditch" then return CL.enter(trip, "ditch", now), "ditch_point" end
        if f.arrived == true then return CL.enter(trip, "arrive", now), "arrived" end
        if f.stopDue == true and trip.mode == "traveler" then return CL.enter(trip, "stop", now), "stop" end
    elseif phase == "stop" then
        if f.stopDone == true then return CL.enter(trip, "board", now), "stop_done" end
        if f.threat == true then return CL.enter(trip, "board", now), "stop_threat" end
    elseif phase == "ditch" then
        if f.parked == true then
            CL.metrics.ditched = CL.metrics.ditched + 1
            trip.carState = "parked"
            return CL.enter(trip, "foot", now), "parked"
        end
    elseif phase == "foot" then
        if f.footDone == true then
            if CL.num(f.returnRoll, 1) < CL.settings.returnChance then return CL.enter(trip, "back", now), "return" end
            return CL.finish(trip, "foot_only", now)
        end
    elseif phase == "back" then
        local verdict = f.carVerdict
        if verdict == "ok" and f.atCar == true then
            CL.metrics.returned = CL.metrics.returned + 1
            trip.leg = trip.leg + 1
            trip.entry = { attempts = 0, inside = true, started = false }
            trip.carState = nil
            return CL.enter(trip, "entry", now), "returned"
        end
        if verdict == "gone" or verdict == "stolen" or verdict == "broken" or verdict == "occupied" then
            if CL.num(f.reacquireRoll, 1) < CL.settings.reacquireChance and f.otherCar == true then
                trip.entry = { attempts = 0 }
                return CL.enter(trip, "approach", now), "reacquire"
            end
            return CL.finish(trip, "car_" .. verdict, now)
        end
    elseif phase == "arrive" or phase == "exit" then
        if f.dismounted == true then return CL.finish(trip, trip.exitReason or "arrived", now) end
    end
    return phase
end

function CL.ledgerFields(trip)
    return { tripId = trip.id, phase = trip.phase, mode = trip.mode, leg = trip.leg, carKey = trip.carKey, carTag = trip.carTag,
        carState = trip.carState, dest = trip.dest, ditch = trip.ditch, driverUid = trip.driverUid, seats = trip.seats }
end

CL.mapLabels = { approach = "acquiring", entry = "acquiring", inspect = "acquiring", refuel = "refuelling", board = "travelling",
    trip = "travelling", stop = "resting", ditch = "travelling", foot = "ditched", back = "returning", arrive = "travelling", exit = "travelling" }

function CL.mapRow(trip)
    local label = CL.mapLabels[trip.phase]
    if label == nil then return nil end
    local veh
    if trip.carState == "parked" or trip.phase == "foot" or trip.phase == "back" then veh = "parked" end
    return { veh = veh, label = label, dest = trip.dest }
end

local COPY = { "id", "groupId", "squadId", "carId", "carKey", "carTag", "faction", "mode", "leg", "dest", "ditch", "seats",
    "driverUid", "origin", "carState", "exitReason", "exitMode", "fix", "gauntlet", "reason", "phase", "startedAtMs", "crew" }

function CL.snapshot(trip, now)
    local out = { v = 1 }
    for _, key in ipairs(COPY) do out[key] = trip[key] end
    out.entry = { attempts = trip.entry and trip.entry.attempts or 0, inside = trip.entry and trip.entry.inside or nil,
        started = trip.entry and trip.entry.started or nil, jammed = trip.entry and trip.entry.jammed or nil }
    if trip.phaseUntilMs ~= nil then out.phaseLeft = math.max(0, trip.phaseUntilMs - CL.num(now, 0)) end
    return out
end

function CL.restore(data, now)
    if type(data) ~= "table" or data.v ~= 1 or type(data.id) ~= "string" then return nil, "bad_snapshot" end
    local trip = {}
    for _, key in ipairs(COPY) do trip[key] = data[key] end
    trip.entry = data.entry or { attempts = 0 }
    trip.phaseAtMs = now
    if data.phaseLeft ~= nil then trip.phaseUntilMs = now + data.phaseLeft end
    if trip.phase == "done" or trip.phase == "abort" then return nil, "finished" end
    CL.reserve(trip.carKey, trip.id, now)
    return trip
end

function CL.line(kind, trip, extra)
    return "[ALIFE-CARLIFE] " .. kind .. " squad=" .. tostring(trip.squadId or trip.groupId) .. " car=" .. tostring(trip.carId)
        .. (extra ~= nil and (" " .. extra) or "")
end

function CL.exitLine(trip)
    return "[ALIFE-CARLIFE] exit reason=" .. tostring(trip.exitReason) .. " squad=" .. tostring(trip.squadId or trip.groupId)
        .. " car=" .. tostring(trip.carId) .. " mode=" .. tostring(trip.exitMode)
end

return CL
