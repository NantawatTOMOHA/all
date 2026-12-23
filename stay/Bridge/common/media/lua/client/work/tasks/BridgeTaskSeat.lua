local T = BridgeTask
local K = T.K
local S = T.S
local U = T.U
local clearPoseHands = T.clearPoseHands
local isBadSpot = T.isBadSpot

K.SIT_DIRS = { "N", "S", "W", "E" }

K.SIT_SIDES = { "Front", "Left", "Right" }

K.SIT_MAX_TRANSLATION = 1.0

K.SIT_FACING_OFF = { N = { 0, -1 }, S = { 0, 1 }, W = { -1, 0 }, E = { 1, 0 } }

BridgeTask.LAY_ANIM_MAX = 240

BridgeTask.LAY_SETTLE = 0.30

BridgeTask.LAY_AWAKE = "LayAwake"

BridgeTask.LAY_ASLEEP = "LayAsleep"

BridgeTask.FLOOR_LAY_AWAKE = "FloorLayAwake"

BridgeTask.FLOOR_LAY_ASLEEP = "FloorLayAsleep"

local function sitDist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function sitFaceOf(side, dir)
    local d = nil
    pcall(function() d = IsoDirections.fromString(dir) end)
    if d == nil then return nil end
    if side == "Left" then return d:RotRight(2) end
    if side == "Right" then return d:RotLeft(2) end
    return d
end

local function sitIsRealBed(obj)
    local props, sprite = nil, nil
    pcall(function() props = obj:getProperties() end)
    pcall(function() sprite = obj:getSprite() end)
    if props == nil or sprite == nil then return false end
    local bed = false
    pcall(function() bed = props:has(IsoFlagType.bed) == true end)
    if not bed then return false end
    local custom = nil
    pcall(function() custom = props:get("CustomName") end)
    if custom == "Picknic Table" or custom == "Picnic Table" then return false end
    local name = nil
    pcall(function() name = sprite:getName() end)
    if name == nil then return false end
    if string.find(name, "seating", 1, true) ~= nil
            or string.find(name, "fixtures_bathroom", 1, true) ~= nil then return false end
    if string.find(name, "bedding", 1, true) ~= nil then return true end
    local grid = nil
    pcall(function() grid = sprite:getSpriteGrid() end)
    return grid ~= nil
end

BridgeTask.sitIsRealBed = sitIsRealBed

local function isSeatingLie(obj)
    if obj == nil then return false end
    local props, sprite = nil, nil
    pcall(function() props = obj:getProperties() end)
    pcall(function() sprite = obj:getSprite() end)
    if props == nil or sprite == nil then return false end
    local bed = false
    pcall(function() bed = props:has(IsoFlagType.bed) == true end)
    if not bed then return false end
    local custom = nil
    pcall(function() custom = props:get("CustomName") end)
    if custom == "Picknic Table" or custom == "Picnic Table" then return false end
    local grid = nil
    pcall(function() grid = sprite:getSpriteGrid() end)
    if grid == nil then return false end
    local n = 0
    pcall(function() n = SeatingManager.getInstance():getTilePositionCount(obj) or 0 end)
    if n <= 0 then return false end
    local w, h = grid:getWidth(), grid:getHeight()
    return math.max(w, h) >= 2
end

function BridgeTask.layTarget(obj)
    if obj == nil then return false end
    if sitIsRealBed(obj) then return true end
    return isSeatingLie(obj)
end

function BridgeTask.seatIsSeat(obj)
    if obj == nil then return false end
    local sprite = nil
    pcall(function() sprite = obj:getSprite() end)
    if sprite == nil then return false end
    local name = nil
    pcall(function() name = sprite:getName() end)
    if name ~= nil and string.find(name, "fixtures_bathroom", 1, true) == 1 then return false end
    if sitIsRealBed(obj) then return false end
    local n = 0
    pcall(function() n = SeatingManager.getInstance():getTilePositionCount(obj) or 0 end)
    return n > 0
end

local function sitSquareFree(sq)
    if sq == nil then return false end
    local ok = false
    pcall(function()
        if not sq:isFree(false) then return end
        ok = true
        if sq:isVehicleIntersecting() or sq:isWaterSquare() then ok = false end
    end)
    return ok
end

function BridgeTask.sitGroundSpot(body)
    if body == nil then return nil end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil or not sitSquareFree(sq) then return nil end
    return { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
end

local function sitWalkable(walkSq, seatSq)
    if walkSq == nil or seatSq == nil then return false end
    local ok = false
    pcall(function()
        if not sitSquareFree(walkSq) then return end
        ok = true
        if not walkSq:isSolidFloor() or walkSq:HasStairs() then ok = false return end
        local ddx = math.abs(walkSq:getX() - seatSq:getX())
        local ddy = math.abs(walkSq:getY() - seatSq:getY())
        if ddx + ddy ~= 1 then ok = false return end
        if seatSq:isWallTo(walkSq) or walkSq:isWallTo(seatSq) then ok = false return end
        if seatSq:getDoorTo(walkSq) ~= nil or walkSq:getDoorTo(seatSq) ~= nil then ok = false return end
        if seatSq:getWindowTo(walkSq) ~= nil or walkSq:getWindowTo(seatSq) ~= nil then ok = false return end
        if walkSq:isHoppableTo(seatSq) == true or seatSq:isHoppableTo(walkSq) == true then ok = false return end
        if BridgeGunRules ~= nil and type(BridgeGunRules.edgeStopsBullet) == "function" then
            local blocked = BridgeGunRules.edgeStopsBullet(walkSq, seatSq)
            if blocked == true then ok = false return end
        end
        if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
            local a = BridgeDoors.enclosureKey(walkSq)
            local b = BridgeDoors.enclosureKey(seatSq)
            if a ~= -1 and b ~= -1 and a ~= b then ok = false return end
        end
    end)
    return ok
end

local function sitArrivalClear(body, sq)
    if body == nil or sq == nil then return false end
    local bs = nil
    pcall(function() bs = body:getCurrentSquare() end)
    if bs == nil then return false end
    if bs == sq then return true end
    return sitWalkable(bs, sq)
end

local function sitWalkSquareFor(seatSq, sx, sy)
    local x0, y0, z = seatSq:getX(), seatSq:getY(), seatSq:getZ()
    local fx, fy = math.floor(sx), math.floor(sy)
    if fx ~= x0 or fy ~= y0 then return getCell():getGridSquare(fx, fy, z) end
    local lx, ly = sx - x0 - 0.5, sy - y0 - 0.5
    if math.abs(lx) >= math.abs(ly) then
        return getCell():getGridSquare(x0 + (lx >= 0 and 1 or -1), y0, z)
    end
    return getCell():getGridSquare(x0, y0 + (ly >= 0 and 1 or -1), z)
end

function BridgeTask.seatTaken(plan, body, together)
    if plan == nil or plan.obj == nil then return false end
    local taken = false
    pcall(function() taken = plan.obj:isFurnitureOccupied(body) == true end)
    if taken then return true end
    local red = BridgeData.owner()
    if red ~= nil then
        if together then
            pcall(function()
                if red:isSittingOnFurniture() and plan.seatX ~= nil and plan.seatY ~= nil then
                    local dx, dy = red:getX() - plan.seatX, red:getY() - plan.seatY
                    if dx * dx + dy * dy <= 0.36 then taken = true end
                end
            end)
        else
            pcall(function() if red:isSitOnFurnitureObject(plan.obj) then taken = true end end)
        end
    end
    if taken then return true end
    pcall(function()
        local sq = plan.obj:getSquare()
        if sq == nil then return end
        local movers = sq:getMovingObjects()
        for i = 0, movers:size() - 1 do
            local m = movers:get(i)
            if m ~= nil and m ~= body and instanceof(m, "IsoGameCharacter") and not m:isDead() then
                taken = true
                return
            end
        end
    end)
    return taken
end

local function sitObjFacing(obj)
    local name = nil
    pcall(function()
        local d = SeatingManager.getInstance():getFacingDirection(obj)
        if type(d) == "string" then
            name = d
        elseif d ~= nil then
            name = tostring(d:name())
        end
    end)
    if name == nil then
        pcall(function()
            local d = obj:getDir()
            if d ~= nil then name = d:name() end
        end)
    end
    return name
end

function BridgeTask.seatPlan(body, obj)
    if body == nil or obj == nil or not BridgeTask.seatIsSeat(obj) then return nil end
    local seatSq, sprite = nil, nil
    pcall(function() seatSq = obj:getSquare() end)
    pcall(function() sprite = obj:getSprite() end)
    if seatSq == nil or sprite == nil then return nil end
    local z = seatSq:getZ()
    local cx, cy = seatSq:getX() + 0.5, seatSq:getY() + 0.5
    local bx, by = body:getX(), body:getY()
    local sm = nil
    pcall(function() sm = SeatingManager.getInstance() end)

    local facing = sitObjFacing(obj)
    U.log(string.format("seatPlan seat=%d,%d body=%.2f,%.2f facing=%s",
        seatSq:getX(), seatSq:getY(), bx, by, tostring(facing)))

    local eng = nil
    if sm ~= nil then
        local best, bestD = nil, nil
        local engValid = 0
        for _, dir in ipairs(K.SIT_DIRS) do
            for _, side in ipairs(K.SIT_SIDES) do
                local pos = nil
                pcall(function() pos = Vector3f.new() end)
                if pos ~= nil then
                    local valid = false
                    pcall(function()
                        valid = sm:getAdjacentPosition(body, obj, dir, side, "idle",
                            "SitOnFurniture" .. side .. "_NA", pos) == true
                    end)
                    if valid then
                        local sx, sy = pos:x(), pos:y()
                        local wsq = sitWalkSquareFor(seatSq, sx, sy)
                        if wsq ~= nil and wsq ~= seatSq and sitWalkable(wsq, seatSq) then
                            engValid = engValid + 1
                            local d = sitDist(bx, by, sx, sy)
                            if bestD == nil or d < bestD then
                                best = { dir = dir, side = side, standX = wsq:getX() + 0.5, standY = wsq:getY() + 0.5,
                                    sx = wsq:getX(), sy = wsq:getY() }
                                bestD = d
                            end
                        end
                    end
                end
            end
        end
        eng = best
        U.log("seatPlan engine valid=" .. tostring(engValid))
    end

    local dir = facing or (eng and eng.dir)

    local function sitSeatBlocks(wx, wy)
        local x0, y0 = body:getX(), body:getY()
        local dx, dy = wx - x0, wy - y0
        local dist = math.sqrt(dx * dx + dy * dy)
        local steps = math.max(1, math.ceil(dist / 0.25))
        for i = 1, steps - 1 do
            local t = i / steps
            if math.floor(x0 + dx * t) == seatSq:getX()
                    and math.floor(y0 + dy * t) == seatSq:getY() then
                return true
            end
        end
        return false
    end

    local function sitReachable(sqx, sqy)
        if sitSeatBlocks(sqx + 0.5, sqy + 0.5) then
            U.log(string.format("sitReachable %d,%d blocked by seat line", sqx, sqy))
            return false
        end
        if BridgeMove == nil or BridgeMove.walkReach == nil then return true end
        local res = true
        pcall(function() res = BridgeMove.walkReach(body, sqx, sqy, z, 4000, true, true) ~= false end)
        U.log(string.format("sitReachable %d,%d -> %s", sqx, sqy, tostring(res)))
        return res
    end

    local standX, standY, sx, sy = nil, nil, nil, nil
    if dir ~= nil then
        local fo = K.SIT_FACING_OFF[dir]
        if fo ~= nil then
            local cand = getCell():getGridSquare(seatSq:getX() - fo[1], seatSq:getY() - fo[2], z)
            local fw = sitWalkable(cand, seatSq)
            local fr = fw and sitReachable(cand:getX(), cand:getY()) or false
            U.log(string.format("seatPlan facing %s walkable=%s reachable=%s", tostring(dir), tostring(fw), tostring(fr)))
            if fw and fr then
                standX, standY, sx, sy = cand:getX() + 0.5, cand:getY() + 0.5, cand:getX(), cand:getY()
            end
        end
    end
    if standX == nil and eng ~= nil then
        local er = sitReachable(eng.sx, eng.sy)
        U.log(string.format("seatPlan engine stand=%d,%d reachable=%s", eng.sx, eng.sy, tostring(er)))
        if er then
            standX, standY, sx, sy = eng.standX, eng.standY, eng.sx, eng.sy
        end
    end
    if standX == nil then
        local bestD = nil
        for dx = -1, 1 do
            for dy = -1, 1 do
                if not (dx == 0 and dy == 0) then
                    local cand = getCell():getGridSquare(seatSq:getX() + dx, seatSq:getY() + dy, z)
                    local cw = sitWalkable(cand, seatSq)
                    local cr = cw and sitReachable(cand:getX(), cand:getY()) or false
                    U.log(string.format("seatPlan brute %d,%d walkable=%s reachable=%s",
                        cand ~= nil and cand:getX() or -1, cand ~= nil and cand:getY() or -1,
                        tostring(cw), tostring(cr)))
                    if cw and cr then
                        local d = sitDist(bx, by, cand:getX() + 0.5, cand:getY() + 0.5)
                        if bestD == nil or d < bestD then
                            standX, standY, sx, sy = cand:getX() + 0.5, cand:getY() + 0.5, cand:getX(), cand:getY()
                            bestD = d
                        end
                    end
                end
            end
        end
    end
    if standX == nil then
        U.log("seatPlan result=nil")
        return nil
    end

    if dir == nil then
        if math.abs(cx - standX) >= math.abs(cy - standY) then
            dir = cx > standX and "E" or "W"
        else
            dir = cy > standY and "S" or "N"
        end
    end

    local tx, ty = 0, 0
    if sm ~= nil then
        pcall(function()
            local xln = sm:getTranslation(sprite, dir, Vector3f.new())
            if xln ~= nil then tx, ty = xln:x(), xln:y() end
        end)
    end
    if math.abs(tx) > K.SIT_MAX_TRANSLATION or math.abs(ty) > K.SIT_MAX_TRANSLATION then
        U.log(string.format("seatPlan result=nil translation=%.2f,%.2f", tx, ty))
        return nil
    end
    U.log(string.format("seatPlan result stand=%d,%d dir=%s tx=%.2f ty=%.2f",
        sx, sy, tostring(dir), tx, ty))
    return { obj = obj, dir = dir, side = "Front", standX = standX, standY = standY,
        sx = sx, sy = sy, seatX = cx + tx, seatY = cy + ty, z = z,
        walkX = sx + 0.5, walkY = sy + 0.5,
        engDir = (eng and eng.dir) or nil }
end

K.BED_RULES = {
    N = { axis = "y", footPos = 0, toHead = "S", step = { 0, -1 } },
    S = { axis = "y", footPos = 1, toHead = "N", step = { 0, 1 } },
    W = { axis = "x", footPos = 0, toHead = "E", step = { -1, 0 } },
    E = { axis = "x", footPos = 1, toHead = "W", step = { 1, 0 } },
}

local function isFloorBedSprite(name)
    if name == nil then return false end
    if name == "carpentry_02_76" or name == "carpentry_02_77"
        or name == "carpentry_02_78" or name == "carpentry_02_79" then
        return true
    end
    if string.sub(name, 1, 11) == "camping_02_" then return true end
    if name == "recreational_sports_01_34" or name == "recreational_sports_01_35" then
        return true
    end
    return false
end

local function bedDirOf(name)
    if name == "N" then return IsoDirections.N end
    if name == "S" then return IsoDirections.S end
    if name == "E" then return IsoDirections.E end
    return IsoDirections.W
end

local function bedObjectAt(sq)
    if sq == nil then return nil end
    local found = nil
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if BridgeTask.layTarget(o) then found = o return end
        end
    end)
    return found
end

local function bedInfo(obj)
    if obj == nil or not BridgeTask.layTarget(obj) then return nil end
    local sprite, sq = nil, nil
    pcall(function() sprite = obj:getSprite() end)
    pcall(function() sq = obj:getSquare() end)
    if sprite == nil or sq == nil then return nil end
    local grid = nil
    pcall(function() grid = sprite:getSpriteGrid() end)
    if grid == nil then return nil end
    local facing = nil
    pcall(function() facing = sprite:getProperties():get("Facing") end)
    if K.BED_RULES[facing] == nil then
        pcall(function()
            local d = SeatingManager.getInstance():getFacingDirection(obj)
            if type(d) == "string" then facing = d elseif d ~= nil then facing = tostring(d:name()) end
        end)
    end
    local rule = K.BED_RULES[facing]
    if rule == nil then facing, rule = "S", K.BED_RULES.S end
    if not sitIsRealBed(obj) then
        local w, h = grid:getWidth(), grid:getHeight()
        local gpx, gpy = 0, 0
        pcall(function() gpx = grid:getSpriteGridPosX(sprite) end)
        pcall(function() gpy = grid:getSpriteGridPosY(sprite) end)
        local ox = sq:getX() - gpx
        local oy = sq:getY() - gpy
        local fv = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
        local f = fv[facing] or fv.S
        local hdx, hdy = f[2], -f[1]
        local headX, headY
        if w >= h then
            headX = hdx > 0 and (ox + w - 1) or ox
            headY = oy + gpy
        else
            headX = ox + gpx
            headY = hdy > 0 and (oy + h - 1) or oy
        end
        local headSq = getCell():getGridSquare(headX, headY, sq:getZ())
        local head = bedObjectAt(headSq)
        if head == nil then return nil end
        local sx, sy = -hdx, -hdy
        local hx, hy, hz = headX, headY, sq:getZ()
        return { obj = head, key = hx .. "," .. hy .. "," .. hz, x = hx, y = hy, z = hz,
            facing = facing, lieX = hx + 0.5, lieY = hy + 0.5, floor = false,
            faceX = hx + 0.5 + sx * 5, faceY = hy + 0.5 + sy * 5, stepX = sx, stepY = sy,
            seating = true }
    end
    local w, h = grid:getWidth(), grid:getHeight()
    if rule.axis == "x" and w == 1 and h >= 2 then
        facing, rule = "S", K.BED_RULES.S
    elseif rule.axis == "y" and h == 1 and w >= 2 then
        facing, rule = "E", K.BED_RULES.E
    end
    local head = obj
    local pos = rule.axis == "y" and grid:getSpriteGridPosY(sprite) or grid:getSpriteGridPosX(sprite)
    if pos == rule.footPos then
        local adj = nil
        pcall(function() adj = sq:getAdjacentSquare(bedDirOf(rule.toHead)) end)
        local o = bedObjectAt(adj)
        if o == nil then return nil end
        head = o
        sq = adj
    end
    local hx, hy, hz = sq:getX(), sq:getY(), sq:getZ()
    local sx, sy = rule.step[1], rule.step[2]
    local hname = nil
    pcall(function()
        local hs = head:getSprite()
        if hs ~= nil then hname = hs:getName() end
    end)
    local gpx, gpy = 0, 0
    pcall(function() gpx = grid:getSpriteGridPosX(sprite) end)
    pcall(function() gpy = grid:getSpriteGridPosY(sprite) end)
    U.log(string.format("bedInfo sprite=%s grid=%dx%d pos=%d,%d facing=%s axis=%s footPos=%s head=%d,%d foot=%d,%d lie=%.2f,%.2f face=%.2f,%.2f",
        tostring(hname), w, h, gpx, gpy, tostring(facing), tostring(rule.axis), tostring(rule.footPos),
        hx, hy, hx + sx, hy + sy, hx + 0.5, hy + 0.5, hx + 0.5 + sx * 5, hy + 0.5 + sy * 5))
    return { obj = head, key = hx .. "," .. hy .. "," .. hz, x = hx, y = hy, z = hz,
        facing = facing, lieX = hx + 0.5, lieY = hy + 0.5, floor = isFloorBedSprite(hname),
        faceX = hx + 0.5 + sx * 5, faceY = hy + 0.5 + sy * 5, stepX = sx, stepY = sy }
end

local function bedParts(obj)
    local parts, seen = {}, {}
    local function add(o)
        if o == nil or seen[o] then return end
        seen[o] = true
        if BridgeTask.layTarget(o) then parts[#parts + 1] = o end
    end
    add(obj)
    pcall(function()
        local objects = ArrayList.new()
        obj:getSpriteGridObjectsIncludingSelf(objects)
        for i = 0, objects:size() - 1 do add(objects:get(i)) end
    end)
    pcall(function()
        local sq = obj:getSquare()
        if sq == nil then return end
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do add(objs:get(i)) end
    end)
    return parts
end

function BridgeTask.layPlayerOnBed(plan, together)
    if plan == nil or plan.obj == nil then return false end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red == nil then return false end
    local on = false
    pcall(function() on = red:isOnBed() == true end)
    if not on then return false end
    if together then
        local same = false
        pcall(function()
            local psq = red:getCurrentSquare()
            if psq ~= nil and plan.x ~= nil and plan.y ~= nil
                    and psq:getX() == plan.x and psq:getY() == plan.y then same = true end
        end)
        return same
    end
    local same = false
    pcall(function()
        local b = red:getBed()
        if b == nil or b == plan.obj then same = true end
    end)
    if same then return true end
    local psq = nil
    pcall(function() psq = red:getCurrentSquare() end)
    if psq ~= nil then
        local parts = bedParts(plan.obj)
        for _, bed in ipairs(parts) do
            local sq = nil
            pcall(function() sq = bed:getSquare() end)
            if sq ~= nil and sq == psq then return true end
        end
    end
    return false
end

local function bedStandOk(sq, bedSq)
    if sq == nil or bedSq == nil then return false end
    if sq == bedSq then return false end
    local ddx = math.abs(sq:getX() - bedSq:getX())
    local ddy = math.abs(sq:getY() - bedSq:getY())
    if ddx + ddy ~= 1 then return false end

    local standBed = bedObjectAt(sq)
    if standBed ~= nil and sitIsRealBed(standBed) then
        local floorBed = false
        pcall(function()
            local sp = standBed:getSprite()
            if sp ~= nil then floorBed = isFloorBedSprite(sp:getName()) end
        end)
        if not floorBed then return false end
    end

    local window = nil
    pcall(function() window = sq:getWindow() end)
    if window ~= nil then return false end

    local frame = false
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if instanceof(o, "IsoWindowFrame") or instanceof(o, "IsoWindow") then
                frame = true
                return
            end
        end
    end)
    if frame then return false end

    if bedSq:isWindowTo(sq) or sq:isWindowTo(bedSq) then return false end
    if bedSq:isWallTo(sq) or sq:isWallTo(bedSq) then return false end
    if bedSq:getDoorTo(sq) ~= nil or sq:getDoorTo(bedSq) ~= nil then return false end
    if sq:isHoppableTo(bedSq) == true or bedSq:isHoppableTo(sq) == true then return false end
    if BridgeGunRules ~= nil and type(BridgeGunRules.edgeStopsBullet) == "function" then
        local blocked = BridgeGunRules.edgeStopsBullet(sq, bedSq)
        if blocked == true then return false end
    end
    if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
        local a = BridgeDoors.enclosureKey(sq)
        local b = BridgeDoors.enclosureKey(bedSq)
        if a ~= -1 and b ~= -1 and a ~= b then return false end
    end

    return true
end

function BridgeTask.bedPlan(body, obj, together)
    if body == nil or obj == nil or not BridgeTask.layTarget(obj) then return nil end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local px, py = body:getX(), body:getY()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local rx, ry = body:getX(), body:getY()
    local redSq = nil
    if together and red ~= nil then pcall(function() redSq = red:getCurrentSquare() end) end
    U.log(string.format("bedPlan obj=%s body=%.2f,%.2f player=%.2f,%.2f together=%s",
        tostring(obj), rx, ry, px, py, tostring(together == true)))

    local best, seen = nil, {}
    local parts = bedParts(obj)
    for _, part in ipairs(parts) do
        local info = bedInfo(part)
        if info ~= nil and not seen[info.key] then
            seen[info.key] = true
            local skip = redSq ~= nil and (
                (info.x == redSq:getX() and info.y == redSq:getY())
                or (info.stepX ~= nil and info.stepY ~= nil
                    and (info.x + info.stepX) == redSq:getX()
                    and (info.y + info.stepY) == redSq:getY())
            )
            local spot = nil
            if not skip then
            pcall(function() spot = U.freeAdjacent(body, { x = info.x, y = info.y, z = info.z }, bedStandOk) end)
            if spot == nil then
                pcall(function()
                    spot = U.freeAdjacent(body, { x = info.x + info.stepX, y = info.y + info.stepY, z = info.z }, bedStandOk)
                end)
                if spot ~= nil then
                    local footSq, spotSq = nil, nil
                    pcall(function()
                        footSq = getCell():getGridSquare(info.x + info.stepX, info.y + info.stepY, info.z)
                        spotSq = getCell():getGridSquare(spot.x, spot.y, info.z)
                    end)
                    if footSq ~= nil and spotSq ~= nil and not bedStandOk(spotSq, footSq) then spot = nil end
                end
            end
            if spot ~= nil then
                local pdist = sitDist(px, py, info.lieX, info.lieY)
                local rdist = sitDist(rx, ry, spot.x + 0.5, spot.y + 0.5)
                local left = (info.stepX + info.stepY) < 0
                local cand = { obj = info.obj, key = info.key, x = info.x, y = info.y, z = info.z,
                    stepX = info.stepX, stepY = info.stepY, facing = info.facing,
                    dir = info.facing, side = "Front", floor = info.floor == true,
                    seating = info.seating == true,
                    lieX = info.lieX, lieY = info.lieY, faceX = info.faceX, faceY = info.faceY,
                    seatX = info.lieX, seatY = info.lieY,
                    standX = spot.x + 0.5, standY = spot.y + 0.5,
                    sx = spot.x, sy = spot.y, walkX = spot.x + 0.5, walkY = spot.y + 0.5,
                    entry = left and "LayDownLeft" or "LayDownRight",
                    pdist = pdist, rdist = rdist }
                local deadband = together and 0.05 or 0.6
                local take = false
                if best == nil then
                    take = true
                elseif math.abs(cand.pdist - best.pdist) > deadband then
                    take = cand.pdist > best.pdist
                else
                    take = cand.rdist < best.rdist
                end
                if take then best = cand end
                U.log(string.format("bedPlan cand key=%s lie=%.2f,%.2f pdist=%.2f rdist=%.2f stand=%.2f,%.2f take=%s",
                    tostring(info.key), info.lieX, info.lieY, pdist, rdist, cand.standX, cand.standY, tostring(take)))
            end
            end
        end
    end

    if best == nil and not together then
        local bed = parts[1] or obj
        local info = bedInfo(bed)
        local sq = nil
        pcall(function() sq = bed:getSquare() end)
        if sq ~= nil then
            local z = sq:getZ()
            local floor = false
            pcall(function()
                local sp = bed:getSprite()
                if sp ~= nil then floor = isFloorBedSprite(sp:getName()) end
            end)
            local spot = U.freeAdjacent(body, { x = sq:getX(), y = sq:getY(), z = z }, bedStandOk)
            if spot ~= nil then
                local hx, hy = sq:getX(), sq:getY()
                local cx, cy = hx + 0.5, hy + 0.5
                local lieX, lieY, faceX, faceY, facing, stepX, stepY = cx, cy, cx, cy + 5, "S", 0, 1
                if info ~= nil then
                    hx, hy = info.x, info.y
                    lieX, lieY = info.lieX, info.lieY
                    faceX, faceY = info.faceX, info.faceY
                    facing = info.facing
                    stepX, stepY = info.stepX, info.stepY
                end
                best = { obj = bed, key = hx .. "," .. hy .. "," .. z, x = hx, y = hy, z = z,
                    stepX = stepX, stepY = stepY,
                    facing = facing, dir = facing, side = "Front", floor = floor,
                    lieX = lieX, lieY = lieY, faceX = faceX, faceY = faceY, seatX = lieX, seatY = lieY,
                    standX = spot.x + 0.5, standY = spot.y + 0.5,
                    sx = spot.x, sy = spot.y, walkX = spot.x + 0.5, walkY = spot.y + 0.5,
                    entry = "LayDownLeft", pdist = 0, rdist = 0 }
                U.log("lay: bedPlan fell back to the bed tile centre")
            end
        end
    end

    if best ~= nil then
        local bedSq = nil
        if best.obj ~= nil then pcall(function() bedSq = best.obj:getSquare() end) end
        if bedSq ~= nil and best.sx ~= nil and best.sy ~= nil then
            local bx, by, bz = bedSq:getX(), bedSq:getY(), bedSq:getZ()
            local spots = { { x = best.sx, y = best.sy, z = best.z,
                standX = best.standX, standY = best.standY, walkX = best.walkX, walkY = best.walkY } }
            local used = { [best.sx .. "," .. best.sy] = true }
            local extras = {}
            for dx = -1, 1 do
                for dy = -1, 1 do
                    if dx ~= 0 or dy ~= 0 then
                        local x, y = bx + dx, by + dy
                        local sq = nil
                        pcall(function() sq = getCell():getGridSquare(x, y, bz) end)
                        if sq ~= nil and not used[x .. "," .. y] then
                            local ok = false
                            pcall(function()
                                ok = sq:canStand() == true
                                    and not sq:isSomethingTo(bedSq)
                                    and bedStandOk(sq, bedSq)
                            end)
                            if ok and not isBadSpot(x, y) and not U.sealedBetween(sq, bedSq) then
                                used[x .. "," .. y] = true
                                local reach = true
                                if BridgeMove ~= nil and BridgeMove.walkReach ~= nil then
                                    local r = nil
                                    pcall(function() r = BridgeMove.walkReach(body, x, y, bz, 4000, true, true) end)
                                    reach = r ~= false
                                end
                                local dd = (body:getX() - (x + 0.5)) ^ 2 + (body:getY() - (y + 0.5)) ^ 2
                                local pd = sitDist(px, py, x + 0.5, y + 0.5)
                                extras[#extras + 1] = { x = x, y = y, z = bz,
                                    standX = x + 0.5, standY = y + 0.5,
                                    walkX = x + 0.5, walkY = y + 0.5,
                                    reach = reach, d = dd, pdist = pd }
                            end
                        end
                    end
                end
            end
            table.sort(extras, function(a, b)
                if a.reach ~= b.reach then return a.reach end
                if math.abs(a.d - b.d) > 0.0001 then return a.d < b.d end
                if math.abs(a.pdist - b.pdist) > 0.6 then return a.pdist > b.pdist end
                return a.d < b.d
            end)
            for _, e in ipairs(extras) do
                spots[#spots + 1] = { x = e.x, y = e.y, z = e.z,
                    standX = e.standX, standY = e.standY, walkX = e.walkX, walkY = e.walkY }
            end
            best.spots = spots
            best.spotIdx = 1
        end
    end
    if best ~= nil then
        U.log(string.format("bedPlan result key=%s lie=%.2f,%.2f stand=%.2f,%.2f dir=%s",
            tostring(best.key), best.lieX or best.seatX or 0, best.lieY or best.seatY or 0,
            best.standX or 0, best.standY or 0, tostring(best.dir)))
    else
        U.log("bedPlan result=nil")
    end
    return best
end

function BridgeTask.playerOnBedPart(red, bed)
    if red == nil or bed == nil then return false end
    local psq = nil
    pcall(function() psq = red:getCurrentSquare() end)
    if psq == nil then return false end
    local parts = bedParts(bed)
    for _, part in ipairs(parts) do
        local sq = nil
        pcall(function() sq = part:getSquare() end)
        if sq ~= nil and sq == psq then return true end
    end
    return false
end

function BridgeTask.seatTogetherInfo(body, obj)
    if body == nil or obj == nil then return nil end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local px, py = body:getX(), body:getY()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local seats = {}
    pcall(function()
        local objects = ArrayList.new()
        obj:getSpriteGridObjectsIncludingSelf(objects)
        for i = 0, objects:size() - 1 do seats[#seats + 1] = objects:get(i) end
    end)
    if #seats == 0 then seats[1] = obj end
    local count, best, bestD = 0, nil, nil
    local seenSeat = {}
    for _, o in ipairs(seats) do
        if BridgeTask.seatIsSeat(o) then
            local plan = BridgeTask.seatPlan(body, o)
            if plan ~= nil and not BridgeTask.seatTaken(plan, body, true) then
                local key = tostring(plan.seatX) .. "," .. tostring(plan.seatY)
                if not seenSeat[key] then
                    seenSeat[key] = true
                    count = count + 1
                    local d = sitDist(px, py, plan.seatX, plan.seatY)
                    if bestD == nil or d < bestD then best, bestD = plan, d end
                end
            end
        end
    end
    return { count = count, plan = best }
end

function BridgeTask.bedTogetherInfo(body, obj)
    if body == nil or obj == nil then return nil end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local px, py = body:getX(), body:getY()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local parts = bedParts(obj)
    local seen = {}
    local count, best, bestD = 0, nil, nil
    for _, part in ipairs(parts) do
        local info = bedInfo(part)
        if info ~= nil and not seen[info.key] then
            seen[info.key] = true
            local plan = { obj = info.obj, x = info.x, y = info.y, z = info.z,
                seatX = info.lieX, seatY = info.lieY, lieX = info.lieX, lieY = info.lieY }
            if not BridgeTask.layPlayerOnBed(plan, true) and not BridgeTask.seatTaken(plan, body, true) then
                count = count + 1
                local d = sitDist(px, py, info.lieX, info.lieY)
                if bestD == nil or d < bestD then best, bestD = plan, d end
            end
        end
    end
    return { count = count, plan = best }
end

function BridgeTask.seatFreeObject(body, plan)
    if plan == nil or plan.obj == nil then return nil end
    local seats = {}
    pcall(function()
        local objects = ArrayList.new()
        plan.obj:getSpriteGridObjectsIncludingSelf(objects)
        for i = 0, objects:size() - 1 do seats[#seats + 1] = objects:get(i) end
    end)
    if #seats == 0 then return nil end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local px, py = body:getX(), body:getY()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local best, bestD = nil, nil
    for _, o in ipairs(seats) do
        if o ~= plan.obj and BridgeTask.seatIsSeat(o) then
            local p = BridgeTask.seatPlan(body, o)
            if p ~= nil and not BridgeTask.seatTaken(p, body, true) then
                local d = sitDist(px, py, p.seatX, p.seatY)
                if bestD == nil or d < bestD then best, bestD = o, d end
            end
        end
    end
    return best
end

function BridgeTask.bedFreeObject(body, plan)
    if plan == nil or plan.obj == nil then return nil end
    local parts = bedParts(plan.obj)
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local px, py = body:getX(), body:getY()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local best, bestD = nil, nil
    local bestKey, bestX, bestY, bestLieX, bestLieY = nil, nil, nil, nil, nil
    for i, part in ipairs(parts) do
        local info = bedInfo(part)
        if info == nil then
            U.log(string.format("layPlayer: free part idx=%d info=nil", i))
        elseif info.x == plan.x and info.y == plan.y then
            U.log(string.format("layPlayer: free part key=%s lie=%.2f,%.2f reason=samePlan",
                tostring(info.key), info.lieX, info.lieY))
        else
            local p = { obj = info.obj, x = info.x, y = info.y, z = info.z,
                seatX = info.lieX, seatY = info.lieY, lieX = info.lieX, lieY = info.lieY }
            local reason = nil
            if BridgeTask.layPlayerOnBed(p, true) then
                reason = "playerOnIt"
            elseif BridgeTask.seatTaken(p, body, true) then
                reason = "taken"
            end
            if reason ~= nil then
                U.log(string.format("layPlayer: free part key=%s lie=%.2f,%.2f reason=%s",
                    tostring(info.key), info.lieX, info.lieY, reason))
            else
                local d = sitDist(px, py, info.lieX, info.lieY)
                local take = bestD == nil or d < bestD
                U.log(string.format("layPlayer: free cand idx=%d key=%s lie=%.2f,%.2f dist=%.2f player=%.2f,%.2f take=%s",
                    i, tostring(info.key), info.lieX, info.lieY, d, px, py, tostring(take)))
                if take then
                    best, bestD = part, d
                    bestKey, bestX, bestY = info.key, info.x, info.y
                    bestLieX, bestLieY = info.lieX, info.lieY
                end
            end
        end
    end
    if best ~= nil then
        U.log(string.format("layPlayer: free pick key=%s head=%s,%s lie=%.2f,%.2f dist=%.2f nparts=%d",
            tostring(bestKey), tostring(bestX), tostring(bestY), bestLieX, bestLieY, bestD, #parts))
    else
        U.log(string.format("layPlayer: free pick none nparts=%d", #parts))
    end
    return best
end

local function poseFell(body)
    if body == nil then return false end
    local asn = ""
    pcall(function() asn = tostring(body:getActionStateName()) end)
    if asn == "" then return false end
    return string.find(asn, "falldown", 1, true) == 1
        or string.find(asn, "onground", 1, true) == 1
        or string.find(asn, "knockeddown", 1, true) == 1
        or string.find(asn, "hitreaction", 1, true) == 1
        or string.find(asn, "staggerback", 1, true) == 1
        or string.find(asn, "getup", 1, true) == 1
end

local function rearmPoseBump(body, anim, key)
    local asn, bump = "", ""
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)
    if bump ~= anim then
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setBumpType(anim)
        end)
        return
    end
    if asn == "idle" then
        local now = Bridge.time or 0
        if (BridgeTask[key] or 0) < now then
            BridgeTask[key] = now + 0.25 * K.SECOND
            pcall(function()
                body:setVariable("BumpAnimFinished", false)
                body:setBumpType("")
                body:setBumpType(anim)
            end)
        end
    end
end

local function sitApplyDown(body, plan)
    local bsq, ssq = nil, nil
    pcall(function() bsq = body:getCurrentSquare() end)
    pcall(function() ssq = getCell():getGridSquare(plan.sx, plan.sy, math.floor(plan.z)) end)
    if ssq == nil then
        U.log("sit: stand square missing")
        return false
    end
    if bsq ~= nil and bsq ~= ssq and not sitWalkable(bsq, ssq) then
        U.log(string.format("sit: stand edge blocked stand=%d,%d body=%d,%d",
            ssq:getX(), ssq:getY(), bsq:getX(), bsq:getY()))
        return false
    end
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeMove ~= nil then BridgeMove.moving = false end
    clearPoseHands(body)
    local face = sitFaceOf(plan.side, plan.dir)
    pcall(function() plan.obj:setSatChair(true) end)
    pcall(function() body:setSitOnFurnitureObject(plan.obj) end)
    pcall(function()
        body:setX(plan.standX) body:setY(plan.standY)
        body:setLastX(plan.standX) body:setLastY(plan.standY)
    end)
    BridgeTask.sitFromX, BridgeTask.sitFromY = plan.standX, plan.standY
    BridgeTask.sitSlideAt = Bridge.time
    pcall(function() if face ~= nil then body:setSitOnFurnitureDirection(face) end end)
    pcall(function() body:setIsResting(true) end)
    pcall(function() body:setBed(plan.obj) end)
    pcall(function() body:setSittingOnFurniture(true) end)
    pcall(function() body:setCollidable(false) end)
    pcall(function() body:setVariable("SitOnFurnitureDirection", plan.side) end)
    pcall(function() body:setVariable("SitOnFurnitureStarted", true) end)
    pcall(function() if face ~= nil then body:faceDirection(face) end end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    pcall(function() body:setBumpType("") end)
    pcall(function() body:setBumpType("SitChairDown") end)
    return true
end

local function sitClear(body, plan)
    if body ~= nil then
        pcall(function()
            body:setSittingOnFurniture(false)
            body:setSitOnFurnitureObject(nil)
            body:setCollidable(true)
        end)
        pcall(function() body:setIsResting(false) end)
        pcall(function() body:setBed(nil) end)
        pcall(function() body:clearVariable("SitOnFurnitureDirection") end)
        pcall(function() body:clearVariable("SitOnFurnitureStarted") end)
        if BridgeTask.sitBook ~= nil then
            pcall(function()
                if body:getSecondaryHandItem() == BridgeTask.sitBook then body:setSecondaryHandItem(nil) end
            end)
        end
        pcall(function()
            if tostring(body:getActionStateName()) == "bumped" then body:setVariable("BumpAnimFinished", true) end
            local b = tostring(body:getBumpType())
            if b == "SitChair" or b == "SitChairDown" or b == "SitChairUp" or b == "SitChairRead" or b == "SitChairSleep" or b == "Sit" then body:setBumpType("") end
        end)
        if plan ~= nil and plan.sx ~= nil and plan.obj ~= nil then
            pcall(function()
                local sq = plan.obj:getSquare()
                if sq ~= nil and body:getCurrentSquare() == sq then
                    body:setX(plan.sx + 0.5) body:setY(plan.sy + 0.5)
                    body:setLastX(plan.sx + 0.5) body:setLastY(plan.sy + 0.5)
                    local wsq = getCell():getGridSquare(plan.sx, plan.sy, math.floor(plan.z))
                    if wsq ~= nil then body:setCurrent(wsq) end
                end
            end)
        end
        pcall(function()
            local cur = body:getCurrentSquare()
            if cur == nil then return end
            local blocked = false
            pcall(function() blocked = not cur:isFree(false) end)
            if not blocked then return end
            local spot = U.freeAdjacent(body, { x = cur:getX(), y = cur:getY(), z = cur:getZ() })
            if spot == nil then return end
            body:setX(spot.x + 0.5) body:setY(spot.y + 0.5)
            body:setLastX(spot.x + 0.5) body:setLastY(spot.y + 0.5)
            local wsq = getCell():getGridSquare(spot.x, spot.y, math.floor(spot.z or cur:getZ()))
            if wsq ~= nil then body:setCurrent(wsq) end
            U.log(string.format("sitClear: moved off blocked square to %d,%d", spot.x, spot.y))
        end)
    end
    if plan ~= nil and plan.obj ~= nil then pcall(function() plan.obj:setSatChair(false) end) end
    BridgeTask.sitRead = nil
    BridgeTask.sitBook = nil
    BridgeTask.sitReadWanted = nil
    BridgeTask.sitPageAt = nil
    BridgeTask.sitSleep = nil
    Bridge.pose = nil
    if BridgeMove ~= nil then pcall(BridgeMove.sendSit, nil) end
end

local function sitApplyGround(body, plan)
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeMove ~= nil then BridgeMove.moving = false end
    clearPoseHands(body)
    pcall(function()
        body:setX(plan.seatX) body:setY(plan.seatY)
        body:setLastX(plan.seatX) body:setLastY(plan.seatY)
        body:setZ(plan.z)
    end)
    pcall(function() body:setIsResting(true) end)
    pcall(function() body:setCollidable(false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    pcall(function() body:setBumpType("") end)
    pcall(function() body:setBumpType("Sit") end)
    Bridge.pose = { anim = "Sit", seat = true }
    pcall(function() BridgeMove.sendSit("floor") end)
    return true
end

function BridgeTask.isSitting(body)
    body = body or Bridge.body
    if body == nil then return false end
    if BridgeTask.active and (BridgeTask.kind == "sit"
            or (BridgeTask.kind == "read" and BridgeTask.readPosture == "chair")) then return true end
    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    return bump == "SitChair" or bump == "SitChairDown" or bump == "SitChairUp" or bump == "SitChairSleep"
end

function BridgeTask.isSeated(body)
    body = body or Bridge.body
    if body == nil then return false end
    if BridgeTask.active and ((BridgeTask.kind == "sit"
                and (BridgeTask.phase == "sit" or BridgeTask.phase == "floor"))
            or (BridgeTask.kind == "read" and BridgeTask.readPosture == "chair"
                and BridgeTask.readPhase == "read")) then return true end
    if BridgeMove ~= nil and BridgeMove.seat ~= nil and BridgeMove.seat.phase == "sit" then return true end
    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    return bump == "SitChair" or bump == "SitChairSleep"
end

function BridgeTask.sitStandUp()
    if BridgeTask.active and BridgeTask.kind == "sit" then
        BridgeTask.sitUp = true
        return
    end
    sitClear(Bridge.body, nil)
end

function BridgeTask.sitReadStart(body)
    if BridgeTask.READ_TEST ~= true then return false end
    if not BridgeTask.active or BridgeTask.kind ~= "sit" or BridgeTask.phase ~= "sit" then return false end
    if BridgeTask.sitRead == true then return true end
    body = body or Bridge.body
    if body == nil then return false end

    local primary = nil
    pcall(function() primary = body:getPrimaryHandItem() end)
    if primary ~= nil and BridgeWeapon ~= nil and type(BridgeWeapon.putAway) == "function" then
        local ok, changed = pcall(function() return BridgeWeapon.putAway(body) end)
        U.log("sittest: put away before read ok=" .. tostring(ok) .. " changed=" .. tostring(changed))
    end

    local secondary = nil
    pcall(function() secondary = body:getSecondaryHandItem() end)
    if secondary ~= nil and secondary ~= BridgeTask.sitBook then
        if BridgeWeapon ~= nil and type(BridgeWeapon.putAway) == "function" then
            pcall(function() BridgeWeapon.putAway(body) end)
        end
        pcall(function() secondary = body:getSecondaryHandItem() end)
        if secondary ~= nil then
            U.log("sittest: secondary hand busy " .. tostring(secondary:getType()))
            return false
        end
    end

    local ok, item = pcall(instanceItem, BridgeTask.READ_PROP)
    if not ok or item == nil then
        U.log("sittest: prop failed " .. tostring(item))
        return false
    end
    local setOk = pcall(function() body:setSecondaryHandItem(item) end)
    if not setOk then
        U.log("sittest: set secondary failed")
        return false
    end

    BridgeTask.sitBook = item
    BridgeTask.sitRead = true
    BridgeTask.sitPageAt = Bridge.time
    Bridge.pose = { anim = BridgeTask.SIT_READ_ANIM, seat = true }
    pcall(function() body:setBumpType(BridgeTask.SIT_READ_ANIM) end)
    U.log("sittest: read start prop=" .. tostring(BridgeTask.READ_PROP))
    return true
end

function BridgeTask.sitReadStop(body)
    body = body or Bridge.body
    local changed = BridgeTask.sitRead == true or BridgeTask.sitBook ~= nil
    if body ~= nil and BridgeTask.sitBook ~= nil then
        pcall(function()
            if body:getSecondaryHandItem() == BridgeTask.sitBook then body:setSecondaryHandItem(nil) end
        end)
    end
    BridgeTask.sitBook = nil
    BridgeTask.sitRead = nil
    BridgeTask.sitPageAt = nil
    if body ~= nil and BridgeTask.active and BridgeTask.kind == "sit" and BridgeTask.phase == "sit" then
        Bridge.pose = { anim = "SitChair", seat = true }
        pcall(function() body:setBumpType("SitChair") end)
    end
    if changed then U.log("sittest: read stop") end
    return changed
end

function BridgeTask.sitSleepStart(body)
    if not BridgeTask.active or BridgeTask.kind ~= "sit" or BridgeTask.phase ~= "sit" then return false end
    if BridgeTask.sitSleep == true then return true end
    body = body or Bridge.body
    if body == nil then return false end
    if BridgeTask.sitRead == true then BridgeTask.sitReadStop(body) end
    clearPoseHands(body)
    BridgeTask.sitSleep = true
    Bridge.pose = { anim = BridgeTask.SIT_SLEEP_ANIM, seat = true }
    pcall(function() body:setBumpType(BridgeTask.SIT_SLEEP_ANIM) end)
    pcall(function() BridgeMove.sendSit("chairsleep") end)
    Bridge.speakAck("Sleep")
    return true
end

function BridgeTask.sitSleepStop(body)
    body = body or Bridge.body
    local changed = BridgeTask.sitSleep == true
    BridgeTask.sitSleep = nil
    if body ~= nil and BridgeTask.active and BridgeTask.kind == "sit" and BridgeTask.phase == "sit" then
        Bridge.pose = { anim = "SitChair", seat = true }
        pcall(function() body:setBumpType("SitChair") end)
        pcall(function() BridgeMove.sendSit("chair") end)
        Bridge.speakAck("Wake")
    end
    return changed
end

local function beginSitTarget(body, target)
    local obj = target.obj
    if obj == nil then
        pcall(function() obj = getCell():getGridSquare(target.x, target.y, target.z) end)
    end
    BridgeTask.seatTrace = true
    local plan = nil
    if target.ground == true then
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
        if sq == nil then
            BridgeTask.seatTrace = nil
            BridgeTask.info = "sit: no ground square"
            BridgeTask.sitPlan = nil
            BridgeTask.phase = nil
            BridgeTask.sitUp = nil
            BridgeTask.sitSeatNoted = nil
            return BridgeTask.dropTarget(nil, #BridgeTask.queue > 0)
        end
        plan = { ground = true, x = sq:getX(), y = sq:getY(), z = sq:getZ(),
            sx = sq:getX(), sy = sq:getY(), seatX = sq:getX() + 0.5, seatY = sq:getY() + 0.5,
            standX = sq:getX() + 0.5, standY = sq:getY() + 0.5,
            walkX = sq:getX() + 0.5, walkY = sq:getY() + 0.5,
            side = "Front" }
    elseif target.together then
        local info = BridgeTask.seatTogetherInfo(body, obj)
        plan = info ~= nil and info.plan or nil
    else
        plan = BridgeTask.seatPlan(body, obj)
    end
    BridgeTask.seatTrace = nil
    if plan == nil then
        BridgeTask.info = "sit: no seat plan"
        U.log("sit: no plan queue=" .. tostring(#BridgeTask.queue))
        BridgeTask.sitPlan = nil
        BridgeTask.phase = nil
        BridgeTask.sitUp = nil
        BridgeTask.sitSeatNoted = nil
        return BridgeTask.dropTarget(nil, #BridgeTask.queue > 0)
    end
    if BridgeTask.seatTaken(plan, body, target.together) then
        BridgeTask.info = "sit: seat occupied"
        U.log("sit: occupied queue=" .. tostring(#BridgeTask.queue))
        BridgeTask.sitPlan = nil
        BridgeTask.phase = nil
        BridgeTask.sitUp = nil
        BridgeTask.sitSeatNoted = nil
        if #BridgeTask.queue > 0 then return BridgeTask.dropTarget(nil, true) end
        Bridge.speak(target.together and "TogetherNoRoom" or "SitOccupied")
        return BridgeTask.finish()
    end
    BridgeTask.current = target
    BridgeTask.sitPlan = plan
    BridgeTask.sitUp = nil
    BridgeTask.sitAnimSeen = false
    BridgeTask.sitReadWanted = target.read == true
    BridgeTask.sitPathFails = 0
    BridgeTask.sitFailTick = nil
    BridgeTask.sitBestD = nil
    BridgeTask.sitCloseAt = nil
    BridgeTask.sitSeatNoted = false
    BridgeTask.sitFromX, BridgeTask.sitFromY, BridgeTask.sitSlideAt = nil, nil, nil
    if BridgeMove ~= nil then
        BridgeMove.gapWay = nil
        BridgeMove.passFirst = 0
        BridgeMove.passCount = 0
        BridgeMove.noGapUntil = 0
        BridgeMove.edgeSeen = nil
        BridgeMove.edgeLogged = nil
    end
    BridgeTask.layPlan = nil
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layAnim = nil
    BridgeTask.layAnimSeen = false
    BridgeTask.layHintSaid = false
    BridgeTask.layCloseAt = nil
    BridgeTask.layFromX, BridgeTask.layFromY, BridgeTask.laySlideAt = nil, nil, nil
    BridgeTask.phase = "walk"
    BridgeTask.since = Bridge.time
    BridgeTask.progressAt = Bridge.time
    BridgeTask.bestD = nil
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeRoute.state.spot = nil
    BridgeTask.still = 0
    BridgeTask.checkX, BridgeTask.checkY = nil, nil
    BridgeTask.detour = nil
    if BridgeMove ~= nil then
        BridgeMove.forcedWalk = "Walk"
        BridgeMove.blendOverride = BridgeMove.walkBlend or 1.0
    end
    pcall(function()
        local sq = nil
        if plan.obj ~= nil then sq = plan.obj:getSquare() end
        U.log(string.format("sit: seat %s at %s, stand %.2f,%.2f facing %s (engine %s)",
            tostring(sq and (sq:getX() .. "," .. sq:getY()) or "?"), tostring(plan.obj),
            plan.standX, plan.standY, tostring(plan.dir), tostring(plan.engDir)))
    end)
    return true
end

BridgeTask.kinds.sit = {}

function BridgeTask.kinds.sit.available(body)
    return BridgeTask.SIT_ENABLED == 1
end

function BridgeTask.kinds.sit.missing(body)
    return nil
end

function BridgeTask.kinds.sit.update(body)
    if BridgeTask.SIT_ENABLED ~= 1 then return BridgeTask.finish() end

    if BridgeTask.sitPlan ~= nil and BridgeTask.phase ~= nil and BridgeTask.phase ~= "walk"
            and poseFell(body) then
        if Bridge ~= nil and type(Bridge.keepHealth) == "function" then pcall(Bridge.keepHealth, body) end
        if BridgeMove ~= nil and type(BridgeMove.sitFlagOff) == "function" then pcall(BridgeMove.sitFlagOff, body) end
        sitClear(body, BridgeTask.sitPlan)
        BridgeTask.sitPlan = nil
        BridgeTask.sitUp = nil
        BridgeTask.info = "sit: pose fell, released"
        BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
        return BridgeTask.finish()
    end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        if target.together and target.waitPlayer then
            BridgeTask.current = target
            BridgeTask.phase = "waitPlayer"
            BridgeTask.since = Bridge.time
            BridgeTask.info = "sit: waiting for player"
            return true
        end
        return beginSitTarget(body, target)
    end

    if BridgeTask.phase == "waitPlayer" then
        local red = BridgeData.owner()
        local ok = false
        if red ~= nil then
            pcall(function()
                ok = red:isSittingOnFurniture() == true
                    and red:isSitOnFurnitureObject(target.obj) == true
            end)
        end
        if ok then
            return beginSitTarget(body, target)
        end
        if red == nil or Bridge.time - (BridgeTask.since or Bridge.time) > BridgeTask.TOGETHER_WAIT then
            Bridge.speak("TogetherFail")
            return BridgeTask.finish()
        end
        BridgeTask.info = "sit: waiting for player"
        return true
    end

    local plan = BridgeTask.sitPlan
    if plan == nil then return BridgeTask.finish() end
    local phase = BridgeTask.phase or "walk"

    if phase == "walk" then
        local sx, sy = plan.sx, plan.sy
        if sx == nil or sy == nil then
            BridgeTask.info = "sit: no stand square"
            U.log("sit: no stand queue=" .. tostring(#BridgeTask.queue))
            BridgeTask.sitPlan = nil
            BridgeTask.phase = nil
            BridgeTask.sitUp = nil
            BridgeTask.sitSeatNoted = nil
            return BridgeTask.dropTarget(nil, #BridgeTask.queue > 0)
        end
        local standKey = sx .. "," .. sy
        if BridgeTask.badSpots ~= nil and BridgeTask.badSpots[standKey] == true then
            U.log(string.format("sit: stand marked bad %s queue=%d", standKey, #BridgeTask.queue))
            BridgeTask.sitPlan = nil
            BridgeTask.phase = nil
            BridgeTask.sitUp = nil
            BridgeTask.sitSeatNoted = nil
            BridgeTask.sitCloseAt = nil
            return BridgeTask.dropTarget("sit-stand-bad", #BridgeTask.queue > 0)
        end
        local walk, why = BridgeTask.walkTo(body, { x = sx, y = sy, z = plan.z },
            BridgeTask.STOP_DIST, true, true, sitArrivalClear)
        if walk == "unreachable" then
            BridgeTask.info = "sit: no path to seat"
            U.log(string.format("sit: stand unreachable %d,%d reason=%s queue=%d",
                sx, sy, tostring(why), #BridgeTask.queue))
            BridgeTask.sitPlan = nil
            BridgeTask.phase = nil
            BridgeTask.sitUp = nil
            BridgeTask.sitSeatNoted = nil
            BridgeTask.sitCloseAt = nil
            return BridgeTask.dropTarget(why, #BridgeTask.queue > 0)
        end
        local d = sitDist(body:getX(), body:getY(), sx + 0.5, sy + 0.5)
        local bsq, ssq = nil, nil
        pcall(function() bsq = body:getCurrentSquare() end)
        pcall(function() ssq = getCell():getGridSquare(sx, sy, math.floor(plan.z)) end)
        local onStand = bsq ~= nil and ssq ~= nil and bsq == ssq
        local arrive = walk == "arrived"
        if not arrive and d <= 0.75 and onStand then
            BridgeTask.sitCloseAt = BridgeTask.sitCloseAt or Bridge.time
            if (Bridge.time - BridgeTask.sitCloseAt) > 0.5 * K.SECOND then arrive = true end
        elseif not arrive then
            BridgeTask.sitCloseAt = nil
        end
        if arrive then
            local asn = ""
            pcall(function() asn = tostring(body:getActionStateName()) end)
            if asn == "bumped" or asn == "walktoward" or asn == "pathfind" then
                pcall(function() BridgeMove.stopPath(body) end)
                if BridgeMove ~= nil then BridgeMove.moving = false end
                BridgeTask.info = "sit: waiting for " .. asn
                return true
            end
            pcall(function() BridgeMove.stopPath(body) end)
            if BridgeMove ~= nil then BridgeMove.moving = false end
            Bridge.target = nil
            if plan.ground then
                BridgeTask.phase = "floor"
                BridgeTask.since = Bridge.time
                BridgeTask.sitAnimSeen = false
                sitApplyGround(body, plan)
                Bridge.speakAck("Sit")
                return true
            end
            BridgeTask.phase = "down"
            BridgeTask.since = Bridge.time
            BridgeTask.sitAnimSeen = false
            if sitApplyDown(body, plan) == false then
                BridgeTask.info = "sit: stand blocked"
                BridgeTask.phase = nil
                BridgeTask.sitPlan = nil
                BridgeTask.sitCloseAt = nil
                BridgeTask.sitUp = nil
                BridgeTask.sitSeatNoted = nil
                return BridgeTask.dropTarget("sit-stand-blocked", #BridgeTask.queue > 0)
            end
            Bridge.speakAck("Sit")
            if BridgeTask.current ~= nil and BridgeTask.current.together and BridgeTask.current.playerAfter then
                BridgeTask.current.playerAfter = false
                local freeObj = BridgeTask.seatFreeObject(body, plan)
                pcall(function()
                    local playerObj = BridgeData.owner()
                    if playerObj ~= nil and freeObj ~= nil and ISPathFindAction ~= nil
                            and type(ISWorldObjectContextMenu.onRestPathFound) == "function" then
                        local action = ISPathFindAction:pathToSitOnFurniture(playerObj, freeObj, false)
                        action:setOnComplete(ISWorldObjectContextMenu.onRestPathFound, playerObj, action)
                        action:setOnFail(ISWorldObjectContextMenu.onRestPathFailed, playerObj, freeObj, action)
                        ISTimedActionQueue.add(action)
                    elseif type(ISWorldObjectContextMenu.onRest) == "function" then
                        ISWorldObjectContextMenu.onRest(BridgeTask.current.obj, 0)
                    end
                end)
            end
            return true
        end
        BridgeTask.info = "sit: walking to seat"
        return true
    end

    if phase == "down" then
        local asn = ""
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if not BridgeTask.sitAnimSeen and (asn == "walktoward" or asn == "pathfind") then
            BridgeTask.sitWaitTicks = (BridgeTask.sitWaitTicks or 0) + 1
            if BridgeTask.sitWaitTicks <= 120 then
                BridgeTask.since = Bridge.time
                BridgeTask.sitSlideAt = Bridge.time
                BridgeTask.info = "sit: waiting for " .. asn
                return true
            end
        end
        BridgeTask.sitWaitTicks = nil
        local dur = 0.9 * K.SECOND
        local t = (Bridge.time - (BridgeTask.sitSlideAt or BridgeTask.since or Bridge.time)) * U.ffMult() / dur
        if t > 1 then t = 1 end
        local e = t * t * (3 - 2 * t)
        local fromX = BridgeTask.sitFromX or plan.standX
        local fromY = BridgeTask.sitFromY or plan.standY
        local nx = fromX + (plan.seatX - fromX) * e
        local ny = fromY + (plan.seatY - fromY) * e
        pcall(function() body:setX(nx) body:setY(ny) body:setLastX(nx) body:setLastY(ny) end)
        local face = sitFaceOf(plan.side, plan.dir)
        pcall(function() if face ~= nil then body:faceDirection(face) end end)

        local bump, fin, asn = "", false, ""
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if asn == "bumped" and bump == "SitChairDown" then BridgeTask.sitAnimSeen = true end
        if not BridgeTask.sitAnimSeen and asn == "idle" then
            BridgeTask.sitRearmAt = (BridgeTask.sitRearmAt or 0)
            if BridgeTask.sitRearmAt < Bridge.time then
                BridgeTask.sitRearmAt = Bridge.time + 0.25 * K.SECOND
                pcall(function() body:setVariable("BumpAnimFinished", false) end)
                pcall(function() body:setBumpType("") end)
                pcall(function() body:setBumpType("SitChairDown") end)
                U.log("sit: down clip stuck in idle, re-issued")
            end
        end
        local clipDone = BridgeTask.sitAnimSeen and (fin or bump ~= "SitChairDown")
        local timedOut = (Bridge.time - (BridgeTask.since or Bridge.time)) * U.ffMult() > BridgeTask.SIT_ANIM_MAX
        if timedOut and not BridgeTask.sitAnimSeen then
            U.log("sit: down clip never played, aborting")
            sitClear(body, plan)
            return BridgeTask.finish()
        end
        if (clipDone and t >= 1) or timedOut then
            pcall(function()
                body:setX(plan.seatX) body:setY(plan.seatY)
                body:setLastX(plan.seatX) body:setLastY(plan.seatY)
            end)
            pcall(function()
                local wsq = getCell():getGridSquare(math.floor(plan.seatX), math.floor(plan.seatY), math.floor(plan.z))
                if wsq ~= nil then body:setCurrent(wsq) end
            end)
            BridgeTask.phase = "sit"
            BridgeTask.since = Bridge.time
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType("SitChair") end)
            Bridge.pose = { anim = "SitChair", seat = true }
            pcall(function() BridgeMove.sendSit("chair") end)
            U.log("sit: seated")
            if BridgeTask.sitSeatNoted ~= true then
                BridgeTask.sitSeatNoted = true
                BridgeTask.failCount = 0
                BridgeTask.blockedReason = nil
                local nx, ny, nz = target.x, target.y, target.z
                if nx == nil then
                    pcall(function()
                        local q = plan.obj:getSquare()
                        if q ~= nil then nx, ny, nz = q:getX(), q:getY(), q:getZ() end
                    end)
                end
                pcall(function()
                    if BridgeChores ~= nil and type(BridgeChores.noteSeat) == "function" then
                        BridgeChores.noteSeat(nx, ny, nz)
                    end
                end)
            end
            if BridgeTask.sitReadWanted then BridgeTask.sitReadStart(body) end
        end
        BridgeTask.info = "sit: sitting down"
        return true
    end

    if phase == "sit" then
        pcall(function() body:setVariable("SitOnFurnitureStarted", true) end)
        local readAnim = BridgeTask.sitRead and BridgeTask.SIT_READ_ANIM
            or (BridgeTask.sitSleep and BridgeTask.SIT_SLEEP_ANIM or "SitChair")
        pcall(function() if tostring(body:getBumpType()) ~= readAnim then body:setBumpType(readAnim) end end)
        rearmPoseBump(body, readAnim, "sitRearmAt")
        Bridge.pose = { anim = readAnim, seat = true }
        if BridgeTask.sitRead then
            local held = nil
            pcall(function() held = body:getSecondaryHandItem() end)
            if held == nil and BridgeTask.sitBook ~= nil then
                pcall(function() body:setSecondaryHandItem(BridgeTask.sitBook) end)
            end
            if Bridge.time >= (BridgeTask.sitPageAt or 0) then
                if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
                    pcall(function() BridgeSound.sfx(body, "PageFlipBook") end)
                end
                BridgeTask.sitPageAt = Bridge.time + 12 * 60 + ZombRand(15 * 60)
            end
        end
        local face = sitFaceOf(plan.side, plan.dir)
        pcall(function() if face ~= nil then body:faceDirection(face) end end)
        local d = sitDist(body:getX(), body:getY(), plan.seatX, plan.seatY)
        if d > BridgeTask.SIT_SETTLE then
            pcall(function()
                body:setX(plan.seatX) body:setY(plan.seatY)
                body:setLastX(plan.seatX) body:setLastY(plan.seatY)
            end)
        end
        pcall(function()
            if BridgeFight ~= nil and BridgeFight.rest ~= nil then BridgeFight.rest(false, true) end
        end)
        if BridgeTask.sitUp then
            BridgeTask.sitUp = nil
            BridgeTask.sitReadStop(body)
            BridgeTask.sitSleep = nil
            BridgeTask.phase = "up"
            BridgeTask.since = Bridge.time
            BridgeTask.sitAnimSeen = false
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType("SitChairUp") end)
            Bridge.pose = { anim = "SitChairUp", seat = true }
            pcall(function() BridgeMove.sendSit(nil) end)
            Bridge.speakAck("StandUp")
            return true
        end
        BridgeTask.info = BridgeTask.sitRead and "sitting (reading)" or "sitting"
        return true
    end

    if phase == "floor" then
        local anim = "Sit"
        pcall(function() if tostring(body:getBumpType()) ~= anim then body:setBumpType(anim) end end)
        rearmPoseBump(body, anim, "sitRearmAt")
        Bridge.pose = { anim = anim, seat = true }
        if BridgeTask.sitUp then
            BridgeTask.sitUp = nil
            BridgeTask.phase = "floorUp"
            BridgeTask.since = Bridge.time
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType("") end)
            Bridge.pose = nil
            pcall(function() BridgeMove.sendSit(nil) end)
            Bridge.speakAck("StandUp")
            return true
        end
        BridgeTask.info = "sitting on the ground"
        return true
    end

    if phase == "floorUp" then
        sitClear(body, plan)
        return BridgeTask.finish()
    end

    if phase == "up" then
        local dur = 0.9 * K.SECOND
        local t = (Bridge.time - (BridgeTask.since or Bridge.time)) * U.ffMult() / dur
        if t > 1 then t = 1 end
        local e = t * t * (3 - 2 * t)
        local nx = plan.seatX + (plan.standX - plan.seatX) * e
        local ny = plan.seatY + (plan.standY - plan.seatY) * e
        pcall(function() body:setX(nx) body:setY(ny) body:setLastX(nx) body:setLastY(ny) end)
        local bump, fin = "", false
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        if bump == "SitChairUp" then BridgeTask.sitAnimSeen = true end
        local clipDone = BridgeTask.sitAnimSeen and (fin or bump ~= "SitChairUp")
        if (clipDone and t >= 1) or (Bridge.time - (BridgeTask.since or Bridge.time)) * U.ffMult() > BridgeTask.SIT_ANIM_MAX then
            sitClear(body, plan)
            return BridgeTask.finish()
        end
        BridgeTask.info = "sit: standing up"
        return true
    end

    BridgeTask.phase = "walk"
    return true
end

function BridgeTask.kinds.sit.leave(body)
    if BridgeMove ~= nil then BridgeMove.noClimb = false end
    sitClear(body, BridgeTask.sitPlan)
    BridgeTask.sitPlan = nil
    BridgeTask.sitUp = nil
    BridgeTask.sitSeatNoted = nil
    BridgeTask.sitSleep = nil
    BridgeTask.sitRearmAt = nil
end

function BridgeTask.readFrac()
    local nowH = nil
    pcall(function() nowH = getGameTime():getWorldAgeHours() end)
    if nowH ~= nil and BridgeTask.readStartH ~= nil and BridgeTask.readSpanH ~= nil then
        local span = BridgeTask.readSpanH
        if span <= 0 then return 1 end
        local frac = (nowH - BridgeTask.readStartH) / span
        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        return frac
    end
    if BridgeTask.readTickStart ~= nil and BridgeTask.readTickSpan ~= nil then
        local span = BridgeTask.readTickSpan
        if span <= 0 then return 1 end
        local frac = (Bridge.time - BridgeTask.readTickStart) * U.ffMult() / span
        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        return frac
    end
    return nil
end

function BridgeTask.readSpanHours(book, seated)
    local pages = 5
    if book ~= nil and type(book.getNumberOfPages) == "function" then
        pcall(function() if book:getNumberOfPages() > 0 then pages = book:getNumberOfPages() end end)
    end
    local mpp = 2.0
    pcall(function()
        local opt = getSandboxOptions():getOptionByName("MinutesPerPage")
        if opt ~= nil then mpp = tonumber(opt:getValue()) or 2.0 end
    end)
    if mpp < 0 then mpp = 2.0 end
    local hours = pages * mpp / 60
    if seated then hours = hours * 0.9 end
    if hours < 1 / 60 then hours = 1 / 60 end
    return hours
end

function BridgeTask.readHasBook(body, book)
    if book == nil then return false end
    local ok = false
    pcall(function() ok = U.ownedByBody(body, book) end)
    return ok
end

function BridgeTask.readFindChair(body)
    local best, bestD = nil, nil
    local px, py, pz = body:getX(), body:getY(), body:getZ()
    local r = BridgeTask.READ_CHAIR_RADIUS
    local cell = getCell()
    if cell == nil then return nil end
    local z = math.floor(pz)
    local minX, minY = math.floor(px - r), math.floor(py - r)
    local maxX, maxY = math.floor(px + r), math.floor(py + r)
    BridgeTask.seatTrace = true
    for x = minX, maxX do
        for y = minY, maxY do
            local sq = cell:getGridSquare(x, y, z)
            if sq ~= nil then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local obj = objs:get(i)
                    if BridgeTask.seatIsSeat(obj) then
                        local plan = BridgeTask.seatPlan(body, obj)
                        if plan ~= nil and not BridgeTask.seatTaken(plan, body, false) then
                            local dx, dy = (sq:getX() + 0.5) - px, (sq:getY() + 0.5) - py
                            local d = dx * dx + dy * dy
                            if bestD == nil or d < bestD then bestD = d; best = plan end
                        end
                    end
                end
            end
        end
    end
    BridgeTask.seatTrace = nil
    return best
end

function BridgeTask.readBegin(body, book, posture)
    local primary = nil
    pcall(function() primary = body:getPrimaryHandItem() end)
    if primary ~= nil and BridgeWeapon ~= nil and type(BridgeWeapon.putAway) == "function" then
        pcall(function() BridgeWeapon.putAway(body) end)
    end
    if posture ~= "chair" then
        pcall(function() if BridgeMove ~= nil then BridgeMove.stopPath(body) end end)
        if BridgeMove ~= nil then BridgeMove.moving = false end
        clearPoseHands(body)
    end
    local prop = nil
    local ok, item = pcall(instanceItem, BridgeTask.READ_PROP)
    if ok and item ~= nil then
        pcall(function() body:setSecondaryHandItem(item) end)
        prop = item
    end
    BridgeTask.readProp = prop
    local anim = BridgeTask.STAND_READ_ANIM
    if posture == "chair" then anim = BridgeTask.SIT_READ_ANIM
    elseif posture == "ground" then anim = BridgeTask.SIT_GROUND_READ_ANIM end
    BridgeTask.readAnim = anim
    Bridge.pose = { anim = anim, seat = (posture == "chair") }
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    pcall(function() body:setBumpType(anim) end)
    if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
        pcall(function() BridgeSound.sfx(body, "OpenBook") end)
    end
    BridgeTask.readSoundAt = Bridge.time + 12 * 60
end

function BridgeTask.readApplyMult(book, frac)
    if BridgeSkills == nil or type(BridgeSkills.bookInfo) ~= "function" then return end
    local info = nil
    pcall(function() info = BridgeSkills.bookInfo(book) end)
    if info == nil or info.key == nil then return end
    local readPercent = frac * 100
    if readPercent > 100 then readPercent = 100 end
    local mult = math.floor(readPercent / 10) * (info.mult / 10)
    if mult <= 0 then return end
    local rec = Bridge.store
    if rec == nil then return end
    local b = BridgeData.bookXpOf(rec)
    local cur = b[info.key]
    if cur == nil or (tonumber(cur.m) or 0) < mult then
        b[info.key] = { m = mult, max = info.maxLevel }
        if BridgeSkills ~= nil then BridgeSkills.dirty = true end
        if Bridge.mp and type(BridgeSkills.flush) == "function" then pcall(BridgeSkills.flush) end
    end
end

function BridgeTask.readInfoOf(book)
    local info = nil
    if BridgeSkills ~= nil then
        if type(BridgeSkills.readInfo) == "function" then
            pcall(function() info = BridgeSkills.readInfo(book) end)
        elseif type(BridgeSkills.bookInfo) == "function" then
            pcall(function() info = BridgeSkills.bookInfo(book) end)
        end
    end
    return info
end

function BridgeTask.readWriteProgress(readPages, done)
    if BridgeTask.readKey == nil then return end
    local rec = Bridge.store
    if rec == nil then return end
    local books = BridgeData.booksReadOf(rec)
    if books == nil then return end
    local at = 0
    pcall(function() at = getGameTime():getWorldAgeHours() end)
    local prev = books[BridgeTask.readKey]
    local p = math.floor(tonumber(readPages) or 0)
    local d = done == true or (prev ~= nil and prev.done == true)
    books[BridgeTask.readKey] = { p = p, at = tonumber(at) or 0, done = d }
    if BridgeSkills ~= nil then BridgeSkills.dirty = true end
    print(string.format("[BridgeTask] read write key=%s p=%d done=%s", tostring(BridgeTask.readKey), p, tostring(d)))
end

function BridgeTask.readSayLine()
    local cat = BridgeTask.readCategory
    if cat == nil then return end
    local fav = nil
    pcall(function() fav = BridgeData.favBookOf(Bridge.store) end)
    local event = (fav ~= nil and cat == fav) and "ReadFavorite" or ("ReadProgress_" .. cat)
    if BridgeMoments ~= nil and type(BridgeMoments.say) == "function" then
        pcall(function() BridgeMoments.say(event, 0, true, "ReadProgress", "foot") end)
    end
end

function BridgeTask.readStartReading(body, book, posture)
    BridgeTask.readPosture = posture
    BridgeTask.readPhase = "read"
    local info = BridgeTask.readInfoOf(book)
    BridgeTask.readKind = (info ~= nil and info.kind == "lit") and "lit" or "skill"
    BridgeTask.readCategory = info ~= nil and info.category or nil
    if BridgeTask.readKind == "skill" then BridgeTask.readCategory = "skill" end
    BridgeTask.readKey = info ~= nil and info.key or nil
    BridgeTask.readShort = (BridgeSkills ~= nil and type(BridgeSkills.isShort) == "function")
        and BridgeSkills.isShort(info) or false
    BridgeTask.readSayAt = nil
    BridgeTask.readSayCount = 0
    BridgeTask.readStartH = nil
    pcall(function() BridgeTask.readStartH = getGameTime():getWorldAgeHours() end)
    BridgeTask.readSpanH = BridgeTask.readSpanHours(book, posture == "chair")
    BridgeTask.readTickStart = Bridge.time
    BridgeTask.readTickSpan = BridgeTask.readSpanH * 3600
    BridgeTask.readPages = 0
    if type(book.getNumberOfPages) == "function" then
        pcall(function() BridgeTask.readPages = book:getNumberOfPages() end)
    end
    if BridgeTask.readPages == nil or BridgeTask.readPages < 1 then
        BridgeTask.readPages = 1
        if book.setNumberOfPages ~= nil then
            pcall(function() book:setNumberOfPages(1) end)
        end
    end
    BridgeTask.readMilestone = 0
    BridgeTask.readBegin(body, book, posture)
    if posture == "chair" and BridgeMove ~= nil then
        pcall(function() BridgeMove.sendSit("chair") end)
    end
    BridgeTask.info = "read: " .. posture
    print(string.format("[BridgeTask] read start kind=%s key=%s cat=%s pages=%d short=%s",
        tostring(BridgeTask.readKind), tostring(BridgeTask.readKey), tostring(BridgeTask.readCategory),
        tonumber(BridgeTask.readPages) or 0, tostring(BridgeTask.readShort)))
end

BridgeTask.kinds.gift = {}

function BridgeTask.kinds.gift.available(body)
    return true
end

function BridgeTask.kinds.gift.missing(body)
    return nil
end

function BridgeTask.kinds.gift.update(body)
    local g = BridgeTask.gift
    if g == nil or g.item == nil then return BridgeTask.finish() end
    local owned = false
    pcall(function() owned = U.ownedByBody(body, g.item) == true end)
    if not owned then
        BridgeTask.info = "gift: item not hers"
        return BridgeTask.finish()
    end
    pcall(function() BridgeSocial.received(g.item, "gift") end)
    if BridgeInventory ~= nil and type(BridgeInventory.giftHanded) == "function" then
        pcall(BridgeInventory.giftHanded, body, nil)
    end
    BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
    BridgeTask.info = "gift done"
    return BridgeTask.finish()
end

function BridgeTask.kinds.gift.leave(body)
    BridgeTask.gift = nil
end

BridgeTask.kinds.read = {}

function BridgeTask.kinds.read.available(body)
    return true
end

function BridgeTask.kinds.read.missing(body)
    return nil
end

function BridgeTask.kinds.read.update(body)
    if BridgeTask.readBook == nil then
        local target = table.remove(BridgeTask.queue, 1)
        if target == nil then return BridgeTask.finish() end
        BridgeTask.current = target
        BridgeTask.readBook = target.item
        BridgeTask.readSrc = nil
        BridgeTask.readPhase = "pick"
    end
    local book = BridgeTask.readBook
    if book == nil then return BridgeTask.finish() end
    local phase = BridgeTask.readPhase or "pick"
    if phase ~= "fetch" and phase ~= "return" and not BridgeTask.readHasBook(body, book) then
        if BridgeTask.chore ~= true then Bridge.speak("ReadRejectGone") end
        BridgeTask.info = "read: book gone"
        return BridgeTask.finish()
    end
    if phase == "pick" then
        local info = BridgeTask.readInfoOf(book)
        if info == nil then
            BridgeTask.info = "read: not readable"
            return BridgeTask.finish()
        end
        if info.status == "read" then
            if not BridgeTask.readRejected then
                BridgeTask.readRejected = true
                if BridgeTask.chore ~= true then Bridge.speak("ReadRejectAlready") end
            end
            BridgeTask.info = "read: already read"
            return BridgeTask.finish()
        end
        if info.status == "too_hard" then
            if BridgeTask.chore ~= true then Bridge.speak("ReadRejectTooHard") end
            BridgeTask.info = "read: too hard"
            return BridgeTask.finish()
        end
        if info.status == "obsolete" then
            if BridgeTask.chore ~= true then Bridge.speak("ReadRejectObsolete") end
            BridgeTask.info = "read: obsolete"
            return BridgeTask.finish()
        end
        local veh = nil
        pcall(function() veh = body:getVehicle() end)
        if veh ~= nil then
            if BridgeTask.chore ~= true then Bridge.speak("ReadRejectVehicle") end
            BridgeTask.info = "read: in vehicle"
            return BridgeTask.finish()
        end
        local dark = false
        if BridgeLight ~= nil and type(BridgeLight.at) == "function" then
            local e = nil
            pcall(function() e = BridgeLight.at(body) end)
            if e ~= nil and e.dark == true then dark = true end
        end
        if dark then
            if BridgeTask.chore ~= true then Bridge.speak("ReadRejectDark") end
            BridgeTask.info = "read: too dark"
            return BridgeTask.finish()
        end
        if BridgeSkills ~= nil and type(BridgeSkills.isShort) == "function" and BridgeSkills.isShort(info) then
            BridgeTask.readStartReading(body, book, "stand")
            return true
        end
        if BridgeTask.isSeated(body) then
            BridgeTask.readPosture = "chair"
            BridgeTask.readChairPlan = BridgeTask.sitPlan
            BridgeTask.readStartReading(body, book, "chair")
            return true
        end
        if not BridgeTask.readChairTried then
            local plan = BridgeTask.readFindChair(body)
            if plan ~= nil then
                BridgeTask.readChairTried = true
                BridgeTask.readPosture = "chair"
                BridgeTask.readChairPlan = plan
                BridgeTask.readPhase = "walk"
                BridgeTask.since = Bridge.time
                BridgeTask.info = "read: walking to chair"
                return true
            end
        end
        local posture = BridgeTask.GROUND_READ_AVAILABLE and "ground" or "stand"
        BridgeTask.readStartReading(body, book, posture)
        return true
    end
    if phase == "walk" then
        local plan = BridgeTask.readChairPlan
        if plan == nil or plan.sx == nil or plan.sy == nil then
            BridgeTask.readChairPlan = nil
            BridgeTask.readPhase = "pick"
            return true
        end
        local walk, why = BridgeTask.walkTo(body, { x = plan.sx, y = plan.sy, z = plan.z or math.floor(body:getZ()) },
            BridgeTask.STOP_DIST, true, true, sitArrivalClear)
        if walk == "unreachable" then
            BridgeTask.readChairPlan = nil
            BridgeTask.readPhase = "pick"
            return true
        end
        if walk == "arrived" then
            local asn = ""
            pcall(function() asn = tostring(body:getActionStateName()) end)
            if asn == "bumped" or asn == "walktoward" or asn == "pathfind" then
                pcall(function() BridgeMove.stopPath(body) end)
                if BridgeMove ~= nil then BridgeMove.moving = false end
                BridgeTask.info = "read: waiting for " .. asn
                return true
            end
            pcall(function() BridgeMove.stopPath(body) end)
            if BridgeMove ~= nil then BridgeMove.moving = false end
            BridgeTask.readPhase = "down"
            BridgeTask.since = Bridge.time
            BridgeTask.readAnimSeen = false
            if sitApplyDown(body, plan) == false then
                BridgeTask.readChairPlan = nil
                BridgeTask.readPhase = "pick"
                return true
            end
        end
        return true
    end
    if phase == "down" then
        local plan = BridgeTask.readChairPlan
        if plan == nil then
            BridgeTask.readPhase = "pick"
            return true
        end
        local asn = ""
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if not BridgeTask.readAnimSeen and (asn == "walktoward" or asn == "pathfind") then
            BridgeTask.readWaitTicks = (BridgeTask.readWaitTicks or 0) + 1
            if BridgeTask.readWaitTicks <= 120 then
                BridgeTask.since = Bridge.time
                BridgeTask.sitSlideAt = Bridge.time
                BridgeTask.info = "read: waiting for " .. asn
                return true
            end
        end
        BridgeTask.readWaitTicks = nil
        local dur = 0.9 * K.SECOND
        local t = (Bridge.time - (BridgeTask.sitSlideAt or BridgeTask.since or Bridge.time)) * U.ffMult() / dur
        if t > 1 then t = 1 end
        local e = t * t * (3 - 2 * t)
        local fromX = BridgeTask.sitFromX or plan.standX
        local fromY = BridgeTask.sitFromY or plan.standY
        local nx = fromX + (plan.seatX - fromX) * e
        local ny = fromY + (plan.seatY - fromY) * e
        pcall(function() body:setX(nx) body:setY(ny) body:setLastX(nx) body:setLastY(ny) end)
        local face = sitFaceOf(plan.side, plan.dir)
        pcall(function() if face ~= nil then body:faceDirection(face) end end)
        local bump, fin, asn = "", false, ""
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if asn == "bumped" and bump == "SitChairDown" then BridgeTask.readAnimSeen = true end
        if not BridgeTask.readAnimSeen and asn == "idle" then
            BridgeTask.readRearmAt = (BridgeTask.readRearmAt or 0)
            if BridgeTask.readRearmAt < Bridge.time then
                BridgeTask.readRearmAt = Bridge.time + 0.25 * K.SECOND
                pcall(function() body:setVariable("BumpAnimFinished", false) end)
                pcall(function() body:setBumpType("") end)
                pcall(function() body:setBumpType("SitChairDown") end)
                U.log("read: down clip stuck in idle, re-issued")
            end
        end
        local clipDone = BridgeTask.readAnimSeen and (fin or bump ~= "SitChairDown")
        local timedOut = (Bridge.time - (BridgeTask.since or Bridge.time)) * U.ffMult() > BridgeTask.SIT_ANIM_MAX
        if timedOut and not BridgeTask.readAnimSeen then
            U.log("read: down clip never played, aborting")
            sitClear(body, plan)
            BridgeTask.readChairPlan = nil
            Bridge.pose = nil
            pcall(function() BridgeMove.sendSit(nil) end)
            return BridgeTask.finish()
        end
        if (clipDone and t >= 1) or timedOut then
            pcall(function()
                body:setX(plan.seatX) body:setY(plan.seatY)
                body:setLastX(plan.seatX) body:setLastY(plan.seatY)
            end)
            pcall(function()
                local wsq = getCell():getGridSquare(math.floor(plan.seatX), math.floor(plan.seatY), math.floor(plan.z))
                if wsq ~= nil then body:setCurrent(wsq) end
            end)
            BridgeTask.readStartReading(body, book, "chair")
        end
        BridgeTask.info = "read: sitting down"
        return true
    end
    if phase == "read" then
        local posture = BridgeTask.readPosture or "stand"
        local anim = BridgeTask.readAnim or BridgeTask.STAND_READ_ANIM
        if posture == "chair" then
            local plan = BridgeTask.readChairPlan
            pcall(function()
                body:setCollidable(false)
                body:setSittingOnFurniture(true)
                if plan ~= nil and plan.obj ~= nil then
                    body:setSitOnFurnitureObject(plan.obj)
                    plan.obj:setSatChair(true)
                end
                body:setVariable("SitOnFurnitureDirection", "Front")
                body:setVariable("SitOnFurnitureStarted", true)
            end)
            Bridge.pose = { anim = anim, seat = true }
            if plan ~= nil and plan.seatX ~= nil and plan.seatY ~= nil then
                local d = sitDist(body:getX(), body:getY(), plan.seatX, plan.seatY)
                if d > BridgeTask.SIT_SETTLE then
                    pcall(function()
                        body:setX(plan.seatX) body:setY(plan.seatY)
                        body:setLastX(plan.seatX) body:setLastY(plan.seatY)
                    end)
                end
            end
        else
            Bridge.pose = { anim = anim }
        end
        pcall(function() if tostring(body:getBumpType()) ~= anim then body:setBumpType(anim) end end)
        rearmPoseBump(body, anim, "readRearmAt")
        if BridgeTask.readProp ~= nil then
            local held = nil
            pcall(function() held = body:getSecondaryHandItem() end)
            if held == nil then pcall(function() body:setSecondaryHandItem(BridgeTask.readProp) end) end
        end
        if Bridge.time >= (BridgeTask.readSoundAt or 0) then
            if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
                pcall(function() BridgeSound.sfx(body, "PageFlipBook") end)
            end
            BridgeTask.readSoundAt = Bridge.time + 12 * 60 + ZombRand(15 * 60)
        end
        local frac = BridgeTask.readFrac()
        if frac == nil then frac = 0 end
        local pages = BridgeTask.readPages or 0
        local milestone = math.floor(frac * 10)
        if milestone > (BridgeTask.readMilestone or 0) then
            BridgeTask.readMilestone = milestone
            local readPages = math.floor(pages * frac)
            if type(book.setAlreadyReadPages) == "function" then
                pcall(function() book:setAlreadyReadPages(readPages) end)
            end
            pcall(function() Bridge.itemsChanged() end)
            if BridgeTask.readKind == "skill" then
                BridgeTask.readApplyMult(book, frac)
            else
                BridgeTask.readWriteProgress(readPages)
            end
        end
        if not BridgeTask.readShort and (BridgeTask.readSayCount or 0) < 4 and frac < 0.85 then
            if BridgeTask.readSayAt == nil then
                BridgeTask.readSayAt = Bridge.time + (3 * 60 + ZombRand(2 * 60)) / math.max(1, U.ffMult())
            elseif Bridge.time >= BridgeTask.readSayAt then
                BridgeTask.readSayCount = (BridgeTask.readSayCount or 0) + 1
                BridgeTask.readSayAt = Bridge.time + (3 * 60 + ZombRand(2 * 60)) / math.max(1, U.ffMult())
                BridgeTask.readSayLine()
            end
        end
        if frac >= 1 then
            if type(book.setAlreadyReadPages) == "function" then
                pcall(function() book:setAlreadyReadPages(pages) end)
            end
            pcall(function() Bridge.itemsChanged() end)
            if BridgeTask.readKind == "skill" then
                BridgeTask.readApplyMult(book, 1)
            else
                BridgeTask.readWriteProgress(pages, true)
            end
            print(string.format("[BridgeTask] read done key=%s kind=%s pages=%d",
                tostring(BridgeTask.readKey), tostring(BridgeTask.readKind), tonumber(pages) or 0))
            if not BridgeTask.readSaidDone then
                BridgeTask.readSaidDone = true
                if BridgeTask.chore ~= true then
                    Bridge.speak(BridgeTask.readKind == "skill" and "ReadDoneSkill" or "ReadDone")
                end
            end
            BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
            return BridgeTask.finish()
        end
        BridgeTask.info = "read: " .. posture .. " " .. tostring(math.floor(frac * 100)) .. "%"
        return true
    end
    BridgeTask.readPhase = "pick"
    return true
end

function BridgeTask.kinds.read.leave(body)
    if BridgeTask.readProp ~= nil and body ~= nil then
        pcall(function()
            if body:getSecondaryHandItem() == BridgeTask.readProp then body:setSecondaryHandItem(nil) end
        end)
    end
    BridgeTask.readProp = nil
    BridgeTask.readRearmAt = nil
    if BridgeTask.readPosture == "chair" then
        sitClear(body, BridgeTask.readChairPlan)
    else
        if body ~= nil then pcall(function() body:setBumpType("") end) end
        Bridge.pose = nil
        if BridgeMove ~= nil then pcall(function() BridgeMove.sendSit(nil) end) end
    end
    if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" and body ~= nil then
        pcall(function() BridgeSound.sfx(body, "CloseBook") end)
    end
    BridgeTask.readBook = nil
    BridgeTask.readPosture = nil
    BridgeTask.readPhase = nil
    BridgeTask.readSrc = nil
    BridgeTask.readSrcX, BridgeTask.readSrcY, BridgeTask.readSrcZ = nil, nil, nil
    BridgeTask.readFetchTries = nil
    BridgeTask.readReturnTries = nil
    BridgeTask.readReturnAt = nil
    BridgeTask.readReturnAct = nil
    BridgeTask.readChairPlan = nil
    BridgeTask.readChairTried = nil
    BridgeTask.readAnim = nil
    BridgeTask.readProp = nil
    BridgeTask.readStartH = nil
    BridgeTask.readSpanH = nil
    BridgeTask.readTickStart = nil
    BridgeTask.readTickSpan = nil
    BridgeTask.readPages = nil
    BridgeTask.readMilestone = nil
    BridgeTask.readSoundAt = nil
    BridgeTask.readAnimSeen = nil
    BridgeTask.readKind = nil
    BridgeTask.readCategory = nil
    BridgeTask.readKey = nil
    BridgeTask.readShort = nil
    BridgeTask.readSayAt = nil
    BridgeTask.readSayCount = nil
    BridgeTask.readSaidStart = nil
    BridgeTask.readSaidBegin = nil
    BridgeTask.readSaidDone = nil
    BridgeTask.readRejected = nil
    BridgeTask.seatTrace = nil
end

function U.placeAt(body, x, y, z)
    pcall(function()
        body:setX(x) body:setY(y)
        if z ~= nil then body:setZ(z) end
        body:setLastX(x) body:setLastY(y)
        if z ~= nil then body:setLastZ(z) end
        body:setCurrentSquareFromPosition(x, y, z or body:getZ())
        body:setMovingSquareNow()
    end)
end

local function bedJoin(body, plan)
    if body == nil or plan == nil or plan.obj == nil then return end
    if plan.seating == true then return end
    local face = nil
    pcall(function() face = sitFaceOf(plan.side or "Front", plan.dir or plan.facing or "S") end)
    if face == nil then pcall(function() face = bedDirOf(plan.facing or "S") end) end
    local ok = false
    pcall(function()
        body:setSitOnFurnitureObject(plan.obj)
        if face ~= nil then body:setSitOnFurnitureDirection(face) end
        ok = true
    end)
    if not ok then return end
    pcall(function() plan.obj:setSatChair(true) end)
    pcall(function() body:setSittingOnFurniture(true) end)
    pcall(function() body:setVariable("SitOnFurnitureDirection", plan.side or "Front") end)
    pcall(function() body:setVariable("SitOnFurnitureStarted", true) end)
end

local function bedUnjoin(body, plan)
    if body ~= nil then
        pcall(function()
            body:setSittingOnFurniture(false)
            body:setSitOnFurnitureObject(nil)
        end)
        pcall(function() body:clearVariable("SitOnFurnitureDirection") end)
        pcall(function() body:clearVariable("SitOnFurnitureStarted") end)
    end
    if plan ~= nil and plan.obj ~= nil then pcall(function() plan.obj:setSatChair(false) end) end
end

local function lieAt(body, plan)
    pcall(function()
        body:setX(plan.lieX or plan.seatX)
        body:setY(plan.lieY or plan.seatY)
        body:setZ(plan.z)
        body:setLastX(plan.lieX or plan.seatX)
        body:setLastY(plan.lieY or plan.seatY)
        body:setLastZ(plan.z)
    end)
    pcall(function() body:faceLocationF(plan.faceX, plan.faceY) end)
end

local function layAnimFor(plan, sleep)
    if plan ~= nil and plan.floor == true then
        return sleep and BridgeTask.FLOOR_LAY_ASLEEP or BridgeTask.FLOOR_LAY_AWAKE
    end
    return sleep and BridgeTask.LAY_ASLEEP or BridgeTask.LAY_AWAKE
end

local function bedApplyDown(body, plan)
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeMove ~= nil then BridgeMove.moving = false end
    U.placeAt(body, plan.standX, plan.standY, plan.z)
    clearPoseHands(body)
    bedJoin(body, plan)
    BridgeTask.layFromX, BridgeTask.layFromY = plan.standX, plan.standY
    BridgeTask.laySlideAt = Bridge.time
    pcall(function() body:setCollidable(false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
end

local function bedClear(body, plan)
    bedUnjoin(body, plan)
    if body ~= nil then
        pcall(function() body:setCollidable(true) end)
        pcall(function()
            local b = tostring(body:getBumpType())
            if b == BridgeTask.LAY_AWAKE or b == BridgeTask.LAY_ASLEEP
                or b == BridgeTask.FLOOR_LAY_AWAKE or b == BridgeTask.FLOOR_LAY_ASLEEP then
                body:setBumpType("")
            end
        end)
        if plan ~= nil and plan.sx ~= nil and plan.sy ~= nil then
            pcall(function()
                U.placeAt(body, plan.sx + 0.5, plan.sy + 0.5, plan.z)
            end)
        end
    end
    Bridge.pose = nil
    if BridgeMove ~= nil then pcall(BridgeMove.sendSit, nil) end
end

function BridgeTask.isLying(body)
    body = body or Bridge.body
    if BridgeTask.active and BridgeTask.kind == "lay" and BridgeTask.phase == "lie" then return true end
    if body == nil then return false end
    local bump = ""
    pcall(function() bump = tostring(body:getBumpType()) end)
    return bump == BridgeTask.LAY_AWAKE or bump == BridgeTask.LAY_ASLEEP
        or bump == BridgeTask.FLOOR_LAY_AWAKE or bump == BridgeTask.FLOOR_LAY_ASLEEP
end

function BridgeTask.layStandUp()
    if BridgeTask.active and BridgeTask.kind == "lay" then
        BridgeTask.layUp = true
        return
    end
    bedClear(Bridge.body, nil)
end

function BridgeTask.layToggleSleep()
    if not (BridgeTask.active and BridgeTask.kind == "lay") then return false end
    BridgeTask.laySleep = not BridgeTask.laySleep
    BridgeTask.layAnim = layAnimFor(BridgeTask.layPlan, BridgeTask.laySleep)
    if BridgeTask.laySleep then Bridge.speakAck("Sleep") else Bridge.speakAck("Wake") end
    return true
end

function BridgeTask.layClose()
    local r = nil
    pcall(function() r = BridgeData.relOf(Bridge.store) end)
    local romance = false
    pcall(function() romance = BridgeSocial.romanceOn() end)
    return romance and r ~= nil and (r.r or 0) >= 40
end

function BridgeTask.tryNextLayStand(body)
    local plan = BridgeTask.layPlan
    if plan == nil or plan.spots == nil or #plan.spots == 0 then return false end
    local idx = plan.spotIdx or 1
    if idx >= #plan.spots then return false end
    idx = idx + 1
    local spot = plan.spots[idx]
    if spot == nil then return false end
    plan.spotIdx = idx
    plan.sx, plan.sy, plan.z = spot.x, spot.y, spot.z
    plan.standX, plan.standY = spot.standX, spot.standY
    plan.walkX, plan.walkY = spot.walkX, spot.walkY
    BridgeRoute.state.spot = nil
    BridgeTask.bestD = nil
    BridgeTask.progressAt = Bridge.time
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeTask.still = 0
    BridgeTask.checkX, BridgeTask.checkY = nil, nil
    BridgeTask.detour = nil
    BridgeTask.detourSide = nil
    BridgeTask.openingRef, BridgeTask.openingKey, BridgeTask.openingTries = nil, nil, nil
    BridgeTask.openingSince = nil
    BridgeTask.layCloseAt = nil
    BridgeTask.windowTries, BridgeTask.windowSeen, BridgeTask.windowLoopKey = nil, nil, nil
    BridgeTask.lastUnreachable = nil
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeMove ~= nil then BridgeMove.moving = false end
    Bridge.target = nil
    U.log(string.format("lay: stand retry %d/%d at %d,%d", idx, #plan.spots, spot.x, spot.y))
    return true
end

BridgeTask.kinds.roam = {}

function BridgeTask.kinds.roam.available(body)
    return Bridge ~= nil and Bridge.mode == "home"
end

function BridgeTask.kinds.roam.missing(body)
    return nil
end

function BridgeTask.kinds.roam.update(body)
    if BridgeTask.phase == "dwell" then
        local opts = BridgeTask.dwellOpts or BridgeTask.roamOpts
        local ticks = BridgeTask.ROAM_DWELL_TICKS
        if opts ~= nil and tonumber(opts.dwellTicks) ~= nil then ticks = tonumber(opts.dwellTicks) end
        local held = (Bridge.time - (BridgeTask.dwellSince or Bridge.time)) * U.ffMult()
        if held >= ticks then
            U.log(string.format("roam dwell end held=%.1f ticks=%d queue=%d",
                held, ticks, #BridgeTask.queue))
            BridgeTask.phase = "walk"
            BridgeTask.dwellSince = nil
            BridgeTask.dwellOpts = nil
            BridgeTask.current = nil
            BridgeTask.info = "roam: next stop"
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        if opts ~= nil and opts.faceX ~= nil and (Bridge.tick or 0) % 30 == 15 then
            pcall(function() body:faceLocationF(opts.faceX, opts.faceY) end)
        end
        BridgeTask.info = "roam: dwelling"
        return true
    end
    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        BridgeTask.current = target
    end
    if target == nil or tonumber(target.x) == nil or tonumber(target.y) == nil or tonumber(target.z) == nil then
        return BridgeTask.finish()
    end
    if BridgeMove ~= nil then
        BridgeMove.forcedWalk = "Walk"
        BridgeMove.blendOverride = BridgeMove.walkBlend or 1.0
    end
    local red = BridgeData ~= nil and BridgeData.owner and BridgeData.owner() or nil
    if red ~= nil and math.abs(red:getZ() - body:getZ()) < 0.5 then
        local dx = body:getX() - red:getX()
        local dy = body:getY() - red:getY()
        if math.sqrt(dx * dx + dy * dy) <= 1.1 then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            BridgeTask.info = "roam: waiting for player"
            return true
        end
    end
    local res, why = BridgeTask.walkTo(body, target, BridgeTask.STOP_DIST, true, true, nil,
        BridgeTask.ROAM_WALK_OPTS)
    if res == "arrived" then
        local opts = target.roam or BridgeTask.roamOpts
        if opts ~= nil and opts.dwell == true then
            pcall(function() BridgeMove.stopPath(body) end)
            if BridgeMove ~= nil then
                BridgeMove.moving = false
                BridgeMove.forcedWalk = nil
                BridgeMove.blendOverride = nil
            end
            Bridge.target = nil
            BridgeTask.phase = "dwell"
            BridgeTask.dwellSince = Bridge.time
            BridgeTask.dwellOpts = opts
            U.log(string.format("roam dwell start ticks=%d face=%s,%s queue=%d",
                tonumber(opts.dwellTicks) or BridgeTask.ROAM_DWELL_TICKS,
                tostring(opts.faceX), tostring(opts.faceY), #BridgeTask.queue))
            if target.say ~= nil and Bridge.speak ~= nil then
                local keys = { target.say }
                for i = 1, 4 do
                    local key = target.say .. tostring(i)
                    if BridgeSpeech ~= nil and type(BridgeSpeech.exists) == "function"
                            and BridgeSpeech.exists("IGUI_NotAlone_Say_" .. key) then
                        keys[#keys + 1] = key
                    end
                end
                pcall(Bridge.speak, keys[1 + ZombRand(#keys)])
            end
            if opts.faceX ~= nil then
                pcall(function() body:faceLocationF(opts.faceX, opts.faceY) end)
            end
            local pool = nil
            if Bridge ~= nil and Bridge.CFG ~= nil and Bridge.CFG.ARMED ~= nil
                    and type(Bridge.CFG.ARMED.IDLE) == "table" then
                pool = Bridge.CFG.ARMED.IDLE.none
            end
            if type(pool) == "table" and #pool > 0 then
                local pick = pool[1 + ZombRand(#pool)]
                pcall(function() body:setBumpType(pick) end)
            end
            BridgeTask.info = "roam: dwelling"
            return true
        end
        return BridgeTask.finish()
    end
    if res == "unreachable" then
        BridgeTask.spokeUnreachable = true
        BridgeTask.spokeNoPath = true
        BridgeTask.markUnreachable(why or "roam")
        return BridgeTask.finish()
    end
    BridgeTask.info = "roam: walking"
    return true
end

BridgeTask.kinds.roam.leave = function(body)
    pcall(function() BridgeMove.stopPath(body) end)
    Bridge.target = nil
end

local function beginLayTarget(body, target)
    local obj = target.obj
    if obj == nil then
        pcall(function() obj = getCell():getGridSquare(target.x, target.y, target.z) end)
    end
    local plan = BridgeTask.bedPlan(body, obj, target.together)
    if plan == nil then
        BridgeTask.info = "lay: no bed plan"
        BridgeTask.markUnreachable(nil)
        return BridgeTask.finish()
    end
    if BridgeTask.layPlayerOnBed(plan, target.together) then
        Bridge.speak(target.together and "TogetherNoRoom" or "LayPlayerOn")
        BridgeTask.info = "lay: player is on the bed"
        return BridgeTask.finish()
    end
    if BridgeTask.seatTaken(plan, body, target.together) then
        Bridge.speak(target.together and "TogetherNoRoom" or "LayOccupied")
        BridgeTask.info = "lay: bed occupied"
        return BridgeTask.finish()
    end
    BridgeTask.current = target
    BridgeTask.layPlan = plan
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layAnim = layAnimFor(plan, false)
    BridgeTask.layAnimSeen = false
    BridgeTask.layHintSaid = false
    BridgeTask.layCloseAt = nil
    BridgeTask.layFromX, BridgeTask.layFromY, BridgeTask.laySlideAt = nil, nil, nil
    BridgeTask.phase = "walk"
    BridgeTask.since = Bridge.time
    BridgeTask.progressAt = Bridge.time
    BridgeTask.bestD = nil
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeRoute.state.spot = nil
    BridgeTask.still = 0
    BridgeTask.checkX, BridgeTask.checkY = nil, nil
    BridgeTask.detour = nil
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    BridgeTask.windowTries, BridgeTask.windowSeen, BridgeTask.windowLoopKey = nil, nil, nil
    BridgeTask.lastUnreachable = nil
    pcall(function()
        local sq = plan.obj:getSquare()
        U.log(string.format("lay: bed %s, lie %.2f,%.2f stand %.2f,%.2f side %s dir %s",
            tostring(sq and (sq:getX() .. "," .. sq:getY()) or "?"),
            plan.seatX, plan.seatY, plan.standX, plan.standY, tostring(plan.side), tostring(plan.dir)))
    end)
    return true
end

BridgeTask.kinds.lay = {}

function BridgeTask.kinds.lay.available(body)
    return BridgeTask.LAY_ENABLED == 1
end

function BridgeTask.kinds.lay.missing(body)
    return nil
end

function BridgeTask.kinds.lay.update(body)
    if BridgeTask.LAY_ENABLED ~= 1 then return BridgeTask.finish() end

    if BridgeTask.layPlan ~= nil and BridgeTask.phase ~= nil and BridgeTask.phase ~= "walk"
            and poseFell(body) then
        if Bridge ~= nil and type(Bridge.keepHealth) == "function" then pcall(Bridge.keepHealth, body) end
        if BridgeMove ~= nil and type(BridgeMove.sitFlagOff) == "function" then pcall(BridgeMove.sitFlagOff, body) end
        bedClear(body, BridgeTask.layPlan)
        BridgeTask.layPlan = nil
        BridgeTask.info = "lay: pose fell, released"
        BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
        return BridgeTask.finish()
    end

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        if target.together and target.waitPlayer then
            BridgeTask.current = target
            BridgeTask.phase = "waitPlayer"
            BridgeTask.since = Bridge.time
            BridgeTask.info = "lay: waiting for player"
            return true
        end
        return beginLayTarget(body, target)
    end

    if BridgeTask.phase == "waitPlayer" then
        local red = BridgeData.owner()
        local ok = false
        if red ~= nil then
            pcall(function()
                ok = red:isOnBed() == true
                    and BridgeTask.playerOnBedPart(red, target.obj) == true
            end)
        end
        if ok then
            return beginLayTarget(body, target)
        end
        if red == nil or Bridge.time - (BridgeTask.since or Bridge.time) > BridgeTask.TOGETHER_WAIT then
            Bridge.speak("TogetherFail")
            return BridgeTask.finish()
        end
        BridgeTask.info = "lay: waiting for player"
        return true
    end

    local plan = BridgeTask.layPlan
    if plan == nil then return BridgeTask.finish() end
    local phase = BridgeTask.phase or "walk"

    if phase == "walk" then
        local sx, sy = plan.sx, plan.sy
        if sx == nil or sy == nil then
            BridgeTask.info = "lay: no stand square"
            BridgeTask.markUnreachable(nil)
            return BridgeTask.finish()
        end
        local walk, why = BridgeTask.walkTo(body, { x = sx, y = sy, z = plan.z },
            BridgeTask.STOP_DIST, true, true)
        if walk == "unreachable" then
            local branch = BridgeTask.lastUnreachable and BridgeTask.lastUnreachable.branch
            if why == "windowLoop" or branch == "openingStale" or branch == "progress" then
                if BridgeTask.tryNextLayStand(body) then return true end
            end
            if why == "windowLoop" then
                BridgeTask.info = "lay: window loop, no stand"
                BridgeTask.markUnreachable("windowLoop")
                return BridgeTask.finish()
            end
            BridgeTask.info = "lay: no path to bed"
            BridgeTask.markUnreachable(why)
            return BridgeTask.finish()
        end
        if walk == "walking" and BridgeTask.badSpots ~= nil
                and BridgeTask.badSpots[plan.sx .. "," .. plan.sy] == true then
            if BridgeTask.tryNextLayStand(body) then return true end
        end
        local d = sitDist(body:getX(), body:getY(), sx + 0.5, sy + 0.5)
        local arrive = walk == "arrived"
        if not arrive and d <= 0.75 then
            BridgeTask.layCloseAt = BridgeTask.layCloseAt or Bridge.time
            if (Bridge.time - BridgeTask.layCloseAt) > 0.5 * K.SECOND then arrive = true end
        elseif not arrive then
            BridgeTask.layCloseAt = nil
        end
        if arrive then
            pcall(function() BridgeMove.stopPath(body) end)
            if BridgeMove ~= nil then BridgeMove.moving = false end
            Bridge.target = nil
            local togetherPlayer = BridgeTask.current ~= nil
                and BridgeTask.current.together and BridgeTask.current.playerAfter
            local freeObj, playerObj, safe = nil, nil, false
            if togetherPlayer then
                BridgeTask.current.playerAfter = false
                freeObj = BridgeTask.bedFreeObject(body, plan)
                playerObj = BridgeData.owner()
                if freeObj ~= nil and playerObj ~= nil and BridgeDoors ~= nil
                        and type(BridgeDoors.standNear) == "function" then
                    local bsq, stand = nil, nil
                    pcall(function() bsq = freeObj:getSquare() end)
                    pcall(function() stand = BridgeDoors.standNear(bsq, playerObj) end)
                    if stand ~= nil and BridgeMove ~= nil and type(BridgeMove.walkReach) == "function" then
                        pcall(function()
                            safe = BridgeMove.walkReach(playerObj, stand:getX() + 0.5, stand:getY() + 0.5,
                                stand:getZ(), 4000, true, false)
                        end)
                    end
                end
                if freeObj == nil or not safe then
                    U.log(string.format("layPlayer: handoff refused reason=%s free=%s safe=%s planKey=%s,%s,%s dir=%s",
                        tostring(freeObj == nil and "noFreeHalf" or "unreachable"),
                        tostring(freeObj ~= nil), tostring(safe),
                        tostring(plan.x), tostring(plan.y), tostring(plan.z), tostring(plan.dir)))
                    Bridge.speak("LayTogetherBlocked")
                    return BridgeTask.finish()
                end
            end
            BridgeTask.phase = "down"
            BridgeTask.since = Bridge.time
            BridgeTask.layAnimSeen = false
            bedApplyDown(body, plan)
            Bridge.speakAck("Lay")
            if togetherPlayer then
                local branch = "none"
                if ISWorldObjectContextMenu ~= nil then
                    if safe and freeObj ~= nil and TchAL ~= nil
                            and type(ISWorldObjectContextMenu.onLean) == "function" then
                        branch = "lean"
                    elseif type(ISWorldObjectContextMenu.onGetOnBed) == "function" then
                        branch = "getOnBed"
                    end
                end
                local freeSq, freeSprite, freeKey, freeHX, freeHY, freeLX, freeLY = "nil", "nil", "nil", "nil", "nil", "nil", "nil"
                local freeInfo = nil
                if freeObj ~= nil then
                    pcall(function()
                        local fs = freeObj:getSquare()
                        if fs ~= nil then freeSq = string.format("%d,%d,%d", fs:getX(), fs:getY(), fs:getZ()) end
                    end)
                    pcall(function()
                        local sp = freeObj:getSprite()
                        if sp ~= nil then freeSprite = tostring(sp:getName()) end
                    end)
                    freeInfo = bedInfo(freeObj)
                    if freeInfo ~= nil then
                        freeKey = tostring(freeInfo.key)
                        freeHX = tostring(freeInfo.x)
                        freeHY = tostring(freeInfo.y)
                        freeLX = string.format("%.2f", freeInfo.lieX or -1)
                        freeLY = string.format("%.2f", freeInfo.lieY or -1)
                    end
                end
                local planSq = "nil"
                if plan.obj ~= nil then
                    pcall(function()
                        local ps = plan.obj:getSquare()
                        if ps ~= nil then planSq = string.format("%d,%d,%d", ps:getX(), ps:getY(), ps:getZ()) end
                    end)
                end
                local pPos, pSq, pOnBed, pStarted, pBedSq = "nil", "nil", false, false, "nil"
                if playerObj ~= nil then
                    pcall(function()
                        pPos = string.format("%.2f,%.2f,%.2f", playerObj:getX(), playerObj:getY(), playerObj:getZ())
                        local sq = playerObj:getCurrentSquare()
                        if sq ~= nil then pSq = string.format("%d,%d,%d", sq:getX(), sq:getY(), sq:getZ()) end
                        pOnBed = playerObj:isOnBed() == true
                        pStarted = playerObj:getVariableBoolean("OnBedStarted") == true
                        local b = playerObj:getBed()
                        if b ~= nil then
                            local bs = b:getSquare()
                            if bs ~= nil then pBedSq = string.format("%d,%d,%d", bs:getX(), bs:getY(), bs:getZ()) else pBedSq = "obj" end
                        end
                    end)
                end
                U.log(string.format("layPlayer: handoff branch=%s safe=%s freeSq=%s freeSprite=%s freeKey=%s freeHead=%s,%s freeLie=%s,%s planSq=%s planHead=%s,%s dir=%s side=%s playerPos=%s playerSq=%s onBed=%s started=%s bedSq=%s t=%.2f",
                    tostring(branch), tostring(safe), tostring(freeSq), tostring(freeSprite), freeKey,
                    freeHX, freeHY, freeLX, freeLY, tostring(planSq), tostring(plan.x), tostring(plan.y),
                    tostring(plan.dir), tostring(plan.side), tostring(pPos), tostring(pSq), tostring(pOnBed),
                    tostring(pStarted), tostring(pBedSq), Bridge.time - (BridgeTask.since or Bridge.time)))
                local freeLog = { x = freeInfo and freeInfo.x or nil, y = freeInfo and freeInfo.y or nil,
                    lieX = freeInfo and freeInfo.lieX or nil, lieY = freeInfo and freeInfo.lieY or nil }
                if freeObj ~= nil then
                    pcall(function()
                        local fs = freeObj:getSquare()
                        if fs ~= nil then
                            freeLog.sqX = fs:getX()
                            freeLog.sqY = fs:getY()
                            freeLog.sqZ = fs:getZ()
                        end
                    end)
                end
                BridgeTask.layPlayerLogAt = Bridge.time
                BridgeTask.layPlayerLogKey = nil
                BridgeTask.layPlayerFree = freeLog
                pcall(function()
                    if safe and freeObj ~= nil and TchAL ~= nil and type(ISWorldObjectContextMenu.onLean) == "function" then
                        ISWorldObjectContextMenu.onLean(freeObj, 0, false)
                    elseif type(ISWorldObjectContextMenu.onGetOnBed) == "function" then
                        ISWorldObjectContextMenu.onGetOnBed(playerObj, freeObj)
                    end
                end)
            end
            return true
        end
        BridgeTask.info = "lay: walking to bed"
        return true
    end

    if phase == "down" then
        lieAt(body, plan)
        bedJoin(body, plan)
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:setBumpType(layAnimFor(plan, BridgeTask.laySleep)) end)
        Bridge.pose = nil
        pcall(function() BridgeMove.sendSit(BridgeTask.laySleep and "bedasleep" or "bedawake") end)
        if not BridgeTask.layHintSaid then
            BridgeTask.layHintSaid = true
            pcall(function()
                Bridge.speak(BridgeTask.layClose() and "LayHint" or "LayHintPlain")
            end)
        end
        BridgeTask.phase = "lie"
        BridgeTask.since = Bridge.time
        U.log(string.format("lay: lying at %.2f,%.2f z=%.3f facing %s sit=%s bed=%s,%s step=%s,%s face=%.2f,%.2f body=%.2f,%.2f",
            plan.lieX or plan.seatX, plan.lieY or plan.seatY, body:getZ(), tostring(plan.facing),
            tostring(body:getVariableBoolean("SitOnFurnitureStarted")),
            tostring(plan.x), tostring(plan.y), tostring(plan.stepX), tostring(plan.stepY),
            plan.faceX or 0, plan.faceY or 0, body:getX(), body:getY()))
        BridgeTask.info = "lying"
        return true
    end

    if phase == "lie" then
        local anim = layAnimFor(plan, BridgeTask.laySleep)
        BridgeTask.layAnim = anim
        bedJoin(body, plan)
        pcall(function() if tostring(body:getBumpType()) ~= anim then body:setBumpType(anim) end end)
        rearmPoseBump(body, anim, "layRearmAt")
        Bridge.pose = nil
        local lx = plan.lieX or plan.seatX
        local ly = plan.lieY or plan.seatY
        local d = sitDist(body:getX(), body:getY(), lx, ly)
        if d > BridgeTask.LAY_SETTLE or math.abs(body:getZ() - plan.z) > 0.05 then
            lieAt(body, plan)
        end
        if BridgeTask.layPlayerLogAt ~= nil then
            local red = BridgeData ~= nil and BridgeData.owner() or nil
            if red ~= nil then
                local pPos, pSqKey, pBedSq = "nil", "nil", "nil"
                local pSqx, pSqy = -1, -1
                local pOnBed, pStarted = false, false
                pcall(function()
                    pPos = string.format("%.2f,%.2f,%.2f", red:getX(), red:getY(), red:getZ())
                    local sq = red:getCurrentSquare()
                    if sq ~= nil then
                        pSqx, pSqy = sq:getX(), sq:getY()
                        pSqKey = string.format("%d,%d,%d", pSqx, pSqy, sq:getZ())
                    end
                    pOnBed = red:isOnBed() == true
                    pStarted = red:getVariableBoolean("OnBedStarted") == true
                    local b = red:getBed()
                    if b ~= nil then
                        local bs = b:getSquare()
                        if bs ~= nil then pBedSq = string.format("%d,%d,%d", bs:getX(), bs:getY(), bs:getZ()) else pBedSq = "obj" end
                    end
                end)
                local key = pSqKey .. "|" .. tostring(pOnBed) .. "|" .. tostring(pStarted) .. "|" .. pBedSq
                if key ~= BridgeTask.layPlayerLogKey then
                    BridgeTask.layPlayerLogKey = key
                    local free = BridgeTask.layPlayerFree
                    local onPlan = (pSqx == plan.x and pSqy == plan.y)
                    local onFreeSq, onFreeHead = false, false
                    local rx, ry = nil, nil
                    pcall(function() rx, ry = red:getX(), red:getY() end)
                    local dFree, dNpc = -1, -1
                    if free ~= nil then
                        if free.sqX ~= nil and pSqx == free.sqX and pSqy == free.sqY then onFreeSq = true end
                        if free.x ~= nil and pSqx == free.x and pSqy == free.y then onFreeHead = true end
                        if rx ~= nil and free.lieX ~= nil and free.lieY ~= nil then
                            dFree = sitDist(rx, ry, free.lieX, free.lieY)
                        end
                    end
                    if rx ~= nil and plan.lieX ~= nil and plan.lieY ~= nil then
                        dNpc = sitDist(rx, ry, plan.lieX, plan.lieY)
                    end
                    local room = "unknown"
                    pcall(function()
                        if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                            local psq = red:getCurrentSquare()
                            local bsq = plan.obj ~= nil and plan.obj:getSquare() or nil
                            if psq ~= nil and bsq ~= nil then
                                local a = BridgeDoors.enclosureKey(psq)
                                local b = BridgeDoors.enclosureKey(bsq)
                                if a == -1 or b == -1 then room = "unknown"
                                elseif a == b then room = "same" else room = "other" end
                            end
                        end
                    end)
                    U.log(string.format("layPlayer: observe pos=%s sq=%s onBed=%s started=%s bed=%s onPlanSq=%s onFreeSq=%s onFreeHead=%s dFree=%.2f dNpc=%.2f room=%s t=%.2f",
                        tostring(pPos), tostring(pSqKey), tostring(pOnBed), tostring(pStarted), tostring(pBedSq),
                        tostring(onPlan), tostring(onFreeSq), tostring(onFreeHead), dFree, dNpc, tostring(room),
                        Bridge.time - (BridgeTask.layPlayerLogAt or Bridge.time)))
                end
            end
        end
        if BridgeTask.layUp then
            BridgeTask.layUp = nil
            BridgeTask.phase = "up"
            BridgeTask.since = Bridge.time
            bedUnjoin(body, plan)
            pcall(function() body:setBumpType("") end)
            pcall(function() BridgeMove.sendSit(nil) end)
            Bridge.speakAck("GetUp")
            return true
        end
        BridgeTask.info = "lying"
        return true
    end

    if phase == "up" then
        local dur = 0.6 * K.SECOND
        local t = (Bridge.time - (BridgeTask.since or Bridge.time)) * U.ffMult() / dur
        if t > 1 then t = 1 end
        local e = t * t * (3 - 2 * t)
        local lx = plan.lieX or plan.seatX
        local ly = plan.lieY or plan.seatY
        local nx = lx + (plan.standX - lx) * e
        local ny = ly + (plan.standY - ly) * e
        pcall(function() body:setX(nx) body:setY(ny) body:setLastX(nx) body:setLastY(ny) end)
        if t >= 1 then
            bedClear(body, plan)
            return BridgeTask.finish()
        end
        BridgeTask.info = "lay: getting up"
        return true
    end

    BridgeTask.phase = "walk"
    return true
end

function BridgeTask.kinds.lay.leave(body)
    if BridgeTask.layPlayerLogAt ~= nil then
        local red = BridgeData ~= nil and BridgeData.owner() or nil
        local pPos, pSqKey, pOnBed = "nil", "nil", false
        if red ~= nil then
            pcall(function()
                pPos = string.format("%.2f,%.2f,%.2f", red:getX(), red:getY(), red:getZ())
                local sq = red:getCurrentSquare()
                if sq ~= nil then pSqKey = string.format("%d,%d,%d", sq:getX(), sq:getY(), sq:getZ()) end
                pOnBed = red:isOnBed() == true
            end)
        end
        U.log(string.format("layPlayer: end phase=%s info=%s pos=%s sq=%s onBed=%s t=%.2f",
            tostring(BridgeTask.phase), tostring(BridgeTask.info), tostring(pPos), tostring(pSqKey),
            tostring(pOnBed), Bridge.time - (BridgeTask.layPlayerLogAt or Bridge.time)))
    end
    bedClear(body, BridgeTask.layPlan)
    BridgeTask.layPlan = nil
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layRearmAt = nil
    BridgeTask.layPlayerLogAt = nil
    BridgeTask.layPlayerLogKey = nil
    BridgeTask.layPlayerFree = nil
end
