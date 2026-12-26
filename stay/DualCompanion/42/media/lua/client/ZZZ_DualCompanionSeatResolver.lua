-- Stay With Me - Dual Companion: actor-scoped seat discovery and revalidation (B42.23)
-- This module discovers real chair/furniture targets and reserves them for slot 2.
-- It does not move actors, alter collision, set animation variables, or call BridgeTask.
DualCompanion = DualCompanion or {}
local D = DualCompanion
local SR = D.SeatResolver or {}
D.SeatResolver = SR
SR.VERSION = 1
SR.DEFAULT_RADIUS = 8
SR.MAX_RADIUS = 12
SR.MAX_CANDIDATES = 128

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function integer(value)
    return finite(value) and value == math.floor(value)
        and math.abs(value) <= 9007199254740991
end

local function call(object, method, ...)
    if object == nil then return false, nil end
    local fn = object[method]
    if type(fn) ~= "function" then return false, nil end
    return pcall(fn, object, ...)
end

local function actor(slot)
    if slot ~= 2 then return nil, nil, nil, "only addon-owned slot 2 can resolve seats" end
    local registry = D.Registry
    if type(registry) ~= "table" or type(registry.resolve) ~= "function"
            or type(registry.getContext) ~= "function" then
        return nil, nil, nil, "actor registry unavailable"
    end
    local ok, record, status = pcall(registry.resolve, slot)
    if not ok or type(record) ~= "table" or status ~= "loaded" or record.body == nil then
        return nil, nil, nil, "secondary actor is not loaded"
    end
    local contextOK, context, generation = pcall(
        registry.getContext, slot, record.persistentId, record.generation)
    if not contextOK or type(context) ~= "table" or generation ~= record.generation
            or type(context.pose) ~= "table" then
        return nil, nil, nil, "secondary actor context is unavailable"
    end
    return record, context, record.body, nil
end

local function spriteInfo(object)
    local ok, sprite = call(object, "getSprite")
    if not ok or sprite == nil then return nil, nil end
    local nameOK, name = call(sprite, "getName")
    if not nameOK or type(name) ~= "string" or name == "" or #name > 128 then
        return nil, nil
    end
    local propsOK, props = call(object, "getProperties")
    if not propsOK or props == nil then return nil, nil end
    return sprite, name, props
end

local function isRealBed(object, spriteName, props)
    local bedFlag = rawget(_G, "IsoFlagType")
    local bedType = type(bedFlag) == "table" and bedFlag.bed or nil
    if bedType == nil then return false end
    local ok, hasBed = call(props, "has", bedType)
    if not ok or hasBed ~= true then return false end
    local customOK, customName = call(props, "get", "CustomName")
    if customOK and (customName == "Picknic Table" or customName == "Picnic Table") then
        return false
    end
    if string.find(spriteName, "seating", 1, true)
            or string.find(spriteName, "fixtures_bathroom", 1, true) then
        return false
    end
    local gridOK, grid = call(spriteInfo(object), "getSpriteGrid")
    if gridOK and grid ~= nil then return true end
    return false
end

local function isSeat(object)
    local sprite, spriteName, props = spriteInfo(object)
    if sprite == nil then return false end
    if string.find(spriteName, "fixtures_bathroom", 1, true) == 1 then return false end
    if isRealBed(object, spriteName, props) then return false end
    local manager = rawget(_G, "SeatingManager")
    if type(manager) ~= "table" or type(manager.getInstance) ~= "function" then return false end
    local ok, instance = pcall(manager.getInstance)
    if not ok or instance == nil then return false end
    local countOK, count = call(instance, "getTilePositionCount", object)
    return countOK and finite(count) and count > 0
end

local function squareAt(cell, x, y, z)
    local ok, square = call(cell, "getGridSquare", x, y, z)
    if ok then return square end
    return nil
end

local function walkable(walkSquare, seatSquare)
    if walkSquare == nil or seatSquare == nil or walkSquare == seatSquare then return false end
    local ok, free = call(walkSquare, "isFree", false)
    if not ok or free ~= true then return false end
    local floorOK, floor = call(walkSquare, "isSolidFloor")
    if not floorOK or floor ~= true then return false end
    local stairsOK, stairs = call(walkSquare, "HasStairs")
    if stairsOK and stairs == true then return false end
    local xOK, wx = call(walkSquare, "getX")
    local yOK, wy = call(walkSquare, "getY")
    local sxOK, sx = call(seatSquare, "getX")
    local syOK, sy = call(seatSquare, "getY")
    if not xOK or not yOK or not sxOK or not syOK
            or math.abs(wx - sx) + math.abs(wy - sy) ~= 1 then return false end
    for _, method in ipairs({"isWallTo", "getDoorTo", "getWindowTo"}) do
        local aOK, a = call(seatSquare, method, walkSquare)
        local bOK, b = call(walkSquare, method, seatSquare)
        if method == "isWallTo" then
            if (aOK and a == true) or (bOK and b == true) then return false end
        else
            if (aOK and a ~= nil) or (bOK and b ~= nil) then return false end
        end
    end
    local hopA, a = call(walkSquare, "isHoppableTo", seatSquare)
    local hopB, b = call(seatSquare, "isHoppableTo", walkSquare)
    if (hopA and a == true) or (hopB and b == true) then return false end
    return true
end

local function walkSquareFor(cell, seatSquare, px, py)
    if not finite(px) or not finite(py) then return nil end
    local sxOK, sx = call(seatSquare, "getX")
    local syOK, sy = call(seatSquare, "getY")
    local szOK, sz = call(seatSquare, "getZ")
    if not sxOK or not syOK or not szOK then return nil end
    local fx, fy = math.floor(px), math.floor(py)
    if fx ~= sx or fy ~= sy then return squareAt(cell, fx, fy, sz) end
    local lx, ly = px - sx - 0.5, py - sy - 0.5
    if math.abs(lx) >= math.abs(ly) then
        return squareAt(cell, sx + (lx >= 0 and 1 or -1), sy, sz)
    end
    return squareAt(cell, sx, sy + (ly >= 0 and 1 or -1), sz)
end

local function occupied(object, body)
    local ok, result = call(object, "isFurnitureOccupied", body)
    if ok and result == true then return true end
    local sqOK, square = call(object, "getSquare")
    if not sqOK or square == nil then return true end
    local moversOK, movers = call(square, "getMovingObjects")
    if not moversOK or movers == nil then return false end
    local sizeOK, size = call(movers, "size")
    if not sizeOK or not integer(size) or size < 0 or size > 4096 then return true end
    for i = 0, size - 1 do
        local itemOK, item = call(movers, "get", i)
        if itemOK and item ~= nil and item ~= body then
            local instance = rawget(_G, "instanceof")
            if type(instance) == "function" then
                local instanceOK, isCharacter = pcall(instance, item, "IsoGameCharacter")
                if instanceOK and isCharacter then
                    local deadOK, dead = call(item, "isDead")
                    if not deadOK or dead ~= true then return true end
                end
            else
                -- Without the engine type predicate, do not guess that a moving
                -- object is harmless or a character. A positive occupancy API
                -- result above remains authoritative; otherwise continue.
            end
        end
    end
    return false
end

local function objectIdentity(square, object, objectIndex, spriteName)
    local xOK, x = call(square, "getX")
    local yOK, y = call(square, "getY")
    local zOK, z = call(square, "getZ")
    if not xOK or not yOK or not zOK or not integer(x) or not integer(y) or not integer(z) then
        return nil
    end
    return "seat@" .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(z)
        .. ":" .. spriteName .. ":" .. tostring(objectIndex), x, y, z
end

local function adjacentPlan(body, object, seatSquare, cell)
    local managerType = rawget(_G, "SeatingManager")
    local vectorType = rawget(_G, "Vector3f")
    if type(managerType) ~= "table" or type(managerType.getInstance) ~= "function"
            or type(vectorType) ~= "table" or type(vectorType.new) ~= "function" then
        return nil
    end
    local managerOK, manager = pcall(managerType.getInstance)
    if not managerOK or manager == nil then return nil end
    local bodyXOK, bodyX = call(body, "getX")
    local bodyYOK, bodyY = call(body, "getY")
    if not bodyXOK or not bodyYOK or not finite(bodyX) or not finite(bodyY) then return nil end
    local best, bestDistance
    local directions = {"N", "S", "W", "E"}
    local sides = {"Front", "Left", "Right"}
    for _, direction in ipairs(directions) do
        for _, side in ipairs(sides) do
            local posOK, pos = pcall(vectorType.new)
            if posOK and pos ~= nil then
                local validOK, valid = call(manager, "getAdjacentPosition", body, object,
                    direction, side, "idle", "SitOnFurniture" .. side .. "_NA", pos)
                if validOK and valid == true then
                    local xOK, px = call(pos, "x")
                    local yOK, py = call(pos, "y")
                    if xOK and yOK and finite(px) and finite(py) then
                        local stand = walkSquareFor(cell, seatSquare, px, py)
                        if walkable(stand, seatSquare) then
                            local sxOK, sx = call(stand, "getX")
                            local syOK, sy = call(stand, "getY")
                            if sxOK and syOK then
                                local dx, dy = bodyX - (sx + 0.5), bodyY - (sy + 0.5)
                                local distance = dx * dx + dy * dy
                                if bestDistance == nil or distance < bestDistance then
                                    bestDistance = distance
                                    best = {
                                        standX = sx + 0.5, standY = sy + 0.5,
                                        standSquareX = sx, standSquareY = sy,
                                        dir = direction, side = side,
                                        seatX = px, seatY = py, distanceSquared = distance,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function enumerateAt(cell, body, square, objectIndex, object)
    if object == nil or not isSeat(object) then return nil end
    local sprite, spriteName = spriteInfo(object)
    if sprite == nil then return nil end
    local identity, x, y, z = objectIdentity(square, object, objectIndex, spriteName)
    if identity == nil then return nil end
    if occupied(object, body) then return nil end
    local plan = adjacentPlan(body, object, square, cell)
    if plan == nil then return nil end
    plan.objectId, plan.x, plan.y, plan.z = identity, x, y, z
    plan.spriteName = spriteName
    plan.object = object
    return plan
end

function SR.findNearest(slot, radius)
    local record, _, body, actorError = actor(slot)
    if record == nil then return nil, actorError end
    radius = radius == nil and SR.DEFAULT_RADIUS or radius
    if not integer(radius) or radius < 1 or radius > SR.MAX_RADIUS then
        return nil, "seat search radius outside safe bounds"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return nil, "world cell unavailable" end
    local squareOK, current = call(body, "getCurrentSquare")
    if not squareOK or current == nil then return nil, "secondary actor has no loaded square" end
    local xOK, cx = call(current, "getX")
    local yOK, cy = call(current, "getY")
    local zOK, cz = call(current, "getZ")
    if not xOK or not yOK or not zOK or not integer(cx) or not integer(cy) or not integer(cz) then
        return nil, "secondary actor square is unreadable"
    end
    local candidates, visited = {}, 0
    for dx = -radius, radius do
        for dy = -radius, radius do
            if dx * dx + dy * dy <= radius * radius then
                local square = squareAt(cell, cx + dx, cy + dy, cz)
                if square ~= nil then
                    local objectsOK, objects = call(square, "getObjects")
                    if objectsOK and objects ~= nil then
                        local sizeOK, size = call(objects, "size")
                        if sizeOK and integer(size) and size >= 0 and size <= 4096 then
                            for index = 0, size - 1 do
                                visited = visited + 1
                                if visited > 20000 then return nil, "seat scan object budget exceeded" end
                                local objectOK, object = call(objects, "get", index)
                                if objectOK and object ~= nil then
                                    local candidate = enumerateAt(cell, body, square, index, object)
                                    if candidate ~= nil then
                                        candidates[#candidates + 1] = candidate
                                        if #candidates >= SR.MAX_CANDIDATES then break end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.distanceSquared == b.distanceSquared then
            return a.objectId < b.objectId
        end
        return a.distanceSquared < b.distanceSquared
    end)
    return candidates[1], nil, #candidates
end

local function findExactObject(cell, snapshot)
    local square = squareAt(cell, snapshot.x, snapshot.y, snapshot.z)
    if square == nil then return nil, "seat square is no longer loaded" end
    local objectsOK, objects = call(square, "getObjects")
    if not objectsOK or objects == nil then return nil, "seat object list unavailable" end
    local sizeOK, size = call(objects, "size")
    if not sizeOK or not integer(size) or size < 0 or size > 4096 then
        return nil, "seat object list is corrupt"
    end
    for index = 0, size - 1 do
        local objectOK, object = call(objects, "get", index)
        if objectOK and object ~= nil then
            local _, spriteName = spriteInfo(object)
            if spriteName ~= nil then
                local identity = objectIdentity(square, object, index, spriteName)
                if identity == snapshot.objectId then return object, square end
            end
        end
    end
    return nil, "reserved seat object identity changed"
end

function SR.reserveNearest(slot, radius)
    local record, _, body, actorError = actor(slot)
    if record == nil then return false, actorError end
    local candidate, reason = SR.findNearest(slot, radius)
    if candidate == nil then return false, reason or "no safe unoccupied seat found" end
    local controller = D.PoseController
    if type(controller) ~= "table" or type(controller.reserve) ~= "function" then
        return false, "pose reservation controller unavailable"
    end
    local ok, tokenOrError = controller.reserve(
        slot, record.persistentId, record.generation, "seat",
        candidate.x, candidate.y, candidate.z, candidate.objectId)
    if ok ~= true then return false, tokenOrError end
    candidate.actionToken = tokenOrError
    candidate.persistentId = record.persistentId
    candidate.generation = record.generation
    return true, candidate
end

function SR.validate(slot, persistentId, generation, actionToken)
    local controller = D.PoseController
    if type(controller) ~= "table" or type(controller.validate) ~= "function" then
        return false, "pose reservation controller unavailable"
    end
    local valid, snapshot = controller.validate(slot, persistentId, generation, actionToken)
    if not valid then return false, snapshot end
    if snapshot.kind ~= "seat" then return false, "reservation is not a seat" end
    local record, _, body, actorError = actor(slot)
    if record == nil or tostring(record.persistentId) ~= tostring(persistentId)
            or record.generation ~= generation then
        return false, actorError or "actor identity changed"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return false, "world cell unavailable" end
    local object, square = findExactObject(cell, snapshot)
    if object == nil or not isSeat(object) or occupied(object, body) then
        return false, "reserved seat is missing, invalid, or occupied"
    end
    local plan = adjacentPlan(body, object, square, cell)
    if plan == nil then return false, "seat no longer has a safe adjacent stand square" end
    return true, { object = object, square = square, snapshot = snapshot, plan = plan }
end

function SR.renew(slot, persistentId, generation, actionToken)
    local valid, detail = SR.validate(slot, persistentId, generation, actionToken)
    if not valid then return false, detail end
    return D.PoseController.renew(slot, persistentId, generation, actionToken)
end

function SR.release(slot, persistentId, generation, actionToken, result)
    return D.PoseController.release(slot, persistentId, generation, actionToken, result)
end

print("[DualCompanion] actor-scoped seat resolver loaded (v" .. tostring(SR.VERSION) .. ")")
