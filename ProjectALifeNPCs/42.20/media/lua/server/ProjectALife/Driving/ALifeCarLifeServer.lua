require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Driving/ALifeCarLife"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarHullHealth"

ProjectALife = ProjectALife or {}

local CL = ProjectALife.CarLife
local List = ProjectALife.VehicleList

local S = {
    trips = {}, byGroup = {}, refused = {}, rollAt = {}, adapters = {}, defaults = {}, steps = {},
    groupRows = {}, carRows = {}, cursor = 1, nextTickMs = 0, nextGroupMs = 0, nextCarMs = 0, optAt = 0,
    settings = {
        tickMs = 500, beatMs = 500, groupScanMs = 5000, rollGroups = 2, tripCap = 6, doorReach = 3.2, walkRetryMs = 1500,
        walkStalls = 8, footStayMs = 90000, footReach = 25, parkReach = 14, arriveReach = 14, pumpScan = 12, fireRange = 35, fireBeatMs = 700, exitHoldTiles = 8, passHoldTiles = 10,
        playerCarHours = 72, cruiseKmh = 60, siphonWalk = 0.8, outpostMinTiles = 150, talkReach = 10, targetReach = 45, finalTiles = 120,
    },
    eligibleActivity = { travel = true, patrol_route = true, scavenge = true, return_base = true, establish_haven = true },
    metrics = { ticks = 0, started = 0, refused = 0, refusedBy = {}, finished = 0, shots = 0, fixes = 0, resumed = 0 },
}
ProjectALife.CarLifeServer = S

function S.reset()
    S.trips, S.byGroup, S.refused, S.rollAt = {}, {}, {}, {}
    S.groupRows, S.carRows, S.cursor = {}, {}, 1
    S.nextTickMs, S.nextGroupMs, S.nextCarMs, S.optAt, S.optCache = 0, 0, 0, 0, nil
    S.metrics = { ticks = 0, started = 0, refused = 0, refusedBy = {}, finished = 0, shots = 0, fixes = 0, resumed = 0 }
end

function S.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function S.use(name, ...)
    local adapter = S.adapters[name]
    if type(adapter) == "function" then return adapter(...) end
    local default = S.defaults[name]
    if type(default) == "function" then return default(...) end
    return nil
end

function S.now()
    return S.use("now") or 0
end

function S.log(line)
    S.use("log", line)
end

function S.refuse(reason)
    S.metrics.refused = S.metrics.refused + 1
    S.metrics.refusedBy[reason] = (S.metrics.refusedBy[reason] or 0) + 1
    return nil, reason
end

function S.options(now)
    if S.optCache == nil or now >= S.optAt then
        S.optCache = S.use("options") or CL.opts()
        S.optAt = now + 1000
    end
    return S.optCache
end

function S.dist(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function S.defaults.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.defaults.log(line)
    print(line)
end

function S.defaults.authoritative()
    if type(isClient) == "function" and isClient() then
        return ProjectALife.MpGate.hostRuns()
    end
    return true
end

function S.defaults.options()
    return CL.opts()
end

function S.defaults.hours()
    if type(getGameTime) ~= "function" then return 0 end
    return getGameTime():getWorldAgeHours()
end

function S.defaults.raining()
    if type(getClimateManager) ~= "function" then return false end
    return getClimateManager():getRainIntensity() > 0.2
end

function S.defaults.night()
    if type(getGameTime) ~= "function" then return false end
    local hour = getGameTime():getTimeOfDay()
    return hour >= 20 or hour < 6
end

function S.defaults.players()
    local out = {}
    if type(getOnlinePlayers) ~= "function" then return out end
    local list = getOnlinePlayers()
    if list == nil then return out end
    for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
    return out
end

function S.defaults.registry()
    return ProjectALife.ActorRegistry
end

function S.defaults.shell(uid, generation)
    local demo = ProjectALife.DrivingDemo
    if demo == nil or type(demo.findNpc) ~= "function" then return nil end
    local read, shell = pcall(demo.findNpc, uid, generation)
    if read then return shell end
    return nil
end

function S.defaults.car(id)
    if type(getVehicleById) ~= "function" then return nil end
    local read, car = pcall(getVehicleById, id)
    if read then return car end
    return nil
end

function S.defaults.owner()
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.owner) == "function" then return server.owner() end
    return nil
end

function S.collect(record)
    local memory = record.memory
    if record.lifecycle ~= "active" or type(memory) ~= "table" or memory.groupId == nil then return false end
    local id = tostring(memory.groupId)
    local scan = S.scan
    local group = scan.byId[id]
    if group == nil then
        group = { id = id, squadId = memory.squadId, members = {}, calm = true, excluded = false, faction = record.factionId }
        scan.byId[id] = group
        scan.order[#scan.order + 1] = group
    end
    local activity = record.activity
    if activity == "combat" or activity == "attacking" or activity == "fleeing" or activity == "warning" then group.calm = false end
    if memory.outpostSquadId ~= nil or memory.outpostId ~= nil or memory.garrisonPost ~= nil or memory.visit ~= nil or memory.guest ~= nil
            or memory.admin ~= nil or memory.companion ~= nil or memory.sessionOnly == true or memory.arrivalCarKey ~= nil
            or memory.nightCamp == true or memory.activityId == "hold" then
        group.excluded = true
    end
    local leader = #group.members == 0 or tonumber(memory.groupIndex) == 1
    if leader then
        group.x, group.y = record.worldPosition and record.worldPosition.x, record.worldPosition and record.worldPosition.y
        group.activity = memory.activityId
        group.traveler = memory.carTraveler == true
    end
    if memory.carLife ~= nil then group.carLife = memory.carLife end
    local skill = ProjectALife.DriverSkill
    group.members[#group.members + 1] = { uid = record.uid, generation = record.generation, leader = leader,
        drive = skill ~= nil and skill.of(record.uid) or 0.5, tags = { mechanic = memory.stanceRole == "mechanic" },
        medic = memory.stanceRole == "medic", armed = memory.armed == true }
    return false
end

function S.defaults.groups()
    local registry = S.use("registry")
    if registry == nil or type(registry.each) ~= "function" then return {} end
    S.scan = { byId = {}, order = {} }
    registry.each(S.collect)
    local rows = S.scan.order
    S.scan = nil
    return rows
end

function S.defaults.cars()
    local out = {}
    if type(getCell) ~= "function" then return out end
    S.carScan = out
    List.each(getCell(), S.keepCar)
    S.carScan = nil
    return out
end

function S.keepCar(car)
    if car == nil or S.carScan == nil then return end
    if car:getDriver() ~= nil then return end
    local rows = S.carScan
    rows[#rows + 1] = { id = car:getId(), x = car:getX(), y = car:getY(), z = car:getZ() }
end

function S.defaults.seatCount(car)
    local seats = 0
    for seat = 0, car:getMaxPassengers() - 1 do
        if car:isSeatInstalled(seat) then seats = seats + 1 end
    end
    return seats
end

function S.defaults.doorPoint(car, seat)
    local entry = ProjectALife.DrivingEntry
    if entry == nil or type(entry.point) ~= "function" then return nil end
    local read, point = pcall(entry.point, car, seat)
    if not read or type(point) ~= "table" then return nil end
    return { x = point.x, y = point.y, z = 0 }
end

function S.defaults.walk(member, x, y, pace)
    local movement = ProjectALife.Movement
    if movement == nil or type(movement.begin) ~= "function" or member.actor == nil or member.shell == nil then return nil end
    return movement.begin(member.actor, member.shell, { x = x, y = y, z = 0 }, { pace = pace or "run", tolerance = 1.0,
        timeoutMs = 9000, entranceClaim = false, doorsOnly = false })
end

function S.defaults.noise(x, y, radius)
    if type(addSound) ~= "function" then return end
    addSound(nil, math.floor(x), math.floor(y), 0, radius, radius)
end

function S.defaults.hostiles(shell, reach)
    local x, y = shell:getX(), shell:getY()
    local players, zombies, nearest = 0, 0, nil
    for _, player in ipairs(S.use("players")) do
        if not player:isDead() then
            local gap = S.dist(x, y, player:getX(), player:getY())
            if gap <= reach then
                players = players + 1
                if nearest == nil or gap < nearest.gap then nearest = { x = player:getX(), y = player:getY(), gap = gap } end
            end
        end
    end
    local withdraw = ProjectALife.ModuleWithdraw
    if withdraw ~= nil and type(withdraw.countCrowd) == "function" then
        zombies = tonumber(withdraw.countCrowd(shell, math.min(reach, 8), 40)) or 0
    end
    return players, zombies, nearest
end

function S.defaults.sites(x, y)
    local out = {}
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.nodes) ~= "table" then return out end
    for id, node in pairs(graph.nodes) do
        if node.kind == "town" then
            out[#out + 1] = { kind = "settlement", id = id, x = node.x, y = node.y, name = node.name, tiles = S.dist(x, y, node.x, node.y) }
        end
    end
    for _, player in ipairs(S.use("players")) do
        out[#out + 1] = { kind = "player_area", x = player:getX(), y = player:getY(), tiles = S.dist(x, y, player:getX(), player:getY()) }
    end
    return out
end

function S.siteSpot(site)
    local offline = ProjectALife.CarOffline
    if site.kind ~= "settlement" or offline == nil or type(offline.destSpot) ~= "function" or not S.coreOn("carlife_dest_road") then
        return { x = site.x, y = site.y }
    end
    local x, y, state = offline.destSpot(site.x, site.y)
    if x == nil then return nil, state end
    local spot = { x = x, y = y, state = state }
    if x ~= site.x or y ~= site.y then spot.node = site.id end
    return spot
end

function S.defaults.route(sx, sy, dx, dy, skip)
    local graph = ProjectALife.RoadGraph
    if graph == nil or graph.built ~= true or type(graph.nearest) ~= "function" then return nil end
    local from, to = graph.nearest(sx, sy), graph.nearest(dx, dy)
    if from == nil or to == nil then return nil end
    local chain = graph.route(from, to)
    if chain == nil then return nil end
    local points = { { x = sx, y = sy } }
    for _, id in ipairs(chain) do
        local node = graph.nodes[id]
        if node ~= nil and (skip == nil or id ~= skip) then points[#points + 1] = { x = node.x, y = node.y } end
    end
    points[#points + 1] = { x = dx, y = dy }
    local tiles = 0
    for index = 2, #points do tiles = tiles + S.dist(points[index - 1].x, points[index - 1].y, points[index].x, points[index].y) end
    return points, tiles
end

function S.defaults.urban(x, y)
    local graph = ProjectALife.RoadGraph
    local facts = {}
    if graph ~= nil and graph.built == true and type(graph.nearest) == "function" then
        local id, gap = graph.nearest(x, y, "town")
        if id ~= nil then facts.townDist = gap end
    end
    if type(getCell) == "function" then
        local rooms, probes = 0, 0
        local cell = getCell()
        for dx = -8, 8, 8 do
            for dy = -8, 8, 8 do
                local square = cell:getGridSquare(math.floor(x) + dx, math.floor(y) + dy, 0)
                probes = probes + 1
                if square ~= nil and square:getRoom() ~= nil then rooms = rooms + 1 end
            end
        end
        facts.roomShare = rooms / math.max(1, probes) * 2
    end
    return CL.isUrban(facts)
end

function S.urbanProbe(x, y)
    return S.use("urban", x, y) == true
end

function S.partCondition(car, id)
    local part = car:getPartById(id)
    if part == nil then return nil end
    return part:getCondition()
end

function S.defaults.carInfo(car, trip)
    local info = { id = car:getId(), key = tostring(car:getId()), x = car:getX(), y = car:getY(), z = car:getZ(),
        occupied = car:getDriver() ~= nil, upright = true, seats = S.use("seatCount", car), unlocked = false,
        keysInIgnition = car:isKeysInIgnition(), hotwired = car:isHotwired(), speedKmh = car:getCurrentSpeedKmHour(),
        wrecked = car:isBurntOrSmashed(), fuelPct = car:getRemainingFuelPercentage(), battery = car:getBatteryCharge(),
        engine = S.partCondition(car, "Engine") or 100, tyresBad = 0, carClass = "sedan" }
    local mode = ProjectALife.DrivingCarMode
    info.playerCar = mode ~= nil and type(mode.player) == "function" and mode.player(info.id) == true
    if car:hasModData() then
        local data = car:getModData()
        if data.ProjectALifePlayerAt ~= nil and S.use("hours") - data.ProjectALifePlayerAt < S.settings.playerCarHours then info.playerCar = true end
        local tag = data.ProjectALifeCarLife
        if type(tag) == "table" then info.tag = tag.key end
        if data.ProjectALifeCarOffline ~= nil then info.playerCar = true end
    end
    local script = car:getScript()
    local name = script ~= nil and string.lower(tostring(script:getName())) or ""
    if string.find(name, "police", 1, true) then info.carClass = "interceptor"
    elseif string.find(name, "van", 1, true) then info.carClass = "van"
    elseif string.find(name, "truck", 1, true) or string.find(name, "pickup", 1, true) then info.carClass = "truck" end
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        local id = part:getId()
        local door = part:getDoor()
        if door ~= nil and string.find(id, "Door", 1, true) == 1 and (not door:isLocked() or door:isOpen()) then info.unlocked = true end
        local window = part:getWindow()
        if window ~= nil and window:isDestroyed() then info.unlocked = true end
        if string.find(id, "Tire", 1, true) == 1 and (part:getInventoryItem() == nil or part:getCondition() <= 10) then
            info.tyresBad = info.tyresBad + 1
        end
    end
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.read(car)
    if pool then info.engine = pool.current <= 0 and 0 or 100 end
    if trip ~= nil then
        info.keyOwned = trip.keyOwned == true
        for _, member in ipairs(S.members(trip)) do
            if member.shell ~= nil and member.shell:getInventory():haveThisKeyId(car:getKeyId()) then info.keyOwned = true end
        end
    end
    return info
end

function S.members(trip)
    local out = {}
    local registry = S.use("registry")
    for _, spec in ipairs(trip.crew) do
        local actor = registry ~= nil and registry.read(spec.uid) or nil
        local shell = nil
        if actor == nil or actor.lifecycle ~= "dormant" or not S.coreOn("core_carlife_members_dormant") then shell = S.use("shell", spec.uid, spec.generation) end
        local row = { uid = spec.uid, generation = spec.generation, seat = spec.seat, actor = actor, shell = shell, dead = false, hp = 1 }
        if actor == nil or actor.lifecycle == "dead" or shell == nil then row.dead = actor == nil or actor.lifecycle == "dead" end
        if shell ~= nil then
            row.x, row.y = shell:getX(), shell:getY()
            if shell:isDead() then row.dead = true end
        end
        local meta = trip.meta ~= nil and trip.meta[spec.uid] or nil
        if meta ~= nil then row.medic, row.armed, row.tags = meta.medic, meta.armed, meta.tags end
        out[#out + 1] = row
    end
    return out
end

function S.alive(rows)
    local out = {}
    for _, row in ipairs(rows) do
        if not row.dead and row.shell ~= nil then out[#out + 1] = row end
    end
    return out
end

function S.threatNear(trip, rows, reach)
    for _, row in ipairs(rows) do
        if row.shell ~= nil and not row.dead then
            local players, zombies = S.use("hostiles", row.shell, reach or CL.settings.abortThreatTiles)
            if (players or 0) > 0 or (zombies or 0) > 0 then return true end
        end
    end
    return false
end

function S.nearestCar(row)
    local best, bestGap
    for _, car in ipairs(S.carRows) do
        local gap = S.dist(row.x, row.y, car.x, car.y)
        if bestGap == nil or gap < bestGap then best, bestGap = car, gap end
    end
    return best, bestGap
end

function S.roll(now, opts)
    local rows = S.groupRows
    local total = #rows
    if total == 0 or #S.carRows == 0 then return 0 end
    local count, work = 0, 0
    for _ = 1, total do
        if S.cursor > total then S.cursor = 1 end
        local row = rows[S.cursor]
        S.cursor = S.cursor + 1
        if S.byGroup[row.id] == nil and row.x ~= nil and S.eligibleActivity[row.activity] == true and (S.rollAt[row.id] or 0) <= now then
            count = count + 1
            S.rollAt[row.id] = now + CL.settings.rollMs
            local carRow, gap = S.nearestCar(row)
            if carRow ~= nil and gap <= CL.settings.noticeReach then
                work = work + S.consider(row, carRow, gap, now, opts)
            end
            if count >= S.settings.rollGroups then break end
        end
    end
    return work
end

function S.consider(row, carRow, gap, now, opts)
    local car = S.use("car", carRow.id)
    if car == nil then return 0 end
    local info = S.use("carInfo", car, nil)
    local f = { opts = opts, calm = row.calm, excluded = row.excluded, carOccupied = info.occupied, carUpright = info.upright,
        playerCar = info.playerCar, inBase = S.use("inBase", info.x, info.y) == true, seats = info.seats, crewSize = #row.members,
        carKey = info.key, now = now, distance = gap, faction = row.faction, carClass = info.carClass,
        refusedUntil = S.refused[row.id .. "|" .. info.key], rollAt = nil }
    if info.tag ~= nil then f.excluded = true end
    local noticed, why = CL.notice(f, now, CL.roll())
    if not noticed then return 0 end
    local trip = S.begin(row, car, info, now, opts)
    return trip ~= nil and 1 or 0
end

function S.defaults.inBase(x, y)
    local director = ProjectALife.SafehouseDirector
    if director == nil or type(director.inBase) ~= "function" then return false end
    local read, answer = pcall(director.inBase, x, y)
    return read and answer == true
end

function S.noteOffRoad(site)
    local id = tostring(site.id or site.name)
    S.offRoadNoted = S.offRoadNoted or {}
    if S.offRoadNoted[id] == true then return end
    S.offRoadNoted[id] = true
    S.log("[ALIFE-CARLIFE] dest=" .. tostring(site.name or site.kind) .. " has no road square in reach, driving to its road graph node")
end

function S.pickSpot(row)
    local sites = S.use("sites", row.x, row.y)
    local site, mode = CL.pickDest({ sites = sites, traveler = row.traveler }, CL.roll())
    if site == nil then return nil end
    local spot, why = S.siteSpot(site)
    if spot ~= nil or why ~= "no_road_data" then return site, mode, spot, why end
    local rest = {}
    for _, other in ipairs(sites) do
        if other ~= site then rest[#rest + 1] = other end
    end
    for _ = 1, 3 do
        local again, againMode = CL.pickDest({ sites = rest, traveler = row.traveler }, CL.roll())
        if again == nil then break end
        local againSpot = S.siteSpot(again)
        if againSpot ~= nil then return again, againMode, againSpot end
        for index, other in ipairs(rest) do
            if other == again then table.remove(rest, index) break end
        end
    end
    S.noteOffRoad(site)
    return site, mode, { x = site.x, y = site.y, state = "graph_node", node = site.id }
end

function S.begin(row, car, info, now, opts)
    if S.byGroup[row.id] ~= nil then return nil end
    local count = 0
    for _ in pairs(S.trips) do count = count + 1 end
    if count >= S.settings.tripCap then return S.refuse("trip_cap") end
    local seats, driverUid = CL.seats(row.members, info.seats)
    if seats == nil then return S.refuse("too_few_seats") end
    local site, mode, spot, spotWhy = S.pickSpot(row)
    if site == nil then return S.refuse("no_destination") end
    if spot == nil then
        S.log("[ALIFE-CARLIFE] refuse group=" .. tostring(row.id) .. " dest=" .. tostring(site.name or site.kind)
            .. " reason=no road square in reach (" .. tostring(spotWhy) .. ")")
        return S.refuse("no_destination")
    end
    local route, tiles = S.use("route", info.x, info.y, spot.x, spot.y, spot.node)
    if route == nil then return S.refuse("no_route") end
    local ditch, tripRoute, tripTiles = nil, route, tiles
    if opts.ditch == true and mode ~= "traveler" then
        ditch = CL.ditchOnRoute(route, S.urbanProbe, CL.settings.ditchMargin)
        if ditch ~= nil then
            tripRoute = S.cut(route, ditch)
            tripTiles = ditch.dist
            mode = "ditch"
        end
    end
    local crew, meta = {}, {}
    for _, member in ipairs(row.members) do
        crew[#crew + 1] = { uid = member.uid, generation = member.generation, seat = seats[member.uid] }
        meta[member.uid] = { medic = member.medic, armed = member.armed, tags = member.tags }
    end
    table.sort(crew, function(a, b) return a.seat < b.seat end)
    local trip = CL.new({ groupId = row.id, squadId = row.squadId, carId = info.id, carKey = info.key, crew = crew, faction = row.faction,
        dest = { x = spot.x, y = spot.y, kind = site.kind, name = site.name, node = spot.node }, driverUid = driverUid }, now)
    trip.mode, trip.ditch, trip.route, trip.tripRoute, trip.tripTiles, trip.meta, trip.seats = mode, ditch, route, tripRoute, tripTiles, meta, seats
    trip.origin = { x = info.x, y = info.y }
    trip.carTag = "cl" .. tostring(row.id) .. "_" .. tostring(now)
    S.trips[trip.id], S.byGroup[row.id] = trip, trip
    S.use("tag", car, trip)
    S.metrics.started = S.metrics.started + 1
    S.log(CL.line("start", trip, "mode=" .. mode .. " dest=" .. site.kind .. " tiles=" .. math.floor(tiles) .. " ditch=" .. tostring(ditch ~= nil)))
    S.persist(trip, now)
    return trip
end

function S.cut(route, ditch)
    local out = { route[1] }
    for index = 2, ditch.leg do out[#out + 1] = route[index] end
    out[#out + 1] = { x = ditch.x, y = ditch.y }
    return out
end

function S.defaults.tag(car, trip)
    if car == nil then return end
    local data = car:getModData()
    if trip == nil then
        data.ProjectALifeCarLife = nil
    else
        data.ProjectALifeCarLife = { key = trip.carTag, squad = trip.squadId or trip.groupId, state = trip.carState or "claimed" }
    end
end

function S.defaults.persist(trip, snapshot)
    local registry = S.use("registry")
    if registry == nil or trip == nil or trip.crew[1] == nil then return end
    local actor = registry.read(trip.crew[1].uid)
    if actor == nil then return end
    registry.update(actor.uid, actor.revision, function(record) record.memory.carLife = snapshot end)
end

function S.persist(trip, now)
    S.use("persist", trip, CL.snapshot(trip, now))
end

function S.near(rows, x, y, reach)
    for _, row in ipairs(rows) do
        if row.x ~= nil and S.dist(row.x, row.y, x, y) > reach then return false end
    end
    return #rows > 0
end

function S.walkStalled(trip, row, gap)
    local marks = trip.walkMarks
    if marks == nil then
        marks = {}
        trip.walkMarks = marks
    end
    local mark = marks[row.uid]
    if mark == nil or gap < mark.best - 1 then
        marks[row.uid] = { best = gap, stalls = 0 }
        return false
    end
    mark.stalls = mark.stalls + 1
    return mark.stalls > S.settings.walkStalls
end

function S.walkAll(trip, rows, car, now, track)
    if trip.walkPhase ~= trip.phaseAtMs then
        trip.walkPhase = trip.phaseAtMs
        trip.walkMarks = nil
        trip.stuckWalk = false
    end
    if now < (trip.walkAt or 0) then return end
    trip.walkAt = now + S.settings.walkRetryMs
    local stuck = false
    for _, row in ipairs(rows) do
        local door = S.use("doorPoint", car, row.seat) or { x = car:getX(), y = car:getY() }
        local gap = row.x ~= nil and S.dist(row.x, row.y, door.x, door.y) or math.huge
        if gap > S.settings.doorReach then
            if track == true and S.walkStalled(trip, row, gap) then
                stuck = true
            else
                S.use("walk", row, door.x, door.y)
            end
        elseif trip.walkMarks ~= nil then
            trip.walkMarks[row.uid] = nil
        end
    end
    if stuck and trip.stuckWalk ~= true then
        S.log(CL.line("walk", trip, "a crew member made no progress towards the car door; giving up"))
    end
    trip.stuckWalk = stuck
end

function S.steps.approach(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    local rows = S.alive(S.members(trip))
    if #rows == 0 then f.threat = true return f end
    local info = S.use("carInfo", car, trip)
    if info.occupied or info.playerCar then f.taken = true end
    if CL.reservedBy(trip.carKey, now) ~= trip.id then f.reserved = true end
    f.threat = S.threatNear(trip, rows)
    S.walkAll(trip, rows, car, now, S.coreOn("core_cars_door_walk_giveup"))
    f.atCar = S.near(rows, info.x, info.y, S.settings.doorReach + 4)
    f.stuckWalk = trip.stuckWalk == true
    return f
end

function S.steps.entry(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    local rows = S.alive(S.members(trip))
    if #rows == 0 then f.threat = true return f end
    local info = S.use("carInfo", car, trip)
    local best = CL.best(rows)
    local opts = S.options(now)
    local facts = { opts = opts, aptitude = best, unlocked = info.unlocked, keyOwned = info.keyOwned, keysInIgnition = info.keysInIgnition,
        hotwired = info.hotwired, urgent = trip.urgent == true }
    local threat = S.threatNear(trip, rows)
    f.threat = threat
    local entry = trip.entry
    if entry.pending ~= nil then
        local verdict, p = CL.settleAttempt(trip, { threatNear = threat }, now)
        if verdict ~= nil and verdict ~= "interrupted" then
            S.use("applyEntry", car, p.method, verdict, rows[1])
            S.log(CL.line("entry", trip, "method=" .. p.method .. " result=" .. verdict .. " attempts=" .. tostring(entry.attempts)))
        end
        return f
    end
    if threat then return f end
    local step, why = CL.entryStep(trip, facts)
    if step == nil then
        if why ~= "running" then f.cannotEnter, f.cannotEnterWhy = true, why end
        return f
    end
    local plan = CL.beginAttempt(trip, step, facts, now)
    if plan.noise > 0 then S.use("noise", info.x, info.y, plan.noise) end
    return f
end

function S.steps.inspect(trip, car, now)
    if car == nil then return { carGone = true } end
    local info = S.use("carInfo", car, trip)
    return { opts = S.options(now), engine = info.engine, battery = info.battery, tyresBad = info.tyresBad, fuelPct = info.fuelPct,
        tripTiles = trip.tripTiles, carriesTyre = S.use("carriesTyre", trip) == true, batteryDonor = S.use("batteryDonor", car, trip) == true }
end

function S.fixPlan(trip, car, info)
    local fix = trip.fix
    if fix == "refuel" then
        local sources = S.use("fuelSources", car, trip, info) or {}
        local plan, why = CL.refuelSource({ fuelPct = info.fuelPct, tripTiles = trip.tripTiles, canPct = sources.canPct, pump = sources.pump, donor = sources.donor })
        if plan == nil then return nil, "no_fuel" end
        local gap = 0
        if plan.source == "pump" and sources.pump ~= nil then gap = sources.pump.distance end
        if plan.source == "siphon" and sources.donor ~= nil then gap = sources.donor.distance end
        plan.seconds = plan.seconds + gap * S.settings.siphonWalk
        plan.donorId = sources.donor ~= nil and sources.donor.id or nil
        return plan
    end
    if fix == "battery" then return { source = "battery", seconds = CL.settings.batterySwapSeconds, noise = 3 } end
    if fix == "tyre" then return { source = "tyre", seconds = CL.settings.tyreSwapSeconds, noise = 5 } end
    return nil, "unknown_fix"
end

function S.steps.refuel(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    local rows = S.alive(S.members(trip))
    f.threat = S.threatNear(trip, rows)
    local info = S.use("carInfo", car, trip)
    if trip.fixAt == nil then
        local plan, why = S.fixPlan(trip, car, info)
        if plan == nil then
            f.fixFailed, f.fixWhy = true, why or "no_fuel"
            return f
        end
        trip.fixPlan, trip.fixAt = plan, now + plan.seconds * 1000
        S.log(CL.line("fix", trip, "kind=" .. tostring(trip.fix) .. " source=" .. plan.source .. " seconds=" .. math.floor(plan.seconds)))
        if plan.noise > 0 then S.use("noise", info.x, info.y, plan.noise) end
        return f
    end
    if now < trip.fixAt then return f end
    local applied = S.use("applyFix", car, trip.fix, trip.fixPlan, info) == true
    trip.fixPlan, trip.fixAt = nil, nil
    if applied then
        S.metrics.fixes = S.metrics.fixes + 1
        f.fixDone = true
    else
        f.fixFailed, f.fixWhy = true, "fix_failed"
    end
    return f
end

function S.driveBody(trip, car, route, owner, rows)
    local lifecycle, tuning = ProjectALife.DrivingLifecycle, ProjectALife.DrivingTuning
    local id = car:getId()
    local copy = tuning.copy()
    if ProjectALife.CarsFx ~= nil then ProjectALife.CarsFx.cruise(copy) end
    local crew = {}
    for _, spec in ipairs(trip.crew) do crew[#crew + 1] = { uid = spec.uid, generation = spec.generation, seat = spec.seat } end
    local old = { systemArrival = false, tuning = copy, route = route, speedKmh = copy.speedKmh, cruiseSpeed = copy.speedKmh / 3.6 }
    local session, reason = lifecycle.create(owner, old, car, crew, lifecycle.operation("car-life", id, S.now()), route)
    if session == nil then return false, reason end
    local revision = (owner.bindings[id] and owner.bindings[id].revision or 0) + 1
    owner.bindings[id] = { vehicleId = id, crew = crew, revision = revision, status = "Crew travelling by car." }
    ProjectALife.DrivingFleet.rememberVehicle(owner.bindings[id], car)
    owner.tunings = owner.tunings or {}
    owner.allowRiders = owner.allowRiders or {}
    owner.carModes = owner.carModes or {}
    owner.tunings[id], owner.allowRiders[id], owner.carModes[id] = copy, false, "npc"
    if type(isServer) == "function" and isServer() then
        local held = lifecycle.suspend(owner, session, false)
        if held == nil then return false, "no_controller" end
        held.resume, held.handoff = true, true
    elseif type(owner.departures) == "table" then
        owner.departures[id] = { revision = revision, options = { route = route, speedKmh = copy.speedKmh } }
    end
    return true
end

function S.defaults.depart(trip, car, rows)
    local owner = S.use("owner")
    if owner == nil or ProjectALife.DrivingLifecycle == nil then return false, "driving_unavailable" end
    local keys = require "ProjectALife/Driving/ALifeVehicleArrivalKeys"
    for _, row in ipairs(rows) do
        if row.seat == 0 and not car:isHotwired() and not car:isKeysInIgnition() and row.actor ~= nil then
            local granted, why = keys.grant(car, row.shell, row.actor)
            if not granted then return false, tostring(why or "no_keys") end
        end
    end
    car:setHeadlightsOn(S.use("night") == true)
    local called, started, why = pcall(S.driveBody, trip, car, trip.tripRoute, owner, rows)
    if not called then return false, tostring(started) end
    if started == false then return false, tostring(why or "drive_failed") end
    local server = ProjectALife.CarActionServer
    local kmh, id = S.cruiseFor(trip)
    if server ~= nil and type(server.setSpeed) == "function" then server.setSpeed({ vehicleId = car:getId(), style = id }, kmh) end
    return true
end

function S.steps.board(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    local rows = S.alive(S.members(trip))
    if #rows == 0 then f.boardFailed, f.boardWhy = true, "crew_gone" return f end
    f.threat = S.threatNear(trip, rows)
    local info = S.use("carInfo", car, trip)
    S.walkAll(trip, rows, car, now, S.coreOn("core_cars_door_walk_giveup"))
    if trip.departed ~= true and trip.stuckWalk == true then
        f.boardFailed, f.boardWhy = true, "walk_stuck"
        return f
    end
    if trip.departed ~= true and S.near(rows, info.x, info.y, S.settings.doorReach + 1.5) then
        local ok, why = S.use("depart", trip, car, rows)
        if ok == true then
            trip.departed = true
            trip.startedTripAtMs = now
            S.log(CL.line("depart", trip, "crew=" .. #rows .. " driver=" .. tostring(trip.driverUid)))
        else
            f.boardFailed, f.boardWhy = true, tostring(why or "depart_failed")
            return f
        end
    end
    if trip.departed == true then
        f.allSeated, f.driverSeated, f.seatedShare = true, true, 1
    end
    return f
end

function S.condition(car)
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.read(car)
    if pool then return pool.current / pool.max * 100 end
    local total, count = 0, 0
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        if part:getInventoryItem() ~= nil then
            total = total + part:getCondition()
            count = count + 1
        end
    end
    if count == 0 then return 100 end
    return total / count
end

function S.watch(trip, st, driver, now)
    local speed = st.speedKmh
    st.impactKmh = trip.lastSpeed ~= nil and math.max(0, trip.lastSpeed - speed) or 0
    trip.lastSpeed = speed
    local cond = S.condition(trip.watchCar)
    st.damageJump = not st.hullManaged and trip.lastCond ~= nil and math.max(0, trip.lastCond - cond) or 0
    trip.lastCond = cond
    if math.abs(speed) < 2 then trip.stillSince = trip.stillSince or now else trip.stillSince = nil end
    st.stuckSeconds = trip.stillSince ~= nil and (now - trip.stillSince) / 1000 or 0
    st.recoveries = math.floor(st.stuckSeconds / 10)
    st.destroyed = trip.watchCar:isBurnt()
    if driver ~= nil and driver.shell ~= nil then
        local _, zombies = S.use("hostiles", driver.shell, 20)
        st.hordeCount = zombies or 0
        if st.hordeCount >= CL.exit.hordeCount then trip.hordeSince = trip.hordeSince or now else trip.hordeSince = nil end
        st.hordeMs = trip.hordeSince ~= nil and now - trip.hordeSince or 0
        st.bypassTried = trip.bypass == true
    end
end

function S.defaults.tripState(trip, car, now, rows)
    local st = { exists = car ~= nil }
    if car == nil then return st end
    local x, y = car:getX(), car:getY()
    st.speedKmh = car:getCurrentSpeedKmHour()
    st.fuelPct = car:getRemainingFuelPercentage()
    st.engine = S.partCondition(car, "Engine") or 100
    st.tyresBad = S.use("carInfo", car, trip).tyresBad
    st.health = 100
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.read(car)
    if pool then
        st.hullManaged = true
        st.engine, st.tyresBad = pool.current <= 0 and 0 or 100, 0
    end
    local driver
    for _, row in ipairs(rows) do
        if row.seat == 0 then driver = row end
    end
    st.driverDead = driver ~= nil and driver.dead == true
    trip.watchCar = car
    S.watch(trip, st, driver, now)
    trip.watchCar = nil
    st.health = trip.lastCond
    if trip.mode == "traveler" then
        local x, y = car:getX(), car:getY()
        trip.stopFrom = trip.stopFrom or { x = x, y = y }
        if S.dist(x, y, trip.stopFrom.x, trip.stopFrom.y) >= CL.settings.stopEveryTiles then st.stopDue = true end
    end
    st.destTiles = S.dist(x, y, trip.dest.x, trip.dest.y)
    if trip.mode == "ditch" and trip.ditch ~= nil then st.ditchReached = S.dist(x, y, trip.ditch.x, trip.ditch.y) <= S.settings.parkReach end
    if trip.mode ~= "ditch" then st.arrived = st.destTiles <= S.settings.arriveReach end
    return st
end

function S.steps.trip(trip, car, now)
    local f = {}
    local rows = S.alive(S.members(trip))
    local st = S.use("tripState", trip, car, now, rows) or { exists = car ~= nil }
    if st.exists == false then
        if S.offline(trip) then trip.phaseUntilMs = now + CL.phaseMs.trip return f end
        f.carGone = true
        return f
    end
    st.opts = S.options(now)
    local target = S.use("target", trip, car, S.settings.targetReach)
    S.feeds(trip, car, st, rows, target, now)
    f.exit = st
    f.arrived, f.ditchReached, f.stopDue = st.arrived, st.ditchReached, st.stopDue
    if #rows == 0 then st.driverDead = true end
    if st.driverDead == true and trip.fateAt ~= true then
        trip.fateAt = true
        S.applyFate(trip, car, rows, st, now)
    end
    S.fireFromCar(trip, car, rows, st, now, target)
    S.passBy(trip, car, st, target, now)
    return f
end

function S.feeds(trip, car, st, rows, target, now)
    local driver
    for _, row in ipairs(rows) do
        if row.seat == 0 then driver = row end
    end
    if st.burning == nil then st.burning = S.use("burning", car) == true end
    if st.suppressed == nil then st.suppressed = driver ~= nil and S.use("underFire", driver, now) == true end
    if st.playerStop == nil and S.use("talking", rows) == true then st.playerStop, st.playerDist = true, 0 end
    if st.blockedSeconds == nil then
        local blocked = S.use("blockedAhead", car, trip) == true
        if blocked and math.abs(st.speedKmh or 0) < 3 then trip.blockedSince = trip.blockedSince or now else trip.blockedSince = nil end
        st.blockedSeconds = trip.blockedSince ~= nil and (now - trip.blockedSince) / 1000 or 0
        st.rerouted = (st.recoveries or 0) >= 1 or trip.bypass == true
    end
    if st.targetSpotted == nil and target ~= nil then
        st.targetSpotted, st.targetDist = true, target.dist
        st.finalApproach = (st.destTiles or 1e9) <= S.settings.finalTiles
    end
end

function S.offline(trip)
    local offline = ProjectALife.CarOffline
    if offline == nil or type(offline.byVehicle) ~= "function" then return false end
    return offline.byVehicle(trip.carId) ~= nil
end

function S.applyFate(trip, car, rows, st, now)
    local crew = {}
    for _, row in ipairs(rows) do crew[#crew + 1] = { uid = row.uid, seat = row.seat, hp = row.hp, inside = true } end
    local fate = CL.fate({ carDestroyed = st.destroyed == true, burnMs = st.burnMs, driverDead = st.driverDead, speedKmh = st.speedKmh, crew = crew })
    trip.fate = fate
    if fate.driver ~= nil then S.use("brake", car, fate.driver) end
    S.log(CL.line("fate", trip, "driver=" .. tostring(fate.driver) .. " takeover=" .. tostring(fate.takeover) .. " release=" .. tostring(fate.release)))
    for uid, outcome in pairs(fate.crew) do
        if outcome == "dead" then S.use("kill", uid, "explosion") end
    end
end

function S.fireFromCar(trip, car, rows, st, now, target)
    local opts = S.options(now)
    if opts.fire == 0 or now < (trip.fireAt or 0) then return end
    trip.fireAt = now + S.settings.fireBeatMs
    if target == nil or (target.dist ~= nil and target.dist > S.settings.fireRange) then return end
    local exiting = st.arrived == true or st.ditchReached == true or (st.destTiles or 1e9) <= S.settings.exitHoldTiles
    local fireServer = ProjectALife.CarFireServer
    if fireServer ~= nil and trip.fireRecord ~= nil then fireServer.settleRows(trip.fireRecord.fireRows, now, exiting) end
    for _, row in ipairs(rows) do
        local facts = S.use("fireFacts", trip, car, row, target) or {}
        facts.seat, facts.speedKmh, facts.exiting = row.seat, st.speedKmh, exiting
        local ok, mult, why = CL.fireRule(facts, opts)
        if ok then
            local penalty = why == "driver_pistol" and mult or 1
            if S.use("shoot", trip, car, row, target, now, penalty) == true then S.metrics.shots = S.metrics.shots + 1 end
        end
    end
end

function S.styleFor(trip)
    local style = ProjectALife.DrivingStyle
    if style == nil then return nil end
    local role
    if trip.urgent == true then role = "hostile_active" elseif trip.mode == "traveler" then role = "civilian" end
    return style.pick(role, style.baseId())
end

function S.cruiseFor(trip)
    local kmh = S.settings.cruiseKmh
    if S.use("raining") == true then kmh = kmh * CL.settings.wetFactor end
    local style = ProjectALife.DrivingStyle
    local id = S.styleFor(trip)
    if style ~= nil and id ~= nil then kmh = style.scaleKmh(kmh, id) end
    return kmh, id
end

function S.passBy(trip, car, st, target, now)
    local opts, fire = S.options(now), ProjectALife.CarFire
    local want
    if opts.fire > 0 and target ~= nil and target.dist ~= nil then
        local reach = fire.settings.passReach
        if target.dist <= reach or (trip.passing == true and target.dist <= reach + S.settings.passHoldTiles) then want = fire.passKmh(opts.fire) end
    end
    if (want ~= nil) == (trip.passing == true) then return false end
    local server = ProjectALife.CarActionServer
    if server == nil or type(server.setSpeed) ~= "function" then return false end
    local kmh, id = S.cruiseFor(trip)
    if want ~= nil then kmh = math.min(kmh, want) end
    trip.passing = want ~= nil
    server.setSpeed({ vehicleId = car:getId(), style = id }, kmh)
    S.log(CL.line(want ~= nil and "pass" or "passed", trip, "kmh=" .. tostring(math.floor(kmh))))
    return true
end

function S.steps.stop(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    local rows = S.alive(S.members(trip))
    if trip.stopUntil == nil then
        trip.stopUntil, trip.stopCapAt = now + CL.settings.stopMs, now + CL.settings.stopMs * 3
        local live = {}
        for _, row in ipairs(rows) do live[#live + 1] = { uid = row.uid, seat = row.seat, hp = row.hp, medic = row.medic } end
        trip.exitPlan, trip.exitMode = CL.exitPlan("orderly", live, {}), "orderly"
        S.log(CL.line("stop", trip, "crew=" .. #live))
    end
    if trip.stopOut ~= true then trip.stopOut = S.use("dismount", trip, car, trip.exitPlan, now) == true end
    f.threat = S.threatNear(trip, rows)
    if S.use("talking", rows) == true or S.use("playerNear", car, S.settings.talkReach) == true then
        trip.stopUntil = math.min(trip.stopCapAt, math.max(trip.stopUntil, now + 5000))
    end
    if trip.stopOut == true and now >= trip.stopUntil then
        f.stopDone = true
        trip.stopUntil, trip.stopOut, trip.exitPlan, trip.exitState, trip.departed, trip.stopFrom = nil, nil, nil, nil, nil, nil
    end
    return f
end

function S.steps.exit(trip, car, now)
    local f = {}
    local rows = S.members(trip)
    if car == nil then f.dismounted = true return f end
    if trip.exitPlan == nil then
        local live = {}
        for _, row in ipairs(S.alive(rows)) do
            live[#live + 1] = { uid = row.uid, seat = row.seat, hp = row.hp, medic = row.medic }
        end
        trip.exitPlan = CL.exitPlan(trip.exitMode or "orderly", live, { threatSide = S.use("threatSide", trip, car) })
        S.log(CL.exitLine(trip))
        if trip.exitMode ~= "bail_fast" then S.use("brake", car, "exit") end
    end
    f.dismounted = S.use("dismount", trip, car, trip.exitPlan, now) == true
    return f
end

S.steps.arrive = S.steps.exit

function S.steps.ditch(trip, car, now)
    local f = {}
    if car == nil then f.carGone = true return f end
    if trip.exitPlan == nil then
        S.use("park", trip, car, trip.ditch)
        local live = {}
        for _, row in ipairs(S.alive(S.members(trip))) do live[#live + 1] = { uid = row.uid, seat = row.seat, hp = row.hp, medic = row.medic } end
        trip.exitPlan = CL.exitPlan("orderly", live, {})
        trip.exitMode, trip.exitReason = "orderly", "ditch"
    end
    f.parked = S.use("dismount", trip, car, trip.exitPlan, now) == true
    return f
end

function S.defaults.objective(trip, x, y, untilMs)
    local registry = S.use("registry")
    if registry == nil then return 0 end
    local sent = 0
    for _, spec in ipairs(trip.crew) do
        local actor = registry.read(spec.uid)
        if actor ~= nil and actor.lifecycle ~= "dead" then
            registry.updateTransient(actor.uid, actor.revision, function(record)
                record.memory.arrivalObjective = { x = x, y = y, z = 0, untilMs = untilMs }
            end)
            sent = sent + 1
        end
    end
    return sent
end

function S.steps.foot(trip, car, now)
    local f = {}
    if trip.footAt == nil then
        trip.footAt = now
        trip.exitPlan = nil
        local car2 = car
        if car2 ~= nil then S.use("tag", car2, trip) end
        S.use("objective", trip, trip.dest.x, trip.dest.y, now + CL.phaseMs.foot)
        S.log(CL.line("foot", trip, "dest=" .. math.floor(trip.dest.x) .. "," .. math.floor(trip.dest.y)))
    end
    local rows = S.alive(S.members(trip))
    local status = S.use("footStatus", trip, rows, now) or {}
    if #rows == 0 or status.done == true or now - trip.footAt >= S.settings.footStayMs and status.reached == true then
        f.footDone, f.returnRoll = true, CL.roll()
    end
    return f
end

function S.defaults.footStatus(trip, rows, now)
    local reached = true
    for _, row in ipairs(rows) do
        if row.x == nil or S.dist(row.x, row.y, trip.dest.x, trip.dest.y) > S.settings.footReach then reached = false end
    end
    return { reached = reached }
end

function S.defaults.carCheck(trip)
    local car = S.carByTag(trip)
    if car == nil then return { exists = false } end
    local info = S.use("carInfo", car, trip)
    local out = { exists = true, wrecked = info.wrecked, engine = info.engine, occupiedByOther = info.occupied }
    if info.tag ~= nil and info.tag ~= trip.carTag then out.tagOther = true end
    return out
end

function S.carByTag(trip)
    local car = S.use("car", trip.carId)
    if car ~= nil then return car end
    local found = S.use("carByTag", trip.carTag)
    if found ~= nil then
        trip.carId = found:getId()
        trip.carKey = tostring(trip.carId)
        CL.reserve(trip.carKey, trip.id, S.now())
    end
    return found
end

function S.defaults.carByTag(tag)
    if type(getCell) ~= "function" then return nil end
    S.tagScan = { tag = tag }
    List.each(getCell(), S.matchTag)
    local found = S.tagScan.found
    S.tagScan = nil
    return found
end

function S.matchTag(car)
    local scan = S.tagScan
    if scan == nil or scan.found ~= nil or car == nil or not car:hasModData() then return end
    local tag = car:getModData().ProjectALifeCarLife
    if type(tag) == "table" and tag.key == scan.tag then scan.found = car end
end

function S.steps.back(trip, car, now)
    local f = {}
    local car2 = S.carByTag(trip)
    local check = S.use("carCheck", trip) or { exists = car2 ~= nil }
    local verdict = CL.carCheck(check)
    f.carVerdict = verdict
    f.reacquireRoll = CL.roll()
    f.otherCar = #S.carRows > 0
    if verdict ~= "ok" then return f end
    local rows = S.alive(S.members(trip))
    if #rows == 0 then f.carVerdict = "gone" return f end
    local info = S.use("carInfo", car2, trip)
    S.walkAll(trip, rows, car2, now)
    f.atCar = S.near(rows, info.x, info.y, S.settings.doorReach + 4)
    return f
end

function S.goHome(trip, car, now)
    if car == nil or trip.origin == nil then
        CL.finish(trip, "no_home", now)
        return false
    end
    local info = S.use("carInfo", car, trip)
    local route, tiles = S.use("route", info.x, info.y, trip.origin.x, trip.origin.y)
    trip.mode, trip.ditch, trip.dest = "ride", nil, { x = trip.origin.x, y = trip.origin.y, kind = "home" }
    trip.exitPlan, trip.exitState, trip.exitReason, trip.exitMode, trip.fateAt, trip.departed, trip.footAt = nil, nil, nil, nil, nil, nil, nil
    if route == nil then
        CL.finish(trip, "no_route_home", now)
        return false
    end
    trip.tripRoute, trip.tripTiles = route, tiles
    return true
end

function S.entered(trip, car, before, phase, reason, now)
    S.log(CL.line("phase", trip, before .. " -> " .. phase .. " reason=" .. tostring(reason)))
    if before == "stop" and phase == "board" then
        local info = S.use("carInfo", car, trip)
        local route, tiles = S.use("route", info.x, info.y, trip.dest.x, trip.dest.y, trip.dest.node)
        if route == nil then
            CL.finish(trip, "no_route", now)
            return
        end
        trip.tripRoute, trip.tripTiles, trip.exitPlan, trip.exitState, trip.departed = route, tiles, nil, nil, nil
    end
    if before == "back" and phase == "entry" then
        local home = S.goHome(trip, S.carByTag(trip), now)
        if not home then return end
    end
    if phase == "exit" and trip.exitMode == "takeover" and trip.fate ~= nil and trip.fate.takeover ~= nil
            and S.use("takeover", trip, car, trip.fate.takeover) == true then
        trip.driverUid = trip.fate.takeover
        trip.exitReason, trip.exitMode, trip.exitPlan = nil, nil, nil
        trip.fateAt = nil
        CL.enter(trip, "trip", now)
        S.log(CL.line("takeover", trip, "driver=" .. tostring(trip.driverUid)))
        return
    end
    if phase == "ditch" or phase == "foot" or phase == "back" or phase == "entry" or phase == "trip" or phase == "exit" then S.persist(trip, now) end
end

function S.close(trip, car, now)
    S.trips[trip.id] = nil
    if S.byGroup[trip.groupId] == trip then S.byGroup[trip.groupId] = nil end
    S.metrics.finished = S.metrics.finished + 1
    if trip.phase == "abort" then
        S.refused[tostring(trip.groupId) .. "|" .. tostring(trip.carKey)] = now + CL.settings.carRefuseMs
    end
    if car ~= nil then S.use("tag", car, nil) end
    S.use("persist", trip, nil)
    S.log(CL.line("end", trip, "phase=" .. trip.phase .. " reason=" .. tostring(trip.reason)))
end

function S.step(trip, now)
    if now < (trip.nextStepMs or 0) then return 0 end
    trip.nextStepMs = now + S.settings.beatMs
    local before = trip.phase
    local car = S.use("car", trip.carId)
    local handler = S.steps[before]
    local f = handler ~= nil and handler(trip, car, now) or {}
    local phase, reason = CL.advance(trip, f, now)
    if phase ~= before then S.entered(trip, car, before, phase, reason, now) end
    if trip.phase == "done" or trip.phase == "abort" then S.close(trip, car, now) end
    return 1
end

function S.resume(row, now)
    local trip = CL.restore(row.carLife, now)
    if trip == nil then return nil end
    trip.crew = trip.crew or {}
    trip.meta = {}
    for _, member in ipairs(row.members) do trip.meta[member.uid] = { medic = member.medic, armed = member.armed, tags = member.tags } end
    local live = trip.phase == "foot" or trip.phase == "back"
    local car = S.carByTag(trip)
    trip.route, trip.tripRoute = nil, nil
    if not live then
        CL.abort(trip, "reload_lost", now)
        S.metrics.resumed = S.metrics.resumed + 1
        S.use("tag", car, nil)
        S.use("persist", trip, nil)
        CL.release(trip.carKey, trip.id)
        return nil
    end
    trip.tripTiles = 0
    S.trips[trip.id], S.byGroup[row.id] = trip, trip
    S.metrics.resumed = S.metrics.resumed + 1
    S.log(CL.line("resume", trip, "phase=" .. trip.phase))
    return trip
end

function S.tick()
    if S.use("authoritative") ~= true then return 0 end
    local now = S.now()
    if now < S.nextTickMs then return 0 end
    S.nextTickMs = now + S.settings.tickMs
    S.metrics.ticks = S.metrics.ticks + 1
    local opts = S.options(now)
    local work = 0
    for _, trip in pairs(S.trips) do work = work + S.step(trip, now) end
    if opts.life ~= true then return work end
    if now >= S.nextGroupMs then
        S.nextGroupMs = now + S.settings.groupScanMs
        S.groupRows = S.use("groups") or {}
        for _, row in ipairs(S.groupRows) do
            if row.carLife ~= nil and S.byGroup[row.id] == nil and S.trips[row.carLife.id] == nil then S.resume(row, now) end
        end
    end
    if now >= S.nextCarMs then
        S.nextCarMs = now + CL.settings.scanMs * 2
        S.carRows = S.use("cars") or {}
    end
    return work + S.roll(now, opts)
end

function S.onEnterVehicle(character)
    if character == nil or not instanceof(character, "IsoPlayer") then return end
    local car = character:getVehicle()
    if car == nil then return end
    car:getModData().ProjectALifePlayerAt = S.use("hours")
end

if Events ~= nil and Events.OnTick ~= nil then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCarLifeServer", ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeCarLifeServer", S.tick) or S.tick) else Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:S.tick", S.tick) or S.tick) end
end
if Events ~= nil and Events.OnEnterVehicle ~= nil then Events.OnEnterVehicle.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnEnterVehicle:S.onEnterVehicle", S.onEnterVehicle) or S.onEnterVehicle) end

return S
