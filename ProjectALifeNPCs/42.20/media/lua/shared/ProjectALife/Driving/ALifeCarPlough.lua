require "ProjectALife/Core/ALifeSafeCall"
ProjectALife = ProjectALife or {}
if ProjectALife.CarPlough then return ProjectALife.CarPlough end

local P = {
    settings = {
        hit = { minKmh = 12, damagePerKmh = 0.035, damageMax = 3, gapMs = 1200, scanMs = 120, frontTiles = 0.9, backTiles = 0.4,
            sideTiles = 0.35, floorBand = 0.6, pruneMs = 5000, relayMax = 8, relayTiles = 150, relayKmh = 160, relayReach = 8 },
        unstuck = { stuckKmh = 2, stuckMs = 3000, zombieTiles = 5, scanMs = 250, reverseMs = 1500, forwardMs = 2200, reverseKmh = 10,
            forwardKmh = 35, angles = { 0.6, -0.6, 0.95, -0.95 }, maxTries = 4, movedTiles = 2.5, restMs = 8000, bailBelow = 3, giveUp = "bail" },
        wedge = { stuckMs = 4000, wantKmh = 4, moveTiles = 0.6, tries = 3, reverseMs = 2000, forwardMs = 3500 },
    },
    hits = {},
    hitCount = 0,
    prunedAt = 0,
    metrics = { scans = 0, hits = 0, kills = 0, knocks = 0, unstuckStarts = 0, unstuckTries = 0, unstuckFreed = 0, unstuckBails = 0,
        unstuckRests = 0, wedgeStarts = 0, wedgeFreed = 0, wedgeBails = 0, wedgeReplans = 0 },
}
ProjectALife.CarPlough = P

function P.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function P.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function P.owned(actor)
    if type(actor.hasModData) == "function" and actor:hasModData() ~= true then return false end
    local data = actor:getModData()
    return data ~= nil and (data.ProjectALifeOwned or data.ProjectALifeActor or data.ProjectALifeUID) and true or false
end

function P.wild(actor, v)
    if actor == nil or actor:isDead() == true then return false end
    if type(actor.getVehicle) == "function" and actor:getVehicle() ~= nil then return false end
    return not P.owned(actor)
end

function P.frontHit(cx, cy, heading, halfWidth, halfLength, zx, zy)
    local h = P.settings.hit
    local fx, fy = math.cos(heading), math.sin(heading)
    local dx, dy = zx - cx, zy - cy
    local along, across = dx * fx + dy * fy, -dx * fy + dy * fx
    return along >= halfLength - h.backTiles and along <= halfLength + h.frontTiles and math.abs(across) <= halfWidth + h.sideTiles
end

function P.damageFor(kmh)
    local h = P.settings.hit
    if P.num(kmh, 0) < h.minKmh then return 0 end
    return math.min(h.damageMax, P.num(kmh, 0) * h.damagePerKmh)
end

function P.recent(zombie, now)
    local at = P.hits[zombie]
    return at ~= nil and now >= at and now - at < P.settings.hit.gapMs
end

function P.mark(zombie, now)
    if P.hits[zombie] == nil then P.hitCount = P.hitCount + 1 end
    P.hits[zombie] = now
    if now - P.prunedAt < P.settings.hit.pruneMs and P.hitCount < 64 then return end
    P.prunedAt = now
    local keep, count = {}, 0
    for body, at in pairs(P.hits) do
        if now >= at and now - at < P.settings.hit.gapMs then
            keep[body] = at
            count = count + 1
        end
    end
    P.hits, P.hitCount = keep, count
end

function P.strike(zombie, kmh, driver, now)
    local damage = P.damageFor(kmh)
    if damage <= 0 then return false end
    local health = nil
    if type(zombie.getHealth) == "function" then health = tonumber(zombie:getHealth()) end
    if health == nil or health <= 0 or type(zombie.setHealth) ~= "function" then return false end
    P.mark(zombie, now)
    local left = health - damage
    zombie:setHealth(math.max(0, left))
    P.metrics.hits = P.metrics.hits + 1
    if left <= 0 then
        if type(zombie.Kill) == "function" then
            if not pcall(zombie.Kill, zombie, driver) then pcall(zombie.Kill, zombie, nil) end
        end
        P.metrics.kills = P.metrics.kills + 1
        return true
    end
    if type(zombie.setKnockedDown) == "function" then
        zombie:setKnockedDown(true)
        P.metrics.knocks = P.metrics.knocks + 1
    end
    return true
end

function P.hitStep(s, now, speed, heading)
    if not P.on("cars2_plough") then return 0 end
    local v = s.vehicle
    if v == nil or now < P.num(s.ploughScanAt, 0) then return 0 end
    local h = P.settings.hit
    s.ploughScanAt = now + h.scanMs
    local kmh = P.num(speed, 0) * 3.6
    if kmh < h.minKmh or type(getCell) ~= "function" then return 0 end
    local Route = ProjectALife.DrivingRoute
    if Route == nil or type(Route.dimensions) ~= "function" then return 0 end
    local halfWidth, halfLength = Route.dimensions(v, 0)
    local cx, cy, cz = v:getX(), v:getY(), v:getZ()
    local reach = (halfLength + h.frontTiles + 1) ^ 2
    local list = getCell():getZombieList()
    local struck = 0
    local remote = type(isClient) == "function" and isClient() == true
    local ids = nil
    P.metrics.scans = P.metrics.scans + 1
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        local zx, zy = zombie:getX(), zombie:getY()
        if (zx - cx) ^ 2 + (zy - cy) ^ 2 <= reach and math.abs(zombie:getZ() - cz) <= h.floorBand
                and P.frontHit(cx, cy, heading, halfWidth, halfLength, zx, zy) and not P.recent(zombie, now) and P.wild(zombie, v) then
            if remote then
                P.mark(zombie, now)
                ids = ids or {}
                if #ids < h.relayMax and type(zombie.getOnlineID) == "function" then ids[#ids + 1] = zombie:getOnlineID() end
                struck = struck + 1
            elseif P.strike(zombie, kmh, s.npc, now) then
                struck = struck + 1
            end
        end
    end
    if ids ~= nil and #ids > 0 then P.relay(v, kmh, ids) end
    return struck
end

function P.relay(v, kmh, ids)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", "cars2Plough", { vehicleId = v:getId(), kmh = kmh, ids = ids })
    P.metrics.relays = (P.metrics.relays or 0) + 1
    return true
end

function P.npcDriven(car)
    local driver = type(car.getDriver) == "function" and car:getDriver() or nil
    if driver == nil then return nil end
    if type(driver.hasModData) == "function" and driver:hasModData() ~= true then return nil end
    local data = driver:getModData()
    if data == nil or data.ProjectALifeUID == nil then return nil end
    return driver
end

function P.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "cars2Plough" then return end
    local h = P.settings.hit
    if not P.on("cars2_plough") or player == nil or type(args) ~= "table" or type(args.ids) ~= "table" or type(getVehicleById) ~= "function" then return end
    local car = tonumber(args.vehicleId) ~= nil and getVehicleById(tonumber(args.vehicleId)) or nil
    local driver = car ~= nil and P.npcDriven(car) or nil
    if driver == nil or (car:getX() - player:getX()) ^ 2 + (car:getY() - player:getY()) ^ 2 > h.relayTiles * h.relayTiles then
        P.metrics.relayRefused = (P.metrics.relayRefused or 0) + 1
        return
    end
    local wanted = {}
    local count = 0
    for index = 1, math.min(#args.ids, h.relayMax) do
        local id = tonumber(args.ids[index])
        if id ~= nil then
            wanted[id] = true
            count = count + 1
        end
    end
    if count == 0 then return end
    local kmh = math.min(h.relayKmh, P.num(args.kmh, 0))
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local list = getCell():getZombieList()
    local cx, cy = car:getX(), car:getY()
    local reach = h.relayReach * h.relayReach
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        if wanted[zombie:getOnlineID()] and (zombie:getX() - cx) ^ 2 + (zombie:getY() - cy) ^ 2 <= reach
                and not P.recent(zombie, now) and P.wild(zombie, car) then
            P.strike(zombie, kmh, driver, now)
        end
    end
end

if type(Events) == "table" and Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:P.onClientCommand", P.onClientCommand) or P.onClientCommand) end

function P.zombiesNear(v, tiles)
    if type(getCell) ~= "function" then return 0 end
    local list = getCell():getZombieList()
    local cx, cy = v:getX(), v:getY()
    local reach, count = tiles * tiles, 0
    for index = 0, list:size() - 1 do
        local zombie = list:get(index)
        if (zombie:getX() - cx) ^ 2 + (zombie:getY() - cy) ^ 2 <= reach and P.wild(zombie, v) then count = count + 1 end
    end
    return count
end

function P.beginTry(row, f, now)
    local u = P.settings.unstuck
    row.tries = P.num(row.tries, 0) + 1
    row.turn = u.angles[(row.tries - 1) % #u.angles + 1]
    row.base = P.num(f.heading, 0)
    row.state, row.untilMs, row.since = "reverse", now + (row.kind == "wedge" and P.settings.wedge.reverseMs or u.reverseMs), nil
    P.metrics.unstuckTries = P.metrics.unstuckTries + 1
    if row.tries == 1 then P.metrics.unstuckStarts = P.metrics.unstuckStarts + 1 end
    if row.tries == 1 and row.kind == "wedge" then P.metrics.wedgeStarts = P.metrics.wedgeStarts + 1 end
    return { phase = "reverse", heading = row.base + row.turn, kmh = u.reverseKmh }, "reverse"
end

function P.unstuckStep(row, f, now)
    local u = P.settings.unstuck
    if type(row) ~= "table" or type(f) ~= "table" then return nil, "no_facts" end
    if f.driving ~= true then
        row.state, row.since, row.tries = nil, nil, 0
        return nil, "idle"
    end
    if row.state == "done" then return nil, "done" end
    if row.state == "rest" then
        if now < P.num(row.untilMs, 0) then return nil, "rest" end
        row.state = nil
    end
    if row.state == "reverse" then
        if now < P.num(row.untilMs, 0) then return { phase = "reverse", heading = row.base + row.turn, kmh = u.reverseKmh }, "reverse" end
        local wedge = row.kind == "wedge"
        row.state, row.untilMs, row.fx, row.fy = "forward", now + (wedge and P.settings.wedge.forwardMs or u.forwardMs), P.num(f.x, 0), P.num(f.y, 0)
        if wedge then return { phase = "replan" }, "replan" end
    end
    if row.state == "forward" then
        local moved = math.sqrt((P.num(f.x, 0) - row.fx) ^ 2 + (P.num(f.y, 0) - row.fy) ^ 2)
        local wedge = row.kind == "wedge"
        if moved >= u.movedTiles then
            if wedge then P.metrics.wedgeFreed = P.metrics.wedgeFreed + 1 end
            row.state, row.tries, row.since, row.kind = nil, 0, nil, nil
            P.metrics.unstuckFreed = P.metrics.unstuckFreed + 1
            return nil, "freed"
        end
        if now < P.num(row.untilMs, 0) then
            if wedge then return { phase = "free" }, "forward" end
            return { phase = "forward", heading = row.base - row.turn * 0.5, kmh = u.forwardKmh }, "forward"
        end
        if P.num(row.tries, 0) >= (wedge and P.settings.wedge.tries or u.maxTries) then
            if wedge then
                row.state = "done"
                P.metrics.unstuckBails = P.metrics.unstuckBails + 1
                P.metrics.wedgeBails = P.metrics.wedgeBails + 1
                return { phase = "bail", why = "wedged" }, "bail"
            end
            if u.giveUp ~= "rest" or P.num(f.zombies, 0) < u.bailBelow then
                row.state = "done"
                P.metrics.unstuckBails = P.metrics.unstuckBails + 1
                return { phase = "bail" }, "bail"
            end
            row.state, row.untilMs, row.tries = "rest", now + u.restMs, 0
            P.metrics.unstuckRests = P.metrics.unstuckRests + 1
            return nil, "rest"
        end
        return P.beginTry(row, f, now)
    end
    local crowded = P.num(f.zombies, 0) >= 1
    if P.num(f.speedKmh, 0) < u.stuckKmh and (crowded or f.wedge == true) then
        row.since = row.since or now
        if now - row.since >= (crowded and u.stuckMs or P.settings.wedge.stuckMs) then
            row.kind = crowded and "zombies" or "wedge"
            return P.beginTry(row, f, now)
        end
        return nil, "watch"
    end
    row.since = nil
    if not crowded then row.tries, row.kind = 0, nil end
    return nil, "moving"
end

function P.wedged(s, row, speed, want, v)
    local w = P.settings.wedge
    if not P.on("cars3_wedge_unstuck") or P.num(want, 0) * 3.6 < w.wantKmh or P.num(speed, 0) * 3.6 >= P.settings.unstuck.stuckKmh then
        row.wx = nil
        return false
    end
    if s.obstacleSince ~= nil or s.terrainWaiting or (s.pursuit ~= nil and not s.pursuit.over)
            or (type(s.navigation) == "table" and s.navigation.reverse ~= nil) then
        row.wx = nil
        return false
    end
    local x, y = v:getX(), v:getY()
    if row.wx == nil or (x - row.wx) ^ 2 + (y - row.wy) ^ 2 > w.moveTiles * w.moveTiles then
        row.wx, row.wy = x, y
        return false
    end
    return true
end

function P.replan(s, now)
    local n = type(s.navigation) == "table" and s.navigation or {}
    s.navigation = { retryAt = 0, index = 1, failedApproaches = n.failedApproaches, reverseTotal = n.reverseTotal }
    s.detourPoints, s.detourIndex, s.pathCurvature, s.plannedReverse, s.reversing = nil, nil, 0, nil, nil
    s.lastProgressAt = now
    P.metrics.wedgeReplans = P.metrics.wedgeReplans + 1
end

function P.driving(s)
    return s.phase == "driving" and not s.braking and not s.exitAt and not s.exitRequested and s.bail == nil
        and (s.route ~= nil or s.straightGoal ~= nil)
end

function P.release(s, row)
    if row.mine then
        s.reversing = nil
        row.mine = nil
    end
end

function P.steer(s, now, speed, heading, want)
    if ProjectALife.CarAttack and ProjectALife.CarAttack.active(s) then
        s.ploughUnstuck = nil
        return nil
    end
    local v = s.vehicle
    if v == nil or not P.on("cars2_unstuck") then return nil end
    local row = s.ploughUnstuck
    if row == nil then
        row = { tries = 0, scanAt = 0, zombies = 0 }
        s.ploughUnstuck = row
    end
    local u = P.settings.unstuck
    if now >= row.scanAt then
        row.scanAt = now + u.scanMs
        row.zombies = P.zombiesNear(v, u.zombieTiles)
    elseif row.state == nil or row.state == "rest" or row.state == "done" then
        P.release(s, row)
        return nil
    end
    local wedge = row.state == nil and P.wedged(s, row, speed, want, v)
    local action = P.unstuckStep(row, { driving = P.driving(s), speedKmh = P.num(speed, 0) * 3.6, zombies = row.zombies,
        x = v:getX(), y = v:getY(), heading = heading, wedge = wedge }, now)
    if row.kind == "wedge" and row.state ~= nil and row.state ~= "done" then s.lastProgressAt = now end
    if action == nil then
        P.release(s, row)
        return nil
    end
    if action.phase == "replan" or action.phase == "free" then
        P.release(s, row)
        if action.phase == "replan" then P.replan(s, now) end
        return nil
    end
    if action.phase == "bail" then
        P.release(s, row)
        local blockade = ProjectALife.DrivingBlockade
        if blockade ~= nil and type(blockade.dismount) == "function" then blockade.dismount(s, action.why or "zombies_stuck", "escape", now) end
        return nil
    end
    s.reversing = action.phase == "reverse" or nil
    row.mine = true
    row.out = row.out or {}
    row.out.target, row.out.speed = action.heading, action.kmh / 3.6
    return row.out
end

function P.tick(s, now, speed, heading)
    if s == nil or s.vehicle == nil then return end
    P.hitStep(s, now, speed, heading)
end

function P.qaLine()
    local m = P.metrics
    return "[ALIFE-QA] CarPlough: row=" .. tostring(P.on("cars2_plough")) .. " hits=" .. m.hits .. " kills=" .. m.kills .. " knocks=" .. m.knocks
        .. " unstuck starts=" .. m.unstuckStarts .. " tries=" .. m.unstuckTries .. " freed=" .. m.unstuckFreed .. " bails=" .. m.unstuckBails
        .. " rests=" .. m.unstuckRests .. " wedge=" .. tostring(P.on("cars3_wedge_unstuck")) .. " wedgeStarts=" .. m.wedgeStarts
        .. " wedgeFreed=" .. m.wedgeFreed .. " wedgeReplans=" .. m.wedgeReplans .. " wedgeBails=" .. m.wedgeBails
end

return P
