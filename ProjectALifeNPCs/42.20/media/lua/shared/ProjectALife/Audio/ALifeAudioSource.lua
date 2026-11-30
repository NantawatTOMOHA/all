require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.AudioSource ~= nil then return ProjectALife.AudioSource end

local Src = {
    adapters = {},
    settings = {
        distantMin = 40,
        phoneReach = 12,
        phoneNames = { Phone = true },
        baseMargin = 4,
        turnTries = 3,
    },
    metrics = { phoneFound = 0, phoneNone = 0, phoneInBase = 0, pushedOut = 0, baseMoved = 0, baseRefused = 0,
        deviceNoSpot = 0 },
}
ProjectALife.AudioSource = Src

function Src.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audio_real_sources") == true
end

function Src.rects()
    if type(Src.adapters.bases) == "function" then return Src.adapters.bases() or {} end
    local guard = ProjectALife.CarBaseGuard
    if guard ~= nil and type(guard.bases) == "function" then
        local ok, list = pcall(guard.bases)
        if ok and type(list) == "table" then return list end
    end
    local result = {}
    local heat = ProjectALife.BaseHeat
    local source = heat ~= nil and (heat.homes or heat.bases) or nil
    if type(source) == "function" then
        local ok, list = pcall(source)
        if ok and type(list) == "table" then result = list end
    end
    if SafeHouse ~= nil and type(SafeHouse.getSafehouseList) == "function" then
        pcall(function()
            local list = SafeHouse.getSafehouseList()
            for index = 0, list:size() - 1 do
                local house = list:get(index)
                local x, y = house:getX(), house:getY()
                result[#result + 1] = { x1 = x, y1 = y, x2 = x + house:getW(), y2 = y + house:getH() }
            end
        end)
    end
    return result
end

function Src.inRects(x, y, rects, margin)
    margin = tonumber(margin) or 0
    for _, base in ipairs(rects or {}) do
        if type(base) == "table" then
            local x1, y1, x2, y2 = tonumber(base.x1), tonumber(base.y1), tonumber(base.x2), tonumber(base.y2)
            if x1 ~= nil and y1 ~= nil and x2 ~= nil and y2 ~= nil
                    and x >= x1 - margin and x <= x2 + margin and y >= y1 - margin and y <= y2 + margin then
                return true
            end
        end
    end
    return false
end

function Src.safehouseAt(x, y, square)
    if type(Src.adapters.safehouseAt) == "function" then return Src.adapters.safehouseAt(x, y, square) == true end
    if square == nil or SafeHouse == nil or type(SafeHouse.isSafeHouse) ~= "function" then return false end
    local ok, house = pcall(SafeHouse.isSafeHouse, square, nil, true)
    return ok and house ~= nil
end

function Src.inBase(x, y, square, rects)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    if Src.inRects(x, y, rects or Src.rects(), Src.settings.baseMargin) then return true end
    return Src.safehouseAt(x, y, square)
end

function Src.propName(object)
    local name
    pcall(function()
        local props = object:getProperties()
        if props ~= nil and type(props.has) == "function" and props:has("CustomName") == true then
            name = props:get("CustomName")
        end
    end)
    return name
end

function Src.isPhoneObject(object)
    if object == nil then return false end
    if type(Src.adapters.isPhone) == "function" then return Src.adapters.isPhone(object) == true end
    return Src.settings.phoneNames[tostring(Src.propName(object) or "")] == true
end

function Src.squareAt(x, y, z)
    if type(Src.adapters.square) == "function" then return Src.adapters.square(x, y, z) end
    local square
    pcall(function() square = getCell():getGridSquare(x, y, z) end)
    return square
end

function Src.squareHasPhone(square)
    local found = false
    pcall(function()
        local objects = square:getObjects()
        if objects == nil then return end
        for index = 0, objects:size() - 1 do
            if Src.isPhoneObject(objects:get(index)) then
                found = true
                return
            end
        end
    end)
    return found
end

function Src.inBuilding(square)
    local inside = false
    pcall(function() inside = square:getBuilding() ~= nil end)
    return inside
end

function Src.phoneNear(px, py, pz, reach)
    px, py, pz = math.floor(tonumber(px) or 0), math.floor(tonumber(py) or 0), math.floor(tonumber(pz) or 0)
    reach = math.floor(tonumber(reach) or Src.settings.phoneReach)
    local rects = Src.rects()
    local best, bestDist, sawBase
    for dz = 0, 1 do
        for _, z in ipairs(dz == 0 and { pz } or { pz - 1, pz + 1 }) do
            if z >= 0 then
                for dx = -reach, reach do
                    for dy = -reach, reach do
                        local d = dx * dx + dy * dy
                        if d <= reach * reach and (bestDist == nil or d < bestDist) then
                            local square = Src.squareAt(px + dx, py + dy, z)
                            if square ~= nil and Src.squareHasPhone(square) and Src.inBuilding(square) then
                                if Src.inBase(px + dx, py + dy, square, rects) then
                                    sawBase = true
                                else
                                    best, bestDist = { x = px + dx, y = py + dy, z = z }, d
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if best ~= nil then
        Src.metrics.phoneFound = Src.metrics.phoneFound + 1
    elseif sawBase then
        Src.metrics.phoneInBase = Src.metrics.phoneInBase + 1
    else
        Src.metrics.phoneNone = Src.metrics.phoneNone + 1
    end
    return best
end

function Src.dayCap(memory, day, cap)
    if type(memory) ~= "table" then return true end
    day = math.floor(tonumber(day) or 0)
    if memory.day ~= day then return true end
    return (tonumber(memory.count) or 0) < (tonumber(cap) or 0)
end

function Src.dayCount(memory, day)
    if type(memory) ~= "table" then return end
    day = math.floor(tonumber(day) or 0)
    if memory.day ~= day then memory.day, memory.count = day, 0 end
    memory.count = (tonumber(memory.count) or 0) + 1
end

function Src.distant(origin, point, allowNil)
    if not Src.on() or type(origin) ~= "table" or type(point) ~= "table" then return point end
    local ox, oy = tonumber(origin.x) or 0, tonumber(origin.y) or 0
    local dx, dy = (tonumber(point.x) or ox) - ox, (tonumber(point.y) or oy) - oy
    local dist = math.sqrt(dx * dx + dy * dy)
    local min = Src.settings.distantMin
    if dist < 0.5 then dx, dy, dist = min, 0, min end
    if dist < min then
        Src.metrics.pushedOut = Src.metrics.pushedOut + 1
        dx, dy, dist = dx / dist * min, dy / dist * min, min
    end
    local rects = Src.rects()
    for turn = 0, Src.settings.turnTries do
        local angle = turn * math.pi / 2
        local c, s = math.cos(angle), math.sin(angle)
        local x, y = math.floor(ox + dx * c - dy * s), math.floor(oy + dx * s + dy * c)
        if not Src.inBase(x, y, nil, rects) then
            if turn > 0 then Src.metrics.baseMoved = Src.metrics.baseMoved + 1 end
            return { x = x, y = y, z = point.z }
        end
    end
    Src.metrics.baseRefused = Src.metrics.baseRefused + 1
    if allowNil then return nil end
    return { x = math.floor(ox + dx * 3), y = math.floor(oy + dy * 3), z = point.z }
end

return Src
