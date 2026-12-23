BridgeAreaScan = BridgeAreaScan or {}
local S = BridgeAreaScan

S.enabled = true
S.TTL = 900
S.MAX_ROOMS = 256
S.MAX_WORDS = 14
S.MAX_WORD_LEN = 24

S.WATER_RADIUS = 6
S.MAX_WATER = 1
S.RIVER_SPEED = 0.02
S.VEHICLE_RADIUS = 8
S.MAX_VEHICLES = 3
S.ANIMAL_RADIUS = 10
S.MAX_ANIMALS = 5
S.PLANT_RADIUS = 6
S.PLANT_STRIDE = 2
S.MAX_TREES = 8
S.OBJECT_RADIUS = 8
S.CONTAINER_RADIUS = 4
S.MAX_OBJECTS = 8

S.stats = {
    builds = 0, hits = 0, misses = 0, evictions = 0,
    objectsSeen = 0, wordsKept = 0, lastMs = 0, maxMs = 0,
    areaBuilds = 0, areaHits = 0, lastError = nil,
}

local cache = {}
local cacheCount = 0
local areaCache = {}
local areaCount = 0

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

local function isA(obj, cls)
    if type(instanceof) ~= "function" then return false end
    local ok, v = pcall(instanceof, obj, cls)
    return ok and v == true
end

local function trim(text, maxLen)
    local s = string.gsub(tostring(text), "%s+", " ")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    if #s > maxLen then
        local cut = string.sub(s, 1, maxLen)
        local spaced = string.gsub(cut, "%s+%S*$", "")
        if spaced ~= "" then cut = spaced end
        s = cut
    end
    return s
end

local REJECT = {
    [""] = true, ["IsoObject"] = true,
    ["Moveable Object"] = true, ["none"] = true,
}

local FALLBACK = {
    { "bathtub", "tub" }, { "sofa", "couch" }, { "dresser", "drawers" },
    { "television", "tv" }, { "fridge", "fridge" }, { "stove", "stove" },
}

local function objGetTileName(obj) return obj:getTileName() end
local function objGetObjectName(obj) return obj:getObjectName() end
local function objGetSpriteName(obj) return obj:getSpriteName() end
local function sqGetObjects(sq) return sq:getObjects() end
local function sqGetSpecialObjects(sq) return sq:getSpecialObjects() end
local function cellNow() return getCell() end
local function cellGetVehicles(cell) return cell:getVehicles() end
local function listToArray(list) return list:toArray() end
local function fillFromIterator(list, arr)
    local it = list:iterator()
    while it:hasNext() do arr[#arr + 1] = it:next() end
end
local function vehicleGetCoords(v) return v:getX(), v:getY(), v:getZ() end
local function vehicleCanSee(body, v) return body:CanSee(v) end
local function vehicleGetScriptName(v) return v:getScript():getName() end
local function playerGetVehicle(red) return red:getVehicle() end
local function vehicleIsEngineWorking(v) return v:isEngineWorking() end
local function vehicleGetEngineCondition(v) return v:getEngineCondition() end
local function vehicleFuel(v)
    local tank = v:getPartById("GasTank")
    if tank ~= nil then
        local amt = tonumber(tank:getContainerContentAmount())
        local cap = tonumber(tank:getContainerCapacity())
        if amt ~= nil and cap ~= nil and cap > 0 then return amt / cap end
    end
    return nil
end
local function gridSquareAt(cell, x, y, z) return cell:getGridSquare(x, y, z) end
local function treeGetObjectIndex(tree) return tree:getObjectIndex() end
local function treeGetSize(tree) return tree:getSize() end
local function validSquareTree(sq)
    local t = sq:getTree()
    if t ~= nil and t:getObjectIndex() >= 0 then return t end
    return nil
end
local function plantSquareBush(sq) return BridgePlants.squareBush(sq) end
local function plantSquareGrass(sq) return BridgePlants.squareGrass(sq) end

function S.wordFor(obj)
    if obj == nil then return nil end

    local nm = nil
    local okTile, tileValue = pcall(objGetTileName, obj)
    if okTile then nm = tileValue end
    if type(nm) == "string" and not REJECT[nm] then
        return trim(nm, S.MAX_WORD_LEN)
    end

    nm = nil
    local okName, nameValue = pcall(objGetObjectName, obj)
    if okName then nm = nameValue end
    if type(nm) == "string" and not REJECT[nm] then
        return trim(nm, S.MAX_WORD_LEN)
    end

    nm = nil
    local okSprite, spriteValue = pcall(objGetSpriteName, obj)
    if okSprite then nm = spriteValue end
    if type(nm) == "string" and nm ~= "" then
        local low = string.lower(nm)
        for i = 1, #FALLBACK do
            if string.find(low, FALLBACK[i][1], 1, true) then
                return FALLBACK[i][2]
            end
        end
    end

    return nil
end

local function scanSquare(sq, out, seen)
    local lists = {}
    local okObjects, objectsValue = pcall(sqGetObjects, sq)
    if okObjects then lists[#lists + 1] = objectsValue end
    local okSpecial, specialValue = pcall(sqGetSpecialObjects, sq)
    if okSpecial then lists[#lists + 1] = specialValue end

    for li = 1, #lists do
        local list = lists[li]
        if list ~= nil then
            local n = list:size()
            for i = 0, n - 1 do
                local o = list:get(i)
                if o ~= nil then
                    S.stats.objectsSeen = S.stats.objectsSeen + 1
                    local isTV = isA(o, "IsoTelevision")
                    local isRadio = (not isTV) and isA(o, "IsoRadio")
                    if isTV or isRadio then
                        local on = false
                        pcall(function()
                            local dd = o:getDeviceData()
                            on = dd ~= nil
                                and dd:getIsTurnedOn() == true
                                and dd:isReceivingSignal() == true
                        end)
                        if on then
                            if isTV then out.tv = true else out.radio = true end
                        end
                    end
                    if #out.words < S.MAX_WORDS then
                        local w = S.wordFor(o)
                        if w ~= nil and not seen[w] then
                            seen[w] = true
                            out.words[#out.words + 1] = w
                            S.stats.wordsKept = S.stats.wordsKept + 1
                        end
                    end
                end
            end
        end
    end
end

local function keyOf(room, z)
    local sq = nil
    pcall(function()
        local squares = room:getSquares()
        if squares ~= nil and squares:size() > 0 then
            sq = squares:get(0)
        end
    end)
    local rid = nil
    if sq ~= nil then
        pcall(function() rid = sq:getRoomIDString() end)
        if rid == nil then pcall(function() rid = tostring(sq:getRoomID()) end) end
    end
    if rid == nil then return nil end
    local bid = nil
    pcall(function() bid = room:getBuilding():getID() end)
    return tostring(bid or "-") .. "|" .. tostring(rid) .. "@" .. tostring(z)
end

function S.describe(room, z)
    if not S.enabled or room == nil then return nil end
    z = math.floor(tonumber(z) or 0)
    local key = keyOf(room, z)
    local now = tickNow()

    if key ~= nil then
        local rec = cache[key]
        if rec ~= nil and now - rec.at <= S.TTL then
            S.stats.hits = S.stats.hits + 1
            return rec
        end
    end

    local t0 = nowMs()
    local out = {
        name = nil, words = {}, tv = false, radio = false,
        exits = nil, area = nil, w = nil, h = nil, at = now,
    }

    pcall(function()
        local def = room:getRoomDef()
        if def ~= nil then
            local n = def:getName()
            if type(n) == "string" and n ~= "" and n ~= "none" then out.name = n end
            local a = def:getArea()
            if type(a) == "number" and a > 0 then out.area = a end
            local w, h = nil, nil
            pcall(function() w, h = def:getW(), def:getH() end)
            if type(w) == "number" and w > 0 then out.w = w end
            if type(h) == "number" and h > 0 then out.h = h end
        end
    end)
    if out.name == nil then
        pcall(function()
            local n = room:getName()
            if type(n) == "string" and n ~= "" and n ~= "none" then out.name = n end
        end)
    end

    pcall(function()
        local e = room.exits
        if e ~= nil then out.exits = e:size() end
    end)

    local seen = {}
    local squares = nil
    pcall(function() squares = room:getSquares() end)
    if squares ~= nil then
        local n = squares:size()
        for i = 0, n - 1 do
            local sq = squares:get(i)
            if sq ~= nil then
                local sz = nil
                pcall(function() sz = sq:getZ() end)
                if sz ~= nil and math.floor(sz) == z then
                    scanSquare(sq, out, seen)
                end
            end
        end
    end

    if key ~= nil then
        if cache[key] == nil then
            cacheCount = cacheCount + 1
            if cacheCount > S.MAX_ROOMS then
                for k in pairs(cache) do cache[k] = nil end
                cacheCount = 1
                S.stats.evictions = S.stats.evictions + 1
            end
        end
        cache[key] = out
    end

    local ms = nowMs() - t0
    S.stats.builds = S.stats.builds + 1
    S.stats.misses = S.stats.misses + 1
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    return out
end

function S.devices(room, z)
    local d = S.describe(room, z)
    if d == nil then return false, false end
    return d.tv == true, d.radio == true
end

function S.roomExitCount(body, skipDoor)
    if body == nil then return -1 end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return -1 end
    local room = nil
    pcall(function() room = sq:getRoom() end)
    if room == nil then return -1 end
    local exits = nil
    pcall(function() exits = room.exits end)
    if exits == nil then return -1 end
    local cell = nil
    pcall(function() cell = getCell() end)
    local n = 0
    pcall(function() n = exits:size() end)
    local count = 0
    for i = 0, n - 1 do
        local e = nil
        pcall(function() e = exits:get(i) end)
        if e ~= nil then
            local same = false
            if skipDoor ~= nil then
                if cell ~= nil then
                    local door = nil
                    pcall(function() door = e:getDoor(cell) end)
                    if door == skipDoor then same = true end
                end
                if not same then
                    local ex, ey, ez = nil, nil, nil
                    pcall(function() ex, ey, ez = e.x, e.y, e.layer end)
                    local dsq, osq = nil, nil
                    pcall(function() dsq = skipDoor:getSquare(); osq = skipDoor:getOppositeSquare() end)
                    if dsq ~= nil and ex == dsq:getX() and ey == dsq:getY() and ez == dsq:getZ() then same = true end
                    if osq ~= nil and ex == osq:getX() and ey == osq:getY() and ez == osq:getZ() then same = true end
                end
            end
            if not same then count = count + 1 end
        end
    end
    return count
end

local function waterKind(o, rank)
    if rank == 2 then return "a well" end
    if rank == 3 then
        local text = ""
        local function add(s)
            if type(s) == "string" and s ~= "" then text = text .. " " .. string.lower(s) end
        end
        pcall(function() add(o:getName()) end)
        pcall(function() add(o:getType()) end)
        pcall(function() add(o:getObjectName()) end)
        pcall(function()
            local spr = o:getSprite()
            if spr ~= nil then add(spr:getName()) end
        end)
        if string.find(text, "bath", 1, true) then return "a bathtub" end
        if string.find(text, "toilet", 1, true) then return "a toilet" end
        if string.find(text, "tap", 1, true) then return "a tap" end
        return "a sink"
    end
    if rank == 1 then
        local sq = nil
        pcall(function() sq = o:getSquare() end)
        if sq == nil then return "water" end
        local speed, shore = 0, false
        pcall(function()
            local w = sq:getWater()
            if w ~= nil then
                speed = tonumber(w:getSpeed()) or 0
                shore = w:isShore() == true
            end
        end)
        if speed > S.RIVER_SPEED then
            return shore and "the riverbank" or "the river"
        end
        return shore and "the water's edge" or "a pond"
    end
    local nm = nil
    pcall(function() nm = o:getName() end)
    if type(nm) == "string" and nm ~= "" and nm ~= "Water" then
        return trim(nm, S.MAX_WORD_LEN)
    end
    return "water"
end

local function waterNear(body, x, y, z, los)
    if BridgeWash == nil or type(BridgeWash.waterList) ~= "function" then return nil end
    local list = nil
    pcall(function() list = BridgeWash.waterList(body, { x = x, y = y }, S.WATER_RADIUS) end)
    if list == nil or #list == 0 then return nil end

    local maxD2 = (S.WATER_RADIUS + 1) * (S.WATER_RADIUS + 1) * 2
    local best, bestD, bestRank = nil, nil, nil
    for i = 1, #list do
        local e = list[i]
        if e ~= nil and e.o ~= nil then
            local d = tonumber(e.d) or 0
            local rank = tonumber(e.rank) or 4
            if d <= maxD2 then
                local visible = true
                if los and body ~= nil then
                    pcall(function() visible = body:CanSee(e.o) == true end)
                end
                if visible and (best == nil or rank < bestRank or (rank == bestRank and d < bestD)) then
                    best, bestD, bestRank = e, d, rank
                end
            elseif BridgeWash.DEBUG or (Bridge ~= nil and Bridge.verbose == true) then
                print(string.format("[Water] REJECT d2=%.1f d=%.1f radius=%d", d, math.sqrt(d), S.WATER_RADIUS))
            end
        end
    end
    if best == nil then return nil end

    if BridgeWash.DEBUG or (Bridge ~= nil and Bridge.verbose == true) then
        local sq = nil
        pcall(function() sq = best.o:getSquare() end)
        print(string.format("[Water] body=%d,%d centre=%d,%d r=%d d2=%.1f d=%.1f rank=%s sq=%s",
            math.floor(body:getX()), math.floor(body:getY()),
            x, y, S.WATER_RADIUS, bestD, math.sqrt(bestD),
            tostring(bestRank),
            sq and (sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()) or "nil"))
    end

    return {
        kind = waterKind(best.o, bestRank),
        d = math.sqrt(bestD),
        rank = bestRank,
    }
end

local function vehiclesNear(x, y, z, red, body, los)
    local out = {}
    local cell = nil
    local okCell, cellValue = pcall(cellNow)
    if okCell then cell = cellValue end
    if cell == nil then return out end
    local list = nil
    local okList, listValue = pcall(cellGetVehicles, cell)
    if okList then list = listValue end
    if list == nil then return out end

    local arr = {}
    local ok, a = pcall(listToArray, list)
    if ok and a ~= nil then
        arr = a
    else
        pcall(fillFromIterator, list, arr)
    end

    local found = {}
    local r2 = S.VEHICLE_RADIUS * S.VEHICLE_RADIUS
    for i = 1, #arr do
        local v = arr[i]
        if v ~= nil then
            local vx, vy, vz = nil, nil, nil
            local okCoords, cx, cy, cz = pcall(vehicleGetCoords, v)
            if okCoords then vx, vy, vz = cx, cy, cz end
            if vx ~= nil and vy ~= nil and math.floor(vz or 0) == z then
                local d2 = (vx - x) ^ 2 + (vy - y) ^ 2
                if d2 <= r2 then
                    local visible = true
                    if los and body ~= nil then
                        local okSee, see = pcall(vehicleCanSee, body, v)
                        if okSee then visible = see == true end
                    end
                    if visible then found[#found + 1] = { v = v, d2 = d2 } end
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.d2 < b.d2 end)

    for i = 1, math.min(S.MAX_VEHICLES, #found) do
        local v = found[i].v
        local name = "a vehicle"
        local okName, nameValue = pcall(vehicleGetScriptName, v)
        if okName then name = nameValue end
        if type(name) ~= "string" or name == "" then name = "a vehicle" end

        local mine = false
        if red ~= nil then
            local okMine, mineValue = pcall(playerGetVehicle, red)
            if okMine then mine = mineValue == v end
        end

        local drivable, fuel, condition = nil, nil, nil
        local okDrivable, drivableValue = pcall(vehicleIsEngineWorking, v)
        if okDrivable then drivable = drivableValue == true end
        local okCondition, conditionValue = pcall(vehicleGetEngineCondition, v)
        if okCondition then condition = tonumber(conditionValue) end
        local okFuel, fuelValue = pcall(vehicleFuel, v)
        if okFuel then fuel = fuelValue end

        out[#out + 1] = {
            name = trim(name, S.MAX_WORD_LEN),
            d = math.sqrt(found[i].d2),
            mine = mine,
            drivable = drivable,
            fuel = fuel,
            condition = condition,
        }
    end
    return out
end

local function treesNear(cell, x, y, z, snap)
    local count, near, maxSize = 0, nil, nil
    if snap ~= nil then
        for i = 1, #snap do
            local rec = snap[i]
            local tree = rec.tree
            if tree ~= nil then
                local idx = -1
                local okIdx, idxValue = pcall(treeGetObjectIndex, tree)
                if okIdx then idx = idxValue end
                if idx >= 0 then
                    count = count + 1
                    local d2 = (rec.x - x) ^ 2 + (rec.y - y) ^ 2
                    if near == nil or d2 < near then near = d2 end
                    local size = nil
                    local okSize, sizeValue = pcall(treeGetSize, tree)
                    if okSize then size = tonumber(sizeValue) end
                    if size ~= nil and (maxSize == nil or size > maxSize) then maxSize = size end
                end
            end
        end
    else
        if cell == nil then return nil end
        local r = S.PLANT_RADIUS
        for dx = -r, r, S.PLANT_STRIDE do
            for dy = -r, r, S.PLANT_STRIDE do
                local sq = nil
                local okSq, sqValue = pcall(gridSquareAt, cell, x + dx, y + dy, z)
                if okSq then sq = sqValue end
                if sq ~= nil then
                    local tree = nil
                    local okTree, treeValue = pcall(validSquareTree, sq)
                    if okTree then tree = treeValue end
                    if tree ~= nil then
                        count = count + 1
                        local d2 = dx * dx + dy * dy
                        if near == nil or d2 < near then near = d2 end
                        local size = nil
                        local okSize, sizeValue = pcall(treeGetSize, tree)
                        if okSize then size = tonumber(sizeValue) end
                        if size ~= nil and (maxSize == nil or size > maxSize) then maxSize = size end
                    end
                end
            end
        end
    end
    if count == 0 then return nil end
    return { count = count, near = near and math.sqrt(near) or nil, size = maxSize }
end

local function plantsNear(cell, x, y, z, snap)
    if BridgePlants == nil then return nil end
    local bush, grass = false, false
    if snap ~= nil then
        if IsoFlagType == nil or type(BridgePlants.objectHasFlag) ~= "function" then return nil end
        for i = 1, #snap do
            local rec = snap[i]
            local lists = { rec.objects, rec.special }
            for li = 1, #lists do
                local list = lists[li]
                if list ~= nil then
                    for j = 1, #list do
                        local o = list[j]
                        if o ~= nil then
                            if not grass and BridgePlants.objectHasFlag(o, IsoFlagType.canBeRemoved) then grass = true end
                            if not bush and BridgePlants.objectHasFlag(o, IsoFlagType.canBeCut) then bush = true end
                        end
                    end
                end
            end
            if bush and grass then break end
        end
    else
        if cell == nil or type(BridgePlants.squareBush) ~= "function" then return nil end
        local r = S.PLANT_RADIUS
        for dx = -r, r, S.PLANT_STRIDE do
            for dy = -r, r, S.PLANT_STRIDE do
                local sq = nil
                local okSq, sqValue = pcall(gridSquareAt, cell, x + dx, y + dy, z)
                if okSq then sq = sqValue end
                if sq ~= nil then
                    if not bush then
                        local okBush, bushValue = pcall(plantSquareBush, sq)
                        if okBush then bush = bushValue == true end
                    end
                    if not grass then
                        local okGrass, grassValue = pcall(plantSquareGrass, sq)
                        if okGrass then grass = grassValue == true end
                    end
                end
                if bush and grass then break end
            end
            if bush and grass then break end
        end
    end
    if not bush and not grass then return nil end
    local kinds = {}
    if bush then kinds[#kinds + 1] = "bushes" end
    if grass then kinds[#kinds + 1] = "tall grass" end
    return kinds
end

local function animalsNear(x, y, z, body, los)
    local out = {}
    if BridgeAnimalScan == nil or type(BridgeAnimalScan.near) ~= "function" then return out end
    local list = nil
    pcall(function()
        list = BridgeAnimalScan.near(x, y, z, S.ANIMAL_RADIUS, { max = S.MAX_ANIMALS })
    end)
    if list == nil then return out end
    for i = 1, #list do
        local e = list[i]
        local visible = true
        if los and body ~= nil and e.a ~= nil then
            pcall(function() visible = body:CanSee(e.a) == true end)
        end
        if visible then
            local name = nil
            pcall(function() name = e.a:getFullName() end)
            if type(name) ~= "string" or name == "" then name = "an animal" end
            out[#out + 1] = { name = trim(name, S.MAX_WORD_LEN), d = tonumber(e.d) or 0 }
        end
    end
    return out
end

local function terrainAt(sq)
    if sq == nil then return nil end
    local water = false
    pcall(function() water = sq:isWaterSquare() == true end)
    if water then return "water" end

    local zone = nil
    pcall(function() zone = sq:getZoneType() end)
    if type(zone) == "string" and string.sub(zone, -6) == "Forest" then return "forest" end

    if BridgeMeet ~= nil and type(BridgeMeet.isStreetSquare) == "function" then
        local street = false
        pcall(function() street = BridgeMeet.isStreetSquare(sq) == true end)
        if street then return "street" end
    end

    if BridgePlants ~= nil and type(BridgePlants.squareGrass) == "function" then
        local grass = false
        pcall(function() grass = BridgePlants.squareGrass(sq) == true end)
        if grass then return "grass" end
    end

    return nil
end

local function poiAt(sq)
    if BridgeCallout == nil or type(BridgeCallout.resolvePlace) ~= "function" then return nil end
    local poi = nil
    pcall(function() poi = BridgeCallout.resolvePlace(sq) end)
    if poi == nil or poi.name == nil then return nil end
    return tostring(poi.name)
end

local function townNear(x, y)
    if BridgeCallout == nil or type(BridgeCallout.nearestCity) ~= "function" then return nil end
    local box, d = nil, nil
    pcall(function() box, d = BridgeCallout.nearestCity(x, y) end)
    if box == nil then return nil end
    return { label = tostring(box.label or box.id or "a town"), d = tonumber(d) or 0 }
end

local function blockKey(sq, z)
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end
    return "o" .. math.floor(x) .. ":" .. math.floor(y) .. "@" .. tostring(z)
end

local function scanOutdoor(body, sq, z, red, room, outside, opts)
    opts = opts or {}
    local x, y = 0, 0
    pcall(function() x, y = sq:getX(), sq:getY() end)
    local cell = nil
    pcall(function() cell = getCell() end)

    local scope = (room ~= nil and not outside) and "room" or "outdoor"
    local radius = scope == "room" and 0 or (tonumber(opts.radius) or S.OBJECT_RADIUS)

    local snap = nil
    if BridgeObjectScan ~= nil and type(BridgeObjectScan.snapshot) == "function" then
        pcall(function() snap = BridgeObjectScan.snapshot(body, sq, z, radius, scope) end)
    end

    local objects = nil
    local containers = nil
    local floor = nil
    if not (opts.skipObjects and opts.skipContainers) and BridgeObjectScan ~= nil and type(BridgeObjectScan.scanNear) == "function" then
        local near = nil
        pcall(function()
            near = BridgeObjectScan.scanNear(body, sq, z, radius, scope, snap, {
                max = opts.maxObjects,
                maxGroups = opts.maxContainers,
                maxItems = opts.maxContainerItems,
                los = opts.los,
                skipObjects = opts.skipObjects,
                skipContainers = opts.skipContainers,
            })
        end)
        if near ~= nil then
            if not opts.skipObjects then objects = near.objects end
            if not opts.skipContainers then containers = near.containers end
            if not opts.skipContainers then floor = near.floor end
        end
    end

    local light = nil
    if BridgeLight ~= nil and type(BridgeLight.at) == "function" then
        local e = nil
        pcall(function() e = BridgeLight.at(body) end)
        if e ~= nil then light = { lvl = e.lvl, dark = e.dark } end
    end

    return {
        water = waterNear(body, x, y, z, opts.los),
        vehicles = vehiclesNear(x, y, z, red, body, opts.los),
        animals = animalsNear(x, y, z, body, opts.los),
        trees = treesNear(cell, x, y, z, snap),
        plants = plantsNear(cell, x, y, z, snap),
        objects = objects,
        containers = containers,
        floor = floor,
        light = light,
        terrain = terrainAt(sq),
        poi = poiAt(sq),
        town = townNear(x, y),
    }
end

function S.area(body, sq, z, red, opts)
    if not S.enabled or sq == nil then return nil end
    z = math.floor(tonumber(z) or 0)
    opts = opts or {}

    local out = { words = {}, tv = false, radio = false, outside = false }
    local room = nil
    pcall(function() room = sq:getRoom() end)
    pcall(function() out.outside = sq:isOutside() == true end)

    if room ~= nil and not out.outside then
        local d = S.describe(room, z)
        if d ~= nil then
            out.name = d.name
            out.area = d.area
            out.w = d.w
            out.h = d.h
            out.words = d.words
            out.tv = d.tv
            out.radio = d.radio
            out.exits = d.exits
        end
    end

    local key = blockKey(sq, z)
    if key ~= nil then
        key = key .. "|" .. (opts.skipObjects and "1" or "0") .. (opts.skipContainers and "1" or "0")
            .. "|" .. (opts.los and "1" or "0")
            .. "|" .. tostring(opts.radius or "") .. "|" .. tostring(opts.maxObjects or "")
            .. "|" .. tostring(opts.maxContainers or "") .. "|" .. tostring(opts.maxContainerItems or "")
    end
    local now = tickNow()
    if key ~= nil then
        local rec = areaCache[key]
        if rec ~= nil and now - rec.at <= S.TTL then
            S.stats.areaHits = S.stats.areaHits + 1
            for k, v in pairs(rec.data) do out[k] = v end
            return out
        end
    end

    local data = scanOutdoor(body, sq, z, red, room, out.outside, opts)
    for k, v in pairs(data) do out[k] = v end

    if key ~= nil then
        if areaCache[key] == nil then
            areaCount = areaCount + 1
            if areaCount > S.MAX_ROOMS then
                for k in pairs(areaCache) do areaCache[k] = nil end
                areaCount = 1
            end
        end
        areaCache[key] = { at = now, data = data }
    end
    S.stats.areaBuilds = S.stats.areaBuilds + 1
    return out
end

function S.invalidate(reason)
    for k in pairs(cache) do cache[k] = nil end
    cacheCount = 0
    for k in pairs(areaCache) do areaCache[k] = nil end
    areaCount = 0
end

function S.statsText()
    local s = S.stats
    return string.format("rooms=%d builds=%d hits=%d miss=%d evict=%d objs=%d words=%d ms=%.2f/%.2f area=%d/%d err=%s",
        cacheCount, s.builds, s.hits, s.misses, s.evictions, s.objectsSeen, s.wordsKept,
        s.lastMs, s.maxMs, s.areaBuilds, s.areaHits, tostring(s.lastError or "none"))
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() S.invalidate("start") end) end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() S.invalidate("start") end) end)
end
