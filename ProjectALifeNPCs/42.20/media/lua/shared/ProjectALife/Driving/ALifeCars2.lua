ProjectALife = ProjectALife or {}
if ProjectALife.Cars2 then return ProjectALife.Cars2 end

local C2 = {
    data = {
        state = { conditionMin = 15, conditionMax = 45, engineFloor = 35, tyreFloor = 25, batteryFloor = 40, fuelMinPct = 3, fuelMaxPct = 12 },
        destination = { minTiles = 800, maxTiles = 4000, maxRouteTiles = 5500, tries = 8, kmh = 55, minSpawnGap = 60 },
        day = { oneHours = 24, hornLater = false, aggressive = "reckless", calm = "normal" },
        horn = { range = 26, coneDot = 0.8, minKmh = 6, holdMs = 450, gapMs = 3500, scanMs = 400, minZombies = 1 },
        fuel = { pctPerTile = 0.012, emptyPct = 0.5, searchRadius = 160, giveUpHours = 6, chancePerHour = 0.4, farScale = 0.25,
            findMinPct = 20, findMaxPct = 45, liveRefuelMs = 20000, liveReach = 80 },
        camp = { abandonDays = 5, farTiles = 160, baseTiles = 60, upgradeGapHours = 20, firstGapHours = 6,
            levels = { "stash", "barricade", "bed", "light" } },
        runOver = { holdMs = 2500, passMs = 10000 },
        ask = { visible = 4, giveRep = 5, refuseRep = -10, minRep = -20, giveChance = 0.7, giveFuelPct = 20 },
    },
    pending = {},
    metrics = { states = 0, picked = 0, rejected = 0, horns = 0, fuelOuts = 0, finds = 0, giveUps = 0, arrivals = 0, upgrades = 0, abandoned = 0 },
}
ProjectALife.Cars2 = C2

C2.askRows = {
    { id = "fuel", min = -5, note = "asks the player for fuel" },
    { id = "ride", min = 0, note = "asks for a ride toward the destination" },
    { id = "jump", min = -5, note = "asks for a jump start" },
    { id = "repair", min = 5, note = "asks for a repair" },
    { id = "directions", min = -20, note = "asks which way a town is" },
    { id = "trade", min = 0, note = "offers a supply for fuel" },
}

function C2.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C2.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function C2.clamp(value, low, high)
    value = C2.num(value, low)
    if value < low then return low end
    if value > high then return high end
    return value
end

function C2.reset()
    C2.pending = {}
    C2.metrics = { states = 0, picked = 0, rejected = 0, horns = 0, fuelOuts = 0, finds = 0, giveUps = 0, arrivals = 0, upgrades = 0, abandoned = 0 }
end

function C2.hash(text)
    local hash = 17
    local key = tostring(text)
    for index = 1, #key do
        hash = (hash * 131 + string.byte(key, index) + 1) % 1000003
        hash = (hash * hash + 7) % 1000003
    end
    return hash / 1000003
end

function C2.between(low, high, roll)
    return low + (high - low) * C2.clamp(roll, 0, 1)
end

function C2.partCondition(id, roll)
    local s = C2.data.state
    local value = C2.between(s.conditionMin, s.conditionMax, roll())
    local name = tostring(id)
    if name == "Engine" and value < s.engineFloor then value = s.engineFloor end
    if string.sub(name, 1, 4) == "Tire" and value < s.tyreFloor then value = s.tyreFloor end
    if name == "Battery" and value < s.batteryFloor then value = s.batteryFloor end
    return math.floor(value)
end

function C2.fuelFraction(roll)
    local s = C2.data.state
    return C2.between(s.fuelMinPct, s.fuelMaxPct, roll()) / 100
end

function C2.pickDestination(f, roll)
    local d = C2.data.destination
    local pool = {}
    if type(f) ~= "table" or type(f.origin) ~= "table" then return nil, "no_origin" end
    for _, node in ipairs(f.nodes or {}) do
        local dx, dy = node.x - f.origin.x, node.y - f.origin.y
        local gap = math.sqrt(dx * dx + dy * dy)
        if gap >= d.minTiles and gap <= d.maxTiles and not (type(f.avoid) == "function" and f.avoid(node.x, node.y) == true) then
            pool[#pool + 1] = { node = node, gap = gap }
        end
    end
    if #pool == 0 then return nil, "no_node_in_band" end
    local tries = 0
    while #pool > 0 and tries < d.tries do
        tries = tries + 1
        local index = math.floor(C2.clamp(roll(), 0, 0.999999) * #pool) + 1
        local row = table.remove(pool, index)
        local tiles = type(f.route) == "function" and f.route(f.origin.x, f.origin.y, row.node.x, row.node.y) or nil
        if tiles ~= nil and tiles <= d.maxRouteTiles then
            C2.metrics.picked = C2.metrics.picked + 1
            return { id = row.node.id, x = row.node.x, y = row.node.y, name = row.node.name, tiles = tiles, straight = row.gap }
        end
        C2.metrics.rejected = C2.metrics.rejected + 1
    end
    return nil, "unreachable"
end

function C2.dayOne(hours)
    return C2.num(hours, 0) < C2.data.day.oneHours
end

function C2.styleFor(hours)
    if C2.dayOne(hours) then return C2.data.day.aggressive end
    return C2.data.day.calm
end

function C2.ahead(x, y, hx, hy, rows, range)
    local h = C2.data.horn
    local reach = range or h.range
    local length = math.sqrt(hx * hx + hy * hy)
    if length < 0.0001 then return 0, nil end
    hx, hy = hx / length, hy / length
    local count, nearest = 0, nil
    for _, row in ipairs(rows or {}) do
        local dx, dy = row.x - x, row.y - y
        local gap = math.sqrt(dx * dx + dy * dy)
        if gap <= reach and gap > 0.5 and (dx * hx + dy * hy) / gap >= h.coneDot then
            count = count + 1
            if nearest == nil or gap < nearest then nearest = gap end
        end
    end
    return count, nearest
end

function C2.hornDecision(f)
    local h, d = C2.data.horn, C2.data.day
    if type(f) ~= "table" then return nil, "no_facts" end
    local allowed = C2.dayOne(f.hours) or d.hornLater == true
    if f.hornOn == true then
        if not allowed or C2.num(f.zombies, 0) < h.minZombies or C2.num(f.now, 0) - C2.num(f.startedAt, 0) >= h.holdMs then return "stop", "done" end
        return nil, "sounding"
    end
    if not allowed then return nil, "day_over" end
    if C2.num(f.zombies, 0) < h.minZombies then return nil, "clear" end
    if C2.num(f.speedKmh, 0) < h.minKmh then return nil, "slow" end
    if C2.num(f.now, 0) - C2.num(f.lastAt, -1e9) < h.gapMs then return nil, "gap" end
    return "start", "zombies_ahead"
end

function C2.tilesPerPct()
    return 1 / C2.data.fuel.pctPerTile
end

function C2.range(fraction)
    local f = C2.data.fuel
    return math.max(0, C2.num(fraction, 0) * 100 - f.emptyPct) / f.pctPerTile
end

function C2.limit(q, gain)
    local j = q.cars2
    if type(j) ~= "table" or j.state ~= "drive" or type(q.vehicle) ~= "table" or q.vehicle.fuel == nil then return gain, nil end
    if not C2.on("cars2_fuel") then return gain, nil end
    local f = C2.data.fuel
    local reach = C2.range(q.vehicle.fuel)
    local c3 = ProjectALife.Cars3
    local pulled = c3 ~= nil and c3.pullOver(q, gain, reach) or nil
    if pulled ~= nil then
        q.vehicle.fuel = q.vehicle.fuel - pulled * f.pctPerTile / 100
        return pulled, "fuel_out"
    end
    if gain >= reach then
        q.vehicle.fuel = f.emptyPct / 100
        return reach, "fuel_out"
    end
    q.vehicle.fuel = q.vehicle.fuel - gain * f.pctPerTile / 100
    return gain, nil
end

function C2.attach(q, args)
    if type(args) ~= "table" or args.carId == nil then return false end
    local row = C2.pending[args.carId]
    if row == nil then return false end
    C2.pending[args.carId] = nil
    q.cars2 = { state = "drive", dest = row.dest, startHours = row.startHours, day1 = row.day1 == true, finds = 0, searched = 0 }
    return true
end

function C2.fuelOut(q, hours)
    local j = q.cars2
    if type(j) ~= "table" then return false end
    j.state, j.stateHours, j.searched = "fuel_out", hours, 0
    C2.metrics.fuelOuts = C2.metrics.fuelOuts + 1
    return true
end

function C2.arrived(q, hours)
    local j = q.cars2
    if type(j) ~= "table" then return false end
    j.state, j.stateHours, j.why = "exit", hours, "arrived"
    C2.metrics.arrivals = C2.metrics.arrivals + 1
    return true
end

function C2.searchChance(q, townGap)
    local f = C2.data.fuel
    local chance = f.chancePerHour
    if townGap == nil or townGap > f.searchRadius then chance = chance * f.farScale end
    local c3 = ProjectALife.Cars3
    if c3 ~= nil then chance = c3.searchBoost(q, townGap, chance) end
    return C2.clamp(chance, 0, 1)
end

function C2.townGap(q)
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.nearest) ~= "function" then return nil end
    local id, gap = graph.nearest(q.x, q.y, "town")
    if id == nil then return nil end
    return gap
end

function C2.findFuel(q, hours, elapsed, gap)
    local j, f = q.cars2, C2.data.fuel
    j.searched = C2.num(j.searched, 0) + math.max(0, C2.num(elapsed, 0))
    local slot = math.floor(j.searched * 2)
    local roll = C2.hash(tostring(q.id) .. "|find|" .. tostring(j.finds) .. "|" .. tostring(slot))
    local chance = C2.searchChance(q, gap)
    local perSlot = 1 - (1 - chance) ^ 0.5
    if slot > C2.num(j.slotsRolled, 0) then
        j.slotsRolled = slot
        if roll < perSlot then
            local pct = C2.between(f.findMinPct, f.findMaxPct, C2.hash(tostring(q.id) .. "|amount|" .. tostring(j.finds)))
            q.vehicle.fuel = math.min(1, C2.num(q.vehicle.fuel, 0) + pct / 100)
            j.finds, j.state, j.stateHours, j.searched, j.slotsRolled, j.pulled = j.finds + 1, "drive", hours, 0, 0, nil
            C2.metrics.finds = C2.metrics.finds + 1
            return "found"
        end
    end
    if j.searched >= f.giveUpHours then
        j.state, j.stateHours, j.why = "exit", hours, "no_fuel"
        C2.metrics.giveUps = C2.metrics.giveUps + 1
        return "gave_up"
    end
    return "searching"
end

function C2.resume(q, hours)
    local j = q.cars2
    local CO = ProjectALife.CarOffline
    local dest = j.dest
    if CO == nil or type(dest) ~= "table" or type(q.carTrip) ~= "table" then return nil end
    local trip = CO.plan(q.x, q.y, dest.x, dest.y, q.carTrip.speedKmh, "park")
    if trip == nil then
        C2.arrived(q, hours)
        return "arrived"
    end
    q.carTrip = trip
    q.task = { kind = "car_trip", label = "driving", dest = trip.nodes[#trip.nodes] }
    return "resumed"
end

function C2.service(q, hours, elapsed)
    local j = q.cars2
    if type(j) ~= "table" or type(q.lock) == "table" and q.lock.state ~= "offline" then return nil end
    if not C2.on("cars2_fuel") then return nil end
    if j.state == "fuel_out" then
        j.state, j.searched, j.slotsRolled = "find_fuel", 0, 0
        return "searching"
    end
    if j.state == "board" then
        j.state, j.stateHours, j.pulled = "drive", hours, nil
        return C2.resume(q, hours)
    end
    if j.state == "find_fuel" then
        local result = C2.findFuel(q, hours, elapsed, C2.townGap(q))
        if result == "found" then return C2.resume(q, hours) end
        return result
    end
    if j.state == "drive" and type(q.carTrip) == "table" and q.carTrip.done == true then
        local dest = j.dest
        if type(dest) == "table" and (dest.x - q.x) ^ 2 + (dest.y - q.y) ^ 2 > 64 then return C2.resume(q, hours) end
        C2.arrived(q, hours)
        return "arrived"
    end
    return nil
end

function C2.campNew(j, x, y, hours, uids)
    return { id = "camp:" .. tostring(j.id), x = x, y = y, founded = hours, lastUpgrade = hours, level = 0, state = "pending", uids = uids or {} }
end

function C2.campDue(camp, hours)
    local c = C2.data.camp
    local levels = c.levels
    if camp.level >= #levels then return nil end
    local gap = camp.level == 0 and c.firstGapHours or c.upgradeGapHours
    if hours - camp.lastUpgrade < gap then return nil end
    return levels[camp.level + 1]
end

function C2.campAdvance(camp, hours)
    local id = C2.campDue(camp, hours)
    if id == nil then return nil end
    camp.level = camp.level + 1
    camp.lastUpgrade = hours
    C2.metrics.upgrades = C2.metrics.upgrades + 1
    return id
end

function C2.abandonDue(rec, f)
    local c = C2.data.camp
    if type(rec) ~= "table" or type(f) ~= "table" then return false end
    if f.inBase == true then return false end
    if C2.num(f.nearestTiles, 0) < c.farTiles then return false end
    if C2.num(f.nearestTiles, 0) < c.baseTiles then return false end
    return C2.num(f.hours, 0) - C2.num(rec.hours, 0) >= c.abandonDays * 24
end

function C2.askVisible(f)
    local a = C2.data.ask
    local rows = {}
    if type(f) ~= "table" or f.hostile == true or C2.num(f.rep, 0) < a.minRep then return rows end
    for _, row in ipairs(C2.askRows) do
        if C2.num(f.rep, 0) >= row.min and not (f.asked ~= nil and f.asked[row.id] == true) then
            if row.id ~= "fuel" or C2.num(f.fuel, 1) <= 0.25 then rows[#rows + 1] = row.id end
        end
        if #rows >= a.visible then break end
    end
    return rows
end

function C2.askOutcome(id, f, roll)
    local a = C2.data.ask
    if f.hostile == true or C2.num(f.rep, 0) < a.minRep then return { result = "refuse", rep = 0 } end
    if id == "fuel" then
        if f.hasCan == true and roll < a.giveChance then return { result = "give", rep = a.giveRep, fuelPct = a.giveFuelPct, item = "jerry_can" } end
        if f.carNear == true and roll < a.giveChance then return { result = "siphon", rep = a.giveRep, fuelPct = a.giveFuelPct } end
        return { result = "refuse", rep = a.refuseRep }
    end
    if id == "ride" then return { result = "task", task = "give_ride", rep = 0 } end
    if id == "jump" then return { result = f.carNear == true and "task" or "refuse", task = "jump_start", rep = 0 } end
    if id == "repair" then return { result = "task", task = "repair", rep = 0 } end
    if id == "directions" then return { result = "info", rep = 0 } end
    return { result = "trade", rep = 0 }
end

return C2
