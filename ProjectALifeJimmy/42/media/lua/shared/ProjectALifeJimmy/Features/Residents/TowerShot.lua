-- Tower shot (shared: wherever A-Life's line of fire runs: the machine running the NPC's AI, and in MP the server too,
-- which checks every hit a client reports with the same function). A stopgap until A-Life ships its own.
-- A-Life 1.4.6's line of fire (LineOfFire.hasClearBoundary, asked before every shot, by the hit checks and for sight once
-- the engine's ray says blocked) lets a line change floors only when both ends stand outdoors, and the air past a
-- building's edge on an upper floor (no squares there) never counts as clear in game. So a guard at an upstairs window, in
-- a tower cabin or on an open platform never got a line to anything below and never fired; TowerPost.lua kept them up
-- there, holding a post they couldn't shoot from.
-- Here, for a resident on their own post above the ground floor (the same post TowerPost holds them to, standing on its
-- floor near it) and a target on a lower floor, a line A-Life refused is opened when there is a real way out:
--   (a) walking the tiles from the shooter towards the target on the shooter's floor, the way out (a window, an empty
--       frame, or an edge with no wall onto open air: no square there, or an outdoor one; never a stairwell) is crossed
--       within openingSteps tiles, with no wall, shut door or vision-blocking barricade before it;
--   (b) from there the line drops steadily to the target, who stands outdoors, and no wall, shut door or barricade on
--       any floor it passes, nor a floor it would go through (a balcony, a porch roof, the storey below inside), is in
--       its way. Through a tile corner both ways round must be open.
-- In MP the server checks a client's reported hit from the NPC's body for these guards (S.wrapOrigin).
-- Everyone else, the same floor, melee: A-Life's answer untouched. Off by itself where A-Life has its own window rule
-- (LineOfFire.windowOut, in the public 1.5.0) or its cross-floor fire on (ProjectALife.FloorFire, 1.5's "combat6_floor"
-- experiment); this file goes once 1.4.6 is no longer supported. Numbers in docs/tuning.md ("Tower shot").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local S = R.towerShot or {}
R.towerShot = S
S.openingSteps = 2   -- the way out within this many tiles of the shooter's: at the window, or one tile behind it
S.postTiles = 6      -- on their post: within this many tiles of it, flat (A-Life's garrison leash)
S.maxSteps = 64      -- the longest line walked, in tiles (A-Life's own longest line of fire)
S.storeys = 3        -- the most floors between shooter and target, unless A-Life's settings.maximumStoreys says
S.hookId = "residents:ProjectALife.LineOfFire.hasClearBoundary"
S.originHookId = "residents:ProjectALife.Executor.reportHitOrigin"
S.metrics = S.metrics or { opened = 0, refused = 0 }

-- A-Life has its own shots from upper floors: ours stands down. Which: "windowOut" (LineOfFire.windowOut, its window rule:
-- the public 1.5.0 has it, 1.4.6 doesn't), "floorFire" (1.5's ProjectALife.FloorFire, its cross-floor fire, when its
-- enabled() says so; one without enabled() counts as on), or nil.
function S.alifeRule()
    local line = ProjectALife and ProjectALife.LineOfFire
    if type(line) == "table" and type(line.windowOut) == "function" then return "windowOut" end
    local floor = ProjectALife and ProjectALife.FloorFire
    if type(floor) ~= "table" then return nil end
    if type(floor.enabled) == "function" then
        local ok, on = pcall(floor.enabled)
        if not ok or on ~= true then return nil end
    end
    return "floorFire"
end
function S.alifeFixed() return S.alifeRule() ~= nil end

-- "alife" (A-Life's own rule is in: off), "on" (our hook is in), "waiting" (A-Life's line of fire isn't loaded here yet).
function S.mode()
    if S.alifeFixed() then return "alife" end
    if J.wrapped[S.hookId] ~= nil then return "on" end
    return "waiting"
end

local function xyz(obj)
    local _, x = J.call(obj, "getX")
    local _, y = J.call(obj, "getY")
    local _, z = J.call(obj, "getZ")
    if tonumber(x) == nil and type(obj) == "table" then x, y, z = obj.x, obj.y, obj.z end   -- (a plain position)
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return tonumber(x), tonumber(y), tonumber(z) or 0
end

-- The tiles from (x0, y0) to (x1, y1), one step at a time along x or y (never corner to corner, so every step crosses one
-- edge), keeping to the straight line between the tile centres. nil past `limit` steps. Where the line runs exactly
-- through a tile corner, the tile it steps to carries the other side's tile as `alt`: both ways round are checked.
function S.path(x0, y0, x1, y1, limit)
    local out = { { x = x0, y = y0 } }
    local ax, ay = math.abs(x1 - x0), math.abs(y1 - y0)
    if ax + ay > (tonumber(limit) or S.maxSteps) then return nil end
    local stepX, stepY = x1 >= x0 and 1 or -1, y1 >= y0 and 1 or -1
    local ix, iy = 0, 0
    while ix < ax or iy < ay do
        -- (the next edge the line meets: x's at (ix + 0.5) / ax of the way, y's at (iy + 0.5) / ay)
        local corner = ix < ax and iy < ay and (ix + 0.5) * ay == (iy + 0.5) * ax
        if iy >= ay or (ix < ax and (ix + 0.5) * ay < (iy + 0.5) * ax) then ix = ix + 1 else iy = iy + 1 end
        local step = { x = x0 + ix * stepX, y = y0 + iy * stepY }
        if corner then step.alt = { x = x0 + (ix + 1) * stepX, y = y0 + (iy - 1) * stepY } end   -- (the y step taken: x's side)
        out[#out + 1] = step
    end
    return out
end

-- Does this window (or frame) stop a shot? Only a barricade that blocks vision on either side (planks across; a shut pane
-- breaks, an open one or an empty frame is a gap). A barricade we can't read counts as shut.
local function barred(window)
    local _, barricaded = J.call(window, "isBarricaded")
    if barricaded ~= true then return false end
    local _, near = J.call(window, "getBarricadeOnSameSquare")
    local _, far = J.call(window, "getBarricadeOnOppositeSquare")
    if near == nil and far == nil then return true end
    local _, a = J.call(near, "isBlockVision")
    local _, b = J.call(far, "isBlockVision")
    return a == true or b == true
end

local function isWindow(obj)
    if J.isa(obj, "IsoWindow") or J.isa(obj, "IsoWindowFrame") then return true end
    if not J.isa(obj, "IsoThumpable") then return false end
    local _, yes = J.call(obj, "isWindow")
    return yes == true
end

-- A door: the game's, or one a player built (an IsoThumpable that says it's a door).
local function isDoor(obj)
    if J.isa(obj, "IsoDoor") then return true end
    if not J.isa(obj, "IsoThumpable") then return false end
    local _, yes = J.call(obj, "isDoor")
    return yes == true
end

-- The edge on a square's own north or west side, read off the square alone (for an edge whose other square doesn't exist:
-- the air beside an upper floor). "window", "closed" (a wall, or a barred window) or "open".
function S.ownSide(square, north)
    local _, objects = J.call(square, "getObjects")
    local _, size = J.call(objects, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, obj = J.call(objects, "get", i)
        if isWindow(obj) then
            local _, n = J.call(obj, "getNorth")
            if (n == true) == north then return barred(obj) and "closed" or "window" end
        elseif isDoor(obj) then
            local _, n = J.call(obj, "getNorth")
            local _, open = J.call(obj, "IsOpen")
            if (n == true) == north then return open == true and "open" or "closed" end
        end
    end
    local _, wall = J.call(square, "getWall", north)
    if wall ~= nil then return "closed" end
    return "open"
end

-- The edge between neighbouring tiles (x, y) and (nx, ny) on floor z: "open", "window" or "closed".
function S.edge(cell, x, y, nx, ny, z)
    local _, a = J.call(cell, "getGridSquare", x, y, z)
    local _, b = J.call(cell, "getGridSquare", nx, ny, z)
    -- (a wall, a window or a frame sits on its square's north or west edge: only the square south or east of the edge
    -- can hold it)
    local owner, north = a, nx == x
    if nx > x or ny > y then owner = b end
    if a ~= nil and b ~= nil and S.floored(a) and S.floored(b) then
        local kind, obj = J.edgeBetween(a, b)
        if kind == "window" then return (obj ~= nil and barred(obj)) and "closed" or "window" end
        if kind == "wall" or kind == "door" or kind == "tall" then return "closed" end
        return "open"
    end
    -- One side missing (the air beside an upper floor) or without a floor (the game's walking test may call a step into
    -- the air blocked for want of a floor): what stands on the edge itself.
    if owner == nil then return "open" end
    return S.ownSide(owner, north)
end

function S.floored(sq)
    local _, floor = J.call(sq, "getFloor")
    return floor ~= nil
end

local function square(cell, x, y, z)
    local _, sq = J.call(cell, "getGridSquare", x, y, z)
    return sq
end

-- Outdoors on floor z: a square the game calls outdoors. Open air: that, or no square at all (the space beside an upper
-- floor). A floorless square indoors (a stairwell, the hole a staircase comes up through) is neither.
local function outdoors(cell, x, y, z)
    local _, outside = J.call(square(cell, x, y, z), "isOutside")
    return outside == true
end

local function air(cell, x, y, z)
    return square(cell, x, y, z) == nil or outdoors(cell, x, y, z)
end

-- Is the step from tile a to tile b (path entries) closed on floor z? At a corner (an `alt` on either) both ways round
-- must be open.
local function stepClosed(cell, a, b, z)
    if S.edge(cell, a.x, a.y, b.x, b.y, z) == "closed" then return true end
    if b.alt ~= nil and S.edge(cell, a.x, a.y, b.alt.x, b.alt.y, z) == "closed" then return true end
    return a.alt ~= nil and S.edge(cell, a.alt.x, a.alt.y, b.x, b.y, z) == "closed"
end

local function hasFloor(cell, x, y, z)
    local sq = square(cell, x, y, z)
    return sq ~= nil and S.floored(sq)
end

-- A shot from tile (sx, sy) on floor sz down to (tx, ty) on floor tz: true, or false and why ("not_above",
-- "too_many_floors", "too_far", "below", "indoors", "wall", "no_opening", "blocked", "floor"). See the header for (a) and
-- (b). The target must stand outdoors: a sloped roof has no floor to read, so a target under one (a porch, an annex) is
-- refused rather than shot through it.
function S.line(cell, sx, sy, sz, tx, ty, tz)
    if cell == nil then return false, "no_cell" end
    if sz <= tz then return false, "not_above" end
    local line = ProjectALife and ProjectALife.LineOfFire
    local most = type(line) == "table" and type(line.settings) == "table" and tonumber(line.settings.maximumStoreys) or S.storeys
    if sz - tz > most then return false, "too_many_floors" end
    local path = S.path(sx, sy, tx, ty, S.maxSteps)
    if path == nil then return false, "too_far" end
    if #path < 2 then return false, "below" end
    if not outdoors(cell, tx, ty, tz) then return false, "indoors" end
    local out
    for k = 2, math.min(#path, S.openingSteps + 1) do
        local a, b = path[k - 1], path[k]
        if stepClosed(cell, a, b, sz) then return false, "wall" end
        if air(cell, b.x, b.y, sz) then
            out = k
            break
        end
    end
    if out == nil then return false, "no_opening" end
    -- (heights in floors: the gun half a floor above the shooter's, the target's middle half a floor above theirs)
    local n = #path - out
    if n == 0 then
        -- (the target right under the way out: straight down past every floor between)
        local exit = path[out]
        for s = tz + 1, sz do
            if hasFloor(cell, exit.x, exit.y, s) then return false, "floor" end
        end
        return true, "open"
    end
    local h0, h1 = sz + 0.5, tz + 0.5
    for j = 1, n do
        local a, b = path[out + j - 1], path[out + j]
        local ha, hb = h0 + (h1 - h0) * (j - 1) / n, h0 + (h1 - h0) * j / n
        local top, bottom = math.floor(ha), math.floor(hb)
        for s = top, bottom, -1 do
            if stepClosed(cell, a, b, s) then return false, "blocked" end
            if s > bottom then
                -- (down through floor s: over whichever of the two tiles the line is above when it gets there)
                local over = ((ha - s) / (ha - hb) < 0.5) and a or b
                if hasFloor(cell, over.x, over.y, s) then return false, "floor" end
            end
        end
    end
    return true, "open"
end

-- The record of the NPC on this body (A-Life's registry, by the uid it stamps on the body), or nil. Peeked, not read: a
-- read copies the whole record, and this runs for sight checks too.
function S.recordOf(shell)
    local uid = J.shellUid(shell)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if uid == nil or type(actors) ~= "table" then return nil end
    local look = type(actors.peek) == "function" and actors.peek or actors.read
    if type(look) ~= "function" then return nil end
    local ok, record = pcall(look, uid)
    return ok and type(record) == "table" and record or nil
end

-- Is this NPC a resident on their own post above the ground floor, standing on its floor near it (TowerPost's guard)?
function S.onUpperPost(record, sx, sy, floor)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if m == nil or m.jimmyTargetHold ~= true or R.residentOf(record) == nil then return false end
    local post = type(m.jimmyTarget) == "table" and m.jimmyTarget or m.garrisonPost   -- (their post: garrisonPost can be a leg on the way)
    if type(post) ~= "table" or tonumber(post.x) == nil or tonumber(post.y) == nil then return false end
    local postFloor = J.floorOf(post.z)
    if postFloor < 1 or postFloor ~= floor then return false end
    return (sx - post.x) ^ 2 + (sy - post.y) ^ 2 <= S.postTiles * S.postTiles
end

-- Is the NPC on this body one of our upper-post guards, where it stands now?
function S.upperGuard(shell)
    local sx, sy, sz = xyz(shell)
    if sx == nil then return false end
    return S.onUpperPost(S.recordOf(shell), sx, sy, J.floorOf(sz))
end

-- A line A-Life refused, from this shell to this target: open it? false and nil when it isn't ours to judge (not our
-- guard, not shooting down); false and why when ours but there's no way out.
function S.allows(shell, target)
    local sx, sy, sz = xyz(shell)
    local tx, ty, tz = xyz(target)
    if sx == nil or tx == nil then return false end
    local floor, targetFloor = J.floorOf(sz), J.floorOf(tz)
    if floor <= targetFloor then return false end   -- (first: the cheap test, as sight asks this for every NPC)
    if not S.upperGuard(shell) then return false end
    local cell = type(getCell) == "function" and getCell() or nil
    return S.line(cell, math.floor(sx), math.floor(sy), floor, math.floor(tx), math.floor(ty), targetFloor)
end

function S.wrapLine(original)
    return function(shell, target, forSight, ...)
        local clear = original(shell, target, forSight, ...)
        if clear == true or forSight == "melee" or not J.enabled("residents") or S.alifeFixed() then return clear end
        local ok, open, why = pcall(S.allows, shell, target)
        if ok and open == true then
            S.metrics.opened = S.metrics.opened + 1
            return true
        end
        if ok and why ~= nil then
            S.metrics.refused = S.metrics.refused + 1
            S.lastWhy = why
        end
        return clear
    end
end

-- In MP the server checks a hit a client reports on a player from where that client last said the NPC stood
-- (Executor.reportHitOrigin: a plain position, no body), and the line check can't tell whose position it is, so every
-- shot down from an upper post at a player was rejected ("blocked"). For our upper-post guards it answers nil: A-Life then
-- checks from the body itself (its own fallback, with its slack for a late report), which the line check knows.
function S.wrapOrigin(original)
    return function(binding, player, now, ...)
        local origin = original(binding, player, now, ...)
        if origin == nil or not J.enabled("residents") or S.alifeFixed() then return origin end
        local ok, ours = pcall(S.upperGuard, type(binding) == "table" and binding.shell or nil)
        if ok and ours == true then return nil end
        return origin
    end
end

-- A-Life's line of fire is server Lua: on an MP client it loads when the world starts, so Residents asks again every game
-- minute until it's there. Logs once which way it went.
function S.install()
    local line = J.resolve("ProjectALife.LineOfFire")
    if type(line) ~= "table" or type(line.hasClearBoundary) ~= "function" then return false end
    local rule = S.alifeRule()
    if rule ~= nil then
        if not S.logged then
            S.logged = true
            J.log(rule == "floorFire"
                and "tower shot: off - A-Life's FloorFire is on, its own shots between floors"
                or "tower shot: off - A-Life has LineOfFire.windowOut, its own shots from windows and upper floors")
        end
        return false
    end
    local done = J.wrap("residents", "ProjectALife.LineOfFire", "hasClearBoundary", S.wrapLine)
    local executor = J.resolve("ProjectALife.Executor")
    if done and type(executor) == "table" and type(executor.reportHitOrigin) == "function" then
        J.wrap("residents", "ProjectALife.Executor", "reportHitOrigin", S.wrapOrigin)
    end
    if done and not S.logged then
        S.logged = true
        J.log("tower shot: on - residents on an upper post shoot down through a window or an open edge (no LineOfFire.windowOut in this A-Life)")
    end
    return done
end

return S
