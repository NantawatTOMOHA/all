ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapGeometry then return ProjectALife.SquadMapGeometry end

local Geometry = {
    maxPoints = 8,
    vehicleRank = { parked = 1, abandoned = 2, car = 3, heli = 4 },
}
ProjectALife.SquadMapGeometry = Geometry

function Geometry.finite(value)
    value = tonumber(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

function Geometry.triangleArea(ax, ay, bx, by, cx, cy)
    return math.abs((bx - ax) * (cy - ay) - (cx - ax) * (by - ay)) * 0.5
end

function Geometry.simplify(flat, limit)
    if type(flat) ~= "table" then return nil end
    limit = math.max(2, math.floor(tonumber(limit) or Geometry.maxPoints))
    local points = {}
    for index = 1, #flat - 1, 2 do
        local x, y = Geometry.finite(flat[index]), Geometry.finite(flat[index + 1])
        if x == nil or y == nil then return nil end
        points[#points + 1] = { x, y }
    end
    if #points < 2 then return nil end
    while #points > limit do
        local best, bestArea = nil, nil
        for index = 2, #points - 1 do
            local a, b, c = points[index - 1], points[index], points[index + 1]
            local area = Geometry.triangleArea(a[1], a[2], b[1], b[2], c[1], c[2])
            if bestArea == nil or area < bestArea then best, bestArea = index, area end
        end
        table.remove(points, best)
    end
    local result = {}
    for index = 1, #points do
        result[#result + 1] = points[index][1]
        result[#result + 1] = points[index][2]
    end
    return result
end

function Geometry.signature(flat, moving)
    if type(flat) ~= "table" then return "" end
    local parts = {}
    for index = 1, math.min(#flat, 2 * Geometry.maxPoints * 4) do
        parts[#parts + 1] = tostring(math.floor((tonumber(flat[index]) or 0) + 0.5))
    end
    return (moving == true and "m" or "p") .. table.concat(parts, ",")
end

function Geometry.bounds(flat)
    local minX, minY, maxX, maxY
    for index = 1, #flat - 1, 2 do
        local x, y = flat[index], flat[index + 1]
        if minX == nil or x < minX then minX = x end
        if maxX == nil or x > maxX then maxX = x end
        if minY == nil or y < minY then minY = y end
        if maxY == nil or y > maxY then maxY = y end
    end
    return minX, minY, maxX, maxY
end

function Geometry.overlap(ax, ay, aw, ah, bx, by, bw, bh)
    return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

function Geometry.better(candidate, current)
    local rank = Geometry.vehicleRank
    return (rank[candidate] or 0) > (rank[current] or 0)
end

return Geometry
