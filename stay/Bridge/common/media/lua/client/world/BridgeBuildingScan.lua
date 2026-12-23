BridgeBuildingScan = BridgeBuildingScan or {}
local S = BridgeBuildingScan

S.enabled = true
S.RADIUS = 30
S.MAX = 8
S.PER_DIR = 3
S.TTL_MS = 120000
S.EMPTY_TTL_MS = 5000
S.DEBUG = false

local function defIsResidential(def) return def:isResidential() end
local function defIsShop(def) return def:isShop() end
local function defGetRooms(def) return def:getRooms() end
local function roomsSize(rooms) return rooms:size() end
local function roomsGet(rooms, i) return rooms:get(i) end
local function roomGetName(room) return room:getName() end
local function roomGetPos(room) return room:getX(), room:getY(), room.level end
local function defGetXY(def) return def:getX(), def:getY() end
local function defGetMinLevel(def) return def:getMinLevel() end
local function cellGridSquare(x, y, z) return getCell():getGridSquare(x, y, z) end
local function defGetRoomsNumber(def) return def:getRoomsNumber() end
local function defIsEntirelyEmptyOutside(def) return def:isEntirelyEmptyOutside() end
local function defGetBounds(def) return def:getX(), def:getY(), def:getX2(), def:getY2() end
local function defGetIDString(def) return def:getIDString() end
local function buildingGetID(b) return b:getID() end
local function defGetLevels(def) return def:getMinLevel(), def:getMaxLevel() end
local function defIsBasement(def) return def:isBasement() end
local function defIsHasBeenVisited(def) return def:isHasBeenVisited() end
local function defIsAllExplored(def) return def:isAllExplored() end
local function defIsAlarmed(def) return def:isAlarmed() end
local function squareGetBuilding(sq) return sq:getBuilding() end
local function buildingHasWater(iso) return iso:hasWater() end
local function buildingIsToxic(iso) return iso:isToxic() end
local function defCellOrigin(def) return def:getX(), def:getY(), def:getMinLevel() end
local function itemPickerKeyName(sq)
    if ItemPickerJava ~= nil and ItemPickerJava.KeyNamer ~= nil
            and type(ItemPickerJava.KeyNamer.getName) == "function" then
        return ItemPickerJava.KeyNamer.getName(sq)
    end
    return nil
end
local function metaGridNow() return getWorld():getMetaGrid() end
local function newArrayList() return ArrayList.new() end
local function metaBuildingsIntersect(meta, x, y, w, h, result)
    return meta:getBuildingsIntersecting(x, y, w, h, result)
end
local function listSize(list) return list:size() end
local function listGet(list, i) return list:get(i) end
local function metaZonesIntersect(meta, x, y, z, w, h)
    return meta:getZonesIntersecting(x, y, z, w, h)
end
local function zoneGetType(zone) return zone:getType() end

S.stats = {
    builds = 0, hits = 0, misses = 0, queries = 0,
    lastMs = 0, maxMs = 0, lastError = nil,
}

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function tickNow()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if Bridge ~= nil and tonumber(Bridge.time) ~= nil then return tonumber(Bridge.time) end
    return 0
end

local function cellNow()
    if type(getCell) ~= "function" then return nil end
    local cell = nil
    pcall(function() cell = getCell() end)
    return cell
end

local function dirName(dx, dy)
    if dx == 0 and dy == 0 then return "here" end
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax > ay * 2 then return dx > 0 and "E" or "W" end
    if ay > ax * 2 then return dy > 0 and "S" or "N" end
    if dx > 0 and dy > 0 then return "SE" end
    if dx > 0 and dy < 0 then return "NE" end
    if dx < 0 and dy > 0 then return "SW" end
    return "NW"
end

local function rectDistance(x, y, x1, y1, x2, y2)
    local dx = 0
    local dy = 0
    if x < x1 then dx = x1 - x
    elseif x > x2 then dx = x - x2 end
    if y < y1 then dy = y1 - y
    elseif y > y2 then dy = y - y2 end
    return math.sqrt(dx * dx + dy * dy)
end

local function rectCenter(x1, y1, x2, y2)
    return (x1 + x2) / 2, (y1 + y2) / 2
end

local function kindOf(def)
    local residential = false
    local shop = false
    local okRes, resValue = pcall(defIsResidential, def)
    if okRes and resValue == true then residential = true end
    local okShop, shopValue = pcall(defIsShop, def)
    if okShop and shopValue == true then shop = true end
    if residential then return "house" end
    if shop then return "store" end
    return "building"
end

local KEY_LABEL = {
    Residential = "house",
    Prison = "prison",
    Police = "police station",
    Army = "military site",
    TrailerPark = "trailer",
    Ranch = "ranch",
    Forest = "forest",
    DeepForest = "deep forest",
    hospitalroom = "hospital",
    Gallery = "gallery",
    motelroom = "motel",
    armyhanger = "army hangar",
    batfactory = "bat factory",
    batteryfactory = "battery factory",
    brewery = "brewery",
    cabinetfactory = "cabinet factory",
    dogfoodfactoryfactory = "dog food factory",
    knifefactory = "knife factory",
    mapfactory = "map factory",
    metalshop = "metal shop",
    potatostorage = "potato storage",
    producestorage = "produce storage",
    radiofactory = "radio factory",
    stripclub = "strip club",
    theatre = "theatre",
    warehouse = "warehouse",
    wirefactory = "wire factory",
    whiskeybottling = "whiskey bottling plant",
    storageunit = "storage unit",
    church = "church",
    armysurplus = "army surplus store",
    artstore = "art store",
    bakery = "bakery",
    baseballstore = "baseball store",
    bar = "bar",
    barbecuestore = "barbecue store",
    barkitchen = "bar",
    barstorage = "bar",
    beergarden = "beer garden",
    bookstore = "bookstore",
    butcher = "butcher",
    cafe = "cafe",
    cafekitchen = "cafe",
    camerastore = "camera store",
    camping = "camping store",
    conveniencestore = "convenience store",
    deepfry_kitchen = "fast food place",
    fishchipskitchen = "fish and chips shop",
    gardenstore = "garden store",
    generalstore = "general store",
    housewarestore = "houseware store",
    kitchenwares = "kitchenware store",
    knifestore = "knife store",
    laboratory = "laboratory",
    leatherclothesstore = "leather clothing store",
    library = "library",
    lingeriestore = "lingerie store",
    liquorstore = "liquor store",
    movierental = "movie rental",
    musicstore = "music store",
    newspaper = "newspaper office",
    optometrist = "optometrist",
    paintershop = "paint shop",
    pizzakitchen = "pizzeria",
    restaurant = "restaurant",
    restaurantkitchen = "restaurant",
    seafoodkitchen = "seafood restaurant",
    shed = "shed",
    shoestore = "shoe store",
    sodatruck = "soda truck",
    walletshop = "wallet shop",
    westernkitchen = "western restaurant",
    aesthetic = "clinic",
    bank = "bank",
    burger = "burger place",
    cafeteria = "cafeteria",
    chinese = "Chinese restaurant",
    clothingstore = "clothing store",
    cornerstore = "corner store",
    departmentstore = "department store",
    donut_ = "donut shop",
    electronicsstore = "electronics store",
    furniturestore = "furniture store",
    gasstore = "gas station",
    giftstore = "gift store",
    grocery = "grocery store",
    gunstore = "gun store",
    gym = "gym",
    icecream = "ice cream shop",
    italian = "Italian restaurant",
    jayschicken_ = "chicken restaurant",
    jewelrystore = "jewelry store",
    mexicankitchen = "Mexican restaurant",
    office = "office",
    pawnshop = "pawn shop",
    post = "post office",
    sewingstore = "sewing store",
    sportstore = "sporting goods store",
    sushi = "sushi restaurant",
    toolstore = "tool store",
    toystore = "toy store",
    zippeestore = "convenience store",
}

local function roomHas(def, needle)
    local rooms = nil
    local okRooms, roomsValue = pcall(defGetRooms, def)
    if okRooms then rooms = roomsValue end
    if rooms == nil then return false end
    local n = 0
    local okSize, sizeValue = pcall(roomsSize, rooms)
    if okSize and sizeValue ~= nil then n = sizeValue end
    for i = 0, n - 1 do
        local room = nil
        local okRoom, roomValue = pcall(roomsGet, rooms, i)
        if okRoom then room = roomValue end
        if room ~= nil then
            local name = nil
            local okName, nameValue = pcall(roomGetName, room)
            if okName then name = nameValue end
            if type(name) == "string" and string.find(string.lower(name), needle, 1, true) ~= nil then
                return true
            end
        end
    end
    return false
end

local function buildingSquare(def)
    local rooms = nil
    local okRooms, roomsValue = pcall(defGetRooms, def)
    if okRooms then rooms = roomsValue end
    if rooms == nil then return nil end
    local n = 0
    local okSize, sizeValue = pcall(roomsSize, rooms)
    if okSize and sizeValue ~= nil then n = sizeValue end
    if n <= 0 then return nil end
    local room = nil
    local okRoom, roomValue = pcall(roomsGet, rooms, 0)
    if okRoom then room = roomValue end
    if room == nil then return nil end
    local rx, ry, rz = nil, nil, nil
    local okPos, px, py, pz = pcall(roomGetPos, room)
    if okPos then rx, ry, rz = px, py, pz end
    local sq = nil
    if rx ~= nil and ry ~= nil then
        local okSq, sqValue = pcall(cellGridSquare, rx, ry, rz or 0)
        if okSq then sq = sqValue end
    end
    if sq == nil then
        local bx, by, bz = nil, nil, nil
        local okOrigin, ox, oy, oz = pcall(defCellOrigin, def)
        if okOrigin then bx, by, bz = ox, oy, oz end
        if bx ~= nil and by ~= nil then
            local okSq, sqValue = pcall(cellGridSquare, bx, by, bz or 0)
            if okSq then sq = sqValue end
        end
    end
    return sq
end

local function countRooms(def, needle, exact)
    local rooms = nil
    local okRooms, roomsValue = pcall(defGetRooms, def)
    if okRooms then rooms = roomsValue end
    if rooms == nil then return 0 end
    local n = 0
    local okSize, sizeValue = pcall(roomsSize, rooms)
    if okSize and sizeValue ~= nil then n = sizeValue end
    local count = 0
    for i = 0, n - 1 do
        local room = nil
        local okRoom, roomValue = pcall(roomsGet, rooms, i)
        if okRoom then room = roomValue end
        if room ~= nil then
            local name = nil
            local okName, nameValue = pcall(roomGetName, room)
            if okName then name = nameValue end
            if type(name) == "string" then
                local low = string.lower(name)
                local hit = false
                if exact then
                    hit = (low == needle)
                else
                    hit = string.find(low, needle, 1, true) ~= nil
                end
                if hit then count = count + 1 end
            end
        end
    end
    return count
end

local function keyLabel(def, sq)
    if sq == nil then sq = buildingSquare(def) end
    if sq == nil then return nil end
    local name = nil
    local okName, nameValue = pcall(itemPickerKeyName, sq)
    if okName then name = nameValue end
    if type(name) == "string" and name ~= "" then
        return KEY_LABEL[name] or string.gsub(name, "_", " ")
    end
    if roomHas(def, "bedroom") then return nil end
    if roomHas(def, "garage") then return "garage" end
    return nil
end

local function recordFromDef(b, def)
    if def == nil then return nil end
    local rooms = 0
    local okRoomsNum, roomsNum = pcall(defGetRoomsNumber, def)
    if okRoomsNum then rooms = tonumber(roomsNum) or 0 end
    if rooms <= 0 then return nil end

    local emptyOutside = false
    local okEmpty, emptyValue = pcall(defIsEntirelyEmptyOutside, def)
    if okEmpty and emptyValue == true then emptyOutside = true end
    if emptyOutside then return nil end

    local x1, y1, x2, y2 = nil, nil, nil, nil
    local okBounds, bx1, by1, bx2, by2 = pcall(defGetBounds, def)
    if okBounds then x1, y1, x2, y2 = bx1, by1, bx2, by2 end
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil end
    if x2 <= x1 or y2 <= y1 then return nil end

    local id = nil
    local okId, idValue = pcall(defGetIDString, def)
    if okId then id = tostring(idValue) end
    if id == nil or id == "" or id == "0" then
        if b ~= nil then
            local n = nil
            local okBldId, bldId = pcall(buildingGetID, b)
            if okBldId then n = bldId end
            if n ~= nil then id = tostring(n) end
        end
    end
    if id == nil or id == "" or id == "0" then return nil end

    local minLevel, maxLevel = nil, nil
    local okLevels, mn, mx = pcall(defGetLevels, def)
    if okLevels then minLevel, maxLevel = mn, mx end
    local floors = 1
    if type(minLevel) == "number" and type(maxLevel) == "number" and maxLevel >= minLevel then
        floors = maxLevel - minLevel + 1
    end

    local basement = false
    local okBasement, basementValue = pcall(defIsBasement, def)
    if okBasement and basementValue == true then basement = true end
    if not basement and type(minLevel) == "number" then basement = minLevel < 0 end

    local visited = false
    local okVisited, visitedValue = pcall(defIsHasBeenVisited, def)
    if okVisited and visitedValue == true then visited = true end
    if not visited then
        local okExplored, exploredValue = pcall(defIsAllExplored, def)
        if okExplored and exploredValue == true then visited = true end
    end

    local alarmed = false
    local okAlarmed, alarmedValue = pcall(defIsAlarmed, def)
    if okAlarmed and alarmedValue == true then alarmed = true end

    local sq = buildingSquare(def)
    local iso = nil
    if sq ~= nil then
        local okIso, isoValue = pcall(squareGetBuilding, sq)
        if okIso then iso = isoValue end
    end
    local water, toxic = nil, nil
    if iso ~= nil then
        local okWater, waterValue = pcall(buildingHasWater, iso)
        if okWater then water = waterValue == true end
        local okToxic, toxicValue = pcall(buildingIsToxic, iso)
        if okToxic then toxic = toxicValue == true end
    end

    return {
        id = "b" .. id,
        kind = kindOf(def),
        label = keyLabel(def, sq),
        x1 = x1, y1 = y1, x2 = x2, y2 = y2,
        w = x2 - x1, h = y2 - y1,
        floors = floors,
        basement = basement,
        rooms = rooms,
        bedrooms = countRooms(def, "bedroom"),
        kitchens = countRooms(def, "kitchen", true),
        visited = visited,
        alarmed = alarmed,
        water = water,
        toxic = toxic,
        def = def,
    }
end

local snap = nil
local memo = {}

local function buildingsNear(x, y, radius)
    local meta = nil
    local okMeta, metaValue = pcall(metaGridNow)
    if okMeta then meta = metaValue end
    if meta == nil then return nil end
    local result = nil
    local okResult, resultValue = pcall(newArrayList)
    if okResult then result = resultValue end
    if result == nil then return nil end
    local r = math.max(1, math.floor(tonumber(radius) or S.RADIUS))
    pcall(metaBuildingsIntersect, meta, x - r, y - r, 2 * r, 2 * r, result)
    local list = {}
    local seen = {}
    local n = 0
    local okSize, sizeValue = pcall(listSize, result)
    if okSize and sizeValue ~= nil then n = sizeValue end
    for i = 0, n - 1 do
        local def = nil
        local okDef, defValue = pcall(listGet, result, i)
        if okDef then def = defValue end
        local rec = recordFromDef(nil, def)
        if rec ~= nil and not seen[rec.id] then
            seen[rec.id] = true
            list[#list + 1] = rec
        end
    end
    return list
end

local function zonesFor(cell, x, y, z, radius)
    local meta = nil
    local okMeta, metaValue = pcall(metaGridNow)
    if okMeta then meta = metaValue end
    if meta == nil then return nil end

    local r = math.max(1, math.floor(tonumber(radius) or S.RADIUS))
    local list = nil
    local okList, listValue = pcall(metaZonesIntersect, meta, x - r, y - r, z, 2 * r, 2 * r)
    if okList then list = listValue end
    if list == nil then return nil end

    local out = {}
    local n = 0
    local okSize, sizeValue = pcall(listSize, list)
    if okSize and sizeValue ~= nil then n = sizeValue end
    for i = 0, n - 1 do
        local zone = nil
        local okZone, zoneValue = pcall(listGet, list, i)
        if okZone then zone = zoneValue end
        if zone ~= nil then
            local t = nil
            local okType, typeValue = pcall(zoneGetType, zone)
            if okType then t = typeValue end
            if t == "BuildingName" then
                out[#out + 1] = zone
            end
        end
    end
    return out
end

function S.near(x, y, z, radius, opts)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return {} end
    z = math.floor(tonumber(z) or 0)
    radius = tonumber(radius) or S.RADIUS
    if radius <= 0 then return {} end
    if not S.enabled then return {} end

    local max = S.MAX
    local perDir = S.PER_DIR
    local skipId = nil
    if type(opts) == "table" then
        if tonumber(opts.max) ~= nil then max = math.floor(tonumber(opts.max)) end
        if tonumber(opts.perDir) ~= nil then perDir = math.floor(tonumber(opts.perDir)) end
        if opts.skipDef ~= nil then
            pcall(function() skipId = tostring(opts.skipDef:getIDString()) end)
            if skipId == "" or skipId == "0" then skipId = nil end
        end
    end

    local key = string.format("%.1f|%.1f|%d|%.1f|%d|%d|%s",
        x, y, z, radius, max, perDir, tostring(skipId or "-"))
    local tick = tickNow()
    local memoRec = memo[key]
    if memoRec ~= nil and memoRec.tick == tick then
        S.stats.hits = S.stats.hits + 1
        return memoRec.out
    end

    local cell = cellNow()
    if cell == nil then return {} end

    local t0 = nowMs()
    local list = buildingsNear(x, y, radius)
    if list == nil then return {} end
    snap = { at = nowMs(), cell = cell, list = list }
    S.stats.builds = S.stats.builds + 1
    S.stats.misses = S.stats.misses + 1
    local ms = nowMs() - t0
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    if S.DEBUG then
        print(string.format("[BuildingScan] query n=%d ms=%.2f", #list, ms))
    end

    local zones = zonesFor(cell, x, y, z, radius)
    if (zones == nil or #zones == 0) and z ~= 0 then
        zones = zonesFor(cell, x, y, 0, radius)
    end

    local names = {}
    local extras = {}
    if zones ~= nil then
        for i = 1, #zones do
            local zone = zones[i]
            local zx1, zy1, zw, zh = nil, nil, nil, nil
            pcall(function()
                zx1, zy1 = zone:getX(), zone:getY()
                zw, zh = zone:getWidth(), zone:getHeight()
            end)
            if zx1 ~= nil and zy1 ~= nil then
                if type(zw) ~= "number" or zw <= 0 then zw = 1 end
                if type(zh) ~= "number" or zh <= 0 then zh = 1 end
                local zx2 = zx1 + zw - 1
                local zy2 = zy1 + zh - 1
                local name = nil
                pcall(function() name = zone:getName() end)
                if type(name) == "string" and name ~= "" then
                    local cx, cy = rectCenter(zx1, zy1, zx2, zy2)
                    local match = nil
                    local matchD = nil
                    for j = 1, #list do
                        local rec = list[j]
                        if cx >= rec.x1 and cx < rec.x2 and cy >= rec.y1 and cy < rec.y2 then
                            local d = rectDistance(cx, cy, rec.x1, rec.y1, rec.x2, rec.y2)
                            if match == nil or d < matchD then
                                match, matchD = rec, d
                            end
                        end
                    end
                    if match ~= nil then
                        names[match.id] = name
                    else
                        extras[#extras + 1] = {
                            id = "z" .. zx1 .. "," .. zy1 .. ":" .. name,
                            name = name,
                            kind = "building",
                            x1 = zx1, y1 = zy1, x2 = zx2, y2 = zy2,
                            w = zw, h = zh,
                            floors = nil,
                            def = nil,
                        }
                    end
                end
            end
        end
    end

    local candidates = {}
    local function addCandidate(rec, name)
        if rec == nil then return end
        if skipId ~= nil and rec.id == "b" .. skipId then return end
        if skipId ~= nil and rec.def == nil
                and x >= rec.x1 and x <= rec.x2 and y >= rec.y1 and y <= rec.y2 then
            return
        end
        local d = rectDistance(x, y, rec.x1, rec.y1, rec.x2, rec.y2)
        if d > radius then return end
        local cx, cy = rectCenter(rec.x1, rec.y1, rec.x2, rec.y2)
        candidates[#candidates + 1] = {
            id = rec.id,
            name = name,
            kind = rec.kind,
            label = rec.label,
            dir = dirName(cx - x, cy - y),
            d = d,
            x1 = rec.x1, y1 = rec.y1, x2 = rec.x2, y2 = rec.y2,
            w = rec.w, h = rec.h,
            floors = rec.floors,
            basement = rec.basement,
            rooms = rec.rooms,
            bedrooms = rec.bedrooms,
            kitchens = rec.kitchens,
            visited = rec.visited,
            alarmed = rec.alarmed,
            water = rec.water,
            toxic = rec.toxic,
            def = rec.def,
        }
    end

    for i = 1, #list do
        local rec = list[i]
        addCandidate(rec, names[rec.id])
    end
    for i = 1, #extras do
        addCandidate(extras[i], extras[i].name)
    end

    table.sort(candidates, function(a, b) return a.d < b.d end)

    local out = {}
    local perDirCount = {}
    for i = 1, #candidates do
        if #out >= max then break end
        local rec = candidates[i]
        local n = perDirCount[rec.dir] or 0
        if n < perDir then
            perDirCount[rec.dir] = n + 1
            out[#out + 1] = rec
        end
    end

    if #memo > 32 then memo = {} end
    memo[key] = { tick = tick, out = out }
    S.stats.queries = S.stats.queries + 1
    return out
end

function S.at(x, y, z)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    z = math.floor(tonumber(z) or 0)
    local meta = nil
    pcall(function() meta = getWorld():getMetaGrid() end)
    if meta == nil then return nil end
    local def = nil
    pcall(function() def = meta:getBuildingAt(math.floor(x), math.floor(y), z) end)
    if def == nil then return nil end
    return S.describe(def)
end

function S.describe(def)
    if def == nil then return nil end
    local x1, y1, x2, y2 = nil, nil, nil, nil
    pcall(function()
        x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
    end)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil end
    local id = nil
    pcall(function() id = tostring(def:getIDString()) end)
    if id == nil or id == "" or id == "0" then return nil end
    local minLevel, maxLevel = nil, nil
    pcall(function() minLevel, maxLevel = def:getMinLevel(), def:getMaxLevel() end)
    local floors = 1
    if type(minLevel) == "number" and type(maxLevel) == "number" and maxLevel >= minLevel then
        floors = maxLevel - minLevel + 1
    end
    return {
        id = "b" .. id,
        kind = kindOf(def),
        x1 = x1, y1 = y1, x2 = x2, y2 = y2,
        w = x2 - x1, h = y2 - y1,
        floors = floors,
        def = def,
    }
end

function S.invalidate(reason)
    snap = nil
    memo = {}
end

function S.statsText()
    local s = S.stats
    return string.format("n=%d builds=%d hits=%d miss=%d q=%d ms=%.2f/%.2f err=%s",
        snap ~= nil and #snap.list or 0, s.builds, s.hits, s.misses, s.queries,
        s.lastMs, s.maxMs, tostring(s.lastError or "none"))
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() S.invalidate("start") end) end)
end
if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() S.invalidate("start") end) end)
end
