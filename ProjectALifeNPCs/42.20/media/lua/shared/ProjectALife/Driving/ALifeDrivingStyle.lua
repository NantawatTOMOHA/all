ProjectALife = ProjectALife or {}

local Style = {
    ids = { "careful", "normal", "fast", "reckless" },
    table = {
        careful = { cruise = 0.8, steer = 0.8, bend = 0.8, yaw = 0.85, headway = 0.4, decel = 1.6, latMax = 4.5 },
        normal = { cruise = 1, steer = 1, bend = 1, yaw = 1, headway = 0.2, decel = 2, latMax = 6 },
        fast = { cruise = 1.3, steer = 1.08, bend = 1.1, yaw = 1.05, headway = 0.12, decel = 2.6, latMax = 6.2 },
        reckless = { cruise = 1.5, steer = 1.15, bend = 1.2, yaw = 1.1, headway = 0.06, decel = 3.2, latMax = 6.5 },
    },
    roles = { hostile_active = { floor = "fast" }, civilian = { ceiling = "careful" } },
    capKmh = 90,
    minKmh = 12,
}
ProjectALife.DrivingStyle = Style

function Style.index(id)
    for index = 1, #Style.ids do
        if Style.ids[index] == id then return index end
    end
    return nil
end

function Style.baseId()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = type(vars) == "table" and tonumber(vars.Car_DriveStyle) or nil
    if value == nil or value ~= value then value = 2 end
    value = math.max(1, math.min(#Style.ids, math.floor(value)))
    return Style.ids[value]
end

function Style.params(id)
    return Style.table[id] or Style.table.normal
end

function Style.of(session)
    local id = type(session) == "table" and session.style or nil
    if id == nil then id = Style.baseId() end
    local params = Style.params(id)
    if ProjectALife.Cars5 ~= nil then params = ProjectALife.Cars5.live(session, id, params) or params end
    return params, id
end

function Style.pick(role, base)
    base = Style.index(base) and base or Style.baseId()
    local rule = Style.roles[role]
    if ProjectALife.Cars5 ~= nil then rule = ProjectALife.Cars5.roleRule(role, rule) end
    if rule == nil then return base end
    local at = Style.index(base)
    if rule.floor ~= nil then at = math.max(at, Style.index(rule.floor)) end
    if rule.ceiling ~= nil then at = math.min(at, Style.index(rule.ceiling)) end
    return Style.ids[at]
end

function Style.scaleKmh(kmh, id)
    kmh = tonumber(kmh)
    if kmh == nil then return nil end
    local scaled = kmh * Style.params(id).cruise
    if scaled > Style.capKmh then scaled = math.max(Style.capKmh, kmh) end
    return math.max(Style.minKmh, scaled)
end

function Style.assign(session, id)
    if type(session) ~= "table" or Style.index(id) == nil then return false end
    local from = Style.params(session.style or Style.baseId()).cruise
    local to = Style.params(id).cruise
    session.style = id
    local tuning = session.tuning
    if type(tuning) == "table" and tonumber(tuning.speedKmh) ~= nil and from > 0 then
        local kmh = tuning.speedKmh / from * to
        if kmh > Style.capKmh then kmh = math.max(Style.capKmh, tuning.speedKmh) end
        tuning.speedKmh = math.max(Style.minKmh, kmh)
        session.speedKmh, session.cruiseSpeed = tuning.speedKmh, tuning.speedKmh / 3.6
    end
    return true
end

function Style.cornering(session, cornering)
    local p = Style.of(session)
    return math.min(cornering * p.bend, p.latMax)
end

function Style.steerBase(session, cruise)
    local p = Style.of(session)
    return cruise / p.cruise * p.steer
end

function Style.yawLimit(session, yaw)
    return yaw * Style.of(session).yaw
end

function Style.brakeLimit(session, clear, speed)
    local p = Style.of(session)
    return math.sqrt(2 * p.decel * math.max(0, clear - 0.7 - speed * p.headway))
end

return Style
