ProjectALife = ProjectALife or {}
require "ProjectALife/Driving/ALifeDrivingLog"
local S = { probeMs = 6000, probeSpeed = 0.8, probeTiles = 1.5, maxYaw = 2.5, maxStep = 0.1,
    windowMs = 4000, asleepMs = 2000, wakeGapMs = 500, giveUpAfter = 3,
    metrics = { engaged = 0, steps = 0, refused = 0, stalls = 0, asleep = 0, wakes = 0, gaveUp = 0, unloaded = 0,
        zLifted = 0, zLowered = 0, zFloorChanged = 0 },
    ground = { metresPerFloor = 2.44949, tolerance = 0.02, floorSlack = 0.05, restMin = 0.05, restMax = 0.6, restFallback = 0.25 },
    rests = {} }
ProjectALife.DrivingScripted = S

function S.mode()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = tonumber(vars.Car_ScriptedDrive) end
    if value == nil or value ~= value then value = 1 end
    return math.max(0, math.min(2, math.floor(value)))
end

function S.usable(car)
    return car ~= nil and type(car.setWorldTransform) == "function" and type(car.getWorldTransform) == "function"
        and type(car.getWorldPos) == "function" and type(car.setAngles) == "function"
        and type(car.setPhysicsActive) == "function"
end

function S.engage(s, why)
    s.scripted = true
    s.scriptVx, s.scriptVy, s.scriptYaw = 0, 0, 0
    S.forgetRest(s.vehicle)
    S.metrics.engaged = S.metrics.engaged + 1
    ProjectALife.DrivingLog.add("drive scripted: car=" .. tostring(s.vehicle:getId()) .. " " .. tostring(why)
        .. "; the car is moved along the route by position steps (engine on, no wheel force)")
end

function S.waiting(s)
    return s.started == nil or s.braking or s.obstacleSince ~= nil or s.terrainWaiting or s.reversing
        or not (s.route or s.straightGoal)
end

function S.stuck(s, now, speed)
    if S.waiting(s) then
        s.stallAt = nil
        return false
    end
    if now - s.started < S.probeMs then return false end
    local v = s.vehicle
    local x, y = v:getX(), v:getY()
    if s.stallAt == nil or now < s.stallAt then
        s.stallAt, s.stallX, s.stallY = now, x, y
        return false
    end
    local span = now - s.stallAt
    if span < S.windowMs then return false end
    local moved = math.sqrt((x - s.stallX) ^ 2 + (y - s.stallY) ^ 2)
    s.stallAt, s.stallX, s.stallY = now, x, y
    s.stallSpeed = moved / (span / 1000)
    return s.stallSpeed < S.probeSpeed
end

function S.asleep(car)
    if type(car.isPhysicsActive) ~= "function" then return false end
    local ok, active = pcall(car.isPhysicsActive, car)
    return ok and active == false
end

function S.chunksAround(car)
    if type(getCell) ~= "function" then return true end
    local cell = getCell()
    if cell == nil then return true end
    local x, y = car:getX(), car:getY()
    for dx = -8, 8, 8 do
        for dy = -8, 8, 8 do
            if cell:getGridSquare(math.floor(x + dx), math.floor(y + dy), 0) == nil then return false end
        end
    end
    return true
end

function S.wake(s, now)
    local v = s.vehicle
    if not S.asleep(v) then
        s.asleepSince, s.chunksMissing = nil, nil
        return false
    end
    s.asleepSince = s.asleepSince or now
    if now - (s.wakeAt or -S.wakeGapMs) >= S.wakeGapMs then
        s.wakeAt = now
        s.chunksMissing = not S.chunksAround(v) or nil
        if type(v.setPhysicsActive) == "function" then
            S.metrics.wakes = S.metrics.wakes + 1
            pcall(v.setPhysicsActive, v, true)
        end
        if s.chunksMissing then S.metrics.unloaded = S.metrics.unloaded + 1 end
    end
    if s.chunksMissing then return false end
    return now - s.asleepSince >= S.asleepMs
end

function S.watch(s, now, speed)
    if s.scripted then return true end
    local mode = S.mode()
    if s.started ~= nil and not s.braking and s.npc ~= nil and s.vehicle:getDriver() == s.npc then
        if S.wake(s, now) and mode ~= 0 and S.usable(s.vehicle) then
            S.metrics.asleep = S.metrics.asleep + 1
            S.engage(s, string.format("the physics body stayed asleep for %.1f s with the driver seated", (now - s.asleepSince) / 1000))
            return true
        end
    end
    if mode == 0 or not S.usable(s.vehicle) then return false end
    if speed > (s.scriptPeak or 0) then s.scriptPeak = speed end
    if s.chunksMissing then return false end
    if mode == 2 then
        if s.started ~= nil and not s.braking then S.engage(s, "option Car_ScriptedDrive=always") return true end
        return false
    end
    if S.stuck(s, now, speed) then
        S.metrics.stalls = S.metrics.stalls + 1
        S.engage(s, string.format("the real wheels moved it only %.2f m/s over %.0f s (peak %.1f km/h)", s.stallSpeed or 0,
            S.windowMs / 1000, (s.scriptPeak or 0) * 3.6))
        return true
    end
    return false
end

function S.recovered(s, why)
    s.recoveries = (s.recoveries or 0) + 1
    local blockade = ProjectALife.DrivingBlockade
    if blockade ~= nil and blockade.enabled() and not blockade.skip(s) then return false end
    if s.recoveries >= S.giveUpAfter then
        S.metrics.gaveUp = S.metrics.gaveUp + 1
        s.braking, s.stalled = true, true
        s.stopReason = s.stopReason or string.format("Gave up after %d failed stall recoveries (%s%s); parked with route retained.",
            s.recoveries, tostring(why), s.chunksMissing and ", the chunks around the car are not loaded" or "")
        ProjectALife.DrivingLog.add("drive stalled: car=" .. tostring(s.vehicle:getId()) .. " " .. s.stopReason)
        return true
    end
    return false
end

function S.velocity(s)
    local vx, vy = s.scriptVx or 0, s.scriptVy or 0
    return vx, vy, math.sqrt(vx * vx + vy * vy)
end

function S.place(car, x, y, heading)
    if not S.usable(car) then S.metrics.refused = S.metrics.refused + 1 return false end
    car:setPhysicsActive(false)
    car:setPhysicsActive(true)
    car:setAngles(0, 90 - heading * 180 / math.pi, 0)
    S.here = S.here or Vector3f.new()
    local here = car:getWorldPos(0, 0, 0, S.here)
    S.pose = S.pose or Transform.new()
    local pose = car:getWorldTransform(S.pose)
    local origin = pose:getOrigin()
    origin:set(origin:x() + (x - here:x()), origin:y() + S.groundLift(car, here), origin:z() + (y - here:y()))
    car:setWorldTransform(pose)
    return true
end

function S.clampOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("car_z_clamp") == true
end

function S.carKey(car)
    if type(car.getId) == "function" then
        local ok, id = pcall(car.getId, car)
        if ok and id ~= nil then return id end
    end
    return tostring(car)
end

function S.forgetRest(car)
    if car ~= nil then S.rests[S.carKey(car)] = nil end
end

function S.captureRest(car, z)
    local g = S.ground
    local floor = math.max(0, math.floor(z + g.floorSlack))
    local rest = z - floor
    if rest < g.restMin or rest > g.restMax then rest = g.restFallback end
    local row = { floor = floor, rest = rest }
    S.rests[S.carKey(car)] = row
    return row
end

function S.floorSolid(car, floor)
    if floor <= 0 then return true end
    if type(getCell) ~= "function" then return true end
    local cell = getCell()
    if cell == nil then return true end
    local sq = cell:getGridSquare(math.floor(car:getX()), math.floor(car:getY()), floor)
    if sq == nil then return false end
    if type(sq.getFloor) ~= "function" then return true end
    return sq:getFloor() ~= nil
end

function S.groundFloor(car, row, z)
    local now = math.max(0, math.floor(z + S.ground.floorSlack))
    if now > row.floor and S.floorSolid(car, now) then
        row.floor = now
        S.metrics.zFloorChanged = S.metrics.zFloorChanged + 1
    elseif not S.floorSolid(car, row.floor) then
        row.floor = math.min(row.floor - 1, now)
        if row.floor < 0 then row.floor = 0 end
        S.metrics.zFloorChanged = S.metrics.zFloorChanged + 1
    end
    return row.floor
end

function S.groundLift(car, here)
    if not S.clampOn() or type(here.z) ~= "function" then return 0 end
    local z = tonumber(here:z())
    if z == nil or z ~= z then return 0 end
    local row = S.rests[S.carKey(car)]
    if row == nil then row = S.captureRest(car, z) end
    local want = S.groundFloor(car, row, z) + row.rest
    local dz = want - z
    if math.abs(dz) <= S.ground.tolerance then return 0 end
    if dz > 0 then S.metrics.zLifted = S.metrics.zLifted + 1 else S.metrics.zLowered = S.metrics.zLowered + 1 end
    return dz * S.ground.metresPerFloor
end

function S.step(s, heading, ax, ay, alpha, dt)
    dt = math.min(dt, S.maxStep)
    local vx = (s.scriptVx or 0) + ax * dt
    local vy = (s.scriptVy or 0) + ay * dt
    local yaw = (s.scriptYaw or 0) + alpha * dt
    if yaw > S.maxYaw then yaw = S.maxYaw elseif yaw < -S.maxYaw then yaw = -S.maxYaw end
    local nextHeading = heading + yaw * dt
    local along = vx * math.cos(nextHeading) + vy * math.sin(nextHeading)
    vx, vy = math.cos(nextHeading) * along, math.sin(nextHeading) * along
    s.scriptVx, s.scriptVy, s.scriptYaw = vx, vy, yaw
    local v = s.vehicle
    S.metrics.steps = S.metrics.steps + 1
    s.turnTorque = 0
    local guard = ProjectALife.CarsObstacle
    if guard ~= nil and guard.stepBlocked(s, v:getX() + vx * dt, v:getY() + vy * dt, nextHeading) then
        s.scriptVx, s.scriptVy, s.scriptYaw = 0, 0, 0
        S.metrics.refused = S.metrics.refused + 1
        return false
    end
    return S.place(v, v:getX() + vx * dt, v:getY() + vy * dt, nextHeading)
end

return S
