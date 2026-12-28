-- Stay With Me - Dual Companion: actor-scoped seat discovery and revalidation (B42.23)
-- This module discovers real chair/furniture targets and reserves them for slot 2.
-- Actor-owned approach and chair Sit/Stand tasks reuse PathFindBehavior2 and verified B42.23 pose APIs; this module never writes actor coordinates or alters collision.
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
    local lookupOK, fn = pcall(function() return object[method] end)
    if not lookupOK or type(fn) ~= "function" then return false, nil end
    return pcall(fn, object, ...)
end

local function methodAvailable(object, method)
    if object == nil then return false end
    local ok, fn = pcall(function() return object[method] end)
    return ok and type(fn) == "function"
end

local function actor(slot)
    local controller = D.PoseController
    if type(controller) ~= "table" or type(controller.resolveActor) ~= "function" then
        return nil, nil, nil, "pose actor resolver unavailable"
    end
    local record, body, reason = controller.resolveActor(slot)
    if record == nil then return nil, nil, nil, reason end
    return record, nil, body, nil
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

local function occupiedSquare(square, body)
    if square == nil then return true end
    local moversOK, movers = call(square, "getMovingObjects")
    if not moversOK or movers == nil then return true end
    local sizeOK, size = call(movers, "size")
    if not sizeOK or not integer(size) or size < 0 or size > 4096 then return true end
    for i = 0, size - 1 do
        local itemOK, item = call(movers, "get", i)
        if not itemOK then return true end
        if item ~= nil and item ~= body then
            local instance = rawget(_G, "instanceof")
            if type(instance) ~= "function" then return true end
            local instanceOK, isCharacter = pcall(instance, item, "IsoGameCharacter")
            if not instanceOK then return true end
            if isCharacter then
                local deadOK, dead = call(item, "isDead")
                if not deadOK or dead ~= true then return true end
            end
        end
    end
    return false
end

local function occupied(object, body)
    if object == nil then return true end
    local lookupOK, occupancyMethod = pcall(function() return object.isFurnitureOccupied end)
    if not lookupOK then return true end
    if type(occupancyMethod) == "function" then
        local occupancyOK, result = pcall(occupancyMethod, object, body)
        -- This engine contract is boolean. nil, strings, numbers, or thrown JNI
        -- wrappers are not evidence that the furniture is free.
        if not occupancyOK or type(result) ~= "boolean" then return true end
        if result then return true end
    end
    local sqOK, square = call(object, "getSquare")
    if not sqOK or square == nil then return true end
    return occupiedSquare(square, body)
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

local function scanNearby(slot, radius, visitor, budgetError)
    local record, _, body, actorError = actor(slot)
    if record == nil then return nil, nil, nil, actorError end
    radius = radius == nil and SR.DEFAULT_RADIUS or radius
    if not integer(radius) or radius < 1 or radius > SR.MAX_RADIUS then
        return nil, nil, nil, "world-object search radius outside safe bounds"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return nil, nil, nil, "world cell unavailable" end
    local squareOK, current = call(body, "getCurrentSquare")
    if not squareOK or current == nil then
        return nil, nil, nil, "secondary actor has no loaded square"
    end
    local xOK, cx = call(current, "getX")
    local yOK, cy = call(current, "getY")
    local zOK, cz = call(current, "getZ")
    if not xOK or not yOK or not zOK or not integer(cx) or not integer(cy) or not integer(cz) then
        return nil, nil, nil, "secondary actor square is unreadable"
    end
    local visited = 0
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
                                if visited > 20000 then
                                    return nil, nil, nil, budgetError or "world-object scan budget exceeded"
                                end
                                local objectOK, object = call(objects, "get", index)
                                if objectOK and object ~= nil then
                                    visitor(cell, body, square, index, object)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return record, body, cell, nil
end

local function sortCandidates(candidates)
    table.sort(candidates, function(a, b)
        if a.distanceSquared == b.distanceSquared then return a.objectId < b.objectId end
        return a.distanceSquared < b.distanceSquared
    end)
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
    local candidates = {}
    local record, body, _, scanError = scanNearby(slot, radius, function(cell, actorBody, square, index, object)
        local candidate = enumerateAt(cell, actorBody, square, index, object)
        if candidate ~= nil then
            candidates[#candidates + 1] = candidate
            if #candidates >= SR.MAX_CANDIDATES then return end
        end
    end, "seat scan object budget exceeded")
    if record == nil then return nil, scanError end
    sortCandidates(candidates)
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
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return false, "world cell unavailable before seat reservation" end
    local exactObject, exactSquare = findExactObject(cell, candidate)
    if exactObject == nil or not isSeat(exactObject) or occupied(exactObject, body)
            or adjacentPlan(body, exactObject, exactSquare, cell) == nil then
        return false, "seat changed or became occupied before reservation"
    end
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


-- Bed discovery is kept beside chair discovery so the same actor, square,
-- occupancy, object-identity and world-lease guards are reused.
local BED_RULES = {
    N = {axis="y",footPos=0,toHead="S",stepX=0,stepY=-1},
    S = {axis="y",footPos=1,toHead="N",stepX=0,stepY=1},
    W = {axis="x",footPos=0,toHead="E",stepX=-1,stepY=0},
    E = {axis="x",footPos=1,toHead="W",stepX=1,stepY=0},
}
local function directionName(value)
    if type(value) == "string" then return BED_RULES[value] and value or nil end
    local ok, name = call(value, "name")
    return ok and type(name) == "string" and BED_RULES[name] and name or nil
end

local function bedInfo(object)
    local sprite, spriteName, props = spriteInfo(object)
    if sprite == nil or not isRealBed(object, spriteName, props) then return nil end
    local sqOK, square = call(object, "getSquare")
    if not sqOK or square == nil then return nil end
    local gridOK, grid = call(sprite, "getSpriteGrid")
    if not gridOK or grid == nil then return nil end
    local widthOK, width = call(grid, "getWidth")
    local heightOK, height = call(grid, "getHeight")
    local posXOK, posX = call(grid, "getSpriteGridPosX", sprite)
    local posYOK, posY = call(grid, "getSpriteGridPosY", sprite)
    if not widthOK or not heightOK or not posXOK or not posYOK
            or not integer(width) or not integer(height) or width < 1 or height < 1
            or not integer(posX) or not integer(posY) then return nil end
    local facingOK, facing = call(props, "get", "Facing")
    local facingName = facingOK and directionName(facing) or nil
    if facingName == nil then
        local managerType = rawget(_G, "SeatingManager")
        if type(managerType) == "table" and type(managerType.getInstance) == "function" then
            local managerOK, manager = pcall(managerType.getInstance)
            if managerOK and manager ~= nil then
                local dirOK, direction = call(manager, "getFacingDirection", object)
                if dirOK then facingName = directionName(direction) end
            end
        end
    end
    -- Bed head/foot identity must never be guessed. A wrong facing can reserve
    -- the wrong tile and route the actor to an invalid side of a multi-tile bed.
    if facingName == nil then return nil end
    local rule = BED_RULES[facingName]
    if rule.axis == "x" and width == 1 and height >= 2 then
        facingName, rule = "S", BED_RULES.S
    elseif rule.axis == "y" and height == 1 and width >= 2 then
        facingName, rule = "E", BED_RULES.E
    end
    local headObject, headSquare = object, square
    local gridPosition = rule.axis == "y" and posY or posX
    if gridPosition == rule.footPos then
        local dirTable = rawget(_G, "IsoDirections")
        local direction = type(dirTable) == "table" and dirTable[rule.toHead] or nil
        if direction == nil then return nil end
        local adjacentOK, adjacent = call(square, "getAdjacentSquare", direction)
        if not adjacentOK or adjacent == nil then return nil end
        local objectsOK, objects = call(adjacent, "getObjects")
        if not objectsOK or objects == nil then return nil end
        local sizeOK, size = call(objects, "size")
        if not sizeOK or not integer(size) or size < 0 or size > 4096 then return nil end
        headObject, headSquare = nil, adjacent
        for i = 0, size - 1 do
            local itemOK, item = call(objects, "get", i)
            if itemOK and item ~= nil then
                local itemSprite, itemName, itemProps = spriteInfo(item)
                local itemGridOK, itemGrid = false, nil
                if itemSprite ~= nil then itemGridOK, itemGrid = call(itemSprite, "getSpriteGrid") end
                if itemSprite ~= nil and itemGridOK and itemGrid == grid
                        and isRealBed(item, itemName, itemProps) then
                    headObject = item
                    break
                end
            end
        end
        if headObject == nil then return nil end
    end
    local headSprite, headSpriteName = spriteInfo(headObject)
    if headSprite == nil or headSpriteName == nil then return nil end
    local sourceXOK, sqX = call(square, "getX")
    local sourceYOK, sqY = call(square, "getY")
    if not sourceXOK or not sourceYOK or not integer(sqX) or not integer(sqY) then return nil end
    local xOK, x = call(headSquare, "getX")
    local yOK, y = call(headSquare, "getY")
    local zOK, z = call(headSquare, "getZ")
    if not xOK or not yOK or not zOK or not integer(x) or not integer(y) or not integer(z) then
        return nil
    end
    return {
        object=headObject, square=headSquare, spriteName=headSpriteName,
        x=x, y=y, z=z, facing=facingName,
        stepX=rule.stepX, stepY=rule.stepY,
        gridX=sqX - posX, gridY=sqY - posY, gridWidth=width, gridHeight=height,
        lieX=x + 0.5, lieY=y + 0.5,
    }
end

local function indexOfObject(square, target)
    local ok, objects = call(square, "getObjects")
    if not ok or objects == nil then return nil end
    local sizeOK, size = call(objects, "size")
    if not sizeOK or not integer(size) or size < 0 or size > 4096 then return nil end
    for i = 0, size - 1 do
        local itemOK, item = call(objects, "get", i)
        if itemOK and item == target then return i end
    end
    return nil
end

local function bedOccupied(info, body, cell)
    if occupied(info.object, body) then return true end
    if not integer(info.gridX) or not integer(info.gridY)
            or not integer(info.gridWidth) or not integer(info.gridHeight)
            or info.gridWidth < 1 or info.gridHeight < 1
            or info.gridWidth * info.gridHeight > 64 then return true end
    -- Check every tile in the bed's sprite grid, not just the head/foot pair.
    -- A partially unloaded multi-tile bed is not considered safely available.
    for dx = 0, info.gridWidth - 1 do
        for dy = 0, info.gridHeight - 1 do
            local square = squareAt(cell, info.gridX + dx, info.gridY + dy, info.z)
            if square == nil or occupiedSquare(square, body) then return true end
        end
    end
    return false
end

local function bedStandPlan(body, info, cell)
    local best, bestDistance
    for _, offset in ipairs({{0,-1},{0,1},{-1,0},{1,0}}) do
        local stand = squareAt(cell, info.x + offset[1], info.y + offset[2], info.z)
        if walkable(stand, info.square) then
            local sxOK, sx = call(stand, "getX")
            local syOK, sy = call(stand, "getY")
            local bxOK, bx = call(body, "getX")
            local byOK, by = call(body, "getY")
            if sxOK and syOK and bxOK and byOK and finite(bx) and finite(by) then
                local dx, dy = bx - (sx + 0.5), by - (sy + 0.5)
                local distance = dx * dx + dy * dy
                if bestDistance == nil or distance < bestDistance then
                    bestDistance = distance
                    best = {standX=sx+0.5,standY=sy+0.5,
                        standSquareX=sx,standSquareY=sy,distanceSquared=distance}
                end
            end
        end
    end
    return best
end

function SR.findNearestBed(slot, radius)
    local candidates, seen = {}, {}
    local record, body, cell, scanError = scanNearby(slot, radius, function(scanCell, actorBody, square, index, object)
        if #candidates >= SR.MAX_CANDIDATES then return end
        local info = bedInfo(object)
        if info ~= nil then
            local key = tostring(info.x) .. ":" .. tostring(info.y) .. ":" .. tostring(info.z)
            if not seen[key] and not bedOccupied(info, actorBody, scanCell) then
                seen[key] = true
                local objectIndex = indexOfObject(info.square, info.object)
                local identity = objectIndex ~= nil
                    and objectIdentity(info.square, info.object, objectIndex, info.spriteName) or nil
                local plan = bedStandPlan(actorBody, info, scanCell)
                if identity ~= nil and plan ~= nil then
                    candidates[#candidates + 1] = {
                        objectId=identity, x=info.x, y=info.y, z=info.z,
                        spriteName=info.spriteName, facing=info.facing,
                        stepX=info.stepX, stepY=info.stepY,
                        lieX=info.lieX, lieY=info.lieY,
                        standX=plan.standX, standY=plan.standY,
                        standSquareX=plan.standSquareX,
                        standSquareY=plan.standSquareY,
                        distanceSquared=plan.distanceSquared,
                        object=info.object,
                    }
                end
            end
        end
    end, "bed scan object budget exceeded")
    if record == nil then return nil, scanError end
    sortCandidates(candidates)
    return candidates[1], nil, #candidates
end

function SR.reserveNearestBed(slot, radius)
    local record, _, body, actorError = actor(slot)
    if record == nil then return false, actorError end
    local candidate, reason = SR.findNearestBed(slot, radius)
    if candidate == nil then return false, reason or "no safe unoccupied bed found" end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return false, "world cell unavailable before bed reservation" end
    local exactObject = findExactObject(cell, candidate)
    local info = exactObject ~= nil and bedInfo(exactObject) or nil
    if info == nil or info.x ~= candidate.x or info.y ~= candidate.y or info.z ~= candidate.z
            or bedOccupied(info, body, cell) or bedStandPlan(body, info, cell) == nil then
        return false, "bed changed or became occupied before reservation"
    end
    local controller = D.PoseController
    if type(controller) ~= "table" or type(controller.reserve) ~= "function" then
        return false, "pose reservation controller unavailable"
    end
    local ok, tokenOrError = controller.reserve(
        slot, record.persistentId, record.generation, "bed",
        candidate.x, candidate.y, candidate.z, candidate.objectId)
    if ok ~= true then return false, tokenOrError end
    candidate.actionToken = tokenOrError
    candidate.persistentId = record.persistentId
    candidate.generation = record.generation
    return true, candidate
end

function SR.validateBed(slot, persistentId, generation, actionToken)
    local valid, snapshot = D.PoseController.validate(slot, persistentId, generation, actionToken)
    if not valid then return false, snapshot end
    if snapshot.kind ~= "bed" then return false, "reservation is not a bed" end
    local record, _, body, actorError = actor(slot)
    if record == nil or tostring(record.persistentId) ~= tostring(persistentId)
            or record.generation ~= generation then
        return false, actorError or "actor identity changed"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return false, "world cell unavailable" end
    local object, square = findExactObject(cell, snapshot)
    if object == nil then return false, "reserved bed object identity changed" end
    local info = bedInfo(object)
    if info == nil or info.x ~= snapshot.x or info.y ~= snapshot.y or info.z ~= snapshot.z
            or bedOccupied(info, body, cell) then
        return false, "reserved bed is missing, invalid, or occupied"
    end
    local plan = bedStandPlan(body, info, cell)
    if plan == nil then return false, "bed no longer has a safe adjacent stand square" end
    return true, {object=info.object,square=info.square,snapshot=snapshot,plan=plan,bed=info}
end

function SR.renewBed(slot, persistentId, generation, actionToken)
    local valid, detail = SR.validateBed(slot, persistentId, generation, actionToken)
    if not valid then return false, detail end
    return D.PoseController.renew(slot, persistentId, generation, actionToken)
end
function SR.releaseBed(slot, persistentId, generation, actionToken, result)
    return D.PoseController.release(slot, persistentId, generation, actionToken, result)
end


local function clearTaskPose(context, job, status)
    local pose = type(context) == "table" and context.pose or nil
    if type(pose) ~= "table" or pose.taskId ~= job.id then return false end
    local closedAt
    if type(getTimestampMs) == "function" then
        local clockOK, value = pcall(getTimestampMs)
        if clockOK and finite(value) and value >= 0 then closedAt = value end
    end
    pose.last = {
        kind=pose.kind, targetKey=pose.targetKey, status=status, closedAt=closedAt,
    }
    pose.phase = "idle"
    pose.kind, pose.targetKey, pose.objectId = nil, nil, nil
    pose.x, pose.y, pose.z = nil, nil, nil
    pose.actionToken, pose.leaseToken, pose.taskId = nil, nil, nil
    pose.standX, pose.standY, pose.startedAt = nil, nil, nil
    pose.seatX, pose.seatY, pose.exitX, pose.exitY = nil, nil, nil, nil
    return true
end

local function validateApproachTarget(kind, body, context, job, allowActive)
    if kind ~= "seat" and kind ~= "bed" then return false, "unsupported pose approach kind" end
    if type(context) ~= "table" or type(context.identity) ~= "table"
            or context.identity.slot ~= 2 or type(context.pose) ~= "table"
            or type(job) ~= "table" or type(job.payload) ~= "table"
            or type(job.id) ~= "string" or type(job.targetKey) ~= "string" then
        return false, "invalid actor-owned pose task context"
    end
    local pose = context.pose
    local activePosePhase = pose.phase == "approaching" or pose.phase == "animating"
        or pose.phase == "sitting"
    if pose.phase ~= "idle" and not (allowActive == true and activePosePhase
            and pose.taskId == job.id and pose.kind == kind) then
        return false, "actor already owns a different pose action"
    end
    if type(context.control) == "table" and context.control.action ~= nil then
        return false, "actor action arbiter is owned by another operation"
    end
    local payload = job.payload
    if not integer(payload.x) or not integer(payload.y) or not integer(payload.z)
            or type(payload.objectId) ~= "string" or payload.objectId == "" then
        return false, "pose task payload has no exact object identity"
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then return false, "world cell unavailable" end
    local object, square = findExactObject(cell, payload)
    local plan
    if kind == "seat" then
        local attachedOK, attached = false, false
        if allowActive == true and object ~= nil then
            attachedOK, attached = call(body, "isSitOnFurnitureObject", object)
        end
        local actorOwnsSeat = allowActive == true and attachedOK and attached == true
        if object == nil or not isSeat(object)
                or (not actorOwnsSeat and occupied(object, body)) then
            return false, "seat target is missing, invalid, or occupied"
        end
        plan = adjacentPlan(body, object, square, cell)
    else
        local info = object ~= nil and bedInfo(object) or nil
        if info == nil or info.x ~= payload.x or info.y ~= payload.y or info.z ~= payload.z
                or bedOccupied(info, body, cell) then
            return false, "bed target is missing, invalid, or occupied"
        end
        plan = bedStandPlan(body, info, cell)
    end
    if plan == nil then return false, kind .. " target has no safe adjacent stand square" end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.makeTargetKey) ~= "function"
            or type(world.isReserved) ~= "function" then
        return false, "world-resource coordinator unavailable"
    end
    local keyOK, expectedKey = pcall(
        world.makeTargetKey, kind, payload.x, payload.y, payload.z, payload.objectId)
    if not keyOK or expectedKey ~= job.targetKey then
        return false, kind .. " task target key does not match its payload"
    end
    local leaseOK, reserved, ownerId, taskId = pcall(world.isReserved, job.targetKey)
    if not leaseOK or reserved ~= true
            or ownerId ~= tostring(context.identity.persistentId) or taskId ~= job.id then
        return false, kind .. " task does not own the exact world lease"
    end
    return true, {object=object,square=square,plan=plan,cell=cell}
end

local function approachTargetHandler(kind)
    return {
        validate = function(body, context, job)
            local valid, reason = validateApproachTarget(kind, body, context, job, false)
            if not valid then return false, reason end
            return true
        end,
        start = function(body, context, job)
            local valid, detail = validateApproachTarget(kind, body, context, job, false)
            if not valid then return false, detail end
            local pose = context.pose
            pose.phase = "approaching"
            pose.kind = kind
            pose.targetKey = job.targetKey
            pose.objectId = job.payload.objectId
            pose.x, pose.y, pose.z = job.payload.x, job.payload.y, job.payload.z
            pose.standX = detail.plan.seatX or detail.plan.standX
            pose.standY = detail.plan.seatY or detail.plan.standY
            pose.taskId = job.id
            pose.actionToken, pose.leaseToken = nil, nil
            local clockOK, startedAt = false, nil
            if type(getTimestampMs) == "function" then
                clockOK, startedAt = pcall(getTimestampMs)
            end
            pose.startedAt = clockOK and finite(startedAt) and startedAt or nil
            job.state.phase = "approaching"
            return "running"
        end,
        update = function(body, context, job)
            local valid, detail = validateApproachTarget(kind, body, context, job, true)
            if not valid then return false, detail end
            local pose = context.pose
            local approachX = detail.plan.seatX or detail.plan.standX
            local approachY = detail.plan.seatY or detail.plan.standY
            pose.standX, pose.standY = approachX, approachY
            local approach = D.approachSecondary
            if type(approach) ~= "function" then
                return false, "actor-owned approach controller unavailable"
            end
            local arrived, status = approach(2, context.identity.persistentId,
                context.identity.generation, approachX, approachY,
                job.payload.z, kind == "seat" and 0.25 or 0.65, job.id)
            if arrived == true then
                clearTaskPose(context, job, "approached")
                job.state.phase = "completed"
                return "completed"
            end
            if arrived == false then
                job.state.phase = "approaching"
                job.state.lastApproachStatus = tostring(status)
                return "running"
            end
            return false, status or (kind .. " approach failed")
        end,
        cancel = function(body, context, job, reason)
            local pose = type(context) == "table" and context.pose or nil
            if type(pose) ~= "table" or pose.taskId ~= job.id then return true end
            local stop = D.stopSecondaryPath
            if type(stop) ~= "function" then return false end
            local stopped = stop(2, context.identity.persistentId, context.identity.generation, job.id)
            if stopped ~= true then
                job.state.phase = "cleanup-pending"
                job.state.cleanupReason = tostring(reason or "cancelled")
                return false
            end
            clearTaskPose(context, job, "cancelled")
            job.state.phase = "cancelled"
            return true
        end,
    }
end

local function poseClock()
    if type(getTimestampMs) ~= "function" then return nil end
    local ok, value = pcall(getTimestampMs)
    return ok and finite(value) and value >= 0 and value or nil
end

local function sitFace(plan)
    local directions = rawget(_G, "IsoDirections")
    if type(directions) ~= "table" then return nil end
    -- Use the exact B42.23 enum constants instead of undocumented Lua-side
    -- rotation helpers. This preserves the upstream RotRight(2)/RotLeft(2)
    -- cardinal mapping for the four SeatingManager approach directions.
    local faces = {
        N = {Front="N", Left="E", Right="W"},
        E = {Front="E", Left="S", Right="N"},
        S = {Front="S", Left="W", Right="E"},
        W = {Front="W", Left="N", Right="S"},
    }
    local byDirection = faces[plan.dir]
    local faceName = type(byDirection) == "table" and byDirection[plan.side] or nil
    local face = type(faceName) == "string" and directions[faceName] or nil
    return face
end

local function beginChairSit(body, detail, context, job)
    local object, plan = detail.object, detail.plan
    local face = sitFace(plan)
    if face == nil then return false, "B42.23 chair facing could not be resolved" end
    job.state.mutationStarted = true
    local ok, reason = call(object, "setSatChair", true)
    if not ok then return false, "chair reservation flag failed: " .. tostring(reason) end
    job.state.objectReserved = true
    ok, reason = call(body, "setSitOnFurnitureObject", object)
    if not ok then return false, "actor chair-object binding failed: " .. tostring(reason) end
    job.state.actorObjectBound = true
    ok, reason = call(body, "setSitOnFurnitureDirection", face)
    if not ok then return false, "actor chair-facing binding failed: " .. tostring(reason) end
    job.state.actorDirectionBound = true
    ok, reason = call(body, "setIsResting", true)
    if not ok then return false, "actor resting flag failed: " .. tostring(reason) end
    job.state.restingSet = true
    ok, reason = call(body, "setBed", object)
    if not ok then return false, "actor bed/seat binding failed: " .. tostring(reason) end
    job.state.bedBound = true
    ok, reason = call(body, "setSittingOnFurniture", true)
    if not ok then return false, "actor sitting flag failed: " .. tostring(reason) end
    job.state.sittingSet = true
    ok, reason = call(body, "setVariable", "SitOnFurnitureDirection", plan.side)
    if not ok then return false, "chair direction animation variable failed: " .. tostring(reason) end
    job.state.directionVariableSet = true
    ok, reason = call(body, "setVariable", "SitOnFurnitureStarted", true)
    if not ok then return false, "chair start animation variable failed: " .. tostring(reason) end
    job.state.startedVariableSet = true
    ok, reason = call(body, "setVariable", "BumpAnimFinished", false)
    if not ok then return false, "chair animation completion reset failed: " .. tostring(reason) end
    ok, reason = call(body, "setBumpType", "")
    if not ok then return false, "chair animation reset failed: " .. tostring(reason) end
    ok, reason = call(body, "setBumpType", "SitChairDown")
    if not ok then return false, "chair sit-down animation could not start: " .. tostring(reason) end
    local pose = context.pose
    pose.phase = "animating"
    pose.seatX, pose.seatY = plan.seatX, plan.seatY
    pose.exitX, pose.exitY = plan.standX, plan.standY
    job.state.phase = "animating"
    job.state.animationStartedAt = poseClock()
    return true
end

local function clearChairActorState(body, object, job)
    local state = job.state
    local ok, reason
    ok, reason = call(body, "setSittingOnFurniture", false)
    if not ok then return false, "sitting flag rollback failed: " .. tostring(reason) end
    local readOK, sitting = call(body, "isSittingOnFurniture")
    if not readOK or sitting ~= false then return false, "sitting flag rollback is unverified" end
    state.sittingSet = false

    ok, reason = call(body, "setSitOnFurnitureObject", nil)
    if not ok then return false, "chair-object rollback failed: " .. tostring(reason) end
    local attachedOK, attached = call(body, "isSitOnFurnitureObject", object)
    if not attachedOK or attached ~= false then return false, "chair-object rollback is unverified" end
    state.actorObjectBound = false

    ok, reason = call(body, "setIsResting", false)
    if not ok then return false, "resting flag rollback failed: " .. tostring(reason) end
    state.restingSet = false

    ok, reason = call(body, "setBed", nil)
    if not ok then return false, "bed/seat binding rollback failed: " .. tostring(reason) end
    local bedOK, bed = call(body, "getBed")
    if not bedOK or bed ~= nil then return false, "bed/seat binding rollback is unverified" end
    state.bedBound = false

    ok, reason = call(body, "clearVariable", "SitOnFurnitureDirection")
    if not ok then return false, "chair direction variable rollback failed: " .. tostring(reason) end
    ok, reason = call(body, "clearVariable", "SitOnFurnitureStarted")
    if not ok then return false, "chair start variable rollback failed: " .. tostring(reason) end
    state.directionVariableSet, state.startedVariableSet = false, false

    local bumpOK, bump = call(body, "getBumpType")
    if not bumpOK then return false, "actor bump animation state is unreadable" end
    if bump == "SitChair" or bump == "SitChairDown" or bump == "SitChairUp" then
        ok, reason = call(body, "setBumpType", "")
        if not ok then return false, "chair animation rollback failed: " .. tostring(reason) end
        bumpOK, bump = call(body, "getBumpType")
        if not bumpOK or bump ~= "" then return false, "chair animation rollback is unverified" end
    end
    ok, reason = call(body, "setVariable", "BumpAnimFinished", true)
    if not ok then return false, "chair animation completion cleanup failed: " .. tostring(reason) end
    local finishedOK, finished = call(body, "getVariableBoolean", "BumpAnimFinished")
    if not finishedOK or finished ~= true then
        return false, "chair animation completion cleanup is unverified"
    end
    state.bodyCleared = true
    return true
end

local function chairPoseHandler()
    return {
        validate = function(body, context, job)
            local valid, detail = validateApproachTarget("seat", body, context, job, false)
            if not valid then return false, detail end
            local actionOK, action = call(body, "getActionStateName")
            local bumpOK, bump = call(body, "getBumpType")
            local sittingOK, sitting = call(body, "isSittingOnFurniture")
            local bedOK, bed = call(body, "getBed")
            local asleepOK, asleep = call(body, "isAsleep")
            local vehicleOK, vehicle = call(body, "getVehicle")
            local deadOK, dead = call(body, "isDead")
            local animationVariableOK, animationFinished =
                call(body, "getVariableBoolean", "BumpAnimFinished")
            if not actionOK or action ~= "idle" or not bumpOK or bump ~= ""
                    or not sittingOK or sitting ~= false or not bedOK or bed ~= nil
                    or not asleepOK or asleep ~= false or not vehicleOK or vehicle ~= nil
                    or not deadOK or dead ~= false then
                return false, "chair sit requires a live, awake, vehicle-free idle actor with no active pose"
            end
            if not animationVariableOK or type(animationFinished) ~= "boolean"
                    or not methodAvailable(detail.object, "setSatChair")
                    or not methodAvailable(body, "setSitOnFurnitureObject")
                    or not methodAvailable(body, "setSitOnFurnitureDirection")
                    or not methodAvailable(body, "setIsResting")
                    or not methodAvailable(body, "setBed")
                    or not methodAvailable(body, "setSittingOnFurniture")
                    or not methodAvailable(body, "setVariable")
                    or not methodAvailable(body, "clearVariable")
                    or not methodAvailable(body, "setBumpType") then
                return false, "B42.23 actor-owned chair animation/rollback API is incomplete"
            end
            if sitFace(detail.plan) == nil then
                return false, "B42.23 chair-facing enum is unavailable"
            end
            return true
        end,
        start = function(body, context, job)
            local valid, detail = validateApproachTarget("seat", body, context, job, false)
            if not valid then return false, detail end
            local pose = context.pose
            pose.phase, pose.kind = "approaching", "seat"
            pose.targetKey, pose.objectId = job.targetKey, job.payload.objectId
            pose.x, pose.y, pose.z = job.payload.x, job.payload.y, job.payload.z
            pose.standX, pose.standY = detail.plan.seatX, detail.plan.seatY
            pose.exitX, pose.exitY = detail.plan.standX, detail.plan.standY
            pose.taskId = job.id
            job.state.phase = "approaching"
            job.state.animationLimitMs = 20000
            return "running"
        end,
        update = function(body, context, job)
            local valid, detail = validateApproachTarget("seat", body, context, job, true)
            if not valid then return false, detail end
            local pose, state = context.pose, job.state
            if state.phase == "approaching" then
                local approach = D.approachSecondary
                if type(approach) ~= "function" then return false, "actor-owned path adapter unavailable" end
                local arrived, status = approach(2, context.identity.persistentId,
                    context.identity.generation, detail.plan.seatX, detail.plan.seatY,
                    job.payload.z, 0.25, job.id)
                if arrived == true then
                    local started, startError = beginChairSit(body, detail, context, job)
                    if not started then return false, startError end
                    return "running"
                end
                if arrived == false then
                    state.lastApproachStatus = tostring(status)
                    return "running"
                end
                return false, status or "chair approach failed"
            elseif state.phase == "animating" then
                local bumpOK, bump = call(body, "getBumpType")
                local actionOK, action = call(body, "getActionStateName")
                local finishedOK, finished = call(body, "getVariableBoolean", "BumpAnimFinished")
                if not bumpOK or not actionOK or not finishedOK or type(finished) ~= "boolean" then
                    return false, "chair animation state is unreadable"
                end
                if action == "bumped" and bump == "SitChairDown" then state.animationSeen = true end
                if state.animationSeen == true and (finished == true or bump ~= "SitChairDown") then
                    local setOK, setError = call(body, "setBumpType", "SitChair")
                    if not setOK then return false, "chair seated animation could not settle: " .. tostring(setError) end
                    pose.phase, state.phase = "sitting", "sitting"
                    state.seatedAt = poseClock()
                    return "running"
                end
                local now = poseClock()
                if now ~= nil and state.animationStartedAt ~= nil
                        and now - state.animationStartedAt > state.animationLimitMs then
                    return false, "chair sit-down animation did not complete before timeout"
                end
                return "running"
            elseif state.phase == "sitting" then
                local attachedOK, attached = call(body, "isSitOnFurnitureObject", detail.object)
                local sittingOK, sitting = call(body, "isSittingOnFurniture")
                local bedOK, bed = call(body, "getBed")
                local bumpOK, bump = call(body, "getBumpType")
                if not attachedOK or attached ~= true or not sittingOK or sitting ~= true
                        or not bedOK or bed ~= detail.object or not bumpOK or bump ~= "SitChair" then
                    return false, "chair pose ownership changed while companion was seated"
                end
                return "running"
            end
            return false, "unknown chair pose lifecycle phase"
        end,
        cancel = function(body, context, job, reason)
            local pose, state = context.pose, job.state
            if type(pose) ~= "table" or pose.taskId ~= job.id then
                if state.mutationStarted == true then
                    return false, "actor pose ownership is missing; retaining chair lease for safe recovery"
                end
                return true
            end
            if state.mutationStarted ~= true then
                local stop = D.stopSecondaryPath
                if type(stop) ~= "function" then return false end
                local stopped = stop(2, context.identity.persistentId, context.identity.generation, job.id)
                if stopped ~= true then return false end
                clearTaskPose(context, job, reason or "cancelled")
                return true
            end
            local cellOK, cell = pcall(getCell)
            if not cellOK or cell == nil then return false, "world cell unavailable during stand-up" end
            local object = findExactObject(cell, job.payload)
            if object == nil then return false, "reserved chair disappeared during stand-up" end
            if state.cancelPhase == nil then
                local attachedOK, attached = call(body, "isSitOnFurnitureObject", object)
                local sittingOK, sitting = call(body, "isSittingOnFurniture")
                if attachedOK and attached == true and sittingOK and sitting == true then
                    local ok, detail = call(body, "setVariable", "BumpAnimFinished", false)
                    if not ok then return false, "stand animation reset failed: " .. tostring(detail) end
                    ok, detail = call(body, "setBumpType", "SitChairUp")
                    if not ok then return false, "stand animation could not start: " .. tostring(detail) end
                    state.cancelPhase, state.cancelStartedAt = "standing", poseClock()
                    return false, "stand animation in progress"
                end
                state.cancelPhase = "clear-body"
            end
            if state.cancelPhase == "standing" then
                local bumpOK, bump = call(body, "getBumpType")
                local actionOK, action = call(body, "getActionStateName")
                local finishedOK, finished = call(body, "getVariableBoolean", "BumpAnimFinished")
                if not bumpOK or not actionOK or not finishedOK or type(finished) ~= "boolean" then
                    return false, "stand animation state is unreadable"
                end
                if action == "bumped" and bump == "SitChairUp" then state.standAnimationSeen = true end
                local now = poseClock()
                local timedOut = now ~= nil and state.cancelStartedAt ~= nil
                    and now - state.cancelStartedAt > state.animationLimitMs
                if not (state.standAnimationSeen == true and (finished == true or bump ~= "SitChairUp"))
                        and not timedOut then
                    return false, "stand animation in progress"
                end
                state.cancelPhase = "clear-body"
            end
            if state.cancelPhase == "clear-body" then
                local cleared, clearError = clearChairActorState(body, object, job)
                if not cleared then return false, clearError end
                state.cancelPhase = "exit-seat"
            end
            if state.cancelPhase == "exit-seat" then
                local approach = D.approachSecondary
                if type(approach) ~= "function" then return false, "actor-owned exit path adapter unavailable" end
                local arrived, status = approach(2, context.identity.persistentId,
                    context.identity.generation, pose.exitX, pose.exitY, job.payload.z, 0.25, job.id)
                if arrived ~= true then
                    if arrived == false then return false, "leaving chair: " .. tostring(status) end
                    return false, status or "chair exit path failed"
                end
                local released, releaseError = call(object, "setSatChair", false)
                if not released then return false, "chair reservation release failed: " .. tostring(releaseError) end
                if not clearTaskPose(context, job, reason or "stood") then
                    return false, "actor pose ownership changed before chair cleanup completed"
                end
                return true
            end
            return false, "unknown chair stand-up cleanup phase"
        end,
    }
end

local taskRuntime = D.TaskRuntime
local function registerApproach(kind)
    local taskKind = "approach" .. (kind == "seat" and "Seat" or "Bed")
    if type(taskRuntime) ~= "table" or type(taskRuntime.register) ~= "function"
            or type(taskRuntime._handlers) ~= "table" then
        return false, "task runtime unavailable"
    end
    if taskRuntime._handlers[taskKind] ~= nil then return true end
    return taskRuntime.register(taskKind, approachTargetHandler(kind))
end

local sitSeatRegistered, sitSeatRegisterError = false, nil
if type(taskRuntime) == "table" and type(taskRuntime.register) == "function"
        and type(taskRuntime._handlers) == "table" then
    if taskRuntime._handlers.sitSeat ~= nil then
        sitSeatRegistered = true
    else
        sitSeatRegistered, sitSeatRegisterError = taskRuntime.register("sitSeat", chairPoseHandler())
    end
end
SR.SIT_SEAT_REGISTERED = sitSeatRegistered == true
if not sitSeatRegistered then SR.SIT_SEAT_ERROR = tostring(sitSeatRegisterError or "task runtime unavailable") end

local seatRegistered, seatRegisterError = registerApproach("seat")
SR.APPROACH_SEAT_REGISTERED = seatRegistered == true
if not seatRegistered then SR.APPROACH_SEAT_ERROR = tostring(seatRegisterError) end
local bedRegistered, bedRegisterError = registerApproach("bed")
SR.APPROACH_BED_REGISTERED = bedRegistered == true
if not bedRegistered then SR.APPROACH_BED_ERROR = tostring(bedRegisterError) end

local function enqueueApproach(slot, radius, kind, taskKindOverride)
    local record, _, body, actorError = actor(slot)
    if record == nil then return false, actorError end
    local registered, registrationError
    if kind == "seat" then
        registered, registrationError = SR.APPROACH_SEAT_REGISTERED, SR.APPROACH_SEAT_ERROR
    else
        registered, registrationError = SR.APPROACH_BED_REGISTERED, SR.APPROACH_BED_ERROR
    end
    if taskKindOverride == "sitSeat" then
        registered, registrationError = SR.SIT_SEAT_REGISTERED, SR.SIT_SEAT_ERROR
    end
    if registered ~= true then
        return false, registrationError or ("actor-owned " .. kind .. " task is unavailable")
    end
    local candidate, reason
    if kind == "seat" then
        candidate, reason = SR.findNearest(slot, radius)
    else
        candidate, reason = SR.findNearestBed(slot, radius)
    end
    if candidate == nil then return false, reason or ("no safe unoccupied " .. kind .. " found") end
    local world = D.WorldCoordinator
    if type(world) ~= "table" or type(world.makeTargetKey) ~= "function" then
        return false, "world-resource coordinator unavailable"
    end
    local keyOK, targetKey, keyError = pcall(
        world.makeTargetKey, kind, candidate.x, candidate.y, candidate.z, candidate.objectId)
    if not keyOK or type(targetKey) ~= "string" then
        return false, keyError or (kind .. " target key unavailable")
    end
    local cellOK, cell = pcall(getCell)
    if not cellOK or cell == nil then
        return false, "world cell unavailable before queueing " .. kind .. " approach"
    end
    local exactObject, exactSquare = findExactObject(cell, candidate)
    local plan
    if kind == "seat" then
        if exactObject ~= nil and isSeat(exactObject) and not occupied(exactObject, body) then
            plan = adjacentPlan(body, exactObject, exactSquare, cell)
        end
    else
        local info = exactObject ~= nil and bedInfo(exactObject) or nil
        if info ~= nil and info.x == candidate.x and info.y == candidate.y
                and info.z == candidate.z and not bedOccupied(info, body, cell) then
            plan = bedStandPlan(body, info, cell)
        end
    end
    if plan == nil then return false, kind .. " changed or became occupied before task enqueue" end
    return taskRuntime.enqueue(slot, record.persistentId, record.generation,
        taskKindOverride or ("approach" .. (kind == "seat" and "Seat" or "Bed")), targetKey, {
            x=candidate.x, y=candidate.y, z=candidate.z,
            objectId=candidate.objectId,
        }, {timeoutMs=taskKindOverride == "sitSeat" and 3600000 or 120000})
end

function SR.enqueueApproachSeat(slot, radius)
    return enqueueApproach(slot, radius, "seat")
end

function SR.enqueueApproachBed(slot, radius)
    return enqueueApproach(slot, radius, "bed")
end

function SR.enqueueSitSeat(slot, radius)
    return enqueueApproach(slot, radius, "seat", "sitSeat")
end

function SR.stand(slot)
    local record, _, _, actorError = actor(slot)
    if record == nil then return false, actorError end
    local registry = D.Registry
    local contextOK, context, generation = pcall(
        registry.getContext, slot, record.persistentId, record.generation)
    if not contextOK or type(context) ~= "table" or generation ~= record.generation
            or type(context.task) ~= "table" or type(context.task.activeJob) ~= "table" then
        return false, "no active actor-owned chair pose to stand from"
    end
    local active = context.task.activeJob
    if active.kind ~= "sitSeat" then
        return false, "active task is not a chair sit action"
    end
    local cancelled, cancelReason = taskRuntime.cancel(slot, record.persistentId,
        record.generation, active.id, "stand-requested")
    if cancelled == true then return true, "chair stand-up completed" end
    local refreshedOK, refreshed, refreshedGeneration = pcall(
        registry.getContext, slot, record.persistentId, record.generation)
    local refreshedJob = refreshedOK and type(refreshed) == "table"
        and type(refreshed.task) == "table" and refreshed.task.activeJob or nil
    if refreshedGeneration == record.generation and type(refreshedJob) == "table"
            and refreshedJob.id == active.id and refreshedJob.cleanupPending == true then
        return true, "chair stand-up started; animation/path cleanup is pending"
    end
    return false, cancelReason
end

print("[DualCompanion] actor-scoped seat resolver loaded (v" .. tostring(SR.VERSION) .. ")")
