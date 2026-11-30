ProjectALife = ProjectALife or {}

local Cover = {
    settings = {
        gap = 0.9,
        endBias = 0.55,
        spread = 1.0,
        broadside = 0.45,
        minHalfWidth = 0.6,
        minHalfLength = 1.2,
    },
    shares = { 0.55, 0, -0.55, 0.28, -0.28, 0.8, -0.8 },
    kinds = { "engine", "door", "trunk", "engine", "trunk", "engine", "trunk" },
}
ProjectALife.CarCover = Cover

function Cover.number(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then return fallback end
    return value
end

function Cover.hull(spec)
    if type(spec) ~= "table" then return nil end
    local x, y, heading = Cover.number(spec.x, nil), Cover.number(spec.y, nil), Cover.number(spec.heading, nil)
    if x == nil or y == nil or heading == nil then return nil end
    local s = Cover.settings
    local engine = Cover.number(spec.engine, 1) < 0 and -1 or 1
    return { x = x, y = y, heading = heading, engine = engine,
        halfWidth = math.max(s.minHalfWidth, Cover.number(spec.halfWidth, 1.0)),
        halfLength = math.max(s.minHalfLength, Cover.number(spec.halfLength, 2.3)) }
end

function Cover.side(hull, shooter)
    local sx, sy = Cover.number(shooter and shooter.x, nil), Cover.number(shooter and shooter.y, nil)
    if sx == nil or sy == nil then return nil end
    local dx, dy = sx - hull.x, sy - hull.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then return nil end
    local fx, fy = math.cos(hull.heading), math.sin(hull.heading)
    local along, across = dx * fx + dy * fy, -dx * fy + dy * fx
    return { along = along / length, across = across / length, distance = length }
end

function Cover.slots(spec, shooter, count)
    local hull = Cover.hull(spec)
    local out = {}
    count = math.floor(Cover.number(count, 0))
    if hull == nil or count < 1 then return out end
    local view = Cover.side(hull, shooter)
    if view == nil then return out end
    local s = Cover.settings
    local fx, fy = math.cos(hull.heading), math.sin(hull.heading)
    local lx, ly = -fy, fx
    local broadside = math.abs(view.across) >= s.broadside
    for index = 1, count do
        local slot = (index - 1) % #Cover.shares + 1
        local ring = math.floor((index - 1) / #Cover.shares)
        local share = Cover.shares[slot]
        local along, lateral, kind, side
        if broadside then
            side = view.across > 0 and -1 or 1
            along = share * hull.halfLength * hull.engine
            lateral = side * (hull.halfWidth + s.gap + ring * 1.2)
            kind = Cover.kinds[slot]
        else
            side = 0
            local towards = view.along > 0 and -1 or 1
            along = towards * (hull.halfLength + s.gap + ring * 1.2)
            lateral = share * hull.halfWidth * 2.2 * s.spread
            kind = "far_end"
        end
        out[index] = { x = hull.x + fx * along + lx * lateral, y = hull.y + fy * along + ly * lateral,
            kind = kind, side = side, shield = broadside and kind or "hull" }
    end
    return out
end

function Cover.describe(spec, shooter)
    local hull = Cover.hull(spec)
    if hull == nil then return "no hull" end
    local view = Cover.side(hull, shooter)
    if view == nil then return "no shooter" end
    return string.format("%s engine=%s shooterAcross=%.2f shooterAlong=%.2f", math.abs(view.across) >= Cover.settings.broadside and "broadside" or "end_on",
        hull.engine > 0 and "front" or "rear", view.across, view.along)
end

return Cover
