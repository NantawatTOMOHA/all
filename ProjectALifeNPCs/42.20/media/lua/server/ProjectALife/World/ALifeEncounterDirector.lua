require "ProjectALife/Core/ALifeSleepPace"
require "ProjectALife/Records/ALifeFactionSpawnRules"
require "ProjectALife/Records/ALifePartyPolicy"
require "ProjectALife/Driving/ALifeDrivebyKos"
ProjectALife = ProjectALife or {}

require "ProjectALife/World/ALifeEncounters"
require "ProjectALife/World/ALifeRoads"
require "ProjectALife/World/ALifePOI"
require "ProjectALife/Movement/ALifeUpperPosts"
require "ProjectALife/World/ALifeEncounterLog"
require "ProjectALife/World/ALifeWreck"
require "ProjectALife/World/ALifeVehicleOdometer"
require "ProjectALife/World/ALifeWorldPressure"
require "ProjectALife/Activities/ALifeFishing"

local Director = {
    settings = {

        intervalMinutes = 60,
        chance = 0.25,

        minRadius = 55,
        maxRadius = 110,

        attempts = 8,

        earlyHours = 72,
        earlyChanceScale = 2.0,

        aheadCos = 0.35,

        streetRun = 3,

        warmMs = 60000,

        blockadeRoadRun = 20,
        blockadeRoadWidth = 18,

        zoneBudget = 96,
        repickClosed = 1,
    },

    adapters = {},
    enabled = true,
    nextRollAtHours = 0,

    metrics = { rolls = 0, accepted = 0, spawned = 0, forfeits = 0 },

    refusals = {},

    placeRefusals = {},
    pending = {},
    lastOutcome = nil,
    lastRoll = {},

    seenAtMs = {},

    placing = {},
    printState = { lastMs = -1e9 },
}
ProjectALife.EncounterDirector = Director

local function nowMs()
    if type(Director.adapters.nowMs) == "function" then return Director.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

local function worldHours()
    if type(Director.adapters.worldHours) == "function" then return Director.adapters.worldHours() end
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours)
end

local function hourOfDay()
    if type(Director.adapters.hourOfDay) == "function" then return Director.adapters.hourOfDay() end
    local hour = 12
    pcall(function() hour = getGameTime():getHour() end)
    return hour
end

local function emit(category, fields)
    local telemetry = ProjectALife.Telemetry
    if telemetry ~= nil and type(telemetry.emit) == "function" then
        pcall(telemetry.emit, category, fields)
    end
end

local function roll(limit)
    if type(ZombRand) == "function" then return ZombRand(limit) end
    return 0
end

function Director.configure(options)
    options = type(options) == "table" and options or {}
    for key, value in pairs(options) do
        if Director.settings[key] ~= nil and tonumber(value) ~= nil then
            Director.settings[key] = tonumber(value)
        end
    end
    if options.enabled ~= nil then Director.enabled = options.enabled ~= false end

    Director.settings.intervalMinutes = math.max(10, math.min(720,
        tonumber(Director.settings.intervalMinutes) or 60))
    return true
end

function Director.reset()
    Director.nextRollAtHours = 0
    Director.metrics = { rolls = 0, accepted = 0, spawned = 0, forfeits = 0 }
    Director.refusals = {}
    Director.placeRefusals = {}
    Director.pending = {}
    Director.rollPending = nil
    Director.lastOutcome = nil
    Director.lastRoll = {}
    Director.seenAtMs = {}
    Director.placing = {}
    Director.siteMetrics = { found = {}, none = {}, reads = 0 }
    Director.printState = { lastMs = -1e9 }
end

function Director.minimum(px, py)
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and fairness.enabled() then
        if px ~= nil and py ~= nil then return fairness.encounterMinimum(px, py) end
        return fairness.baseRing()
    end
    return tonumber(Director.settings.minRadius) or 55
end

function Director.attempts()
    local fairness = ProjectALife.SpawnFairness
    local base = tonumber(Director.settings.attempts) or 8
    if fairness ~= nil and fairness.enabled() then return math.max(base, 16) end
    return base
end

function Director.reach(px, py)
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and fairness.enabled() then
        if px ~= nil and py ~= nil then return fairness.encounterReach(px, py) end
        return fairness.baseRing() + fairness.bandWidth
    end
    local reach = tonumber(Director.settings.maxRadius) or 110
    local population = ProjectALife.Population
    local hydrate = population ~= nil and tonumber(population.spawnDistance) or nil
    if hydrate ~= nil then reach = math.min(reach, hydrate - 10) end
    return math.max(tonumber(Director.settings.minRadius) or 55, math.floor(reach))
end

function Director.capacityLeft()
    local population = ProjectALife.Population
    if population == nil or type(population.capacityUsed) ~= "function" then return 8 end
    local cap = ProjectALife.Settings and ProjectALife.Settings.current
        and tonumber(ProjectALife.Settings.current.maximumHostileActors) or 32
    local used = 0
    pcall(function() used = tonumber(population.capacityUsed(false)) or 0 end)
    return math.max(0, math.floor(cap - used))
end

function Director.carCrew(definition)
    return type(definition) == "table" and definition.trigger == "cars2" and ProjectALife.Experiments.enabled("cars_spawn_distance") == true
end

function Director.partySize(faction, definition, unit)
    local policy = ProjectALife.PartyPolicy
    local low = math.max(1, math.floor(tonumber(definition and definition.minCount) or 1))
    local high = math.min(8, math.max(low, math.floor(tonumber(definition and definition.maxCount) or 8)))
    local count = policy ~= nil and type(policy.choose) == "function"
        and policy.choose(faction, unit, 1, high) or 0
    if count <= 0 and Director.carCrew(definition) then
        count = low + math.floor(math.max(0, math.min(0.999999, tonumber(unit) or 0)) * (high - low + 1))
    end
    if count <= 0 then return 0 end
    count = math.max(low, math.min(high, math.floor(count)))
    if policy ~= nil and type(policy.funnelClamp) == "function" then
        count = math.max(1, math.floor(tonumber(policy.funnelClamp(faction, count)) or count))
    end
    return count
end

function Director.hereOf(player)
    local locator = ProjectALife.PlayerLocator
    local experiments = ProjectALife.Experiments
    if locator ~= nil and type(locator.position) == "function" and experiments ~= nil and experiments.enabled("compat_rv_regions") == true then
        local at = locator.position(player)
        if at ~= nil then return at.x, at.y end
    end
    return player:getX(), player:getY()
end

function Director.anyPlayer()
    local player
    pcall(function() player = getSpecificPlayer(0) end)
    pcall(function()
        if player == nil and getOnlinePlayers ~= nil then
            local online = getOnlinePlayers()
            if online ~= nil and online:size() > 0 then
                player = online:get(roll(online:size()))
            end
        end
    end)
    if player == nil then

        for _ in pairs(Director.seenAtMs) do
            Director.seenAtMs = {}
            break
        end
        return nil
    end
    if player.getCurrentSquare ~= nil and player:getCurrentSquare() == nil then return nil end
    if Director.warming(player, nowMs()) then return nil end
    return player
end

function Director.warming(player, now)
    local warm = tonumber(Director.settings.warmMs)
    if warm == nil or warm <= 0 or player == nil then return false end
    local name, id
    if player.getUsername ~= nil then name = player:getUsername() end
    if player.getOnlineID ~= nil then id = player:getOnlineID() end
    local key = tostring(name or "sp") .. "#" .. tostring(id or "-")
    local seen = Director.seenAtMs[key]
    if seen == nil then
        Director.seenAtMs[key] = now
        return true
    end
    return now - seen < warm
end

local function inTown(x, y)
    local town = false
    pcall(function()
        local zones = getWorld():getMetaGrid():getZonesAt(x, y, 0)
        if zones == nil then return end
        for index = 0, zones:size() - 1 do
            local kind = tostring(zones:get(index):getType())
            if kind == "TownZone" or kind == "TrailerPark" then
                town = true
                return
            end
        end
    end)
    if not town then
        local compat = ProjectALife.MapCompat
        town = compat ~= nil and compat.buildingTownAt(x, y) == true
    end
    return town
end

local function townPoint(px, py)
    local point
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and fairness.enabled() then
        for _ = 1, 12 do
            local candidate = fairness.ringPoint(px, py, Director.minimum(px, py), Director.reach(px, py))
            if candidate ~= nil and inTown(candidate.x, candidate.y) then return candidate end
        end
        return nil
    end
    pcall(function()
        local reach = Director.reach(px, py)
        local zones = getWorld():getMetaGrid():getZonesIntersecting(
            math.floor(px - reach), math.floor(py - reach), 0,
            math.floor(reach * 2), math.floor(reach * 2))
        if zones == nil or zones:size() == 0 then return end
        local towns = {}
        for index = 0, zones:size() - 1 do
            local zone = zones:get(index)
            local kind = tostring(zone:getType())
            if kind == "TownZone" or kind == "TrailerPark" then
                towns[#towns + 1] = zone
            end
        end
        if #towns == 0 then return end
        local zone = towns[roll(#towns) + 1]
        local square = zone:getRandomSquareInZone()
        if square == nil then return end
        point = { x = square:getX(), y = square:getY(), z = 0 }
    end)
    return point
end

function Director.townNear(px, py)
    local near = false
    pcall(function()
        local reach = Director.reach(px, py)
        local inner = Director.minimum(px, py)
        local outer = reach + 20
        local zones = getWorld():getMetaGrid():getZonesIntersecting(
            math.floor(px - reach), math.floor(py - reach), 0,
            math.floor(reach * 2), math.floor(reach * 2))
        if zones == nil then return end
        for index = 0, zones:size() - 1 do
            local zone = zones:get(index)
            local kind = tostring(zone:getType())
            if kind == "TownZone" or kind == "TrailerPark" then
                if zone.getX == nil or zone.getY == nil
                        or zone.getWidth == nil or zone.getHeight == nil then
                    near = true
                    return
                end
                local x1, y1 = zone:getX(), zone:getY()
                local x2, y2 = x1 + zone:getWidth(), y1 + zone:getHeight()
                local nx = math.max(x1, math.min(px, x2)) - px
                local ny = math.max(y1, math.min(py, y2)) - py
                local fx = math.max(math.abs(x1 - px), math.abs(x2 - px))
                local fy = math.max(math.abs(y1 - py), math.abs(y2 - py))
                if nx * nx + ny * ny <= outer * outer
                        and fx * fx + fy * fy >= inner * inner then
                    near = true
                    return
                end
            end
        end
    end)
    if not near then
        local compat = ProjectALife.MapCompat
        near = compat ~= nil and compat.buildingTownNear(px, py, Director.minimum(px, py), Director.reach(px, py) + 20) == true
    end
    return near
end

function Director.needsTown(definition)
    if type(definition) ~= "table" then return false end
    local placement = tostring(definition.placement or "town")
    if placement == "upper_building" then return true end
    if placement == "road" or placement == "poi" or placement == "building"
            or placement == "clearing" or placement == "shore" then
        return false
    end
    local classes = definition.locations
    if type(classes) ~= "table" or #classes == 0 then return false end
    for _, class in ipairs(classes) do
        if class ~= "city" then return false end
    end
    return true
end

local function ringPoint(px, py, minimum, maximum)
    local settings = Director.settings
    local low = math.floor(tonumber(minimum) or Director.minimum(px, py))
    local high = math.max(low, math.floor(tonumber(maximum) or Director.reach(px, py)))
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and fairness.enabled() then return fairness.ringPoint(px, py, low, high) end
    local radius = low + roll(math.max(1, high - low + 1))
    local angle = roll(6283) / 1000
    return { x = math.floor(px + math.cos(angle) * radius),
             y = math.floor(py + math.sin(angle) * radius), z = 0 }
end

local function insideRing(px, py, point)
    local dx, dy = point.x - px, point.y - py
    local flat = dx * dx + dy * dy
    local settings = Director.settings
    local outer = Director.reach(px, py) + 20
    local inner = Director.minimum(px, py)
    return flat >= inner * inner
        and flat <= outer * outer
end

Director.navMemoMs = 1500

function Director.navRoads(px, py, low, high)
    local now = nowMs()
    local key = math.floor(px) .. ":" .. math.floor(py) .. ":" .. low .. ":" .. high
    local memo = Director.navMemo
    if memo ~= nil and memo.key == key and now >= memo.atMs and now - memo.atMs < Director.navMemoMs then
        if memo.primed == true then
            memo.primed = nil
        else
            Director.metrics.navMemoHits = (Director.metrics.navMemoHits or 0) + 1
        end
        return memo.roads
    end
    local roads = {}
    local zones = getWorld():getMetaGrid():getZonesIntersecting(
        math.floor(px - high), math.floor(py - high), 0,
        math.floor(high * 2), math.floor(high * 2))
    if zones ~= nil then
        for index = 0, zones:size() - 1 do
            local zone = zones:get(index)
            if tostring(zone:getType()) == "Nav" then roads[#roads + 1] = zone end
        end
    end
    Director.navMemo = { key = key, atMs = now, roads = roads, points = {} }
    return roads
end

function Director.roadDetect()
    local road = ProjectALife.Road
    return road ~= nil and type(road.detect) == "function" and road.detect() == true
end

function Director.zonePoints(zone)
    local memo = Director.navMemo
    local cache = memo ~= nil and memo.points or nil
    if cache ~= nil and cache[zone] ~= nil then return cache[zone] or nil end
    local list = false
    if type(zone.isPolyline) == "function" and zone:isPolyline() == true and type(zone.getPointsToLua) == "function" then
        local raw = zone:getPointsToLua()
        if raw ~= nil and type(raw.size) == "function" and raw:size() >= 4 then
            local flat = {}
            local minx, miny = math.huge, math.huge
            for index = 0, raw:size() - 1 do
                local value = tonumber(raw:get(index)) or 0
                flat[#flat + 1] = value
                if index % 2 == 0 then minx = math.min(minx, value) else miny = math.min(miny, value) end
            end
            local zx, zy = tonumber(zone:getX()) or 0, tonumber(zone:getY()) or 0
            local tolerance = 24
            if math.abs(minx - zx) <= tolerance and math.abs(miny - zy) <= tolerance then
                list = flat
            elseif math.abs(minx) <= tolerance and math.abs(miny) <= tolerance then
                for index = 1, #flat, 2 do
                    flat[index], flat[index + 1] = flat[index] + zx, (flat[index + 1] or 0) + zy
                end
                list = flat
            end
        end
    end
    if cache ~= nil then cache[zone] = list end
    return list or nil
end

function Director.zoneSample(zone)
    local read, line = pcall(Director.zonePoints, zone)
    if read and line ~= nil then
        local segments = math.floor(#line / 2) - 1
        if segments >= 1 then
            local index = roll(segments)
            local ax, ay, bx, by = line[index * 2 + 1], line[index * 2 + 2], line[index * 2 + 3], line[index * 2 + 4]
            local t = roll(1000) / 1000
            return math.floor(ax + (bx - ax) * t) + roll(3) - 1, math.floor(ay + (by - ay) * t) + roll(3) - 1
        end
    end
    local w, h = math.max(1, math.floor(zone:getWidth())), math.max(1, math.floor(zone:getHeight()))
    return math.floor(zone:getX()) + roll(w), math.floor(zone:getY()) + roll(h)
end

function Director.navPoint(px, py, minimum, maximum)
    local point
    pcall(function()
        local settings = Director.settings
        local low = math.floor(tonumber(minimum) or Director.minimum(px, py))
        local high = math.max(low, math.floor(tonumber(maximum) or Director.reach(px, py)))
        local roads = Director.navRoads(px, py, low, high)
        if #roads == 0 then return end
        local detect = Director.roadDetect()
        for _ = 1, detect and 24 or 12 do
            local zone = roads[roll(#roads) + 1]
            local x, y
            if detect then
                x, y = Director.zoneSample(zone)
            else
                local w, h = math.max(1, math.floor(zone:getWidth())), math.max(1, math.floor(zone:getHeight()))
                x, y = math.floor(zone:getX()) + roll(w), math.floor(zone:getY()) + roll(h)
            end
            local dx, dy = x - px, y - py
            local flat = dx * dx + dy * dy
            local inside = true
            if detect and type(zone.contains) == "function" then
                local asked, answer = pcall(zone.contains, zone, x, y, 0)
                if asked then inside = answer == true end
            end
            if flat >= low * low and flat <= high * high and inside then
                point = { x = x, y = y, z = 0 }
                return
            end
        end
    end)
    return point
end

function Director.roadLog()
    local road = ProjectALife.Road
    if road == nil or type(road.flushLog) ~= "function" or not Director.roadDetect() then return false end
    local m = Director.metrics
    local ok, written = pcall(road.flushLog, "navMiss=" .. tostring(m.roadNavMiss or 0)
        .. " ringMiss=" .. tostring(m.roadRingMiss or 0) .. " street=" .. tostring(m.roadStreet or 0)
        .. " ahead=" .. tostring(m.roadAhead or 0) .. " notRoad=" .. tostring(m.roadNotRoad or 0))
    return ok and written == true
end

function Director.streetFallback(road, square, cell, nav)
    if type(road.isStreetSquare) ~= "function" then return false end
    if nav ~= nil and not Director.roadDetect() then return false end
    if not road.isStreetSquare(square, cell, Director.settings.streetRun) then return false end
    Director.metrics.roadStreet = (Director.metrics.roadStreet or 0) + 1
    return true
end

local function roadPoint(px, py, minimum, maximum, fx, fy)
    local point, fallback
    local aimed = tonumber(fx) ~= nil and tonumber(fy) ~= nil and (fx * fx + fy * fy) > 0.01
    pcall(function()
        local road = ProjectALife.Road
        if road == nil then return end
        local cell = getCell()
        if cell == nil then return end
        local metrics = Director.metrics
        local detect = Director.roadDetect()
        for attempt = 1, 24 do

            local nav
            if not detect or attempt % 2 == 1 then nav = Director.navPoint(px, py, minimum, maximum) end
            local candidate = nav or ringPoint(px, py, minimum, maximum)
            if candidate ~= nil then
                local square = cell:getGridSquare(
                    math.floor(candidate.x), math.floor(candidate.y), 0)

                if square == nil then
                    metrics.roadUnloaded = (metrics.roadUnloaded or 0) + 1
                elseif not road.isRoadSquare(square) and not Director.streetFallback(road, square, cell, nav) then
                    metrics.roadNotRoad = (metrics.roadNotRoad or 0) + 1
                    if detect then
                        metrics[nav ~= nil and "roadNavMiss" or "roadRingMiss"] = (metrics[nav ~= nil and "roadNavMiss" or "roadRingMiss"] or 0) + 1
                        if nav ~= nil and type(road.learnNav) == "function" then road.learnNav(square) end
                        if type(road.noteRefused) == "function" then road.noteRefused(square) end
                    end
                else
                    local found = { x = candidate.x, y = candidate.y, z = 0 }
                    if not aimed then point = found return end
                    local dx, dy = candidate.x - px, candidate.y - py
                    local length = math.sqrt(dx * dx + dy * dy)
                    local ahead = length > 0.01 and ((dx * fx + dy * fy) / length)
                        >= (tonumber(Director.settings.aheadCos) or 0.35)
                    if ahead then point = found return end
                    fallback = fallback or found
                end
            end
        end
    end)
    Director.roadLog()
    if point == nil and fallback ~= nil then
        Director.metrics.roadBehind = (Director.metrics.roadBehind or 0) + 1
        return fallback
    end
    if point ~= nil and aimed then Director.metrics.roadAhead = (Director.metrics.roadAhead or 0) + 1 end
    return point
end

local function shorePoint(px, py)
    local zones = ProjectALife.MapZones
    if zones == nil or type(zones.each) ~= "function" then return nil end
    local low = Director.minimum(px, py)
    local high = Director.reach(px, py)
    local pick, seen = nil, 0
    zones.each("water", function(rect)
        local nx = math.max(rect.x, math.min(px, rect.x + rect.w))
        local ny = math.max(rect.y, math.min(py, rect.y + rect.h))
        local dx, dy = px - nx, py - ny
        local flat = math.sqrt(dx * dx + dy * dy)
        if flat >= low and flat <= high and rect.w * rect.h >= 64 then
            seen = seen + 1
            if roll(seen) == 0 then pick = { x = nx, y = ny, dx = dx / flat, dy = dy / flat } end
        end
    end)
    if pick == nil then return nil end
    return { x = math.floor(pick.x + pick.dx * 2), y = math.floor(pick.y + pick.dy * 2), z = 0 }
end

Director.siteReach = 36
Director.siteMetrics = { found = {}, none = {}, reads = 0 }

function Director.siteCount(kind, found)
    local bucket = found and Director.siteMetrics.found or Director.siteMetrics.none
    bucket[kind] = (bucket[kind] or 0) + 1
end

function Director.shoreSites(point, options)
    local fish = ProjectALife.ActivityFishing
    if fish == nil or type(fish.shoreSites) ~= "function" or type(getCell) ~= "function" then
        return nil, "no_shore_near"
    end
    local cell = getCell()
    if cell == nil then return nil, "no_shore_near" end
    options = type(options) == "table" and options or {}
    local ok, posts, reads = pcall(fish.shoreSites, cell, point.x, point.y, {
        count = options.count, fx = options.fx, fy = options.fy, z = math.floor(tonumber(point.z) or 0) })
    Director.siteMetrics.reads = Director.siteMetrics.reads + (tonumber(reads) or 0)
    if not ok or type(posts) ~= "table" or #posts == 0 then return nil, "no_shore_near" end
    return posts
end

function Director.openGround(cell, road, x, y, z)
    local square = cell:getGridSquare(x, y, z)
    if square == nil or square:isOutside() ~= true or square:getBuilding() ~= nil
            or square:isFree(true) ~= true then return false end
    if road ~= nil and road.isRoadSquare(square) then return false end
    for _, probe in ipairs({ { 6, 0 }, { -6, 0 }, { 0, 6 }, { 0, -6 } }) do
        local near = cell:getGridSquare(x + probe[1], y + probe[2], z)
        if near ~= nil and near:getBuilding() ~= nil then return false end
    end
    return true
end

function Director.nearbySquares(point, limit, step, visit)
    local cell = getCell()
    if cell == nil then return nil end
    local cx, cy, z = math.floor(point.x), math.floor(point.y), math.floor(tonumber(point.z) or 0)
    for radius = 0, limit do
        local dense = radius <= 6
        if dense or radius % step == 0 then
            for dx = -radius, radius do
                for dy = -radius, radius do
                    if math.max(math.abs(dx), math.abs(dy)) == radius and (dense or (dx + dy) % step == 0) then
                        local found = visit(cell, cx + dx, cy + dy, z)
                        if found ~= nil then return found end
                    end
                end
            end
        end
    end
    return nil
end

function Director.clearingVisit(cell, x, y, z)
    if Director.openGround(cell, ProjectALife.Road, x, y, z) then return { x = x + 0.5, y = y + 0.5, z = z } end
    return nil
end

function Director.roadVisit(cell, x, y, z)
    local road = ProjectALife.Road
    if road == nil or type(road.isRoadSquare) ~= "function" then return nil end
    local square = cell:getGridSquare(x, y, z)
    if square == nil or not road.isRoadSquare(square) then return nil end
    local point = { x = x + 0.5, y = y + 0.5, z = z }
    if Director.placing.sceneProbe == "blockade" and Director.blockadeRefusal(point) ~= nil then return nil end
    return point
end

function Director.buildingVisit(cell, x, y, z)
    local square = cell:getGridSquare(x, y, z)
    if square ~= nil and square:getBuilding() ~= nil then return { x = x + 0.5, y = y + 0.5, z = z } end
    return nil
end

function Director.upperVisit(cell, x, y, z)
    local square = cell:getGridSquare(x, y, z)
    if square == nil or square:getBuilding() == nil then return nil end
    local posts = ProjectALife.UpperPosts
    if posts == nil or type(posts.findUpperFloorPosts) ~= "function" then return nil end
    local found = posts.findUpperFloorPosts(x, y, 0, 4)
    if type(found) == "table" and #found > 0 then return { x = found[1].x, y = found[1].y, z = found[1].z } end
    return nil
end

function Director.townVisit(cell, x, y, z)
    if inTown(x, y) then return { x = x + 0.5, y = y + 0.5, z = z } end
    return nil
end

Director.siteVisits = {
    clearing = { visit = "clearingVisit", step = 2, none = "no_clearing_near" },
    road = { visit = "roadVisit", step = 2, none = "no_road_near" },
    building = { visit = "buildingVisit", step = 2, none = "no_building_near" },
    upper_building = { visit = "upperVisit", step = 2, none = "no_upper_floor_near" },
    town = { visit = "townVisit", step = 3, none = "no_town_near" },
}

function Director.siteSearch(definition, anchor, options)
    local placement = tostring(definition.placement or "town")
    options = type(options) == "table" and options or {}
    local reach = tonumber(options.reach) or Director.siteReach
    if placement == "shore" then
        local posts, why = Director.shoreSites(anchor, { count = options.count or 3, fx = options.fx, fy = options.fy })
        if posts == nil then return nil, why end
        return { x = posts[1].x, y = posts[1].y, z = posts[1].z, kind = placement, slots = posts }
    end
    if placement == "poi" then
        local poi = ProjectALife.POI
        if poi == nil or type(poi.search) ~= "function" then return nil, "no_poi_near" end
        local found = poi.search(anchor.x, anchor.y, reach * 2, definition.poi)
        if type(found) ~= "table" or #found == 0 then return nil, "no_poi_near" end
        local best, bestFlat
        for _, room in ipairs(found) do
            local flat = (room.x - anchor.x) ^ 2 + (room.y - anchor.y) ^ 2
            if bestFlat == nil or flat < bestFlat then best, bestFlat = room, flat end
        end
        return { x = best.x, y = best.y, z = best.z or 0, kind = placement }
    end
    local row = Director.siteVisits[placement]
    if row == nil then return nil, "no_site_rule" end
    Director.placing.sceneProbe = definition.scene
    local point = Director.nearbySquares(anchor, reach, row.step, Director[row.visit])
    Director.placing.sceneProbe = nil
    if point == nil then return nil, row.none end
    point.kind = placement
    return point
end

function Director.siteFor(definition, anchor, options)
    if type(definition) ~= "table" or type(anchor) ~= "table" then return nil, "no_site_rule" end
    local ok, site, why = pcall(Director.siteSearch, definition, anchor, options)
    local kind = tostring(definition.placement or "town")
    if not ok then
        Director.placing.sceneProbe = nil
        Director.siteCount(kind, false)
        return nil, "site_error"
    end
    Director.siteCount(kind, site ~= nil)
    return site, why
end

local function clearingPoint(px, py)
    local point
    pcall(function()
        local road = ProjectALife.Road
        local cell = getCell()
        if cell == nil then return end
        for _ = 1, 24 do
            local candidate = ringPoint(px, py)
            if candidate ~= nil and not inTown(candidate.x, candidate.y) then
                local square = cell:getGridSquare(
                    math.floor(candidate.x), math.floor(candidate.y), 0)
                local ok = square ~= nil and square:isOutside()
                    and square:getBuilding() == nil
                    and square:isFree(true)
                    and not (road ~= nil and road.isRoadSquare(square))
                if ok then

                    for _, probe in ipairs({ { 6, 0 }, { -6, 0 }, { 0, 6 }, { 0, -6 } }) do
                        local near = cell:getGridSquare(
                            math.floor(candidate.x + probe[1]),
                            math.floor(candidate.y + probe[2]), 0)
                        if near ~= nil and near:getBuilding() ~= nil then
                            ok = false
                            break
                        end
                    end
                end
                if ok then
                    point = { x = candidate.x, y = candidate.y, z = 0 }
                    return
                end
            end
        end
    end)
    return point
end

local function upperPoint(px, py)
    local point
    pcall(function()
        local posts = ProjectALife.UpperPosts
        if posts == nil or type(posts.findUpperFloorPosts) ~= "function" then return end
        for _ = 1, 12 do
            local candidate = townPoint(px, py)

            if candidate ~= nil and insideRing(px, py, candidate) then
                local found = posts.findUpperFloorPosts(candidate.x, candidate.y, 0, 4)
                if type(found) == "table" and #found > 0 and insideRing(px, py, found[1]) then
                    point = { x = found[1].x, y = found[1].y, z = found[1].z }
                    return
                end
            end
        end
    end)
    return point
end

local function poiPoint(definition, px, py)
    local point
    pcall(function()
        local poi = ProjectALife.POI
        if poi == nil or type(poi.search) ~= "function" then return end
        local found = poi.search(px, py, Director.reach(px, py), definition.poi)
        if type(found) ~= "table" or #found == 0 then return end

        local ringed = {}
        for _, room in ipairs(found) do
            if insideRing(px, py, room) then ringed[#ringed + 1] = room end
        end
        if #ringed == 0 then return end
        local chosen = ringed[roll(math.min(#ringed, 4)) + 1] or ringed[1]
        point = { x = chosen.x, y = chosen.y, z = chosen.z or 0 }
    end)
    return point
end

Director.buildingTries = 16

function Director.buildingTry(px, py, cell)
    local candidate = townPoint(px, py) or ringPoint(px, py)
    if candidate ~= nil and insideRing(px, py, candidate) then
        local square = cell:getGridSquare(
            math.floor(candidate.x), math.floor(candidate.y), 0)
        if square ~= nil and square:getBuilding() ~= nil then
            return { x = candidate.x, y = candidate.y, z = 0 }
        end
    end
    return nil
end

local function buildingPoint(px, py)
    local gotCell, cell = pcall(getCell)
    if not gotCell or cell == nil then return nil end
    for _ = 1, Director.buildingTries do
        local ok, point = pcall(Director.buildingTry, px, py, cell)
        if not ok then return nil end
        if point ~= nil then return point end
    end
    return nil
end

function Director.refusePlacement(reason)
    reason = tostring(reason or "unknown")
    if Director.rollPending == nil then Director.lastRoll.refused = reason end
    Director.placeRefusals[reason] = (Director.placeRefusals[reason] or 0) + 1
end

Director.installations = {
    blockade = true, highway_ambush = true, rooftop_snipers = true,
    camp = true, outpost = true,
}

function Director.isInstallation(definition)
    return type(definition) == "table"
        and Director.installations[tostring(definition.id)] == true
end

function Director.zoneGate(installation)
    local policy = ProjectALife.SpawnPolicy
    if policy == nil or type(policy.context) ~= "function" or type(policy.zoneRefusal) ~= "function" then
        return nil
    end
    local context = policy.context({})
    if context == nil then return nil end
    local factions3 = ProjectALife.Factions3
    local boost = 1
    if factions3 ~= nil and type(factions3.directorScale) == "function" then boost = factions3.directorScale("zoneBudget") end
    return { context = context, options = { installation = installation == true },
        left = math.max(0, math.floor((tonumber(Director.settings.zoneBudget) or 0) * boost)) }
end

function Director.zoneBlocks(gate, x, y, z)
    if gate == nil then return false end
    local at = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = math.floor(tonumber(z) or 0) }
    return ProjectALife.SpawnPolicy.zoneRefusal(at, gate.options, gate.context) ~= nil
end

function Director.zoneSpare(job, point)
    local gate = job.gate
    if gate == nil or gate.left <= 0 or not Director.zoneBlocks(gate, point.x, point.y, point.z) then
        return false
    end
    gate.left = gate.left - 1
    job.attempt = job.attempt - 1
    Director.metrics.zoneRedraws = (Director.metrics.zoneRedraws or 0) + 1
    return true
end

Director.bandAngles = 36

function Director.bandOpen(px, py)
    local gate = Director.zoneGate(true)
    if gate == nil then return true end
    local low = Director.minimum(px, py)
    local high = math.max(low, Director.reach(px, py))
    for ring = 0, 2 do
        local radius = low + (high - low) * ring / 2
        for index = 0, Director.bandAngles - 1 do
            local angle = index * (2 * math.pi / Director.bandAngles)
            if not Director.zoneBlocks(gate, px + math.cos(angle) * radius, py + math.sin(angle) * radius, 0) then
                return true
            end
        end
    end
    return false
end

function Director.installationClosed(candidate, px, py, memo)
    if tonumber(Director.settings.repickClosed) == 0 or not Director.isInstallation(candidate) then return false end
    local encounters = ProjectALife.Encounters
    if encounters ~= nil and encounters.onlyId ~= nil then return false end
    if memo.open == nil then
        memo.open = Director.bandOpen(px, py)
        if not memo.open then Director.metrics.zoneClosed = (Director.metrics.zoneClosed or 0) + 1 end
    end
    return memo.open == false
end

local function validated(point, installation)

    local locks = ProjectALife.RegionLocks
    if locks ~= nil and type(locks.refuse) == "function" and locks.refuse(point.x, point.y) then
        Director.refusePlacement("region_locked")
        return nil
    end
    local fairness = ProjectALife.SpawnFairness
    if fairness ~= nil and fairness.enabled() and type(fairness.windowOk) == "function"
            and not fairness.windowOk(point.x, point.y) then
        Director.refusePlacement("fair_window")
        return nil
    end
    local policy = ProjectALife.SpawnPolicy
    if policy == nil or type(policy.check) ~= "function" then return point end
    local ok, reason = policy.check(point, { installation = installation == true })
    if ok then return point end
    if reason == "square_blocked" and type(policy.find) == "function" then
        local slid = policy.find(point, { searchRadius = 6, installation = installation == true })
        if slid ~= nil then return { x = slid.x, y = slid.y, z = slid.z } end
    end
    Director.refusePlacement(reason)
    return nil
end

function Director.parkingAt(x, y)
    if type(getVehicleZoneAt) ~= "function" then return false end
    local parking = false
    pcall(function()
        local zone = getVehicleZoneAt(x, y, 0)
        if zone == nil then return end
        local name = ""
        if type(zone.getName) == "function" then name = string.lower(tostring(zone:getName() or "")) end
        parking = name == "" or string.find(name, "parking", 1, true) ~= nil
    end)
    return parking
end

function Director.roadSegment(point)
    local road = ProjectALife.Road
    local cell = type(getCell) == "function" and getCell() or nil
    if road == nil or cell == nil or type(road.pavedRun) ~= "function" then return false, "blockade_no_road" end
    local x, y = math.floor(point.x), math.floor(point.y)
    local square = cell:getGridSquare(x, y, 0)
    if square == nil then return false, "blockade_unloaded" end
    if not road.isPavedSurface(square) then return false, "blockade_off_road" end
    local settings = Director.settings
    local runMin = math.max(2, math.floor(tonumber(settings.blockadeRoadRun) or 20))
    local widthMax = math.max(2, math.floor(tonumber(settings.blockadeRoadWidth) or 18))
    local span = math.max(runMin, widthMax + 1)
    local runX = road.pavedRun(cell, x, y, 0, 1, 0, span)
    local runY = road.pavedRun(cell, x, y, 0, 0, 1, span)
    local ax, ay
    if type(road.axisAt) == "function" then ax, ay = road.axisAt(square) end
    if ax == nil then
        if runX > runY then ax, ay = 1, 0
        elseif runY > runX then ax, ay = 0, 1
        else return false, "blockade_no_axis" end
    end
    local along, across = runY, runX
    if ax ~= 0 then along, across = runX, runY end
    if along < runMin then return false, "blockade_short_road" end
    if across > widthMax then return false, "blockade_wide_road" end
    for step = -7, 7 do
        if Director.parkingAt(x + ay * step, y + ax * step) then return false, "blockade_parking" end
    end
    for _, offset in ipairs({ -5, 5 }) do
        local qx, qy = x + ax * offset, y + ay * offset
        local probe = cell:getGridSquare(qx, qy, 0)
        if probe == nil or not road.isPavedSurface(probe) then return false, "blockade_short_road" end
        if road.pavedRun(cell, qx, qy, 0, ay, ax, widthMax + 1) > widthMax then
            return false, "blockade_wide_road"
        end
    end
    return true, ax, ay
end

function Director.blockadeRefusal(point)
    local kit = ProjectALife.SceneKit
    if kit ~= nil and type(kit.siteRefusal) == "function" then
        local refusal = kit.siteRefusal("blockade", point)
        if refusal ~= nil then return refusal end
    end
    local ok, reason = Director.roadSegment(point)
    if not ok then return reason end
    return nil
end

function Director.blockadeCapped(px, py)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.capReached) ~= "function" then return false end
    return kit.capReached("blockade", px, py) == true
end

function Director.bindScene(spawnResult)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.bind) ~= "function" or type(spawnResult) ~= "table" then return false end
    local plan = spawnResult.plan
    if type(plan) ~= "table" or plan.key == nil or spawnResult.groupId == nil then return false end
    return kit.bind(plan.key, spawnResult.groupId) == true
end

function Director.sceneUpkeep(now)
    local kit = ProjectALife.SceneKit
    if kit == nil or type(kit.tick) ~= "function" then return 0 end
    local ok, removed = pcall(kit.tick, now)
    return ok and (tonumber(removed) or 0) or 0
end

Director.claimsBuilding = { building = true, poi = true, upper_building = true }

function Director.claimed(point)
    local policy = ProjectALife.SpawnPolicy
    if policy == nil or type(policy.claimBuilding) ~= "function" then return point end
    local ok, reason = policy.claimBuilding({ x = point.x, y = point.y, z = point.z or 0 })
    if ok == true then return point end
    Director.refusePlacement(reason or "building_claim")
    return nil
end

function Director.placeOpen(definition, px, py, fx, fy, early, claim)
    local classes = definition.locations
    if type(classes) ~= "table" or #classes == 0 then classes = { "anywhere" } end

    local townHere = Director.placing.townHere
    Director.placing.townHere = nil
    if townHere == false then
        local kept = {}
        for _, class in ipairs(classes) do
            if class ~= "city" then kept[#kept + 1] = class end
        end
        classes = #kept > 0 and kept or { "outside_city" }
    end
    local wanted = classes[roll(#classes) + 1]

    if early and wanted ~= "city" then
        for _, class in ipairs(classes) do
            if class == "city" then wanted = "city" break end
        end
    end

    local placement = tostring(definition.placement or "town")
    return { definition = definition, px = px, py = py, fx = fx, fy = fy, claim = claim,
        wanted = wanted, placement = placement, label = placement ~= "town" and placement or wanted,
        attempts = Director.attempts(), attempt = 0, inner = 0, units = 0,
        gate = Director.zoneGate(Director.isInstallation(definition)) }
end

function Director.placeAttemptPoint(job)
    local placement, px, py = job.placement, job.px, job.py
    local definition, wanted = job.definition, job.wanted
    local point
    if placement == "road" then
        point = roadPoint(px, py, nil, nil, job.fx, job.fy)
    elseif placement == "upper_building" then
        point = upperPoint(px, py)
    elseif placement == "poi" then
        point = poiPoint(definition, px, py)
    elseif placement == "building" then
        point = buildingPoint(px, py)
    elseif placement == "clearing" then
        point = clearingPoint(px, py)
    elseif placement == "shore" then
        point = shorePoint(px, py)
    elseif wanted == "city" then
        point = townPoint(px, py)
        if point ~= nil and not insideRing(px, py, point) then point = nil end
    else
        point = ringPoint(px, py)
        if wanted == "outside_city" and point ~= nil
                and inTown(point.x, point.y) then
            point = nil
        end
    end
    return point
end

function Director.placeAttemptEnd(job, point)
    local definition, placement, claim = job.definition, job.placement, job.claim
    if point ~= nil and Director.zoneSpare(job, point) then return end
    if point ~= nil then point = validated(point, Director.isInstallation(definition)) end
    if point ~= nil and definition.scene == "blockade" then
        local refusal = Director.blockadeRefusal(point)
        if refusal ~= nil then
            Director.refusePlacement(refusal)
            point = nil
        end
    end
    if point ~= nil and definition.stance == "blockade" then
        local fairness = ProjectALife.SpawnFairness
        local why = fairness ~= nil and type(fairness.checkpointRefusal) == "function"
            and fairness.checkpointRefusal(point) or nil
        if why ~= nil then
            Director.refusePlacement(why)
            point = nil
        end
    end
    if point ~= nil and Director.claimsBuilding[placement] == true then point = Director.claimed(point) end
    local faction
    if point ~= nil and type(claim) == "function" then
        faction = claim(point)
        if faction == Director.claimWait then
            job.claimPoint = point
            Director.more()
            return
        end
        if faction == nil then
            Director.refusePlacement("no_faction_here")
            point = nil
        end
    end
    if point ~= nil then
        job.point, job.faction, job.done = point, faction, true
    end
end

function Director.placeStep(job, budgetMs, clock)
    local began = budgetMs ~= nil and clock ~= nil and clock() or 0
    if Director.claimResume(job, budgetMs) then return false end
    while job.done ~= true do
        if job.open ~= true then
            if job.attempt >= job.attempts then
                job.done = true
            else
                job.attempt = job.attempt + 1
                job.inner = 0
                job.open = true
            end
        end
        if job.done ~= true then
            local point
            local finished = true
            job.units = job.units + 1
            if job.placement == "building" then
                job.inner = job.inner + 1
                local gotCell, cell = pcall(getCell)
                if gotCell and cell ~= nil then
                    local fine, found = pcall(Director.buildingTry, job.px, job.py, cell)
                    if fine then point = found end
                    finished = not fine or point ~= nil or job.inner >= Director.buildingTries
                end
            else
                point = Director.placeAttemptPoint(job)
            end
            if finished then
                job.open = false
                Director.placeAttemptEnd(job, point)
                if job.claimPoint ~= nil then return false end
            end
            if job.done ~= true and job.maxUnits ~= nil and job.units >= job.maxUnits then job.done = true end
            if job.done ~= true and budgetMs ~= nil and clock() - began >= budgetMs then return false end
        end
    end
    return true
end

function Director.placeRun(job)
    Director.placeStep(job, nil, nil)
    return job
end

local function place(definition, px, py, fx, fy, early, claim)
    local job = Director.placeRun(Director.placeOpen(definition, px, py, fx, fy, early, claim))
    if job.point ~= nil then return job.point, job.label, job.faction end
    return nil, job.label
end

Director.roadWatch = { nextAtMs = 0, armedUntilMs = 0 }
Director.roadSettings = { tiles = 220, kmh = 22, cooldownMs = 240000 }

function Director.watchRoads(now)
    local odometer = ProjectALife.Odometer
    local encounters = ProjectALife.Encounters
    local service = ProjectALife.DebugService
    if odometer == nil or encounters == nil or service == nil then return 0 end
    if now < (tonumber(Director.roadWatch.nextAtMs) or 0) then return 0 end
    Director.roadWatch.nextAtMs = now + 500
    local placed = 0
    pcall(function()

        local roster = {}
        pcall(function()
            local players = getOnlinePlayers and getOnlinePlayers() or nil
            if players ~= nil then
                for index = 0, players:size() - 1 do
                    roster[#roster + 1] = players:get(index)
                end
            end
        end)
        if #roster == 0 then
            pcall(function()
                local solo = getPlayer and getPlayer() or nil
                if solo ~= nil then roster[1] = solo end
            end)
        end
        for _, player in ipairs(roster) do

            local read = player ~= nil and odometer.sample(player, now) or nil
            if read ~= nil then

                local key = tostring(read.id)
                Director.roadWatch.armed = Director.roadWatch.armed or {}
                local armedUntil = tonumber(Director.roadWatch.armed[key]) or 0
                if now >= armedUntil
                        and odometer.armed(read, Director.roadSettings.tiles,
                            Director.roadSettings.kmh) then

                    local definition = nil
                    for _, candidate in ipairs(encounters.definitions or {}) do

                        local live = encounters.onlyId == nil
                            or candidate.id == encounters.onlyId
                        if live and candidate.trigger == "vehicle_distance" then
                            definition = candidate
                            break
                        end
                    end
                    if definition ~= nil then

                        local lead = 34
                        local point = {
                            x = math.floor(read.x + read.hx * lead),
                            y = math.floor(read.y + read.hy * lead),
                            z = 0,
                        }

                        point = validated(point, true)
                        local fairness = ProjectALife.SpawnFairness
                        if point ~= nil and fairness ~= nil and not fairness.typeAllowed(definition.id,
                                fairness.kindAt(point.x, point.y)) then
                            fairness.noteCut("rural_type")
                            point = nil
                        end
                        local catalog = ProjectALife.Catalog and ProjectALife.Catalog.current or nil
                        local faction = point ~= nil and ProjectALife.FactionSpawnRules.pick(
                            catalog, point, definition.id, roll(1000) / 1000, true) or nil
                        local wanted = faction and Director.partySize(faction, definition, roll(1000) / 1000) or 0
                        wanted = math.min(wanted, Director.capacityLeft())
                        local ok, _, spawnResult = false, nil, nil
                        if faction and wanted > 0 then
                        ok, _, spawnResult = ProjectALife.WorldPressure.spawn(service, player, {
                            requestId = "ambush:" .. tostring(now)
                                .. ((ProjectALife.Experiments == nil or type(ProjectALife.Experiments.enabled) ~= "function"
                                    or ProjectALife.Experiments.enabled("qadeep_encounter_roads") == true)
                                    and (":" .. tostring(read.id)) or ""),
                            origin = "director",
                            count = wanted,

                            profileIds = service.hostileProfileIds(wanted, now, faction.id, true),
                            factionId = faction.id,
                            x = point.x, y = point.y, z = 0,
                            distance = 0, separation = 2, radius = 20,
                            mode = definition.mode or "guard",
                            profile = definition.profile,
                            conducts = definition.conducts,
                            animation = "normal",
                            encounterId = definition.id,
                            stance = definition.stance,
                            heading = Director.headingFor(definition, point),
                        }, worldHours() or 0)
                        end

                        Director.roadWatch.armed[key] = now
                            + (ok and Director.roadSettings.cooldownMs or 20000)
                        if ok then
                            placed = placed + 1
                            odometer.forget(read.id)
                            pcall(function()
                                local log = ProjectALife.EncounterLog
                                if log ~= nil then
                                    log.record(definition, point,
                                        definition.minCount or 3, "road",
                                        spawnResult and spawnResult.groupId)
                                end
                            end)
                        end
                    end
                end
            end
        end
    end)
    return placed
end

local function hostileOnlyFor(definition)
    return definition.id == "raid" or definition.id == "fullscale_raid"
        or definition.id == "assassination" or definition.id == "drive_by"
end

function Director.carRollAllowed(candidate)
    local settings = ProjectALife.Settings
    local current = type(settings) == "table" and settings.current or nil
    if type(current) == "table" then
        if candidate.id == "drive_by" and current.carDriveBy == false then return false end
        if candidate.id == "pull_up" and current.carPullUp == false then return false end
        if current.carEncounterPercent ~= nil and (tonumber(current.carEncounterPercent) or 0) <= 0 then return false end
    end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals == nil or type(arrivals.enabled) ~= "function" then return false end
    local ok, enabled = pcall(arrivals.enabled)
    return ok and enabled and true or false
end

Director.chaosHours = 72
Director.chaosScale = 1.5
function Director.outbreakChaos(age)
    local settings = ProjectALife.Settings
    local current = settings ~= nil and settings.current or nil
    if type(current) ~= "table" or current.realisticOutbreak ~= true then return 1 end
    if (tonumber(age) or 0) >= Director.chaosHours then return 1 end
    return Director.tierBoost(Director.chaosScale)
end

function Director.tierBoost(value)
    local factions3 = ProjectALife.Factions3
    if factions3 == nil or type(factions3.tierBoost) ~= "function" then return value end
    return factions3.tierBoost(value)
end

local function settlePending(service, now)
    local outcomes = type(service) == "table" and service.groupOutcomes or nil
    for requestId, since in pairs(Director.pending) do
        local outcome = type(outcomes) == "table" and outcomes[requestId] or nil
        if outcome ~= nil then
            Director.pending[requestId] = nil
            if (tonumber(outcome.active) or 0) > 0 then
                Director.metrics.spawned = Director.metrics.spawned + 1
            else
                Director.refusals.place_failed = (Director.refusals.place_failed or 0) + 1
            end
            emit("encounter_placed", { requestId = requestId,
                active = outcome.active, failed = outcome.failed })
        elseif now - (tonumber(since) or now) > 300000 then

            Director.pending[requestId] = nil
            Director.refusals.never_settled = (Director.refusals.never_settled or 0) + 1
        end
    end
end

local function report(now)
    -- #405: a roll waiting for its car's road search reports when the spawn ran.
    if Director.reportHeld == true then
        Director.reportHeld = nil
        return
    end
    local last, outcome = Director.lastRoll, tostring(Director.lastOutcome)
    local landed = string.sub(outcome, 1, 8) == "spawned:"
    if not landed then
        Director.refusals[outcome] = (Director.refusals[outcome] or 0) + 1
    end
    emit("encounter_roll", { roll = Director.metrics.rolls, outcome = outcome,
        definition = last.definition, faction = last.faction, count = last.count,
        x = last.x, y = last.y, hours = last.hours, refused = last.refused })
    local state = Director.printState
    if landed or now - (tonumber(state.lastMs) or 0) >= 2000 then
        state.lastMs = now
        local line = "[ALIFE-ENCOUNTER] roll=" .. tostring(Director.metrics.rolls)
            .. " outcome=" .. outcome
            .. " def=" .. tostring(last.definition or "-")
            .. " faction=" .. tostring(last.faction or "-")
            .. " count=" .. tostring(last.count or 0)

            .. (last.refused ~= nil and (" refused=" .. tostring(last.refused)) or "")

            .. (last.px ~= nil and (" at=" .. tostring(last.px) .. "," .. tostring(last.py)) or "")
            .. Director.spawnText(last)
        if type(Director.adapters.print) == "function" then
            pcall(Director.adapters.print, line)
        else
            pcall(print, line)
        end
    end
end

function Director.spawnText(last)
    if type(last) ~= "table" or tonumber(last.x) == nil or tonumber(last.px) == nil then return "" end
    local dx, dy = tonumber(last.x) - last.px, (tonumber(last.y) or 0) - (tonumber(last.py) or 0)
    local d = math.sqrt(dx * dx + dy * dy)
    local text = " spawn=" .. tostring(math.floor(tonumber(last.x))) .. "," .. tostring(math.floor(tonumber(last.y) or 0))
        .. " dist=" .. tostring(math.floor(d + 0.5))
    local fx, fy = tonumber(last.fx), tonumber(last.fy)
    if fx ~= nil and fy ~= nil and d > 0.001 and fx * fx + fy * fy > 0.000001 then
        local angle = (math.atan2 or math.atan)(math.abs(dx * fy - dy * fx), dx * fx + dy * fy)
        text = text .. " off=" .. tostring(math.floor(math.deg(angle) + 0.5))
    end
    return text
end

function Director.qaLine()
    local metrics = Director.metrics
    local keys = {}
    for key in pairs(Director.refusals) do keys[#keys + 1] = key end
    table.sort(keys)
    local refused = ""
    for _, key in ipairs(keys) do
        refused = refused .. (refused == "" and "" or ",") .. key .. "=" .. tostring(Director.refusals[key])
    end

    local placeKeys = {}
    for key in pairs(Director.placeRefusals or {}) do placeKeys[#placeKeys + 1] = key end
    table.sort(placeKeys)
    local placed = ""
    for _, key in ipairs(placeKeys) do
        placed = placed .. (placed == "" and "" or ",") .. key .. "=" .. tostring(Director.placeRefusals[key])
    end
    local siteText = ""
    for _, bucket in ipairs({ "found", "none" }) do
        local names = {}
        for key in pairs(Director.siteMetrics[bucket]) do names[#names + 1] = key end
        table.sort(names)
        for _, key in ipairs(names) do
            siteText = siteText .. (siteText == "" and "" or ",") .. bucket .. ":" .. key .. "="
                .. tostring(Director.siteMetrics[bucket][key])
        end
    end
    return "EncounterDirector: rolls=" .. tostring(metrics.rolls)
        .. " accepted=" .. tostring(metrics.accepted)
        .. " spawned=" .. tostring(metrics.spawned)
        .. " forfeits=" .. tostring(metrics.forfeits)
        .. " next=" .. tostring(Director.nextRollAtHours)
        .. " reach=" .. tostring(Director.reach())
        .. " last=" .. tostring(Director.lastOutcome)
        .. " refused=" .. (refused == "" and "-" or refused)
        .. " place=" .. (placed == "" and "-" or placed)
        .. " sites=" .. (siteText == "" and "-" or siteText) .. "/reads:" .. tostring(Director.siteMetrics.reads)
        .. " road=" .. tostring(metrics.roadAhead or 0) .. "/" .. tostring(metrics.roadBehind or 0)
        .. "/unloaded:" .. tostring(metrics.roadUnloaded or 0)
        .. "/notroad:" .. tostring(metrics.roadNotRoad or 0)
        .. "/street:" .. tostring(metrics.roadStreet or 0)
        .. "/navmiss:" .. tostring(metrics.roadNavMiss or 0)
        .. "/ringmiss:" .. tostring(metrics.roadRingMiss or 0)
        .. " fastRetries=" .. tostring(metrics.fastRetries or 0)
        .. " lastBlock=" .. tostring(ProjectALife.WorldPressure ~= nil and type(ProjectALife.WorldPressure.metrics) == "table" and ProjectALife.WorldPressure.metrics.lastBlock or "-")
        .. " placing=" .. tostring(metrics.placeParked or 0) .. "/" .. tostring(metrics.placeSlices or 0)
        .. "/" .. tostring(metrics.placeDropped or 0)
        .. " hostileCapped=" .. tostring(metrics.hostileCapPicks or 0)
        .. " zoneRedraws=" .. tostring(metrics.zoneRedraws or 0)
        .. " zoneClosed=" .. tostring(metrics.zoneClosed or 0)
end

Director.claimSliceMs = 2
Director.claimWait = { wait = true }

function Director.encounterOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf29_encounter_slice") == true
end

function Director.claimClock()
    return Director.sliceClock(Director.claimSliceMs) or function() return 0 end
end

function Director.more()
    local slice = ProjectALife.TickSlice
    Director.pumpOwed = true
    if slice ~= nil and type(slice.more) == "function" then slice.more("encounter_director") end
end

function Director.busy()
    return Director.rollPending ~= nil or Director.prep ~= nil
end

function Director.slotTicks()
    local slice = ProjectALife.TickSlice
    if slice == nil then return nil end
    return tonumber(slice.ticksNow)
end

function Director.prepStart(now, hours, player, opts)
    Director.prep = { now = now, hours = hours, player = player, profession = Director.professionOf(player),
        lastRoll = Director.lastRoll, onlyId = opts and opts.onlyId, traffic = opts and opts.traffic }
    return Director.prepPump(now)
end

function Director.prepStep(prep)
    local rules = ProjectALife.FactionSpawnRules
    if type(rules.ownersBegin) ~= "function" or rules.encounterOwners ~= rules.encounterOwnersAll then return true end
    if prep.job == nil then
        prep.catalog = ProjectALife.Catalog and ProjectALife.Catalog.current or nil
        prep.day, prep.hour = (tonumber(prep.hours) or 0) / 24, hourOfDay()
        prep.job = rules.ownersBegin(prep.catalog, prep.day, prep.hour)
    end
    local clock = Director.claimClock()
    rules.professionContext = prep.profession
    local ok, done = pcall(rules.ownersStep, prep.job, clock() + Director.claimSliceMs, clock)
    rules.professionContext = nil
    if not ok then
        Director.prep = nil
        error(done, 0)
    end
    return done
end

function Director.prepRoll(prep)
    Director.prep = nil
    local rules = ProjectALife.FactionSpawnRules
    if prep.job ~= nil then
        rules.ownersReady = { owners = prep.job.owners, catalog = prep.catalog, day = prep.day, hour = prep.hour }
    end
    rules.professionContext = prep.profession
    local slice = ProjectALife.TickSlice
    local rollAt = slice ~= nil and slice.clock() or nil
    if prep.lastRoll ~= nil then Director.lastRoll = prep.lastRoll end
    local enc = ProjectALife.Encounters
    local keepId, keepFlag = enc and enc.onlyId, Director.trafficRoll
    if prep.traffic == true then
        if enc ~= nil then enc.onlyId = prep.onlyId end
        Director.trafficRoll = true
    end
    Director.prepRolling = true
    local rolled, placed = pcall(Director.rollOnce, prep.now, prep.hours, prep.player, Director.placeBudgetMs)
    Director.prepRolling = nil
    if prep.traffic == true then
        if enc ~= nil then enc.onlyId = keepId end
        Director.trafficRoll = keepFlag
    end
    if rollAt ~= nil then slice.note("encounter:roll", rollAt, 1, false) end
    rules.professionContext = nil
    rules.ownersReady = nil
    if not rolled then error(placed, 0) end
    if Director.rollPending == nil and prep.traffic ~= true then report(prep.now) end
    return placed
end

function Director.resumeNow(now)
    local ctx = Director.rollPending
    if ctx == nil then return 0 end
    local rules = ProjectALife.FactionSpawnRules
    rules.professionContext = ctx.profession
    local slice = ProjectALife.TickSlice
    local rollAt = slice ~= nil and slice.clock() or nil
    local resumed, finished = pcall(Director.rollResume, now)
    if rollAt ~= nil then slice.note("encounter:resume", rollAt, 1, false) end
    rules.professionContext = nil
    if not resumed then error(finished, 0) end
    if Director.rollPending == nil then report(now) end
    if Director.prep ~= nil then Director.more() end
    return finished
end

function Director.prepPump(now)
    local prep = Director.prep
    if prep == nil then return 0 end
    if Director.rollPending ~= nil then return Director.resumeNow(now) end
    if not Director.prepStep(prep) then
        Director.metrics.ownerSlices = (Director.metrics.ownerSlices or 0) + 1
        Director.more()
        return 0
    end
    return Director.prepRoll(prep)
end

function Director.pumpDue()
    local slice = ProjectALife.TickSlice
    if slice == nil or slice.viaMore == nil or slice.viaMore.encounter_director ~= true then return false end
    slice.viaMore.encounter_director = false
    local owed = Director.pumpOwed == true
    Director.pumpOwed = nil
    if not owed or not Director.encounterOn() then return false end
    local ticks, last = Director.slotTicks(), tonumber(Director.fullTick)
    return ticks ~= nil and last ~= nil and ticks - last < 10
end

function Director.pump(now)
    if Director.prep ~= nil then return Director.prepPump(now) end
    local ctx = Director.rollPending
    if ctx == nil or type(ctx.job) ~= "table" or ctx.job.claimPoint == nil then return 0 end
    local rules = ProjectALife.FactionSpawnRules
    rules.professionContext = ctx.profession
    local slice = ProjectALife.TickSlice
    local rollAt = slice ~= nil and slice.clock() or nil
    local resumed, finished = pcall(Director.rollResume, now)
    if rollAt ~= nil then slice.note("encounter:resume", rollAt, 1, false) end
    rules.professionContext = nil
    if not resumed then error(finished, 0) end
    if Director.rollPending == nil then report(now) end
    return finished
end

function Director.claimSliced()
    local rules = ProjectALife.FactionSpawnRules
    return Director.claimBudgetMs ~= nil and Director.encounterOn() and rules ~= nil and type(rules.listBegin) == "function"
        and type(rules.pickAt) == "function" and rules.pickList == rules.pickListStock
end

function Director.ownerAtSliced(rules, catalog, encounterId, hostile, candidate, claims)
    local unit = claims.unit
    if unit == nil then unit = roll(1000) / 1000 end
    claims.unit = nil
    if claims.rows == nil then
        if claims.job == nil then
            local filter
            local pressure = ProjectALife.WorldPressure
            if type(pressure) == "table" and type(pressure.hostileSaturated) == "function"
                    and pressure.hostileSaturated() == true then
                filter = function(faction) return not rules.hostile(faction) end
                Director.metrics.hostileCapPicks = (Director.metrics.hostileCapPicks or 0) + 1
            end
            if claims.nonHostile == true then filter = function(faction) return not rules.hostile(faction) end end
            if claims.kos ~= nil then
                local inner = filter
                filter = function(faction)
                    if inner ~= nil and inner(faction) ~= true then return false end
                    return claims.kos(faction) == true
                end
            end
            claims.job = rules.listBegin(catalog, encounterId, hostile, nil, nil, nil, filter)
        end
        local clock = Director.claimClock()
        if not rules.listStep(claims.job, clock() + Director.claimSliceMs, clock) then
            claims.unit = unit
            Director.metrics.claimSlices = (Director.metrics.claimSlices or 0) + 1
            return Director.claimWait
        end
        claims.rows, claims.job = claims.job.rows, nil
    end
    local rows = claims.rows
    local match = ProjectALife.CarCrewMatch
    if claims.traffic == true and match ~= nil and type(match.areaRows) == "function" then rows = match.areaRows(rows, candidate) end
    local mix = ProjectALife.HostileFloor
    if mix ~= nil and hostile ~= true and claims.nonHostile ~= true then
        return rules.pickAt(mix.regional(rows, candidate, worldHours() or 0), nil, unit)
    end
    return rules.pickAt(rows, candidate, unit)
end

function Director.claimResume(job, budgetMs)
    Director.claimBudgetMs = budgetMs
    local point = job.claimPoint
    if point == nil then return false end
    job.claimPoint = nil
    local faction = job.claim(point)
    if faction == Director.claimWait then
        job.claimPoint = point
        Director.more()
        return true
    end
    if faction == nil then
        Director.refusePlacement("no_faction_here")
    else
        job.point, job.faction, job.done = point, faction, true
    end
    return false
end

function Director.tick()
    local now = nowMs()
    if Director.pumpDue() then return Director.pump(now) end
    Director.fullTick = Director.slotTicks()

    Director.sceneUpkeep(now)
    if not Director.enabled then
        if Director.rollPending ~= nil then
            Director.carDrop(Director.rollPending, "disabled")
            Director.rollPending = nil
            Director.lastOutcome = "placing_dropped:disabled"
        end
        return 0
    end

    pcall(function()
        local locks = ProjectALife.RegionLocks
        local locator = ProjectALife.PlayerLocator
        if locks == nil or locator == nil then return end
        local positions = {}
        for _, player in ipairs(locator.list() or {}) do
            local p = locator.position(player)
            if p ~= nil then positions[#positions + 1] = p end
        end
        locks.tick(positions)
    end)

    local slice = ProjectALife.TickSlice
    local roadAt = slice ~= nil and slice.clock() or nil
    local roadPlaced = Director.watchRoads(now)
    settlePending(ProjectALife.DebugService, now)
    if roadAt ~= nil then slice.note("encounter:roads", roadAt, 1, false) end

    if Director.prep ~= nil then return Director.prepPump(now) + roadPlaced end
    if Director.rollPending ~= nil then
        local rules = ProjectALife.FactionSpawnRules
        rules.professionContext = Director.rollPending.profession
        local rollAt = slice ~= nil and slice.clock() or nil
        local resumed, finished = pcall(Director.rollResume, now)
        if rollAt ~= nil then slice.note("encounter:resume", rollAt, 1, false) end
        rules.professionContext = nil
        if not resumed then error(finished, 0) end
        if Director.rollPending == nil then report(now) end
        return finished + roadPlaced
    end

    local hours = worldHours()
    if hours == nil or hours < Director.nextRollAtHours then return roadPlaced end

    local player = Director.anyPlayer()
    if player == nil then return roadPlaced end
    local gapHours = math.max(10, Director.settings.intervalMinutes) / 60
    local factions3 = ProjectALife.Factions3
    if factions3 ~= nil and type(factions3.directorScale) == "function" then
        gapHours = gapHours / factions3.directorScale("interval")
    end
    local pace = ProjectALife.SleepPace
    if pace ~= nil then
        Director.nextRollAtHours = pace.nextDue(Director.nextRollAtHours, hours, gapHours)
    else
        Director.nextRollAtHours = hours + gapHours
    end
    Director.metrics.rolls = Director.metrics.rolls + 1
    Director.lastRoll = { hours = hours }
    if Director.encounterOn() then return Director.prepStart(now, hours, player) + roadPlaced end
    local rules = ProjectALife.FactionSpawnRules
    rules.professionContext = Director.professionOf(player)
    local rollAt = slice ~= nil and slice.clock() or nil
    local rolled, placed = pcall(Director.rollOnce, now, hours, player, Director.placeBudgetMs)
    if rollAt ~= nil then slice.note("encounter:roll", rollAt, 1, false) end
    rules.professionContext = nil
    if not rolled then error(placed, 0) end
    if Director.rollPending == nil then report(now) end
    return placed + roadPlaced
end

function Director.professionOf(player)
    local layers = ProjectALife.RelationLayers
    if layers == nil or type(layers.professionOf) ~= "function" then return nil end
    local ok, profession = pcall(layers.professionOf, player)
    return ok and profession or nil
end

function Director.pacing(owners, definition, day, hour)
    local rules, pressure = ProjectALife.FactionSpawnRules, ProjectALife.WorldPressure
    local scale = 1
    if type(owners) == "table" and type(definition) == "table"
            and type(rules) == "table" and type(rules.presence) == "function" then
        local hostile = hostileOnlyFor(definition)
        local weights = owners.any
        if hostile then weights = owners.hostile end
        local reference
        if type(rules.reference) == "function" then reference = rules.reference(definition.id, day, hour, hostile) end
        scale = rules.presence(type(weights) == "table" and weights[definition.id] or 0, reference)
    end
    if type(pressure) == "table" and type(pressure.censusVitality) == "function" then
        scale = scale * pressure.censusVitality()
    end
    return scale
end

function Director.ownerAt(rules, catalog, encounterId, hostile, candidate, claims)
    if Director.claimSliced() then return Director.ownerAtSliced(rules, catalog, encounterId, hostile, candidate, claims) end
    local unit = roll(1000) / 1000
    if type(rules.pickList) ~= "function" or type(rules.pickAt) ~= "function" then
        return rules.pick(catalog, candidate, encounterId, unit, hostile)
    end
    if claims.rows == nil then
        local filter
        local pressure = ProjectALife.WorldPressure
        if type(pressure) == "table" and type(pressure.hostileSaturated) == "function"
                and pressure.hostileSaturated() == true then
            filter = function(faction) return not rules.hostile(faction) end
            Director.metrics.hostileCapPicks = (Director.metrics.hostileCapPicks or 0) + 1
        end
        if claims.nonHostile == true then filter = function(faction) return not rules.hostile(faction) end end
        if claims.kos ~= nil then
            local inner = filter
            filter = function(faction)
                if inner ~= nil and inner(faction) ~= true then return false end
                return claims.kos(faction) == true
            end
        end
        claims.rows = rules.pickList(catalog, encounterId, hostile, nil, nil, nil, filter)
    end
    local rows = claims.rows
    local match = ProjectALife.CarCrewMatch
    if claims.traffic == true and match ~= nil and type(match.areaRows) == "function" then rows = match.areaRows(rows, candidate) end
    local mix = ProjectALife.HostileFloor
    if mix ~= nil and hostile ~= true and claims.nonHostile ~= true then
        return rules.pickAt(mix.regional(rows, candidate, worldHours() or 0), nil, unit)
    end
    return rules.pickAt(rows, candidate, unit)
end

Director.placeBudgetMs = 6
Director.placeMaxAgeMs = 60000
Director.placeDriftTiles = 32

function Director.sliceClock(budgetMs)
    if tonumber(budgetMs) == nil or tonumber(budgetMs) <= 0 then return nil end
    if type(Director.adapters.nowMs) == "function" then return Director.adapters.nowMs end
    if type(getTimestampMs) == "function" then return getTimestampMs end
    return nil
end

function Director.rollOnce(now, hours, chosenPlayer, budgetMs)
    if Director.prep ~= nil and Director.prepRolling ~= true then
        Director.lastOutcome = "director_busy"
        Director.metrics.busyRefused = (Director.metrics.busyRefused or 0) + 1
        return 0
    end
    local encounters = ProjectALife.Encounters
    local service = ProjectALife.DebugService
    if encounters == nil or service == nil
            or type(service.spawnEncounter) ~= "function" then
        Director.lastOutcome = "unavailable"
        return 0
    end

    local player = chosenPlayer or Director.anyPlayer()
    if player == nil then
        Director.lastOutcome = "no_players"
        return 0
    end
    local px, py = 0, 0
    local positioned = pcall(function() px, py = Director.hereOf(player) end)
    if not positioned then
        Director.lastOutcome = "no_position"
        return 0
    end

    Director.lastRoll.px = math.floor(tonumber(px) or 0)
    Director.lastRoll.py = math.floor(tonumber(py) or 0)

    local hour = hourOfDay()

    local catalog = ProjectALife.Catalog and ProjectALife.Catalog.current or nil
    local rules = ProjectALife.FactionSpawnRules
    local day = (tonumber(hours) or 0) / 24

    local owners = rules.encounterOwners(catalog, day, hour)

    local townHere = Director.townNear(px, py)
    local capped = Director.blockadeCapped(px, py)
    local fairness = ProjectALife.SpawnFairness
    local playerKind = "town"
    if fairness ~= nil and fairness.enabled() then playerKind = fairness.kindAt(px, py) end
    local bandMemo = {}
    local world = ProjectALife.WorldDirector
    local forced
    if world ~= nil then forced = world.forceFor(player, px, py, hours) end
    local function eligible(candidate)
        if candidate.id == "assassination" then return false end
        if forced ~= nil and not world.kindAllowed(forced, candidate.id) then return false end
        if candidate.rolled == true and not Director.carRollAllowed(candidate) then return false end
        if capped and candidate.scene == "blockade" then return false end
        if fairness ~= nil and not fairness.typeAllowed(candidate.id, playerKind) then return false end
        local weights = hostileOnlyFor(candidate) and owners.hostile or owners.any
        if not townHere and Director.needsTown(candidate) then return false end
        if (weights[candidate.id] or 0) > 0 and Director.installationClosed(candidate, px, py, bandMemo) then
            return false
        end
        return (weights[candidate.id] or 0) > 0
    end
    local definition = encounters.pick(hour, roll(100000), eligible)
    if definition == nil then
        Director.lastOutcome = "no_legal_encounter"
        return 0
    end
    Director.lastRoll.definition = definition.id
    local raidClass = definition.id == "raid" or definition.id == "fullscale_raid"
    if raidClass and ProjectALife.RaidDirector ~= nil
            and ProjectALife.RaidDirector.state ~= nil then
        Director.lastOutcome = "fullscale_raid_active"
        return 0
    end
    local heat = raidClass and ProjectALife.BaseHeat ~= nil
        and ProjectALife.BaseHeat.target(player) or nil
    if heat ~= nil and heat.cooling then
        Director.lastOutcome = "base_heat_grace"
        return 0
    end

    local pressure = ProjectALife.WorldPressure
    local age = worldHours() or 0

    local early = age < (tonumber(Director.settings.earlyHours) or 0)
    local factions3 = ProjectALife.Factions3
    local boost = 1
    if factions3 ~= nil and type(factions3.directorScale) == "function" then boost = factions3.directorScale("chance") end
    local chance = Director.settings.chance * boost * (heat and heat.mult or 1) * (pressure ~= nil and pressure.at(age) or 1)
        * (early and Director.tierBoost(tonumber(Director.settings.earlyChanceScale) or 1) or 1)
        * Director.outbreakChaos(age) * Director.pacing(owners, definition, day, hour)
    local factor = 1
    if fairness ~= nil then factor = fairness.encounterFactor(definition.id, px, py) end
    local unit = roll(1000)
    if forced == nil and Director.trafficRoll ~= true and unit >= math.floor(math.min(1, chance * factor) * 1000) then
        if factor < 1 and unit < math.floor(math.min(1, chance) * 1000) then fairness.noteCut("rural_density") end
        Director.lastOutcome = "quiet"
        return 0
    end

    local transit = Director.transitOn(Director.trafficRoll == true)
    if not raidClass and not transit and pressure ~= nil and pressure.crowded(px, py, age) then
        Director.lastOutcome = "crowded"
        return 0
    end
    if heat ~= nil and heat.anchor then px, py = heat.x, heat.y end

    local fx, fy
    pcall(function()
        local forward = player:getForwardDirection()
        if forward ~= nil then fx, fy = forward:getX(), forward:getY() end
    end)
    Director.lastRoll.fx, Director.lastRoll.fy = fx, fy

    local hostile = raidClass or definition.id == "assassination" or definition.id == "drive_by"
    local mix = ProjectALife.HostileFloor
    local claims = { nonHostile = forced ~= nil and not (forced == "pity" and mix ~= nil and mix.pityMixed()), traffic = Director.trafficRoll == true }
    local kos = ProjectALife.DrivebyKos
    if kos ~= nil and kos.applies(definition.id) then
        if kos.poolEmpty(rules, catalog, player) then
            Director.lastOutcome = kos.refuse()
            return 0
        end
        claims.kos = kos.filter(player)
    end
    local function ownerAt(candidate)
        return Director.ownerAt(rules, catalog, definition.id, hostile, candidate, claims)
    end
    Director.placing.townHere = townHere
    local ctx = { now = now, hours = hours, player = player, definition = definition,
        age = age, raidClass = raidClass, forced = forced, transit = transit }
    local handled, started = Director.rollBegin(ctx, budgetMs, px, py, fx, fy, early, ownerAt)
    if handled then return started end
    local point, wanted, faction = place(definition, px, py, fx, fy, early, ownerAt)
    return Director.rollFinish(ctx, point, wanted, faction)
end

function Director.rollFinish(ctx, point, wanted, faction)
    local definition, player, now, age = ctx.definition, ctx.player, ctx.now, ctx.age
    age = math.max(tonumber(age) or 0, worldHours() or 0)
    local raidClass = ctx.raidClass
    local fairness = ProjectALife.SpawnFairness
    local pressure = ProjectALife.WorldPressure
    local service = ProjectALife.DebugService
    if point == nil then
        Director.metrics.forfeits = Director.metrics.forfeits + 1
        Director.lastOutcome = "no_placement:" .. tostring(wanted)
        Director.retryFast(true)
        return 0
    end
    if faction == nil then
        local kos = ProjectALife.DrivebyKos
        if kos ~= nil and kos.applies(definition.id) then
            Director.lastOutcome = kos.refuse()
            return 0
        end
        Director.lastOutcome = "no_eligible_faction:" .. definition.id
        return 0
    end
    if fairness ~= nil and not fairness.typeAllowed(definition.id, fairness.kindAt(point.x, point.y)) then
        fairness.noteCut("rural_type")
        Director.lastOutcome = "rural_type:" .. definition.id
        return 0
    end
    Director.lastRoll.faction = faction.id
    local count = Director.partySize(faction, definition, roll(1000) / 1000)
    if count == 0 then Director.lastOutcome = "party_disabled"; return 0 end

    local room = Director.capacityLeft()
    if room < math.max(1, math.floor(tonumber(definition.minCount) or 1)) then
        Director.lastOutcome = "capacity_full"
        return 0
    end
    count = math.min(count, room)
    Director.lastRoll.count, Director.lastRoll.x, Director.lastRoll.y = count, point.x, point.y
    local requestId = "encounter:" .. definition.id .. ":" .. tostring(now)
    local pursuit, pursuitCars
    if definition.id == "drive_by" then
        pursuit = require "ProjectALife/Driving/ALifePursuitServer"
        pursuitCars = pursuit.reserve(requestId, player, age, now, roll(1000) / 1000, room)
        if pursuitCars then count = pursuitCars * 2; Director.lastRoll.count = count end
    end
    local spawnArgs = {
        requestId = requestId,
        pursuit = pursuitCars and requestId or nil,

        origin = "director",
        count = count,
        x = point.x, y = point.y, z = point.z,
        distance = 0, separation = 2, radius = 24,
        mode = definition.mode or "roam",
        profile = definition.profile,

        profileIds = service.hostileProfileIds(count, now, faction.id, true),
        factionId = faction.id,
        conducts = definition.conducts,
        animation = "normal",
        anchor = definition.persistent == true,
        encounterId = definition.id,
        encounterPersistent = definition.persistent == true,

        stance = definition.stance,
        roles = definition.roles,
        upper = wanted == "upper_building" or nil,
        route = Director.routeFor(definition, point),
        heading = Director.headingFor(definition, point),

        moduleOverrides = type(definition.modules) == "table" and definition.modules or nil,
        carSlice = Director.carSliceOn() or nil,
    }
    return Director.rollSpawn(ctx, { args = spawnArgs, point = point, wanted = wanted, faction = faction, count = count,
        requestId = requestId, pursuit = pursuit, pursuitCars = pursuitCars }, age)
end

function Director.rollSpawn(ctx, carry, age)
    local definition, player, now, raidClass = ctx.definition, ctx.player, ctx.now, ctx.raidClass
    local pressure, service = ProjectALife.WorldPressure, ProjectALife.DebugService
    local point, wanted, faction, count = carry.point, carry.wanted, carry.faction, carry.count
    local requestId, pursuit, pursuitCars = carry.requestId, carry.pursuit, carry.pursuitCars
    -- #405: a car encounter can wait for its road search (perf16_arrival_queue); the
    -- outcome below then runs from landed() when the spawn really happened.
    local options = ctx.transit == true and { transit = true } or nil
    local arrivals = ProjectALife.VehicleArrivals
    local queueOn = arrivals ~= nil and type(arrivals.aheadOn) == "function" and arrivals.aheadOn()
    local landed
    if queueOn then
        options = options or {}
        options.after = function(ok, reason, spawnResult)
            landed(ok, reason, spawnResult)
            Director.reportHeld = nil
            report(nowMs())
        end
    end
    local ok, reason, spawnResult = pressure.spawn(service, player, carry.args, age, options)
    if not ok and Director.carHeld(ctx, carry, reason) then return 0 end
    if carry.held == true then Director.carSettle(carry) end
    if ctx.transit == true then Director.metrics.transitRolls = (Director.metrics.transitRolls or 0) + 1 end
    landed = function(ok, reason, spawnResult)
        if ok then
            if type(spawnResult) == "table" and type(spawnResult.origin) == "table" then
                point = spawnResult.origin
            end
            Director.bindScene(spawnResult)

            pcall(function()
                local log = ProjectALife.EncounterLog
                if log ~= nil then
                    log.record(definition, point, count, wanted,
                        spawnResult and spawnResult.groupId)
                end
            end)
            Director.metrics.accepted = Director.metrics.accepted + 1
            Director.retryStreak = 0
            local mix = ProjectALife.HostileFloor
            if mix ~= nil and ctx.forced ~= "contact" then mix.noteSpawn(faction, age) end
            local world = ProjectALife.WorldDirector
            if world ~= nil then world.noteEncounter(player, definition, faction, ctx.forced) end
            Director.pending[requestId] = now
            if raidClass and ProjectALife.BaseHeat ~= nil
                    and type(ProjectALife.BaseHeat.markRaid) == "function" then
                ProjectALife.BaseHeat.markRaid(player)
            end
            Director.lastOutcome = "spawned:" .. definition.id .. ":" .. tostring(count)
                .. "@" .. tostring(wanted)
        else
            if pursuitCars then pursuit.cancel(requestId, reason) end
            Director.lastOutcome = "spawn_failed:" .. tostring(reason)
            Director.retryFast(Director.placementReason(reason))
        end
        return ok and 1 or 0
    end
    if ok and type(spawnResult) == "table" and spawnResult.pending == true then
        Director.lastOutcome = "arrival_search:" .. definition.id
        Director.reportHeld = true
        return 0
    end
    return landed(ok, reason, spawnResult)
end

function Director.carSliceOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf17_spawn_slice") == true
end

-- the crew waits for its car site search; rollResume asks again, rollStale can still drop it
function Director.carHeld(ctx, carry, reason)
    if reason ~= "car_site_pending" or not Director.carSliceOn() then return false end
    ctx.car, carry.held = carry, true
    ctx.startMs = ctx.startMs or ctx.now
    if ctx.startX == nil then ctx.startX, ctx.startY = Director.lastRoll.px, Director.lastRoll.py end
    local rules = ProjectALife.FactionSpawnRules
    if ctx.profession == nil and rules ~= nil then ctx.profession = rules.professionContext end
    Director.metrics.carHeld = (Director.metrics.carHeld or 0) + 1
    Director.rollPending = ctx
    Director.lastOutcome = "placing_car"
    return true
end

function Director.carResume(ctx)
    local carry = ctx.car
    local arrivals = ProjectALife.VehicleArrivals
    if Director.carSliceOn() and arrivals ~= nil and type(arrivals.sliceReady) == "function"
            and not arrivals.sliceReady(carry.requestId) then
        Director.rollPending = ctx
        Director.lastOutcome = "placing_car"
        return 0
    end
    ctx.car = nil
    return Director.rollSpawn(ctx, carry, math.max(tonumber(ctx.age) or 0, worldHours() or 0))
end

function Director.carSettle(carry)
    carry.held = nil
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.sliceDrop) == "function" then arrivals.sliceDrop(carry.requestId) end
end

function Director.carDrop(ctx, why)
    local carry = type(ctx) == "table" and ctx.car or nil
    if carry == nil then return end
    ctx.car = nil
    local arrivals, pressure = ProjectALife.VehicleArrivals, ProjectALife.WorldPressure
    if arrivals ~= nil and type(arrivals.sliceDrop) == "function" then arrivals.sliceDrop(carry.requestId) end
    if pressure ~= nil and type(pressure.dropHeld) == "function" then pressure.dropHeld(carry.requestId, worldHours()) end
    if carry.pursuitCars and carry.pursuit ~= nil then carry.pursuit.cancel(carry.requestId, "placing_dropped:" .. tostring(why)) end
end

Director.retrySettings = { baseHours = 0.33, backoff = 1.5, maxHours = 1 }
Director.retryStreak = 0
Director.placementWords = { "road", "placement", "connected", "square", "site", "blocked", "arrival",
    "scene", "clear", "space", "route", "loaded", "unreachable", "seat", "vehicle", "car " }

function Director.placementReason(reason)
    local text = string.lower(tostring(reason or ""))
    if text == "" then return false end
    if string.sub(text, 1, 9) == "pressure_" or string.sub(text, 1, 7) == "census_" then return false end
    for _, word in ipairs(Director.placementWords) do
        if string.find(text, word, 1, true) ~= nil then return true end
    end
    return false
end

function Director.timersOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfm_encounter_split_timers") == true
end

function Director.retryOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("roadspawn_retry") == true
end

function Director.transitOn(traffic)
    if traffic ~= true then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("carsnpc_fix") == true
end

function Director.retryFast(placementFailed)
    if placementFailed ~= true then
        Director.retryStreak = 0
        return nil
    end
    if not Director.retryOn() then return nil end
    local hours = worldHours()
    if hours == nil then return nil end
    local s = Director.retrySettings
    Director.retryStreak = (Director.retryStreak or 0) + 1
    local delay = math.min(s.maxHours, s.baseHours * s.backoff ^ (Director.retryStreak - 1))
    local due = hours + delay
    if due < (tonumber(Director.nextRollAtHours) or 0) then
        Director.nextRollAtHours = due
        Director.metrics.fastRetries = (Director.metrics.fastRetries or 0) + 1
        return due
    end
    return nil
end

function Director.rollBegin(ctx, budgetMs, px, py, fx, fy, early, claim)
    local clock = Director.sliceClock(budgetMs)
    if clock == nil then return false end
    local job = Director.placeOpen(ctx.definition, px, py, fx, fy, early, claim)
    local metrics = Director.metrics
    metrics.placeSlices = (metrics.placeSlices or 0) + 1
    local slice = ProjectALife.TickSlice
    local at = slice ~= nil and Director.timersOn() and slice.clock() or nil
    local placed = Director.placeStep(job, budgetMs, clock)
    if at ~= nil then slice.note("encounter:place", at, 1, false) end
    if placed == true then
        at = at ~= nil and slice.clock() or nil
        local spawned = Director.rollFinish(ctx, job.point, job.label, job.faction)
        if at ~= nil then slice.note("encounter:spawn", at, 1, false) end
        return true, spawned
    end
    local rules = ProjectALife.FactionSpawnRules
    if rules ~= nil then ctx.profession = rules.professionContext end
    ctx.job, ctx.startMs = job, ctx.now
    ctx.startX, ctx.startY = Director.lastRoll.px, Director.lastRoll.py
    metrics.placeParked = (metrics.placeParked or 0) + 1
    Director.rollPending = ctx
    Director.lastOutcome = "placing"
    return true, 0
end

function Director.playerLive(player)
    if player == nil then return false end
    local solo = type(getSpecificPlayer) == "function"
    local online = type(getOnlinePlayers) == "function"
    if not solo and not online then return true end
    local live = false
    pcall(function()
        if solo and getSpecificPlayer(0) == player then
            live = true
            return
        end
        if not online then return end
        local list = getOnlinePlayers()
        if list == nil then return end
        for index = 0, list:size() - 1 do
            if list:get(index) == player then
                live = true
                return
            end
        end
    end)
    return live
end

function Director.rollStale(ctx, now)
    local age = now - ctx.startMs
    if age < 0 or age > Director.placeMaxAgeMs then return "age" end
    if not Director.playerLive(ctx.player) then return "player" end
    local hours, started = worldHours(), tonumber(ctx.hours)
    if started ~= nil and (hours == nil or hours < started) then return "world" end
    local reach = tonumber(Director.placeDriftTiles) or 0
    local sx, sy = tonumber(ctx.startX), tonumber(ctx.startY)
    if reach > 0 and sx ~= nil and sy ~= nil then
        local px, py
        local located = pcall(function() px, py = Director.hereOf(ctx.player) end)
        px, py = tonumber(px), tonumber(py)
        if not located or px == nil or py == nil then return "player" end
        local dx, dy = px - sx, py - sy
        if dx * dx + dy * dy > reach * reach then return "moved" end
    end
    return nil
end

function Director.rollResume(now)
    local ctx = Director.rollPending
    Director.rollPending = nil
    if ctx == nil then return 0 end
    local why = Director.rollStale(ctx, now)
    local metrics = Director.metrics
    if why ~= nil then
        metrics.forfeits = metrics.forfeits + 1
        metrics.placeDropped = (metrics.placeDropped or 0) + 1
        Director.lastOutcome = "placing_dropped:" .. why
        Director.carDrop(ctx, why)
        return 0
    end
    if ctx.car ~= nil then return Director.carResume(ctx) end
    local budgetMs = Director.placeBudgetMs
    local clock = Director.sliceClock(budgetMs)
    if clock == nil then budgetMs = nil end
    metrics.placeSlices = (metrics.placeSlices or 0) + 1
    Director.lastOutcome = "placing_error"
    local slice = ProjectALife.TickSlice
    local at = slice ~= nil and Director.timersOn() and slice.clock() or nil
    if Director.placeStep(ctx.job, budgetMs, clock) ~= true then
        if at ~= nil then slice.note("encounter:place", at, 1, false) end
        Director.lastOutcome = "placing"
        Director.rollPending = ctx
        return 0
    end
    if at ~= nil then slice.note("encounter:place", at, 1, false) end
    local job = ctx.job
    at = at ~= nil and slice.clock() or nil
    local spawned = Director.rollFinish(ctx, job.point, job.label, job.faction)
    if at ~= nil then slice.note("encounter:spawn", at, 1, false) end
    return spawned
end

function Director.roadPointNear(px, py, minimum, maximum, fx, fy)
    return roadPoint(px, py, minimum, maximum, fx, fy)
end

Director.roadSlice = { scanChunk = 16 }

function Director.roadJob(px, py, minimum, maximum, fx, fy)
    local aimed = tonumber(fx) ~= nil and tonumber(fy) ~= nil and (fx * fx + fy * fy) > 0.01
    return { px = px, py = py, minimum = minimum, maximum = maximum, fx = fx, fy = fy, aimed = aimed, attempt = 0 }
end

function Director.navKey(px, py, minimum, maximum)
    local low = math.floor(tonumber(minimum) or Director.minimum(px, py))
    local high = math.max(low, math.floor(tonumber(maximum) or Director.reach(px, py)))
    return math.floor(px) .. ":" .. math.floor(py) .. ":" .. low .. ":" .. high, high
end

function Director.navFresh(memo, key, now)
    return memo ~= nil and memo.key == key and now >= memo.atMs and now - memo.atMs < Director.navMemoMs
end

function Director.zoneLine(zone)
    local list = false
    if type(zone.isPolyline) == "function" and zone:isPolyline() == true and type(zone.getPointsToLua) == "function" then
        local raw = zone:getPointsToLua()
        if raw ~= nil and type(raw.size) == "function" and raw:size() >= 4 then
            local flat = {}
            local minx, miny = math.huge, math.huge
            for index = 0, raw:size() - 1 do
                local value = tonumber(raw:get(index)) or 0
                flat[#flat + 1] = value
                if index % 2 == 0 then minx = math.min(minx, value) else miny = math.min(miny, value) end
            end
            local zx, zy = tonumber(zone:getX()) or 0, tonumber(zone:getY()) or 0
            local tolerance = 24
            if math.abs(minx - zx) <= tolerance and math.abs(miny - zy) <= tolerance then
                list = flat
            elseif math.abs(minx) <= tolerance and math.abs(miny) <= tolerance then
                for index = 1, #flat, 2 do
                    flat[index], flat[index + 1] = flat[index] + zx, (flat[index + 1] or 0) + zy
                end
                list = flat
            end
        end
    end
    return list
end

function Director.navScan(job, budgetMs, clock, began)
    local key, high = Director.navKey(job.px, job.py, job.minimum, job.maximum)
    if job.roads == nil then
        local scan = job.scan
        if scan == nil then
            local memo = Director.navMemo
            if Director.navFresh(memo, key, nowMs()) then
                job.roads, job.points, job.hit, job.pi = memo.roads, memo.points, true, 0
                job.memo = memo
            else
                local at = 0
                if clock ~= nil then at = clock() end
                local zones = getWorld():getMetaGrid():getZonesIntersecting(
                    math.floor(job.px - high), math.floor(job.py - high), 0,
                    math.floor(high * 2), math.floor(high * 2))
                if clock ~= nil then job.zonesMs = math.max(job.zonesMs or 0, clock() - at) end
                scan ={ zones = zones, i = 0, n = zones ~= nil and zones:size() or 0, roads = {} }
                job.scan = scan
            end
        end
        if scan ~= nil then
            local zones, roads, chunk = scan.zones, scan.roads, Director.roadSlice.scanChunk
            while scan.i < scan.n do
                local stop = math.min(scan.n, scan.i + chunk)
                for index = scan.i, stop - 1 do
                    local zone = zones:get(index)
                    if tostring(zone:getType()) == "Nav" then roads[#roads + 1] = zone end
                end
                scan.i = stop
                if scan.i < scan.n and clock ~= nil and clock() - began >= budgetMs then return false end
            end
            job.scan = nil
            job.roads, job.points, job.hit, job.pi = roads, {}, false, 0
        end
    end
    local roads, points = job.roads, job.points
    while job.pi < #roads do
        job.pi = job.pi + 1
        local zone = roads[job.pi]
        if points[zone] == nil then
            local ok, list = pcall(Director.zoneLine, zone)
            if ok then points[zone] = list end
        end
        if job.pi < #roads and clock ~= nil and clock() - began >= budgetMs then return false end
    end
    local now = nowMs()
    local memo = Director.navMemo
    if memo == nil or memo ~= job.memo or not Director.navFresh(memo, key, now) then
        memo = { key = key, atMs = now, roads = roads, points = points }
        if job.hit ~= true then memo.primed = true end
        job.memo = memo
        Director.navMemo = memo
    end
    job.hit = true
    return true
end

function Director.roadTry(job, road, cell, detect, metrics, attempt)
    local px, py, minimum, maximum = job.px, job.py, job.minimum, job.maximum
    local nav
    if not detect or attempt % 2 == 1 then nav = Director.navPoint(px, py, minimum, maximum) end
    local candidate = nav or ringPoint(px, py, minimum, maximum)
    if candidate == nil then return false end
    local square = cell:getGridSquare(math.floor(candidate.x), math.floor(candidate.y), 0)
    if square == nil then
        metrics.roadUnloaded = (metrics.roadUnloaded or 0) + 1
    elseif not road.isRoadSquare(square) and not Director.streetFallback(road, square, cell, nav) then
        metrics.roadNotRoad = (metrics.roadNotRoad or 0) + 1
        if detect then
            metrics[nav ~= nil and "roadNavMiss" or "roadRingMiss"] = (metrics[nav ~= nil and "roadNavMiss" or "roadRingMiss"] or 0) + 1
            if nav ~= nil and type(road.learnNav) == "function" then road.learnNav(square) end
            if type(road.noteRefused) == "function" then road.noteRefused(square) end
        end
    else
        local found = { x = candidate.x, y = candidate.y, z = 0 }
        if not job.aimed then
            job.point = found
            return true
        end
        local dx, dy = candidate.x - px, candidate.y - py
        local length = math.sqrt(dx * dx + dy * dy)
        local ahead = length > 0.01 and ((dx * job.fx + dy * job.fy) / length)
            >= (tonumber(Director.settings.aheadCos) or 0.35)
        if ahead then
            job.point = found
            return true
        end
        job.fallback = job.fallback or found
    end
    return false
end

function Director.roadRun(job, budgetMs, clock, began)
    local road = ProjectALife.Road
    if road == nil then return true end
    local cell = getCell()
    if cell == nil then return true end
    local metrics = Director.metrics
    if job.detect == nil then job.detect = Director.roadDetect() end
    local detect = job.detect
    local ran = 0
    while job.attempt < 24 do
        local attempt = job.attempt + 1
        if ran > 0 and clock ~= nil and clock() - began + (job.tryMs or 0) >= budgetMs then return false end
        if job.warm ~= false and (not detect or attempt % 2 == 1) then
            local ok, ready = pcall(Director.navScan, job, budgetMs, clock, began)
            if not ok then
                job.warm, job.scan = false, nil
            elseif ready ~= true then
                return false
            end
        end
        local at = 0
        if clock ~= nil then at = clock() end
        job.attempt = attempt
        if Director.roadTry(job, road, cell, detect, metrics, attempt) then return true end
        ran = ran + 1
        if clock ~= nil then
            local spent = clock() - at
            if spent > (job.tryMs or 0) then job.tryMs = spent end
        end
    end
    return true
end

function Director.roadStep(job, budgetMs, clock)
    if job.done == true then return true end
    local began = 0
    if clock ~= nil then began = clock() end
    local ok, finished = pcall(Director.roadRun, job, tonumber(budgetMs) or 2, clock, began)
    if not ok or finished == true then job.done = true end
    return job.done == true
end

function Director.roadFinish(job)
    if job.finished == true then return job.result end
    job.finished = true
    Director.roadLog()
    local point = job.point
    if point == nil and job.fallback ~= nil then
        Director.metrics.roadBehind = (Director.metrics.roadBehind or 0) + 1
        point = job.fallback
    elseif point ~= nil and job.aimed then
        Director.metrics.roadAhead = (Director.metrics.roadAhead or 0) + 1
    end
    job.result = point
    return point
end

function Director.placeFor(definition, player)
    if type(definition) ~= "table" or player == nil then return nil end
    local point
    pcall(function()
        local px, py = Director.hereOf(player)
        point = place(definition, px, py)
    end)
    return point
end

function Director.placeBegin(definition, player)
    if type(definition) ~= "table" or player == nil then return nil end
    local job
    pcall(function()
        local px, py = Director.hereOf(player)
        job = Director.placeOpen(definition, px, py)
    end)
    return job
end

function Director.routeFor(definition, point)
    if type(definition) ~= "table" or definition.stance ~= "route" then return nil end
    local radius = math.max(8, tonumber(definition.routeRadius) or 24)
    local route = {}
    for index = 0, 3 do
        local angle = index * (math.pi / 2) + math.pi / 4
        route[#route + 1] = {
            x = point.x + math.cos(angle) * radius,
            y = point.y + math.sin(angle) * radius,
            z = point.z,
        }
    end
    return route
end

function Director.headingFor(definition, point)
    if type(definition) ~= "table" or definition.stance == nil then return nil end

    local heading
    pcall(function()
        local road = ProjectALife.Road
        local cell = getCell()
        if road == nil or cell == nil or type(road.axisAt) ~= "function" then return end
        local square = cell:getGridSquare(math.floor(point.x), math.floor(point.y), 0)
        if square == nil then return end
        local ax, ay = road.axisAt(square)
        if ax == nil then return end

        heading = math.atan2 ~= nil and math.atan2(ay, ax)
            or (ay >= 0 and (ax >= 0 and 0 or math.pi)
                or (ax >= 0 and 0 or math.pi))
    end)
    if heading ~= nil then return heading end

    if definition.stance == "blockade" then
        local ok, ax = Director.roadSegment(point)
        if ok then return ax ~= 0 and 0 or math.pi / 2 end
    end
    local seed = math.floor(math.abs(point.x) + math.abs(point.y) * 7)
    local quarter = seed % 4
    return quarter * (math.pi / 2)
end

return Director
