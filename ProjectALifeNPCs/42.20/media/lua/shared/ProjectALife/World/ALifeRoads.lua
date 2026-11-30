ProjectALife = ProjectALife or {}

local Road = {}
ProjectALife.Road = Road

local floor_, sqrt_, abs_, max_ = math.floor, math.sqrt, math.abs, math.max
local lower_, sub_ = string.lower, string.sub

Road.gravelTiles = {
    ["blends_street_01_48"] = true, ["blends_street_01_53"] = true,
    ["blends_street_01_54"] = true, ["blends_street_01_55"] = true,
}

local function startsWith(text, prefix)
    return sub_(text, 1, #prefix) == prefix
end

function Road.surfaceOf(square)
    if square == nil then return nil, nil end
    local ok, name, material = pcall(function()
        local floorObject = square:getFloor()
        if floorObject == nil then return nil, nil end
        local props = floorObject:getProperties()
        local value = nil
        if props ~= nil then value = props:get("FloorMaterial") end
        return floorObject:getSpriteName(), value
    end)
    if not ok then return nil, nil end
    return name, material
end

Road.families = { "street_", "asphalt", "tarmac", "blacktop", "highway", "road_", "roads_", "pavement" }
Road.notRoad = { "blends_natural", "floors_exterior_natural", "vegetation", "grass", "floors_interior",
    "carpet", "railroad", "floors_rugs", "floors_burnt", "tilesandstone", "sidewalk", "floors_exterior_tiles" }
Road.materials = { "road", "asphalt", "highway", "tarmac" }
Road.kinds = {}
Road.kindCount = 0
Road.kindLimit = 512
Road.learned = {}
Road.learnedCount = 0
Road.learnLimit = 64
Road.learnNeeded = 4
Road.seen = {}
Road.refused = {}
Road.refusedKinds = 0
Road.refusedTotal = 0
Road.refusedLimit = 24
Road.logEveryMs = 180000
Road.lastLogMs = 0

function Road.detect()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("roadspawn_detect") == true
end

local function listed(text, words)
    for index = 1, #words do
        if string.find(text, words[index], 1, true) ~= nil then return true end
    end
    return false
end

function Road.isNatural(name)
    return type(name) == "string" and listed(lower_(name), Road.notRoad)
end

function Road.extendedPaved(name, material)
    if type(name) ~= "string" then return false end
    local low = lower_(name)
    local cached = Road.kinds[low]
    if cached ~= nil then return cached end
    local answer = false
    if Road.learned[low] == true then
        answer = true
    elseif not listed(low, Road.notRoad) then
        answer = listed(low, Road.families)
        if not answer and type(material) == "string" then answer = listed(lower_(material), Road.materials) end
    end
    if Road.kindCount < Road.kindLimit then
        Road.kinds[low] = answer
        Road.kindCount = Road.kindCount + 1
    end
    return answer
end

function Road.learnNav(square)
    if square == nil or not Road.detect() or Road.learnedCount >= Road.learnLimit then return false end
    local name, material = Road.surfaceOf(square)
    if type(name) ~= "string" or Road.extendedPaved(name, material) or Road.isNatural(name) then return false end
    if startsWith(name, "blends_street") or startsWith(name, "floors_exterior_street") then return false end
    if type(square.isOutside) == "function" and square:isOutside() ~= true then return false end
    local low = lower_(name)
    local count = (Road.seen[low] or 0) + 1
    Road.seen[low] = count
    if count < Road.learnNeeded then return false end
    Road.learned[low] = true
    Road.kinds[low] = true
    Road.learnedCount = Road.learnedCount + 1
    print("[ALIFE-ROAD] learned road floor " .. name .. " (seen " .. count .. " times inside Nav zones)")
    return true
end

function Road.noteRefused(square)
    local name = Road.surfaceOf(square)
    if type(name) ~= "string" then name = "none" end
    local row = Road.refused
    if row[name] == nil then
        if Road.refusedKinds >= Road.refusedLimit then name = "(other)" end
        if row[name] == nil then
            row[name] = 0
            Road.refusedKinds = Road.refusedKinds + 1
        end
    end
    row[name] = row[name] + 1
    Road.refusedTotal = Road.refusedTotal + 1
end

function Road.flushLog(extra)
    if Road.refusedTotal == 0 then return false end
    local now = type(getTimestampMs) == "function" and tonumber(getTimestampMs()) or 0
    if Road.lastLogMs ~= 0 and now >= Road.lastLogMs and now - Road.lastLogMs < Road.logEveryMs then return false end
    Road.lastLogMs = now
    local names = {}
    for name in pairs(Road.refused) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        if Road.refused[a] ~= Road.refused[b] then return Road.refused[a] > Road.refused[b] end
        return a < b
    end)
    local parts = {}
    for index = 1, math.min(#names, 12) do parts[#parts + 1] = names[index] .. "=" .. Road.refused[names[index]] end
    local learned = {}
    for name in pairs(Road.learned) do learned[#learned + 1] = name end
    table.sort(learned)
    print("[ALIFE-ROAD] detect=" .. (Road.detect() and "on" or "off") .. " refusedSquares=" .. Road.refusedTotal
        .. " floors " .. table.concat(parts, ",") .. " learned=" .. (#learned > 0 and table.concat(learned, ",") or "none")
        .. (extra ~= nil and (" " .. extra) or ""))
    Road.refused, Road.refusedKinds, Road.refusedTotal = {}, 0, 0
    return true
end

function Road.isPavedSurface(square)
    local name, material = Road.surfaceOf(square)
    if type(material) == "string" and startsWith(material, "Road_") then return true end
    if type(name) ~= "string" then return false end
    if startsWith(name, "blends_street") or startsWith(name, "floors_exterior_street") then return true end
    if Road.detect() then return Road.extendedPaved(name, material) end
    return false
end

local function zoneFlags(square)
    local nav, stall = false, false
    pcall(function()
        local zone = square:getZone()
        if zone ~= nil then
            local kind = lower_(tostring(zone:getType() or ""))
            if kind == "nav" then nav = true end
            if kind == "parkingstall" then stall = true end
        end
    end)
    pcall(function()
        local x, y, z = square:getX(), square:getY(), square:getZ()
        if getVehicleZoneAt ~= nil and getVehicleZoneAt(x, y, z) ~= nil then stall = true end
        local zones = getWorld():getMetaGrid():getZonesAt(x, y, z)
        if zones == nil then return end
        for index = 0, zones:size() - 1 do
            local candidate = zones:get(index)
            if candidate ~= nil then
                local kind = lower_(tostring(candidate:getType() or ""))
                if kind == "nav" then nav = true end
                if kind == "parkingstall" then stall = true end
            end
        end
    end)
    return nav, stall
end

function Road.isRoadSquare(square)
    if square == nil then return false end
    if not Road.isPavedSurface(square) then return false end
    local nav, stall = zoneFlags(square)
    if stall and not nav then return false end
    return nav
end

function Road.pavedRun(cell, x, y, z, dx, dy, limit)
    local count = 1
    for sign = -1, 1, 2 do
        for step = 1, limit - 1 do
            if count >= limit then return count end
            local beside = cell:getGridSquare(x + dx * step * sign, y + dy * step * sign, z)
            if beside == nil or not Road.isPavedSurface(beside) then break end
            count = count + 1
        end
    end
    return count
end

function Road.isStreetSquare(square, cell, run)
    if square == nil or cell == nil or not Road.isPavedSurface(square) then return false end
    if type(square.isOutside) == "function" and square:isOutside() ~= true then return false end
    local _, stall = zoneFlags(square)
    if stall then return false end
    run = max_(2, floor_(tonumber(run) or 3))
    local x, y, z = square:getX(), square:getY(), square:getZ()
    return Road.pavedRun(cell, x, y, z, 1, 0, run) >= run and Road.pavedRun(cell, x, y, z, 0, 1, run) >= run
end

function Road.axisAt(square)
    local ax, ay
    pcall(function()
        local zones = getWorld():getMetaGrid():getZonesAt(
            square:getX(), square:getY(), square:getZ())
        if zones == nil then return end
        local bestSpan, bestW, bestH = -1, 0, 0
        for index = 0, zones:size() - 1 do
            local zone = zones:get(index)
            if zone ~= nil and lower_(tostring(zone:getType() or "")) == "nav" then
                local w, h = zone:getWidth(), zone:getHeight()
                local span = max_(w, h)
                if span > bestSpan then bestSpan, bestW, bestH = span, w, h end
            end
        end
        if bestSpan < 0 then return end
        if bestH >= bestW then ax, ay = 0, 1 else ax, ay = 1, 0 end
    end)
    return ax, ay
end

return Road
