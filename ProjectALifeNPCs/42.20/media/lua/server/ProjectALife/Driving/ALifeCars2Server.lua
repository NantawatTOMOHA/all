require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCars2"
require "ProjectALife/Driving/ALifeCarPowerGuard"
require "ProjectALife/Driving/ALifeCarLife"
require "ProjectALife/Driving/ALifeCarOffline"
require "ProjectALife/Offline/ALifeSquadLedger"

ProjectALife = ProjectALife or {}

local C2 = ProjectALife.Cars2
local CO = ProjectALife.CarOffline

local S = {
    world = {},
    flags = {},
    live = {},
    carNotes = {},
    settings = { tickMs = 3000, settlePerTick = 3, campsPerTick = 2, carsPerTick = 2, spawnReach = 70, despawnReach = 110, havenRetryMs = 60000,
        carRetryMs = 15000 },
    nextTickMs = 0,
    cursor = 0,
    metrics = { adopted = 0, refused = 0, settled = 0, settleFailed = 0, camps = 0, havens = 0, upgrades = 0, carsSpawned = 0, carsRemoved = 0,
        cleaned = 0, liveFixes = 0, ticks = 0, carsMoved = 0 },
}
ProjectALife.Cars2Server = S
local W = S.world

function S.log(text)
    print("[ALIFE-CARS2] " .. tostring(text))
end

function W.hours()
    local hours = 0
    if type(getGameTime) == "function" then hours = getGameTime():getWorldAgeHours() end
    return hours
end

function W.roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function W.ledger() return ProjectALife.SquadLedger end

function W.registry() return ProjectALife.ActorRegistry end

function W.players() return CO.world.players() end

function W.squareLoaded(x, y) return CO.world.squareLoaded(x, y) end

function W.nodes()
    local graph = ProjectALife.RoadGraph
    local out = {}
    if graph == nil or graph.built ~= true or type(graph.nodes) ~= "table" then return out end
    for id, node in pairs(graph.nodes) do
        if node.kind == "town" and node.seeded ~= true then out[#out + 1] = { id = id, x = node.x, y = node.y, name = node.name } end
    end
    table.sort(out, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return out
end

function W.route(ax, ay, bx, by)
    local trip = CO.plan(ax, ay, bx, by, 60, "park")
    if trip == nil then return nil end
    return trip.total, trip.destX, trip.destY
end

function W.locked(x, y)
    local locks = ProjectALife.RegionLocks
    return locks ~= nil and type(locks.refuse) == "function" and locks.refuse(x, y) == true
end

function W.car(id) return CO.world.car(id) end

function W.fuelPct(car) return car:getRemainingFuelPercentage() end

function W.pump(car)
    local life = ProjectALife.CarLifeServer
    if life ~= nil and type(life.findPump) == "function" then return life.findPump(car) end
    return nil
end

function W.applyRefuel(car, plan, info)
    local life = ProjectALife.CarLifeServer
    local defaults = life ~= nil and life.defaults or nil
    if defaults ~= nil and type(defaults.applyFix) == "function" then return defaults.applyFix(car, "refuel", plan, info) == true end
    return false
end

function W.inBase(x, y)
    local guard = ProjectALife.CarBaseGuard
    if guard ~= nil and guard.on() and guard.baseNear(x, y) ~= nil then return true end
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and type(fairness.nearBase) == "function" then return fairness.nearBase(x, y) == true end
    return false
end

function S.use(name, ...)
    local fn = W[name]
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

function S.store()
    local persistence = ProjectALife.Persistence
    local value = persistence ~= nil and persistence.bucket("cars2", { camps = {}, cars = {}, seq = 0 }) or nil
    if type(value) ~= "table" then
        S.fallback = S.fallback or { camps = {}, cars = {}, seq = 0 }
        value = S.fallback
    end
    value.camps = type(value.camps) == "table" and value.camps or {}
    value.cars = type(value.cars) == "table" and value.cars or {}
    value.seq = tonumber(value.seq) or 0
    return value
end

function S.dirty()
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function S.reset()
    S.flags, S.fallback, S.cursor, S.nextTickMs = {}, nil, 0, 0
    S.campCursor, S.carCursor = 0, 0
    S.carNotes, S.pick = {}, nil
    S.metrics = { adopted = 0, refused = 0, settled = 0, settleFailed = 0, camps = 0, havens = 0, upgrades = 0, carsSpawned = 0, carsRemoved = 0,
        cleaned = 0, liveFixes = 0, ticks = 0, carsMoved = 0 }
end

function S.unit()
    return S.use("roll") or 0.5
end

function S.applyState(car, roll)
    if not C2.on("cars2_state") then return false end
    local unit = roll or S.unit
    local engine = 100
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        local id = part:getId()
        local condition = C2.partCondition(id, unit)
        part:setCondition(condition)
        local item = part:getInventoryItem()
        if item ~= nil then
            item:setCondition(condition)
            part:doInventoryItemStats(item, part:getMechanicSkillInstaller())
        end
        if id == "Engine" then engine = condition end
        car:transmitPartCondition(part)
        car:transmitPartItem(part)
    end
    local tank = car:getPartById("GasTank")
    if tank ~= nil and tank:getContainerCapacity() > 0 then
        tank:setContainerContentAmount(tank:getContainerCapacity() * C2.fuelFraction(unit))
        car:transmitPartModData(tank)
    end
    ProjectALife.CarPowerGuard.write(car, engine, { owned = true, power = car:getScript():getEngineForce() })
    car:updatePartStats()
    car:updateBulletStats()
    C2.metrics.states = C2.metrics.states + 1
    return true
end

function S.destRefused(x, y)
    local why
    if type(CO.destRefusal) == "function" then why = CO.destRefusal(x, y) end
    if why == nil then return false end
    local pick = S.pick
    if pick ~= nil then pick.refused, pick.why = pick.refused + 1, why end
    return true
end

function S.destRoute(ax, ay, bx, by)
    if type(CO.squareLoaded) == "function" and not CO.squareLoaded(bx, by) and S.destRefused(bx, by) then return nil end
    local tiles, ex, ey = W.route(ax, ay, bx, by)
    if tiles == nil then return nil end
    if ex == nil or ey == nil then ex, ey = bx, by end
    if S.destRefused(ex, ey) then return nil end
    return tiles
end

function S.adopt(carId, crew, origin)
    if not C2.on("cars2_destination") or carId == nil or type(origin) ~= "table" then return nil, "off" end
    local pick = { refused = 0 }
    S.pick = pick
    local dest, why = C2.pickDestination({ origin = origin, nodes = S.use("nodes") or {},
        route = S.coreOn("cars2_dest_square") and S.destRoute or W.route, avoid = W.locked }, S.unit)
    S.pick = nil
    if pick.refused > 0 then
        S.log("car " .. tostring(carId) .. " skipped " .. pick.refused .. " destination with no road square in reach: " .. tostring(pick.why))
    end
    if dest == nil then
        S.metrics.refused = S.metrics.refused + 1
        S.log("car " .. tostring(carId) .. " has no far destination: " .. tostring(why))
        return nil, why
    end
    local hours = S.use("hours") or 0
    C2.pending[carId] = { dest = dest, startHours = hours, day1 = C2.dayOne(hours) }
    S.flags[carId] = { day1 = C2.dayOne(hours), dest = dest }
    if ProjectALife.Cars2Plus ~= nil then ProjectALife.Cars2Plus.relayFlag(carId, S.flags[carId]) end
    S.metrics.adopted = S.metrics.adopted + 1
    S.log("car " .. tostring(carId) .. " heads for " .. tostring(dest.name) .. " " .. math.floor(dest.tiles) .. " tiles away")
    return dest
end

function S.destFor(carId)
    local row = C2.pending[carId]
    if row == nil or not C2.on("cars2_destination") then return nil end
    return { x = row.dest.x, y = row.dest.y }
end

function S.crewRows(q)
    local rows = {}
    local registry = S.use("registry")
    for _, spec in ipairs(q.crew or {}) do
        local record = registry ~= nil and registry.read(spec.uid) or nil
        if record ~= nil and record.lifecycle ~= "dead" then rows[#rows + 1] = record end
    end
    return rows
end

function S.releaseCrew(record, camp, x, y)
    local registry = S.use("registry")
    local read = registry.read(record.uid)
    if read == nil then return false end
    return registry.update(read.uid, read.revision, function(entry)
        entry.worldPosition = { x = x, y = y, z = 0 }
        entry.memory.squadId = nil
        entry.memory.carCrew = nil
        entry.memory.persistent = true
        entry.memory.cars2Camp = camp.id
    end) ~= nil
end

function S.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function S.settle(q)
    local ledger = S.use("ledger")
    local j = q.cars2
    if ledger == nil or type(j) ~= "table" or j.state ~= "exit" then return false, "not_ready" end
    if type(q.lock) == "table" and q.lock.state ~= "offline" then return false, "live" end
    local hours = S.use("hours") or 0
    local rows = S.crewRows(q)
    if #rows == 0 then
        ledger.remove(q.id, q.revision, "cars2_no_crew")
        S.metrics.settleFailed = S.metrics.settleFailed + 1
        return false, "no_crew"
    end
    local store = S.store()
    store.seq = store.seq + 1
    local uids = {}
    for index, record in ipairs(rows) do uids[index] = record.uid end
    local camp = C2.campNew({ id = tostring(q.id) .. ":" .. tostring(store.seq) }, q.x, q.y, hours, uids)
    camp.faction = q.factionId
    camp.why = j.why
    if not ledger.remove(q.id, q.revision, "cars2_settled") then
        S.metrics.settleFailed = S.metrics.settleFailed + 1
        return false, "ledger"
    end
    store.camps[camp.id] = camp
    if q.vehicle ~= nil and q.vehicle.id ~= nil and S.flags[q.vehicle.id] ~= nil and S.coreOn("core_cars2_settle_flag") then
        S.flags[q.vehicle.id] = nil
        local plus = ProjectALife.Cars2Plus
        if plus ~= nil and type(plus.relayFlag) == "function" then plus.relayFlag(q.vehicle.id, nil, true) end
    end
    if q.vehicle ~= nil then
        store.cars[camp.id] = { id = camp.id, x = q.x, y = q.y, snapshot = q.vehicle, hours = hours }
    end
    for _, record in ipairs(rows) do S.releaseCrew(record, camp, q.x, q.y) end
    camp.state = "active"
    S.live[q.id] = nil
    S.metrics.settled = S.metrics.settled + 1
    S.metrics.camps = S.metrics.camps + 1
    if ProjectALife.Cars6Server ~= nil then ProjectALife.Cars6Server.arrive(q.x, q.y, j.why) end
    S.dirty()
    S.log("crew of " .. tostring(q.id) .. " settles at " .. math.floor(q.x) .. "," .. math.floor(q.y) .. " (" .. tostring(j.why) .. ")")
    return camp
end

function S.foundHaven(camp, now)
    if camp.haven ~= nil or now < (camp.havenAt or 0) then return false end
    camp.havenAt = now + S.settings.havenRetryMs
    local havens = ProjectALife.Havens
    local registry = S.use("registry")
    if havens == nil or registry == nil or type(havens.found) ~= "function" then return false end
    if not S.use("squareLoaded", camp.x, camp.y) then return false end
    local records = {}
    for _, uid in ipairs(camp.uids) do
        local record = registry.read(uid)
        if record ~= nil and record.lifecycle ~= "dead" then records[#records + 1] = record end
    end
    if #records == 0 then return false end
    local haven = havens.found("cars2:" .. tostring(camp.id), records, S.use("hours") or 0)
    if haven == nil then return false end
    camp.haven = haven.id
    S.metrics.havens = S.metrics.havens + 1
    S.dirty()
    return true
end

function S.campStep(camp, hours, now)
    if camp.state ~= "active" then return false end
    local id = C2.campAdvance(camp, hours)
    if id ~= nil then
        camp.features = type(camp.features) == "table" and camp.features or {}
        camp.features[id] = hours
        S.metrics.upgrades = S.metrics.upgrades + 1
        S.dirty()
        S.log("camp " .. tostring(camp.id) .. " upgraded: " .. id)
    end
    S.foundHaven(camp, now)
    local plus = ProjectALife.Cars2Plus
    if plus ~= nil and plus.step(camp, hours) then return true end
    return id ~= nil
end

function S.nearestTiles(x, y)
    local best
    for _, p in ipairs(S.use("players") or {}) do
        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
        if best == nil or d < best then best = d end
    end
    return best
end

function W.liveCar(id)
    if type(getCell) ~= "function" or ProjectALife.VehicleList == nil then return nil end
    local cell = getCell()
    local list = cell ~= nil and cell:getVehicles() or nil
    local found
    if list == nil then return nil end
    ProjectALife.VehicleList.eachIn(list, function(car)
        if found == nil and car ~= nil and car:hasModData() == true and car:getModData().ProjectALifeCars2Car == id then found = car end
    end)
    return found
end

function W.spawnCar(rec)
    local car, why = CO.world.createCar(rec.snapshot, rec.x, rec.y, 0, nil, nil)
    if car == nil then return nil, why end
    car:getModData().ProjectALifeCars2Car = rec.id
    return car
end

function W.dropCar(car, rec)
    local snapshot = CO.world.snapshot(car)
    if snapshot ~= nil then rec.snapshot = snapshot end
    return CO.world.removeCar(car)
end

function S.carRefused(rec, why)
    if not S.coreOn("cars2_camp_respot") then return false end
    if why ~= "off_road" and why ~= "off_road_footprint" then return false end
    if type(CO.roadSquare) ~= "function" or type(CO.loadedAround) ~= "function" then return false end
    local key = tostring(rec.id)
    local note = S.carNotes[key]
    local sig, all = CO.loadedAround(rec.x, rec.y)
    local same = note ~= nil and note.why == why
    if same and note.sig == sig then return false end
    local x, y, state = CO.roadSquare(rec.x, rec.y)
    if x ~= nil and state == "moved" then
        S.log("camp car " .. key .. " moved from " .. math.floor(rec.x) .. "," .. math.floor(rec.y) .. " (" .. why .. ") to the road square "
            .. math.floor(x) .. "," .. math.floor(y))
        rec.x, rec.y = x, y
        S.metrics.carsMoved = (S.metrics.carsMoved or 0) + 1
        S.dirty()
        return true
    end
    local final = all == true or (same and note.final == true)
    local tell = not same or (all == true and note.final ~= true)
    S.carNotes[key] = { why = why, sig = sig, final = final }
    if tell then
        local reach = "no road square in reach"
        if all ~= true then reach = reach .. " of the loaded squares" end
        S.log("camp car " .. key .. " not placed at " .. math.floor(rec.x) .. "," .. math.floor(rec.y) .. ": " .. why .. ", " .. reach)
    end
    return false
end

function S.keptForPlayer(live, rec)
    local sweep = ProjectALife.CarSweep
    if sweep == nil or type(sweep.keepForPlayer) ~= "function" or sweep.keepForPlayer(live, "ProjectALifeCars2Car") ~= true then return false end
    S.store().cars[rec.id] = nil
    S.carNotes[tostring(rec.id)] = nil
    S.dirty()
    return true
end

function S.carsOff()
    local sweep = ProjectALife.CarSweep
    return sweep ~= nil and type(sweep.carsOff) == "function" and sweep.carsOff() == true
end

function S.offDrop(car, tag)
    local rec = S.store().cars[tag]
    if rec == nil then return nil end
    if S.keptForPlayer(car, rec) then return false end
    if S.use("dropCar", car, rec) ~= true then return false end
    S.metrics.carsRemoved = S.metrics.carsRemoved + 1
    S.carNotes[tostring(rec.id)] = nil
    S.dirty()
    return true
end

function S.carPresence(rec, gap, now, respot)
    local live = S.use("liveCar", rec.id)
    if live == nil then
        if gap > S.settings.despawnReach then S.carNotes[tostring(rec.id)] = nil end
        if S.carsOff() then return false end
        if gap > S.settings.spawnReach or now < (rec.retryAt or 0) or not S.use("squareLoaded", rec.x, rec.y) then return false end
        rec.retryAt = now + S.settings.carRetryMs
        local car, why = S.use("spawnCar", rec)
        if car ~= nil then
            S.metrics.carsSpawned = S.metrics.carsSpawned + 1
            S.carNotes[tostring(rec.id)] = nil
        elseif respot == true then
            S.carRefused(rec, why)
        end
        return car ~= nil
    end
    if gap > S.settings.despawnReach and S.keptForPlayer(live, rec) then return true end
    if gap > S.settings.despawnReach and S.use("dropCar", live, rec) == true then
        S.metrics.carsRemoved = S.metrics.carsRemoved + 1
        S.dirty()
        return true
    end
    return false
end

function S.carStep(rec, hours, now)
    local gap = S.nearestTiles(rec.x, rec.y)
    if gap == nil then return false end
    if S.carPresence(rec, gap, now or 0, true) then return true end
    if C2.abandonDue(rec, { hours = hours, nearestTiles = gap, inBase = S.use("inBase", rec.x, rec.y) == true }) then
        local store = S.store()
        store.cars[rec.id] = nil
        S.carNotes[tostring(rec.id)] = nil
        S.metrics.cleaned = S.metrics.cleaned + 1
        C2.metrics.abandoned = C2.metrics.abandoned + 1
        S.dirty()
        return true
    end
    return false
end

function S.liveStep(q, now)
    local j = q.cars2
    if type(j) ~= "table" or not C2.on("cars2_fuel") then return false end
    local c3 = ProjectALife.Cars3Server
    if j.state == "board" then return c3 ~= nil and c3.liveBoard(q, now) or false end
    if j.state ~= "fuel_out" and j.state ~= "find_fuel" then return false end
    if type(q.lock) ~= "table" or q.lock.state ~= "live" or q.stage ~= nil or q.vehicle == nil then return false end
    local car = S.use("car", q.vehicle.id)
    if car == nil then return false end
    local pending = S.live[q.id]
    if pending == nil then
        local plan = ProjectALife.CarLife.refuelSource({ fuelPct = S.use("fuelPct", car), canPct = 0, pump = S.use("pump", car) })
        if plan == nil then return c3 ~= nil and c3.liveFind(q, car, now) or false end
        S.live[q.id] = { plan = plan, atMs = now + plan.seconds * 1000 }
        if ProjectALife.AnimRefuel ~= nil then pcall(ProjectALife.AnimRefuel.beginForSquad, q, car, plan, now) end
        return true
    end
    if now < pending.atMs then return false end
    S.live[q.id] = nil
    if ProjectALife.AnimRefuel ~= nil then pcall(ProjectALife.AnimRefuel.finishForSquad, q) end
    if S.use("applyRefuel", car, pending.plan, { id = q.vehicle.id }) ~= true then return false end
    local hours = S.use("hours") or 0
    local ledger = S.use("ledger")
    ledger.update(q.id, q.revision, function(r)
        r.cars2.state, r.cars2.stateHours, r.cars2.searched = c3 ~= nil and ProjectALife.Cars3.stateAfter() or "drive", hours, 0
    end, true)
    S.metrics.liveFixes = S.metrics.liveFixes + 1
    S.log("crew of " .. tostring(q.id) .. " refuels by " .. tostring(pending.plan.source))
    return true
end

function S.ledgerIds(ledger)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("cars2_ids_reuse") ~= true then return ledger.ids() end
    local state = ledger.storage
    local order = type(state) == "table" and state.order or nil
    if type(order) ~= "table" then return ledger.ids() end
    local removed = type(ledger.metrics) == "table" and ledger.metrics.removed or 0
    local memo = S.idsMemo
    if memo ~= nil and memo.order == order and memo.size == #order and memo.sequence == state.sequence
            and memo.removed == removed and memo.uses < 20 then
        memo.uses = memo.uses + 1
        return memo.ids
    end
    memo = { order = order, size = #order, sequence = state.sequence, removed = removed, uses = 0, ids = ledger.ids() }
    S.idsMemo = memo
    return memo.ids
end

function S.tick(now)
    now = now or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if now < S.nextTickMs then return 0 end
    S.nextTickMs = now + S.settings.tickMs
    if not (C2.on("cars2_camp") or C2.on("cars2_fuel")) then return 0 end
    S.metrics.ticks = S.metrics.ticks + 1
    local work = 0
    local hours = S.use("hours") or 0
    local ledger = S.use("ledger")
    if ledger ~= nil then
        local ids = S.ledgerIds(ledger)
        local count = #ids
        local budget = S.settings.settlePerTick
        for _ = 1, math.min(count, 12) do
            S.cursor = S.cursor % math.max(1, count) + 1
            local q = ledger.peek(ids[S.cursor])
            if q ~= nil and type(q.cars2) == "table" then
                if q.cars2.state == "exit" and C2.on("cars2_camp") then
                    if S.settle(q) then work = work + 1 end
                    budget = budget - 1
                elseif S.liveStep(q, now) then
                    work = work + 1
                end
                if budget <= 0 then break end
            end
        end
    end
    if C2.on("cars2_camp") then
        local store = S.store()
        local seen, index, resume = 0, 0, S.campCursor or 0
        local wrapped = true
        for _, camp in pairs(store.camps) do
            if camp.state == "active" then
                index = index + 1
                if index > resume then
                    if seen >= S.settings.campsPerTick then
                        wrapped = false
                        break
                    end
                    seen = seen + 1
                    S.campCursor = index
                    if S.campStep(camp, hours, now) then work = work + 1 end
                end
            end
        end
        if wrapped then S.campCursor = 0 end
        seen, index, resume, wrapped = 0, 0, S.carCursor or 0, true
        for _, rec in pairs(store.cars) do
            index = index + 1
            if index > resume then
                if seen >= S.settings.carsPerTick then
                    wrapped = false
                    break
                end
                seen = seen + 1
                S.carCursor = index
                if S.carStep(rec, hours, now) then work = work + 1 end
            end
        end
        if wrapped then S.carCursor = 0 end
    end
    return work
end

function S.serverTick()
    if ProjectALife.MpGate.clientStops() then return end
    local handlers = ProjectALife.Handlers
    local ok, err
    if handlers ~= nil and type(handlers.latchedCall) == "function" then
        ok, err = handlers.latchedCall("ALifeCars2Server.tick", S.tick)
    else
        ok, err = pcall(S.tick)
    end
    if not ok then S.log("tick error " .. tostring(err)) end
    local probe = ProjectALife.Profiler
    local began = probe ~= nil and probe.on and probe.nowMs() or nil
    local c3 = ProjectALife.Cars3Server
    if c3 ~= nil then pcall(c3.tick) end
    if began ~= nil then probe.tickSpan("cars", "cars3", began) began = probe.nowMs() end
    local c4 = ProjectALife.Cars4Server
    if c4 ~= nil then pcall(c4.tick) end
    if began ~= nil then probe.tickSpan("cars", "cars4", began) began = probe.nowMs() end
    local c6 = ProjectALife.Cars6Server
    if c6 ~= nil then pcall(c6.tick) end
    if began ~= nil then probe.tickSpan("cars", "cars6", began) end
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnTick", "ALifeCars2Server", S.serverTick, { safe = true })
else
    Events.OnTick.Add(S.serverTick)
end

return S
