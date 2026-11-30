ProjectALife = ProjectALife or {}

local Damage = {
    settings = {
        scanMs = 250,
        flatBelow = 20,
        flatDrop = 15,
        hitPoints = 6,
        bodyHurt = 35,
        engineEase = 70,
        engineHard = 40,
        engineCritical = 15,
        flatCritical = 3,
        flatSpeed = { 1, 0.65, 0.45, 0.35 },
        flatCorner = { 1, 0.8, 0.6, 0.5 },
        engineEaseSpeed = 0.7,
        engineHardSpeed = 0.45,
        engineCorner = 0.7,
        swerveTiles = 11,
        swerveSide = 4.5,
    },
    metrics = { observed = 0, hits = 0, swerves = 0, limping = 0, critical = 0 },
}
ProjectALife.CarDamage = Damage

function Damage.reset()
    Damage.metrics = { observed = 0, hits = 0, swerves = 0, limping = 0, critical = 0 }
end

function Damage.log(line)
    local log = ProjectALife.DrivingLog
    if log ~= nil and type(log.add) == "function" and pcall(log.add, tostring(line)) then return end
    print("[ALIFE-CAR] " .. tostring(line))
end

function Damage.enabled()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return true end
    local value = vars.Car_DamageEffects
    if value == nil then return true end
    return value == true
end

function Damage.number(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function Damage.seed(text)
    local sum = 7
    for index = 1, #text do sum = (sum * 31 + string.byte(text, index)) % 100003 end
    return sum / 100003
end

function Damage.tireMissing(part)
    return type(part.getInventoryItem) == "function" and part:getInventoryItem() == nil
end

function Damage.readParts(vehicle, snapshot)
    for index = 0, vehicle:getPartCount() - 1 do
        local part = vehicle:getPartByIndex(index)
        local id = tostring(part:getId())
        local condition = Damage.number(part:getCondition(), nil)
        if id:sub(1, 4) == "Tire" then
            local asked, missing = pcall(Damage.tireMissing, part)
            snapshot.tires[id] = asked and missing and 0 or condition
            snapshot.tireCount = snapshot.tireCount + 1
        elseif id == "Engine" then
            snapshot.engine = condition
        elseif id == "EngineDoor" or id == "TrunkDoor" or id:sub(1, 4) == "Door" then
            if condition ~= nil then
                snapshot.body = snapshot.body + condition
                snapshot.bodyCount = snapshot.bodyCount + 1
            end
        end
    end
end

function Damage.read(vehicle)
    if vehicle == nil or type(vehicle.getPartCount) ~= "function" then return nil end
    local snapshot = { tires = {}, tireCount = 0, body = 0, bodyCount = 0, engine = nil }
    if not pcall(Damage.readParts, vehicle, snapshot) then return nil end
    snapshot.body = snapshot.bodyCount > 0 and snapshot.body / snapshot.bodyCount or nil
    return snapshot
end

function Damage.total(snapshot)
    local sum = 0
    for _, value in pairs(snapshot.tires) do sum = sum + (value or 0) end
    return sum + (snapshot.engine or 0) + (snapshot.body or 0)
end

function Damage.state(base, now)
    local s = Damage.settings
    local flat = 0
    for id, value in pairs(now.tires) do
        local was = base.tires[id]
        if value ~= nil and value <= s.flatBelow and (was == nil or was - value >= s.flatDrop) then flat = flat + 1 end
    end
    local engine = math.max(0, math.min(100, Damage.number(now.engine, 100)))
    local body = 100
    if base.body ~= nil and now.body ~= nil and base.body > 0 then body = math.max(0, math.min(100, now.body / base.body * 100)) end
    return { flat = flat, engine = engine, body = body }
end

function Damage.effects(state)
    local s = Damage.settings
    local flat = math.min(#s.flatSpeed - 1, state.flat)
    local speed, corner = s.flatSpeed[flat + 1], s.flatCorner[flat + 1]
    local critical, why = false, nil
    local engine = state.engine
    if engine < s.engineCritical then
        critical, why = true, "engine"
        speed, corner = math.min(speed, s.engineHardSpeed * 0.5), math.min(corner, s.engineCorner)
    elseif engine < s.engineHard then
        local share = (engine - s.engineCritical) / (s.engineHard - s.engineCritical)
        speed = math.min(speed, s.engineHardSpeed + (s.engineEaseSpeed - s.engineHardSpeed) * share)
        corner = math.min(corner, s.engineCorner)
    elseif engine < s.engineEase then
        local share = (engine - s.engineHard) / (s.engineEase - s.engineHard)
        speed = math.min(speed, s.engineEaseSpeed + (1 - s.engineEaseSpeed) * share)
        corner = math.min(corner, 1 - (1 - s.engineCorner) * (1 - share))
    end
    if state.flat >= s.flatCritical then critical, why = true, why or "tires" end
    return { speed = speed, corner = corner, critical = critical, why = why }
end

function Damage.label(state, fx)
    return string.format("flat=%d engine=%.0f%% body=%.0f%% -> speed x%.2f corners x%.2f", state.flat, state.engine, state.body, fx.speed, fx.corner)
end

function Damage.swerve(s, now)
    local heading = Damage.number(s.heading, nil)
    local ok, x, y = pcall(function() return s.vehicle:getX(), s.vehicle:getY() end)
    if heading == nil or not ok or type(s.route) ~= "table" or s.pursuit ~= nil or s.bail ~= nil then return false end
    local side = Damage.seed(tostring(s.vehicle:getId()) .. ":swerve") < 0.5 and -1 or 1
    local st = Damage.settings
    local fx, fy = math.cos(heading), math.sin(heading)
    local point = { x = x + fx * st.swerveTiles - fy * side * st.swerveSide, y = y + fy * st.swerveTiles + fx * side * st.swerveSide, kind = "swerve" }
    table.insert(s.route, math.max(1, math.min(#s.route + 1, tonumber(s.waypoint) or 1)), point)
    local n = s.navigation
    if type(n) == "table" then n.offPath, n.retryAt = true, 0 end
    Damage.metrics.swerves = Damage.metrics.swerves + 1
    Damage.log(string.format("damage: panic swerve car=%s %s", tostring(s.vehicle:getId()), side < 0 and "right" or "left"))
    return true
end

function Damage.apply(s, state, fx)
    s.damageFx = fx
    s.damageCorner = fx.corner < 0.999 and fx.corner or nil
    local base = Damage.number(s.speedKmh, 75) / 3.6
    s.damageCap = fx.speed < 0.999 and base * fx.speed or nil
end

function Damage.observe(s, now)
    if type(s) ~= "table" then return nil end
    -- A car with HP left holds its engine at 100 and guards its body, so only shot tires show up
    -- here. An exhausted car is stopped by CarHealth, not by this reaction.
    local hull = ProjectALife.CarHullHealth
    local pool = hull and hull.eligible(s.vehicle) and hull.read(s.vehicle)
    if pool and pool.current <= 0 then
        s.damageFx, s.damageCorner, s.damageCap, s.damageBase, s.damageTotal = nil, nil, nil, nil, nil
        s.damageState, s.damageDone = nil, nil
        return nil
    end
    if not Damage.enabled() then return nil end
    if s.exitAt or s.detaching or s.bail ~= nil then return nil end
    local health = ProjectALife.CarCombatHealth
    if health and not health.npcDriven(s.vehicle) then return nil end
    if now < (s.damageScanAt or 0) then return nil end
    s.damageScanAt = now + Damage.settings.scanMs
    local snapshot = Damage.read(s.vehicle)
    if snapshot == nil then return nil end
    Damage.metrics.observed = Damage.metrics.observed + 1
    if s.damageBase == nil then
        s.damageBase, s.damageTotal = snapshot, Damage.total(snapshot)
    end
    local state = Damage.state(s.damageBase, snapshot)
    local fx = Damage.effects(state)
    local total = Damage.total(snapshot)
    local lost = s.damageTotal - total
    s.damageTotal = total
    local before = s.damageState
    s.damageState = state
    Damage.apply(s, state, fx)
    local id = tostring(s.vehicle:getId())
    if lost >= Damage.settings.hitPoints then
        Damage.metrics.hits = Damage.metrics.hits + 1
        Damage.log(string.format("damage: car=%s hit lost=%.0f points %s", id, lost, Damage.label(state, fx)))
        if not s.panicked then
            s.panicked = true
            Damage.swerve(s, now)
        end
    elseif before == nil or before.flat ~= state.flat or math.abs(before.engine - state.engine) >= 5 then
        if fx.speed < 0.999 or fx.corner < 0.999 then Damage.metrics.limping = Damage.metrics.limping + 1 end
        if before ~= nil then Damage.log(string.format("damage: car=%s %s", id, Damage.label(state, fx))) end
    end
    if fx.critical and not s.damageDone then
        s.damageDone = true
        Damage.metrics.critical = Damage.metrics.critical + 1
        Damage.log(string.format("damage: critical (%s) car=%s %s -> pulling over, crew bails out", tostring(fx.why), id, Damage.label(state, fx)))
        local blockade = ProjectALife.DrivingBlockade
        if blockade ~= nil then blockade.dismount(s, "damage_" .. tostring(fx.why), "damage", now) end
        return "critical"
    end
    return lost >= Damage.settings.hitPoints and "hit" or nil
end

return Damage
