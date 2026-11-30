ProjectALife = ProjectALife or {}

local O = {
    settings = { aheadMin = 1, aheadMax = 3, aheadPerMs = 0.5, sampleMs = 100, replanAfterMs = 800, replanGapMs = 3000,
        lateral = 0.8, lead = 0.2, sceneMs = 1000, rowMs = 1000 },
    metrics = { marked = 0, aheadHits = 0, replans = 0, stepRefused = 0 },
    rowAt = -1e12,
    rowOn = false,
}
ProjectALife.CarsObstacle = O

function O.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function O.enabled()
    local now = O.now()
    if now - O.rowAt >= O.settings.rowMs or now < O.rowAt then
        O.rowAt = now
        local e = ProjectALife.Experiments
        O.rowOn = e ~= nil and type(e.enabled) == "function" and e.enabled("cars4_obstacle_avoid") == true
    end
    return O.rowOn
end

function O.solidObject(o)
    if o == nil or type(o.getContainer) ~= "function" then return false end
    if type(instanceof) == "function" then
        if instanceof(o, "IsoWorldInventoryObject") or instanceof(o, "IsoDeadBody") or instanceof(o, "IsoMovingObject") then
            return false
        end
    end
    return o:getContainer() ~= nil
end

function O.mark(value)
    if not O.enabled() then return end
    local sq = value.sq
    if sq == nil or type(sq.getObjects) ~= "function" then return end
    local objects = sq:getObjects()
    if objects == nil then return end
    for i = 0, objects:size() - 1 do
        if O.solidObject(objects:get(i)) then
            value.reason, value.cars4 = "solid obstacle", true
            O.metrics.marked = O.metrics.marked + 1
            return
        end
    end
end

function O.scene(z)
    local now = O.now()
    local sc = O.cache
    if sc == nil or sc.z ~= z or now - sc.at >= O.settings.sceneMs or now < sc.at then
        sc = { squares = {}, edges = {}, z = z, at = now }
        O.cache = sc
    end
    return sc
end

function O.hitTile(tile)
    return tile ~= nil and tile.sq ~= nil and tile.reason == "solid obstacle"
end

function O.probe(v, heading, from, reach)
    local R = ProjectALife.DrivingRoute
    if R == nil or type(R.square) ~= "function" or type(R.dimensions) ~= "function" then return nil end
    local halfWidth, halfLength = R.dimensions(v, 0)
    local sc = O.scene(math.floor(v:getZ()))
    local fx, fy = math.cos(heading), math.sin(heading)
    local side = halfWidth * O.settings.lateral
    local d = 0.5
    while d <= reach + 0.001 do
        local along = halfLength + d
        for k = -1, 1 do
            local x = from.x + fx * along - fy * side * k
            local y = from.y + fy * along + fx * side * k
            if O.hitTile(R.square(sc, x, y)) then return { x = math.floor(x), y = math.floor(y), distance = d } end
        end
        d = d + 0.5
    end
    return nil
end

function O.replan(s, now)
    if ProjectALife.CarAttack and ProjectALife.CarAttack.active(s) then return end
    local n = type(s.navigation) == "table" and s.navigation or {}
    local recovery = ProjectALife.DrivingRecovery
    if recovery ~= nil and type(recovery.remember) == "function" then recovery.remember(s, n, s.heading or 0, now) end
    s.navigation = { retryAt = 0, index = 1, failedApproaches = n.failedApproaches, reverseTotal = n.reverseTotal }
    s.detourPoints, s.detourIndex, s.pathCurvature, s.plannedReverse = nil, nil, 0, nil
    O.metrics.replans = O.metrics.replans + 1
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" then
        log.add("Car " .. tostring(s.vehicle:getId()) .. ": solid object ahead at "
            .. tostring(s.cars4Hit and s.cars4Hit.x) .. "," .. tostring(s.cars4Hit and s.cars4Hit.y) .. "; braking and replanning.")
    end
end

function O.ahead(s, now, speed, heading, target, desired)
    if not O.enabled() or s == nil or s.vehicle == nil then return false end
    if s.reversing or (desired or 0) <= 0 or (type(s.navigation) == "table" and s.navigation.reverse ~= nil) then
        s.cars4Hit, s.cars4HitSince = nil, nil
        return false
    end
    local st = O.settings
    if now < (s.cars4SampleAt or 0) then return s.cars4Hit ~= nil end
    s.cars4SampleAt = now + st.sampleMs
    local v = s.vehicle
    local reach = math.max(st.aheadMin, math.min(st.aheadMax, st.aheadMin + (speed or 0) * st.aheadPerMs))
    local from = { x = v:getX(), y = v:getY() }
    local okProbe, hit = pcall(O.probe, v, target or heading, from, reach)
    if not okProbe then hit = nil end
    if hit == nil and okProbe and math.abs((target or heading) - heading) > 0.05 then
        okProbe, hit = pcall(O.probe, v, heading, from, st.aheadMin)
        if not okProbe then hit = nil end
    end
    if hit == nil then
        s.cars4Hit, s.cars4HitSince = nil, nil
        return false
    end
    s.cars4Hit = hit
    if s.cars4HitSince == nil then
        s.cars4HitSince = now
        O.metrics.aheadHits = O.metrics.aheadHits + 1
    end
    if now - s.cars4HitSince >= st.replanAfterMs and now >= (s.cars4ReplanAt or 0) then
        s.cars4ReplanAt = now + st.replanGapMs
        s.cars4HitSince = now
        O.replan(s, now)
    end
    return true
end

function O.stepBlocked(s, x, y, heading)
    local ok, blocked = pcall(O.stepBlockedRaw, s, x, y, heading)
    return ok and blocked == true
end

function O.stepBlockedRaw(s, x, y, heading)
    if not O.enabled() or s == nil or s.vehicle == nil then return false end
    local R = ProjectALife.DrivingRoute
    if R == nil or type(R.square) ~= "function" or type(R.dimensions) ~= "function" then return false end
    local v = s.vehicle
    local mx, my = x - v:getX(), y - v:getY()
    if mx * mx + my * my < 0.000001 then return false end
    local fx, fy = math.cos(heading), math.sin(heading)
    local sign = (mx * fx + my * fy) < 0 and -1 or 1
    local halfWidth, halfLength = R.dimensions(v, 0)
    local sc = O.scene(math.floor(v:getZ()))
    local reach = halfLength + O.settings.lead
    local side = halfWidth * O.settings.lateral
    for k = -1, 1 do
        local ox, oy = fx * reach * sign - fy * side * k, fy * reach * sign + fx * side * k
        local before = R.square(sc, v:getX() + ox, v:getY() + oy)
        local after = R.square(sc, x + ox, y + oy)
        if after ~= before then
            local blocked = O.hitTile(after) or (type(R.edge) == "function" and R.edge(sc, before, after) == true)
            if blocked then
                O.metrics.stepRefused = O.metrics.stepRefused + 1
                return true
            end
        end
    end
    return false
end

function O.qaLine()
    local m = O.metrics
    return string.format("[ALIFE-QA] CarsObstacle: row=%s marked=%d aheadHits=%d replans=%d stepRefused=%d",
        tostring(O.enabled()), m.marked, m.aheadHits, m.replans, m.stepRefused)
end

return O
