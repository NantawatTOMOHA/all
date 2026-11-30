require "ProjectALife/Driving/ALifeDrivingProbe"
require "ProjectALife/Driving/ALifeDrivingRoute"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/World/ALifeRoads"
require "ProjectALife/Driving/ALifeCarOffline"

ProjectALife = ProjectALife or {}

local Here = {
    settings = {
        giveUpDefaultS = 15,
        giveUpMinS = 5,
        giveUpMaxS = 120,
        progressTiles = 2,
        slowKmh = 3,
        arriveTiles = 4,
        minTiles = 8,
        maxTiles = 220,
        reachTiles = 40,
        snapTiles = 4,
        sampleTiles = 3,
        maxSamples = 24,
        boardMs = 90000,
    },
    metrics = { ordered = 0, refused = 0, arrived = 0, halted = 0 },
    refusals = { "No driveable route", "No clear continuation", "outside loaded terrain", "Waiting for road to load" },
}
ProjectALife.DriveHere = Here

function Here.speedKmh()
    local tuning = ProjectALife.DrivingTuning
    if tuning == nil then return 60 end
    return tuning.cruiseKmh()
end

function Here.log(text)
    print("[ALIFE] drive here: " .. tostring(text))
end

function Here.flag(name, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return fallback end
    local value = vars[name]
    if value == nil then return fallback end
    return value == true
end

function Here.enabled()
    return Here.flag("Car_DriveHere", true)
end

function Here.giveUpMs()
    local s = Here.settings
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = tonumber(vars.Car_DriveHereGiveUpSeconds) end
    if value == nil or value ~= value then value = s.giveUpDefaultS end
    return math.max(s.giveUpMinS, math.min(s.giveUpMaxS, math.floor(value))) * 1000
end

function Here.distance(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function Here.dimensions(car)
    local ok, width, length = pcall(ProjectALife.DrivingRoute.dimensions, car, 0.15)
    if ok and type(width) == "number" and type(length) == "number" then return width, length end
    return 1.2, 2.6
end

function Here.scene(car)
    return { squares = {}, edges = {}, bodies = {}, z = math.floor(car:getZ() + 0.0001), padding = 0 }
end

function Here.kind(scene, x, y)
    local tile = ProjectALife.DrivingRoute.square(scene, x, y)
    if tile.sq == nil then return "unloaded" end
    if tile.reason ~= nil then return "blocked" end
    local road = ProjectALife.Road
    if road.isRoadSquare(tile.sq) then return "road" end
    if road.isPavedSurface(tile.sq) then return "paved" end
    return "ground"
end

function Here.offsetList()
    if Here.offsets == nil then
        local list, radius = {}, Here.settings.snapTiles
        for dx = -radius, radius do
            for dy = -radius, radius do
                local d = dx * dx + dy * dy
                if d <= radius * radius then list[#list + 1] = { dx = dx, dy = dy, d = d } end
            end
        end
        table.sort(list, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            if a.dx ~= b.dx then return a.dx < b.dx end
            return a.dy < b.dy
        end)
        Here.offsets = list
    end
    return Here.offsets
end

function Here.target(car, x, y)
    local s = Here.settings
    local dx, dy = x - car:getX(), y - car:getY()
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance < s.minTiles then return nil, "too_close" end
    if distance > s.maxTiles then return nil, "too_far" end
    local Route = ProjectALife.DrivingRoute
    local scene = Here.scene(car)
    local base = Route.square(scene, x, y)
    if base.sq == nil then return nil, "unloaded" end
    if type(base.sq.isOutside) == "function" and base.sq:isOutside() ~= true then return nil, "indoors" end
    local fx, fy = dx / distance, dy / distance
    local halfWidth, halfLength = Here.dimensions(car)
    local baseX, baseY = math.floor(x), math.floor(y)
    for _, o in ipairs(Here.offsetList()) do
        local cx, cy = baseX + o.dx + 0.5, baseY + o.dy + 0.5
        if Route.openFootprint(scene, cx, cy, fx, fy, halfWidth, halfLength) then
            return { x = cx, y = cy, moved = math.sqrt(o.d), tiles = Here.distance(cx, cy, car:getX(), car:getY()) }, nil, scene
        end
    end
    return nil, "no_room"
end

function Here.preview(car, target, scene)
    local s = Here.settings
    scene = scene or Here.scene(car)
    local x0, y0 = car:getX(), car:getY()
    local dx, dy = target.x - x0, target.y - y0
    local distance = math.sqrt(dx * dx + dy * dy)
    local steps = math.max(1, math.min(s.maxSamples, math.ceil(distance / s.sampleTiles)))
    local points = {}
    local counts = { road = 0, paved = 0, ground = 0, blocked = 0, unloaded = 0 }
    for i = 1, steps do
        local x, y = x0 + dx * i / steps, y0 + dy * i / steps
        local kind = Here.kind(scene, x, y)
        counts[kind] = counts[kind] + 1
        points[#points + 1] = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, kind = kind }
    end
    local onRoad = counts.road + counts.paved
    return { points = points, counts = counts, tiles = distance, steps = steps,
        roadPercent = math.floor(100 * onRoad / steps + 0.5) }
end

function Here.arrivalOwned(id)
    local arrivals = ProjectALife.VehicleArrivals
    return arrivals ~= nil and type(arrivals.active) == "table" and arrivals.active[id] ~= nil
end

function Here.state(client, id)
    if client.pending[id] ~= nil then return "busy" end
    if type(client.departures) == "table" and client.departures[id] ~= nil then return "busy" end
    local s = client.sessions[id]
    if s == nil then return "outside" end
    if s.phase == "driving" or s.phase == "readywait" or s.drivePending ~= nil then return "driving" end
    if s.phase == "seated" and not s.exitAt and not s.exitRequested and not s.detaching and not s.joining and not s.joinPending then
        return "ready"
    end
    return "busy"
end

function Here.driverName(binding, id)
    local driver = binding.crew[1]
    local name = type(driver.name) == "string" and driver.name ~= "" and driver.name or nil
    return name or ("car " .. tostring(id))
end

function Here.companion(binding)
    local companions = ProjectALife.CompanionClient
    local driver = binding.crew[1]
    if companions == nil or type(companions.ours) ~= "function" then return false end
    return companions.ours(driver.uid) == true
end

function Here.samePlayer(owner, player)
    local kind = type(owner)
    if kind ~= "table" and kind ~= "userdata" then return false end
    if type(owner.getPlayerNum) ~= "function" or type(player.getPlayerNum) ~= "function" then return false end
    return owner:getPlayerNum() == player:getPlayerNum()
end

function Here.owned(binding, player)
    if binding.remote == true then return false end
    local owner = binding.player
    if owner == nil or owner == player then return true end
    return Here.samePlayer(owner, player)
end

function Here.candidates(player, client)
    local out = {}
    if client == nil or type(client.bindings) ~= "table" or type(client.sessions) ~= "table" then return out end
    local px, py = player:getX(), player:getY()
    local tool = ProjectALife.CarsTool
    local selected = tool ~= nil and tool.state(0).selected or nil
    for id, binding in pairs(client.bindings) do
        local car = getVehicleById(id)
        local crew = type(binding.crew) == "table" and binding.crew or {}
        local driver = crew[1]
        if car ~= nil and driver ~= nil and driver.seat == 0 and Here.owned(binding, player) and not Here.arrivalOwned(id) then
            local s = client.sessions[id]
            local system = s ~= nil and (s.systemArrival == true or s.carAction == true)
            local mode = ProjectALife.DrivingCarMode
            local playerCar = mode ~= nil and mode.player(id) == true
            local distance = Here.distance(px, py, car:getX(), car:getY())
            if not system and not playerCar and distance <= Here.settings.reachTiles then
                out[#out + 1] = { id = id, car = car, name = Here.driverName(binding, id), state = Here.state(client, id),
                    companion = Here.companion(binding), distance = distance, selected = selected == id,
                    ordered = type(client.driveHere) == "table" and client.driveHere[id] ~= nil }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.selected ~= b.selected then return a.selected end
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.id < b.id
    end)
    return out
end

function Here.gate(player)
    local probe, demo = ProjectALife.DrivingProbe, ProjectALife.DrivingDemo
    if not Here.enabled() then return "switched_off" end
    if not probe.admin(player) then return "admin" end
    if not demo.enabled() then return "lab_off" end
    if not demo.sessionAllowed() then return "mp_off" end
    return nil
end

function Here.issue(player, client, id)
    local gate = Here.gate(player)
    if gate ~= nil then return gate end
    if getVehicleById(id) == nil then return "not_loaded" end
    local mode = ProjectALife.DrivingCarMode
    if mode ~= nil and mode.player(id) then return "player_mode" end
    return nil
end

function Here.refuse(id, reason)
    Here.metrics.refused = Here.metrics.refused + 1
    Here.log("car=" .. tostring(id) .. " refused: " .. tostring(reason))
    if type(Here.onRefuse) == "function" then pcall(Here.onRefuse, id, reason) end
end

function Here.order(player, client, id, target)
    local reason = Here.issue(player, client, id)
    if reason ~= nil then Here.refuse(id, reason) return false, reason end
    local car = getVehicleById(id)
    local fresh, why = Here.target(car, target.x, target.y)
    if fresh == nil then Here.refuse(id, why) return false, why end
    local state = Here.state(client, id)
    if state ~= "ready" and state ~= "outside" then Here.refuse(id, "busy") return false, "busy" end
    local now = getTimestampMs()
    client.driveHere = client.driveHere or {}
    client.driveHere[id] = { x = fresh.x, y = fresh.y, at = now }
    client.startDrive(id, { { x = fresh.x, y = fresh.y } }, Here.speedKmh())
    local offline = ProjectALife.CarOffline
    if offline ~= nil and offline.takenOffline(id) then
        client.driveHere[id] = nil
        Here.log("car=" .. tostring(id) .. " continues offline to " .. string.format("%.0f,%.0f", fresh.x, fresh.y))
        return true, fresh
    end
    local after = Here.state(client, id)
    if after == "ready" or after == "outside" then
        client.driveHere[id] = nil
        local binding = client.bindings[id]
        local detail = (binding ~= nil and binding.status) or client.status or "refused by the driving lab"
        Here.refuse(id, detail)
        return false, detail
    end
    Here.metrics.ordered = Here.metrics.ordered + 1
    Here.log(string.format("car=%s ordered to %.0f,%.0f: %.0f tiles at %d km/h%s", tostring(id), fresh.x, fresh.y, fresh.tiles,
        Here.speedKmh(), fresh.moved > 0 and string.format(", target moved %.0f tiles to a clear spot", fresh.moved) or ""))
    return true, fresh
end

function Here.stop(client, id)
    local order = type(client.driveHere) == "table" and client.driveHere[id] or nil
    if order ~= nil then client.driveHere[id] = nil end
    client.stopVehicle(id)
    Here.log("car=" .. tostring(id) .. " stopped by the player")
end

function Here.refusal(status)
    if type(status) ~= "string" then return false end
    for _, needle in ipairs(Here.refusals) do
        if string.find(status, needle, 1, true) ~= nil then return true end
    end
    return false
end

function Here.halt(client, s, id, order, why)
    order.halted = why
    Here.metrics.halted = Here.metrics.halted + 1
    Here.log(string.format("car=%s cannot go on, braking and idling: %s", tostring(id), why))
    pcall(client.stopVehicle, id)
    s.braking = true
    s.stopReason = "Drive here stopped: " .. why
    if type(Here.onHalt) == "function" then pcall(Here.onHalt, id, why) end
end

function Here.cause(s)
    local nav = s.navigation
    local obstacle = type(nav) == "table" and nav.obstacle or s.obstacle
    if type(obstacle) == "table" and obstacle.reason ~= nil then return "blocked by " .. tostring(obstacle.reason) end
    if type(s.navigationStatus) == "string" and s.navigationStatus ~= "" then return s.navigationStatus end
    return "no obstacle reported"
end

function Here.forget(client, id)
    client.driveHere[id] = nil
end

function Here.watch(client, id, order, now)
    local car = getVehicleById(id)
    if car == nil then
        Here.log("car=" .. tostring(id) .. " is no longer loaded, order dropped")
        Here.forget(client, id)
        return
    end
    local s = client.sessions[id]
    if s == nil then
        local waiting = client.pending[id] ~= nil or (type(client.departures) == "table" and client.departures[id] ~= nil)
        if waiting and now - order.at < Here.settings.boardMs then return end
        if waiting then
            Here.log("car=" .. tostring(id) .. " never got going: boarding took longer than " .. tostring(Here.settings.boardMs / 1000) .. " s")
            pcall(client.stopVehicle, id)
        elseif order.started then
            Here.log("car=" .. tostring(id) .. " drive over, the session is gone")
        end
        Here.forget(client, id)
        return
    end
    local d = Here.distance(order.x, order.y, car:getX(), car:getY())
    if not order.started and order.halted == nil and s.phase ~= "driving" and now - order.at > Here.settings.boardMs
            and client.pending[id] == nil and not (type(client.departures) == "table" and client.departures[id] ~= nil) then
        Here.log("car=" .. tostring(id) .. " never started: the order expired in phase " .. tostring(s.phase))
        Here.forget(client, id)
        return
    end
    if s.phase == "seated" and (order.started or order.halted ~= nil) then
        if order.halted == nil and d <= Here.settings.arriveTiles + 2 then
            Here.metrics.arrived = Here.metrics.arrived + 1
            Here.log(string.format("car=%s arrived, %.0f tiles from the spot, parked with the engine idling", tostring(id), d))
        else
            Here.log(string.format("car=%s parked %.0f tiles from the spot: %s", tostring(id), d,
                tostring(order.halted or s.stopReason or "stopped")))
        end
        Here.forget(client, id)
        return
    end
    if s.phase ~= "driving" or s.started == nil then return end
    if order.trip == nil then order.trip = s.trip end
    if s.trip ~= order.trip then
        Here.log("car=" .. tostring(id) .. " got another trip, order dropped")
        Here.forget(client, id)
        return
    end
    order.started = true
    if s.braking or order.halted ~= nil then return end
    if d <= Here.settings.arriveTiles then return end
    if order.best == nil or d < order.best - Here.settings.progressTiles then
        order.best, order.progressAt = d, now
    end
    if s.reversing then order.progressAt = now end
    order.progressAt = order.progressAt or now
    local kmh = math.abs(tonumber(car:getCurrentSpeedKmHour()) or 0)
    local slow = kmh < Here.settings.slowKmh
    if Here.refusal(s.navigationStatus) and slow then order.refusedAt = order.refusedAt or now else order.refusedAt = nil end
    local limit = Here.giveUpMs()
    if order.refusedAt ~= nil and now - order.refusedAt >= limit then
        Here.halt(client, s, id, order, string.format("%.0f tiles short of the spot, %s", d, tostring(s.navigationStatus)))
    elseif now - order.progressAt >= limit * 2 then
        Here.halt(client, s, id, order, string.format("%.0f tiles short of the spot, no progress for %.0f s, %s",
            d, (now - order.progressAt) / 1000, Here.cause(s)))
    end
end

function Here.service(client, now)
    if type(client.driveHere) ~= "table" then return 0 end
    local ids = {}
    for id in pairs(client.driveHere) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local order = client.driveHere[id]
        if order ~= nil then
            local ok, err = pcall(Here.watch, client, id, order, now)
            if not ok then
                Here.log("car=" .. tostring(id) .. " watch failed: " .. tostring(err))
                client.driveHere[id] = nil
            end
        end
    end
    return #ids
end

return Here
