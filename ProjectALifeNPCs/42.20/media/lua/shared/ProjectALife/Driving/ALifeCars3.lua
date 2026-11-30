ProjectALife = ProjectALife or {}
if ProjectALife.Cars3 then return ProjectALife.Cars3 end

local C3 = {
    data = {
        refuel = { pullPct = 1.5, stationMul = 2, stationReach = 160, liveSlotMs = 30000, liveChance = 0.3, liveGiveUpMs = 240000,
            findMinPct = 20, findMaxPct = 45, boardMinTiles = 8, boardRetryMs = 4000, boardTries = 6 },
        hunter = { minTiles = 600, seats = 4, chance = 0.6, carMul = 1.6, townReach = 260, ttlHours = 10, spawnReach = 70, snapTiles = 40,
            maxCars = 3, fuelFraction = 1 },
            },
    metrics = { pulls = 0, liveFinds = 0, boards = 0, boardRetries = 0, boardGaveUp = 0, mounted = 0, foot = 0, carsMade = 0, carsDropped = 0,
        scoutRadio = 0, scoutNotice = 0, scoutSkipped = 0 },
}
ProjectALife.Cars3 = C3

function C3.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function C3.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function C3.reset()
    C3.metrics = { pulls = 0, liveFinds = 0, boards = 0, boardRetries = 0, boardGaveUp = 0, mounted = 0, foot = 0, carsMade = 0, carsDropped = 0,
        scoutRadio = 0, scoutNotice = 0, scoutSkipped = 0 }
end

function C3.hash(text)
    local c2 = ProjectALife.Cars2
    if c2 ~= nil and type(c2.hash) == "function" then return c2.hash(text) end
    local hash = 17
    local key = tostring(text)
    for index = 1, #key do
        hash = (hash * 131 + string.byte(key, index) + 1) % 1000003
        hash = (hash * hash + 7) % 1000003
    end
    return hash / 1000003
end

function C3.between(low, high, roll)
    local r = C3.num(roll, 0)
    if r < 0 then r = 0 elseif r > 1 then r = 1 end
    return low + (high - low) * r
end

function C3.pullTiles()
    local c2 = ProjectALife.Cars2
    local per = c2 ~= nil and c2.data.fuel.pctPerTile or 0.012
    return C3.data.refuel.pullPct / per
end

function C3.pullOver(q, gain, reach)
    local j = type(q) == "table" and q.cars2 or nil
    if type(j) ~= "table" or not C3.on("cars3_refuel") or j.pulled == true then return nil end
    local trip = q.carTrip
    local left = type(trip) == "table" and (C3.num(trip.total, 0) - C3.num(trip.travelled, 0)) or 0
    if gain >= left - 0.001 and reach >= gain then return nil end
    local stop = reach - C3.pullTiles()
    if stop < 0 then stop = 0 end
    if gain < stop then return nil end
    j.pulled = true
    C3.metrics.pulls = C3.metrics.pulls + 1
    return stop
end

function C3.searchBoost(q, townGap, chance)
    local j = type(q) == "table" and q.cars2 or nil
    if type(j) ~= "table" or j.pulled ~= true or not C3.on("cars3_refuel") then return chance end
    local r = C3.data.refuel
    if townGap == nil or townGap > r.stationReach then return chance end
    local boosted = chance * r.stationMul
    if boosted > 1 then boosted = 1 end
    return boosted
end

function C3.stateAfter()
    if C3.on("cars3_refuel") then return "board" end
    return "drive"
end

function C3.liveFind(q, slot, gap)
    local r = C3.data.refuel
    local c2 = ProjectALife.Cars2
    local far = c2 ~= nil and c2.data.fuel.farScale or 0.25
    local chance = r.liveChance
    if gap ~= nil and gap <= r.stationReach then chance = chance * r.stationMul else chance = chance * far end
    if C3.hash(tostring(q.id) .. "|live|" .. tostring(slot)) >= chance then return nil end
    return C3.between(r.findMinPct, r.findMaxPct, C3.hash(tostring(q.id) .. "|liveamt|" .. tostring(slot)))
end

function C3.boardDecision(f)
    local r = C3.data.refuel
    if type(f) ~= "table" then return "wait", "no_facts" end
    if f.hasDest ~= true or C3.num(f.dist, 0) < r.boardMinTiles then return "arrive", "at_destination" end
    if f.banned == true then return "give_up", "car_banned" end
    if f.crewReady ~= true then
        if C3.num(f.tries, 0) >= r.boardTries then return "give_up", "crew_not_ready" end
        return "wait", "crew_not_ready"
    end
    if f.seatCap == true and C3.num(f.tries, 0) >= r.boardTries then return "give_up", "seat_refused" end
    if C3.num(f.now, 0) < C3.num(f.retryAt, 0) then return "wait", "retry" end
    return "board", "ok"
end

function C3.hunterPlan(f)
    local h = C3.data.hunter
    if type(f) ~= "table" then return { mounted = false, why = "no_facts" } end
    if not C3.on("cars3_hunter_car") then return { mounted = false, why = "off" } end
    if C3.num(f.length, 0) < h.minTiles then return { mounted = false, why = "short" } end
    if f.onRoad ~= true then return { mounted = false, why = "no_road" } end
    if C3.num(f.members, 0) < 1 or C3.num(f.members, 0) > h.seats then return { mounted = false, why = "seats" } end
    if C3.num(f.roll, 1) >= h.chance then return { mounted = false, why = "roll" } end
    local gap = f.townGap
    local tail = 0
    if gap == nil then
        tail = C3.num(f.length, 0) * 0.25
    elseif gap > h.townReach then
        tail = gap - h.townReach
    end
    if tail > C3.num(f.length, 0) * 0.5 then return { mounted = false, why = "wild" } end
    return { mounted = true, mul = h.carMul, tail = tail, inTown = tail == 0 }
end

function C3.hunterHours(length, speed, baseMul, plan)
    local tail = C3.num(plan.tail, 0)
    local carMul = C3.num(plan.mul, 1)
    if tail > length then tail = length end
    return (length - tail) / (speed * baseMul * carMul) + tail / (speed * baseMul)
end

function C3.hunterCarDue(rec, f)
    if type(rec) ~= "table" or type(f) ~= "table" then return false end
    if f.hours >= C3.num(rec.expires, 0) then return f.nearestTiles >= 60 end
    if f.squadAlive == false then return f.nearestTiles >= 60 end
    return false
end

return C3
