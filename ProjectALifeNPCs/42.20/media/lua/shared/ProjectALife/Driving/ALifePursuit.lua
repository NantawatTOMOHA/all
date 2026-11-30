ProjectALife = ProjectALife or {}

local Pursuit = {
    settings = {
        replanTiles = 6,
        replanMs = 1200,
        minGapMs = 600,
        leadSeconds = 2.5,
        leadMax = 30,
        contactTiles = 9,
        ramContactTiles = 2.5,
        ramBeyond = 8,
        lostMs = 12000,
        giveUpTiles = 130,
        maxMs = 60000,
        replanBudget = 8,
        budgetMs = 10000,
    },
    metrics = { begun = 0, replans = 0, contacts = 0, gaveUp = 0 },
}
ProjectALife.DrivingPursuit = Pursuit

function Pursuit.active(s)
    return s.pursuit ~= nil and not s.pursuit.over
end

function Pursuit.waiting(s)
    return Pursuit.active(s) and not s.pursuit.attack and s.route ~= nil and #s.route == 0
        and not (s.braking or s.stopRequested or s.resumeIntent == false or s.bail or s.exitRequested or s.exitAt or s.detaching)
end

function Pursuit.reset()
    Pursuit.metrics = { begun = 0, replans = 0, contacts = 0, gaveUp = 0 }
end

function Pursuit.dist(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return math.sqrt(dx * dx + dy * dy)
end

function Pursuit.lead(tx, ty, vx, vy, cx, cy, cruise)
    local s = Pursuit.settings
    local gap = Pursuit.dist(cx, cy, tx, ty)
    local seconds = math.min(s.leadSeconds, gap / math.max(2, tonumber(cruise) or 10))
    local ox, oy = (tonumber(vx) or 0) * seconds, (tonumber(vy) or 0) * seconds
    local reach = math.sqrt(ox * ox + oy * oy)
    if reach > s.leadMax then ox, oy = ox / reach * s.leadMax, oy / reach * s.leadMax end
    return tx + ox, ty + oy
end

function Pursuit.begin(s, spec, now)
    if type(s) ~= "table" or type(spec) ~= "table" or type(spec.target) ~= "function" then return nil end
    local p = {
        target = spec.target,
        exit = spec.exit,
        ram = spec.ram == true,
        attack = spec.attack == true,
        tracking = spec.tracking == true,
        startedAt = now,
        maxMs = tonumber(spec.maxMs) or Pursuit.settings.maxMs,
        planned = nil,
        plannedAt = -1e9,
        replanAt = -1e9,
        window = {},
        mode = "chase",
        over = false,
    }
    s.pursuit = p
    s.pursuitRoute = s.route
    s.route, s.waypoint = {}, 1
    Pursuit.metrics.begun = Pursuit.metrics.begun + 1
    return p
end

function Pursuit.setGoal(s, x, y, kind, tail)
    s.route = { { x = x, y = y, kind = kind } }
    if tail then s.route[2] = { x = x + 1, y = y } end
    s.waypoint = 1
end

function Pursuit.replan(s)
    local n = s.navigation
    if n ~= nil then
        n.offPath = true
        n.retryAt = 0
    end
end

function Pursuit.allowReplan(p, now)
    local s = Pursuit.settings
    if now - p.replanAt < s.minGapMs then return false end
    local kept = {}
    for _, at in ipairs(p.window) do if now - at < s.budgetMs then kept[#kept + 1] = at end end
    p.window = kept
    return #kept < s.replanBudget
end

function Pursuit.finish(s, why, now)
    local p = s.pursuit
    if p == nil or p.over or p.remote then return nil end
    p.over, p.why = true, why
    if why == "contact" or why == "rammed" then
        Pursuit.metrics.contacts = Pursuit.metrics.contacts + 1
        s.contact = true
        local car = s.vehicle
        Pursuit.setGoal(s, car:getX(), car:getY(), "dismount", false)
    else
        Pursuit.metrics.gaveUp = Pursuit.metrics.gaveUp + 1
        if type(p.exit) == "table" and #p.exit > 0 then
            s.route, s.waypoint = p.exit, 1
        else
            s.braking, s.stopReason = true, "Pursuit ended (" .. tostring(why) .. "); parked."
        end
    end
    Pursuit.replan(s)
    return why
end

function Pursuit.tick(s, now)
    local p = s.pursuit
    if p == nil or p.over or p.remote or p.attack then return nil end
    local settings = Pursuit.settings
    local car = s.vehicle
    local cx, cy = car:getX(), car:getY()
    local ok, t = pcall(p.target)
    local finite = ProjectALife.DrivingRoute.finite
    if not ok or type(t) ~= "table" or t.dead == true or not finite(t.x) or not finite(t.y) then
        return Pursuit.finish(s, "target_gone", now)
    end
    local gap = Pursuit.dist(cx, cy, t.x, t.y)
    if t.seen == false then p.lostAt = p.lostAt or now else p.lostAt = nil end
    if now - p.startedAt >= p.maxMs then return Pursuit.finish(s, "timeout", now) end
    if gap > settings.giveUpTiles then return Pursuit.finish(s, "too_far", now) end
    if p.lostAt ~= nil and now - p.lostAt >= settings.lostMs then return Pursuit.finish(s, "lost", now) end
    if p.ram then
        if not p.attack and gap <= settings.ramContactTiles then return Pursuit.finish(s, "rammed", now) end
    elseif not p.tracking and gap <= settings.contactTiles then
        return Pursuit.finish(s, "contact", now)
    end
    local gx, gy
    if p.ram and gap <= settings.contactTiles then
        local ux, uy = (t.x - cx) / math.max(0.1, gap), (t.y - cy) / math.max(0.1, gap)
        gx, gy = t.x + ux * settings.ramBeyond, t.y + uy * settings.ramBeyond
        p.mode = "ram"
    else
        gx, gy = Pursuit.lead(t.x, t.y, t.vx, t.vy, cx, cy, s.cruiseSpeed)
        p.mode = "chase"
    end
    local moved = p.planned == nil and math.huge or Pursuit.dist(p.planned.x, p.planned.y, gx, gy)
    local due = p.planned == nil or moved > settings.replanTiles or (now - p.plannedAt >= settings.replanMs and moved > 1.5)
    if due and Pursuit.allowReplan(p, now) then
        p.planned, p.plannedAt, p.replanAt = { x = gx, y = gy }, now, now
        p.window[#p.window + 1] = now
        Pursuit.setGoal(s, gx, gy, nil, true)
        Pursuit.replan(s)
        Pursuit.metrics.replans = Pursuit.metrics.replans + 1
    elseif s.route ~= nil and s.route[1] ~= nil and p.planned ~= nil then
        s.route[1].x, s.route[1].y = p.planned.x, p.planned.y
    end
    return p.mode
end

function Pursuit.applyUpdate(s, args)
    local route, tuning = ProjectALife.DrivingRoute, ProjectALife.DrivingTuning
    if s == nil or type(args) ~= "table" or s.token ~= args.token or (s.trip or 0) ~= args.trip
            or s.vehicle:getId() ~= args.vehicleId or not route.finite(args.serial)
            or s.attackTakeoverTrip == (s.trip or 0) or s.pursuit and s.pursuit.attack
            or args.serial <= (s.pursuitSerial or 0) or s.braking or s.stopRequested or s.resumeIntent == false
            or s.bail or s.exitRequested or s.exitAt or s.detaching then return false end
    local points = route.copy(args.route)
    local values = tuning.validate(args.tuning)
    if points == nil or #points == 0 or values == nil then return false end
    local previous = s.pursuit and s.pursuit.remote and s.pursuit.route or nil
    local changed = previous == nil or #points ~= #previous
    for i, point in ipairs(points) do
        local old = previous and previous[i]
        if old == nil or old.x ~= point.x or old.y ~= point.y or old.kind ~= point.kind then changed = true end
    end
    s.pursuitSerial = args.serial
    s.pursuit = { remote = true, over = false, route = points }
    tuning.apply(s, values)
    if changed then
        s.route, s.waypoint = route.copy(points), 1
        Pursuit.replan(s)
    end
    return true
end

return Pursuit
