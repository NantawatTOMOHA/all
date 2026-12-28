-- Companion 2-owned bounded discovery of real, fluid-backed sink objects.
-- No Original waterList/cache, spotNear/owner substitution, or natural-water proxies.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local SD = D.SinkDiscovery or {}
D.SinkDiscovery = SD

SD.VERSION = 1
SD.DEFAULT_RADIUS = 5
SD.MAX_RADIUS = 8
SD.MAX_SQUARES = 289
SD.MAX_OBJECTS_PER_SQUARE = 128
SD.MAX_TOTAL_OBJECTS = 4096
SD.MAX_CANDIDATES = 32

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function integer(value, minimum, maximum)
    return finite(value) and value == math.floor(value)
        and value >= minimum and value <= maximum
end

local function call(object, method, ...)
    if object == nil then return false, nil end
    local ok, fn = pcall(function() return object[method] end)
    if not ok or type(fn) ~= "function" then return false, nil end
    return pcall(fn, object, ...)
end

local function fail(reason)
    return nil, reason
end

local function actorPosition(body)
    local ok, x, y, z, square = pcall(function()
        return body:getX(), body:getY(), body:getZ(), body:getCurrentSquare()
    end)
    if not ok or not finite(x) or not finite(y) or not finite(z)
            or square == nil then
        return nil, "Companion 2 position or loaded square is unreadable"
    end
    local sxOK, sx = call(square, "getX")
    local syOK, sy = call(square, "getY")
    local szOK, sz = call(square, "getZ")
    if not sxOK or not syOK or not szOK or not integer(sx, -9007199254740991, 9007199254740991)
            or not integer(sy, -9007199254740991, 9007199254740991)
            or not integer(sz, -1000, 1000) then
        return nil, "Companion 2 current-square coordinates are unreadable"
    end
    if math.floor(x) ~= sx or math.floor(y) ~= sy or math.floor(z) ~= sz then
        return nil, "Companion 2 coordinates do not match its current square"
    end
    return {x=sx, y=sy, z=sz}
end

local function sinkIdentity(object, square, x, y, z)
    local sxOK, sx = call(square, "getX")
    local syOK, sy = call(square, "getY")
    local szOK, sz = call(square, "getZ")
    if not sxOK or not syOK or not szOK or sx ~= x or sy ~= y or sz ~= z then
        return nil, "sink square coordinates changed"
    end
    local squareOK, objectSquare = call(object, "getSquare")
    if not squareOK or objectSquare ~= square then return nil, "sink square identity changed" end
    local indexOK, index = call(object, "getObjectIndex")
    if not indexOK or not integer(index, 0, 2147483647) then
        return nil, "sink object index unavailable"
    end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.makeTargetKey) ~= "function" then
        return nil, "world target-key service unavailable"
    end
    local keyOK, key = pcall(world.makeTargetKey, "sink", x, y, z, index)
    if not keyOK or type(key) ~= "string" then return nil, "sink target key invalid" end
    return key, index
end

local function classifySink(object, square)
    local wash = rawget(_G, "BridgeWash")
    if type(wash) ~= "table" or type(wash.isWaterObject) ~= "function"
            or type(wash.waterRank) ~= "function" or type(wash.waterUnits) ~= "function" then
        return nil, "Original water classification helpers unavailable"
    end
    local waterOK, isWater = pcall(wash.isWaterObject, object)
    local rankOK, rank = pcall(wash.waterRank, object)
    local amountOK, amount = pcall(wash.waterUnits, object)
    if not waterOK or not rankOK or not amountOK then
        return nil, "sink fluid classification threw"
    end
    -- Original rank 3 is the sink/tap/bath/toilet class. Wells, dispensers,
    -- generic fluid objects and natural-water proxies are intentionally excluded.
    if isWater ~= true or rank ~= 3 then return false end
    if type(wash.isFeedingTrough) == "function" then
        local troughOK, trough = pcall(wash.isFeedingTrough, object)
        if not troughOK or type(trough) ~= "boolean" then
            return nil, "sink feeding-trough classification is unreadable"
        end
        if trough then return false end
    end
    if not finite(amount) or amount < 1 then return false end
    local taintOK, tainted = call(object, "isTaintedWater")
    if not taintOK or type(tainted) ~= "boolean" then
        return nil, "sink water quality is unreadable"
    end
    if tainted then return false end
    local squareOK, objectSquare = call(object, "getSquare")
    if not squareOK or objectSquare ~= square then
        return nil, "sink object no longer belongs to scanned square"
    end
    return {waterUnits=amount}
end

-- A tiny active-lease identity registry pins the selected Java object wrapper
-- only for the lifetime of its TaskRuntime reservation. It is not a scan cache,
-- is never copied into job payload/state, and is cleared on completion/cancel.
local boundObjects = {}
SD.MAX_BOUND_OBJECTS = 16
SD.BOUND_OBJECT_TTL_MS = 180000

local function clockMs()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    if not ok or not finite(value) or value < 0 then return nil end
    return value
end

local function pruneBoundObjects(now)
    local count = 0
    for key, entry in pairs(boundObjects) do
        if type(entry) ~= "table" or not finite(entry.expiresAt)
                or entry.expiresAt <= now then
            boundObjects[key] = nil
        else
            count = count + 1
        end
    end
    return count
end

function SD.bindCandidate(candidate, bindingToken)
    if type(candidate) ~= "table" or candidate.object == nil or candidate.square == nil
            or type(candidate.targetKey) ~= "string" or candidate.targetKey == "" or #candidate.targetKey > 256
            or type(bindingToken) ~= "string" or bindingToken == "" or #bindingToken > 128
            or not integer(candidate.x, -1000000, 1000000)
            or not integer(candidate.y, -1000000, 1000000)
            or not integer(candidate.z, -8, 32)
            or not integer(candidate.objectIndex, 0, 2147483647) then
        return false, "invalid candidate for active sink lease binding"
    end
    local now = clockMs()
    if now == nil then return false, "monotonic clock unavailable for sink lease binding" end
    local key, index = sinkIdentity(candidate.object, candidate.square,
        candidate.x, candidate.y, candidate.z)
    if key == nil or key ~= candidate.targetKey or index ~= candidate.objectIndex then
        return false, "candidate identity changed before lease binding"
    end
    local quality, qualityError = classifySink(candidate.object, candidate.square)
    if quality == nil or type(quality) ~= "table" then
        return false, qualityError or "candidate is no longer a clean water sink"
    end
    local count = pruneBoundObjects(now)
    local existing = boundObjects[key]
    if existing ~= nil then
        return false, "sink already has an active Java object lease binding"
    end
    if count >= SD.MAX_BOUND_OBJECTS then
        return false, "active sink lease identity capacity reached"
    end
    local expiresAt = now + SD.BOUND_OBJECT_TTL_MS
    if not finite(expiresAt) or expiresAt <= now then
        return false, "sink lease identity expiry is invalid"
    end
    boundObjects[key] = {
        object=candidate.object, square=candidate.square, targetKey=key,
        bindingToken=bindingToken, objectIndex=index, x=candidate.x, y=candidate.y, z=candidate.z,
        expiresAt=expiresAt,
    }
    return true
end

function SD.release(targetKey, bindingToken)
    if type(targetKey) ~= "string" or targetKey == "" or #targetKey > 256
            or type(bindingToken) ~= "string" or bindingToken == "" or #bindingToken > 128 then
        return false, "invalid sink lease identity or binding token"
    end
    local current = boundObjects[targetKey]
    if current == nil then return true end
    -- An expired task may finish cleanup after a newer task has rebound the
    -- same key. Treat that as an idempotent no-op; never clear the newer token.
    if current.bindingToken ~= bindingToken then return true end
    boundObjects[targetKey] = nil
    return true
end

-- Re-resolve a candidate from primitive identity on every lifecycle boundary.
-- The caller never needs to persist Java userdata in TaskRuntime payload/state.
function SD.resolveExact(body, x, y, z, objectIndex, targetKey, bindingToken)
    if body == nil or not integer(x, -1000000, 1000000)
            or not integer(y, -1000000, 1000000) or not integer(z, -8, 32)
            or not integer(objectIndex, 0, 2147483647)
            or type(targetKey) ~= "string" or targetKey == "" or #targetKey > 256
            or type(bindingToken) ~= "string" or bindingToken == "" or #bindingToken > 128 then
        return fail("invalid exact sink identity")
    end
    local position, positionError = actorPosition(body)
    if position == nil then return fail(positionError) end
    if position.z ~= z then return fail("sink is on a different floor from Companion 2") end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return fail("world cell unavailable") end
    local squareOK, square = call(cell, "getGridSquare", x, y, z)
    if not squareOK or square == nil then return fail("exact sink square is not loaded") end
    local objectsOK, objects = call(square, "getObjects")
    if not objectsOK or objects == nil then return fail("exact sink object list unavailable") end
    local sizeOK, size = call(objects, "size")
    if not sizeOK or not integer(size, 0, SD.MAX_OBJECTS_PER_SQUARE) then
        return fail("exact sink object list unreadable or oversized")
    end
    local found = nil
    for index = 0, size - 1 do
        local itemOK, object = call(objects, "get", index)
        if not itemOK then return fail("exact sink object enumeration failed") end
        if object ~= nil then
            local idOK, currentIndex = call(object, "getObjectIndex")
            if not idOK then return fail("world object identity unreadable") end
            if currentIndex == objectIndex then
                if found ~= nil and found ~= object then
                    return fail("exact sink object index is ambiguous")
                end
                found = object
            end
        end
    end
    if found == nil then return fail("exact sink object no longer exists") end
    local bound = boundObjects[targetKey]
    local now = clockMs()
    if type(bound) ~= "table" or now == nil or not finite(bound.expiresAt)
            or bound.expiresAt <= now then
        boundObjects[targetKey] = nil
        return fail("active sink lease object binding is missing or expired")
    end
    if found ~= bound.object or square ~= bound.square
            or bound.targetKey ~= targetKey or bound.bindingToken ~= bindingToken
            or bound.objectIndex ~= objectIndex
            or bound.x ~= x or bound.y ~= y or bound.z ~= z then
        return fail("sink Java object identity changed during active lease")
    end
    local key, currentIndex = sinkIdentity(found, square, x, y, z)
    if key == nil or key ~= targetKey or currentIndex ~= objectIndex then
        return fail("exact sink target identity changed")
    end
    local quality, qualityError = classifySink(found, square)
    if quality == nil then return fail(qualityError) end
    if type(quality) ~= "table" then return fail("sink is no longer clean and usable") end
    return {
        object=found, square=square, targetKey=key, objectIndex=currentIndex,
        x=x, y=y, z=z, waterUnits=quality.waterUnits,
    }, nil
end

-- Resolve a stand square with the exact supplied actor. This intentionally
-- calls the engine finder directly instead of Original BridgeWash.spotNear,
-- whose keepFar branch may substitute BridgeData.owner().
function SD.resolveAdjacent(body, candidate)
    if body == nil or type(candidate) ~= "table" or candidate.object == nil
            or candidate.square == nil or type(candidate.targetKey) ~= "string" then
        return nil, "invalid sink candidate or actor"
    end
    local objectKey, objectIndex = sinkIdentity(candidate.object, candidate.square,
        candidate.x, candidate.y, candidate.z)
    if objectKey == nil or objectKey ~= candidate.targetKey
            or objectIndex ~= candidate.objectIndex then
        return nil, "sink identity changed before adjacent resolution"
    end
    local quality, qualityError = classifySink(candidate.object, candidate.square)
    if quality == nil then return nil, qualityError end
    if type(quality) ~= "table" then return nil, "sink is no longer usable" end

    local finder = rawget(_G, "AdjacentFreeTileFinder")
    local finderReadOK, findFunction = pcall(function() return finder.Find end)
    if not finderReadOK or type(findFunction) ~= "function" then
        return nil, "B42.23 adjacent free tile finder unavailable"
    end
    -- The exact Companion 2 body is passed as the finder actor. Never substitute
    -- BridgeData.owner() or call the Original spotNear wrapper. Do not require
    -- the Java class proxy itself to have Lua type "table".
    local findOK, standSquare = pcall(findFunction, candidate.square, body)
    if not findOK then return nil, "adjacent tile finder failed" end
    if standSquare == nil then return nil, "no adjacent free square" end

    local sinkXOK, sinkX = call(candidate.square, "getX")
    local sinkYOK, sinkY = call(candidate.square, "getY")
    local sinkZOK, sinkZ = call(candidate.square, "getZ")
    local standXOK, standX = call(standSquare, "getX")
    local standYOK, standY = call(standSquare, "getY")
    local standZOK, standZ = call(standSquare, "getZ")
    if not sinkXOK or not sinkYOK or not sinkZOK or not standXOK
            or not standYOK or not standZOK or not integer(sinkX, -9007199254740991, 9007199254740991)
            or not integer(sinkY, -9007199254740991, 9007199254740991)
            or not integer(sinkZ, -1000, 1000) or not integer(standX, -9007199254740991, 9007199254740991)
            or not integer(standY, -9007199254740991, 9007199254740991)
            or not integer(standZ, -1000, 1000) then
        return nil, "adjacent square coordinates are unreadable"
    end
    if standZ ~= sinkZ or (standX == sinkX and standY == sinkY)
            or math.abs(standX - sinkX) > 1 or math.abs(standY - sinkY) > 1 then
        return nil, "finder returned a non-adjacent or different-floor square"
    end
    -- Revalidate the same object once more after the engine finder call.
    local finalKey, finalIndex = sinkIdentity(candidate.object, candidate.square,
        candidate.x, candidate.y, candidate.z)
    if finalKey ~= candidate.targetKey or finalIndex ~= candidate.objectIndex then
        return nil, "sink moved during adjacent resolution"
    end
    return {x=standX + 0.5, y=standY + 0.5, z=standZ, square=standSquare,
        targetKey=candidate.targetKey, object=candidate.object}
end

-- Returns nil on any incomplete/overflowing scan. A partial candidate list is
-- never returned as if it were complete, preventing a missed nearer sink from
-- being silently treated as the best target.
function SD.discover(body, options)
    if body == nil then return fail("Companion 2 body unavailable") end
    if options ~= nil and type(options) ~= "table" then
        return fail("sink discovery options must be a table")
    end
    local radius = options ~= nil and options.radius or SD.DEFAULT_RADIUS
    if not integer(radius, 1, SD.MAX_RADIUS) then
        return fail("sink scan radius outside safe bounds")
    end
    local position, positionError = actorPosition(body)
    if position == nil then return fail(positionError) end
    local width = radius * 2 + 1
    local squareBudget = width * width
    if squareBudget > SD.MAX_SQUARES then return fail("sink square budget exceeded") end
    local getCellOK, cell = pcall(getCell)
    if not getCellOK or cell == nil then return fail("world cell unavailable") end
    local candidates, scannedSquares, scannedObjects = {}, 0, 0

    for x = position.x - radius, position.x + radius do
        for y = position.y - radius, position.y + radius do
            scannedSquares = scannedSquares + 1
            if scannedSquares > SD.MAX_SQUARES then return fail("sink square scan overflow") end
            local squareOK, square = call(cell, "getGridSquare", x, y, position.z)
            if not squareOK then return fail("grid-square lookup failed") end
            if square ~= nil then
                local objectsOK, objects = call(square, "getObjects")
                if not objectsOK or objects == nil then return fail("square object list unavailable") end
                local sizeOK, size = call(objects, "size")
                if not sizeOK or not integer(size, 0, SD.MAX_OBJECTS_PER_SQUARE) then
                    return fail("square object list unreadable or exceeds per-square cap")
                end
                if scannedObjects + size > SD.MAX_TOTAL_OBJECTS then
                    return fail("total sink object scan cap exceeded")
                end
                for index = 0, size - 1 do
                    local objectOK, object = call(objects, "get", index)
                    if not objectOK then return fail("square object enumeration failed") end
                    scannedObjects = scannedObjects + 1
                    if object ~= nil then
                        local classified, detail = classifySink(object, square)
                        if classified == nil then return fail(detail) end
                        if type(classified) == "table" then
                            local key, objectIndex = sinkIdentity(object, square, x, y, position.z)
                            if key == nil then return fail(objectIndex) end
                            local dx, dy = (x + 0.5) - (position.x + 0.5),
                                (y + 0.5) - (position.y + 0.5)
                            candidates[#candidates + 1] = {
                                object=object, square=square, targetKey=key,
                                objectIndex=objectIndex, x=x, y=y, z=position.z,
                                waterUnits=classified.waterUnits,
                                distanceSquared=dx * dx + dy * dy,
                            }
                            if #candidates > SD.MAX_CANDIDATES then
                                return fail("sink candidate cap exceeded")
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(candidates, function(a, b)
        if a.distanceSquared ~= b.distanceSquared then
            return a.distanceSquared < b.distanceSquared
        end
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a.objectIndex < b.objectIndex
    end)
    return {candidates=candidates, scannedSquares=scannedSquares,
        scannedObjects=scannedObjects, actorX=position.x, actorY=position.y,
        actorZ=position.z, radius=radius}, nil
end

