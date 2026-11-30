ProjectALife = ProjectALife or {}

local Fire = {
    settings = {
        slowKmh = 25, maxKmh = 60,
        passKmh = 35, passMinKmh = 15, passMaxKmh = 60, passReach = 25,
        range = 25, zombieReach = 10, zombieMaxKmh = 25, sideNear = math.pi / 6, sideFar = math.pi * 5 / 6,
        wideNear = 0.2, wideFar = 2.94,
        crewRadius = 0.6, shotMinMs = 350, beatMs = 250, aimMs = 3000, reloadMs = 2500, exitHoldMs = 4000,
        zombieScanMs = 1500, zombieScanCap = 300, missSpread = 2.5, keepTargetMs = 5000,
    },
    speedTable = { { 0, 1 }, { 4, 1 }, { 8, 0.35 }, { 60, 0.175 } },
    kinds = { player = 1, human = 2, zombie = 3 },
}
ProjectALife.CarFire = Fire

function Fire.number(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function Fire.read(name, low, high, fallback)
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = fallback
    if type(vars) == "table" then value = Fire.number(vars[name], fallback) end
    return math.max(low, math.min(high, value))
end

function Fire.mode()
    return math.floor(Fire.read("Car_FireFromCar", 0, 2, 2))
end

function Fire.passKmh(mode)
    local s = Fire.settings
    local kmh = Fire.read("Car_PassByKmh", s.passMinKmh, s.passMaxKmh, s.passKmh)
    if mode == 1 then kmh = math.min(kmh, s.slowKmh) end
    return kmh
end

function Fire.accuracy(kmh)
    local table_ = Fire.speedTable
    kmh = math.max(0, Fire.number(kmh, 0))
    local last = table_[#table_]
    if kmh >= last[1] then return last[2] end
    for index = 2, #table_ do
        local a, b = table_[index - 1], table_[index]
        if kmh <= b[1] then
            local span = b[1] - a[1]
            if span <= 0 then return b[2] end
            return a[2] + (b[2] - a[2]) * (kmh - a[1]) / span
        end
    end
    return last[2]
end

function Fire.wrap(angle)
    while angle > math.pi do angle = angle - 2 * math.pi end
    while angle < -math.pi do angle = angle + 2 * math.pi end
    return angle
end

function Fire.sideOf(delta)
    local s = Fire.settings
    local size = math.abs(Fire.number(delta, 0))
    if size < s.sideNear then return "ahead" end
    if size > s.sideFar then return "behind" end
    if delta > 0 then return "left" end
    return "right"
end

function Fire.sideOfWide(delta)
    local s = Fire.settings
    local size = math.abs(Fire.number(delta, 0))
    if size < s.wideNear then return "ahead" end
    if size > s.wideFar then return "behind" end
    if delta > 0 then return "left" end
    return "right"
end

function Fire.weaponKind(info)
    if type(info) ~= "table" or info.ranged ~= true then
        if type(info) == "table" and info.ranged == false then return "melee" end
        return nil
    end
    if info.twoHand == true then return "long" end
    local reach = Fire.number(info.maxRange, 99)
    if reach <= 12 then return "pistol" end
    return "long"
end

function Fire.rule(f, mode)
    f = type(f) == "table" and f or {}
    mode = mode or Fire.mode()
    local s = Fire.settings
    if mode == 0 then return false, 0, "option_off" end
    if f.hostileScope == false then return false, 0, "scope" end
    if f.exiting == true then return false, 0, "exiting" end
    if f.weaponKind == nil or f.weaponKind == "melee" then return false, 0, "no_gun" end
    local speed = math.abs(Fire.number(f.speedKmh, 0))
    if Fire.number(f.seat, 0) < 1 then return false, 0, "driver" end
    if f.windowOpen ~= true or f.sideOk == false then return false, 0, "no_opening" end
    if f.friendly == true then return false, 0, "friendly_line" end
    if speed <= s.slowKmh then return true, Fire.accuracy(speed), "slow" end
    if mode >= 2 and speed <= (f.pursuit == true and 100 or s.maxKmh) then return true, Fire.accuracy(speed), "moving" end
    return false, 0, "too_fast"
end

function Fire.driver(shell)
    if not shell then return false end
    local seats = ProjectALife.DrivingSeats
    local car = seats and type(seats.vehicle) == "function" and seats.vehicle(shell)
        or type(shell.getVehicle) == "function" and shell:getVehicle()
    if not car then return false end
    local seat = type(car.getSeat) == "function" and car:getSeat(shell)
    if type(seat) ~= "number" or seat < 0 then
        local record = seats and type(seats.record) == "function" and seats.record(shell)
        if record and record.vehicle == car then seat = record.seat end
    end
    return seat == 0
end

function Fire.nearSegment(px, py, ax, ay, bx, by, radius)
    local dx, dy = bx - ax, by - ay
    local length = dx * dx + dy * dy
    local t = 0
    if length > 1e-9 then t = math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / length)) end
    local cx, cy = ax + dx * t, ay + dy * t
    return (px - cx) ^ 2 + (py - cy) ^ 2 <= radius * radius
end

function Fire.friendlyLine(sx, sy, tx, ty, friends, radius)
    radius = radius or Fire.settings.crewRadius
    for _, friend in ipairs(friends or {}) do
        local fx, fy = tonumber(friend.x), tonumber(friend.y)
        if fx ~= nil and fy ~= nil and (math.abs(fx - sx) > 0.05 or math.abs(fy - sy) > 0.05) then
            if Fire.nearSegment(fx, fy, sx, sy, tx, ty, radius) then return true end
        end
    end
    return false
end

function Fire.pick(candidates, ctx)
    local s = Fire.settings
    if type(candidates) ~= "table" or type(ctx) ~= "table" then return nil, "no_candidates" end
    local speed = math.abs(Fire.number(ctx.speedKmh, 0))
    local reach = Fire.number(ctx.range, s.range)
    local best, bestKey, seen, sideless = nil, nil, 0, 0
    for _, c in ipairs(candidates) do
        local order = Fire.kinds[c.kind]
        local cx, cy = tonumber(c.x), tonumber(c.y)
        if order ~= nil and cx ~= nil and cy ~= nil and c.hostile ~= false then
            local dx, dy = cx - ctx.x, cy - ctx.y
            local gap = math.sqrt(dx * dx + dy * dy)
            local limit = reach
            if c.kind == "zombie" then
                limit = math.min(reach, s.zombieReach)
                if speed > Fire.number(ctx.zombieMaxKmh, s.zombieMaxKmh) then limit = 0 end
            end
            if gap <= limit then
                seen = seen + 1
                local side = Fire.sideOf(Fire.wrap(math.atan2(dy, dx) - ctx.heading))
                if ctx.side ~= nil and side == ctx.side then
                    local key = order * 1000 + gap
                    if bestKey == nil or key < bestKey then best, bestKey = c, key end
                else
                    sideless = sideless + 1
                end
            end
        end
    end
    if best ~= nil then return best, "target" end
    if seen > 0 and sideless > 0 then return nil, "wrong_side" end
    return nil, "no_target"
end

function Fire.exitSoon(ms, now, hold)
    if tonumber(ms) == nil then return false end
    return ms - Fire.number(now, 0) <= (hold or Fire.settings.exitHoldMs)
end

return Fire
